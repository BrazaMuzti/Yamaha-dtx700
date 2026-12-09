// Authentic Yamaha DTX700 `Kit -> Pad Song / Phrase Trigger` Panel
// Features:
//   - Permanent Embedded Transport Bar (Play / Stop / Rec)
//   - Master Controls: `Aktifkan Semua Pad` (with confirmation),
//     `Matikan Semua Pad` (stops playback & resets all pads to pure drum mode),
//     and live status badge `Aktif: X / 15 Pad`
//   - Isolated single-trigger `Test` & `Stop Test` (NEVER mutates pad enabled
//     flag and cancels preview timers automatically on Stop Test or page exit!)

import 'package:dtx700_app/core/dtx700_data_list.dart';
import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';
import 'embedded_transport_bar.dart';
import 'param_controls.dart';
import 'rotary_controls.dart';
import 'studio_widgets.dart';

class PadSongPanel extends StatefulWidget {
  const PadSongPanel({
    super.key,
    required this.studio,
    this.accentColor,
  });

  final Dtx700StudioController studio;
  final Color? accentColor;

  @override
  State<PadSongPanel> createState() => _PadSongPanelState();
}

class _PadSongPanelState extends State<PadSongPanel> {
  static const List<String> _playModes = <String>[
    'Play',
    'Chase',
    'Cutoff',
    'Repeat',
  ];

  @override
  void dispose() {
    // Automatically halt any active Pad Song Test & cancel timers upon leaving page!
    if (widget.studio.padSongTestActive) {
      widget.studio.stopPadSongTest(notify: false);
    }
    super.dispose();
  }

