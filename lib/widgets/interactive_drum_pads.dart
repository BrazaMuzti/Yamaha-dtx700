// Interactive 36-Zone Multi-Zone Drum Pads + Extended MIDI Notes (C#-1 .. A#5)
//
// Features:
//   - Calibrated Horizontal Velocity Trigger with 15% / 85% edge dead-zones:
//       <= 15% from left edge  -> Velocity 20 (Soft)
//       >= 85% (15% from right)-> Velocity 127 (Hard)
//       15% .. 85%             -> Smooth linear 20..127
//     Displays thin vertical strike-position line + velocity readout on hit.
//   - Right-click context menu (`onSecondaryTapDown`) on every zone:
//       Select & Edit Pad This Zone | Audition Hit (Soft/Med/Hard) |
//       Copy/Paste Zone Settings | Mute / Solo Pad | Reset Zone to Default
//   - Dockable / Pinned Split-View support (Pin Top, Pin Left, Collapse/Expand)
//   - Live QWERTY shortcut badges (`[Z]`, `[B]`, `[Q]`) & Mute/Solo badges

import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../models/qwerty_mapping.dart';
import 'drum_kit_visual.dart';

/// Dock position for the pinned anti-scroll Interactive Drum Pads panel.
enum PadDockMode {
  pinnedTop,
  pinnedLeft,
  collapsed,
}

/// Visual layout mode for Interactive Drum Pads.
enum PadViewMode {
  drumKitVisual,
  listGrid,
}

/// Calibrated Horizontal Velocity Trigger with 15% left/right dead-zones:
///   - `normalizedX <= 0.15` -> velocity 20
///   - `normalizedX >= 0.85` -> velocity 127
///   - `0.15 < normalizedX < 0.85` -> linear interpolation 20..127
int computeHorizontalVelocity(double normalizedX) {
  final x = normalizedX.clamp(0.0, 1.0);
  if (x <= 0.15) return 20;
  if (x >= 0.85) return 127;
  final scaled = (x - 0.15) / 0.70;
  return (20.0 + scaled * (127.0 - 20.0)).round().clamp(20, 127);
}

enum _ZoneContextAction {
  selectAndEdit,
  renamePad,
  auditionSoft,
  auditionMedium,
  auditionHard,
  copyZone,
  pasteZone,
  toggleMute,
  toggleSolo,
  resetDefault,
}

class InteractiveDrumPadsPanel extends StatefulWidget {
  const InteractiveDrumPadsPanel({
    super.key,
    required this.studio,
    this.qwerty,
    this.dockMode = PadDockMode.pinnedTop,
    this.onDockModeChanged,
    this.onSelectAndEditZone,
    this.initialViewMode = PadViewMode.drumKitVisual,
  });

  final Dtx700StudioController studio;
  final QwertyMappingController? qwerty;
  final PadDockMode dockMode;
  final ValueChanged<PadDockMode>? onDockModeChanged;
  final VoidCallback? onSelectAndEditZone;
  final PadViewMode initialViewMode;

  @override
  State<InteractiveDrumPadsPanel> createState() =>
      _InteractiveDrumPadsPanelState();
}

