// Authentic Yamaha DTX Touch 2x2 Quadrant "Layer Sound" Modal (Layers A, B, C, D)
//
// Features:
//   - Header `< SnareHd >` to step across all 36 DTX700 pad zones
//   - 2x2 Blue/Cyan gradient quadrant grid for Layer A, B, C, D showing:
//       * Layer letter (A/B/C/D) + Active toggle
//       * Category & Voice/Wave name (auto-displays renamed User Waves)
//       * Level (0–127) & Velocity Range (Min..Max)
//   - Tap any quadrant to focus it and open 2-column Inst Selection or tweak
//     Volume, Tuning, Min/Max Velocity directly!

import 'package:flutter/material.dart';

import '../audio/external_wav_sampler.dart';
import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../models/qwerty_mapping.dart';
import '../theme/dtx_touch_theme.dart';
import 'external_sampler_panel.dart';
import 'inst_selection_sheet.dart';
import 'midi_note_occupancy_board.dart';
import 'rotary_controls.dart';

Future<void> showLayerSoundModal(
  BuildContext context, {
  required Dtx700StudioController studio,
  QwertyMappingController? qwerty,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    enableDrag: false,
    useSafeArea: true,
    constraints: BoxConstraints(
      maxWidth: MediaQuery.sizeOf(context).width,
    ),
    backgroundColor: DtxTouchColors.surface,
    builder: (ctx) {
      final sz = MediaQuery.sizeOf(ctx);
      final isCompactLandscape = sz.width > sz.height && sz.height < 620;
      return SizedBox(
        height: sz.height * (isCompactLandscape ? 0.96 : 0.88),
        child: _LayerSoundModalBody(studio: studio, qwerty: qwerty),
      );
    },
  );
}

class _LayerSoundModalBody extends StatefulWidget {
  const _LayerSoundModalBody({
    required this.studio,
    this.qwerty,
  });
  final Dtx700StudioController studio;
  final QwertyMappingController? qwerty;

  @override
  State<_LayerSoundModalBody> createState() => _LayerSoundModalBodyState();
}

class _LayerSoundModalBodyState extends State<_LayerSoundModalBody> {
  bool _syncing = false;
  bool _saving = false;
  bool _allowPop = false;
  String? _syncStatus;
  int _localTestVelocity = 100;

  /// Initial snapshots captured per pad MIDI note before edits inside this modal,
  /// enabling exact `Save` or `Discard` (with hardware SysEx revert) on close.
  final Map<int, DtxZoneLayerEditSnapshot> _initialSnapshots =
      <int, DtxZoneLayerEditSnapshot>{};

  late Listenable _mergedListenable;

  Dtx700StudioController get studio => widget.studio;
  int get _activeVelocity => widget.qwerty?.keyVelocity ?? _localTestVelocity;

  @override
  void initState() {
    super.initState();
    _mergedListenable = widget.qwerty != null
        ? Listenable.merge(<Listenable>[widget.studio, widget.qwerty!])
        : widget.studio;
    _ensureSnapshotCaptured(studio.selectedMidiNote);
  }

