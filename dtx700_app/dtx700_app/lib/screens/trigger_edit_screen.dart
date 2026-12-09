// Tab 2: Trigger Edit (Authentic Yamaha DTX Touch — Amber #FFB300 Accent)
//
// Full Hardware-Synced Yamaha DTX700 Trigger Setup (0x20 Name + 0x21 Per-Pad):
//   - 20 Trigger Setups (`01`–`20`) + Inline Editable `Trigger Name` + `Sync Modul`
//   - Complete 46 Official PadTypes + `--: OFF` (`kDtxOfficialPadTypes`)
//   - Complete Velocity Curves (`Loud2`, `Loud1`, `normal`, `hard1`, `hard2`, `C1`–`C10`, `spline`, `fix`)
//   - `Trigger Job` modal (`CopyPad` & `CopyTrg`)
//   - Desktop Split-View (>= 860px) with Flexible Dock Position (`Kiri` | `Tengah` | `Kanan`)

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/ui_layout_mode.dart';
import '../menus/trigger_menu.dart';
import '../models/dtx700_state.dart';
import '../models/qwerty_mapping.dart';
import '../theme/dtx_touch_theme.dart';
import '../widgets/drum_kit_visual.dart';
import '../widgets/hihat_monitor_widget.dart';
import '../widgets/interactive_drum_pads.dart';
import '../widgets/rotary_controls.dart';

/// Aliases so legacy callers (e.g. `Details -> Advance Settings -> Trigger`)
/// automatically receive all 46 official Yamaha DTX700 PadTypes + `--: OFF`
/// and complete Velocity Curves.
const List<String> kDtxPadTypes = kDtxOfficialPadTypes;
const List<String> kDtxVelocityCurves = kDtxTriggerCurves;

class TriggerEditScreen extends StatefulWidget {
  const TriggerEditScreen({
    super.key,
    required this.studio,
    required this.qwerty,
    required this.inDetail,
    required this.onInDetailChanged,
  });

  final Dtx700StudioController studio;
  final QwertyMappingController qwerty;
  final bool inDetail;
  final ValueChanged<bool> onInDetailChanged;

  @override
  State<TriggerEditScreen> createState() => _TriggerEditScreenState();
}

class _TriggerEditScreenState extends State<TriggerEditScreen> {
  bool _syncing = false;
  bool _showTouchPad = true;
  PadViewMode _padViewMode = PadViewMode.drumKitVisual;
  late final TextEditingController _nameCtrl =
      TextEditingController(text: widget.studio.activeTriggerSetup.name);

  Dtx700StudioController get studio => widget.studio;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _stepPadType(int delta) {
    final idx = kDtxOfficialPadTypes.indexOf(studio.trigger.padType);
    final next =
        ((idx < 0 ? 6 : idx) + delta) % kDtxOfficialPadTypes.length;
    final val = kDtxOfficialPadTypes[
        next < 0 ? next + kDtxOfficialPadTypes.length : next];
    studio.updateTriggerPadSetting(padType: val);
  }

  void _stepVelCurve(int delta) {
    final cur = studio.trigger.velCurve.toLowerCase();
    final idx =
        kDtxTriggerCurves.indexWhere((c) => c.toLowerCase() == cur);
    final next = ((idx < 0 ? 2 : idx) + delta) % kDtxTriggerCurves.length;
    final val = kDtxTriggerCurves[
        next < 0 ? next + kDtxTriggerCurves.length : next];
    studio.updateTriggerPadSetting(velCurve: val);
  }