class _InteractiveDrumPadsPanelState extends State<InteractiveDrumPadsPanel> {
  late PadViewMode _viewMode = widget.initialViewMode;
  bool _showExtendedNotes = false;

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        duration: const Duration(milliseconds: 1400),
      ),
    );
  }

  Future<void> _showZoneContextMenu(
    BuildContext context,
    DtxPadZone zone,
    Offset globalPos,
  ) async {
    final studio = widget.studio;
    final muted = studio.isZoneMuted(zone.id);
    final soloed = studio.isZoneSoloed(zone.id);
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    final size = overlay?.size ?? const Size(800, 600);

    PopupMenuItem<_ZoneContextAction> menuRow(
      _ZoneContextAction value,
      IconData icon,
      String label, {
      bool enabled = true,
    }) {
      return PopupMenuItem<_ZoneContextAction>(
        value: value,
        enabled: enabled,
        child: Row(
          children: <Widget>[
            Icon(icon, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      );
    }

    final action = await showMenu<_ZoneContextAction>(
      context: context,
      position: RelativeRect.fromLTRB(
        globalPos.dx,
        globalPos.dy,
        size.width - globalPos.dx,
        size.height - globalPos.dy,
      ),
      items: <PopupMenuEntry<_ZoneContextAction>>[
        menuRow(
          _ZoneContextAction.selectAndEdit,
          Icons.tune,
          'Select & Edit ${zone.id}',
        ),
        menuRow(
          _ZoneContextAction.renamePad,
          Icons.edit_outlined,
          'Rename Pad (Per Kit)',
        ),
        const PopupMenuDivider(),
        menuRow(
          _ZoneContextAction.auditionSoft,
          Icons.volume_mute_outlined,
          'Audition Hit — Soft (Vel 25)',
        ),
        menuRow(
          _ZoneContextAction.auditionMedium,
          Icons.volume_down_outlined,
          'Audition Hit — Medium (Vel 75)',
        ),
        menuRow(
          _ZoneContextAction.auditionHard,
          Icons.volume_up_outlined,
          'Audition Hit — Hard (Vel 127)',
        ),
        const PopupMenuDivider(),
        menuRow(
          _ZoneContextAction.copyZone,
          Icons.copy_outlined,
          'Copy Zone Settings',
        ),
        menuRow(
          _ZoneContextAction.pasteZone,
          Icons.paste_outlined,
          'Paste Zone Settings',
          enabled: studio.hasZoneClipboard,
        ),
        const PopupMenuDivider(),
        menuRow(
          _ZoneContextAction.toggleMute,
          muted ? Icons.volume_off : Icons.volume_off_outlined,
          muted ? 'Unmute Pad' : 'Mute Pad',
        ),
        menuRow(
          _ZoneContextAction.toggleSolo,
          soloed ? Icons.headphones : Icons.headphones_outlined,
          soloed ? 'Unsolo Pad' : 'Solo Pad',
        ),
        const PopupMenuDivider(),
        menuRow(
          _ZoneContextAction.resetDefault,
          Icons.restart_alt,
          'Reset Zone to Default',
        ),
      ],
    );

    if (action == null) return;
    switch (action) {
      case _ZoneContextAction.selectAndEdit:
        studio.selectPadZone(zone);
        widget.onSelectAndEditZone?.call();
      case _ZoneContextAction.renamePad:
        if (context.mounted) {
          await showRenamePadDialog(
            context,
            studio: studio,
            zone: zone,
          );
        }
      case _ZoneContextAction.auditionSoft:
        studio.triggerPadZone(zone, 25, normX: 0.18);
      case _ZoneContextAction.auditionMedium:
        studio.triggerPadZone(zone, 75, normX: 0.50);
      case _ZoneContextAction.auditionHard:
        studio.triggerPadZone(zone, 127, normX: 0.90);
      case _ZoneContextAction.copyZone:
        studio.copyZoneSettings(zone.id);
        _snack('Copied ${zone.id} settings (Layers A–D).');
      case _ZoneContextAction.pasteZone:
        if (studio.pasteZoneSettings(zone.id)) {
          _snack('Pasted settings into ${zone.id}.');
        }
      case _ZoneContextAction.toggleMute:
        studio.toggleMuteZone(zone.id);
      case _ZoneContextAction.toggleSolo:
        studio.toggleSoloZone(zone.id);
      case _ZoneContextAction.resetDefault:
        studio.resetZoneToDefault(zone.id);
        _snack('Reset ${zone.id} to studio defaults.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final listenables = <Listenable>[
      widget.studio,
      if (widget.qwerty != null) widget.qwerty!,
    ];

    return ListenableBuilder(
      listenable: Listenable.merge(listenables),
      builder: (context, _) {
        final studio = widget.studio;
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final collapsed = widget.dockMode == PadDockMode.collapsed;
        final isSide = widget.dockMode == PadDockMode.pinnedLeft;

        final activeLabel = studio.usingExtendedNote
            ? 'Note ${formatMidiNoteName(studio.selectedMidiNote)}'
            : '${studio.selectedZone.id} · ${formatMidiNoteName(studio.selectedMidiNote)}';

        return Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            border: Border(
              bottom: isSide
                  ? BorderSide.none
                  : BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.45),
                    ),
              right: isSide
                  ? BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.45),
                    )
                  : BorderSide.none,
            ),
          ),
          child: Column(
            mainAxisSize: isSide ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // Compact pinned header bar (single-row scrollable on narrow screens)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.grid_view_rounded,
                        size: 16,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Interactive Drum Pads',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$activeLabel'
                          '${studio.lastTriggeredVelocity > 0 ? ' · Vel ${studio.lastTriggeredVelocity}' : ''}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      if (!collapsed) ...<Widget>[
                        const SizedBox(width: 8),
                        SegmentedButton<PadViewMode>(
                          showSelectedIcon: false,
                          style: const ButtonStyle(
                            visualDensity: VisualDensity.compact,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          segments: const <ButtonSegment<PadViewMode>>[
                            ButtonSegment<PadViewMode>(
                              value: PadViewMode.drumKitVisual,
                              icon: Icon(Icons.music_note, size: 13),
                              label: Text(
                                'Drum Kit Visual',
                                style: TextStyle(fontSize: 11),
                              ),
                            ),
                            ButtonSegment<PadViewMode>(
                              value: PadViewMode.listGrid,
                              icon: Icon(Icons.grid_view, size: 13),
                              label: Text(
                                'List/Grid Mode',
                                style: TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                          selected: <PadViewMode>{_viewMode},
                          onSelectionChanged: (s) =>
                              setState(() => _viewMode = s.first),
                        ),
                        if (_viewMode == PadViewMode.listGrid) ...<Widget>[
                          const SizedBox(width: 6),
                          SegmentedButton<bool>(
                            showSelectedIcon: false,
                            style: const ButtonStyle(
                              visualDensity: VisualDensity.compact,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            segments: const <ButtonSegment<bool>>[
                              ButtonSegment<bool>(
                                value: false,
                                label: Text(
                                  '36 Pad Zones',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                              ButtonSegment<bool>(
                                value: true,
                                label: Text(
                                  'MIDI Notes (13–94)',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                            ],
                            selected: <bool>{_showExtendedNotes},
                            onSelectionChanged: (s) =>
                                setState(() => _showExtendedNotes = s.first),
                          ),
                        ],
                      ],
                      if (widget.onDockModeChanged != null) ...<Widget>[
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Pin Top (Split View)',
                          visualDensity: VisualDensity.compact,
                          isSelected: widget.dockMode == PadDockMode.pinnedTop,
                          onPressed: () =>
                              widget.onDockModeChanged!(PadDockMode.pinnedTop),
                          icon: const Icon(Icons.vertical_align_top, size: 17),
                        ),
                        IconButton(
                          tooltip: 'Pin Left (Split View)',
                          visualDensity: VisualDensity.compact,
                          isSelected: widget.dockMode == PadDockMode.pinnedLeft,
                          onPressed: () =>
                              widget.onDockModeChanged!(PadDockMode.pinnedLeft),
                          icon: const Icon(
                            Icons.view_sidebar_outlined,
                            size: 17,
                          ),
                        ),
                        IconButton(
                          tooltip: collapsed ? 'Expand Pads' : 'Collapse Pads',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => widget.onDockModeChanged!(
                            collapsed
                                ? PadDockMode.pinnedTop
                                : PadDockMode.collapsed,
                          ),
                          icon: Icon(
                            collapsed ? Icons.expand_more : Icons.expand_less,
                            size: 18,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (!collapsed)
                if (isSide)
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                      child: _viewMode == PadViewMode.drumKitVisual
                          ? DrumKitVisualView(
                              studio: studio,
                              qwerty: widget.qwerty,
                              compact: true,
                              onSecondaryTapZone: (zone, pos) =>
                                  _showZoneContextMenu(context, zone, pos),
                            )
                          : (_showExtendedNotes
                              ? _buildExtendedMidiNotesGrid(
                                  context,
                                  studio,
                                  height: 420,
                                )
                              : _build36PadGroups(
                                  context,
                                  studio,
                                  compactWidth: true,
                                )),
                    ),
                  )
                else
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                      child: _viewMode == PadViewMode.drumKitVisual
                          ? DrumKitVisualView(
                              studio: studio,
                              qwerty: widget.qwerty,
                              compact: true,
                              onSecondaryTapZone: (zone, pos) =>
                                  _showZoneContextMenu(context, zone, pos),
                            )
                          : (_showExtendedNotes
                              ? _buildExtendedMidiNotesGrid(
                                  context,
                                  studio,
                                  height: 170,
                                )
                              : _build36PadGroups(
                                  context,
                                  studio,
                                  compactWidth: false,
                                )),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }

  Widget _build36PadGroups(
    BuildContext context,
    Dtx700StudioController studio, {
    required bool compactWidth,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final group in DtxPadGroup.values)
          _MultiZonePadGroupCard(
            group: group,
            zones: kAll36PadZones
                .where((z) => z.group == group)
                .toList(growable: false),
            studio: studio,
            qwerty: widget.qwerty,
            compactWidth: compactWidth,
            onSecondaryTap: (zone, pos) =>
                _showZoneContextMenu(context, zone, pos),
          ),
      ],
    );
  }

  Widget _buildExtendedMidiNotesGrid(
    BuildContext context,
    Dtx700StudioController studio, {
    required double height,
  }) {
    final notes = List<int>.generate(
      kMaxVoiceMidiNote - kMinVoiceMidiNote + 1,
      (i) => kMinVoiceMidiNote + i,
    );
    return SizedBox(
      height: height,
      child: GridView.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 112,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          childAspectRatio: 2.3,
        ),
        itemCount: notes.length,
        itemBuilder: (context, idx) {
          final note = notes[idx];
          final selected =
              studio.usingExtendedNote && studio.selectedMidiNote == note;
          final hit = studio.lastTriggeredZoneId == null &&
              studio.lastTriggeredMidiNote == note;
          return _HorizontalVelocityZoneButton(
            title: formatMidiNoteName(note),
            subtitle: 'Vol ${studio.voiceParamsForNote(note).volume}',
            selected: selected,
            lastVelocity: hit ? studio.lastTriggeredVelocity : 0,
            lastNormX: hit ? studio.lastTriggeredNormX : null,
            onTrigger: (vel, normX) =>
                studio.triggerExtendedNote(note, vel, normX: normX),
          );
        },
      ),
    );
  }
}

class _MultiZonePadGroupCard extends StatelessWidget {
  const _MultiZonePadGroupCard({
    required this.group,
    required this.zones,
    required this.studio,
    required this.qwerty,
    required this.compactWidth,
    required this.onSecondaryTap,
  });

  final DtxPadGroup group;
  final List<DtxPadZone> zones;
  final Dtx700StudioController studio;
  final QwertyMappingController? qwerty;
  final bool compactWidth;
  final void Function(DtxPadZone zone, Offset globalPosition) onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final wide = zones.length >= 6;
    final cardWidth = compactWidth ? 310.0 : (wide ? 330.0 : 216.0);

    return Container(
      width: cardWidth,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(group.icon, size: 13, color: scheme.primary),
              const SizedBox(width: 5),
              Text(
                group.label,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                '${zones.length}z',
                style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 5),
          GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisExtent: 46,
              mainAxisSpacing: 5,
              crossAxisSpacing: 5,
            ),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: zones.length,
            itemBuilder: (context, idx) {
              final zone = zones[idx];
              return _HorizontalVelocityZoneButton(
                title: studio.padDisplayName(zone.id, fallback: zone.id),
                subtitle: studio.padVoiceSummary(zone.defaultMidiNote),
                selected: !studio.usingExtendedNote &&
                    studio.selectedZoneId == zone.id,
                lastVelocity: studio.lastTriggeredZoneId == zone.id
                    ? studio.lastTriggeredVelocity
                    : 0,
                lastNormX: studio.lastTriggeredZoneId == zone.id
                    ? studio.lastTriggeredNormX
                    : null,
                keyBadge: (qwerty != null && qwerty!.enabled)
                    ? qwerty!.keyForZone(zone.id)
                    : null,
                muted: studio.isZoneMuted(zone.id),
                soloed: studio.isZoneSoloed(zone.id),
                onTrigger: (vel, normX) =>
                    studio.triggerPadZone(zone, vel, normX: normX),
                onSecondaryTap: (pos) => onSecondaryTap(zone, pos),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Interactive zone surface with 15%/85% calibrated horizontal velocity,
/// thin vertical strike line indicator, right-click context menu, QWERTY key
/// badge, and Mute/Solo indicators.
class _HorizontalVelocityZoneButton extends StatelessWidget {
  const _HorizontalVelocityZoneButton({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.lastVelocity,
    required this.onTrigger,
    this.lastNormX,
    this.keyBadge,
    this.muted = false,
    this.soloed = false,
    this.onSecondaryTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final int lastVelocity;
  final double? lastNormX;
  final String? keyBadge;
  final bool muted;
  final bool soloed;
  final void Function(int velocity, double normX) onTrigger;
  final ValueChanged<Offset>? onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth > 0 ? constraints.maxWidth : 100.0;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          onTapDown: (details) {
            final ratio = (details.localPosition.dx / width).clamp(0.0, 1.0);
            final velocity = computeHorizontalVelocity(ratio);
            onTrigger(velocity, ratio);
          },
          onSecondaryTapDown: onSecondaryTap == null
              ? null
              : (details) => onSecondaryTap!(details.globalPosition),
          child: Stack(
            children: <Widget>[
              AnimatedContainer(
                duration: const Duration(milliseconds: 110),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                decoration: BoxDecoration(
                  color: muted
                      ? scheme.surfaceContainerLowest.withValues(alpha: 0.6)
                      : selected
                          ? scheme.primaryContainer
                          : scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    width: selected ? 1.8 : 1,
                    color: soloed
                        ? Colors.amberAccent
                        : selected
                            ? scheme.primary
                            : scheme.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: muted
                            ? scheme.onSurfaceVariant.withValues(alpha: 0.5)
                            : selected
                                ? scheme.onPrimaryContainer
                                : scheme.onSurface,
                      ),
                    ),
                    Text(
                      lastVelocity > 0 ? 'Vel $lastVelocity' : subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        color: selected
                            ? scheme.onPrimaryContainer.withValues(alpha: 0.85)
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: lastVelocity > 0 ? lastVelocity / 127.0 : 0.0,
                        minHeight: 3,
                        backgroundColor:
                            scheme.outlineVariant.withValues(alpha: 0.25),
                      ),
                    ),
                  ],
                ),
              ),
              // Subtle 15% and 85% calibration dead-zone ticks + strike indicator line
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _VelocityGuidePainter(
                      strikeNormX: lastVelocity > 0 ? lastNormX : null,
                      tickColor: scheme.outlineVariant.withValues(alpha: 0.35),
                      strikeColor: Colors.amberAccent,
                    ),
                  ),
                ),
              ),
              if (keyBadge != null)
                Positioned(
                  top: 2,
                  left: 3,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: scheme.tertiaryContainer,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        keyBadge!,
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          color: scheme.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ),
                ),
              if (muted || soloed)
                Positioned(
                  top: 2,
                  right: 3,
                  child: IgnorePointer(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (muted)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: Colors.redAccent,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'M',
                              style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        if (soloed)
                          Container(
                            margin: const EdgeInsets.only(left: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: Colors.amber,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'S',
                              style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w800,
                                color: Colors.black,
                              ),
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

class _VelocityGuidePainter extends CustomPainter {
  const _VelocityGuidePainter({
    required this.strikeNormX,
    required this.tickColor,
    required this.strikeColor,
  });

  final double? strikeNormX;
  final Color tickColor;
  final Color strikeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final tickPaint = Paint()
      ..color = tickColor
      ..strokeWidth = 1;
    // 15% and 85% calibrated edge dead-zone markers at bottom edge.
    canvas.drawLine(
      Offset(size.width * 0.15, size.height - 6),
      Offset(size.width * 0.15, size.height),
      tickPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.85, size.height - 6),
      Offset(size.width * 0.85, size.height),
      tickPaint,
    );

    if (strikeNormX != null) {
      final sx = strikeNormX!.clamp(0.0, 1.0) * size.width;
      final strikePaint = Paint()
        ..color = strikeColor.withValues(alpha: 0.85)
        ..strokeWidth = 1.6;
      canvas.drawLine(Offset(sx, 2), Offset(sx, size.height - 2), strikePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _VelocityGuidePainter oldDelegate) =>
      oldDelegate.strikeNormX != strikeNormX;
}
