// Menu D — Trigger (Yamaha DTX-700 — 100% Hardware-Synced 0x20 / 0x21 SysEx)
// Sub-menus:
//   - Name : 20 Trigger Setups (01–20) + Trigger Name (ASCII -> 0x20 00 00) + Sync Modul
//   - Pad  : Velocity Curve (Loud2, Loud1, normal, hard1, hard2, C1..C10, spline, fix),
//            All 46 Official PadTypes + --: OFF, Gain, RejectTime, Min/Max Level & Velocity,
//            WaitTime, Sensitivity & Crosstalk (all synced via 0x21 <pad> <offset>)
//   - Job  : CopyPad (source setup/pad -> target setup/pad) & CopyTrg (01–20 -> 01–20)

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';
import '../widgets/param_controls.dart';
import '../widgets/studio_widgets.dart';

/// Reusable Trigger Job modal (`CopyPad` & `CopyTrg`) callable from BOTH
/// `Trigger Edit` (bottom tab) and `Details -> Trigger`.
Future<void> showTriggerJobDialog(
  BuildContext context, {
  required Dtx700StudioController studio,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _TriggerJobDialog(studio: studio),
  );
}

class _TriggerJobDialog extends StatefulWidget {
  const _TriggerJobDialog({required this.studio});
  final Dtx700StudioController studio;

  @override
  State<_TriggerJobDialog> createState() => _TriggerJobDialogState();
}

class _TriggerJobDialogState extends State<_TriggerJobDialog> {
  late int _cpSrcSetup = widget.studio.activeTriggerSetup.number;
  late int _cpSrcPad = widget.studio.selectedZone.padNumber.clamp(0, 11);
  late int _cpDstSetup = widget.studio.activeTriggerSetup.number;
  late int _cpDstPad = ((widget.studio.selectedZone.padNumber + 1) % 12);

  late int _ctSrcSetup = widget.studio.activeTriggerSetup.number;
  late int _ctDstSetup = (widget.studio.activeTriggerSetup.number % 20) + 1;

  bool _busy = false;
  String? _status;

  @override
  Widget build(BuildContext context) {
    const accent = DtxTouchColors.accentTriggerEdit;
    final setups = widget.studio.triggerSetups;
    final setupNums = List<int>.generate(setups.length, (i) => i + 1);
    final padNums = List<int>.generate(kDtxTriggerPadNames.length, (i) => i);
    String fmtSetup(int n) {
      final s = setups[(n - 1).clamp(0, setups.length - 1)];
      return '${n.toString().padLeft(2, '0')}: ${s.name}';
    }

    return AlertDialog(
      backgroundColor: DtxTouchColors.surface,
      title: const Row(
        children: <Widget>[
          Icon(Icons.build_circle_outlined, color: accent),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Trigger Job (CopyPad & CopyTrg)',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // 1. CopyPad
              const Text(
                '1. CopyPad (Salin Parameter 1 Pad → Pad Tujuan + Kirim SysEx 0x21)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  ParamDropdownRow<int>(
                    label: 'Src Trigger',
                    value: _cpSrcSetup,
                    items: setupNums,
                    itemLabel: fmtSetup,
                    width: 215,
                    onChanged: (v) => setState(() => _cpSrcSetup = v),
                  ),
                  ParamDropdownRow<int>(
                    label: 'Src Pad',
                    value: _cpSrcPad,
                    items: padNums,
                    itemLabel: (p) => kDtxTriggerPadNames[p],
                    width: 215,
                    onChanged: (v) => setState(() => _cpSrcPad = v),
                  ),
                  ParamDropdownRow<int>(
                    label: 'Dst Trigger',
                    value: _cpDstSetup,
                    items: setupNums,
                    itemLabel: fmtSetup,
                    width: 215,
                    onChanged: (v) => setState(() => _cpDstSetup = v),
                  ),
                  ParamDropdownRow<int>(
                    label: 'Dst Pad',
                    value: _cpDstPad,
                    items: padNums,
                    itemLabel: (p) => kDtxTriggerPadNames[p],
                    width: 215,
                    onChanged: (v) => setState(() => _cpDstPad = v),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  key: const Key('trigger_job_copypad_execute'),
                  onPressed: _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          final msg = await widget.studio.executeTriggerCopyPad(
                            srcSetup: _cpSrcSetup,
                            srcPad: _cpSrcPad,
                            dstSetup: _cpDstSetup,
                            dstPad: _cpDstPad,
                          );
                          if (!mounted) return;
                          setState(() {
                            _busy = false;
                            _status = msg;
                          });
                        },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Execute CopyPad'),
                ),
              ),
              const Divider(height: 22),

              // 2. CopyTrg
              const Text(
                '2. CopyTrg (Salin Seluruh Trigger Setup 01–20 + Nama & 12 Pad)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  ParamDropdownRow<int>(
                    label: 'Src Trigger',
                    value: _ctSrcSetup,
                    items: setupNums,
                    itemLabel: fmtSetup,
                    width: 215,
                    onChanged: (v) => setState(() => _ctSrcSetup = v),
                  ),
                  ParamDropdownRow<int>(
                    label: 'Dst Trigger',
                    value: _ctDstSetup,
                    items: setupNums,
                    itemLabel: fmtSetup,
                    width: 215,
                    onChanged: (v) => setState(() => _ctDstSetup = v),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  key: const Key('trigger_job_copytrg_execute'),
                  onPressed: _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          final msg = await widget.studio.executeTriggerCopyTrg(
                            srcSetup: _ctSrcSetup,
                            dstSetup: _ctDstSetup,
                          );
                          if (!mounted) return;
                          setState(() {
                            _busy = false;
                            _status = msg;
                          });
                        },
                  icon: const Icon(Icons.file_copy_outlined, size: 16),
                  label: const Text('Execute CopyTrg'),
                ),
              ),
              if (_status != null) ...<Widget>[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: accent.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    _status!,
                    style: const TextStyle(fontSize: 11.5, color: accent),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Tutup'),
        ),
      ],
    );
  }
}

