// Minimalist Ergonomic Drum Kit Visual Mode (Android Touch, Linux & Windows)
//
// Spatial Layout:
//   1. Top External Pads (horizontal rectangular pads):
//        Pad 10 | Pad 11 | Pad 12 / HHKick | Ext (Pad11Rm1)
//   2. Main Drum Kit Arrangement (left to right):
//        - Upper Arc : Crash 1 (top-left), Ride (top-right)
//        - Mid Row   : Tom 1 (mid-left), Tom 2 (mid-right)
//        - Lower Row : Hi-Hat (bottom-left w/ Open/Close/Foot/Splash),
//                      Snare (bottom-center w/ Head/OpenRim/ClosedRim),
//                      Kick (bottom-most center w/ Kick Drum Pedal silhouette!),
//                      Tom 3 (bottom-right), Crash 2 (right)
//   3. Bottom External Pads (horizontal rectangular pads):
//        Click Trigger | FX Toggle | Song Trigger
//   4. Quick Voice Navigation Bar below the Drum Kit:
//        Prev (<) | Active Voice Name | Next (>) | Favorite (★) | Auto-Next Timer (2s/3s/5s)

import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../models/qwerty_mapping.dart';
import '../theme/dtx_touch_theme.dart';
import 'inst_selection_sheet.dart';
import 'interactive_drum_pads.dart';

/// Reusable dialog to rename any DTX700 Pad independently for the active
/// Preset Kit (`P001–P050`) or User Kit (`U01–U60`).
Future<void> showRenamePadDialog(
  BuildContext context, {
  required Dtx700StudioController studio,
  required DtxPadZone zone,
  String? fallbackLabel,
}) async {
  final current = studio.padDisplayName(
    zone.id,
    fallback: fallbackLabel ?? zone.id,
  );
  final ctrl = TextEditingController(text: current);
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Rename Pad (${zone.id})'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Kit aktif: ${studio.activeKitDisplayLabel} (${studio.activeKitStorageKey})',
            style: const TextStyle(
              fontSize: 11.5,
              color: DtxTouchColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: ctrl,
            autofocus: true,
            maxLength: 24,
            decoration: const InputDecoration(
              labelText: 'Nama Pad Custom (per Kit)',
              hintText: 'Contoh: Kendang Kempul / Snare Utama',
              isDense: true,
            ),
            onSubmitted: (v) => Navigator.of(ctx).pop(v),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(''),
          child: const Text('Reset Default'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(ctrl.text),
          child: const Text('Simpan'),
        ),
      ],
    ),
  );
  ctrl.dispose();
  if (result != null) {
    studio.renamePadForActiveKit(zone.id, result);
  }
}

class DrumKitVisualView extends StatelessWidget {
  const DrumKitVisualView({
    super.key,
    required this.studio,
    this.qwerty,
    this.onSecondaryTapZone,
    this.compact = false,
    this.accentColor,
    this.showVoiceNavBar = true,
  });

  final Dtx700StudioController studio;
  final QwertyMappingController? qwerty;
  final void Function(DtxPadZone zone, Offset globalPosition)? onSecondaryTapZone;
  final bool compact;
  final Color? accentColor;
  final bool showVoiceNavBar;

