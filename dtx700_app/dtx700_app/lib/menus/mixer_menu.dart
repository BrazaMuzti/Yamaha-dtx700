// Authentic Yamaha DTX700 Kit Mixer (4 Sub-Tabs matching Physical Module & PDF):
//   1. Vol. & Pan : Dual View Mode:
//                     - Mode A: Grouped Pad View (15 Main Pads with inline Zone Picker + All)
//                     - Mode B: Show All Channels (All 36 DTX700 Pad Zones)
//                   + Layer A | B | C | D selector + Granular Reset (Revert / Factory Default)
//                   + 1/2/3 Baris Grid, Hide/Show Channels, Fit to Screen / Normal Width
//   2. Reverb     : 4-Column Aligned Grid for all 10 official Reverb parameters + 15-Pad Sends
//                   + Block Reset & Per-Channel Send Reset (Revert / Factory Default)
//   3. Chorus     : 4-Column Aligned Grid for Chorus parameters + 15-Pad Sends + Granular Reset
//   4. Variation  : 4-Column Aligned Grid for 43 Official Types + Dynamic Params + 15-Pad Sends
//                   + Granular Reset

import 'dart:math' as math;

import 'package:dtx700_app/core/dtx700_data_list.dart';
import 'package:flutter/material.dart';

import '../core/ui_layout_mode.dart';
import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../models/qwerty_mapping.dart';
import '../theme/dtx_touch_theme.dart';
import '../widgets/drum_kit_visual.dart';
import '../widgets/interactive_drum_pads.dart';
import '../widgets/param_controls.dart';
import '../widgets/rotary_controls.dart';

class _ZoneChoice {
  const _ZoneChoice(this.shortLabel, this.zoneIds);
  final String shortLabel;
  final List<String> zoneIds;
}

class _GroupedPadSpec {
  const _GroupedPadSpec({
    required this.label,
    required this.primaryZoneId,
    this.zones = const <_ZoneChoice>[],
    this.allZoneIds,
  });

  final String label;
  final String primaryZoneId;
  final List<_ZoneChoice> zones;
  final List<String>? allZoneIds;

  bool get hasMultiZones => zones.length > 1;

  List<String> get resolvedAllZones {
    if (allZoneIds != null && allZoneIds!.isNotEmpty) return allZoneIds!;
    if (zones.isEmpty) return <String>[primaryZoneId];
    final seen = <String>{};
    final out = <String>[];
    for (final z in zones) {
      for (final id in z.zoneIds) {
        if (seen.add(id)) out.add(id);
      }
    }
    return out;
  }
}

/// 15 Main Yamaha DTX700 Pads with exact inline Zone Pickers + `All` grouping.
const List<_GroupedPadSpec> _kGroupedPadSpecs = <_GroupedPadSpec>[
  _GroupedPadSpec(label: 'Kick', primaryZoneId: 'Kick'),
  _GroupedPadSpec(
    label: 'Snare',
    primaryZoneId: 'SnareHd',
    zones: <_ZoneChoice>[
      _ZoneChoice('Head', <String>['SnareHd']),
      _ZoneChoice('OpRm', <String>['SnareOp']),
      _ZoneChoice('ClRm', <String>['SnareCl']),
    ],
  ),
  _GroupedPadSpec(
    label: 'Tom1',
    primaryZoneId: 'Tom1Hd',
    zones: <_ZoneChoice>[
      _ZoneChoice('Head', <String>['Tom1Hd']),
      _ZoneChoice('Rm1', <String>['Tom1Rm1']),
      _ZoneChoice('Rm2', <String>['Tom1Rm2']),
    ],
  ),
  _GroupedPadSpec(
    label: 'Tom2',
    primaryZoneId: 'Tom2Hd',
    zones: <_ZoneChoice>[
      _ZoneChoice('Head', <String>['Tom2Hd']),
      _ZoneChoice('Rm1', <String>['Tom2Rm1']),
      _ZoneChoice('Rm2', <String>['Tom2Rm2']),
    ],
  ),
  _GroupedPadSpec(
    label: 'Tom3',
    primaryZoneId: 'Tom3Hd',
    zones: <_ZoneChoice>[
      _ZoneChoice('Head', <String>['Tom3Hd']),
      _ZoneChoice('Rm1', <String>['Tom3Rm1']),
      _ZoneChoice('Rm2', <String>['Tom3Rm2']),
    ],
  ),
  _GroupedPadSpec(
    label: 'Hi-Hat',
    primaryZoneId: 'HHBwCl',
    zones: <_ZoneChoice>[
      _ZoneChoice('Cl', <String>['HHBwCl']),
      _ZoneChoice('Op', <String>['HHBwOp']),
      _ZoneChoice('Ft/Sp', <String>['HHFtCl', 'HHSplsh']),
    ],
    allZoneIds: <String>[
      'HHBwCl',
      'HHEgCl',
      'HHBwOp',
      'HHEgOp',
      'HHFtCl',
      'HHSplsh',
    ],
  ),
  _GroupedPadSpec(
    label: 'Crash1',
    primaryZoneId: 'Crash1Bw',
    zones: <_ZoneChoice>[
      _ZoneChoice('Bow', <String>['Crash1Bw']),
      _ZoneChoice('Edge', <String>['Crash1Eg']),
      _ZoneChoice('Cup', <String>['Crash1Cp']),
    ],
  ),
  _GroupedPadSpec(
    label: 'Crash2',
    primaryZoneId: 'Crash2Bw',
    zones: <_ZoneChoice>[
      _ZoneChoice('Bow', <String>['Crash2Bw']),
      _ZoneChoice('Edge', <String>['Crash2Eg']),
      _ZoneChoice('Cup', <String>['Crash2Cp']),
    ],
  ),
  _GroupedPadSpec(
    label: 'Ride',
    primaryZoneId: 'RideBw',
    zones: <_ZoneChoice>[
      _ZoneChoice('Bow', <String>['RideBw']),
      _ZoneChoice('Edge', <String>['RideEg']),
      _ZoneChoice('Cup', <String>['RideCp']),
    ],
  ),
  _GroupedPadSpec(label: 'Pad10', primaryZoneId: 'Pad10'),
  _GroupedPadSpec(
    label: 'Pad11',
    primaryZoneId: 'Pad11Hd',
    zones: <_ZoneChoice>[
      _ZoneChoice('Head', <String>['Pad11Hd']),
      _ZoneChoice('Rm1', <String>['Pad11Rm1']),
      _ZoneChoice('Rm2', <String>['Pad11Rm2']),
    ],
  ),
  _GroupedPadSpec(label: 'Pad12/HHKick', primaryZoneId: 'HHKick'),
  _GroupedPadSpec(
    label: 'Pad13',
    primaryZoneId: 'SnrHdOff',
    zones: <_ZoneChoice>[
      _ZoneChoice('HdOff', <String>['SnrHdOff']),
      _ZoneChoice('OpOff', <String>['SnrOpOff']),
      _ZoneChoice('ClOff', <String>['SnrClOff']),
    ],
  ),
  _GroupedPadSpec(label: 'Pad14', primaryZoneId: 'HHEgCl'),
  _GroupedPadSpec(label: 'Pad15', primaryZoneId: 'HHEgOp'),
];

/// Exact 7 Reverb types in Yamaha DTX700 firmware order (`dtx700_en_dl_a0.pdf` p.12).
const List<String> kOrderedReverbTypes = <String>[
  'No Effect',
  'R3 Hall',
  'SPX Hall',
  'R3 Room',
  'SPX Room',
  'R3 Plate',
  'SPX Stage',
];

/// Exact 7 Chorus types in Yamaha DTX700 firmware order (`dtx700_en_dl_a0.pdf` p.12).
const List<String> kOrderedChorusTypes = <String>[
  'No Effect',
  'G Chorus',
  '2 Modulator',
  'SPX Chorus',
  'Symphonic',
  'SPX Flanger',
  'TempoFlanger',
];

/// Exact 43 Variation types in Yamaha DTX700 firmware order (`dtx700_en_dl_a0.pdf` p.11).
const List<String> kOrderedVariationTypes = <String>[
  'No Effect',
  'Compressor',
  'MltBndComp',
  '3 Band EQ',
  'Vintage EQ',
  'Enhancer',
  'SPX Flanger',
  'TempoFlanger',
  'PhaserMono',
  'PhaserStereo',
  'TempoPhaser',
  'AmpSim 1',
  'AmpSim 2',
  'CompDist',
  'CompDistDly',
  'AutoWah',
  'TouchWah',
  'TouchWahDist',
  'SPX Hall',
  'SPX Room',
  'SPX Stage',
  'R3 Hall',
  'R3 Room',
  'R3 Plate',
  'EarlyRef',
  'GateReverb',
  'ReverseGate',
  'G Chorus',
  '2 Modulator',
  'SPX Chorus',
  'Symphonic',
  'Ensemble',
  'AutoPan',
  'Tremolo',
  'RotarySp',
  'CrossDelay',
  'TempoCrosDly',
  'TempoDlyMono',
  'TempoDlySt',
  'Delay LR',
  'Delay LCR',
  'Delay LR St',
  'Isolator',
  'Telephone',
  'Talking Mod',
  'PitchChange',
];

class MixerMenuPage extends StatefulWidget {
  const MixerMenuPage({
    super.key,
    required this.studio,
    this.qwerty,
    this.mainTabSwitcher,
    this.initialSubTab = 0,
  });

  final Dtx700StudioController studio;
  final QwertyMappingController? qwerty;
  final Widget? mainTabSwitcher;
  final int initialSubTab;

  @override
  State<MixerMenuPage> createState() => _MixerMenuPageState();
}

class _MixerMenuPageState extends State<MixerMenuPage> {
  static const double _kNormalChannelWidth = 98.0;
  static const double _kMinReadableCardHeight = 132.0;

  late int _subTab = widget.initialSubTab.clamp(0, 3);
  bool _fitToScreen = false;
  bool _showTouchPad = false;
  bool _userPickedPortraitRows = false;
  int? _customCols; // null = Auto, or 4, 5, 6, 8
  PadViewMode _padViewMode = PadViewMode.drumKitVisual;
  int _effectColsPortrait = 2; // 1..4 columns for Portrait
  int _effectColsLandscape = 4; // 4..8 columns for Landscape
  final ScrollController _volScroll = ScrollController();
  final ScrollController _allZonesScroll = ScrollController();
  final ScrollController _fxSendScroll = ScrollController();

  int _effectiveRowCount(BuildContext context, Dtx700StudioController studio) {
    final isCompactPortrait = UiLayoutConfig.isCompactPortrait(context);
    if (isCompactPortrait && !_userPickedPortraitRows) {
      return 3;
    }
    return studio.mixerGridRows.clamp(1, 3);
  }

  /// Per-pad selected zone index in Grouped Pad View:
  ///   `0..zones.length-1` -> individual zone tab (e.g., `Head`, `OpRm`, `ClRm`)
  ///   `-1` -> `All` (edits all zones of that pad proportionally & simultaneously)
  final Map<String, int> _selectedZoneIdxByPad = <String, int>{};

  int _lastObservedPadHitRev = -1;
  String? _lastObservedZoneId;

  static const List<String> _tabs = <String>[
    'Vol. & Pan',
    'Reverb',
    'Chorus',
    'Variation',
  ];

  @override
  void initState() {
    super.initState();
    _syncZoneFromStudio(notify: false);
    widget.studio.addListener(_onStudioUpdated);
  }