class TriggerMenuPage extends StatefulWidget {
  const TriggerMenuPage({super.key, required this.studio});

  final Dtx700StudioController studio;

  @override
  State<TriggerMenuPage> createState() => _TriggerMenuPageState();
}

class _TriggerMenuPageState extends State<TriggerMenuPage> {
  int _sub = 0; // 0:Name, 1:Pad, 2:Job
  int _padSub = 0; // 0:Curve, 1:PadType, 2:CrssTalk
  bool _syncing = false;

  late final TextEditingController _nameCtrl =
      TextEditingController(text: widget.studio.activeTriggerSetup.name);

  int _copyPadSrcSetup = 1;
  int _copyPadSrcPad = 0;
  int _copyPadDstSetup = 1;
  int _copyPadDstPad = 1;
  int _copyTrgSrcSetup = 1;
  int _copyTrgDstSetup = 2;

  static const List<String> _tabs = <String>['Name', 'Pad', 'Job'];

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final studio = widget.studio;
        final setup = studio.activeTriggerSetup;
        final t = studio.trigger;
        final setups = studio.triggerSetups;
        final setupNums = List<int>.generate(setups.length, (i) => i + 1);
        final padNums = List<int>.generate(kDtxTriggerPadNames.length, (i) => i);
        final zoneIds = kAll36PadZones.map((z) => z.id).toList(growable: false);

        if (_nameCtrl.text != setup.name &&
            !FocusScope.of(context).hasPrimaryFocus) {
          _nameCtrl.text = setup.name;
        }
        final safePadType = kDtxOfficialPadTypes.contains(t.padType)
            ? t.padType
            : kDtxOfficialPadTypes[6];

