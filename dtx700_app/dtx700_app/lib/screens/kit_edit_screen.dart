// Tab 1: Kit Edit (Authentic Yamaha DTX Touch — Cyan #00E5FF Accent)
//
// 3 Clean Navigation Depths (AppBar Back `<` returns seamlessly):
//   - Depth 0: Kit Selection
//       * Kit Bar (`< P001: DTX700 >` / `< U01: CustomKit >`) -> opens Presets & User Kits sheet
//       * Visual kit banner
//       * KIT MODIFIER: 3 Large Cyan Rotary Arc Knobs (AMBIENCE, COMP, EFFECT)
//       * Prominent `Edit Kit` CTA button
//   - Depth 1: Edit Kit (Top Sub-Tabs: `Individual Pad` | `Mixer`)
//       * Individual Pad:
//           - Switch: "Drum Visual Mode" vs "36-Zone Matrix Mode"
//           - Minimalist Drum Kit Visual + Horizontal Velocity Trigger + Right-Click menu
//           - Voice Nav Bar (`<` | Category/Voice clickable -> Inst Selection | `>` + ★ + Auto-Next)
//           - Bottom 3-Column Control Grid:
//               Col 1: Rotary Arc Knob `Tuning` (`0.00`)
//               Col 2: Vertical Block Fader `Muffling` (`0`)
//               Col 3: Stacked `Layer Sound` (2x2 Modal) & `Effect` (Depth 2) buttons
//       * Mixer: 4 Sub-Tabs (`Vol. & Pan`, `Ambience`, `FX Send`, `Master`)
//   - Depth 2: Pad Effect (`EQ`, `Transient`, `Comp`, `Insertion`)

import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../models/qwerty_mapping.dart';
import '../theme/dtx_touch_theme.dart';
import '../widgets/drum_kit_visual.dart';
import '../widgets/interactive_drum_pads.dart';
import '../widgets/kit_selection_sheet.dart';
import '../widgets/layer_sound_modal.dart';
import '../widgets/pad_effect_page.dart';
import '../widgets/pad_tools_dialog.dart';
import '../widgets/rotary_controls.dart';

enum KitEditDepth {
  kitSelection,
  editKit,
  padEffect,
}

class KitEditScreen extends StatefulWidget {
  const KitEditScreen({
    super.key,
    required this.studio,
    required this.qwerty,
    required this.depth,
    required this.onDepthChanged,
    this.initialEditSubTab = 0,
  });

  final Dtx700StudioController studio;
  final QwertyMappingController qwerty;
  final KitEditDepth depth;
  final ValueChanged<KitEditDepth> onDepthChanged;
  final int initialEditSubTab;

  @override
  State<KitEditScreen> createState() => _KitEditScreenState();
}

