// Tab 3: Mixer (Bottom Tab — Authentic Yamaha DTX Touch Purple #B388FF Accent)
//
// Unified 3-Tab Mixer Workspace with Ultra-Compact Android Headers (Point 8):
//   0. `Mixer Edit` : Complete DTX700 Kit Mixer (`Vol. & Pan`, `Reverb`,
//                     `Chorus`, `Variation`, Layer A–D, 15-Pad / 36-Zone)
//                     + Dual-Mode Drum Touch Pad (Visual / 36-Zone Matrix)
//                     + Portrait 2-Row Header & Landscape Single-Row Unified Header
//   1. `Master EQ`  : 5-Band Parametric Master EQ Graph + Table + Presets
//   2. `Phones EQ`  : 5-Band Parametric Phones EQ Graph + Table

import 'package:flutter/material.dart';

import '../core/ui_layout_mode.dart';
import '../menus/mixer_menu.dart';
import '../models/dtx700_state.dart';
import '../models/qwerty_mapping.dart';
import '../theme/dtx_touch_theme.dart';
import '../widgets/drum_kit_visual.dart';
import '../widgets/interactive_drum_pads.dart';
import '../widgets/parametric_eq_widget.dart';
import '../widgets/studio_widgets.dart';

class MasterEqScreen extends StatefulWidget {
  const MasterEqScreen({
    super.key,
    required this.studio,
    this.qwerty,
    this.initialSubTab = 0,
  });

  final Dtx700StudioController studio;
  final QwertyMappingController? qwerty;

  /// `0` = Mixer Edit (default), `1` = Master EQ, `2` = Phones EQ.
  final int initialSubTab;

  @override
  State<MasterEqScreen> createState() => _MasterEqScreenState();
}

class _MasterEqScreenState extends State<MasterEqScreen> {
  late int _subTab = widget.initialSubTab.clamp(0, 2);
  bool _showEqTouchPad = false;
  PadViewMode _eqPadMode = PadViewMode.drumKitVisual;