        String fmtSetup(int n) {
          final s = setups[(n - 1).clamp(0, setups.length - 1)];
          return '${n.toString().padLeft(2, '0')}: ${s.name}';
        }

        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: <Widget>[
                  Wrap(
                    spacing: 6,
                    children: <Widget>[
                      for (var i = 0; i < _tabs.length; i++)
                        ChoiceChip(
                          label: Text(_tabs[i]),
                          selected: _sub == i,
                          onSelected: (_) => setState(() => _sub = i),
                        ),
                    ],
                  ),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _syncing
                        ? null
                        : () async {
                            setState(() => _syncing = true);
                            final msg =
                                await studio.syncTriggerSetupFromModule();
                            if (!mounted) return;
                            _nameCtrl.text = studio.activeTriggerSetup.name;
                            setState(() => _syncing = false);
                            _snack(msg);
                          },
                    icon: _syncing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync_rounded, size: 15),
                    label: const Text(
                      'Sync Trigger dari Modul',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
                ],
              ),
            ),
            switch (_sub) {
              0 => SectionCard(
                  title: 'Trigger · Name & 20 Trigger Setups (01–20)',
                  subtitle:
                      'Sinkron dua arah via SysEx 0x20 00 00 (Trigger Name) & 0x21 (12 Pad Inputs)',
                  icon: Icons.drive_file_rename_outline,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      DropdownButtonFormField<int>(
                        key: const Key('trigger_menu_setup_dropdown'),
                        value: setup.number,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Trigger Setup Slot (01–20)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: <DropdownMenuItem<int>>[
                          for (final s in setups)
                            DropdownMenuItem<int>(
                              value: s.number,
                              child: Text(
                                '${s.number.toString().padLeft(2, '0')}: ${s.name}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (setupNum) {
                          if (setupNum == null) return;
                          studio.selectTriggerSetup(setupNum);
                          _nameCtrl.text = studio.activeTriggerSetup.name;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('trigger_menu_name_field'),
                        controller: _nameCtrl,
                        maxLength: 12,
                        decoration: const InputDecoration(
                          labelText: 'Trigger Name (ASCII · Sync Modul 0x20)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: studio.updateTriggerSetupName,
                      ),
                    ],
                  ),
                ),
              1 => SectionCard(
                  title:
                      'Trigger · Pad (${kDtxTriggerPadNames[studio.selectedZone.padNumber.clamp(0, 11)]})',
                  subtitle:
                      'Preset #${setup.number.toString().padLeft(2, '0')} (${setup.name}) · 46 Official PadTypes & Curves',
                  icon: Icons.sensors,
                  trailing: SegmentedButton<int>(
                    showSelectedIcon: false,
                    style:
                        const ButtonStyle(visualDensity: VisualDensity.compact),
                    segments: const <ButtonSegment<int>>[
                      ButtonSegment<int>(value: 0, label: Text('Curve')),
                      ButtonSegment<int>(value: 1, label: Text('PadType')),
                      ButtonSegment<int>(value: 2, label: Text('CrssTalk')),
                    ],
                    selected: <int>{_padSub},
                    onSelectionChanged: (s) =>
                        setState(() => _padSub = s.first),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      // Quick Pad Input selector (all 12 physical pads)
                      ParamDropdownRow<int>(
                        label: 'Pilih Pad Input',
                        value: studio.selectedZone.padNumber.clamp(0, 11),
                        items: padNums,
                        itemLabel: (p) => kDtxTriggerPadNames[p],
                        width: 210,
                        onChanged: (p) {
                          final z = kAll36PadZones.firstWhere(
                            (e) => e.padNumber == p,
                            orElse: () => kAll36PadZones.first,
                          );
                          studio.selectPadZone(z);
                        },
                      ),
                      const SizedBox(height: 10),
                      switch (_padSub) {
                        0 => Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: <Widget>[
                                  for (final c in kDtxTriggerCurves)
                                    ChoiceChip(
                                      label: Text(c),
                                      selected: t.velCurve.toLowerCase() ==
                                          c.toLowerCase(),
                                      onSelected: (_) =>
                                          studio.updateTriggerPadSetting(
                                        velCurve: c,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Container(
                                height: 190,
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest
                                      .withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .outlineVariant
                                        .withValues(alpha: 0.5),
                                  ),
                                ),
                                child: CustomPaint(
                                  painter: _VelocityCurvePainter(
                                    curveName: t.velCurve,
                                    lineColor:
                                        Theme.of(context).colorScheme.primary,
                                    gridColor: Theme.of(context)
                                        .colorScheme
                                        .outlineVariant,
                                  ),
                                  child: Align(
                                    alignment: Alignment.topLeft,
                                    child: Text(
                                      'VelCurve: ${t.velCurve} (Input Hit → Output MIDI Velocity)',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        1 => Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              ParamDropdownRow<String>(
                                label: 'PadType (${kDtxOfficialPadTypes.length})',
                                value: safePadType,
                                items: kDtxOfficialPadTypes,
                                width: 220,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(padType: v),
                              ),
                              const SizedBox(height: 8),
                              ParamSliderRow(
                                label: 'Gain',
                                valueText: '${t.gain}',
                                value: t.gain.toDouble(),
                                min: 0,
                                max: 99,
                                divisions: 99,
                                onChanged: (v) => studio
                                    .updateTriggerPadSetting(gain: v.round()),
                              ),
                              ParamSliderRow(
                                label: 'RejectTime',
                                valueText: '${t.rejectTime} ms',
                                value: t.rejectTime.toDouble(),
                                min: 0,
                                max: 99,
                                divisions: 99,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  rejectTime: v.round(),
                                ),
                              ),
                              ParamSliderRow(
                                label: 'MinLevel',
                                valueText: '${t.minLevel}%',
                                value: t.minLevel.toDouble(),
                                min: 1,
                                max: 99,
                                divisions: 98,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  minLevel: v.round(),
                                ),
                              ),
                              ParamSliderRow(
                                label: 'MaxLevel',
                                valueText: '${t.maxLevel}%',
                                value: t.maxLevel.toDouble(),
                                min: 1,
                                max: 99,
                                divisions: 98,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  maxLevel: v.round(),
                                ),
                              ),
                              ParamSliderRow(
                                label: 'MinVelocity',
                                valueText: '${t.minVelocity}',
                                value: t.minVelocity.toDouble(),
                                min: 1,
                                max: 127,
                                divisions: 126,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  minVelocity: v.round(),
                                ),
                              ),
                              ParamSliderRow(
                                label: 'MaxVelocity',
                                valueText: '${t.maxVelocity}',
                                value: t.maxVelocity.toDouble(),
                                min: 1,
                                max: 127,
                                divisions: 126,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  maxVelocity: v.round(),
                                ),
                              ),
                              const Divider(height: 16),
                              ParamSliderRow(
                                label: 'WaitTime (Head/Bow)',
                                valueText: '${t.waitTimeHeadBow}',
                                value: t.waitTimeHeadBow.toDouble(),
                                min: 0,
                                max: 32,
                                divisions: 32,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  waitTimeHeadBow: v.round(),
                                ),
                              ),
                              ParamSliderRow(
                                label: 'WaitTime (OpenEdgeOffset)',
                                valueText:
                                    '${t.waitTimeOpenEdgeOffset >= 0 ? '+' : ''}${t.waitTimeOpenEdgeOffset}',
                                value: t.waitTimeOpenEdgeOffset.toDouble(),
                                min: -16,
                                max: 16,
                                divisions: 32,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  waitTimeOpenEdgeOffset: v.round(),
                                ),
                              ),
                              ParamSliderRow(
                                label: 'WaitTime (CloseCupOffset)',
                                valueText:
                                    '${t.waitTimeCloseCupOffset >= 0 ? '+' : ''}${t.waitTimeCloseCupOffset}',
                                value: t.waitTimeCloseCupOffset.toDouble(),
                                min: -16,
                                max: 16,
                                divisions: 32,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  waitTimeCloseCupOffset: v.round(),
                                ),
                              ),
                              const Divider(height: 16),
                              ParamSliderRow(
                                label: 'Sensitivity (Head/Bow)',
                                valueText: '${t.sensHeadBow}',
                                value: t.sensHeadBow.toDouble(),
                                min: 0,
                                max: 99,
                                divisions: 99,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  sensHeadBow: v.round(),
                                ),
                              ),
                              ParamSliderRow(
                                label: 'Sensitivity (OpenEdge)',
                                valueText: '${t.sensOpenEdge}',
                                value: t.sensOpenEdge.toDouble(),
                                min: 0,
                                max: 99,
                                divisions: 99,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  sensOpenEdge: v.round(),
                                ),
                              ),
                              ParamSliderRow(
                                label: 'Sensitivity (CloseCup)',
                                valueText: '${t.sensCloseCup}',
                                value: t.sensCloseCup.toDouble(),
                                min: 0,
                                max: 99,
                                divisions: 99,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  sensCloseCup: v.round(),
                                ),
                              ),
                              ParamSliderRow(
                                label: 'NoiseFltrTbl',
                                valueText: 'Table ${t.noiseFltrTbl}',
                                value: t.noiseFltrTbl.toDouble(),
                                min: 0,
                                max: 10,
                                divisions: 10,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  noiseFltrTbl: v.round(),
                                ),
                              ),
                            ],
                          ),
                        _ => Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              ParamSliderRow(
                                label: 'Level (Reject Level All)',
                                valueText: '${t.rejectLevelAll}%',
                                value: t.rejectLevelAll.toDouble(),
                                min: 0,
                                max: 99,
                                divisions: 99,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  rejectLevelAll: v.round(),
                                ),
                              ),
                              ParamSliderRow(
                                label: 'Level (Reject Level)',
                                valueText: '${t.rejectLevelSpecific}%',
                                value: t.rejectLevelSpecific.toDouble(),
                                min: 0,
                                max: 99,
                                divisions: 99,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  rejectLevelSpecific: v.round(),
                                ),
                              ),
                              const SizedBox(height: 8),
                              ParamDropdownRow<String>(
                                label: 'From (Crosstalk Source)',
                                value: zoneIds.contains(t.crosstalkFrom)
                                    ? t.crosstalkFrom
                                    : zoneIds.first,
                                items: zoneIds,
                                onChanged: (v) =>
                                    studio.updateTriggerPadSetting(
                                  crosstalkFrom: v,
                                ),
                              ),
                            ],
                          ),
                      },
                    ],
                  ),
                ),
              _ => SectionCard(
                  title: 'Trigger · Job (CopyPad & CopyTrg)',
                  subtitle:
                      'Salin parameter antar Pad atau seluruh Trigger Setup (01–20) langsung ke modul DTX700',
                  icon: Icons.build_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        'CopyPad',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          ParamDropdownRow<int>(
                            label: 'Src Trigger',
                            value: _copyPadSrcSetup,
                            items: setupNums,
                            itemLabel: fmtSetup,
                            width: 195,
                            onChanged: (v) =>
                                setState(() => _copyPadSrcSetup = v),
                          ),
                          ParamDropdownRow<int>(
                            label: 'Src Pad',
                            value: _copyPadSrcPad,
                            items: padNums,
                            itemLabel: (p) => kDtxTriggerPadNames[p],
                            width: 195,
                            onChanged: (v) =>
                                setState(() => _copyPadSrcPad = v),
                          ),
                          ParamDropdownRow<int>(
                            label: 'Dst Trigger',
                            value: _copyPadDstSetup,
                            items: setupNums,
                            itemLabel: fmtSetup,
                            width: 195,
                            onChanged: (v) =>
                                setState(() => _copyPadDstSetup = v),
                          ),
                          ParamDropdownRow<int>(
                            label: 'Dst Pad',
                            value: _copyPadDstPad,
                            items: padNums,
                            itemLabel: (p) => kDtxTriggerPadNames[p],
                            width: 195,
                            onChanged: (v) =>
                                setState(() => _copyPadDstPad = v),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () async {
                              final msg = await studio.executeTriggerCopyPad(
                                srcSetup: _copyPadSrcSetup,
                                srcPad: _copyPadSrcPad,
                                dstSetup: _copyPadDstSetup,
                                dstPad: _copyPadDstPad,
                              );
                              _snack(msg);
                            },
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: const Text('CopyPad'),
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      const Text(
                        'CopyTrg (Trigger Setup 01–20)',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          ParamDropdownRow<int>(
                            label: 'Src Trigger',
                            value: _copyTrgSrcSetup,
                            items: setupNums,
                            itemLabel: fmtSetup,
                            width: 195,
                            onChanged: (v) =>
                                setState(() => _copyTrgSrcSetup = v),
                          ),
                          ParamDropdownRow<int>(
                            label: 'Dst Trigger',
                            value: _copyTrgDstSetup,
                            items: setupNums,
                            itemLabel: fmtSetup,
                            width: 195,
                            onChanged: (v) =>
                                setState(() => _copyTrgDstSetup = v),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () async {
                              final msg = await studio.executeTriggerCopyTrg(
                                srcSetup: _copyTrgSrcSetup,
                                dstSetup: _copyTrgDstSetup,
                              );
                              _snack(msg);
                            },
                            icon: const Icon(Icons.file_copy_outlined, size: 16),
                            label: const Text('CopyTrg'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            },
          ],
        );
      },
    );
  }
}