  @override
  void didUpdateWidget(covariant _LayerSoundModalBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.studio != widget.studio || oldWidget.qwerty != widget.qwerty) {
      _mergedListenable = widget.qwerty != null
          ? Listenable.merge(<Listenable>[widget.studio, widget.qwerty!])
          : widget.studio;
    }
  }

  void _ensureSnapshotCaptured(int padMidiNote) {
    _initialSnapshots.putIfAbsent(
      padMidiNote,
      () => studio.captureZoneLayerSnapshot(padMidiNote),
    );
  }

  bool _layerEquals(DtxVoiceLayerParams a, DtxVoiceLayerParams b) {
    return a.enabled == b.enabled &&
        a.isSkip == b.isSkip &&
        a.assignedMidiNote == b.assignedMidiNote &&
        a.minVelocity == b.minVelocity &&
        a.maxVelocity == b.maxVelocity &&
        a.voice.voiceCategory == b.voice.voiceCategory &&
        a.voice.voiceNumber == b.voice.voiceNumber &&
        a.voice.volume == b.voice.volume &&
        (a.voice.tune - b.voice.tune).abs() < 0.001 &&
        a.voice.pan == b.voice.pan &&
        a.voice.decay == b.voice.decay;
  }

  bool _slotEquals(ExternalSamplerSlot a, ExternalSamplerSlot b) {
    return a.soundSource == b.soundSource &&
        a.wavFilePath == b.wavFilePath &&
        a.muteGroup == b.muteGroup &&
        a.muteModuleVoice == b.muteModuleVoice;
  }

  bool get _hasUnsavedChanges {
    for (final entry in _initialSnapshots.entries) {
      final snap = entry.value;
      if (studio.kitCommon.voiceLayerSwitch != snap.voiceLayerSwitch) {
        return true;
      }
      final currentLayers = studio.layersForNote(snap.padMidiNote);
      for (var i = 0; i < 4; i++) {
        if (!_layerEquals(currentLayers[i], snap.layers[i])) return true;
        if (!_slotEquals(
          studio.samplerSlotFor(snap.padMidiNote, i),
          snap.samplerSlots[i],
        )) {
          return true;
        }
      }
    }
    return false;
  }

  void _refreshSnapshotsAsClean() {
    final notes = List<int>.from(_initialSnapshots.keys);
    _initialSnapshots.clear();
    for (final n in notes) {
      _initialSnapshots[n] = studio.captureZoneLayerSnapshot(n);
    }
    _ensureSnapshotCaptured(studio.selectedMidiNote);
  }

  Future<void> _saveAllTouchedZones({bool closeAfter = false}) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _syncStatus = 'Menyimpan perubahan Layer A–D & mengirim SysEx ke modul...';
    });
    String lastMsg = 'Perubahan Layer tersimpan.';
    for (final padNote in _initialSnapshots.keys) {
      lastMsg = await studio.saveZoneLayersToHardware(padNote);
    }
    _refreshSnapshotsAsClean();
    if (!mounted) return;
    setState(() {
      _saving = false;
      _syncStatus = lastMsg;
    });
    if (closeAfter) {
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
    }
  }

  Future<void> _discardAllChangesAndClose() async {
    for (final snap in _initialSnapshots.values) {
      await studio.restoreZoneLayerSnapshot(snap, syncToHardware: true);
    }
    if (!mounted) return;
    setState(() => _allowPop = true);
    Navigator.of(context).pop();
  }

  Future<void> _handleClosePressed() async {
    if (!_hasUnsavedChanges) {
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
      return;
    }
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DtxTouchColors.surface,
        title: const Row(
          children: <Widget>[
            Icon(Icons.save_outlined, color: DtxTouchColors.accentKitEdit),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Simpan Perubahan Layer Sound?',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: const Text(
          'Anda memiliki perubahan pada Layer A/B/C/D yang belum disimpan. '
          'Pilih Save untuk menyimpan & mengirim ke modul DTX700, Discard untuk '
          'membatalkan seluruh perubahan ke kondisi awal, atau Cancel untuk tetap di sini.',
          style: TextStyle(fontSize: 12.5),
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('layer_confirm_cancel'),
            onPressed: () => Navigator.of(ctx).pop('cancel'),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const Key('layer_confirm_discard'),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(ctx).pop('discard'),
            child: const Text('Discard'),
          ),
          FilledButton(
            key: const Key('layer_confirm_save'),
            onPressed: () => Navigator.of(ctx).pop('save'),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (!mounted || action == null || action == 'cancel') return;
    if (action == 'save') {
      await _saveAllTouchedZones(closeAfter: true);
    } else if (action == 'discard') {
      await _discardAllChangesAndClose();
    }
  }

  void _setVelocity(int v) {
    final clamped = v.clamp(1, 127);
    if (widget.qwerty != null) {
      widget.qwerty!.setKeyVelocity(clamped);
    } else {
      setState(() => _localTestVelocity = clamped);
    }
  }

  void _stepZone(int delta) {
    final idx = kAll36PadZones.indexWhere((z) => z.id == studio.selectedZoneId);
    final nextIdx = ((idx < 0 ? 0 : idx) + delta) % kAll36PadZones.length;
    final zone = kAll36PadZones[
        nextIdx < 0 ? nextIdx + kAll36PadZones.length : nextIdx];
    setState(() {
      studio.selectPadZone(zone);
      _ensureSnapshotCaptured(zone.defaultMidiNote);
    });
  }

  void _selectQuadrant(int idx) {
    setState(() {
      studio.selectVoiceLayer(idx);
    });
  }

  Future<void> _syncFromModule() async {
    if (_syncing) return;
    setState(() {
      _syncing = true;
      _syncStatus = 'Menarik konfigurasi Layer A–D via SysEx Bulk Request...';
    });
    final res = await studio.syncActiveKitFromModule(
      onProgress: (_, status) {
        if (mounted) setState(() => _syncStatus = status);
      },
    );
    if (!mounted) return;
    setState(() {
      _syncing = false;
      _syncStatus = res.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _mergedListenable,
      builder: (context, _) {
        final accent = DtxTouchColors.accentKitEdit;
        final layers = studio.layersForNote(studio.selectedMidiNote);
        final activeIdx = studio.activeLayerIndex.clamp(0, 3);
        final activeLayer = layers[activeIdx];
        const letters = <String>['A', 'B', 'C', 'D'];
        final padTitle = studio.padDisplayName(
          studio.selectedZone.id,
          fallback: studio.selectedZone.id,
        );
        final keyVel = _activeVelocity;

        final dirty = _hasUnsavedChanges;
        final sz = MediaQuery.sizeOf(context);
        final isLandscape = sz.width > sz.height && sz.width >= 600;
        final isCompactLandscape = isLandscape && sz.height < 620;

        return PopScope(
          canPop: _allowPop,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              _handleClosePressed();
            }
          },
          child: Column(
            children: <Widget>[
              // 1. Unified Compact Header: Title + < Pad/Zone > + (Landscape: Mode + Sync) + Save + Close X
              Padding(
                padding: EdgeInsets.fromLTRB(
                  10,
                  isCompactLandscape ? 4 : 8,
                  6,
                  isCompactLandscape ? 2 : 4,
                ),
                child: Row(
                  key: const Key('layer_modal_header_row'),
                  children: <Widget>[
                    Text(
                      'Layer Sound',
                      style: TextStyle(
                        fontSize: isCompactLandscape ? 12.5 : 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (studio.lockLayer) ...<Widget>[
                      const SizedBox(width: 4),
                      Container(
                        key: const Key('layer_locked_badge'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: DtxTouchColors.accentTriggerEdit
                              .withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: DtxTouchColors.accentTriggerEdit,
                          ),
                        ),
                        child: const Text(
                          'LOCKED',
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            color: DtxTouchColors.accentTriggerEdit,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 6),
                    Expanded(
                      child: Container(
                        height: isCompactLandscape ? 28 : 34,
                        decoration: BoxDecoration(
                          color: DtxTouchColors.bg,
                          borderRadius: BorderRadius.circular(8),
                          border:
                              Border.all(color: accent.withValues(alpha: 0.45)),
                        ),
                        child: Row(
                          children: <Widget>[
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 26,
                                minHeight: 26,
                              ),
                              onPressed: () => _stepZone(-1),
                              icon: Icon(
                                Icons.chevron_left,
                                size: isCompactLandscape ? 18 : 20,
                                color: accent,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                padTitle,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: isCompactLandscape ? 11.5 : 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: accent,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 26,
                                minHeight: 26,
                              ),
                              onPressed: () => _stepZone(1),
                              icon: Icon(
                                Icons.chevron_right,
                                size: isCompactLandscape ? 18 : 20,
                                color: accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (isLandscape) ...<Widget>[
                      const SizedBox(width: 6),
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity:
                              VisualDensity(horizontal: -4, vertical: -4),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          minimumSize: WidgetStatePropertyAll<Size>(Size(0, 26)),
                          padding: WidgetStatePropertyAll<EdgeInsets>(
                            EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          ),
                        ),
                        segments: const <ButtonSegment<String>>[
                          ButtonSegment<String>(
                            value: 'Stack',
                            label: Text('Stack', style: TextStyle(fontSize: 10)),
                          ),
                          ButtonSegment<String>(
                            value: 'Alternate',
                            label: Text(
                              'Alternate',
                              style: TextStyle(fontSize: 10),
                            ),
                          ),
                        ],
                        selected: <String>{studio.kitCommon.voiceLayerSwitch},
                        onSelectionChanged: (s) => studio.mutateParam(
                          () => studio.kitCommon.voiceLayerSwitch = s.first,
                          addrHi: 0x14,
                          addrMid: 0x00,
                          addrLo: 0x16,
                          data: <int>[s.first == 'Alternate' ? 1 : 0],
                          description: 'Layer Mode (${s.first})',
                        ),
                      ),
                      const SizedBox(width: 4),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          visualDensity:
                              const VisualDensity(horizontal: -3, vertical: -3),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 4,
                          ),
                        ),
                        onPressed: _syncing ? null : _syncFromModule,
                        icon: _syncing
                            ? const SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.sync_rounded, size: 13),
                        label: Text(
                          sz.width >= 1000
                              ? 'Sync from Module (Bulk Request)'
                              : 'Sync',
                          style: const TextStyle(fontSize: 10.5),
                        ),
                      ),
                    ],
                    const SizedBox(width: 4),
                    FilledButton.tonalIcon(
                      key: const Key('layer_modal_save_button'),
                      style: FilledButton.styleFrom(
                        visualDensity:
                            const VisualDensity(horizontal: -3, vertical: -3),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        backgroundColor: dirty
                            ? accent.withValues(alpha: 0.25)
                            : DtxTouchColors.surfaceElevated,
                        foregroundColor:
                            dirty ? accent : DtxTouchColors.textPrimary,
                      ),
                      onPressed: _saving ? null : () => _saveAllTouchedZones(),
                      icon: _saving
                          ? const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_rounded, size: 14),
                      label: Text(
                        dirty ? 'Save *' : 'Save',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('layer_modal_close_button'),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 30,
                        minHeight: 30,
                      ),
                      tooltip: dirty
                          ? 'Tutup (Konfirmasi Save / Discard)'
                          : 'Tutup Layer Sound',
                      onPressed: _handleClosePressed,
                      icon: const Icon(Icons.close, size: 19),
                    ),
                  ],
                ),
              ),

              // Portrait-only Mode Bar: Stack / Alternate + Sync from Module
              if (!isLandscape)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: <Widget>[
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        segments: const <ButtonSegment<String>>[
                          ButtonSegment<String>(
                            value: 'Stack',
                            label: Text('Stack', style: TextStyle(fontSize: 10.5)),
                          ),
                          ButtonSegment<String>(
                            value: 'Alternate',
                            label: Text(
                              'Alternate',
                              style: TextStyle(fontSize: 10.5),
                            ),
                          ),
                        ],
                        selected: <String>{studio.kitCommon.voiceLayerSwitch},
                        onSelectionChanged: (s) => studio.mutateParam(
                          () => studio.kitCommon.voiceLayerSwitch = s.first,
                          addrHi: 0x14,
                          addrMid: 0x00,
                          addrLo: 0x16,
                          data: <int>[s.first == 'Alternate' ? 1 : 0],
                          description: 'Layer Mode (${s.first})',
                        ),
                      ),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: _syncing ? null : _syncFromModule,
                        icon: _syncing
                            ? const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.sync_rounded, size: 14),
                        label: const Text(
                          'Sync from Module (Bulk Request)',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_syncStatus != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 2),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _syncStatus!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: accent.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                ),

              // 2. Unified Single-Row Velocity & Audition Bar (Landscape: Test | Stop | Slider | Soft | Med | Hard)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  10,
                  isCompactLandscape ? 1 : 2,
                  10,
                  isCompactLandscape ? 3 : 5,
                ),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: isCompactLandscape ? 3 : 5,
                  ),
                  decoration: BoxDecoration(
                    color: DtxTouchColors.bg,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: accent.withValues(alpha: 0.35)),
                  ),
                  child: isLandscape
                      ? Row(
                          key: const Key('layer_modal_landscape_vel_row'),
                          children: <Widget>[
                            FilledButton.tonalIcon(
                              key: const Key('layer_modal_test_btn'),
                              style: FilledButton.styleFrom(
                                visualDensity: const VisualDensity(
                                  horizontal: -3,
                                  vertical: -3,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 4,
                                ),
                              ),
                              onPressed: () => studio.triggerPadZone(
                                studio.selectedZone,
                                keyVel,
                              ),
                              icon: const Icon(Icons.play_arrow_rounded, size: 14),
                              label: const Text(
                                'Test',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            OutlinedButton.icon(
                              key: const Key('layer_modal_stop_btn'),
                              style: OutlinedButton.styleFrom(
                                visualDensity: const VisualDensity(
                                  horizontal: -3,
                                  vertical: -3,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 4,
                                ),
                                foregroundColor: Colors.redAccent,
                                side: BorderSide(
                                  color: Colors.redAccent.withValues(alpha: 0.6),
                                ),
                              ),
                              onPressed: studio.stopAllAudition,
                              icon: const Icon(Icons.stop_rounded, size: 14),
                              label: const Text(
                                'Stop',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isCompactLandscape
                                  ? 'Vel $keyVel'
                                  : 'Key Velocity: $keyVel',
                              style: TextStyle(
                                fontSize: isCompactLandscape ? 10.5 : 11.5,
                                fontWeight: FontWeight.w800,
                                color: accent,
                              ),
                            ),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 3.5,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 6,
                                  ),
                                  overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 11,
                                  ),
                                ),
                                child: Slider(
                                  key: const Key('layer_modal_velocity_slider'),
                                  value: keyVel.toDouble(),
                                  min: 1,
                                  max: 127,
                                  activeColor: accent,
                                  onChanged: (v) => _setVelocity(v.round()),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            for (final preset in isCompactLandscape
                                ? const <(String, int)>[
                                    ('Soft', 45),
                                    ('Med', 90),
                                    ('Hard', 127),
                                  ]
                                : const <(String, int)>[
                                    ('Soft 45', 45),
                                    ('Med 90', 90),
                                    ('Hard 127', 127),
                                  ]) ...<Widget>[
                              InkWell(
                                onTap: () => _setVelocity(preset.$2),
                                borderRadius: BorderRadius.circular(5),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: keyVel == preset.$2
                                        ? accent.withValues(alpha: 0.24)
                                        : DtxTouchColors.surface,
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(
                                      color: keyVel == preset.$2
                                          ? accent
                                          : DtxTouchColors.border,
                                    ),
                                  ),
                                  child: Text(
                                    preset.$1,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: keyVel == preset.$2
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: keyVel == preset.$2
                                          ? accent
                                          : DtxTouchColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                              if (preset.$1 != 'Hard') const SizedBox(width: 3),
                            ],
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Icon(Icons.speed_rounded, size: 14, color: accent),
                                const SizedBox(width: 5),
                                Text(
                                  'Key Velocity: $keyVel',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: accent,
                                  ),
                                ),
                                const Spacer(),
                                FilledButton.tonalIcon(
                                  key: const Key('layer_modal_test_btn'),
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding:
                                        const EdgeInsets.symmetric(horizontal: 7),
                                  ),
                                  onPressed: () => studio.triggerPadZone(
                                    studio.selectedZone,
                                    keyVel,
                                  ),
                                  icon: const Icon(Icons.play_arrow_rounded, size: 14),
                                  label: Text(
                                    'Test ($keyVel)',
                                    style: const TextStyle(fontSize: 10.5),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                OutlinedButton(
                                  key: const Key('layer_modal_stop_btn'),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding:
                                        const EdgeInsets.symmetric(horizontal: 7),
                                    foregroundColor: Colors.redAccent,
                                  ),
                                  onPressed: studio.stopAllAudition,
                                  child: const Text(
                                    'Stop',
                                    style: TextStyle(fontSize: 10.5),
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 4,
                                      thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 7,
                                      ),
                                      overlayShape: const RoundSliderOverlayShape(
                                        overlayRadius: 12,
                                      ),
                                    ),
                                    child: Slider(
                                      key: const Key('layer_modal_velocity_slider'),
                                      value: keyVel.toDouble(),
                                      min: 1,
                                      max: 127,
                                      activeColor: accent,
                                      onChanged: (v) => _setVelocity(v.round()),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                for (final preset in const <(String, int)>[
                                  ('Soft', 45),
                                  ('Med', 90),
                                  ('Hard', 127),
                                ]) ...<Widget>[
                                  InkWell(
                                    onTap: () => _setVelocity(preset.$2),
                                    borderRadius: BorderRadius.circular(5),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: keyVel == preset.$2
                                            ? accent.withValues(alpha: 0.24)
                                            : DtxTouchColors.surface,
                                        borderRadius: BorderRadius.circular(5),
                                        border: Border.all(
                                          color: keyVel == preset.$2
                                              ? accent
                                              : DtxTouchColors.border,
                                        ),
                                      ),
                                      child: Text(
                                        preset.$1,
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: keyVel == preset.$2
                                              ? FontWeight.w800
                                              : FontWeight.w500,
                                          color: keyVel == preset.$2
                                              ? accent
                                              : DtxTouchColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (preset.$1 != 'Hard')
                                    const SizedBox(width: 3),
                                ],
                              ],
                            ),
                          ],
                        ),
                ),
              ),

              // 3. Layer Quadrants: 4-Column Horizontal Row on Landscape, 2x2 Grid on Portrait
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    isCompactLandscape ? 3 : 6,
                    10,
                    14,
                  ),
                  child: Column(
                    children: <Widget>[
                      GridView.builder(
                        key: const Key('layer_quadrants_grid'),
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: isLandscape ? 4 : 2,
                          crossAxisSpacing: isCompactLandscape ? 6 : 10,
                          mainAxisSpacing: isCompactLandscape ? 6 : 10,
                          mainAxisExtent: isCompactLandscape ? 104 : 124,
                        ),
                        itemCount: 4,
                      itemBuilder: (context, idx) {
                        final l = layers[idx];
                        final selected = idx == activeIdx;
                        final flashing = studio.isLayerFlashing(
                          idx,
                          midiNote: studio.selectedMidiNote,
                        );
                        final catIdx = l.voice.voiceCategory
                            .clamp(0, kVoiceCategories.length - 1);
                        final catName = kVoiceCategories[catIdx];
                        final slot = studio.samplerSlotFor(
                          studio.selectedMidiNote,
                          idx,
                        );
                        final isExt =
                            slot.soundSource == PadSoundSource.externalSampler;
                        final isHybrid =
                            slot.soundSource == PadSoundSource.hybrid;
                        final voiceLabel = isExt && slot.hasWav
                            ? slot.wavFileName
                            : studio.formatVoiceLabel(
                                catIdx,
                                l.voice.voiceNumber,
                              );
                        final subCatLabel = isExt
                            ? 'EXT WAV${slot.formatBadge != null ? ' · ${slot.formatBadge}' : ''}'
                            : isHybrid
                                ? 'HYBRID · $catName + WAV'
                                : catName;
                        return Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: Key('layer_quadrant_$idx'),
                            onTap: () => _selectQuadrant(idx),
                            borderRadius: BorderRadius.circular(14),
                            splashColor: accent.withValues(alpha: 0.25),
                            child: AnimatedContainer(
                            duration: const Duration(milliseconds: 90),
                            padding: EdgeInsets.all(isCompactLandscape ? 7 : 10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: flashing
                                    ? <Color>[
                                        accent.withValues(alpha: 0.72),
                                        const Color(0xFF007EA7),
                                      ]
                                    : l.enabled
                                        ? <Color>[
                                            selected
                                                ? const Color(0xFF005C78)
                                                : const Color(0xFF18364A),
                                            selected
                                                ? const Color(0xFF00A7CC)
                                                    .withValues(alpha: 0.42)
                                                : const Color(0xFF1E2632),
                                          ]
                                        : <Color>[
                                            DtxTouchColors.bg,
                                            DtxTouchColors.surfaceElevated,
                                          ],
                              ),
                              boxShadow: flashing
                                  ? <BoxShadow>[
                                      BoxShadow(
                                        color: accent.withValues(alpha: 0.65),
                                        blurRadius: 14,
                                        spreadRadius: 1,
                                      ),
                                    ]
                                  : null,
                              border: Border.all(
                                width: flashing
                                    ? 2.8
                                    : (selected ? 2.2 : 1.1),
                                color: flashing
                                    ? Colors.white
                                    : selected
                                        ? accent
                                        : l.enabled
                                            ? accent.withValues(alpha: 0.4)
                                            : DtxTouchColors.border,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Container(
                                      width: isCompactLandscape ? 21 : 25,
                                      height: isCompactLandscape ? 21 : 25,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? accent
                                            : accent.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        letters[idx],
                                        style: TextStyle(
                                          fontSize: isCompactLandscape ? 11.5 : 13.5,
                                          fontWeight: FontWeight.w900,
                                          color: selected
                                              ? const Color(0xFF0A1014)
                                              : accent,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        'Lvl ${l.voice.volume}',
                                        textAlign: TextAlign.right,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: isCompactLandscape ? 10.5 : 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: l.enabled
                                              ? accent
                                              : DtxTouchColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    SizedBox(
                                      width: isCompactLandscape ? 36 : 42,
                                      height: 20,
                                      child: Transform.scale(
                                        scale: isCompactLandscape ? 0.60 : 0.70,
                                        child: Switch(
                                          value: l.enabled,
                                          onChanged: (en) {
                                            studio.selectVoiceLayer(idx);
                                            studio.updateActiveLayer(
                                              l.copyWith(enabled: en),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const Spacer(),
                                Text(
                                  subCatLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: isCompactLandscape ? 9.2 : 10.5,
                                    fontWeight: (isExt || isHybrid)
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                    color: (isExt || isHybrid)
                                        ? DtxTouchColors.accentDetails
                                        : DtxTouchColors.textSecondary,
                                  ),
                                ),
                                Text(
                                  voiceLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: isCompactLandscape ? 11 : 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: l.enabled
                                        ? DtxTouchColors.textPrimary
                                        : DtxTouchColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        'Note ${idx + 1}: ${formatDtxMidiAssignNote(l.midiAssignNoteValue)} · Vel ${l.minVelocity}–${l.maxVelocity}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 9.8,
                                          color: DtxTouchColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Material(
                                      color: Colors.black.withValues(alpha: 0.35),
                                      borderRadius: BorderRadius.circular(6),
                                      clipBehavior: Clip.antiAlias,
                                      child: InkWell(
                                        key: Key('layer_select_voice_$idx'),
                                        onTap: () {
                                          _selectQuadrant(idx);
                                          showInstSelectionSheet(
                                            context,
                                            studio: studio,
                                            layerIndex: idx,
                                          );
                                        },
                                        child: Padding(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: isCompactLandscape ? 5 : 6,
                                            vertical: 2.5,
                                          ),
                                          child: Text(
                                            isCompactLandscape
                                                ? 'Voice'
                                                : 'Select Voice',
                                            style: TextStyle(
                                              fontSize: isCompactLandscape ? 9.2 : 10,
                                              fontWeight: FontWeight.w700,
                                              color: accent,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),

                    // Active Layer Quick Precision Controls
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: DtxTouchColors.bg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: DtxTouchColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            alignment: WrapAlignment.spaceBetween,
                            children: <Widget>[
                              Text(
                                'Edit ${kVoiceLayerNames[activeIdx]} (Note ${activeIdx + 1}: ${formatDtxMidiAssignNote(activeLayer.midiAssignNoteValue)}) — ${studio.activeVoiceLabel}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: accent,
                                ),
                              ),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: <Widget>[
                                  OutlinedButton.icon(
                                    key: const Key(
                                      'layer_open_occupancy_board_button',
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: () => showMidiNoteOccupancyDialog(
                                      context,
                                      studio: studio,
                                      padMidiNote: studio.selectedMidiNote,
                                      layerIndex: activeIdx,
                                      accentColor: accent,
                                    ),
                                    icon: const Icon(
                                      Icons.grid_on_rounded,
                                      size: 14,
                                    ),
                                    label: const Text(
                                      'Peta Note (0–127)',
                                      style: TextStyle(fontSize: 11),
                                    ),
                                  ),
                                  FilledButton.tonalIcon(
                                    style: FilledButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: () => showInstSelectionSheet(
                                      context,
                                      studio: studio,
                                      layerIndex: activeIdx,
                                    ),
                                    icon: const Icon(
                                      Icons.library_music,
                                      size: 15,
                                    ),
                                    label: const Text('Inst Selection'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          // Sound Source Selector: Module Internal / External App Sampler / Hybrid
                          Builder(
                            builder: (context) {
                              final activeSlot = studio.samplerSlotFor(
                                studio.selectedMidiNote,
                                activeIdx,
                              );
                              final usesExt = activeSlot.soundSource !=
                                  PadSoundSource.moduleInternal;
                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: DtxTouchColors.surface,
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: usesExt
                                        ? DtxTouchColors.accentDetails
                                            .withValues(alpha: 0.6)
                                        : DtxTouchColors.border,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    const Text(
                                      'Sumber Suara Layer (Sound Source)',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: DtxTouchColors.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    SegmentedButton<PadSoundSource>(
                                      key: const Key(
                                        'layer_sound_source_selector',
                                      ),
                                      showSelectedIcon: false,
                                      style: const ButtonStyle(
                                        visualDensity: VisualDensity.compact,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      segments: const <ButtonSegment<
                                          PadSoundSource>>[
                                        ButtonSegment<PadSoundSource>(
                                          value: PadSoundSource.moduleInternal,
                                          label: Text(
                                            'Module Internal',
                                            style: TextStyle(fontSize: 10.5),
                                          ),
                                        ),
                                        ButtonSegment<PadSoundSource>(
                                          value: PadSoundSource.externalSampler,
                                          label: Text(
                                            'External WAV',
                                            style: TextStyle(fontSize: 10.5),
                                          ),
                                        ),
                                        ButtonSegment<PadSoundSource>(
                                          value: PadSoundSource.hybrid,
                                          label: Text(
                                            'Hybrid',
                                            style: TextStyle(fontSize: 10.5),
                                          ),
                                        ),
                                      ],
                                      selected: <PadSoundSource>{
                                        activeSlot.soundSource,
                                      },
                                      onSelectionChanged: (s) =>
                                          studio.setLayerSoundSource(
                                        s.first,
                                        midiNote: studio.selectedMidiNote,
                                        layerIndex: activeIdx,
                                      ),
                                    ),
                                    if (usesExt) ...<Widget>[
                                      const SizedBox(height: 8),
                                      Row(
                                        children: <Widget>[
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: <Widget>[
                                                Text(
                                                  activeSlot.wavFileName,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                if (activeSlot.formatBadge !=
                                                    null)
                                                  Text(
                                                    activeSlot.formatBadge!,
                                                    style: const TextStyle(
                                                      fontSize: 10,
                                                      color: DtxTouchColors
                                                          .textSecondary,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          FilledButton.tonalIcon(
                                            key: const Key(
                                              'layer_browse_wav_button',
                                            ),
                                            style: FilledButton.styleFrom(
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            onPressed: () async {
                                              final picked =
                                                  await showExternalWavBrowserDialog(
                                                context,
                                                initialPath:
                                                    activeSlot.wavFilePath,
                                              );
                                              if (picked != null && mounted) {
                                                await studio
                                                    .assignExternalWavToLayer(
                                                  picked,
                                                  midiNote:
                                                      studio.selectedMidiNote,
                                                  layerIndex: activeIdx,
                                                  switchSourceTo:
                                                      activeSlot.soundSource,
                                                );
                                              }
                                            },
                                            icon: const Icon(
                                              Icons.audio_file_outlined,
                                              size: 14,
                                            ),
                                            label: const Text(
                                              'Browse WAV File',
                                              style: TextStyle(fontSize: 11),
                                            ),
                                          ),
                                          if (activeSlot.hasWav)
                                            IconButton(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              tooltip: 'Audition WAV',
                                              onPressed: () => studio
                                                  .auditionExternalWavLayer(
                                                midiNote:
                                                    studio.selectedMidiNote,
                                                layerIndex: activeIdx,
                                                velocity: keyVel,
                                              ),
                                              icon: Icon(
                                                Icons.play_arrow_rounded,
                                                color: accent,
                                                size: 18,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: <Widget>[
                                          Expanded(
                                            child: DropdownButtonFormField<int>(
                                              value: activeSlot.muteGroup
                                                  .clamp(0, 10),
                                              isExpanded: true,
                                              decoration: const InputDecoration(
                                                isDense: true,
                                                labelText:
                                                    'Mute / Alternate Group',
                                                border: OutlineInputBorder(),
                                              ),
                                              items: <DropdownMenuItem<int>>[
                                                for (var g = 0;
                                                    g <
                                                        ExternalWavSamplerController
                                                            .kMuteGroupLabels
                                                            .length;
                                                    g++)
                                                  DropdownMenuItem<int>(
                                                    value: g,
                                                    child: Text(
                                                      ExternalWavSamplerController
                                                          .kMuteGroupLabels[g],
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                              onChanged: (v) {
                                                if (v != null) {
                                                  studio.setLayerMuteGroup(
                                                    v,
                                                    midiNote:
                                                        studio.selectedMidiNote,
                                                    layerIndex: activeIdx,
                                                  );
                                                }
                                              },
                                            ),
                                          ),
                                          if (activeSlot.soundSource ==
                                              PadSoundSource
                                                  .externalSampler) ...<Widget>[
                                            const SizedBox(width: 8),
                                            Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.end,
                                              children: <Widget>[
                                                const Text(
                                                  'Mute Module Voice',
                                                  style:
                                                      TextStyle(fontSize: 10),
                                                ),
                                                Switch(
                                                  key: const Key(
                                                    'layer_mute_module_voice_switch',
                                                  ),
                                                  value: activeSlot
                                                      .muteModuleVoice,
                                                  onChanged: (v) => studio
                                                      .setLayerMuteModuleVoice(
                                                    v,
                                                    midiNote:
                                                        studio.selectedMidiNote,
                                                    layerIndex: activeIdx,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                          DtxHorizontalBarControl(
                            label: 'Layer Volume',
                            value: activeLayer.voice.volume.toDouble(),
                            min: 0,
                            max: 127,
                            defaultValue: 100,
                            accentColor: accent,
                            onChanged: (v) => studio.updateActiveVoice(
                              activeLayer.voice.copyWith(volume: v.round()),
                              sysexOffset: 0x03,
                              sysexData: <int>[v.round()],
                              description: 'Layer Volume',
                            ),
                          ),
                          DtxHorizontalBarControl(
                            label: 'Layer Tuning',
                            value: activeLayer.voice.tune,
                            min: -24.0,
                            max: 24.0,
                            defaultValue: 0.0,
                            decimals: 2,
                            valueText: activeLayer.voice.tuneLabel,
                            accentColor: accent,
                            onChanged: (v) {
                              final raw =
                                  ((v * 100).round() + 2400).clamp(0, 4800);
                              studio.updateActiveVoice(
                                activeLayer.voice.copyWith(tune: v),
                                sysexOffset: 0x08,
                                sysexData: <int>[(raw >> 7) & 0x7F, raw & 0x7F],
                                description: 'Layer Tune',
                              );
                            },
                          ),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: DtxHorizontalBarControl(
                                  label: 'Min Vel',
                                  value: activeLayer.minVelocity.toDouble(),
                                  min: 1,
                                  max: 127,
                                  defaultValue: 1,
                                  accentColor: accent,
                                  onChanged: (v) => studio.updateActiveLayer(
                                    activeLayer.copyWith(
                                      minVelocity: v
                                          .round()
                                          .clamp(1, activeLayer.maxVelocity),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DtxHorizontalBarControl(
                                  label: 'Max Vel',
                                  value: activeLayer.maxVelocity.toDouble(),
                                  min: 1,
                                  max: 127,
                                  defaultValue: 127,
                                  accentColor: accent,
                                  onChanged: (v) => studio.updateActiveLayer(
                                    activeLayer.copyWith(
                                      maxVelocity: v
                                          .round()
                                          .clamp(activeLayer.minVelocity, 127),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          ),
        );
      },
    );
  }
}