  Future<void> _confirmEnableAllPads() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('pad_song_enable_all_confirm_dialog'),
        backgroundColor: DtxTouchColors.surface,
        title: const Row(
          children: <Widget>[
            Icon(Icons.playlist_add_check_rounded,
                color: DtxTouchColors.accentDetails),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Aktifkan Pad Song di Semua 15 Pad?',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: const Text(
          'Semua 15 pad utama (fisik & QWERTY) akan diaktifkan untuk memicu Pad Song / Phrase masing-masing saat dipukul. Lanjutkan?',
          style: TextStyle(fontSize: 12.5),
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('pad_song_enable_all_cancel'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            key: const Key('pad_song_enable_all_confirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Aktifkan Semua Pad'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    widget.studio.setAllPadSongsEnabled(true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Pad Song diaktifkan pada seluruh 15 pad utama.'),
      ),
    );
  }

  void _disableAllPads() {
    widget.studio.setAllPadSongsEnabled(false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Semua Pad Song dinonaktifkan (0 / 15) & pemutaran dihentikan (0xFC).',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio;
    final accent = widget.accentColor ?? DtxTouchColors.accentDetails;

    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) {
        final selectedZone = studio.selectedZone;
        final activeCfg = studio.padSongForZone(selectedZone.id);
        final activeCount = studio.enabledPadSongCount;
        final totalPads = Dtx700StudioController.kPadSongMainZoneIds.length;
        final isTesting = studio.padSongTestActive;

        return ListView(
          padding: const EdgeInsets.fromLTRB(0, 0, 0, 24),
          children: <Widget>[
            // Permanent Embedded Transport Bar (Play / Stop / Rec)
            EmbeddedTransportBar(studio: studio, accentColor: accent),

            // Master Global Pad Song Control Bar (Aktif: X / 15 Pad + Enable All / Disable All)
            Container(
              key: const Key('pad_song_master_bar'),
              margin: const EdgeInsets.fromLTRB(12, 2, 12, 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: DtxTouchColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: activeCount > 0
                      ? Colors.amber.withValues(alpha: 0.6)
                      : DtxTouchColors.border,
                ),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        key: const Key('pad_song_active_counter'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: (activeCount > 0
                                  ? Colors.amber
                                  : DtxTouchColors.connectedGreen)
                              .withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: activeCount > 0
                                ? Colors.amber
                                : DtxTouchColors.connectedGreen,
                          ),
                        ),
                        child: Text(
                          'Aktif: $activeCount / $totalPads Pad',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: activeCount > 0
                                ? Colors.amber
                                : DtxTouchColors.connectedGreen,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        activeCount == 0
                            ? 'Semua pad dalam mode drum normal'
                            : '$activeCount pad terikat Pad Song',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: DtxTouchColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      FilledButton.tonalIcon(
                        key: const Key('pad_song_enable_all_btn'),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: _confirmEnableAllPads,
                        icon: const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 16,
                        ),
                        label: const Text(
                          'Aktifkan Semua Pad',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        key: const Key('pad_song_disable_all_btn'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: Colors.redAccent,
                          side: BorderSide(
                            color: Colors.redAccent.withValues(alpha: 0.65),
                          ),
                        ),
                        onPressed: _disableAllPads,
                        icon: const Icon(Icons.block_rounded, size: 16),
                        label: const Text(
                          'Matikan Semua Pad',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
              child: SectionCard(
                title: 'Kit · Pad Song / Phrase Trigger',
                subtitle:
                    'Simulasi Test terisolasi (tidak mengubah status aktif pad maupun memicu QWERTY berjalan sendiri) · SysEx 0x14 0x15',
                icon: Icons.playlist_play_rounded,
                trailing: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    FilledButton.tonalIcon(
                      key: const Key('pad_song_test_btn'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: isTesting
                            ? DtxTouchColors.connectedGreen
                                .withValues(alpha: 0.25)
                            : null,
                      ),
                      onPressed: () =>
                          studio.testTriggerPadSong(selectedZone.id),
                      icon: const Icon(Icons.play_arrow_rounded, size: 16),
                      label: Text(
                        isTesting
                            ? 'Testing ${studio.padDisplayName(selectedZone.id)}...'
                            : 'Test ${studio.padDisplayName(selectedZone.id)}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('pad_song_stop_test_btn'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: Colors.redAccent,
                        side: BorderSide(
                          color: Colors.redAccent.withValues(alpha: 0.65),
                        ),
                      ),
                      onPressed: studio.stopPadSongTest,
                      icon: const Icon(Icons.stop_rounded, size: 16),
                      label: const Text(
                        'Stop Test',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // Quick Pad Selector Strip (15 Main Pads)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final id
                            in Dtx700StudioController.kPadSongMainZoneIds)
                          Builder(
                            builder: (_) {
                              final z = findPadZoneById(id);
                              final cfg = studio.padSongForZone(id);
                              final isSel = selectedZone.id == id;
                              return ChoiceChip(
                                key: Key('pad_song_chip_$id'),
                                visualDensity: VisualDensity.compact,
                                selected: isSel,
                                selectedColor: accent.withValues(alpha: 0.25),
                                avatar: cfg.enabled
                                    ? Icon(
                                        Icons.music_note_rounded,
                                        size: 13,
                                        color: accent,
                                      )
                                    : null,
                                label: Text(
                                  cfg.enabled
                                      ? '${studio.padDisplayName(id)} (S${cfg.songNumber.toString().padLeft(2, '0')})'
                                      : studio.padDisplayName(id),
                                  style: const TextStyle(fontSize: 11),
                                ),
                                onSelected: (_) => studio.selectPadZone(z),
                              );
                            },
                          ),
                      ],
                    ),
                    const Divider(height: 18),

                    // Active Pad Song Editor
                    SwitchListTile(
                      key: const Key('pad_song_enable_switch'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Aktifkan Pad Song pada ${studio.padDisplayName(selectedZone.id)}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      subtitle: const Text(
                        'Hanya jika sakelar ini ON, pukulan pad fisik/QWERTY akan memicu Song terpilih',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: activeCfg.enabled,
                      onChanged: (v) => studio.updatePadSongForZone(
                        selectedZone.id,
                        enabled: v,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: <Widget>[
                        ParamDropdownRow<int>(
                          label: 'Song (01–63)',
                          value: activeCfg.songNumber.clamp(1, 63),
                          items: kDtxSongList.map((s) => s.number).toList(),
                          itemLabel: (n) {
                            final entry = kDtxSongList.firstWhere(
                              (e) => e.number == n,
                              orElse: () => kDtxSongList.first,
                            );
                            return entry.formatted;
                          },
                          width: 245,
                          onChanged: (v) => studio.updatePadSongForZone(
                            selectedZone.id,
                            songNumber: v,
                          ),
                        ),
                        ParamDropdownRow<String>(
                          label: 'Play Mode',
                          value: _playModes.contains(activeCfg.playMode)
                              ? activeCfg.playMode
                              : 'Play',
                          items: _playModes,
                          width: 155,
                          onChanged: (v) => studio.updatePadSongForZone(
                            selectedZone.id,
                            playMode: v,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    DtxHorizontalBarControl(
                      label: 'Pad Song Volume',
                      value: activeCfg.volume.toDouble(),
                      min: 0,
                      max: 127,
                      defaultValue: 100,
                      accentColor: accent,
                      onChanged: (v) => studio.updatePadSongForZone(
                        selectedZone.id,
                        volume: v.round(),
                      ),
                    ),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Velocity Switch (Hanya terpicu jika pukulan ≥ 48)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: const Text(
                        'Mencegah pemicu frasa tidak sengaja saat pukulan ghost-note pelan',
                        style: TextStyle(fontSize: 11),
                      ),
                      value: activeCfg.velocitySwitch,
                      onChanged: (v) => studio.updatePadSongForZone(
                        selectedZone.id,
                        velocitySwitch: v,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