class _VelocityCurvePainter extends CustomPainter {
  const _VelocityCurvePainter({
    required this.curveName,
    required this.lineColor,
    required this.gridColor,
  });

  final String curveName;
  final Color lineColor;
  final Color gridColor;

  double _evaluate(double x) {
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
      'spline' => (0.5 - 0.5 * math.cos(x * math.pi)).clamp(0.0, 1.0),
      'fix' => 0.78,
      _ => x,
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.35)
      ..strokeWidth = 1;

    for (var i = 1; i < 4; i++) {
      final dx = size.width * (i / 4);
      final dy = size.height * (i / 4);
      canvas.drawLine(Offset(dx, 20), Offset(dx, size.height), gridPaint);
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), gridPaint);
    }

    final curvePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;

    final path = Path();
    const steps = 60;
    const topPad = 24.0;
    final h = size.height - topPad;

    for (var i = 0; i <= steps; i++) {
      final xNorm = i / steps;
      final yNorm = _evaluate(xNorm).clamp(0.0, 1.0);
      final px = xNorm * size.width;
      final py = size.height - (yNorm * h);
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    canvas.drawPath(path, curvePaint);
  }

  @override
  bool shouldRepaint(covariant _VelocityCurvePainter oldDelegate) =>
      oldDelegate.curveName != curveName || oldDelegate.lineColor != lineColor;
}