  @override
  Widget build(BuildContext context) {
    final listenables = <Listenable>[
      studio,
      if (qwerty != null) qwerty!,
    ];

    return ListenableBuilder(
      listenable: Listenable.merge(listenables),
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final activeAccent = accentColor ?? scheme.primary;

        return LayoutBuilder(
          builder: (context, constraints) {
            final availW = constraints.maxWidth.isFinite && constraints.maxWidth > 0
                ? constraints.maxWidth
                : 380.0;
            final isNarrow = availW < 520;
            final padScale = compact ? 0.82 : (isNarrow ? 0.78 : 0.96);
            final topDiam = ((availW - (isNarrow ? 28 : 48)) / 4.0)
                .clamp(50.0, compact ? 74.0 : 86.0);
            final botDiam = ((availW - (isNarrow ? 30 : 54)) / 5.0)
                .clamp(46.0, compact ? 70.0 : 82.0);
            final kickScale = (botDiam / 74.0).clamp(0.62, padScale);

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // 1. TOP EXTERNAL PADS — Always 1 aligned row: Pad10 | Pad11 | Pad12 | Ext Rim
                Row(
                  key: const Key('drum_visual_ext_row'),
                  children: <Widget>[
                    Expanded(
                      child: _ExternalRectPad(
                        label: isNarrow ? 'Pad10' : 'Pad 10',
                        zone: findPadZoneById('Pad10'),
                        studio: studio,
                        qwerty: qwerty,
                        onSecondaryTap: onSecondaryTapZone,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _ExternalRectPad(
                        label: isNarrow ? 'Pad11' : 'Pad 11',
                        zone: findPadZoneById('Pad11Hd'),
                        studio: studio,
                        qwerty: qwerty,
                        onSecondaryTap: onSecondaryTapZone,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _ExternalRectPad(
                        label: isNarrow ? 'Pad12' : 'Pad 12 / HHKick',
                        zone: findPadZoneById('HHKick'),
                        studio: studio,
                        qwerty: qwerty,
                        onSecondaryTap: onSecondaryTapZone,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _ExternalRectPad(
                        label: 'Ext Rim',
                        zone: findPadZoneById('Pad11Rm1'),
                        studio: studio,
                        qwerty: qwerty,
                        onSecondaryTap: onSecondaryTapZone,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // 2. COMPACT ALIGNED DRUM KIT CANVAS
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isNarrow ? 5 : (compact ? 6 : 10),
                    vertical: isNarrow ? 6 : (compact ? 6 : 10),
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      // Top Row (All Platforms): Crash 1 | Tom 1 | Tom 2 | Ride — ALWAYS 1 neat row!
                      Row(
                        key: const Key('drum_visual_top_row'),
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: <Widget>[
                          Expanded(
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: _CircularDrumPad(
                                  title: 'Crash 1',
                                  diameter: topDiam,
                                  isCymbal: true,
                                  accentColor: const Color(0xFFD4A24C),
                                  zones: <DtxPadZone>[
                                    findPadZoneById('Crash1Bw'),
                                    findPadZoneById('Crash1Eg'),
                                    findPadZoneById('Crash1Cp'),
                                  ],
                                  zoneLabels: const <String>['Bow', 'Edge', 'Cup'],
                                  studio: studio,
                                  qwerty: qwerty,
                                  onSecondaryTap: onSecondaryTapZone,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: _CircularDrumPad(
                                  title: 'Tom 1',
                                  diameter: topDiam * 0.94,
                                  accentColor: scheme.primary,
                                  zones: <DtxPadZone>[
                                    findPadZoneById('Tom1Hd'),
                                    findPadZoneById('Tom1Rm1'),
                                    findPadZoneById('Tom1Rm2'),
                                  ],
                                  zoneLabels: const <String>['Hd', 'R1', 'R2'],
                                  studio: studio,
                                  qwerty: qwerty,
                                  onSecondaryTap: onSecondaryTapZone,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: _CircularDrumPad(
                                  title: 'Tom 2',
                                  diameter: topDiam * 0.96,
                                  accentColor: scheme.primary,
                                  zones: <DtxPadZone>[
                                    findPadZoneById('Tom2Hd'),
                                    findPadZoneById('Tom2Rm1'),
                                    findPadZoneById('Tom2Rm2'),
                                  ],
                                  zoneLabels: const <String>['Hd', 'R1', 'R2'],
                                  studio: studio,
                                  qwerty: qwerty,
                                  onSecondaryTap: onSecondaryTapZone,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: _CircularDrumPad(
                                  title: 'Ride',
                                  diameter: topDiam * 1.02,
                                  isCymbal: true,
                                  accentColor: const Color(0xFFE0B45A),
                                  zones: <DtxPadZone>[
                                    findPadZoneById('RideBw'),
                                    findPadZoneById('RideEg'),
                                    findPadZoneById('RideCp'),
                                  ],
                                  zoneLabels: const <String>['Bow', 'Edge', 'Cup'],
                                  studio: studio,
                                  qwerty: qwerty,
                                  onSecondaryTap: onSecondaryTapZone,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: isNarrow ? 5 : 8),

                      // Main Lower Row (All Platforms incl. Android Portrait):
                      // Hi-Hat | Snare | Kick | Tom 3 | Crash 2 — ALWAYS 1 single aligned row!
                      Row(
                        key: const Key('drum_visual_main_row'),
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          Expanded(
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: _CircularDrumPad(
                                  title: 'Hi-Hat',
                                  diameter: botDiam,
                                  isCymbal: true,
                                  accentColor: const Color(0xFF4FB8B2),
                                  zones: <DtxPadZone>[
                                    findPadZoneById('HHBwCl'),
                                    findPadZoneById('HHBwOp'),
                                    findPadZoneById('HHFtCl'),
                                    findPadZoneById('HHSplsh'),
                                  ],
                                  zoneLabels: const <String>['Cl', 'Op', 'Ft', 'Sp'],
                                  studio: studio,
                                  qwerty: qwerty,
                                  onSecondaryTap: onSecondaryTapZone,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: _CircularDrumPad(
                                  title: 'Snare',
                                  diameter: botDiam * 1.04,
                                  accentColor: activeAccent,
                                  zones: <DtxPadZone>[
                                    findPadZoneById('SnareHd'),
                                    findPadZoneById('SnareOp'),
                                    findPadZoneById('SnareCl'),
                                  ],
                                  zoneLabels: const <String>['Head', 'OpRm', 'ClRm'],
                                  studio: studio,
                                  qwerty: qwerty,
                                  onSecondaryTap: onSecondaryTapZone,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: _KickPedalPad(
                                  zone: findPadZoneById('Kick'),
                                  scale: kickScale,
                                  accentColor: activeAccent,
                                  studio: studio,
                                  qwerty: qwerty,
                                  onSecondaryTap: onSecondaryTapZone,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: _CircularDrumPad(
                                  title: 'Tom 3',
                                  diameter: botDiam,
                                  accentColor: scheme.primary,
                                  zones: <DtxPadZone>[
                                    findPadZoneById('Tom3Hd'),
                                    findPadZoneById('Tom3Rm1'),
                                    findPadZoneById('Tom3Rm2'),
                                  ],
                                  zoneLabels: const <String>['Hd', 'R1', 'R2'],
                                  studio: studio,
                                  qwerty: qwerty,
                                  onSecondaryTap: onSecondaryTapZone,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: _CircularDrumPad(
                                  title: 'Crash 2',
                                  diameter: botDiam,
                                  isCymbal: true,
                                  accentColor: const Color(0xFFD4A24C),
                                  zones: <DtxPadZone>[
                                    findPadZoneById('Crash2Bw'),
                                    findPadZoneById('Crash2Eg'),
                                    findPadZoneById('Crash2Cp'),
                                  ],
                                  zoneLabels: const <String>['Bow', 'Edge', 'Cup'],
                                  studio: studio,
                                  qwerty: qwerty,
                                  onSecondaryTap: onSecondaryTapZone,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),

            // 3. BOTTOM EXTERNAL PADS (Click / FX / Song Trigger)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: <Widget>[
                _ActionRectPad(
                  icon: studio.click.running
                      ? Icons.stop_circle_outlined
                      : Icons.av_timer,
                  label: studio.click.running
                      ? 'Click ON (${studio.click.tempo} BPM)'
                      : 'Click Trigger',
                  active: studio.click.running,
                  onTap: studio.toggleClick,
                ),
                _ActionRectPad(
                  icon: Icons.auto_awesome,
                  label: studio.utility.variationOn ? 'FX: ON' : 'FX: OFF',
                  active: studio.utility.variationOn,
                  onTap: () => studio.mutateParam(
                    () => studio.utility.variationOn =
                        !studio.utility.variationOn,
                    addrHi: 0x00,
                    addrMid: 0x04,
                    addrLo: 0x00,
                    data: <int>[studio.utility.variationOn ? 0 : 1],
                    description: 'Variation FX Switch',
                  ),
                ),
                _ActionRectPad(
                  icon: Icons.play_circle_outline,
                  label: 'Song #${studio.song.songNumber.toString().padLeft(2, '0')} Trigger',
                  active: false,
                  onTap: () {
                    studio.midi.sendParameterChange(
                      0x20,
                      0x00,
                      0x02,
                      <int>[studio.song.songNumber.clamp(1, 63)],
                      description: 'Song Trigger #${studio.song.songNumber}',
                    );
                  },
                ),
              ],
            ),
            // 4. QUICK VOICE NAVIGATION BAR (Prev <, Next >, Favorite ★, Auto-Next Timer)
            if (showVoiceNavBar) ...<Widget>[
              const SizedBox(height: 6),
              QuickVoiceNavigationBar(studio: studio),
            ],
          ],
        );
          },
        );
      },
    );
  }
}

/// Quick Voice Navigation bar below the Drum Kit:
///   - `Prev (<)` & `Next (>)` instant voice stepping with live MIDI preview
///   - Displays active pad + official DTX700 Voice or custom User Wave name
///   - `Favorite (★)` toggle + Favorites-only filter
///   - `Auto-Next (Timer)` button with `2s / 3s / 5s` interval selector
class QuickVoiceNavigationBar extends StatelessWidget {
  const QuickVoiceNavigationBar({
    super.key,
    required this.studio,
  });

  final Dtx700StudioController studio;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final catIdx = studio.activeVoiceParams.voiceCategory;
    final catName = (catIdx >= 0 && catIdx < kVoiceCategories.length)
        ? kVoiceCategories[catIdx]
        : 'Voice';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              IconButton.filledTonal(
                tooltip: 'Prev Voice (<)',
                visualDensity: VisualDensity.compact,
                onPressed: () => studio.stepActiveVoice(-1, previewHit: true),
                icon: const Icon(Icons.chevron_left, size: 20),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: InkWell(
                  onTap: () => showInstSelectionSheet(context, studio: studio),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: DtxTouchColors.bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: scheme.primary.withValues(alpha: 0.45),
                      ),
                    ),
                    child: ConstrainedBox(
                      constraints:
                          const BoxConstraints(minWidth: 110, maxWidth: 210),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            '${studio.padDisplayName(studio.selectedZone.id)} · $catName (Tap: Inst Selection)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              color: DtxTouchColors.textSecondary,
                            ),
                          ),
                          Text(
                            '$catName / ${studio.activeVoiceLabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: scheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filledTonal(
                tooltip: 'Next Voice (>)',
                visualDensity: VisualDensity.compact,
                onPressed: () => studio.stepActiveVoice(1, previewHit: true),
                icon: const Icon(Icons.chevron_right, size: 20),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              // Quick Rename Pad button (per Preset / User Kit)
              IconButton(
                tooltip: 'Rename Pad (${studio.selectedZone.id})',
                visualDensity: VisualDensity.compact,
                onPressed: () => showRenamePadDialog(
                  context,
                  studio: studio,
                  zone: studio.selectedZone,
                ),
                icon: const Icon(Icons.edit_outlined, size: 18),
              ),
              // Live Layer A/B/C/D trigger indicator LEDs (QWERTY + Tap + Hardware)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var li = 0; li < 4; li++)
                    Builder(
                      builder: (_) {
                        const letters = <String>['A', 'B', 'C', 'D'];
                        final layers =
                            studio.layersForNote(studio.selectedMidiNote);
                        final enabled = layers[li].enabled;
                        final flashing = studio.isLayerFlashing(
                          li,
                          midiNote: studio.selectedMidiNote,
                        );
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 80),
                          margin: const EdgeInsets.only(right: 2),
                          width: 18,
                          height: 18,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: flashing
                                ? scheme.primary
                                : enabled
                                    ? scheme.primary.withValues(alpha: 0.2)
                                    : DtxTouchColors.bg,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: flashing
                                  ? Colors.white
                                  : enabled
                                      ? scheme.primary.withValues(alpha: 0.7)
                                      : DtxTouchColors.border,
                            ),
                          ),
                          child: Text(
                            letters[li],
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: flashing
                                  ? const Color(0xFF0A1014)
                                  : enabled
                                      ? scheme.primary
                                      : DtxTouchColors.textSecondary,
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
              IconButton(
                tooltip: studio.isActiveVoiceFavorite
                    ? 'Hapus dari Favorite'
                    : 'Tandai Voice Favorite (★)',
                visualDensity: VisualDensity.compact,
                onPressed: studio.toggleFavoriteActiveVoice,
                icon: Icon(
                  studio.isActiveVoiceFavorite
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  color: studio.isActiveVoiceFavorite
                      ? Colors.amberAccent
                      : scheme.onSurfaceVariant,
                ),
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(
                  '★ Fav (${studio.favoriteCount})',
                  style: const TextStyle(fontSize: 11),
                ),
                selected: studio.favoritesOnly,
                onSelected: studio.setFavoritesOnly,
              ),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: studio.autoNextRunning
                      ? scheme.primaryContainer
                      : null,
                ),
                onPressed: studio.toggleAutoNext,
                icon: Icon(
                  studio.autoNextRunning
                      ? Icons.pause_circle_outline
                      : Icons.timer_outlined,
                  size: 16,
                ),
                label: Text(
                  studio.autoNextRunning
                      ? 'Auto-Next (${studio.autoNextIntervalSec}s)'
                      : 'Auto-Next',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
              SegmentedButton<int>(
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                segments: const <ButtonSegment<int>>[
                  ButtonSegment<int>(
                    value: 2,
                    label: Text('2s', style: TextStyle(fontSize: 10.5)),
                  ),
                  ButtonSegment<int>(
                    value: 3,
                    label: Text('3s', style: TextStyle(fontSize: 10.5)),
                  ),
                  ButtonSegment<int>(
                    value: 5,
                    label: Text('5s', style: TextStyle(fontSize: 10.5)),
                  ),
                ],
                selected: <int>{studio.autoNextIntervalSec},
                onSelectionChanged: (s) => studio.setAutoNextInterval(s.first),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExternalRectPad extends StatelessWidget {
  const _ExternalRectPad({
    required this.label,
    required this.zone,
    required this.studio,
    required this.qwerty,
    this.onSecondaryTap,
  });

  final String label;
  final DtxPadZone zone;
  final Dtx700StudioController studio;
  final QwertyMappingController? qwerty;
  final void Function(DtxPadZone zone, Offset globalPosition)? onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected =
        !studio.usingExtendedNote && studio.selectedZoneId == zone.id;
    final hit = studio.lastTriggeredZoneId == zone.id;
    final keyBadge =
        (qwerty != null && qwerty!.enabled) ? qwerty!.keyForZone(zone.id) : null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (d) {
        final ratio = (d.localPosition.dx / 116.0).clamp(0.0, 1.0);
        studio.triggerPadZone(
          zone,
          computeHorizontalVelocity(ratio),
          normX: ratio,
        );
      },
      onSecondaryTapDown: onSecondaryTap == null
          ? null
          : (d) => onSecondaryTap!(zone, d.globalPosition),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        width: 126,
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primaryContainer
              : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            width: selected ? 1.8 : 1,
            color: selected
                ? scheme.primary
                : scheme.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    studio.padDisplayName(zone.id, fallback: label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: selected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurface,
                    ),
                  ),
                  Text(
                    hit && studio.lastTriggeredVelocity > 0
                        ? 'V:${studio.lastTriggeredVelocity} · ${studio.padVoiceSummary(zone.defaultMidiNote)}'
                        : studio.padVoiceSummary(zone.defaultMidiNote),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 8.5,
                      color: hit ? scheme.primary : scheme.onSurfaceVariant,
                      fontWeight: hit ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            if (keyBadge != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: scheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  keyBadge,
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    color: scheme.onTertiaryContainer,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActionRectPad extends StatelessWidget {
  const _ActionRectPad({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: active
              ? scheme.secondaryContainer
              : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active
                ? scheme.secondary
                : scheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              icon,
              size: 14,
              color:
                  active ? scheme.onSecondaryContainer : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: active
                    ? scheme.onSecondaryContainer
                    : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircularDrumPad extends StatelessWidget {
  const _CircularDrumPad({
    required this.title,
    required this.diameter,
    required this.accentColor,
    required this.zones,
    required this.zoneLabels,
    required this.studio,
    required this.qwerty,
    this.isCymbal = false,
    this.onSecondaryTap,
  });

  final String title;
  final double diameter;
  final Color accentColor;
  final List<DtxPadZone> zones;
  final List<String> zoneLabels;
  final Dtx700StudioController studio;
  final QwertyMappingController? qwerty;
  final bool isCymbal;
  final void Function(DtxPadZone zone, Offset globalPosition)? onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeZone = zones.firstWhere(
      (z) => !studio.usingExtendedNote && studio.selectedZoneId == z.id,
      orElse: () => zones.first,
    );
    final isSelected =
        !studio.usingExtendedNote && zones.any((z) => z.id == studio.selectedZoneId);
    final isHit = zones.any((z) => z.id == studio.lastTriggeredZoneId);
    final keyBadge = (qwerty != null && qwerty!.enabled)
        ? qwerty!.keyForZone(activeZone.id)
        : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            final ratio = (d.localPosition.dx / diameter).clamp(0.0, 1.0);
            studio.triggerPadZone(
              activeZone,
              computeHorizontalVelocity(ratio),
              normX: ratio,
            );
          },
          onSecondaryTapDown: onSecondaryTap == null
              ? null
              : (d) => onSecondaryTap!(activeZone, d.globalPosition),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: diameter,
            height: diameter,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: <Color>[
                  isSelected
                      ? accentColor.withValues(alpha: 0.48)
                      : accentColor.withValues(alpha: isCymbal ? 0.22 : 0.16),
                  scheme.surfaceContainerHigh,
                ],
              ),
              border: Border.all(
                width: isSelected ? 2.6 : 1.5,
                color: isSelected
                    ? accentColor
                    : accentColor.withValues(alpha: 0.55),
              ),
              boxShadow: isSelected
                  ? <BoxShadow>[
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.3),
                        blurRadius: 10,
                      ),
                    ]
                  : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                if (isCymbal)
                  Container(
                    width: diameter * 0.24,
                    height: diameter * 0.24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        studio.padDisplayName(activeZone.id, fallback: title),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                        ),
                      ),
                      Text(
                        isHit && studio.lastTriggeredVelocity > 0
                            ? 'V:${studio.lastTriggeredVelocity} · ${activeZone.shortLabel}'
                            : studio.padVoiceSummary(activeZone.defaultMidiNote),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 8.2,
                          color: isHit ? accentColor : scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (keyBadge != null)
                  Positioned(
                    top: 5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: scheme.tertiaryContainer,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        keyBadge,
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          color: scheme.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        // Mini sub-zone selector pills (Bow/Edge/Cup, Head/OpRm/ClRm, Cl/Op/Ft/Sp)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < zones.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: InkWell(
                  borderRadius: BorderRadius.circular(5),
                  onTap: () => studio.triggerPadZone(zones[i], 92, normX: 0.62),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: studio.selectedZoneId == zones[i].id
                          ? accentColor.withValues(alpha: 0.35)
                          : scheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: studio.selectedZoneId == zones[i].id
                            ? accentColor
                            : scheme.outlineVariant.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      zoneLabels[i],
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: studio.selectedZoneId == zones[i].id
                            ? FontWeight.w800
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Kick drum pad rendered with a distinctive kick-drum pedal silhouette icon.
class _KickPedalPad extends StatelessWidget {
  const _KickPedalPad({
    required this.zone,
    required this.scale,
    required this.studio,
    required this.qwerty,
    this.accentColor,
    this.onSecondaryTap,
  });

  final DtxPadZone zone;
  final double scale;
  final Dtx700StudioController studio;
  final QwertyMappingController? qwerty;
  final Color? accentColor;
  final void Function(DtxPadZone zone, Offset globalPosition)? onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeCol = accentColor ?? scheme.primary;
    final selected =
        !studio.usingExtendedNote && studio.selectedZoneId == zone.id;
    final hit = studio.lastTriggeredZoneId == zone.id;
    final keyBadge =
        (qwerty != null && qwerty!.enabled) ? qwerty!.keyForZone(zone.id) : null;
    final w = 78.0 * scale;
    final h = 94.0 * scale;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (d) {
        final ratio = (d.localPosition.dx / w).clamp(0.0, 1.0);
        studio.triggerPadZone(
          zone,
          computeHorizontalVelocity(ratio),
          normX: ratio,
        );
      },
      onSecondaryTapDown: onSecondaryTap == null
          ? null
          : (d) => onSecondaryTap!(zone, d.globalPosition),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        width: w,
        height: h,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: selected
              ? activeCol.withValues(alpha: 0.24)
              : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            width: selected ? 2.4 : 1.5,
            color: selected ? activeCol : scheme.outlineVariant,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Positioned.fill(
              child: CustomPaint(
                painter: _KickPedalSilhouettePainter(
                  color: selected
                      ? activeCol
                      : scheme.onSurfaceVariant.withValues(alpha: 0.65),
                ),
              ),
            ),
            Positioned(
              left: 2,
              right: 2,
              bottom: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      hit && studio.lastTriggeredVelocity > 0
                          ? '${studio.padDisplayName(zone.id, fallback: 'Kick')} · ${studio.lastTriggeredVelocity}'
                          : studio.padDisplayName(zone.id, fallback: 'Kick'),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.2,
                        fontWeight: FontWeight.w800,
                        color: selected ? activeCol : scheme.onSurface,
                      ),
                    ),
                    Text(
                      studio.padVoiceSummary(zone.defaultMidiNote),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 7.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (keyBadge != null)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: scheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    keyBadge,
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      color: scheme.onTertiaryContainer,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _KickPedalSilhouettePainter extends CustomPainter {
  const _KickPedalSilhouettePainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final fill = Paint()
      ..color = color.withValues(alpha: 0.22)
      ..style = PaintingStyle.fill;

    final cx = size.width / 2;
    // Beater head (top circle)
    canvas.drawCircle(Offset(cx, size.height * 0.16), size.width * 0.13, fill);
    canvas.drawCircle(
      Offset(cx, size.height * 0.16),
      size.width * 0.13,
      stroke,
    );
    // Beater shaft
    canvas.drawLine(
      Offset(cx, size.height * 0.25),
      Offset(cx, size.height * 0.39),
      stroke,
    );
    // Pedal footboard trapezoid silhouette
    final footboard = Path()
      ..moveTo(cx - size.width * 0.17, size.height * 0.37)
      ..lineTo(cx + size.width * 0.17, size.height * 0.37)
      ..lineTo(cx + size.width * 0.24, size.height * 0.80)
      ..lineTo(cx - size.width * 0.24, size.height * 0.80)
      ..close();
    canvas.drawPath(footboard, fill);
    canvas.drawPath(footboard, stroke);

    // Heel plate line
    canvas.drawLine(
      Offset(cx - size.width * 0.21, size.height * 0.68),
      Offset(cx + size.width * 0.21, size.height * 0.68),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _KickPedalSilhouettePainter oldDelegate) =>
      oldDelegate.color != color;
}