  @override
  void didUpdateWidget(covariant MixerMenuPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.studio != widget.studio) {
      oldWidget.studio.removeListener(_onStudioUpdated);
      widget.studio.addListener(_onStudioUpdated);
      _syncZoneFromStudio(notify: false);
    }
  }

  @override
  void dispose() {
    widget.studio.removeListener(_onStudioUpdated);
    _volScroll.dispose();
    _allZonesScroll.dispose();
    _fxSendScroll.dispose();
    super.dispose();
  }

  void _onStudioUpdated() {
    if (!mounted) return;
    _syncZoneFromStudio(notify: true);
  }

  /// Auto-Select Zone in `Vol. & Pan` whenever a physical drum pad is struck
  /// or a QWERTY key is pressed (e.g., SnareOp -> Snare `OpRm`, RideCp -> Ride `Cup`),
  /// respecting `Lock Zone` and `Lock Pad`.
  void _syncZoneFromStudio({required bool notify}) {
    final studio = widget.studio;
    final hitRev = studio.padHitRevision;
    final zoneId = studio.lastTriggeredZoneId ?? studio.selectedZoneId;
    if (hitRev == _lastObservedPadHitRev && zoneId == _lastObservedZoneId) {
      return;
    }
    _lastObservedPadHitRev = hitRev;
    _lastObservedZoneId = zoneId;
    if (studio.lockZone || studio.lockPad) return;

    for (final pad in _kGroupedPadSpecs) {
      if (!pad.hasMultiZones) continue;
      for (var zIdx = 0; zIdx < pad.zones.length; zIdx++) {
        if (pad.zones[zIdx].zoneIds.contains(zoneId)) {
          if (_selectedZoneIdxByPad[pad.label] != zIdx) {
            if (notify) {
              setState(() => _selectedZoneIdxByPad[pad.label] = zIdx);
            } else {
              _selectedZoneIdxByPad[pad.label] = zIdx;
            }
          }
          return;
        }
      }
    }
  }

  int _activeZoneSelection(_GroupedPadSpec pad) {
    if (!pad.hasMultiZones) return 0;
    return _selectedZoneIdxByPad[pad.label] ?? 0;
  }

  List<String> _activeZonesForPad(_GroupedPadSpec pad) {
    if (!pad.hasMultiZones) return <String>[pad.primaryZoneId];
    final sel = _activeZoneSelection(pad);
    if (sel < 0 || sel >= pad.zones.length) {
      return pad.resolvedAllZones;
    }
    return pad.zones[sel].zoneIds;
  }

  Future<void> _openHideShowChannelsDialog(
    Dtx700StudioController studio,
  ) async {
    await showDialog<void>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setLocal) => AlertDialog(
                  backgroundColor: DtxTouchColors.surface,
                  title: const Row(
                    children: <Widget>[
                      Icon(Icons.visibility_outlined, size: 20),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Hide / Show Mixer Channels (15 Pads)',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  content: SizedBox(
                    width: 380,
                    height: 360,
                    child: ListView(
                      children: <Widget>[
                        for (final ch in _kGroupedPadSpecs)
                          CheckboxListTile(
                            dense: true,
                            title: Text(
                              '${ch.label} (${ch.primaryZoneId})',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            value: !studio.isMixerChannelHidden(ch.label),
                            onChanged: (vis) {
                              if (vis == null) return;
                              studio.setMixerChannelVisible(ch.label, vis);
                              setLocal(() {});
                            },
                          ),
                      ],
                    ),
                  ),
                  actions: <Widget>[
                    TextButton(
                      onPressed: () {
                        studio.showAllMixerChannels();
                        setLocal(() {});
                      },
                      child: const Text('Tampilkan Semua'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Selesai'),
                    ),
                  ],
                ),
          ),
    );
  }

  /// Responsive N-Column Aligned Grid (`forcedCols` overrides auto breakpoints;
  /// otherwise `4 cols` on desktop >= 860px, `2 cols` on tablet >= 520px).
  Widget _buildFourColumnGrid(
    List<Widget> items, {
    double spacing = 6,
    double runSpacing = 5,
    int mobileCols = 1,
    int? forcedCols,
  }) {
    if (items.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = (forcedCols ??
                (constraints.maxWidth >= 860
                    ? 4
                    : (constraints.maxWidth >= 520 ? 2 : mobileCols)))
            .clamp(1, 8);
        final rows = <List<Widget>>[];
        for (var i = 0; i < items.length; i += cols) {
          rows.add(items.sublist(i, (i + cols).clamp(0, items.length)));
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (var r = 0; r < rows.length; r++) ...<Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (var c = 0; c < rows[r].length; c++) ...<Widget>[
                    Expanded(child: rows[r][c]),
                    if (c < cols - 1) SizedBox(width: spacing),
                  ],
                  for (var pad = rows[r].length; pad < cols; pad++) ...<Widget>[
                    const Expanded(child: SizedBox.shrink()),
                    if (pad < cols - 1) SizedBox(width: spacing),
                  ],
                ],
              ),
              if (r < rows.length - 1) SizedBox(height: runSpacing),
            ],
          ],
        );
      },
    );
  }

  /// Build grouped 15-pad channel strips with exact dynamic viewport height &
  /// width math:
  /// - Portrait (`1`, `2`, or `3 Baris`): auto-fits `cardHeight` from exact
  ///   remaining viewport height above the bottom tab bar so all rows fill 100%
  ///   without hidden vertical scroll or clipping.
  /// - Landscape (`Normal Width` vs `Fit to Screen` + custom Rows `1/2/3` &
  ///   custom Columns `Auto/4/5/6/8`): uses consistent `98.0 px` strip width
  ///   in `Normal Width` (matching Portrait) and exact full-width/full-height
  ///   division in `Fit to Screen`.
  Widget _buildGroupedChannelDeck({
    required ScrollController controller,
    required double viewportHeight,
    required Widget Function(
      BuildContext context,
      _GroupedPadSpec pad,
      double stripWidth,
      double cardHeight,
      bool compact,
    )
    itemBuilder,
  }) {
    final studio = widget.studio;
    final visibleChannels = _kGroupedPadSpecs
        .where((c) => !studio.isMixerChannelHidden(c.label))
        .toList(growable: false);
    if (visibleChannels.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: OutlinedButton.icon(
            onPressed: studio.showAllMixerChannels,
            icon: const Icon(Icons.visibility),
            label: const Text('Semua channel disembunyikan · Tampilkan Semua'),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final count = visibleChannels.length;
        final isCompactPortrait = UiLayoutConfig.isCompactPortrait(context);
        final rowCount = _effectiveRowCount(context, studio);
        final colCount =
            (_customCols ?? (count / rowCount).ceil()).clamp(1, count);

        final rows = <List<_GroupedPadSpec>>[];
        for (var i = 0; i < count; i += colCount) {
          rows.add(visibleChannels.sublist(i, (i + colCount).clamp(0, count)));
        }
        final actualRows = rows.length.clamp(1, count);

        const double hGap = 4.0;
        const double vGap = 4.0;
        const double minFitWidth = 44.0;
        final double rawFitCellW =
            (constraints.maxWidth - hGap * (colCount - 1)) / colCount;
        final bool fitNeedsHScroll = _fitToScreen && rawFitCellW < minFitWidth;
        final bool needsHScroll =
            fitNeedsHScroll ||
            (!_fitToScreen &&
                (colCount * _kNormalChannelWidth + hGap * (colCount - 1) >
                    constraints.maxWidth));
        // Outer vertical padding (8.0) + horizontal scrollbar bottom pad (6.0) + 1.0 rounding margin
        final double verticalPadding = needsHScroll ? 15.0 : 9.0;
        final double rawCardH =
            (viewportHeight - verticalPadding - vGap * (actualRows - 1)) /
            actualRows;

        // Portrait auto-fits 1/2/3 rows strictly inside viewport height!
        // Landscape auto-fits whenever readable (>= 132px), falling back to a
        // smooth vertical scroll only on ultra-short viewports (e.g. 390px tall
        // landscape phone with 3 rows) to prevent any RenderFlex overflow.
        final bool forcePortraitFit =
            isCompactPortrait && _customCols == null && actualRows <= 3;
        final bool needsVScroll =
            !forcePortraitFit && rawCardH < _kMinReadableCardHeight;
        final double cardHeight =
            needsVScroll
                ? 148.0
                : (forcePortraitFit
                    ? math.max(92.0, rawCardH)
                    : rawCardH.clamp(_kMinReadableCardHeight, 440.0));

        final Key gridKey =
            isCompactPortrait && actualRows == 3
                ? const Key('mixer_android_portrait_3row_grid')
                : const Key('mixer_grouped_channel_grid');

        Widget buildGridContent() {
          if (_fitToScreen && !fitNeedsHScroll) {
            final cellWidth = rawFitCellW.clamp(minFitWidth, 280.0);
            final compact = cellWidth < 116.0 || cardHeight < 250.0;
            return Column(
              key: gridKey,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (var r = 0; r < rows.length; r++) ...<Widget>[
                  Row(
                    children: <Widget>[
                      for (var c = 0; c < rows[r].length; c++) ...<Widget>[
                        Expanded(
                          child: SizedBox(
                            height: cardHeight,
                            child: itemBuilder(
                              context,
                              rows[r][c],
                              cellWidth,
                              cardHeight,
                              compact,
                            ),
                          ),
                        ),
                        if (c < rows[r].length - 1) const SizedBox(width: hGap),
                      ],
                      for (var p = rows[r].length; p < colCount; p++) ...<Widget>[
                        const SizedBox(width: hGap),
                        const Expanded(child: SizedBox.shrink()),
                      ],
                    ],
                  ),
                  if (r < rows.length - 1) const SizedBox(height: vGap),
                ],
              ],
            );
          }

          // Normal Width (`98.0 px`) or narrow Fit-to-Screen fallback (`56.0 px` with horizontal scroll)
          final double stripW = fitNeedsHScroll ? 56.0 : _kNormalChannelWidth;
          final rowsColumn = Column(
            key: needsHScroll ? null : gridKey,
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (var r = 0; r < rows.length; r++) ...<Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (var c = 0; c < rows[r].length; c++) ...<Widget>[
                      SizedBox(
                        width: stripW,
                        height: cardHeight,
                        child: itemBuilder(
                          context,
                          rows[r][c],
                          stripW,
                          cardHeight,
                          true,
                        ),
                      ),
                      if (c < rows[r].length - 1) const SizedBox(width: hGap),
                    ],
                  ],
                ),
                if (r < rows.length - 1) const SizedBox(height: vGap),
              ],
            ],
          );

          if (!needsHScroll) {
            return rowsColumn;
          }
          return Scrollbar(
            controller: controller,
            thumbVisibility: true,
            interactive: true,
            child: SingleChildScrollView(
              key: gridKey,
              controller: controller,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: 6),
              child: rowsColumn,
            ),
          );
        }

        final content = Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: buildGridContent(),
        );

        if (needsVScroll) {
          return SingleChildScrollView(
            key: const Key('mixer_scrollable_body'),
            child: content,
          );
        }
        return SizedBox(
          key: const Key('mixer_scrollable_body'),
          height: viewportHeight,
          child: Align(alignment: Alignment.topCenter, child: content),
        );
      },
    );
  }

  /// Mode B: Show All 36 Individual DTX700 Zones supporting 1/2/3 Baris,
  /// Custom Columns (Auto/4/5/6/8), Normal Width (98px), and Fit to Screen!
  Widget _buildAll36ZonesGrid(
    BuildContext context,
    Dtx700StudioController studio,
    Color accent, {
    required double viewportHeight,
  }) {
    final layerIdx = studio.mixerActiveLayer;
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = kAll36PadZones.length;
        final isCompactPortrait = UiLayoutConfig.isCompactPortrait(context);
        final rowCount = _effectiveRowCount(context, studio);
        final defaultFitCols =
            constraints.maxWidth >= 1220
                ? 9
                : (constraints.maxWidth >= 860
                    ? 6
                    : (constraints.maxWidth >= 520 ? 5 : 4));
        final int colCount =
            _customCols != null
                ? _customCols!.clamp(1, count)
                : (!_fitToScreen
                    ? (count / rowCount).ceil().clamp(1, count)
                    : defaultFitCols);

        final rows = <List<DtxPadZone>>[];
        for (var i = 0; i < count; i += colCount) {
          rows.add(kAll36PadZones.sublist(i, (i + colCount).clamp(0, count)));
        }
        final actualRows = rows.length.clamp(1, count);
        const double hGap = 4.0;
        const double vGap = 4.0;

        if (!_fitToScreen) {
          const normalW = _kNormalChannelWidth;
          final bool needsHScroll =
              colCount * normalW + hGap * (colCount - 1) > constraints.maxWidth;
          // Outer vertical padding (8.0) + horizontal scrollbar bottom pad (6.0) + 1.0 rounding margin
        final double verticalPadding = needsHScroll ? 15.0 : 9.0;
          final double rawCardH =
              (viewportHeight - verticalPadding - vGap * (actualRows - 1)) /
              actualRows;
          final bool forcePortraitFit =
              isCompactPortrait && _customCols == null && actualRows <= 3;
          final bool needsVScroll =
              !forcePortraitFit && rawCardH < _kMinReadableCardHeight;
          final double cardHeight =
              needsVScroll
                  ? 160.0
                  : (forcePortraitFit
                      ? math.max(92.0, rawCardH)
                      : rawCardH.clamp(_kMinReadableCardHeight, 360.0));

          final colWidget = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (var r = 0; r < rows.length; r++) ...<Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (var c = 0; c < rows[r].length; c++) ...<Widget>[
                      SizedBox(
                        width: normalW,
                        height: cardHeight,
                        child: _buildSingleZoneStripCard(
                          studio: studio,
                          zone: rows[r][c],
                          layerIdx: layerIdx,
                          accent: accent,
                          cardHeight: cardHeight,
                          compact: true,
                        ),
                      ),
                      if (c < rows[r].length - 1) const SizedBox(width: hGap),
                    ],
                  ],
                ),
                if (r < rows.length - 1) const SizedBox(height: vGap),
              ],
            ],
          );

          final body = Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child:
                needsHScroll
                    ? Scrollbar(
                      controller: _allZonesScroll,
                      thumbVisibility: true,
                      interactive: true,
                      child: SingleChildScrollView(
                        key: const Key('mixer_show_all_normal_scroll'),
                        controller: _allZonesScroll,
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.only(bottom: 6),
                        child: colWidget,
                      ),
                    )
                    : colWidget,
          );

          if (needsVScroll) {
            return SingleChildScrollView(
              key: const Key('mixer_scrollable_body'),
              child: body,
            );
          }
          return SizedBox(
            key: const Key('mixer_scrollable_body'),
            height: viewportHeight,
            child: Align(alignment: Alignment.topCenter, child: body),
          );
        }

        // Fit to Screen for Show All (36 Zones): auto-fit width to `colCount` columns,
        // and auto-fit visible row height to `rowCount` per screen!
        final cellWidth = ((constraints.maxWidth - hGap * (colCount - 1)) /
                colCount)
            .clamp(54.0, 220.0);
        final visibleRows = math.min(actualRows, rowCount);
        final rawVisibleH =
            (viewportHeight - 8.0 - vGap * (visibleRows - 1)) / visibleRows;
        final cardHeight = rawVisibleH.clamp(148.0, 280.0);
        final compact = cellWidth < 106.0 || cardHeight < 245.0;

        return SingleChildScrollView(
          key: const Key('mixer_scrollable_body'),
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            key: const Key('mixer_show_all_fit_grid'),
            children: <Widget>[
              for (var r = 0; r < rows.length; r++) ...<Widget>[
                Row(
                  children: <Widget>[
                    for (var c = 0; c < rows[r].length; c++) ...<Widget>[
                      Expanded(
                        child: SizedBox(
                          height: cardHeight,
                          child: _buildSingleZoneStripCard(
                            studio: studio,
                            zone: rows[r][c],
                            layerIdx: layerIdx,
                            accent: accent,
                            cardHeight: cardHeight,
                            compact: compact,
                          ),
                        ),
                      ),
                      if (c < rows[r].length - 1) const SizedBox(width: hGap),
                    ],
                    for (var p = rows[r].length; p < colCount; p++) ...<Widget>[
                      const SizedBox(width: hGap),
                      const Expanded(child: SizedBox.shrink()),
                    ],
                  ],
                ),
                if (r < rows.length - 1) const SizedBox(height: vGap),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildSingleZoneStripCard({
    required Dtx700StudioController studio,
    required DtxPadZone zone,
    required int layerIdx,
    required Color accent,
    required bool compact,
    double cardHeight = 280.0,
  }) {
    final layerParams = studio.layerParamsForZone(zone.id, layerIdx);
    final voice = layerParams.voice;
    final selected = studio.selectedZoneId == zone.id;
    final muted = studio.isZoneMuted(zone.id);
    final soloed = studio.isZoneSoloed(zone.id);
    final padLabel = studio.padDisplayName(zone.id, fallback: zone.id);
    final catIdx = voice.voiceCategory.clamp(0, kVoiceCategories.length - 1);
    final liveNote = studio.resolvedNoteForZoneLayer(zone.id, layerIdx);
    final voiceSummary =
        layerIdx == 0
            ? studio.padVoiceSummary(liveNote)
            : (layerParams.enabled
                ? 'L${const ['A', 'B', 'C', 'D'][layerIdx]}: ${studio.formatVoiceLabel(catIdx, voice.voiceNumber)}'
                : 'L${const ['A', 'B', 'C', 'D'][layerIdx]}: OFF');
    final tight = cardHeight < 245.0;
    final ultraTight = cardHeight < 190.0;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 3 : 6,
        vertical: ultraTight ? 2 : (tight ? 3 : 5),
      ),
      decoration: BoxDecoration(
        color:
            selected ? accent.withValues(alpha: 0.14) : DtxTouchColors.surface,
        borderRadius: BorderRadius.circular(tight ? 9 : 11),
        border: Border.all(
          width: selected ? 1.5 : 1,
          color: selected ? accent : DtxTouchColors.border,
        ),
      ),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: InkWell(
                  onTap: () => studio.triggerPadZone(zone, 96),
                  borderRadius: BorderRadius.circular(5),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: ultraTight ? 1 : 2,
                    ),
                    decoration: BoxDecoration(
                      color: DtxTouchColors.bg,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          padLabel,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: ultraTight ? 8.5 : (compact ? 9.5 : 10.5),
                            fontWeight: FontWeight.w800,
                            color:
                                selected ? accent : DtxTouchColors.textPrimary,
                          ),
                        ),
                        if (!ultraTight)
                          Text(
                            voiceSummary,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 7.5,
                              color: DtxTouchColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              _GranularResetMenuButton(
                key: Key('zone_reset_${zone.id}'),
                tooltip: 'Reset ${zone.id} Vol & Pan',
                accent: accent,
                iconOnly: true,
                onReset:
                    (factoryDefault) => studio.resetZoneLayerVolPan(
                      zone.id,
                      layerIdx,
                      factoryDefault: factoryDefault,
                    ),
              ),
            ],
          ),
          SizedBox(height: ultraTight ? 1 : 2),
          Expanded(
            child: LayoutBuilder(
              builder: (context, fc) {
                final barH = (fc.maxHeight - 36.0).clamp(24.0, 180.0);
                return Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: DtxBlockFader(
                      label: 'Vol',
                      value: voice.volume.toDouble(),
                      min: 0,
                      max: 127,
                      defaultValue: 100,
                      height: barH,
                      width: compact ? 28 : 36,
                      accentColor: accent,
                      onChanged:
                          (v) => studio.setLayerVolumePanForZone(
                            zone.id,
                            layerIdx,
                            volume: v.round(),
                          ),
                    ),
                  ),
                );
              },
            ),
          ),
          SizedBox(height: ultraTight ? 1 : 2),
          SizedBox(
            height: ultraTight ? 26 : (tight ? 34 : 50),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: RotaryKnob(
                label: 'Pan',
                value: voice.pan.toDouble(),
                min: -64,
                max: 63,
                defaultValue: 0,
                valueText:
                    voice.pan == 0
                        ? 'C'
                        : (voice.pan < 0 ? 'L${-voice.pan}' : 'R${voice.pan}'),
                size: tight ? 24 : 30,
                accentColor: accent,
                onChanged:
                    (v) => studio.setLayerVolumePanForZone(
                      zone.id,
                      layerIdx,
                      pan: v.round(),
                    ),
              ),
            ),
          ),
          SizedBox(height: ultraTight ? 1 : 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                _MiniMS(
                  label: 'M',
                  active: muted,
                  compact: tight,
                  color: Colors.redAccent,
                  onTap: () => studio.toggleMuteZone(zone.id),
                ),
                const SizedBox(width: 4),
                _MiniMS(
                  label: 'S',
                  active: soloed,
                  compact: tight,
                  color: DtxTouchColors.accentTriggerEdit,
                  onTap: () => studio.toggleSoloZone(zone.id),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const ButtonStyle _microSegStyle = ButtonStyle(
    visualDensity: VisualDensity(horizontal: -4, vertical: -4),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    minimumSize: WidgetStatePropertyAll<Size>(Size(0, 26)),
    padding: WidgetStatePropertyAll<EdgeInsets>(
      EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    ),
  );

  Widget _buildWidthModeToggle(Color accent) {
    return SegmentedButton<bool>(
      key: const Key('mixer_width_toggle'),
      showSelectedIcon: false,
      style: _microSegStyle,
      segments: const <ButtonSegment<bool>>[
        ButtonSegment<bool>(
          value: false,
          icon: Icon(Icons.view_carousel_outlined, size: 12),
          label: Text('Normal Width', style: TextStyle(fontSize: 9.8)),
        ),
        ButtonSegment<bool>(
          value: true,
          icon: Icon(Icons.fit_screen_outlined, size: 12),
          label: Text('Fit to Screen', style: TextStyle(fontSize: 9.8)),
        ),
      ],
      selected: <bool>{_fitToScreen},
      onSelectionChanged: (s) => setState(() => _fitToScreen = s.first),
    );
  }

  Widget _vSep() => Container(
    width: 1,
    height: 22,
    margin: const EdgeInsets.symmetric(horizontal: 5),
    color: DtxTouchColors.border.withValues(alpha: 0.7),
  );

  Widget _buildSubTabPills(Color accent, {required bool compact}) {
    return Row(
      mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
      children: <Widget>[
        for (var i = 0; i < _tabs.length; i++)
          if (compact)
            Padding(
              padding: EdgeInsets.only(right: i < 3 ? 3 : 0),
              child: InkWell(
                onTap: () => setState(() => _subTab = i),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 4,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color:
                        _subTab == i
                            ? accent.withValues(alpha: 0.22)
                            : DtxTouchColors.surface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color:
                          _subTab == i
                              ? accent
                              : DtxTouchColors.border.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Text(
                    _tabs[i],
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 9.8,
                      fontWeight:
                          _subTab == i ? FontWeight.w800 : FontWeight.w600,
                      color:
                          _subTab == i ? accent : DtxTouchColors.textSecondary,
                    ),
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: i < 3 ? 4 : 0),
                child: InkWell(
                  onTap: () => setState(() => _subTab = i),
                  borderRadius: BorderRadius.circular(7),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color:
                          _subTab == i
                              ? accent.withValues(alpha: 0.2)
                              : DtxTouchColors.surface,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color:
                            _subTab == i
                                ? accent
                                : DtxTouchColors.border.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Text(
                      _tabs[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight:
                            _subTab == i ? FontWeight.w800 : FontWeight.w600,
                        color:
                            _subTab == i
                                ? accent
                                : DtxTouchColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildLayerSelector(
    Dtx700StudioController studio, {
    required bool shortLetters,
  }) {
    final layerIdx = studio.mixerActiveLayer;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SegmentedButton<int>(
          key: const Key('mixer_layer_selector'),
          showSelectedIcon: false,
          style: _microSegStyle,
          segments: <ButtonSegment<int>>[
            ButtonSegment<int>(
              value: 0,
              label: Text(
                shortLetters ? 'A' : 'Layer A',
                style: const TextStyle(
                  fontSize: 9.8,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            ButtonSegment<int>(
              value: 1,
              label: Text(
                shortLetters ? 'B' : 'Layer B',
                style: const TextStyle(
                  fontSize: 9.8,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            ButtonSegment<int>(
              value: 2,
              label: Text(
                shortLetters ? 'C' : 'Layer C',
                style: const TextStyle(
                  fontSize: 9.8,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            ButtonSegment<int>(
              value: 3,
              label: Text(
                shortLetters ? 'D' : 'Layer D',
                style: const TextStyle(
                  fontSize: 9.8,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
          selected: <int>{layerIdx},
          onSelectionChanged: (s) => studio.setMixerActiveLayer(s.first),
        ),
        if (studio.lockLayer) ...<Widget>[
          const SizedBox(width: 4),
          Container(
            key: const Key('mixer_layer_locked_badge'),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: DtxTouchColors.accentTriggerEdit.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: DtxTouchColors.accentTriggerEdit),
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
      ],
    );
  }

  Widget _buildTouchPadToggleAndPanel(Color accent, {required bool compact}) {
    return OutlinedButton.icon(
      key: const Key('mixer_toggle_pad_visibility'),
      style: OutlinedButton.styleFrom(
        visualDensity: const VisualDensity(horizontal: -4, vertical: -4),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: 4),
        foregroundColor: _showTouchPad ? accent : DtxTouchColors.textPrimary,
        side: BorderSide(
          color:
              _showTouchPad
                  ? accent
                  : DtxTouchColors.border.withValues(alpha: 0.8),
        ),
      ),
      onPressed: () => setState(() => _showTouchPad = !_showTouchPad),
      icon: Icon(
        _showTouchPad ? Icons.visibility_off_outlined : Icons.grid_view_rounded,
        size: 12,
      ),
      label: Text(
        compact
            ? (_showTouchPad ? 'Hide Pad' : 'Pad')
            : (_showTouchPad ? 'Sembunyikan Pad' : 'Tampilkan Pad'),
        style: const TextStyle(fontSize: 9.8, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _buildVolPanLayoutMicroControls(
    BuildContext context,
    Dtx700StudioController studio,
    Color accent, {
    required bool compact,
    bool includePadToggle = true,
  }) {
    final activeRows = _effectiveRowCount(context, studio);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SegmentedButton<bool>(
          key: const Key('mixer_view_mode_toggle'),
          showSelectedIcon: false,
          style: _microSegStyle,
          segments: const <ButtonSegment<bool>>[
            ButtonSegment<bool>(
              value: false,
              icon: Icon(Icons.dashboard_outlined, size: 12),
              label: Text('Grouped (15 Pad)', style: TextStyle(fontSize: 9.8)),
            ),
            ButtonSegment<bool>(
              value: true,
              icon: Icon(Icons.grid_view_rounded, size: 12),
              label: Text(
                'Show All (36 Zones)',
                style: TextStyle(fontSize: 9.8),
              ),
            ),
          ],
          selected: <bool>{studio.mixerShowAllZones},
          onSelectionChanged: (s) => studio.setMixerShowAllZones(s.first),
        ),
        // Custom Rows (1, 2, 3 Baris) available in BOTH Grouped & Show All!
        const SizedBox(width: 5),
        SegmentedButton<int>(
          key: const Key('mixer_grid_mode_selector'),
          showSelectedIcon: false,
          style: _microSegStyle,
          segments: const <ButtonSegment<int>>[
            ButtonSegment<int>(
              value: 1,
              label: Text('1 Baris', style: TextStyle(fontSize: 9.8)),
            ),
            ButtonSegment<int>(
              value: 2,
              label: Text('2 Baris', style: TextStyle(fontSize: 9.8)),
            ),
            ButtonSegment<int>(
              value: 3,
              label: Text('3 Baris', style: TextStyle(fontSize: 9.8)),
            ),
          ],
          selected: <int>{activeRows},
          onSelectionChanged: (s) {
            setState(() {
              _userPickedPortraitRows = true;
              _customCols = null; // Re-sync Auto columns when picking row count
            });
            studio.setMixerGridRows(s.first);
          },
        ),
        // Custom Columns (`Auto`, `4`, `5`, `6`, `8`) for Landscape / Desktop / Show All
        const SizedBox(width: 5),
        Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: DtxTouchColors.surface,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color:
                  _customCols != null
                      ? accent
                      : DtxTouchColors.border.withValues(alpha: 0.8),
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int?>(
              key: const Key('mixer_custom_cols_selector'),
              value: _customCols,
              isDense: true,
              dropdownColor: DtxTouchColors.surface,
              style: const TextStyle(
                fontSize: 9.8,
                fontWeight: FontWeight.w700,
                color: DtxTouchColors.textPrimary,
              ),
              items: const <DropdownMenuItem<int?>>[
                DropdownMenuItem<int?>(value: null, child: Text('Kol: Auto')),
                DropdownMenuItem<int?>(value: 4, child: Text('4 Kol')),
                DropdownMenuItem<int?>(value: 5, child: Text('5 Kol')),
                DropdownMenuItem<int?>(value: 6, child: Text('6 Kol')),
                DropdownMenuItem<int?>(value: 8, child: Text('8 Kol')),
              ],
              onChanged: (v) => setState(() => _customCols = v),
            ),
          ),
        ),
        // Normal Width (98px) | Fit to Screen available in BOTH Grouped & Show All!
        const SizedBox(width: 5),
        _buildWidthModeToggle(accent),
        if (!studio.mixerShowAllZones) ...<Widget>[
          const SizedBox(width: 5),
          OutlinedButton.icon(
            key: const Key('mixer_hide_show_button'),
            style: OutlinedButton.styleFrom(
              visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            ),
            onPressed: () => _openHideShowChannelsDialog(studio),
            icon: const Icon(Icons.visibility_outlined, size: 12),
            label: Text(
              studio.hiddenMixerChannelIds.isEmpty
                  ? 'Channels (${_kGroupedPadSpecs.length})'
                  : 'Channels (${_kGroupedPadSpecs.length - studio.hiddenMixerChannelIds.length}/${_kGroupedPadSpecs.length})',
              style: const TextStyle(fontSize: 9.8),
            ),
          ),
        ],
        if (includePadToggle) ...<Widget>[
          const SizedBox(width: 5),
          _buildTouchPadToggleAndPanel(accent, compact: compact),
        ],
      ],
    );
  }

  Widget _buildPinnedKitVolAndLayerBar(
    Dtx700StudioController studio,
    Color accent,
  ) {
    final layerIdx = studio.mixerActiveLayer;
    return LayoutBuilder(
      builder: (context, c) {
        final layerBar = SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _buildLayerSelector(studio, shortLetters: false),
              const SizedBox(width: 5),
              _GranularResetMenuButton(
                key: const Key('mixer_layer_reset_button'),
                label: 'Reset ${kVoiceLayerNames[layerIdx]}',
                tooltip:
                    'Reset semua pad di ${kVoiceLayerNames[layerIdx]} (Revert / Factory Default)',
                accent: accent,
                onReset:
                    (factoryDefault) => studio.resetMixerLayerAllChannels(
                      layerIdx,
                      factoryDefault: factoryDefault,
                    ),
              ),
            ],
          ),
        );

        final kitVol = DtxHorizontalBarControl(
          label: 'Kit Volume',
          value: studio.kitCommon.volume.toDouble(),
          min: 0,
          max: 127,
          defaultValue: 110,
          height: 28,
          accentColor: accent,
          onChanged: (v) => studio.updateKitCommon(volume: v.round()),
        );

        if (c.maxWidth >= 660) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(flex: 5, child: kitVol),
              const SizedBox(width: 6),
              Flexible(
                flex: 6,
                child: Align(alignment: Alignment.centerRight, child: layerBar),
              ),
            ],
          );
        }
        return Row(
          children: <Widget>[
            Expanded(child: kitVol),
            const SizedBox(width: 5),
            _buildLayerSelector(studio, shortLetters: true),
            const SizedBox(width: 4),
            _GranularResetMenuButton(
              key: const Key('mixer_layer_reset_button'),
              iconOnly: true,
              tooltip:
                  'Reset semua pad di ${kVoiceLayerNames[layerIdx]} (Revert / Factory Default)',
              accent: accent,
              onReset:
                  (factoryDefault) => studio.resetMixerLayerAllChannels(
                    layerIdx,
                    factoryDefault: factoryDefault,
                  ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final studio = widget.studio;
        final accent = Theme.of(context).colorScheme.primary;
        final layerIdx = studio.mixerActiveLayer;
        final isAndroidPortrait = UiLayoutConfig.isCompactPortrait(context);
        final isAndroidLandscape = UiLayoutConfig.isCompactLandscape(context);
        final isDesktopSpacious = UiLayoutConfig.isStudioWide(context);

        final kitVolWide = DtxHorizontalBarControl(
          label: 'Kit Vol',
          value: studio.kitCommon.volume.toDouble(),
          min: 0,
          max: 127,
          defaultValue: 110,
          height: 26,
          accentColor: accent,
          onChanged: (v) => studio.updateKitCommon(volume: v.round()),
        );

        Widget headerContent;
        if (isAndroidLandscape) {
          // Point 8d: Android Landscape — Single-Row Unified Horizontal Header Bar
          headerContent = Padding(
            padding: const EdgeInsets.fromLTRB(6, 3, 6, 3),
            child: SingleChildScrollView(
              key: const Key('mixer_landscape_unified_header'),
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (widget.mainTabSwitcher != null) ...<Widget>[
                    widget.mainTabSwitcher!,
                    _vSep(),
                  ],
                  _buildSubTabPills(accent, compact: true),
                  _vSep(),
                  SizedBox(width: 175, child: kitVolWide),
                  _vSep(),
                  _buildLayerSelector(studio, shortLetters: true),
                  const SizedBox(width: 4),
                  _GranularResetMenuButton(
                    key: const Key('mixer_layer_reset_button'),
                    iconOnly: true,
                    tooltip: 'Reset ${kVoiceLayerNames[layerIdx]}',
                    accent: accent,
                    onReset:
                        (f) => studio.resetMixerLayerAllChannels(
                          layerIdx,
                          factoryDefault: f,
                        ),
                  ),
                  if (_subTab == 0) ...<Widget>[
                    _vSep(),
                    _buildVolPanLayoutMicroControls(
                      context,
                      studio,
                      accent,
                      compact: true,
                    ),
                  ] else ...<Widget>[
                    _vSep(),
                    _buildTouchPadToggleAndPanel(accent, compact: true),
                  ],
                ],
              ),
            ),
          );
        } else if (isAndroidPortrait) {
          // Point 8c: Android Portrait — Compact 2-Row Header
          // Row 1: Main Tabs (Mixer Edit|Master EQ|Phones EQ) + Sub-Tabs (Vol.&Pan|Reverb|Chorus|Variation)
          // Row 2: Wider Kit Volume Slider + Short Layer A|B|C|D + Reset
          headerContent = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 3, 6, 2),
                child: SingleChildScrollView(
                  key: const Key('mixer_portrait_header_row1'),
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (widget.mainTabSwitcher != null) ...<Widget>[
                        widget.mainTabSwitcher!,
                        _vSep(),
                      ],
                      _buildSubTabPills(accent, compact: true),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 3),
                child: Row(
                  key: const Key('mixer_portrait_header_row2'),
                  children: <Widget>[
                    Expanded(child: kitVolWide),
                    const SizedBox(width: 5),
                    _buildLayerSelector(studio, shortLetters: true),
                    const SizedBox(width: 4),
                    _GranularResetMenuButton(
                      key: const Key('mixer_layer_reset_button'),
                      iconOnly: true,
                      tooltip: 'Reset ${kVoiceLayerNames[layerIdx]}',
                      accent: accent,
                      onReset:
                          (f) => studio.resetMixerLayerAllChannels(
                            layerIdx,
                            factoryDefault: f,
                          ),
                    ),
                  ],
                ),
              ),
              if (_subTab == 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 0, 6, 3),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: _buildVolPanLayoutMicroControls(
                      context,
                      studio,
                      accent,
                      compact: true,
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 0, 6, 3),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _buildTouchPadToggleAndPanel(accent, compact: true),
                  ),
                ),
            ],
          );
        } else {
          // Desktop Layout (1440x900 spacious clarity + always-visible Touch Pad toggle across ALL tabs)
          headerContent = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 5, 10, 4),
                child: Row(
                  children: <Widget>[
                    if (widget.mainTabSwitcher != null) ...<Widget>[
                      widget.mainTabSwitcher!,
                      _vSep(),
                    ],
                    Expanded(child: _buildSubTabPills(accent, compact: false)),
                    const SizedBox(width: 6),
                    _buildTouchPadToggleAndPanel(accent, compact: false),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
                child: _buildPinnedKitVolAndLayerBar(studio, accent),
              ),
              if (_subTab == 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 5),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: _buildVolPanLayoutMicroControls(
                      context,
                      studio,
                      accent,
                      compact: false,
                      includePadToggle: false,
                    ),
                  ),
                ),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // PINNED HEADER
            Container(
              key: const Key('mixer_pinned_header'),
              decoration: BoxDecoration(
                color: DtxTouchColors.bg,
                border: Border(
                  bottom: BorderSide(
                    color: DtxTouchColors.border.withValues(alpha: 0.7),
                  ),
                ),
              ),
              child: headerContent,
            ),

            // Point 8 / Desktop & Android: Collapsible Dual-Mode Drum Touch Pad inside Mixer
            if (_showTouchPad)
              Container(
                key: const Key('mixer_touch_pad_panel'),
                constraints: BoxConstraints(
                  maxHeight:
                      isDesktopSpacious
                          ? 280
                          : (isAndroidLandscape ? 148 : 208),
                ),
                padding: EdgeInsets.fromLTRB(
                  isDesktopSpacious ? 12 : 8,
                  4,
                  isDesktopSpacious ? 12 : 8,
                  4,
                ),
                decoration: BoxDecoration(
                  color: DtxTouchColors.surface,
                  border: Border(
                    bottom: BorderSide(
                      color: DtxTouchColors.border.withValues(alpha: 0.7),
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SegmentedButton<PadViewMode>(
                              key: const Key('mixer_pad_mode_switcher'),
                              showSelectedIcon: false,
                              style: _microSegStyle,
                              segments: const <ButtonSegment<PadViewMode>>[
                                ButtonSegment<PadViewMode>(
                                  value: PadViewMode.drumKitVisual,
                                  icon: Icon(
                                    Icons.music_note_rounded,
                                    size: 12,
                                  ),
                                  label: Text(
                                    'Drum Visual Mode',
                                    style: TextStyle(fontSize: 9.8),
                                  ),
                                ),
                                ButtonSegment<PadViewMode>(
                                  value: PadViewMode.listGrid,
                                  icon: Icon(Icons.grid_view_rounded, size: 12),
                                  label: Text(
                                    '36-Zone Matrix Mode',
                                    style: TextStyle(fontSize: 9.8),
                                  ),
                                ),
                              ],
                              selected: <PadViewMode>{_padViewMode},
                              onSelectionChanged:
                                  (s) => setState(() => _padViewMode = s.first),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Sembunyikan Touch Pad',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 26,
                            minHeight: 26,
                          ),
                          onPressed:
                              () => setState(() => _showTouchPad = false),
                          icon: const Icon(Icons.close, size: 16),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Expanded(
                      child: SingleChildScrollView(
                        child:
                            _padViewMode == PadViewMode.drumKitVisual
                                ? DrumKitVisualView(
                                  studio: studio,
                                  qwerty: widget.qwerty,
                                  compact: true,
                                  accentColor: accent,
                                  showVoiceNavBar: false,
                                )
                                : InteractiveDrumPadsPanel(
                                  studio: studio,
                                  qwerty: widget.qwerty,
                                  dockMode: PadDockMode.pinnedTop,
                                  initialViewMode: PadViewMode.listGrid,
                                ),
                      ),
                    ),
                  ],
                ),
              ),

            // DYNAMIC MIXER BODY (Exact LayoutBuilder viewport height right down to bottom tab bar!)
            Expanded(
              child:
                  _subTab == 0
                      ? LayoutBuilder(
                        key: const Key('mixer_volpan_viewport'),
                        builder:
                            (context, viewportConstraints) => _buildVolAndPan(
                              context,
                              studio,
                              accent,
                              viewportHeight: viewportConstraints.maxHeight,
                            ),
                      )
                      : SingleChildScrollView(
                        key: const Key('mixer_scrollable_body'),
                        padding: const EdgeInsets.only(top: 5, bottom: 10),
                        child: switch (_subTab) {
                          1 => _buildReverb(context, studio, accent),
                          2 => _buildChorus(context, studio, accent),
                          _ => _buildVariation(context, studio, accent),
                        },
                      ),
            ),
          ],
        );
      },
    );
  }

  // -------------------------------------------------------------------------
  // 1. Vol. & Pan (Grouped 15-Pad with Inline Zone Picker + All-36-Zones)
  // -------------------------------------------------------------------------
  Widget _buildVolAndPan(
    BuildContext context,
    Dtx700StudioController studio,
    Color accent, {
    required double viewportHeight,
  }) {
    final layerIdx = studio.mixerActiveLayer;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child:
          studio.mixerShowAllZones
              ? _buildAll36ZonesGrid(
                context,
                studio,
                accent,
                viewportHeight: viewportHeight,
              )
              : _buildGroupedChannelDeck(
                controller: _volScroll,
                viewportHeight: viewportHeight,
                itemBuilder: (context, pad, stripWidth, cardHeight, compact) {
                  final selIdx = _activeZoneSelection(pad);
                  final isAll = pad.hasMultiZones && selIdx == -1;
                  final activeZoneIds = _activeZonesForPad(pad);
                  final primaryZone = findPadZoneById(activeZoneIds.first);
                  final isMultiTarget = activeZoneIds.length > 1;
                  final tight = cardHeight < 245.0;
                  final ultraTight = cardHeight < 190.0;

                  final int volValue =
                      isMultiTarget
                          ? studio.groupAverageVolume(
                            activeZoneIds,
                            layerIndex: layerIdx,
                          )
                          : studio
                              .layerParamsForZone(primaryZone.id, layerIdx)
                              .voice
                              .volume;
                  final int panValue =
                      isMultiTarget
                          ? studio.groupAveragePan(
                            activeZoneIds,
                            layerIndex: layerIdx,
                          )
                          : studio
                              .layerParamsForZone(primaryZone.id, layerIdx)
                              .voice
                              .pan;

                  final layerParams = studio.layerParamsForZone(
                    primaryZone.id,
                    layerIdx,
                  );
                  final selected = activeZoneIds.contains(studio.selectedZoneId);
                  final muted = studio.isZoneMuted(primaryZone.id);
                  final soloed = studio.isZoneSoloed(primaryZone.id);
                  final padLabel = studio.padDisplayName(
                    pad.primaryZoneId,
                    fallback: pad.label,
                  );
                  final catIdx = layerParams.voice.voiceCategory.clamp(
                    0,
                    kVoiceCategories.length - 1,
                  );
                  final liveNote = studio.resolvedNoteForZoneLayer(
                    primaryZone.id,
                    layerIdx,
                  );
                  final voiceSummary =
                      isAll
                          ? 'All ${activeZoneIds.length} Zones · L${const ['A', 'B', 'C', 'D'][layerIdx]}'
                          : (layerIdx == 0
                              ? studio.padVoiceSummary(liveNote)
                              : (layerParams.enabled
                                  ? 'L${const ['A', 'B', 'C', 'D'][layerIdx]}: ${studio.formatVoiceLabel(catIdx, layerParams.voice.voiceNumber)}'
                                  : 'L${const ['A', 'B', 'C', 'D'][layerIdx]}: OFF'));

                  final isLit = studio.isAnyZoneFlashing(pad.resolvedAllZones);
                  return AnimatedContainer(
                    key: Key('mixer_card_${pad.label}'),
                    duration: const Duration(milliseconds: 85),
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 3 : 5,
                      vertical: ultraTight ? 2 : (tight ? 3 : 5),
                    ),
                    decoration: BoxDecoration(
                      color:
                          isLit
                              ? accent.withValues(alpha: 0.24)
                              : selected
                              ? accent.withValues(alpha: 0.14)
                              : DtxTouchColors.surface,
                      borderRadius: BorderRadius.circular(tight ? 9 : 11),
                      border: Border.all(
                        width: isLit ? 2.0 : (selected ? 1.5 : 1),
                        color:
                            (isLit || selected) ? accent : DtxTouchColors.border,
                      ),
                      boxShadow:
                          isLit
                              ? <BoxShadow>[
                                BoxShadow(
                                  color: accent.withValues(alpha: 0.45),
                                  blurRadius: 10,
                                ),
                              ]
                              : null,
                    ),
                    child: Column(
                      children: <Widget>[
                        // Top Header: Pad Name + Audition Tap + Granular Reset ↺
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: InkWell(
                                onTap:
                                    () => studio.triggerPadZone(primaryZone, 96),
                                borderRadius: BorderRadius.circular(5),
                                child: Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 3,
                                    vertical: ultraTight ? 1 : 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: DtxTouchColors.bg,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Text(
                                        padLabel,
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize:
                                              ultraTight
                                                  ? 8.5
                                                  : (compact ? 9.5 : 10.5),
                                          fontWeight: FontWeight.w800,
                                          color:
                                              selected
                                                  ? accent
                                                  : DtxTouchColors.textPrimary,
                                        ),
                                      ),
                                      if (!ultraTight)
                                        Text(
                                          voiceSummary,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 7.5,
                                            color: DtxTouchColors.textSecondary,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (stripWidth >= 60.0) ...<Widget>[
                              const SizedBox(width: 2),
                              _GranularResetMenuButton(
                                key: Key('pad_reset_${pad.label}'),
                                tooltip:
                                    'Reset ${pad.label} (${isAll ? 'All Zones' : primaryZone.id})',
                                accent: accent,
                                iconOnly: true,
                                onReset: (factoryDefault) {
                                  if (isMultiTarget) {
                                    studio.resetZonesLayerVolPan(
                                      activeZoneIds,
                                      layerIdx,
                                      factoryDefault: factoryDefault,
                                    );
                                  } else {
                                    studio.resetZoneLayerVolPan(
                                      primaryZone.id,
                                      layerIdx,
                                      factoryDefault: factoryDefault,
                                    );
                                  }
                                },
                              ),
                            ],
                          ],
                        ),
                        SizedBox(height: ultraTight ? 1 : (tight ? 2 : 4)),
                        // Inline Compact Zone Picker Bar (e.g., Head | OpRm | ClRm | All)
                        SizedBox(
                          height: ultraTight ? 15 : (tight ? 17 : 22),
                          child:
                              pad.hasMultiZones
                                  ? Row(
                                    children: <Widget>[
                                      for (
                                        var zIdx = 0;
                                        zIdx < pad.zones.length;
                                        zIdx++
                                      ) ...<Widget>[
                                        Expanded(
                                          child: _InlineZoneChip(
                                            key: Key(
                                              'mixer_zone_${pad.label}_${pad.zones[zIdx].shortLabel}',
                                            ),
                                            label: pad.zones[zIdx].shortLabel,
                                            selected: selIdx == zIdx,
                                            accent: accent,
                                            onTap: () {
                                              setState(() {
                                                _selectedZoneIdxByPad[pad
                                                        .label] =
                                                    zIdx;
                                              });
                                              studio.selectPadZone(
                                                findPadZoneById(
                                                  pad.zones[zIdx].zoneIds.first,
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                        const SizedBox(width: 2),
                                      ],
                                      Expanded(
                                        child: _InlineZoneChip(
                                          key: Key(
                                            'mixer_zone_${pad.label}_All',
                                          ),
                                          label: 'All',
                                          selected: isAll,
                                          accent:
                                              DtxTouchColors.accentTriggerEdit,
                                          onTap:
                                              () => setState(() {
                                                _selectedZoneIdxByPad[pad
                                                        .label] =
                                                    -1;
                                              }),
                                        ),
                                      ),
                                    ],
                                  )
                                  : Container(
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: DtxTouchColors.bg.withValues(
                                        alpha: 0.6,
                                      ),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      pad.primaryZoneId,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: ultraTight ? 7.5 : 8.5,
                                        color: DtxTouchColors.textSecondary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                        ),
                        SizedBox(height: ultraTight ? 1 : (tight ? 2 : 4)),
                        // Flexible Expanded Vertical Block Fader (Vol + Value)
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, fc) {
                              final barH = (fc.maxHeight - 36.0).clamp(
                                24.0,
                                200.0,
                              );
                              return Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: DtxBlockFader(
                                    key: Key('mixer_vol_${pad.label}'),
                                    label: isAll ? 'All Vol' : 'Vol',
                                    value: volValue.toDouble(),
                                    min: 0,
                                    max: 127,
                                    defaultValue: 100,
                                    height: barH,
                                    width: compact ? 28 : 38,
                                    accentColor:
                                        isAll
                                            ? DtxTouchColors.accentTriggerEdit
                                            : accent,
                                    onChanged: (v) {
                                      if (isMultiTarget) {
                                        studio.setGroupVolume(
                                          activeZoneIds,
                                          v.round(),
                                          layerIndex: layerIdx,
                                        );
                                      } else {
                                        studio.setLayerVolumePanForZone(
                                          primaryZone.id,
                                          layerIdx,
                                          volume: v.round(),
                                        );
                                      }
                                    },
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        SizedBox(height: ultraTight ? 1 : 2),
                        // Pan Rotary Knob (proportionally sized so 3 rows never clip)
                        SizedBox(
                          height: ultraTight ? 26 : (tight ? 34 : 50),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: RotaryKnob(
                              key: Key('mixer_pan_${pad.label}'),
                              label: 'Pan',
                              value: panValue.toDouble(),
                              min: -64,
                              max: 63,
                              defaultValue: 0,
                              valueText:
                                  panValue == 0
                                      ? 'C'
                                      : (panValue < 0
                                          ? 'L${-panValue}'
                                          : 'R$panValue'),
                              size: tight ? 24 : 30,
                              accentColor:
                                  isAll
                                      ? DtxTouchColors.accentTriggerEdit
                                      : accent,
                              onChanged: (v) {
                                if (isMultiTarget) {
                                  studio.setGroupPan(
                                    activeZoneIds,
                                    v.round(),
                                    layerIndex: layerIdx,
                                  );
                                } else {
                                  studio.setLayerVolumePanForZone(
                                    primaryZone.id,
                                    layerIdx,
                                    pan: v.round(),
                                  );
                                }
                              },
                            ),
                          ),
                        ),
                        SizedBox(height: ultraTight ? 1 : 2),
                        // Mute / Solo Row (scales gracefully on narrow Fit-to-Screen columns)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              _MiniMS(
                                label: 'M',
                                active: muted,
                                compact: tight,
                                color: Colors.redAccent,
                                onTap:
                                    () => studio.toggleMuteZone(primaryZone.id),
                              ),
                              const SizedBox(width: 4),
                              _MiniMS(
                                label: 'S',
                                active: soloed,
                                compact: tight,
                                color: DtxTouchColors.accentTriggerEdit,
                                onTap:
                                    () => studio.toggleSoloZone(primaryZone.id),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
    );
  }

  /// Active effect grid columns:
  ///   - Portrait (`height > width` or `width < 650`): `1..4` columns
  ///   - Landscape (`width >= height` and `width >= 650`): `4..8` columns
  int _activeEffectCols(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isPortrait = size.height > size.width || size.width < 650;
    return isPortrait
        ? _effectColsPortrait.clamp(1, 4)
        : _effectColsLandscape.clamp(4, 8);
  }

  /// Point 9: Compact inline Effect Header merging:
  ///   Icon + Effect Title + Inline Preset/Type Dropdown + Column Selector (1–4 Portrait / 4–8 Landscape) + Reset
  Widget _buildCompactEffectBlockCard({
    required BuildContext context,
    required String effectKind,
    required String title,
    required IconData icon,
    required Color accent,
    required String selectedPreset,
    required List<DropdownMenuItem<String>> presetItems,
    required ValueChanged<String> onPresetChanged,
    required Key resetKey,
    required ValueChanged<bool> onReset,
    required List<Widget> paramControls,
  }) {
    final size = MediaQuery.sizeOf(context);
    final isPortrait = size.height > size.width || size.width < 650;
    final colChoices =
        isPortrait ? const <int>[1, 2, 3, 4] : const <int>[4, 5, 6, 7, 8];
    final currentCols = _activeEffectCols(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      decoration: BoxDecoration(
        color: DtxTouchColors.surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: DtxTouchColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Merged Single-Line Header: Icon + Title + Inline Preset Picker + Columns + Reset
          Row(
            children: <Widget>[
              Icon(icon, size: 15, color: accent),
              const SizedBox(width: 5),
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
              const SizedBox(width: 8),
              // Inline Preset / Type Dropdown merged directly into Effect Header!
              Expanded(
                child: Container(
                  key: Key('effect_inline_preset_dropdown_$effectKind'),
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: DtxTouchColors.bg,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: accent.withValues(alpha: 0.45)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedPreset,
                      isExpanded: true,
                      isDense: true,
                      dropdownColor: DtxTouchColors.surface,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: DtxTouchColors.textPrimary,
                      ),
                      items: presetItems,
                      onChanged: (v) {
                        if (v != null) onPresetChanged(v);
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              // Inline Column Count Picker (`1–4 Kolom` Portrait / `4–8 Kolom` Landscape)
              Container(
                key: Key('effect_cols_selector_$effectKind'),
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: DtxTouchColors.bg,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: DtxTouchColors.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: currentCols,
                    isDense: true,
                    dropdownColor: DtxTouchColors.surface,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: DtxTouchColors.textPrimary,
                    ),
                    items: <DropdownMenuItem<int>>[
                      for (final n in colChoices)
                        DropdownMenuItem<int>(value: n, child: Text('$n Kol')),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() {
                        if (isPortrait) {
                          _effectColsPortrait = v;
                        } else {
                          _effectColsLandscape = v;
                        }
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(width: 5),
              _GranularResetMenuButton(
                key: resetKey,
                tooltip:
                    'Reset seluruh $title Block (Revert / Factory Default)',
                accent: accent,
                iconOnly: isPortrait,
                label: isPortrait ? null : 'Reset',
                onReset: onReset,
              ),
            ],
          ),
          const SizedBox(height: 6),
          _buildFourColumnGrid(
            paramControls,
            spacing: 6,
            runSpacing: 4,
            forcedCols: currentCols,
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Shared Compact N-Column Per-Channel Effect Send Card (Reverb/Chorus/Var)
  // -------------------------------------------------------------------------
  Widget _buildFourColumnSendDeck({
    required BuildContext context,
    required Dtx700StudioController studio,
    required Color accent,
    required String effectKind,
    required String sendLabel,
    required int defaultSend,
    required int Function(DtxVoiceParams voice) readSend,
    required void Function(int midiNote, int value) writeSend,
  }) {
    final cols = _activeEffectCols(context);
    final visibleChannels = _kGroupedPadSpecs
        .where((c) => !studio.isMixerChannelHidden(c.label))
        .toList(growable: false);

    final cards = <Widget>[
      for (final ch in visibleChannels)
        Builder(
          builder: (context) {
            final zone = findPadZoneById(ch.primaryZoneId);
            final liveNote = studio.resolvedNoteForZoneLayer(zone.id, 0);
            final voice = studio.voiceParamsForNote(liveNote);
            final sendVal = readSend(voice);
            final padLabel = studio.padDisplayName(zone.id, fallback: ch.label);
            final allZones = ch.resolvedAllZones;
            final isLit = studio.isAnyZoneFlashing(allZones);
            var peakVel = 0;
            for (final zId in allZones) {
              final v = studio.zoneFlashVelocity(zId);
              if (v > peakVel) peakVel = v;
            }
            return AnimatedContainer(
              key: Key('${effectKind}_card_${ch.label}'),
              duration: const Duration(milliseconds: 90),
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              decoration: BoxDecoration(
                color:
                    isLit
                        ? accent.withValues(alpha: 0.24)
                        : DtxTouchColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  width: isLit ? 2.0 : 1.0,
                  color: isLit ? accent : DtxTouchColors.border,
                ),
                boxShadow:
                    isLit
                        ? <BoxShadow>[
                          BoxShadow(
                            color: accent.withValues(alpha: 0.55),
                            blurRadius: 12,
                            spreadRadius: 0.5,
                          ),
                        ]
                        : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      // Live LED Activity Indicator Dot (lights up on Pad or QWERTY hit!)
                      AnimatedContainer(
                        key: Key('${effectKind}_led_${ch.label}'),
                        duration: const Duration(milliseconds: 70),
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(right: 5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color:
                              isLit
                                  ? accent
                                  : DtxTouchColors.border.withValues(
                                    alpha: 0.65,
                                  ),
                          boxShadow:
                              isLit
                                  ? <BoxShadow>[
                                    BoxShadow(
                                      color: accent,
                                      blurRadius: 7,
                                      spreadRadius: 1,
                                    ),
                                  ]
                                  : null,
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          onTap: () => studio.triggerPadZone(zone, 100),
                          borderRadius: BorderRadius.circular(4),
                          child: Text(
                            padLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: isLit ? Colors.white : accent,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          studio.padVoiceSummary(liveNote),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 9,
                            color: DtxTouchColors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      _GranularResetMenuButton(
                        key: Key('${effectKind}_send_reset_${ch.label}'),
                        tooltip: 'Reset $padLabel $sendLabel',
                        accent: accent,
                        iconOnly: true,
                        onReset:
                            (factoryDefault) => studio.resetChannelEffectSend(
                              liveNote,
                              effectKind: effectKind,
                              factoryDefault: factoryDefault,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  // Mini Live Signal Activity Bar
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: isLit ? (peakVel / 127.0).clamp(0.18, 1.0) : 0.0,
                      minHeight: 2.5,
                      backgroundColor: DtxTouchColors.bg,
                      valueColor: AlwaysStoppedAnimation<Color>(accent),
                    ),
                  ),
                  const SizedBox(height: 4),
                  DtxHorizontalBarControl(
                    label: sendLabel,
                    value: sendVal.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: defaultSend.toDouble(),
                    accentColor: accent,
                    onChanged: (v) => writeSend(liveNote, v.round()),
                  ),
                ],
              ),
            );
          },
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const double hGap = 5.0;
        const double vGap = 5.0;
        const double normalSendWidth = 104.0;
        final bool useHorizontalNormal =
            !_fitToScreen &&
            (cols * normalSendWidth + hGap * (cols - 1) > constraints.maxWidth);

        Widget gridBody;
        if (useHorizontalNormal) {
          final rows = <List<Widget>>[];
          for (var i = 0; i < cards.length; i += cols) {
            rows.add(cards.sublist(i, (i + cols).clamp(0, cards.length)));
          }
          gridBody = Scrollbar(
            controller: _fxSendScroll,
            thumbVisibility: true,
            interactive: true,
            child: SingleChildScrollView(
              controller: _fxSendScroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (var r = 0; r < rows.length; r++) ...<Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (var c = 0; c < rows[r].length; c++) ...<Widget>[
                          SizedBox(width: normalSendWidth, child: rows[r][c]),
                          if (c < rows[r].length - 1)
                            const SizedBox(width: hGap),
                        ],
                      ],
                    ),
                    if (r < rows.length - 1) const SizedBox(height: vGap),
                  ],
                ],
              ),
            ),
          );
        } else {
          gridBody = _buildFourColumnGrid(
            cards,
            spacing: hGap,
            runSpacing: vGap,
            forcedCols: cols,
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Per-Pad $sendLabel ($cols Kolom · ${visibleChannels.length} Pads)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                  _buildWidthModeToggle(accent),
                ],
              ),
            ),
            gridBody,
          ],
        );
      },
    );
  }

  // -------------------------------------------------------------------------
  // 2. Reverb Block (4-Column Aligned Grid + Block & Send Granular Reset)
  // -------------------------------------------------------------------------
  Widget _buildReverb(
    BuildContext context,
    Dtx700StudioController studio,
    Color accent,
  ) {
    final amb = studio.ambience;
    final safeRev =
        kOrderedReverbTypes.contains(amb.roomType)
            ? amb.roomType
            : kOrderedReverbTypes[1];

    final reverbParamControls = <Widget>[
      DtxHorizontalBarControl(
        label: 'Reverb Return',
        value: amb.returnLevel.toDouble(),
        min: 0,
        max: 127,
        defaultValue: 64,
        accentColor: accent,
        onChanged: (v) => studio.setReverbReturn(v.round()),
      ),
      if (safeRev != 'No Effect') ...<Widget>[
        DtxHorizontalBarControl(
          label: 'RevTime',
          value: amb.revTime,
          min: 0.3,
          max: 30.0,
          defaultValue: 2.0,
          decimals: 1,
          valueText: '${amb.revTime.toStringAsFixed(1)} s',
          accentColor: accent,
          onChanged:
              (v) => studio.setReverbParam(
                1,
                ((v - 0.3) * 2.3).round().clamp(0, 69),
                () => amb.revTime = v,
                label: 'Reverb Time (${v.toStringAsFixed(1)}s)',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'InitDly',
          value: amb.initDly,
          min: 0.1,
          max: 99.3,
          defaultValue: 12.0,
          decimals: 1,
          valueText: '${amb.initDly.toStringAsFixed(1)} ms',
          accentColor: accent,
          onChanged:
              (v) => studio.setReverbParam(
                3,
                (v * 1.27).round().clamp(0, 127),
                () => amb.initDly = v,
                label: 'Reverb InitDly (${v.toStringAsFixed(1)}ms)',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'RevDly',
          value: amb.revDly,
          min: 0.1,
          max: 39.5,
          defaultValue: 8.0,
          decimals: 1,
          valueText: '${amb.revDly.toStringAsFixed(1)} ms',
          accentColor: accent,
          onChanged:
              (v) => studio.setReverbParam(
                11,
                (v * 3.2).round().clamp(0, 127),
                () => amb.revDly = v,
                label: 'Reverb Delay (${v.toStringAsFixed(1)}ms)',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'HPF',
          value: amb.hpf.toDouble(),
          min: 20,
          max: 8000,
          defaultValue: 100,
          valueText:
              amb.hpf >= 1000
                  ? '${(amb.hpf / 1000).toStringAsFixed(1)} kHz'
                  : '${amb.hpf} Hz',
          accentColor: accent,
          onChanged:
              (v) => studio.setReverbParam(
                4,
                ((v - 20) / 7980 * 52).round().clamp(0, 52),
                () => amb.hpf = v.round(),
                label: 'Reverb HPF',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'LPF',
          value: amb.lpf.toDouble(),
          min: 1000,
          max: 20000,
          defaultValue: 8000,
          valueText: '${(amb.lpf / 1000).toStringAsFixed(1)} kHz',
          accentColor: accent,
          onChanged:
              (v) => studio.setReverbParam(
                5,
                (34 + ((v - 1000) / 19000 * 26)).round().clamp(34, 60),
                () => amb.lpf = v.round(),
                label: 'Reverb LPF',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'Diffuse',
          value: amb.diffuse.toDouble(),
          min: 0,
          max: 10,
          defaultValue: 7,
          accentColor: accent,
          onChanged:
              (v) => studio.setReverbParam(
                2,
                v.round().clamp(0, 10),
                () => amb.diffuse = v.round(),
                label: 'Reverb Diffuse (${v.round()})',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'Density',
          value: amb.density.toDouble(),
          min: 0,
          max: 4,
          defaultValue: 3,
          accentColor: accent,
          onChanged:
              (v) => studio.setReverbParam(
                12,
                v.round().clamp(0, 4),
                () => amb.density = v.round(),
                label: 'Reverb Density (${v.round()})',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'ER/Rev Balance',
          value: amb.erRev.toDouble(),
          min: -63,
          max: 63,
          defaultValue: 0,
          valueText:
              amb.erRev == 0
                  ? 'E=R'
                  : (amb.erRev < 0 ? 'E${-amb.erRev}>R' : 'E<R${amb.erRev}'),
          accentColor: accent,
          onChanged:
              (v) => studio.setReverbParam(
                13,
                (v.round() + 64).clamp(1, 127),
                () => amb.erRev = v.round(),
                label: 'Reverb ER/Rev',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'FBLevel',
          value: amb.fbLevel.toDouble(),
          min: -63,
          max: 63,
          defaultValue: 0,
          valueText: '${amb.fbLevel >= 0 ? '+' : ''}${amb.fbLevel}',
          accentColor: accent,
          onChanged:
              (v) => studio.setReverbParam(
                14,
                (v.round() + 64).clamp(1, 127),
                () => amb.fbLevel = v.round(),
                label: 'Reverb FBLevel',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'FBHiDmp',
          value: amb.fbHiDmp,
          min: 0.1,
          max: 1.0,
          defaultValue: 0.5,
          decimals: 1,
          valueText: amb.fbHiDmp.toStringAsFixed(1),
          accentColor: accent,
          onChanged:
              (v) => studio.setReverbParam(
                15,
                (v * 10).round().clamp(1, 10),
                () => amb.fbHiDmp = v,
                label: 'Reverb FBHiDmp',
              ),
        ),
      ],
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildCompactEffectBlockCard(
            context: context,
            effectKind: 'reverb',
            title: 'Reverb',
            icon: Icons.surround_sound_outlined,
            accent: accent,
            selectedPreset: safeRev,
            presetItems: <DropdownMenuItem<String>>[
              for (var i = 0; i < kOrderedReverbTypes.length; i++)
                DropdownMenuItem<String>(
                  value: kOrderedReverbTypes[i],
                  child: Text(
                    '[$i] ${kOrderedReverbTypes[i]}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onPresetChanged: studio.setReverbType,
            resetKey: const Key('reverb_block_reset_button'),
            onReset: (f) => studio.resetReverbBlock(factoryDefault: f),
            paramControls: reverbParamControls,
          ),
          const SizedBox(height: 4),
          _buildFourColumnSendDeck(
            context: context,
            studio: studio,
            accent: accent,
            effectKind: 'reverb',
            sendLabel: 'RevSend',
            defaultSend: 40,
            readSend: (v) => v.revSend,
            writeSend: (note, v) => studio.updateNoteSends(note, revSend: v),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // 3. Chorus Block (4-Column Aligned Grid + Block & Send Granular Reset)
  // -------------------------------------------------------------------------
  Widget _buildChorus(
    BuildContext context,
    Dtx700StudioController studio,
    Color accent,
  ) {
    final amb = studio.ambience;
    final safeCho =
        kOrderedChorusTypes.contains(amb.fx1Type)
            ? amb.fx1Type
            : kOrderedChorusTypes[3];

    final chorusParamControls = <Widget>[
      DtxHorizontalBarControl(
        label: 'Chorus Return',
        value: amb.chorusReturn.toDouble(),
        min: 0,
        max: 127,
        defaultValue: 64,
        accentColor: accent,
        onChanged: (v) => studio.setChorusReturn(v.round()),
      ),
      DtxHorizontalBarControl(
        label: 'Send to Reverb',
        value: amb.fx1SendToAmbience.toDouble(),
        min: 0,
        max: 127,
        defaultValue: 20,
        accentColor: accent,
        onChanged:
            (v) => studio.mutateParam(
              () => amb.fx1SendToAmbience = v.round(),
              addrHi: 0x14,
              addrMid: 0x30,
              addrLo: 0x26,
              data: <int>[v.round()],
              description: 'Chorus → Reverb Send',
            ),
      ),
      if (safeCho != 'No Effect') ...<Widget>[
        DtxHorizontalBarControl(
          label: 'LFOSpeed',
          value: amb.choLfoSpeed,
          min: 0.0,
          max: 39.7,
          defaultValue: 1.2,
          decimals: 2,
          valueText: '${amb.choLfoSpeed.toStringAsFixed(2)} Hz',
          accentColor: accent,
          onChanged:
              (v) => studio.setChorusParam(
                1,
                (v / 39.7 * 127).round().clamp(0, 127),
                () => amb.choLfoSpeed = v,
                label: 'Chorus LFOSpeed',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'LFODpth',
          value: amb.choLfoDepth.toDouble(),
          min: 0,
          max: 127,
          defaultValue: 48,
          accentColor: accent,
          onChanged:
              (v) => studio.setChorusParam(
                2,
                v.round().clamp(0, 127),
                () => amb.choLfoDepth = v.round(),
                label: 'Chorus LFODpth',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'PMDepth',
          value: amb.choPmDepth.toDouble(),
          min: 0,
          max: 127,
          defaultValue: 36,
          accentColor: accent,
          onChanged:
              (v) => studio.setChorusParam(
                3,
                v.round().clamp(0, 127),
                () => amb.choPmDepth = v.round(),
                label: 'Chorus PMDepth',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'AMDepth',
          value: amb.choAmDepth.toDouble(),
          min: 0,
          max: 127,
          defaultValue: 20,
          accentColor: accent,
          onChanged:
              (v) => studio.setChorusParam(
                4,
                v.round().clamp(0, 127),
                () => amb.choAmDepth = v.round(),
                label: 'Chorus AMDepth',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'LFODiff',
          value: amb.choLfoDiff.toDouble(),
          min: 0,
          max: 127,
          defaultValue: 64,
          accentColor: accent,
          onChanged:
              (v) => studio.setChorusParam(
                5,
                v.round().clamp(0, 127),
                () => amb.choLfoDiff = v.round(),
                label: 'Chorus LFODiff',
              ),
        ),
        ParamDropdownRow<String>(
          label: 'InpMode',
          value: amb.choInpMode,
          items: const <String>['mono', 'stereo'],
          width: 110,
          onChanged:
              (v) => studio.setChorusParam(
                15,
                v == 'stereo' ? 1 : 0,
                () => amb.choInpMode = v,
                label: 'Chorus InpMode ($v)',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'L.Freq',
          value: amb.choLFreq.toDouble(),
          min: 32,
          max: 2000,
          defaultValue: 100,
          valueText: '${amb.choLFreq} Hz',
          accentColor: accent,
          onChanged:
              (v) => studio.setChorusParam(
                5,
                ((v - 32) / 1968 * 34).round().clamp(0, 34),
                () => amb.choLFreq = v.round(),
                label: 'Chorus L.Freq',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'L.Gain',
          value: amb.choLGain.toDouble(),
          min: -12,
          max: 12,
          defaultValue: 0,
          valueText: '${amb.choLGain >= 0 ? '+' : ''}${amb.choLGain} dB',
          accentColor: accent,
          onChanged:
              (v) => studio.setChorusParam(
                6,
                (v.round() + 64).clamp(52, 76),
                () => amb.choLGain = v.round(),
                label: 'Chorus L.Gain',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'M.Freq',
          value: amb.choMFreq.toDouble(),
          min: 100,
          max: 10000,
          defaultValue: 1000,
          valueText:
              amb.choMFreq >= 1000
                  ? '${(amb.choMFreq / 1000).toStringAsFixed(1)} kHz'
                  : '${amb.choMFreq} Hz',
          accentColor: accent,
          onChanged:
              (v) => studio.setChorusParam(
                9,
                ((v - 100) / 9900 * 50).round().clamp(0, 50),
                () => amb.choMFreq = v.round(),
                label: 'Chorus M.Freq',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'M.Gain',
          value: amb.choMGain.toDouble(),
          min: -12,
          max: 12,
          defaultValue: 0,
          valueText: '${amb.choMGain >= 0 ? '+' : ''}${amb.choMGain} dB',
          accentColor: accent,
          onChanged:
              (v) => studio.setChorusParam(
                10,
                (v.round() + 64).clamp(52, 76),
                () => amb.choMGain = v.round(),
                label: 'Chorus M.Gain',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'M.Width',
          value: amb.choMWidth,
          min: 0.1,
          max: 12.0,
          defaultValue: 1.2,
          decimals: 1,
          valueText: amb.choMWidth.toStringAsFixed(1),
          accentColor: accent,
          onChanged:
              (v) => studio.setChorusParam(
                11,
                (v * 10).round().clamp(1, 120),
                () => amb.choMWidth = v,
                label: 'Chorus M.Width',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'H.Freq',
          value: amb.choHFreq.toDouble(),
          min: 500,
          max: 16000,
          defaultValue: 8000,
          valueText:
              amb.choHFreq >= 1000
                  ? '${(amb.choHFreq / 1000).toStringAsFixed(1)} kHz'
                  : '${amb.choHFreq} Hz',
          accentColor: accent,
          onChanged:
              (v) => studio.setChorusParam(
                7,
                ((v - 500) / 15500 * 56).round().clamp(0, 56),
                () => amb.choHFreq = v.round(),
                label: 'Chorus H.Freq',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'H.Gain',
          value: amb.choHGain.toDouble(),
          min: -12,
          max: 12,
          defaultValue: 0,
          valueText: '${amb.choHGain >= 0 ? '+' : ''}${amb.choHGain} dB',
          accentColor: accent,
          onChanged:
              (v) => studio.setChorusParam(
                8,
                (v.round() + 64).clamp(52, 76),
                () => amb.choHGain = v.round(),
                label: 'Chorus H.Gain',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'DlyOfst',
          value: amb.choDlyOfst,
          min: 0.0,
          max: 50.0,
          defaultValue: 12.0,
          decimals: 1,
          valueText: '${amb.choDlyOfst.toStringAsFixed(1)} ms',
          accentColor: accent,
          onChanged:
              (v) => studio.setChorusParam(
                12,
                (v * 2.54).round().clamp(0, 127),
                () => amb.choDlyOfst = v,
                label: 'Chorus DlyOfst',
              ),
        ),
        DtxHorizontalBarControl(
          label: 'FBLevel',
          value: amb.choFbLevel.toDouble(),
          min: -63,
          max: 63,
          defaultValue: 0,
          valueText: '${amb.choFbLevel >= 0 ? '+' : ''}${amb.choFbLevel}',
          accentColor: accent,
          onChanged:
              (v) => studio.setChorusParam(
                14,
                (v.round() + 64).clamp(1, 127),
                () => amb.choFbLevel = v.round(),
                label: 'Chorus FBLevel',
              ),
        ),
      ],
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildCompactEffectBlockCard(
            context: context,
            effectKind: 'chorus',
            title: 'Chorus',
            icon: Icons.waves_rounded,
            accent: accent,
            selectedPreset: safeCho,
            presetItems: <DropdownMenuItem<String>>[
              for (var i = 0; i < kOrderedChorusTypes.length; i++)
                DropdownMenuItem<String>(
                  value: kOrderedChorusTypes[i],
                  child: Text(
                    '[$i] ${kOrderedChorusTypes[i]}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onPresetChanged: studio.setChorusType,
            resetKey: const Key('chorus_block_reset_button'),
            onReset: (f) => studio.resetChorusBlock(factoryDefault: f),
            paramControls: chorusParamControls,
          ),
          const SizedBox(height: 4),
          _buildFourColumnSendDeck(
            context: context,
            studio: studio,
            accent: accent,
            effectKind: 'chorus',
            sendLabel: 'ChoSend',
            defaultSend: 0,
            readSend: (v) => v.choSend,
            writeSend: (note, v) => studio.updateNoteSends(note, choSend: v),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // 4. Variation Block (4-Column Aligned Grid + Block & Send Granular Reset)
  // -------------------------------------------------------------------------
  Widget _buildVariation(
    BuildContext context,
    Dtx700StudioController studio,
    Color accent,
  ) {
    final amb = studio.ambience;
    final safeVar =
        kOrderedVariationTypes.contains(amb.fx2Type)
            ? amb.fx2Type
            : kOrderedVariationTypes[1];
    final varSpec = findDtxEffectType(
      safeVar == 'Talking Mod' ? 'TalkingMod' : safeVar,
    );

    final varParamControls = <Widget>[
      DtxHorizontalBarControl(
        label: 'Variation Return',
        value: amb.varReturn.toDouble(),
        min: 0,
        max: 127,
        defaultValue: 64,
        accentColor: accent,
        onChanged: (v) => studio.setVariationReturn(v.round()),
      ),
      DtxHorizontalBarControl(
        label: 'Send to Reverb',
        value: amb.fx2SendToAmbience.toDouble(),
        min: 0,
        max: 127,
        defaultValue: 15,
        accentColor: accent,
        onChanged:
            (v) => studio.mutateParam(
              () => amb.fx2SendToAmbience = v.round(),
              addrHi: 0x14,
              addrMid: 0x40,
              addrLo: 0x26,
              data: <int>[v.round()],
              description: 'Variation → Reverb Send',
            ),
      ),
      if (safeVar != 'No Effect' && varSpec.parameters.isNotEmpty)
        for (var i = 0; i < varSpec.parameters.length; i++)
          Builder(
            builder: (_) {
              final p = varSpec.parameters[i];
              final key = '$safeVar:${p.name}';
              final val = amb.varParamValues[key] ?? 64;
              return DtxHorizontalBarControl(
                label: '${p.name} (${p.range})',
                value: val.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 64,
                accentColor: accent,
                onChanged:
                    (v) => studio.setVariationParam(
                      i + 1,
                      v.round(),
                      paramKey: key,
                      label: '$safeVar ${p.name} (${v.round()})',
                    ),
              );
            },
          ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildCompactEffectBlockCard(
            context: context,
            effectKind: 'variation',
            title: 'Variation',
            icon: Icons.auto_fix_high_outlined,
            accent: accent,
            selectedPreset: safeVar,
            presetItems: <DropdownMenuItem<String>>[
              for (final n in kOrderedVariationTypes)
                DropdownMenuItem<String>(
                  value: n,
                  child: Text(
                    '[${findDtxEffectType(n == 'Talking Mod' ? 'TalkingMod' : n).category}] $n',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onPresetChanged: studio.setVariationType,
            resetKey: const Key('variation_block_reset_button'),
            onReset: (f) => studio.resetVariationBlock(factoryDefault: f),
            paramControls: varParamControls,
          ),
          const SizedBox(height: 4),
          _buildFourColumnSendDeck(
            context: context,
            studio: studio,
            accent: accent,
            effectKind: 'variation',
            sendLabel: 'VarSend',
            defaultSend: 0,
            readSend: (v) => v.varSend,
            writeSend: (note, v) => studio.updateNoteSends(note, varSend: v),
          ),
        ],
      ),
    );
  }
}

/// Compact inline zone button (`Head`, `OpRm`, `ClRm`, `Bow`, `Edge`, `Cup`, `Cl`, `Op`, `Ft/Sp`, `All`).
class _InlineZoneChip extends StatelessWidget {
  const _InlineZoneChip({
    super.key,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(5),
      child: Container(
        height: 22,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.24) : DtxTouchColors.bg,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color:
                selected
                    ? accent
                    : DtxTouchColors.border.withValues(alpha: 0.7),
            width: selected ? 1.2 : 0.8,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 8.2,
            fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
            color: selected ? accent : DtxTouchColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Reusable Granular Reset (`↺`) popup button offering:
///   1. `Revert (Awal Buka)` -> restores initial pre-edit snapshot
///   2. `Factory Default` -> restores Yamaha DTX700 factory default
class _GranularResetMenuButton extends StatelessWidget {
  const _GranularResetMenuButton({
    super.key,
    required this.accent,
    required this.onReset,
    this.label,
    this.tooltip = 'Reset (Revert / Factory Default)',
    this.iconOnly = false,
  });

  final Color accent;
  final ValueChanged<bool> onReset;
  final String? label;
  final String tooltip;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<bool>(
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      onSelected: onReset,
      itemBuilder:
          (_) => const <PopupMenuEntry<bool>>[
            PopupMenuItem<bool>(
              value: false,
              child: Row(
                children: <Widget>[
                  Icon(Icons.history_rounded, size: 17),
                  SizedBox(width: 8),
                  Text('Revert (Awal Buka)'),
                ],
              ),
            ),
            PopupMenuItem<bool>(
              value: true,
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.restart_alt_rounded,
                    size: 17,
                    color: Colors.redAccent,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Factory Default',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                ],
              ),
            ),
          ],
      child:
          iconOnly
              ? Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: DtxTouchColors.bg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: DtxTouchColors.border.withValues(alpha: 0.75),
                  ),
                ),
                child: Icon(
                  Icons.restart_alt_rounded,
                  size: 13,
                  color: DtxTouchColors.textSecondary,
                ),
              )
              : Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: DtxTouchColors.bg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: accent.withValues(alpha: 0.55)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.restart_alt_rounded, size: 14, color: accent),
                    if (label != null) ...<Widget>[
                      const SizedBox(width: 4),
                      Text(
                        label!,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
    );
  }
}

class _MiniMS extends StatelessWidget {
  const _MiniMS({
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(5),
      child: Container(
        width: compact ? 22 : 24,
        height: compact ? 16 : 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? color : DtxTouchColors.bg,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: active ? color : DtxTouchColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: compact ? 9.0 : 10,
            fontWeight: FontWeight.w800,
            color: active ? Colors.black : DtxTouchColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