  Future<void> _openPadTypePickerDialog() async {
    final current = studio.trigger.padType;
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => _PadTypePickerDialog(currentValue: current),
    );
    if (picked != null) {
      studio.updateTriggerPadSetting(padType: picked);
    }
  }

  Future<void> _handleSyncFromModule() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    final msg = await studio.syncTriggerSetupFromModule();
    if (!mounted) return;
    _nameCtrl.text = studio.activeTriggerSetup.name;
    setState(() => _syncing = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Widget _buildPositionSwitcher() {
    return SegmentedButton<DrumPadDockPosition>(
      key: const Key('trigger_dock_position_selector'),
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      segments: const <ButtonSegment<DrumPadDockPosition>>[
        ButtonSegment<DrumPadDockPosition>(
          value: DrumPadDockPosition.left,
          icon: Icon(Icons.align_horizontal_left, size: 13),
          label: Text('Kiri', style: TextStyle(fontSize: 10.5)),
        ),
        ButtonSegment<DrumPadDockPosition>(
          value: DrumPadDockPosition.center,
          icon: Icon(Icons.align_horizontal_center, size: 13),
          label: Text('Tengah', style: TextStyle(fontSize: 10.5)),
        ),
        ButtonSegment<DrumPadDockPosition>(
          value: DrumPadDockPosition.right,
          icon: Icon(Icons.align_horizontal_right, size: 13),
          label: Text('Kanan', style: TextStyle(fontSize: 10.5)),
        ),
      ],
      selected: <DrumPadDockPosition>{studio.drumPadDockPosition},
      onSelectionChanged: (s) => studio.setDrumPadDockPosition(s.first),
    );
  }

  Widget _buildHeaderBar(BuildContext context, {required bool showPosition}) {
    const accent = DtxTouchColors.accentTriggerEdit;
    final setup = studio.activeTriggerSetup;
    final setups = studio.triggerSetups;
    final padName =
        kDtxTriggerPadNames[studio.selectedZone.padNumber.clamp(0, 11)];

    if (_nameCtrl.text != setup.name &&
        !FocusScope.of(context).hasPrimaryFocus) {
      _nameCtrl.text = setup.name;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: DtxTouchColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.sensors, color: accent, size: 15),
            const SizedBox(width: 4),
            Text(
              'Pad: $padName',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
            if (studio.lockPad || studio.lockZone) ...<Widget>[
              const SizedBox(width: 4),
              Container(
                key: const Key('trigger_pad_locked_badge'),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: accent),
                ),
                child: const Text(
                  'LOCKED',
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                    color: accent,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 6),
            // 20 Trigger Presets (01–20)
            SizedBox(
              width: 158,
              height: 28,
              child: DropdownButtonFormField<int>(
                key: const Key('trigger_setup_preset_dropdown'),
                value: setup.number,
                isExpanded: true,
                style: const TextStyle(
                  fontSize: 10.8,
                  fontWeight: FontWeight.w700,
                  color: DtxTouchColors.textPrimary,
                ),
                decoration: const InputDecoration(
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: <DropdownMenuItem<int>>[
                  for (final s in setups)
                    DropdownMenuItem<int>(
                      value: s.number,
                      child: Text(
                        'Trg ${s.number.toString().padLeft(2, '0')}: ${s.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (n) {
                  if (n == null) return;
                  studio.selectTriggerSetup(n);
                  _nameCtrl.text = studio.activeTriggerSetup.name;
                },
              ),
            ),
            const SizedBox(width: 5),
            // Inline Editable Trigger Name (ASCII -> 0x20 00 00)
            SizedBox(
              width: 122,
              height: 28,
              child: TextField(
                key: const Key('trigger_name_input'),
                controller: _nameCtrl,
                maxLength: 12,
                style: const TextStyle(
                  fontSize: 10.8,
                  fontWeight: FontWeight.w700,
                ),
                decoration: const InputDecoration(
                  counterText: '',
                  hintText: 'Trigger Name',
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: studio.updateTriggerSetupName,
              ),
            ),
            const SizedBox(width: 6),
            OutlinedButton.icon(
              key: const Key('trigger_open_job_button'),
              style: OutlinedButton.styleFrom(
                visualDensity:
                    const VisualDensity(horizontal: -3, vertical: -3),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                side: BorderSide(color: accent.withValues(alpha: 0.65)),
                foregroundColor: accent,
              ),
              onPressed: () => showTriggerJobDialog(context, studio: studio),
              icon: const Icon(Icons.build_outlined, size: 12),
              label: const Text(
                'Job: CopyPad / CopyTrg',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 5),
            OutlinedButton.icon(
              key: const Key('trigger_sync_module_button'),
              style: OutlinedButton.styleFrom(
                visualDensity:
                    const VisualDensity(horizontal: -3, vertical: -3),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              ),
              onPressed: _syncing ? null : _handleSyncFromModule,
              icon: _syncing
                  ? const SizedBox(
                      width: 11,
                      height: 11,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync_rounded, size: 12),
              label: const Text(
                'Sync',
                style: TextStyle(fontSize: 10),
              ),
            ),
            if (showPosition) ...<Widget>[
              const SizedBox(width: 5),
              _buildPositionSwitcher(),
            ],
          ],
        ),
      ),
    );
  }

  /// Complete Trigger Setup Parameter Panel (Velocity Curve Graph + 46 PadType
  /// Picker/Stepper + Curve Stepper + 2-Column Parameter Controls)
  Widget _buildTriggerParametersPanel({
    required double graphHeight,
    required bool twoColumnParams,
  }) {
    const accent = DtxTouchColors.accentTriggerEdit;
    final t = studio.trigger;

    final controls = <Widget>[
      DtxHorizontalBarControl(
        label: 'Gain',
        value: t.gain.toDouble(),
        min: 0,
        max: 99,
        defaultValue: 50,
        accentColor: accent,
        onChanged: (v) => studio.updateTriggerPadSetting(gain: v.round()),
      ),
      DtxHorizontalBarControl(
        label: 'Sens Head/Bow',
        value: t.sensHeadBow.toDouble(),
        min: 0,
        max: 99,
        defaultValue: 50,
        accentColor: accent,
        onChanged: (v) =>
            studio.updateTriggerPadSetting(sensHeadBow: v.round()),
      ),
      DtxHorizontalBarControl(
        label: 'Min Level',
        value: t.minLevel.toDouble(),
        min: 1,
        max: 99,
        defaultValue: 4,
        valueText: '${t.minLevel}%',
        accentColor: accent,
        onChanged: (v) => studio.updateTriggerPadSetting(minLevel: v.round()),
      ),
      DtxHorizontalBarControl(
        label: 'Max Level',
        value: t.maxLevel.toDouble(),
        min: 1,
        max: 99,
        defaultValue: 99,
        valueText: '${t.maxLevel}%',
        accentColor: accent,
        onChanged: (v) => studio.updateTriggerPadSetting(maxLevel: v.round()),
      ),
      DtxHorizontalBarControl(
        label: 'Min Velocity',
        value: t.minVelocity.toDouble(),
        min: 1,
        max: 127,
        defaultValue: 1,
        accentColor: accent,
        onChanged: (v) =>
            studio.updateTriggerPadSetting(minVelocity: v.round()),
      ),
      DtxHorizontalBarControl(
        label: 'Max Velocity',
        value: t.maxVelocity.toDouble(),
        min: 1,
        max: 127,
        defaultValue: 127,
        accentColor: accent,
        onChanged: (v) =>
            studio.updateTriggerPadSetting(maxVelocity: v.round()),
      ),
      DtxHorizontalBarControl(
        label: 'Reject Time',
        value: t.rejectTime.toDouble(),
        min: 0,
        max: 99,
        defaultValue: 16,
        valueText: '${t.rejectTime} ms',
        accentColor: accent,
        onChanged: (v) =>
            studio.updateTriggerPadSetting(rejectTime: v.round()),
      ),
      DtxHorizontalBarControl(
        label: 'Rim Gain',
        value: t.rimGain.toDouble(),
        min: 0,
        max: 99,
        defaultValue: 50,
        accentColor: accent,
        onChanged: (v) => studio.updateTriggerPadSetting(rimGain: v.round()),
      ),
      DtxHorizontalBarControl(
        label: 'H/R Balance',
        value: t.hrBalance.toDouble(),
        min: -32,
        max: 32,
        defaultValue: 0,
        valueText: '${t.hrBalance >= 0 ? '+' : ''}${t.hrBalance}',
        accentColor: accent,
        onChanged: (v) => studio.updateTriggerPadSetting(hrBalance: v.round()),
      ),
      DtxHorizontalBarControl(
        label: 'Crosstalk Reject',
        value: t.rejectLevelAll.toDouble(),
        min: 0,
        max: 99,
        defaultValue: 10,
        valueText: '${t.rejectLevelAll}%',
        accentColor: accent,
        onChanged: (v) =>
            studio.updateTriggerPadSetting(rejectLevelAll: v.round()),
      ),
    ];

    final padTypeStepper = _AmberStepperRow(
      key: const Key('trigger_padtype_stepper'),
      label: 'Pad Type',
      value: t.padType,
      onPrev: () => _stepPadType(-1),
      onNext: () => _stepPadType(1),
      onTapValue: _openPadTypePickerDialog,
    );

    final curveStepper = _AmberStepperRow(
      key: const Key('trigger_curve_stepper'),
      label: 'Velocity Curve',
      value: t.velCurve,
      onPrev: () => _stepVelCurve(-1),
      onNext: () => _stepVelCurve(1),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Yellow Velocity Curve Graph
        Container(
          height: graphHeight,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF15171C),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: accent.withValues(alpha: 0.5)),
          ),
          child: CustomPaint(
            painter: _DtxTriggerCurvePainter(
              curveName: t.velCurve,
              minLevel: t.minLevel,
              maxLevel: t.maxLevel,
              minVelocity: t.minVelocity,
              maxVelocity: t.maxVelocity,
              accent: accent,
              showLabels: true,
            ),
          ),
        ),
        const SizedBox(height: 6),

        // Quick 5 Core Curves Chips: Loud2 | Loud1 | normal | hard1 | hard2
        Wrap(
          spacing: 5,
          runSpacing: 4,
          children: <Widget>[
            for (final c in const <String>[
              'Loud2',
              'Loud1',
              'normal',
              'hard1',
              'hard2',
            ])
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(c, style: const TextStyle(fontSize: 10.5)),
                selected: t.velCurve.toLowerCase() == c.toLowerCase(),
                onSelected: (_) =>
                    studio.updateTriggerPadSetting(velCurve: c),
              ),
          ],
        ),
        const SizedBox(height: 8),

        // < Pad Type > (tap value for full 46-PadType searchable list!) & < Velocity Curve >
        if (twoColumnParams)
          Row(
            children: <Widget>[
              Expanded(child: padTypeStepper),
              const SizedBox(width: 8),
              Expanded(child: curveStepper),
            ],
          )
        else ...<Widget>[
          padTypeStepper,
          const SizedBox(height: 6),
          curveStepper,
        ],
        const SizedBox(height: 8),

        if (twoColumnParams)
          Column(
            children: <Widget>[
              for (var i = 0; i < controls.length; i += 2) ...<Widget>[
                Row(
                  children: <Widget>[
                    Expanded(child: controls[i]),
                    const SizedBox(width: 8),
                    Expanded(
                      child: i + 1 < controls.length
                          ? controls[i + 1]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
                if (i + 2 < controls.length) const SizedBox(height: 4),
              ],
            ],
          )
        else
          ...controls,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) {
        if (widget.inDetail) {
          return _buildTriggerDetail(context);
        }
        return LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 700;
            final dock = studio.drumPadDockPosition;

            if (isWide && dock != DrumPadDockPosition.center) {
              return _buildDesktopSplitView(
                context,
                drumOnRight: dock == DrumPadDockPosition.right,
              );
            }
            return _buildTriggerOverview(context, isWide: isWide);
          },
        );
      },
    );
  }

  Widget _buildPadModeAndHideToolbar() {
    const accent = DtxTouchColors.accentTriggerEdit;
    return Row(
      children: <Widget>[
        if (_showTouchPad)
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<PadViewMode>(
                key: const Key('trigger_pad_mode_switcher'),
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity(horizontal: -4, vertical: -4),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: WidgetStatePropertyAll<Size>(Size(0, 26)),
                  padding: WidgetStatePropertyAll<EdgeInsets>(
                    EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  ),
                ),
                segments: const <ButtonSegment<PadViewMode>>[
                  ButtonSegment<PadViewMode>(
                    value: PadViewMode.drumKitVisual,
                    icon: Icon(Icons.music_note_rounded, size: 12),
                    label: Text(
                      'Drum Visual Mode',
                      style: TextStyle(fontSize: 10),
                    ),
                  ),
                  ButtonSegment<PadViewMode>(
                    value: PadViewMode.listGrid,
                    icon: Icon(Icons.grid_view_rounded, size: 12),
                    label: Text(
                      '36-Zone Matrix Mode',
                      style: TextStyle(fontSize: 10),
                    ),
                  ),
                ],
                selected: <PadViewMode>{_padViewMode},
                onSelectionChanged: (s) =>
                    setState(() => _padViewMode = s.first),
              ),
            ),
          )
        else
          const Expanded(
            child: Text(
              'Drum Touch Pad disembunyikan',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: DtxTouchColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        const SizedBox(width: 6),
        OutlinedButton.icon(
          key: const Key('trigger_toggle_pad_visibility'),
          style: OutlinedButton.styleFrom(
            visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            foregroundColor: accent,
            side: BorderSide(color: accent.withValues(alpha: 0.55)),
          ),
          onPressed: () => setState(() => _showTouchPad = !_showTouchPad),
          icon: Icon(
            _showTouchPad
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
            size: 13,
          ),
          label: Text(
            _showTouchPad ? 'Sembunyikan Pad' : 'Tampilkan Pad',
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _buildTouchPadSurface() {
    const accent = DtxTouchColors.accentTriggerEdit;
    if (_padViewMode == PadViewMode.drumKitVisual) {
      return DrumKitVisualView(
        studio: studio,
        qwerty: widget.qwerty,
        compact: true,
        accentColor: accent,
        showVoiceNavBar: false,
      );
    }
    return InteractiveDrumPadsPanel(
      studio: studio,
      qwerty: widget.qwerty,
      dockMode: PadDockMode.pinnedTop,
      initialViewMode: PadViewMode.listGrid,
    );
  }

  // -------------------------------------------------------------------------
  // DESKTOP / LANDSCAPE SPLIT-VIEW (`Kiri` | `Kanan`) — Dual Independent Scroll!
  // -------------------------------------------------------------------------
  Widget _buildDesktopSplitView(
    BuildContext context, {
    required bool drumOnRight,
  }) {
    const accent = DtxTouchColors.accentTriggerEdit;

    final padScrollPane = SingleChildScrollView(
      key: const Key('trigger_pad_scroll_pane'),
      padding: const EdgeInsets.only(bottom: 8),
      child: _buildTouchPadSurface(),
    );

    final paramsScrollPane = SingleChildScrollView(
      key: const Key('trigger_params_scroll_pane'),
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildTriggerParametersPanel(
            graphHeight: 120,
            twoColumnParams: true,
          ),
          const SizedBox(height: 8),
          HiHatCalibrationMonitor(studio: studio, accentColor: accent),
        ],
      ),
    );

    return Padding(
      key: const Key('trigger_split_view_root'),
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildHeaderBar(context, showPosition: true),
          const SizedBox(height: 4),
          _buildPadModeAndHideToolbar(),
          const SizedBox(height: 4),
          Expanded(
            child: !_showTouchPad
                ? paramsScrollPane
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: drumOnRight
                        ? <Widget>[
                            Expanded(flex: 6, child: paramsScrollPane),
                            const SizedBox(width: 8),
                            Expanded(flex: 5, child: padScrollPane),
                          ]
                        : <Widget>[
                            Expanded(flex: 5, child: padScrollPane),
                            const SizedBox(width: 8),
                            Expanded(flex: 6, child: paramsScrollPane),
                          ],
                  ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // PORTRAIT & `Tengah` STACKED SPLIT — Dual Independent Scroll (Point 7b)!
  // -------------------------------------------------------------------------
  Widget _buildTriggerOverview(BuildContext context, {required bool isWide}) {
    const accent = DtxTouchColors.accentTriggerEdit;
    final t = studio.trigger;

    final padScrollPane = SingleChildScrollView(
      key: const Key('trigger_pad_scroll_pane'),
      padding: const EdgeInsets.only(bottom: 4),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: _buildTouchPadSurface(),
        ),
      ),
    );

    final paramsScrollPane = SingleChildScrollView(
      key: const Key('trigger_params_scroll_pane'),
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildHeaderBar(context, showPosition: isWide),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: InkWell(
                  onTap: () => widget.onInDetailChanged(true),
                  borderRadius: BorderRadius.circular(11),
                  child: Container(
                    height: 92,
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: DtxTouchColors.surface,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: accent.withValues(alpha: 0.55)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                'Pad Type',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: DtxTouchColors.textSecondary,
                                ),
                              ),
                            ),
                            Icon(Icons.chevron_right, color: accent, size: 16),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          t.padType,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: accent,
                          ),
                        ),
                        Text(
                          'Gain ${t.gain} · Reject ${t.rejectTime}ms',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            color: DtxTouchColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  onTap: () => widget.onInDetailChanged(true),
                  borderRadius: BorderRadius.circular(11),
                  child: Container(
                    height: 92,
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: DtxTouchColors.surface,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: accent.withValues(alpha: 0.55)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                'Curve (${t.velCurve})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: DtxTouchColors.textSecondary,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              color: accent,
                              size: 16,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Expanded(
                          child: Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: const Color(0xFF15171C),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: CustomPaint(
                              painter: _DtxTriggerCurvePainter(
                                curveName: t.velCurve,
                                minLevel: t.minLevel,
                                maxLevel: t.maxLevel,
                                minVelocity: t.minVelocity,
                                maxVelocity: t.maxVelocity,
                                accent: accent,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          HiHatCalibrationMonitor(studio: studio, accentColor: accent),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildPadModeAndHideToolbar(),
          const SizedBox(height: 4),
          if (_showTouchPad) ...<Widget>[
            Expanded(flex: 4, child: padScrollPane),
            Divider(
              height: 6,
              thickness: 1,
              color: DtxTouchColors.border.withValues(alpha: 0.7),
            ),
          ],
          Expanded(flex: 6, child: paramsScrollPane),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // DEPTH 1: TRIGGER DETAIL PAGE (with Collapsible Dual-Mode Touch Pad)
  // -------------------------------------------------------------------------
  Widget _buildTriggerDetail(BuildContext context) {
    final isDesktopSpacious = UiLayoutConfig.isStudioWide(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            isDesktopSpacious ? 12 : 8,
            isDesktopSpacious ? 8 : 5,
            isDesktopSpacious ? 12 : 8,
            8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _buildHeaderBar(context, showPosition: false),
              const SizedBox(height: 5),
              _buildPadModeAndHideToolbar(),
              const SizedBox(height: 5),
              if (_showTouchPad) ...<Widget>[
                Container(
                  constraints: BoxConstraints(
                    maxHeight: isDesktopSpacious ? 260 : 190,
                  ),
                  padding: const EdgeInsets.only(bottom: 4),
                  child: SingleChildScrollView(
                    key: const Key('trigger_detail_pad_scroll_pane'),
                    child: _buildTouchPadSurface(),
                  ),
                ),
                Divider(
                  height: 6,
                  thickness: 1,
                  color: DtxTouchColors.border.withValues(alpha: 0.7),
                ),
              ],
              Expanded(
                child: SingleChildScrollView(
                  key: const Key('trigger_detail_params_scroll_pane'),
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _buildTriggerParametersPanel(
                    graphHeight: isDesktopSpacious ? 170 : 136,
                    twoColumnParams: constraints.maxWidth >= 700,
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

class _PadTypePickerDialog extends StatefulWidget {
  const _PadTypePickerDialog({required this.currentValue});
  final String currentValue;

  @override
  State<_PadTypePickerDialog> createState() => _PadTypePickerDialogState();
}

class _PadTypePickerDialogState extends State<_PadTypePickerDialog> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const accent = DtxTouchColors.accentTriggerEdit;
    final q = _search.text.trim().toLowerCase();
    final filtered = kDtxOfficialPadTypes
        .where((p) => q.isEmpty || p.toLowerCase().contains(q))
        .toList(growable: false);

    return AlertDialog(
      backgroundColor: DtxTouchColors.surface,
      title: Text(
        'Pilih PadType Yamaha DTX700 (${kDtxOfficialPadTypes.length})',
        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: 380,
        height: 420,
        child: Column(
          children: <Widget>[
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Cari PadType (KP125, XP80, PCY 155, RHH135, DT50...)',
                prefixIcon: Icon(Icons.search, size: 18),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (context, idx) {
                  final item = filtered[idx];
                  final selected = item == widget.currentValue;
                  return ListTile(
                    dense: true,
                    selected: selected,
                    selectedTileColor: accent.withValues(alpha: 0.16),
                    title: Text(
                      item,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w500,
                        color: selected ? accent : DtxTouchColors.textPrimary,
                      ),
                    ),
                    trailing: selected
                        ? const Icon(Icons.check_circle, color: accent, size: 18)
                        : null,
                    onTap: () => Navigator.of(context).pop(item),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
      ],
    );
  }
}

class _AmberStepperRow extends StatelessWidget {
  const _AmberStepperRow({
    super.key,
    required this.label,
    required this.value,
    required this.onPrev,
    required this.onNext,
    this.onTapValue,
  });

  final String label;
  final String value;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback? onTapValue;

  @override
  Widget build(BuildContext context) {
    const accent = DtxTouchColors.accentTriggerEdit;
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: DtxTouchColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DtxTouchColors.border),
      ),
      child: Row(
        children: <Widget>[
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: DtxTouchColors.textSecondary,
              ),
            ),
          ),
          const Spacer(),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            onPressed: onPrev,
            icon: const Icon(Icons.chevron_left, color: accent, size: 20),
          ),
          InkWell(
            onTap: onTapValue,
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 118,
              child: Text(
                value,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: accent,
                  decoration: onTapValue != null
                      ? TextDecoration.underline
                      : TextDecoration.none,
                  decorationColor: accent.withValues(alpha: 0.5),
                ),
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right, color: accent, size: 20),
          ),
        ],
      ),
    );
  }
}

class _DtxTriggerCurvePainter extends CustomPainter {
  const _DtxTriggerCurvePainter({
    required this.curveName,
    required this.minLevel,
    required this.maxLevel,
    required this.minVelocity,
    required this.maxVelocity,
    required this.accent,
    this.showLabels = false,
  });

  final String curveName;
  final int minLevel;
  final int maxLevel;
  final int minVelocity;
  final int maxVelocity;
  final Color accent;
  final bool showLabels;

  double _eval(double x) {
    final lower = curveName.toLowerCase();
    if (lower.startsWith('c')) {
      final idx = int.tryParse(lower.substring(1)) ?? 5;
      final exp = 0.45 + (idx - 1) * 0.19;
      return math.pow(x, exp).toDouble();
    }
    return switch (lower) {
      'loud1' => math.pow(x, 0.65).toDouble(),
      'loud2' => math.pow(x, 0.42).toDouble(),
      'hard1' => math.pow(x, 1.55).toDouble(),
      'hard2' => math.pow(x, 2.2).toDouble(),
      'fix' => 0.78,
      'spline' => (0.5 - 0.5 * math.cos(x * math.pi)).clamp(0.0, 1.0),
      _ => x,
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.09)
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      canvas.drawLine(
        Offset(size.width * i / 4, 0),
        Offset(size.width * i / 4, size.height),
        grid,
      );
      canvas.drawLine(
        Offset(0, size.height * i / 4),
        Offset(size.width, size.height * i / 4),
        grid,
      );
    }

    final xStart = (minLevel / 100.0).clamp(0.0, 0.95);
    final xEnd = (maxLevel / 100.0).clamp(xStart + 0.05, 1.0);
    final yMin = (minVelocity / 127.0).clamp(0.0, 0.95);
    final yMax = (maxVelocity / 127.0).clamp(yMin + 0.05, 1.0);

    final path = Path();
    const steps = 60;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final px = (xStart + t * (xEnd - xStart)) * size.width;
      final curveY = yMin + _eval(t) * (yMax - yMin);
      final py = size.height - curveY * size.height;
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = showLabels ? 2.8 : 2.2
        ..strokeCap = StrokeCap.round,
    );

    if (showLabels) {
      final tp = TextPainter(
        text: TextSpan(
          text:
              'Curve: $curveName · Vel $minVelocity–$maxVelocity · Lvl $minLevel–$maxLevel%',
          style: TextStyle(
            color: accent,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width - 12);
      tp.paint(canvas, const Offset(6, 4));
    }
  }

  @override
  bool shouldRepaint(covariant _DtxTriggerCurvePainter oldDelegate) => true;
}