  Widget _buildMainTabSwitcher({required bool compact}) {
    return SegmentedButton<int>(
      key: const Key('bottom_mixer_mode_switcher'),
      showSelectedIcon: false,
      style: ButtonStyle(
        visualDensity: compact
            ? const VisualDensity(horizontal: -4, vertical: -4)
            : const VisualDensity(horizontal: -2, vertical: -3),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: WidgetStatePropertyAll<Size>(Size(0, compact ? 26 : 30)),
        padding: WidgetStatePropertyAll<EdgeInsets>(
          EdgeInsets.symmetric(horizontal: compact ? 5 : 8, vertical: 2),
        ),
      ),
      segments: <ButtonSegment<int>>[
        ButtonSegment<int>(
          value: 0,
          icon: compact ? null : const Icon(Icons.tune_rounded, size: 13),
          label: Text(
            'Mixer Edit',
            style: TextStyle(
              fontSize: compact ? 9.8 : 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        ButtonSegment<int>(
          value: 1,
          icon: compact ? null : const Icon(Icons.speaker_outlined, size: 13),
          label: Text(
            'Master EQ',
            style: TextStyle(
              fontSize: compact ? 9.8 : 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        ButtonSegment<int>(
          value: 2,
          icon: compact ? null : const Icon(Icons.headphones_outlined, size: 13),
          label: Text(
            'Phones EQ',
            style: TextStyle(
              fontSize: compact ? 9.8 : 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
      selected: <int>{_subTab},
      onSelectionChanged: (s) => setState(() => _subTab = s.first),
    );
  }

  @override
  Widget build(BuildContext context) {
    const accent = DtxTouchColors.accentMixer;
    return ValueListenableBuilder<UiLayoutMode>(
      valueListenable: UiLayoutConfig.mode,
      builder: (context, _, __) {
        final sz = MediaQuery.sizeOf(context);
        final isCompactMobile = UiLayoutConfig.isCompactLayout(context);

        // When on `Mixer Edit`, delegate header embedding to MixerMenuPage so
        // Portrait merges Main Tabs + Sub-Tabs into Row 1 and Landscape merges
        // ALL controls into a single unified horizontal header bar!
        if (_subTab == 0) {
          return MixerMenuPage(
            studio: widget.studio,
            qwerty: widget.qwerty,
            mainTabSwitcher: _buildMainTabSwitcher(compact: isCompactMobile),
          );
        }

        final isPhonesEq = _subTab == 2;
        return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Compact Top Bar: Mixer Edit | Master EQ | Phones EQ + Touch Pad Toggle
        Container(
          padding: const EdgeInsets.fromLTRB(8, 3, 8, 3),
          decoration: BoxDecoration(
            color: DtxTouchColors.surface,
            border: Border(
              bottom: BorderSide(
                color: DtxTouchColors.border.withValues(alpha: 0.65),
              ),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _buildMainTabSwitcher(compact: isCompactMobile),
                const SizedBox(width: 6),
                OutlinedButton.icon(
                  key: const Key('eq_toggle_pad_visibility'),
                  style: OutlinedButton.styleFrom(
                    visualDensity:
                        const VisualDensity(horizontal: -4, vertical: -4),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    foregroundColor: accent,
                    side: BorderSide(color: accent.withValues(alpha: 0.5)),
                  ),
                  onPressed: () =>
                      setState(() => _showEqTouchPad = !_showEqTouchPad),
                  icon: Icon(
                    _showEqTouchPad
                        ? Icons.visibility_off_outlined
                        : Icons.grid_view_rounded,
                    size: 12,
                  ),
                  label: Text(
                    isCompactMobile
                        ? (_showEqTouchPad ? 'Hide Pad' : 'Touch Pad')
                        : (_showEqTouchPad
                            ? 'Sembunyikan Pad'
                            : 'Tampilkan Pad'),
                    style: const TextStyle(
                      fontSize: 9.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (_showEqTouchPad) ...<Widget>[
                  const SizedBox(width: 5),
                  SegmentedButton<PadViewMode>(
                    key: const Key('eq_pad_mode_switcher'),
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
                    segments: <ButtonSegment<PadViewMode>>[
                      ButtonSegment<PadViewMode>(
                        value: PadViewMode.drumKitVisual,
                        icon: const Icon(Icons.music_note_rounded, size: 12),
                        label: Text(
                          isCompactMobile ? 'Visual' : 'Drum Visual Mode',
                          style: const TextStyle(fontSize: 9.8),
                        ),
                      ),
                      ButtonSegment<PadViewMode>(
                        value: PadViewMode.listGrid,
                        icon: const Icon(Icons.grid_view_rounded, size: 12),
                        label: Text(
                          isCompactMobile ? '36-Zone' : '36-Zone Matrix Mode',
                          style: const TextStyle(fontSize: 9.8),
                        ),
                      ),
                    ],
                    selected: <PadViewMode>{_eqPadMode},
                    onSelectionChanged: (s) =>
                        setState(() => _eqPadMode = s.first),
                  ),
                ],
              ],
            ),
          ),
        ),

        if (_showEqTouchPad)
          Container(
            key: const Key('eq_touch_pad_panel'),
            constraints: BoxConstraints(
              maxHeight: !isCompactMobile
                  ? 280
                  : (sz.height < 520 ? 150 : 210),
            ),
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
            decoration: BoxDecoration(
              color: DtxTouchColors.bg,
              border: Border(
                bottom: BorderSide(
                  color: DtxTouchColors.border.withValues(alpha: 0.65),
                ),
              ),
            ),
            child: SingleChildScrollView(
              child: _eqPadMode == PadViewMode.drumKitVisual
                  ? DrumKitVisualView(
                      studio: widget.studio,
                      qwerty: widget.qwerty,
                      compact: true,
                      accentColor: accent,
                      showVoiceNavBar: false,
                    )
                  : InteractiveDrumPadsPanel(
                      studio: widget.studio,
                      qwerty: widget.qwerty,
                      dockMode: PadDockMode.pinnedTop,
                      initialViewMode: PadViewMode.listGrid,
                    ),
            ),
          ),

        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 12),
            children: <Widget>[
              SectionCard(
                title: isPhonesEq
                    ? 'Phones EQ · 5-Band Parametric'
                    : 'Master EQ · 5-Band Parametric',
                subtitle: isPhonesEq
                    ? 'Independent 5-band headphone monitoring equalizer (Shelving / Peaking)'
                    : '5-band main output equalizer with official DTX700 presets (1 Flat – 5 Low Cut)',
                icon: isPhonesEq ? Icons.headphones : Icons.equalizer,
                trailing: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    isPhonesEq ? 'PHONES' : 'MAIN L/R',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ),
                child: ParametricEq5BandWidget(
                  studio: widget.studio,
                  isPhonesEq: isPhonesEq,
                ),
              ),
            ],
          ),
        ),
      ],
    );
      },
    );
  }
}
