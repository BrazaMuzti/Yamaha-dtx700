// Menu C — Utility (Yamaha DTX-700)
// Compact multi-column layout using RotaryKnobs for MasterEQ & Pad tuning:
// Sub-menus: General | MasterEQ | Pad | EffectSw | MIDI | FactSet

import 'package:dtx700_app/core/dtx700_data_list.dart';
import 'package:flutter/material.dart';

import '../models/dtx700_state.dart';
import '../widgets/param_controls.dart';
import '../widgets/parametric_eq_widget.dart';
import '../widgets/rotary_controls.dart';
import '../widgets/studio_widgets.dart';

class UtilityMenuPage extends StatefulWidget {
  const UtilityMenuPage({super.key, required this.studio});

  final Dtx700StudioController studio;

  @override
  State<UtilityMenuPage> createState() => _UtilityMenuPageState();
}

class _UtilityMenuPageState extends State<UtilityMenuPage> {
  int _sub = 0;

  static const List<String> _tabs = <String>[
    'General',
    'MasterEQ',
    'Pad',
    'EffectSw',
    'MIDI',
    'FactSet',
  ];

  Future<void> _confirmFactoryReset(Dtx700StudioController studio) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Instrument Reset'),
        content: const Text(
          'This will restore all Yamaha DTX700 utility settings to factory '
          'defaults and send a Factory Reset command if MIDI OUT is connected. '
          'Continue?',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Execute Reset'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    studio.executeFactoryReset();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Instrument Reset executed.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final studio = widget.studio;
        final u = studio.utility;

        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (var i = 0; i < _tabs.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(_tabs[i]),
                          selected: _sub == i,
                          onSelected: (_) => setState(() => _sub = i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            switch (_sub) {
              0 => SectionCard(
                  title: 'Utility · General',
                  subtitle: 'Master volume, tuning, stereo depth & system prefs',
                  icon: Icons.settings_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      CompactParamGrid(
                        children: <Widget>[
                          StudioFader(
                            label: 'MasterVolume',
                            value: u.masterVolume.toDouble(),
                            min: 0,
                            max: 127,
                            defaultValue: 115,
                            icon: Icons.volume_up_outlined,
                            onChanged: (v) => studio.mutateParam(
                              () => u.masterVolume = v.round(),
                              addrHi: 0x00,
                              addrMid: 0x00,
                              addrLo: 0x04,
                              data: <int>[v.round()],
                              description: 'MasterVolume',
                            ),
                          ),
                          ParamSliderRow(
                            label: 'MasterTune',
                            valueText: '${u.masterTune.toStringAsFixed(1)} Hz',
                            value: u.masterTune,
                            min: 415.3,
                            max: 466.2,
                            defaultValue: 440.0,
                            decimals: 1,
                            onChanged: (v) => studio.mutateParam(
                              () => u.masterTune = (v * 10).round() / 10.0,
                            ),
                          ),
                          ParamSliderRow(
                            label: 'PanDepth',
                            valueText: '${u.panDepth}%',
                            value: u.panDepth.toDouble(),
                            min: 0,
                            max: 100,
                            defaultValue: 100,
                            onChanged: (v) => studio
                                .mutateParam(() => u.panDepth = v.round()),
                          ),
                          ParamSliderRow(
                            label: 'PlayCount',
                            valueText: '${u.playCount}',
                            value: u.playCount.toDouble(),
                            min: 0,
                            max: 127,
                            defaultValue: 0,
                            onChanged: (v) => studio
                                .mutateParam(() => u.playCount = v.round()),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: <Widget>[
                          ParamDropdownRow<String>(
                            label: 'AuxOutSel',
                            value: u.auxOutSel,
                            items: const <String>[
                              'Phones',
                              'Main',
                              'Phones + Main',
                            ],
                            onChanged: (v) =>
                                studio.mutateParam(() => u.auxOutSel = v),
                          ),
                          ParamDropdownRow<String>(
                            label: 'AutoPowerOff',
                            value: u.autoPowerOff,
                            items: const <String>[
                              'Off',
                              '5 min',
                              '10 min',
                              '15 min',
                              '30 min',
                              '60 min',
                            ],
                            onChanged: (v) =>
                                studio.mutateParam(() => u.autoPowerOff = v),
                          ),
                          ParamDropdownRow<String>(
                            label: 'LCD Mode',
                            value: u.lcdMode,
                            items: const <String>[
                              'Standard',
                              'High Contrast',
                              'Dark Stage',
                            ],
                            onChanged: (v) =>
                                studio.mutateParam(() => u.lcdMode = v),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              1 => SectionCard(
                  title: 'Utility · MasterEQ (5-Band Parametric + Presets 1–5)',
                  subtitle:
                      'Official DTX700 Master EQ Presets (1 Flat .. 5 Low Cut) with interactive graph & 5-band table',
                  icon: Icons.equalizer,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      ParametricEq5BandWidget(studio: studio),
                      const Divider(height: 24),
                      CompactParamGrid(
                        minColumnWidth: 240,
                        children: <Widget>[
                          _MasterEqBand(
                            title: 'Low Band (Hardware Mirror)',
                            knobs: <Widget>[
                              RotaryKnob(
                                label: 'LowGain',
                                value: u.lowGain.toDouble(),
                                min: -12,
                                max: 12,
                                defaultValue: 0,
                                valueText:
                                    '${u.lowGain >= 0 ? '+' : ''}${u.lowGain} dB',
                                onChanged: (v) => studio.updateMasterEqBand(
                                  0,
                                  gain: v,
                                ),
                              ),
                              RotaryKnob(
                                label: 'LowFreq',
                                value: u.lowFreq.toDouble(),
                                min: 32,
                                max: 2000,
                                defaultValue: 80,
                                valueText: '${u.lowFreq} Hz',
                                onChanged: (v) => studio.updateMasterEqBand(
                                  0,
                                  freq: v,
                                ),
                              ),
                              RotaryKnob(
                                label: 'LowQ',
                                value: u.lowQ,
                                min: 0.1,
                                max: 12.0,
                                defaultValue: 0.7,
                                decimals: 1,
                                onChanged: (v) => studio.updateMasterEqBand(
                                  0,
                                  q: v,
                                ),
                              ),
                            ],
                            footer: ParamDropdownRow<String>(
                              label: 'LowShape',
                              value: u.lowShape,
                              items: const <String>['Shelving', 'Peaking'],
                              width: 170,
                              onChanged: (v) =>
                                  studio.mutateParam(() => u.lowShape = v),
                            ),
                          ),
                          _MasterEqBand(
                            title: 'Mid Band (Hardware Mirror)',
                            knobs: <Widget>[
                              RotaryKnob(
                                label: 'MidGain',
                                value: u.midGain.toDouble(),
                                min: -12,
                                max: 12,
                                defaultValue: 0,
                                valueText:
                                    '${u.midGain >= 0 ? '+' : ''}${u.midGain} dB',
                                onChanged: (v) => studio.updateMasterEqBand(
                                  2,
                                  gain: v,
                                ),
                              ),
                              RotaryKnob(
                                label: 'MidFreq',
                                value: u.midFreq.toDouble(),
                                min: 100,
                                max: 10000,
                                defaultValue: 1000,
                                valueText: '${u.midFreq} Hz',
                                onChanged: (v) => studio.updateMasterEqBand(
                                  2,
                                  freq: v,
                                ),
                              ),
                              RotaryKnob(
                                label: 'MidQ',
                                value: u.midQ,
                                min: 0.1,
                                max: 12.0,
                                defaultValue: 1.2,
                                decimals: 1,
                                onChanged: (v) => studio.updateMasterEqBand(
                                  2,
                                  q: v,
                                ),
                              ),
                            ],
                          ),
                          _MasterEqBand(
                            title: 'High Band (Hardware Mirror)',
                            knobs: <Widget>[
                              RotaryKnob(
                                label: 'HighGain',
                                value: u.highGain.toDouble(),
                                min: -12,
                                max: 12,
                                defaultValue: 0,
                                valueText:
                                    '${u.highGain >= 0 ? '+' : ''}${u.highGain} dB',
                                onChanged: (v) => studio.updateMasterEqBand(
                                  4,
                                  gain: v,
                                ),
                              ),
                              RotaryKnob(
                                label: 'HighFreq',
                                value: u.highFreq.toDouble(),
                                min: 500,
                                max: 16000,
                                defaultValue: 8000,
                                valueText: '${u.highFreq} Hz',
                                onChanged: (v) => studio.updateMasterEqBand(
                                  4,
                                  freq: v,
                                ),
                              ),
                              RotaryKnob(
                                label: 'HighQ',
                                value: u.highQ,
                                min: 0.1,
                                max: 12.0,
                                defaultValue: 0.7,
                                decimals: 1,
                                onChanged: (v) => studio.updateMasterEqBand(
                                  4,
                                  q: v,
                                ),
                              ),
                            ],
                            footer: ParamDropdownRow<String>(
                              label: 'HighShape',
                              value: u.highShape,
                              items: const <String>['Shelving', 'Peaking'],
                              width: 170,
                              onChanged: (v) =>
                                  studio.mutateParam(() => u.highShape = v),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              2 => SectionCard(
                  title: 'Utility · Pad',
                  subtitle: 'Global Hi-Hat pedal, splash, choke & CC response',
                  icon: Icons.album_outlined,
                  child: Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: <Widget>[
                      RotaryKnob(
                        label: 'CC Ch',
                        value: u.padFuncCcCh.toDouble(),
                        min: 1,
                        max: 16,
                        defaultValue: 10,
                        valueText: 'Ch ${u.padFuncCcCh}',
                        onChanged: (v) => studio
                            .mutateParam(() => u.padFuncCcCh = v.round()),
                      ),
                      RotaryKnob(
                        label: 'CC Val',
                        value: u.padFuncCcVal.toDouble(),
                        min: 0,
                        max: 127,
                        defaultValue: 64,
                        onChanged: (v) => studio
                            .mutateParam(() => u.padFuncCcVal = v.round()),
                      ),
                      RotaryKnob(
                        label: 'FootClosePos',
                        value: u.footClosePos.toDouble(),
                        min: -32,
                        max: 32,
                        defaultValue: 0,
                        valueText:
                            '${u.footClosePos >= 0 ? '+' : ''}${u.footClosePos}',
                        onChanged: (v) => studio
                            .mutateParam(() => u.footClosePos = v.round()),
                      ),
                      RotaryKnob(
                        label: 'SplashSens',
                        value: u.footSplashSens.toDouble(),
                        min: -64,
                        max: 63,
                        defaultValue: 0,
                        valueText:
                            '${u.footSplashSens >= 0 ? '+' : ''}${u.footSplashSens}',
                        onChanged: (v) => studio
                            .mutateParam(() => u.footSplashSens = v.round()),
                      ),
                      RotaryKnob(
                        label: 'HH-KickSens',
                        value: u.hhKickVelSens.toDouble(),
                        min: 0,
                        max: 127,
                        defaultValue: 64,
                        onChanged: (v) => studio
                            .mutateParam(() => u.hhKickVelSens = v.round()),
                      ),
                      RotaryKnob(
                        label: 'ChokeRate',
                        value: u.cymbalChokeRate.toDouble(),
                        min: 0,
                        max: 127,
                        defaultValue: 64,
                        onChanged: (v) => studio
                            .mutateParam(() => u.cymbalChokeRate = v.round()),
                      ),
                    ],
                  ),
                ),
              3 => SectionCard(
                  title: 'Utility · EffectSw',
                  subtitle: 'Global On/Off bypass switches for DTX700 DSP blocks',
                  icon: Icons.auto_awesome_outlined,
                  child: CompactParamGrid(
                    children: <Widget>[
                      ParamSwitchTile(
                        label: 'Variation',
                        value: u.variationOn,
                        onChanged: (v) => studio.mutateParam(
                          () => u.variationOn = v,
                          addrHi: 0x00,
                          addrMid: 0x30,
                          addrLo: 0x00,
                          data: <int>[v ? 1 : 0],
                          description: 'EffectSw Variation',
                        ),
                      ),
                      ParamSwitchTile(
                        label: 'Chorus',
                        value: u.chorusOn,
                        onChanged: (v) => studio.mutateParam(
                          () => u.chorusOn = v,
                          addrHi: 0x00,
                          addrMid: 0x30,
                          addrLo: 0x01,
                          data: <int>[v ? 1 : 0],
                          description: 'EffectSw Chorus',
                        ),
                      ),
                      ParamSwitchTile(
                        label: 'Reverb',
                        value: u.reverbOn,
                        onChanged: (v) => studio.mutateParam(
                          () => u.reverbOn = v,
                          addrHi: 0x00,
                          addrMid: 0x30,
                          addrLo: 0x02,
                          data: <int>[v ? 1 : 0],
                          description: 'EffectSw Reverb',
                        ),
                      ),
                      ParamSwitchTile(
                        label: 'SnareBuzz',
                        value: u.snareBuzzOn,
                        onChanged: (v) => studio.mutateParam(
                          () => u.snareBuzzOn = v,
                          addrHi: 0x00,
                          addrMid: 0x30,
                          addrLo: 0x03,
                          data: <int>[v ? 1 : 0],
                          description: 'EffectSw SnareBuzz',
                        ),
                      ),
                      ParamSwitchTile(
                        label: 'Resonance',
                        value: u.resonanceOn,
                        onChanged: (v) => studio.mutateParam(
                          () => u.resonanceOn = v,
                          addrHi: 0x00,
                          addrMid: 0x30,
                          addrLo: 0x04,
                          data: <int>[v ? 1 : 0],
                          description: 'EffectSw Resonance',
                        ),
                      ),
                    ],
                  ),
                ),
              4 => SectionCard(
                  title: 'Utility · MIDI',
                  subtitle: 'System MIDI routing, clock sync, and DeviceNo',
                  icon: Icons.cable_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: <Widget>[
                          ParamDropdownRow<String>(
                            label: 'MIDI IN/OUT',
                            value: u.midiInOut,
                            items: const <String>['USB', 'MIDI'],
                            width: 140,
                            onChanged: (v) =>
                                studio.mutateParam(() => u.midiInOut = v),
                          ),
                          ParamDropdownRow<String>(
                            label: 'ThruPort',
                            value: u.thruPort,
                            items: const <String>['Off', 'MIDI', 'USB'],
                            width: 140,
                            onChanged: (v) =>
                                studio.mutateParam(() => u.thruPort = v),
                          ),
                          ParamDropdownRow<String>(
                            label: 'MIDI Sync',
                            value: u.midiSync,
                            items: const <String>[
                              'Internal',
                              'External',
                              'Auto',
                            ],
                            width: 150,
                            onChanged: (v) =>
                                studio.mutateParam(() => u.midiSync = v),
                          ),
                          ParamDropdownRow<int>(
                            label: 'DeviceNo',
                            value: u.deviceNo,
                            items: List<int>.generate(16, (i) => i + 1),
                            itemLabel: (n) => 'Device $n',
                            width: 140,
                            onChanged: (v) {
                              studio.mutateParam(() => u.deviceNo = v);
                              studio.midi.setDeviceId(v - 1);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      CompactParamGrid(
                        minColumnWidth: 190,
                        children: <Widget>[
                          ParamSwitchTile(
                            label: 'LocalCtrl',
                            value: u.localCtrl,
                            onChanged: (v) =>
                                studio.mutateParam(() => u.localCtrl = v),
                          ),
                          ParamSwitchTile(
                            label: 'ClockOut',
                            value: u.clockOut,
                            onChanged: (v) =>
                                studio.mutateParam(() => u.clockOut = v),
                          ),
                          ParamSwitchTile(
                            label: 'SeqCtrl',
                            value: u.seqCtrl,
                            onChanged: (v) =>
                                studio.mutateParam(() => u.seqCtrl = v),
                          ),
                          ParamSwitchTile(
                            label: 'Merge',
                            value: u.merge,
                            onChanged: (v) =>
                                studio.mutateParam(() => u.merge = v),
                          ),
                          ParamSwitchTile(
                            label: 'Rcv10ch',
                            value: u.rcv10ch,
                            onChanged: (v) =>
                                studio.mutateParam(() => u.rcv10ch = v),
                          ),
                          ParamSwitchTile(
                            label: 'RcvPC',
                            value: u.rcvPc,
                            onChanged: (v) =>
                                studio.mutateParam(() => u.rcvPc = v),
                          ),
                          ParamSwitchTile(
                            label: 'RcvPC10ch',
                            value: u.rcvPc10ch,
                            onChanged: (v) =>
                                studio.mutateParam(() => u.rcvPc10ch = v),
                          ),
                          ParamSwitchTile(
                            label: 'PolyAfter',
                            value: u.polyAfter,
                            onChanged: (v) =>
                                studio.mutateParam(() => u.polyAfter = v),
                          ),
                          ParamSwitchTile(
                            label: 'SendHH',
                            value: u.sendHh,
                            onChanged: (v) =>
                                studio.mutateParam(() => u.sendHh = v),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          OutlinedButton.icon(
                            onPressed: () {
                              studio.midi.sendRaw(
                                buildDtxIdentityRequest(
                                  device: (u.deviceNo - 1).clamp(0, 15),
                                ),
                              );
                            },
                            icon: const Icon(Icons.fingerprint, size: 16),
                            label: const Text('Identity Request'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              studio.midi.sendRaw(
                                buildDtxXgSystemOnSysex(
                                  device: (u.deviceNo - 1).clamp(0, 15),
                                ),
                              );
                            },
                            icon: const Icon(Icons.bolt_outlined, size: 16),
                            label: const Text('XG System On'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              studio.midi.sendRaw(
                                buildDtxMasterVolumeSysex(u.masterVolume),
                              );
                            },
                            icon: const Icon(Icons.volume_up_outlined, size: 16),
                            label: const Text('Sync Master Vol SysEx'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              _ => SectionCard(
                  title: 'Utility · FactSet',
                  subtitle: 'Power-on autoload and Factory Instrument Reset',
                  icon: Icons.restart_alt,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      ParamSwitchTile(
                        label: 'PowerOn Auto',
                        subtitle:
                            'Automatically restore factory settings on power-up',
                        value: u.powerOnAuto,
                        onChanged: (v) =>
                            studio.mutateParam(() => u.powerOnAuto = v),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              Theme.of(context).colorScheme.errorContainer,
                          foregroundColor:
                              Theme.of(context).colorScheme.onErrorContainer,
                        ),
                        onPressed: () => _confirmFactoryReset(studio),
                        icon: const Icon(Icons.warning_amber_rounded),
                        label: const Text('Instrument Reset'),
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

class _MasterEqBand extends StatelessWidget {
  const _MasterEqBand({
    required this.title,
    required this.knobs,
    this.footer,
  });

  final String title;
  final List<Widget> knobs;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 8, children: knobs),
          if (footer != null) ...<Widget>[
            const SizedBox(height: 8),
            footer!,
          ],
        ],
      ),
    );
  }
}