class _KitEditScreenState extends State<KitEditScreen> {
  PadViewMode _padViewMode = PadViewMode.drumKitVisual;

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

    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        globalPos.dx,
        globalPos.dy,
        size.width - globalPos.dx,
        size.height - globalPos.dy,
      ),
      items: <PopupMenuEntry<String>>[
        const PopupMenuItem<String>(
          value: 'rename',
          child: Text('Rename Pad (Per Kit)'),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(value: 'soft', child: Text('Audition Soft (Vel 25)')),
        const PopupMenuItem<String>(value: 'med', child: Text('Audition Medium (Vel 75)')),
        const PopupMenuItem<String>(value: 'hard', child: Text('Audition Hard (Vel 127)')),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(value: 'copy', child: Text('Copy Zone Settings')),
        PopupMenuItem<String>(
          value: 'paste',
          enabled: studio.hasZoneClipboard,
          child: const Text('Paste Zone Settings'),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'mute',
          child: Text(muted ? 'Unmute Pad' : 'Mute Pad'),
        ),
        PopupMenuItem<String>(
          value: 'solo',
          child: Text(soloed ? 'Unsolo Pad' : 'Solo Pad'),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(value: 'reset', child: Text('Reset Zone to Default')),
      ],
    );

    if (action == null) return;
    switch (action) {
      case 'rename':
        if (context.mounted) {
          await showRenamePadDialog(context, studio: studio, zone: zone);
        }
      case 'soft':
        studio.triggerPadZone(zone, 25, normX: 0.18);
      case 'med':
        studio.triggerPadZone(zone, 75, normX: 0.50);
      case 'hard':
        studio.triggerPadZone(zone, 127, normX: 0.90);
      case 'copy':
        studio.copyZoneSettings(zone.id);
      case 'paste':
        studio.pasteZoneSettings(zone.id);
      case 'mute':
        studio.toggleMuteZone(zone.id);
      case 'solo':
        studio.toggleSoloZone(zone.id);
      case 'reset':
        studio.resetZoneToDefault(zone.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        return switch (widget.depth) {
          KitEditDepth.kitSelection => _buildKitSelectionHome(context),
          KitEditDepth.editKit => _buildEditKitWorkspace(context),
          KitEditDepth.padEffect => PadEffectPage(studio: widget.studio),
        };
      },
    );
  }

  // -------------------------------------------------------------------------
  // DEPTH 0: KIT SELECTION (Kit Bar + KIT MODIFIER 3 Big Knobs + Edit Kit CTA)
  // Responsive Split-View on Desktop/Landscape with Kiri | Tengah | Kanan dock!
  // -------------------------------------------------------------------------
  Widget _buildPadPositionSwitcher(Dtx700StudioController studio) {
    return SegmentedButton<DrumPadDockPosition>(
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      segments: const <ButtonSegment<DrumPadDockPosition>>[
        ButtonSegment<DrumPadDockPosition>(
          value: DrumPadDockPosition.left,
          icon: Icon(Icons.align_horizontal_left, size: 13),
          label: Text('Kiri', style: TextStyle(fontSize: 11)),
        ),
        ButtonSegment<DrumPadDockPosition>(
          value: DrumPadDockPosition.center,
          icon: Icon(Icons.align_horizontal_center, size: 13),
          label: Text('Tengah', style: TextStyle(fontSize: 11)),
        ),
        ButtonSegment<DrumPadDockPosition>(
          value: DrumPadDockPosition.right,
          icon: Icon(Icons.align_horizontal_right, size: 13),
          label: Text('Kanan', style: TextStyle(fontSize: 11)),
        ),
      ],
      selected: <DrumPadDockPosition>{studio.drumPadDockPosition},
      onSelectionChanged: (s) => studio.setDrumPadDockPosition(s.first),
    );
  }

  Widget _buildKitSelectionHome(BuildContext context) {
    final studio = widget.studio;
    const accent = DtxTouchColors.accentKitEdit;

    final kitBar = Container(
      height: 44,
      decoration: BoxDecoration(
        color: DtxTouchColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.55), width: 1.3),
      ),
      child: Row(
        children: <Widget>[
          IconButton(
            tooltip: 'Previous Kit',
            visualDensity: VisualDensity.compact,
            onPressed: () => studio.stepActiveKit(-1),
            icon: const Icon(Icons.chevron_left, size: 24, color: accent),
          ),
          Expanded(
            child: InkWell(
              onTap: () => showKitSelectionSheet(context, studio: studio),
              borderRadius: BorderRadius.circular(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    studio.activeKitDisplayLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: DtxTouchColors.textPrimary,
                    ),
                  ),
                  const Text(
                    'Presets & User Kits (P001–P050 · U01–U10)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      color: DtxTouchColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next Kit',
            visualDensity: VisualDensity.compact,
            onPressed: () => studio.stepActiveKit(1),
            icon: const Icon(Icons.chevron_right, size: 24, color: accent),
          ),
        ],
      ),
    );

    final drumPreviewCard = Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            accent.withValues(alpha: 0.12),
            DtxTouchColors.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: DtxTouchColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.album, color: accent, size: 15),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  studio.kitCommon.usingPresetKit
                      ? 'Preset · ${classifyPresetKitCategory(studio.kitCommon.presetKitNumber, studio.activeKitDisplayLabel)}'
                      : 'User Kit · ${studio.activeKitNumber}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '${studio.kitCommon.tempo} BPM · Vol ${studio.kitCommon.volume}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: DtxTouchColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          DrumKitVisualView(
            studio: studio,
            qwerty: widget.qwerty,
            compact: true,
            accentColor: accent,
            showVoiceNavBar: false,
            onSecondaryTapZone: (z, p) => _showZoneContextMenu(context, z, p),
          ),
        ],
      ),
    );

    final kitModifierCard = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: DtxTouchColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: DtxTouchColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Text(
            'KIT MODIFIER',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.4,
              color: DtxTouchColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            alignment: WrapAlignment.spaceEvenly,
            children: <Widget>[
              RotaryKnob(
                label: 'AMBIENCE',
                value: studio.kitCommon.modifierAmbience.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 50,
                size: 58,
                accentColor: accent,
                onChanged: (v) =>
                    studio.setKitModifier(ambienceVal: v.round()),
              ),
              RotaryKnob(
                label: 'COMP',
                value: studio.kitCommon.modifierComp.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 45,
                size: 58,
                accentColor: accent,
                onChanged: (v) => studio.setKitModifier(compVal: v.round()),
              ),
              RotaryKnob(
                label: 'EFFECT',
                value: studio.kitCommon.modifierEffect.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 30,
                size: 58,
                accentColor: accent,
                onChanged: (v) => studio.setKitModifier(effectVal: v.round()),
              ),
            ],
          ),
        ],
      ),
    );

    final editKitCta = SizedBox(
      height: 42,
      width: double.infinity,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: const Color(0xFF0A1014),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: () => widget.onDepthChanged(KitEditDepth.editKit),
        icon: const Icon(Icons.tune_rounded, size: 19),
        label: const Text(
          'Edit Kit',
          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 700;
        if (!isWide) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 12),
            children: <Widget>[
              kitBar,
              const SizedBox(height: 6),
              drumPreviewCard,
              const SizedBox(height: 8),
              kitModifierCard,
              const SizedBox(height: 8),
              editKitCta,
            ],
          );
        }

        // Wide Desktop / Android Landscape Split-View (compact & zero wasted space!)
        final pos = studio.drumPadDockPosition;
        final controlColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            kitBar,
            const SizedBox(height: 8),
            kitModifierCard,
            const SizedBox(height: 8),
            editKitCta,
          ],
        );

        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          child: pos == DrumPadDockPosition.center
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      flex: 4,
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            kitBar,
                            const SizedBox(height: 8),
                            editKitCta,
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 7,
                      child: SingleChildScrollView(child: drumPreviewCard),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 4,
                      child: SingleChildScrollView(child: kitModifierCard),
                    ),
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: pos == DrumPadDockPosition.left
                      ? <Widget>[
                          Expanded(
                            flex: 6,
                            child: SingleChildScrollView(
                              child: drumPreviewCard,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 5,
                            child: SingleChildScrollView(
                              child: controlColumn,
                            ),
                          ),
                        ]
                      : <Widget>[
                          Expanded(
                            flex: 5,
                            child: SingleChildScrollView(
                              child: controlColumn,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 6,
                            child: SingleChildScrollView(
                              child: drumPreviewCard,
                            ),
                          ),
                        ],
                ),
        );
      },
    );
  }

  // -------------------------------------------------------------------------
  // DEPTH 1: EDIT KIT (Direct Individual Pad — Mixer moved to Bottom Mixer Tab)
  // -------------------------------------------------------------------------
  Widget _buildEditKitWorkspace(BuildContext context) {
    return _buildIndividualPadEditor(context);
  }

  Widget _buildIndividualPadEditor(BuildContext context) {
    final studio = widget.studio;
    final v = studio.activeVoiceParams;
    const accent = DtxTouchColors.accentKitEdit;

    final modeAndPositionBar = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SegmentedButton<PadViewMode>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity(horizontal: -3, vertical: -3),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              ),
            ),
            segments: const <ButtonSegment<PadViewMode>>[
              ButtonSegment<PadViewMode>(
                value: PadViewMode.drumKitVisual,
                icon: Icon(Icons.music_note_rounded, size: 13),
                label: Text('Drum Visual Mode', style: TextStyle(fontSize: 10.5)),
              ),
              ButtonSegment<PadViewMode>(
                value: PadViewMode.listGrid,
                icon: Icon(Icons.grid_view_rounded, size: 13),
                label: Text('36-Zone Matrix Mode',
                    style: TextStyle(fontSize: 10.5)),
              ),
            ],
            selected: <PadViewMode>{_padViewMode},
            onSelectionChanged: (s) => setState(() => _padViewMode = s.first),
          ),
          const SizedBox(width: 6),
          _buildPadPositionSwitcher(studio),
        ],
      ),
    );

    Widget buildPadOnlySurface({required bool compactVisual}) {
      if (_padViewMode == PadViewMode.drumKitVisual) {
        return DrumKitVisualView(
          studio: studio,
          qwerty: widget.qwerty,
          compact: compactVisual,
          accentColor: accent,
          showVoiceNavBar: false,
          onSecondaryTapZone: (z, p) => _showZoneContextMenu(context, z, p),
        );
      }
      return InteractiveDrumPadsPanel(
        studio: studio,
        qwerty: widget.qwerty,
        dockMode: PadDockMode.pinnedTop,
        initialViewMode: PadViewMode.listGrid,
      );
    }

    final instSelectionBar = QuickVoiceNavigationBar(
      key: const Key('edit_kit_inst_selection_bar'),
      studio: studio,
    );

    Widget buildTuningKnob({required double size}) => RotaryKnob(
          label: 'Tuning',
          value: v.tune,
          min: -24.0,
          max: 24.0,
          defaultValue: 0.0,
          decimals: 2,
          fineStep: 0.01,
          coarseStep: 0.5,
          valueText: v.tune.toStringAsFixed(2),
          size: size,
          accentColor: accent,
          onChanged: (val) {
            final raw = ((val * 100).round() + 2400).clamp(0, 4800);
            studio.updateActiveVoice(
              v.copyWith(tune: val),
              sysexOffset: 0x08,
              sysexData: <int>[(raw >> 7) & 0x7F, raw & 0x7F],
              description: '${studio.selectedZone.id} Tuning',
            );
          },
        );

    Widget buildMufflingFader({required double height}) => DtxBlockFader(
          label: 'Muffling',
          value: studio.activeMuffling.toDouble(),
          min: 0,
          max: 127,
          defaultValue: 0,
          height: height,
          width: height < 88 ? 42 : 48,
          accentColor: accent,
          onChanged: (val) => studio.setActiveMuffling(val.round()),
        );

    final layerLedRow = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        for (var li = 0; li < 4; li++)
          Builder(
            builder: (_) {
              const letters = <String>['A', 'B', 'C', 'D'];
              final layers = studio.layersForNote(studio.selectedMidiNote);
              final en = layers[li].enabled;
              final fl = studio.isLayerFlashing(
                li,
                midiNote: studio.selectedMidiNote,
              );
              return AnimatedContainer(
                duration: const Duration(milliseconds: 80),
                margin: const EdgeInsets.symmetric(horizontal: 2),
                width: 17,
                height: 15,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: fl
                      ? accent
                      : en
                          ? accent.withValues(alpha: 0.2)
                          : DtxTouchColors.surface,
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(
                    color: fl
                        ? Colors.white
                        : en
                            ? accent
                            : DtxTouchColors.border,
                  ),
                ),
                child: Text(
                  letters[li],
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                    color: fl
                        ? const Color(0xFF0A1014)
                        : en
                            ? accent
                            : DtxTouchColors.textSecondary,
                  ),
                ),
              );
            },
          ),
      ],
    );

    final layerCard = _PadActionCard(
      key: const Key('layer_sound_card_button'),
      icon: Icons.grid_view_rounded,
      title: 'Layer Sound',
      subtitle:
          'A/B/C/D (${studio.layersForNote(studio.selectedMidiNote).where((l) => l.enabled).length} active)',
      trailingBadge: layerLedRow,
      accent: accent,
      onTap: () => showLayerSoundModal(
        context,
        studio: studio,
        qwerty: widget.qwerty,
      ),
    );

    final effectCard = _PadActionCard(
      icon: Icons.auto_awesome_rounded,
      title: 'Effect / Voice',
      subtitle: 'EG & Filter · Send · Mode · Ins',
      accent: accent,
      onTap: () => widget.onDepthChanged(KitEditDepth.padEffect),
    );

    final padInfoHeader = Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Flexible(
                    child: Text(
                      studio.padDisplayName(studio.selectedZone.id),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                  if (studio.lockPad || studio.lockZone) ...<Widget>[
                    const SizedBox(width: 5),
                    Container(
                      key: const Key('pad_locked_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: DtxTouchColors.accentTriggerEdit
                            .withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: DtxTouchColors.accentTriggerEdit,
                          width: 0.9,
                        ),
                      ),
                      child: Text(
                        'LOCKED ${studio.targetLockBadgeLabel}',
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                          color: DtxTouchColors.accentTriggerEdit,
                        ),
                      ),
                    ),
                  ],
                  if (studio.noteHasExternalSampler(studio.selectedMidiNote)) ...<Widget>[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: DtxTouchColors.accentDetails
                            .withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: DtxTouchColors.accentDetails,
                          width: 0.9,
                        ),
                      ),
                      child: const Text(
                        'EXT WAV',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          color: DtxTouchColors.accentDetails,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              Text(
                studio.padVoiceSummary(studio.selectedMidiNote),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: DtxTouchColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Pad Copy / Swap / Init Tools',
          visualDensity: VisualDensity.compact,
          onPressed: () => showPadToolsDialog(context, studio: studio),
          icon: const Icon(Icons.swap_horiz_rounded, size: 18, color: accent),
        ),
        IconButton(
          tooltip: 'Rename Pad (${studio.selectedZone.id})',
          visualDensity: VisualDensity.compact,
          onPressed: () => showRenamePadDialog(
            context,
            studio: studio,
            zone: studio.selectedZone,
          ),
          icon: const Icon(Icons.edit_outlined, size: 17, color: accent),
        ),
      ],
    );

    Widget buildControlPanelCard({required bool dense}) => Container(
          padding: EdgeInsets.all(dense ? 6 : 8),
          decoration: BoxDecoration(
            color: DtxTouchColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: DtxTouchColors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              padInfoHeader,
              Divider(height: dense ? 6 : 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: buildTuningKnob(size: dense ? 56 : 70),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: buildMufflingFader(height: dense ? 74 : 96),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        layerCard,
                        SizedBox(height: dense ? 4 : 6),
                        effectCard,
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 700;
        final isCompactH = constraints.maxHeight < 520;

        // Point 2a: Android Portrait — ONLY Touch Pad Grid/Visual scrolls;
        // Inst Selection + Tuning/Muffling/Layer/Effect stay pinned at bottom!
        if (!isWide) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                modeAndPositionBar,
                const SizedBox(height: 4),
                Expanded(
                  child: SingleChildScrollView(
                    key: const Key('edit_kit_pad_scroll_area'),
                    padding: const EdgeInsets.only(bottom: 4),
                    child: buildPadOnlySurface(compactVisual: true),
                  ),
                ),
                const SizedBox(height: 4),
                Column(
                  key: const Key('edit_kit_pinned_bottom_dock'),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    instSelectionBar,
                    const SizedBox(height: 4),
                    buildControlPanelCard(dense: true),
                  ],
                ),
              ],
            ),
          );
        }

        // Point 2b: Wide Desktop / Android Landscape Split-View
        // Pad visual/matrix on left, Inst Selection directly ABOVE Tuning/Muffling/Layer/Effect on right!
        final pos = studio.drumPadDockPosition;
        final rightControlStack = Column(
          key: const Key('edit_kit_landscape_right_dock'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            instSelectionBar,
            SizedBox(height: isCompactH ? 4 : 6),
            buildControlPanelCard(dense: isCompactH),
          ],
        );

        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              modeAndPositionBar,
              const SizedBox(height: 4),
              Expanded(
                child: pos == DrumPadDockPosition.center
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Expanded(
                            flex: 3,
                            child: SingleChildScrollView(
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: DtxTouchColors.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border:
                                      Border.all(color: DtxTouchColors.border),
                                ),
                                child: Column(
                                  children: <Widget>[
                                    padInfoHeader,
                                    const Divider(height: 8),
                                    buildTuningKnob(size: 66),
                                    const SizedBox(height: 8),
                                    buildMufflingFader(height: 88),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 6,
                            child: SingleChildScrollView(
                              child: buildPadOnlySurface(compactVisual: true),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 3,
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  instSelectionBar,
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: DtxTouchColors.surface,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: DtxTouchColors.border,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: <Widget>[
                                        layerCard,
                                        const SizedBox(height: 6),
                                        effectCard,
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: pos == DrumPadDockPosition.left
                            ? <Widget>[
                                Expanded(
                                  flex: 6,
                                  child: SingleChildScrollView(
                                    child: buildPadOnlySurface(
                                      compactVisual: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 5,
                                  child: SingleChildScrollView(
                                    child: rightControlStack,
                                  ),
                                ),
                              ]
                            : <Widget>[
                                Expanded(
                                  flex: 5,
                                  child: SingleChildScrollView(
                                    child: rightControlStack,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 6,
                                  child: SingleChildScrollView(
                                    child: buildPadOnlySurface(
                                      compactVisual: true,
                                    ),
                                  ),
                                ),
                              ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PadActionCard extends StatelessWidget {
  const _PadActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
    this.trailingBadge,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;
  final Widget? trailingBadge;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: DtxTouchColors.bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: accent.withValues(alpha: 0.55)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        splashColor: accent.withValues(alpha: 0.24),
        highlightColor: accent.withValues(alpha: 0.12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(icon, size: 16, color: accent),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  color: DtxTouchColors.textSecondary,
                ),
              ),
              if (trailingBadge != null) ...<Widget>[
                const SizedBox(height: 5),
                trailingBadge!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
