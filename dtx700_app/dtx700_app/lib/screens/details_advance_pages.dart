// Authentic Yamaha DTX Touch Advance Settings Sub-Pages (Lime #9CE800 Accent):
//   1. AdvanceKitEditPage : Common, Trigger Input & Trigger Input Source / Voice params
//   2. AdvanceTriggerPage : Input Mode (paired/separate), Trigger Input, Custom Curve X1/Y1/X2/Y2,
//                           and Crosstalk for all 14 pads
//   3. AdvanceClickPage   : Sound Set, Beat, Count Off, Human Voice Vol/Mode,
//                           Beat Category (Accent/4th/8th/16th/Triplet), Start/Stop
//   4. AdvanceUtilityPage : Group Output Levels, Click Out, Local Ctrl, Humanize,
//                           AUX/USB/Rec/Song Vol, Xstick, Snare/Ride Pos, Output Gain -18..+18 dB,
//                           HiHat Pitch Up, MIDI Note Map, Routing, AUX In Gain 0/+6/+12 dB,
//                           MIDI DeviceNo/Rcv10ch/RcvPC & FactSet

import 'package:dtx700_app/core/dtx700_data_list.dart';
import 'package:flutter/material.dart';

import '../core/app_i18n.dart';
import '../core/ui_layout_mode.dart';
import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';
import '../widgets/inst_selection_sheet.dart';
import '../widgets/hihat_monitor_widget.dart';
import '../widgets/kit_job_dialog.dart';
import '../widgets/midi_assign_panel.dart';
import '../widgets/param_controls.dart';
import '../widgets/rotary_controls.dart';
import '../widgets/studio_widgets.dart';
import 'trigger_edit_screen.dart';

// ---------------------------------------------------------------------------
// 1. ADVANCE KIT EDIT
// ---------------------------------------------------------------------------

class AdvanceKitEditPage extends StatelessWidget {
  const AdvanceKitEditPage({super.key, required this.studio});
  final Dtx700StudioController studio;

  @override
  Widget build(BuildContext context) {
    const accent = DtxTouchColors.accentDetails;
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) {
        final c = studio.kitCommon;
        final amb = studio.ambience;
        final mfx = studio.masterFx;
        final padFx = studio.activePadEffect;
        final layer = studio.activeLayerParams;
        final v = layer.voice;
        final a = studio.kitMidiAssign;

        final reverbNames =
            kDtxReverbEffects.map((e) => e.name).toList(growable: false);
        final varNames =
            kDtxVariationEffects.map((e) => e.name).toList(growable: false);
        final choNames =
            kDtxChorusEffects.map((e) => e.name).toList(growable: false);

        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
          children: <Widget>[
            // SECTION A: COMMON PARAMETERS
            SectionCard(
              title: 'Common Parameters',
              subtitle:
                  'Kit Volume, Ambience, Modifiers, MFX, FX1/FX2, Tempo, Snare Buzz, Resonance & Kit Job',
              icon: Icons.tune,
              trailing: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => showKitJobDialog(context, studio: studio),
                icon: const Icon(Icons.build_circle_outlined, size: 15),
                label: const Text('Kit Job', style: TextStyle(fontSize: 11.5)),
              ),
              child: Column(
                children: <Widget>[
                  DtxHorizontalBarControl(
                    label: 'Kit Volume',
                    value: c.volume.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 110,
                    accentColor: accent,
                    onChanged: (x) => studio.updateKitCommon(volume: x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Real Ambience Depth All',
                    value: amb.realAmbienceAll.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 50,
                    accentColor: accent,
                    onChanged: (x) => studio
                        .mutateParam(() => amb.realAmbienceAll = x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Ambience Depth All',
                    value: amb.sendLevel.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 45,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.mutateParam(() => amb.sendLevel = x.round()),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      ParamDropdownRow<String>(
                        label: 'Ambience Type',
                        value: reverbNames.contains(amb.roomType)
                            ? amb.roomType
                            : reverbNames.first,
                        items: reverbNames,
                        width: 185,
                        onChanged: (x) =>
                            studio.mutateParam(() => amb.roomType = x),
                      ),
                      ParamDropdownRow<String>(
                        label: 'MFX Type',
                        value: varNames.contains(mfx.mfxType)
                            ? mfx.mfxType
                            : varNames.first,
                        items: varNames,
                        width: 185,
                        onChanged: (x) =>
                            studio.mutateParam(() => mfx.mfxType = x),
                      ),
                      ParamDropdownRow<String>(
                        label: 'FX1 Type',
                        value: choNames.contains(amb.fx1Type)
                            ? amb.fx1Type
                            : choNames.first,
                        items: choNames,
                        width: 170,
                        onChanged: (x) =>
                            studio.mutateParam(() => amb.fx1Type = x),
                      ),
                      ParamDropdownRow<String>(
                        label: 'FX2 Type',
                        value: varNames.contains(amb.fx2Type)
                            ? amb.fx2Type
                            : varNames.first,
                        items: varNames,
                        width: 170,
                        onChanged: (x) =>
                            studio.mutateParam(() => amb.fx2Type = x),
                      ),
                      ParamDropdownRow<String>(
                        label: 'Knob Curve Type',
                        value: c.knobCurveType,
                        items: const <String>['Normal', 'Soft', 'Hard', 'Linear'],
                        width: 165,
                        onChanged: (x) =>
                            studio.mutateParam(() => c.knobCurveType = x),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  DtxHorizontalBarControl(
                    label: 'Comp Knob (Modifier)',
                    value: c.modifierComp.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 45,
                    accentColor: accent,
                    onChanged: (x) => studio.setKitModifier(compVal: x.round()),
                  ),
                  const Divider(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Acoustic Snare Buzz & Shell Resonance (Kit Common SysEx 0x14 0x00 0x20–0x24)',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  DtxHorizontalBarControl(
                    label: 'Snare Buzz Depth',
                    value: c.snareBuzzDepth.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 36,
                    accentColor: accent,
                    onChanged: (x) => studio.updateSnareBuzzResonance(
                      snareBuzzDepth: x.round(),
                    ),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Snare Buzz Tone',
                    value: c.snareBuzzTone.toDouble(),
                    min: -64,
                    max: 63,
                    defaultValue: 0,
                    valueText:
                        '${c.snareBuzzTone > 0 ? '+' : ''}${c.snareBuzzTone}',
                    accentColor: accent,
                    onChanged: (x) => studio.updateSnareBuzzResonance(
                      snareBuzzTone: x.round(),
                    ),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Snare Buzz Sensitivity',
                    value: c.snareBuzzSens.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 64,
                    accentColor: accent,
                    onChanged: (x) => studio.updateSnareBuzzResonance(
                      snareBuzzSens: x.round(),
                    ),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Shell Resonance Depth',
                    value: c.resonanceDepth.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 32,
                    accentColor: accent,
                    onChanged: (x) => studio.updateSnareBuzzResonance(
                      resonanceDepth: x.round(),
                    ),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Shell Resonance Decay',
                    value: c.resonanceDecay.toDouble(),
                    min: -64,
                    max: 63,
                    defaultValue: 0,
                    valueText:
                        '${c.resonanceDecay > 0 ? '+' : ''}${c.resonanceDecay}',
                    accentColor: accent,
                    onChanged: (x) => studio.updateSnareBuzzResonance(
                      resonanceDecay: x.round(),
                    ),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Ambience Knob (Modifier)',
                    value: c.modifierAmbience.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 50,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.setKitModifier(ambienceVal: x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Effect Knob (Modifier)',
                    value: c.modifierEffect.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 30,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.setKitModifier(effectVal: x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'MFX Depth',
                    value: mfx.mfxDepth.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 64,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.mutateParam(() => mfx.mfxDepth = x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'FX1 Send / FX2 Send',
                    value: amb.fx1SendAll.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 32,
                    valueText: 'FX1:${amb.fx1SendAll} · FX2:${amb.fx2SendAll}',
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.mutateParam(() => amb.fx1SendAll = x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Ambience Time',
                    value: amb.decay.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 64,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.mutateParam(() => amb.decay = x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Ambience EQ Low Gain',
                    value: amb.ambienceEqLowGain.toDouble(),
                    min: -12,
                    max: 12,
                    defaultValue: 0,
                    valueText: '${amb.ambienceEqLowGain} dB',
                    accentColor: accent,
                    onChanged: (x) => studio
                        .mutateParam(() => amb.ambienceEqLowGain = x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Ambience EQ High Gain',
                    value: amb.ambienceEqHighGain.toDouble(),
                    min: -12,
                    max: 12,
                    defaultValue: 0,
                    valueText: '${amb.ambienceEqHighGain} dB',
                    accentColor: accent,
                    onChanged: (x) => studio
                        .mutateParam(() => amb.ambienceEqHighGain = x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'FX1 Send to Ambience',
                    value: amb.fx1SendToAmbience.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 20,
                    accentColor: accent,
                    onChanged: (x) => studio
                        .mutateParam(() => amb.fx1SendToAmbience = x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'FX2 Send to Ambience',
                    value: amb.fx2SendToAmbience.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 15,
                    accentColor: accent,
                    onChanged: (x) => studio
                        .mutateParam(() => amb.fx2SendToAmbience = x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Tempo',
                    value: c.tempo.toDouble(),
                    min: 30,
                    max: 300,
                    defaultValue: 120,
                    valueText: '${c.tempo} BPM',
                    accentColor: accent,
                    onChanged: (x) => studio.updateKitCommon(tempo: x.round()),
                  ),
                  ParamSwitchTile(
                    label: 'Effect Knob Switch',
                    value: c.effectKnobSwitch,
                    onChanged: (x) =>
                        studio.mutateParam(() => c.effectKnobSwitch = x),
                  ),
                ],
              ),
            ),

            // SECTION B: TRIGGER INPUT PARAMETERS
            SectionCard(
              title: 'Trigger Input Parameters · ${studio.selectedZone.id}',
              subtitle:
                  'Tuning, Muffling, Vol/Pan, Compressor, EQ, Transient & Sends',
              icon: Icons.sensors,
              trailing: FilledButton.tonal(
                onPressed: () => showInstSelectionSheet(context, studio: studio),
                child: const Text('Inst Selection'),
              ),
              child: Column(
                children: <Widget>[
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      ParamDropdownRow<String>(
                        label: 'Trigger Input',
                        value: studio.selectedZone.id,
                        items: kAll36PadZones
                            .map((z) => z.id)
                            .toList(growable: false),
                        width: 170,
                        onChanged: (id) =>
                            studio.selectPadZone(findPadZoneById(id)),
                      ),
                      ParamDropdownRow<String>(
                        label: 'Transient Sense',
                        value: padFx.transientSense,
                        items: const <String>['High', 'HighMid', 'LowMid', 'Low'],
                        width: 150,
                        onChanged: (x) =>
                            studio.mutateParam(() => padFx.transientSense = x),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  DtxHorizontalBarControl(
                    label: 'Tuning',
                    value: v.tune,
                    min: -24,
                    max: 24,
                    defaultValue: 0,
                    decimals: 2,
                    valueText: v.tuneLabel,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.updateActiveVoice(v.copyWith(tune: x)),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Muffling',
                    value: studio.activeMuffling.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 0,
                    accentColor: accent,
                    onChanged: (x) => studio.setActiveMuffling(x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Volume',
                    value: v.volume.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 100,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.updateActiveVoice(v.copyWith(volume: x.round())),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Pan',
                    value: v.pan.toDouble(),
                    min: -64,
                    max: 63,
                    defaultValue: 0,
                    valueText: v.panLabel,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.updateActiveVoice(v.copyWith(pan: x.round())),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Comp Threshold / Ratio',
                    value: padFx.compThreshold.toDouble(),
                    min: -48,
                    max: -6,
                    defaultValue: -18,
                    valueText:
                        '${padFx.compThreshold} dB (${padFx.compRatio.toStringAsFixed(1)}:1)',
                    accentColor: accent,
                    onChanged: (x) => studio
                        .mutateParam(() => padFx.compThreshold = x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Comp Output Level',
                    value: padFx.compOutputLevel.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 100,
                    accentColor: accent,
                    onChanged: (x) => studio
                        .mutateParam(() => padFx.compOutputLevel = x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'EQ Low / Mid / High Gain',
                    value: padFx.eqMidGain,
                    min: -12,
                    max: 12,
                    defaultValue: 0,
                    decimals: 1,
                    valueText:
                        'L:${padFx.eqLowGain.round()} M:${padFx.eqMidGain.round()} H:${padFx.eqHighGain.round()} dB',
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.mutateParam(() => padFx.eqMidGain = x),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Transient Attack / Release',
                    value: padFx.transientAttack.toDouble(),
                    min: -64,
                    max: 63,
                    defaultValue: 0,
                    valueText:
                        'Atk:${padFx.transientAttack} · Rel:${padFx.transientRelease}',
                    accentColor: accent,
                    onChanged: (x) => studio
                        .mutateParam(() => padFx.transientAttack = x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Real Ambience Depth',
                    value: studio
                        .realAmbienceForNote(studio.selectedMidiNote)
                        .toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 40,
                    accentColor: accent,
                    onChanged: (x) => studio.setRealAmbienceForNote(
                      studio.selectedMidiNote,
                      x.round(),
                    ),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Ambience Depth (RevSend)',
                    value: v.revSend.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 40,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.updateActiveVoice(v.copyWith(revSend: x.round())),
                  ),
                  DtxHorizontalBarControl(
                    label: 'FX1 Send (ChoSend)',
                    value: v.choSend.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 0,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.updateActiveVoice(v.copyWith(choSend: x.round())),
                  ),
                  DtxHorizontalBarControl(
                    label: 'FX2 Send (VarSend)',
                    value: v.varSend.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 0,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.updateActiveVoice(v.copyWith(varSend: x.round())),
                  ),
                ],
              ),
            ),

            // SECTION C: TRIGGER INPUT SOURCE & VOICE PARAMETERS
            SectionCard(
              title: 'Trigger Input Source & Voice Parameters',
              subtitle:
                  'Layer A/B/C/D, Stack/Alternate, Filter/Q, MIDI Ch/Note, Gate, Mono/Poly & AltGroup',
              icon: Icons.layers_outlined,
              child: Column(
                children: <Widget>[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: const <ButtonSegment<int>>[
                          ButtonSegment<int>(value: 0, label: Text('Layer A')),
                          ButtonSegment<int>(value: 1, label: Text('Layer B')),
                          ButtonSegment<int>(value: 2, label: Text('Layer C')),
                          ButtonSegment<int>(value: 3, label: Text('Layer D')),
                        ],
                        selected: <int>{studio.activeLayerIndex},
                        onSelectionChanged: (s) =>
                            studio.selectVoiceLayer(s.first),
                      ),
                      SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: const <ButtonSegment<int>>[
                          ButtonSegment<int>(value: 0, label: Text('Poly')),
                          ButtonSegment<int>(value: 1, label: Text('Mono')),
                        ],
                        selected: <int>{v.monoPoly},
                        onSelectionChanged: (s) => studio.updateActiveVoice(
                          v.copyWith(monoPoly: s.first),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      ParamDropdownRow<String>(
                        label: 'Voice Layer Switch',
                        value: c.voiceLayerSwitch,
                        items: const <String>['Stack', 'Alternate'],
                        width: 160,
                        onChanged: (x) =>
                            studio.mutateParam(() => c.voiceLayerSwitch = x),
                      ),
                      ParamDropdownRow<String>(
                        label: 'Message Type',
                        value: a.messageType,
                        items: const <String>['Note', 'CC', 'PC'],
                        width: 135,
                        onChanged: (x) =>
                            studio.mutateParam(() => a.messageType = x),
                      ),
                      ParamDropdownRow<String>(
                        label: 'Layer Mix Type',
                        value: c.layerMixType,
                        items: const <String>['Normal', 'CrossFade', 'VelSwitch'],
                        width: 155,
                        onChanged: (x) =>
                            studio.mutateParam(() => c.layerMixType = x),
                      ),
                    ],
                  ),
                  ParamSwitchTile(
                    label: 'Voice Hold Mode',
                    value: c.voiceHoldMode,
                    onChanged: (x) =>
                        studio.mutateParam(() => c.voiceHoldMode = x),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Decay',
                    value: v.decay.toDouble(),
                    min: -64,
                    max: 63,
                    defaultValue: 0,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.updateActiveVoice(v.copyWith(decay: x.round())),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Filter Cutoff',
                    value: v.filter.toDouble(),
                    min: -64,
                    max: 63,
                    defaultValue: 0,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.updateActiveVoice(v.copyWith(filter: x.round())),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Filter Q (Resonance)',
                    value: v.q.toDouble(),
                    min: -64,
                    max: 63,
                    defaultValue: 0,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.updateActiveVoice(v.copyWith(q: x.round())),
                  ),
                  DtxHorizontalBarControl(
                    label: 'MIDI Channel',
                    value: a.midiCh.toDouble(),
                    min: 1,
                    max: 16,
                    defaultValue: 10,
                    valueText: 'Ch ${a.midiCh}',
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.mutateParam(() => a.midiCh = x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'MIDI Note Num',
                    value: a.note.clamp(0, 127).toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 38,
                    valueText: formatDtxMidiAssignNote(a.note),
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.assignMidiNoteToLayer(x.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Gate Time',
                    value: a.gateTime,
                    min: 0.0,
                    max: 9.9,
                    defaultValue: 0.2,
                    decimals: 1,
                    valueText: '${a.gateTime.toStringAsFixed(1)} s',
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.mutateParam(() => a.gateTime = x),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Velocity Limit Low / High',
                    value: layer.minVelocity.toDouble(),
                    min: 1,
                    max: 127,
                    defaultValue: 1,
                    valueText: '${layer.minVelocity} – ${layer.maxVelocity}',
                    accentColor: accent,
                    onChanged: (x) => studio.updateActiveLayer(
                      layer.copyWith(
                        minVelocity: x.round().clamp(1, layer.maxVelocity),
                      ),
                    ),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Alternate Group',
                    value: v.altGroup.toDouble(),
                    min: 0,
                    max: 15,
                    defaultValue: 0,
                    valueText: v.altGroup == 0 ? 'off' : 'Group ${v.altGroup}',
                    accentColor: accent,
                    onChanged: (x) => studio.updateActiveVoicePlayMode(
                      altGroup: x.round(),
                    ),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Velocity Fade (CrossFade)',
                    value: a.velCrossFade.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 0,
                    accentColor: accent,
                    onChanged: (x) =>
                        studio.mutateParam(() => a.velCrossFade = x.round()),
                  ),
                ],
              ),
            ),

            // SECTION D: FULL MIDI -> ASSIGN (Note / CC / PC / Start / Continue / Stop) + 0–127 NOTE BOARD
            MidiAssignPanel(
              studio: studio,
              accentColor: accent,
              embedded: true,
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 2. ADVANCE TRIGGER (Input Mode, Trigger Input, Custom Curve & 14-Pad Crosstalk)
// ---------------------------------------------------------------------------

class AdvanceTriggerPage extends StatelessWidget {
  const AdvanceTriggerPage({super.key, required this.studio});
  final Dtx700StudioController studio;

  @override
  Widget build(BuildContext context) {
    const accent = DtxTouchColors.accentDetails;
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) {
        final t = studio.trigger;
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
          children: <Widget>[
            // Input Mode (separate / paired)
            SectionCard(
              title: 'Input Mode (Separate / Paired)',
              subtitle: 'Tom1/Pad3, Tom2/Pad5, Tom3/Pad7 & Kick/Pad13 jack pairing',
              icon: Icons.call_split,
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  ParamDropdownRow<String>(
                    label: 'Tom1 / Pad3',
                    value: t.inputModeTom1Pad3,
                    items: const <String>['paired', 'separate'],
                    width: 155,
                    onChanged: (v) =>
                        studio.mutateParam(() => t.inputModeTom1Pad3 = v),
                  ),
                  ParamDropdownRow<String>(
                    label: 'Tom2 / Pad5',
                    value: t.inputModeTom2Pad5,
                    items: const <String>['paired', 'separate'],
                    width: 155,
                    onChanged: (v) =>
                        studio.mutateParam(() => t.inputModeTom2Pad5 = v),
                  ),
                  ParamDropdownRow<String>(
                    label: 'Tom3 / Pad7',
                    value: t.inputModeTom3Pad7,
                    items: const <String>['paired', 'separate'],
                    width: 155,
                    onChanged: (v) =>
                        studio.mutateParam(() => t.inputModeTom3Pad7 = v),
                  ),
                  ParamDropdownRow<String>(
                    label: 'Kick / Pad13',
                    value: t.inputModeKickPad13,
                    items: const <String>['separate', 'paired'],
                    width: 155,
                    onChanged: (v) =>
                        studio.mutateParam(() => t.inputModeKickPad13 = v),
                  ),
                ],
              ),
            ),

            // Trigger Input Parameters & Custom Velocity Curve
            SectionCard(
              title: 'Trigger Input Parameters & Custom Velocity Curve',
              subtitle:
                  'Setup (01–20), Pad Type, Gain, Sensitivity, Rim Gain, H/R Balance & X1/Y1/X2/Y2',
              icon: Icons.sensors,
              child: Column(
                children: <Widget>[
                  DropdownButtonFormField<int>(
                    value: t.setupPresetNumber
                        .clamp(1, kDtxTriggerSetupList.length),
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Trigger Setup Preset (01–20 Official)',
                      isDense: true,
                    ),
                    items: <DropdownMenuItem<int>>[
                      for (final e in kDtxTriggerSetupList)
                        DropdownMenuItem<int>(
                          value: e.number,
                          child: Text(
                            '${e.formatted} — ${e.description}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (n) {
                      if (n == null) return;
                      final entry = kDtxTriggerSetupList
                          .firstWhere((e) => e.number == n);
                      studio.mutateParam(() {
                        t.setupPresetNumber = entry.number;
                        t.setupName = entry.name;
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      ParamDropdownRow<String>(
                        label: 'Pad Type',
                        value: kDtxPadTypes.contains(t.padType)
                            ? t.padType
                            : 'XP80',
                        items: kDtxPadTypes,
                        width: 165,
                        onChanged: (v) =>
                            studio.mutateParam(() => t.padType = v),
                      ),
                      ParamDropdownRow<String>(
                        label: 'Velocity Curve',
                        value: kDtxVelocityCurves
                                .contains(t.velCurve.toLowerCase())
                            ? t.velCurve.toLowerCase()
                            : 'normal',
                        items: kDtxVelocityCurves,
                        width: 165,
                        onChanged: (v) =>
                            studio.mutateParam(() => t.velCurve = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  DtxHorizontalBarControl(
                    label: 'Gain',
                    value: t.gain.toDouble(),
                    min: 0,
                    max: 99,
                    defaultValue: 40,
                    accentColor: accent,
                    onChanged: (v) =>
                        studio.mutateParam(() => t.gain = v.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Sensitivity (Head/Bow)',
                    value: t.sensHeadBow.toDouble(),
                    min: 0,
                    max: 99,
                    defaultValue: 50,
                    accentColor: accent,
                    onChanged: (v) =>
                        studio.mutateParam(() => t.sensHeadBow = v.round()),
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
                        studio.mutateParam(() => t.rejectTime = v.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Wait Time',
                    value: t.waitTimeHeadBow.toDouble(),
                    min: 0,
                    max: 32,
                    defaultValue: 4,
                    accentColor: accent,
                    onChanged: (v) =>
                        studio.mutateParam(() => t.waitTimeHeadBow = v.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Rim Gain',
                    value: t.rimGain.toDouble(),
                    min: 0,
                    max: 99,
                    defaultValue: 50,
                    accentColor: accent,
                    onChanged: (v) =>
                        studio.mutateParam(() => t.rimGain = v.round()),
                  ),
                  DtxHorizontalBarControl(
                    label: 'H/R Balance',
                    value: t.hrBalance.toDouble(),
                    min: -32,
                    max: 32,
                    defaultValue: 0,
                    valueText:
                        '${t.hrBalance >= 0 ? '+' : ''}${t.hrBalance}',
                    accentColor: accent,
                    onChanged: (v) =>
                        studio.mutateParam(() => t.hrBalance = v.round()),
                  ),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: DtxHorizontalBarControl(
                          label: 'Curve X1',
                          value: t.curveX1.toDouble(),
                          min: 1,
                          max: 126,
                          defaultValue: 32,
                          accentColor: accent,
                          onChanged: (v) =>
                              studio.mutateParam(() => t.curveX1 = v.round()),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DtxHorizontalBarControl(
                          label: 'Curve Y1',
                          value: t.curveY1.toDouble(),
                          min: 1,
                          max: 127,
                          defaultValue: 42,
                          accentColor: accent,
                          onChanged: (v) =>
                              studio.mutateParam(() => t.curveY1 = v.round()),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: DtxHorizontalBarControl(
                          label: 'Curve X2',
                          value: t.curveX2.toDouble(),
                          min: 2,
                          max: 127,
                          defaultValue: 96,
                          accentColor: accent,
                          onChanged: (v) =>
                              studio.mutateParam(() => t.curveX2 = v.round()),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DtxHorizontalBarControl(
                          label: 'Curve Y2',
                          value: t.curveY2.toDouble(),
                          min: 1,
                          max: 127,
                          defaultValue: 108,
                          accentColor: accent,
                          onChanged: (v) =>
                              studio.mutateParam(() => t.curveY2 = v.round()),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Crosstalk for all 14 pads
            SectionCard(
              title: 'Crosstalk Rejection (14 Pads)',
              subtitle:
                  'Snare, Tom1, Pad3, Tom2, Pad5, Tom3, Pad7, Ride, Crash1, Crash2, HiHat, Kick, Pad13, Pad14',
              icon: Icons.filter_center_focus,
              child: Column(
                children: <Widget>[
                  for (final entry in t.crosstalkLevels.entries)
                    DtxHorizontalBarControl(
                      label: 'Crosstalk · ${entry.key}',
                      value: entry.value.toDouble(),
                      min: 0,
                      max: 99,
                      defaultValue: 12,
                      valueText: '${entry.value}%',
                      accentColor: accent,
                      onChanged: (v) => studio.mutateParam(
                        () => t.crosstalkLevels[entry.key] = v.round(),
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

// ---------------------------------------------------------------------------
// 3. ADVANCE CLICK (Sound Set, Beat, Count Off, Human Voice, Beat Categories)
// ---------------------------------------------------------------------------

class AdvanceClickPage extends StatefulWidget {
  const AdvanceClickPage({super.key, required this.studio});
  final Dtx700StudioController studio;

  @override
  State<AdvanceClickPage> createState() => _AdvanceClickPageState();
}

class _AdvanceClickPageState extends State<AdvanceClickPage> {
  String _selectedBeatCat = 'Accent';

  @override
  Widget build(BuildContext context) {
    const accent = DtxTouchColors.accentDetails;
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final studio = widget.studio;
        final c = studio.click;
        final beatState = c.beatCategories[_selectedBeatCat] ??
            c.beatCategories.values.first;

        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
          children: <Widget>[
            SectionCard(
              title: 'Click · Metronome Control',
              subtitle:
                  'Jalur MIDI Ch 10 (Perkusi) · 6 Sound Set (Standard, Woodblock, Cowbell, Stick, Human Voice, Custom) · Tap Tempo & Beat 1',
              icon: Icons.av_timer,
              trailing: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  FilledButton.tonalIcon(
                    key: const Key('click_tap_tempo_btn'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: studio.tapTempo,
                    icon: const Icon(Icons.touch_app_rounded, size: 16),
                    label: Text(
                      'TAP (${c.tempo})',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: c.running ? Colors.redAccent : accent,
                      foregroundColor: const Color(0xFF0A1014),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: studio.toggleClick,
                    icon: Icon(c.running ? Icons.stop : Icons.play_arrow, size: 18),
                    label: Text(c.running ? 'Stop' : 'Start'),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  // 3 Isolated Click Sound Source Modes
                  const Text(
                    'Click Sound Source (Terisolasi dari Pad Custom)',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: DtxTouchColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final mode in ClickSourceMode.values)
                        ChoiceChip(
                          label: Text(
                            mode.label,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          selected: c.sourceMode == mode,
                          selectedColor: accent.withValues(alpha: 0.24),
                          onSelected: (_) => studio.setClickSourceMode(mode),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Live Beat & Count-Off Visual LED Strip
                  Row(
                    children: <Widget>[
                      if (c.countOffBarsRemaining > 0)
                        Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.amber),
                          ),
                          child: Text(
                            'COUNT-OFF (${c.countOffBarsRemaining})',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.amber,
                            ),
                          ),
                        ),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: List<Widget>.generate(c.beat.clamp(1, 16), (i) {
                            final active = c.running && c.currentBeat == i;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 90),
                              width: 22,
                              height: 22,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: active
                                    ? (i == 0 ? Colors.amber : accent)
                                    : DtxTouchColors.bg,
                                border: Border.all(
                                  color: i == 0
                                      ? Colors.amber.withValues(alpha: 0.7)
                                      : DtxTouchColors.border,
                                ),
                              ),
                              child: Text(
                                '${i + 1}',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: active
                                      ? const Color(0xFF0A1014)
                                      : DtxTouchColors.textSecondary,
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  DtxHorizontalBarControl(
                    label: 'Tempo',
                    value: c.tempo.toDouble(),
                    min: 30,
                    max: 300,
                    defaultValue: 120,
                    valueText: '${c.tempo} BPM',
                    accentColor: accent,
                    onChanged: (v) => studio.setClickTempo(v.round()),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      ParamDropdownRow<String>(
                        label: 'Sound Set',
                        value: const <String>[
                          'Standard',
                          'Woodblock',
                          'Cowbell',
                          'Stick',
                          'Human Voice',
                          'Custom',
                        ].contains(c.soundSet)
                            ? c.soundSet
                            : 'Standard',
                        items: const <String>[
                          'Standard',
                          'Woodblock',
                          'Cowbell',
                          'Stick',
                          'Human Voice',
                          'Custom',
                        ],
                        width: 165,
                        onChanged: (v) {
                          const sets = <String>[
                            'Standard',
                            'Woodblock',
                            'Cowbell',
                            'Stick',
                            'Human Voice',
                            'Custom',
                          ];
                          studio.updateClickParam(
                            () => c.soundSet = v,
                            paramLo: 0x03,
                            data: <int>[sets.indexOf(v).clamp(0, 5)],
                            description: 'Click Sound Set ($v)',
                          );
                        },
                      ),
                      ParamDropdownRow<String>(
                        label: 'Count Off',
                        value: c.countOff,
                        items: const <String>['Off', '1', '2'],
                        width: 125,
                        onChanged: (v) => studio.updateClickParam(
                          () => c.countOff = v,
                          paramLo: 0x05,
                          data: <int>[v == '2' ? 2 : (v == '1' ? 1 : 0)],
                          description: 'Click Count Off ($v)',
                        ),
                      ),
                      ParamDropdownRow<String>(
                        label: 'Human Voice Mode',
                        value: c.humanVoiceMode,
                        items: const <String>['1', '2'],
                        width: 155,
                        onChanged: (v) => studio.updateClickParam(
                          () => c.humanVoiceMode = v,
                          paramLo: 0x07,
                          data: <int>[v == '2' ? 1 : 0],
                          description: 'Click Human Voice Mode ($v)',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  DtxHorizontalBarControl(
                    label: 'Beat (Beats per Bar)',
                    value: c.beat.toDouble(),
                    min: 1,
                    max: 16,
                    defaultValue: 4,
                    valueText: '${c.beat} / 4',
                    accentColor: accent,
                    onChanged: (v) => studio.updateClickParam(
                      () {
                        c.beat = v.round();
                        c.timeSignature = '${c.beat}/4';
                      },
                      paramLo: 0x04,
                      data: <int>[v.round().clamp(1, 16)],
                      description: 'Click Beat (${v.round()}/4)',
                    ),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Human Voice Volume',
                    value: c.humanVoiceVolume.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 90,
                    accentColor: accent,
                    onChanged: (v) => studio.updateClickParam(
                      () => c.humanVoiceVolume = v.round(),
                      paramLo: 0x06,
                      data: <int>[v.round().clamp(0, 127)],
                      description: 'Click Human Voice Vol (${v.round()})',
                    ),
                  ),
                ],
              ),
            ),

            // Beat Category (Accent, Note 4th, Note 8th, Note 16th, Triplet)
            SectionCard(
              title: 'Beat Category · $_selectedBeatCat',
              subtitle:
                  'Independent Volume, Voice Category, Voice Number & Tuning per subdivision (Real-Time)',
              icon: Icons.music_note_outlined,
              trailing: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () =>
                    studio.previewClickBeatCategory(_selectedBeatCat),
                icon: const Icon(Icons.volume_up_outlined, size: 15),
                label: const Text('Test', style: TextStyle(fontSize: 11.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        for (final k in c.beatCategories.keys)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(k),
                              selected: _selectedBeatCat == k,
                              selectedColor: accent.withValues(alpha: 0.22),
                              onSelected: (_) {
                                setState(() => _selectedBeatCat = k);
                                if (k != 'Accent') {
                                  studio.updateClickParam(
                                    () => c.activeSubdivision = k,
                                    description: 'Click Subdivision ($k)',
                                  );
                                }
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  DtxHorizontalBarControl(
                    label: 'Volume',
                    value: beatState.volume.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 100,
                    accentColor: accent,
                    onChanged: (v) => studio.updateClickBeatCategory(
                      _selectedBeatCat,
                      () => beatState.volume = v.round(),
                      paramOffset: 0x00,
                      data: <int>[v.round().clamp(0, 127)],
                      description: 'Click $_selectedBeatCat Vol (${v.round()})',
                    ),
                  ),
                  const SizedBox(height: 6),
                  ParamDropdownRow<int>(
                    label: 'Voice Category',
                    value: beatState.voiceCategory
                        .clamp(0, kVoiceCategories.length - 1),
                    items: List<int>.generate(kVoiceCategories.length, (i) => i),
                    itemLabel: (i) => kVoiceCategories[i],
                    width: 220,
                    onChanged: (v) => studio.updateClickBeatCategory(
                      _selectedBeatCat,
                      () {
                        beatState.voiceCategory = v;
                        final maxN = maxVoiceNumberForCategory(v);
                        if (beatState.voiceNumber > maxN) {
                          beatState.voiceNumber = 1;
                        }
                      },
                      paramOffset: 0x01,
                      data: <int>[v.clamp(0, 14)],
                      description:
                          'Click $_selectedBeatCat Cat (${kVoiceCategories[v]})',
                    ),
                  ),
                  const SizedBox(height: 6),
                  DtxHorizontalBarControl(
                    label: 'Voice Number',
                    value: beatState.voiceNumber
                        .clamp(0, maxVoiceNumberForCategory(beatState.voiceCategory))
                        .toDouble(),
                    min: 0,
                    max: maxVoiceNumberForCategory(beatState.voiceCategory)
                        .toDouble(),
                    defaultValue: 59,
                    valueText: studio.formatVoiceLabel(
                      beatState.voiceCategory,
                      beatState.voiceNumber,
                    ),
                    accentColor: accent,
                    onChanged: (v) => studio.updateClickBeatCategory(
                      _selectedBeatCat,
                      () => beatState.voiceNumber = v.round(),
                      paramOffset: 0x02,
                      data: <int>[v.round().clamp(0, 127)],
                      description: 'Click $_selectedBeatCat Voice #${v.round()}',
                    ),
                  ),
                  DtxHorizontalBarControl(
                    label: 'Tuning',
                    value: beatState.tuning,
                    min: -24,
                    max: 24,
                    defaultValue: 0,
                    decimals: 2,
                    valueText:
                        '${beatState.tuning >= 0 ? '+' : ''}${beatState.tuning.toStringAsFixed(2)}',
                    accentColor: accent,
                    onChanged: (v) {
                      final raw = ((v * 100).round() + 2400).clamp(0, 4800);
                      studio.updateClickBeatCategory(
                        _selectedBeatCat,
                        () => beatState.tuning = v,
                        paramOffset: 0x03,
                        data: <int>[(raw >> 7) & 0x7F, raw & 0x7F],
                        description:
                            'Click $_selectedBeatCat Tune (${v.toStringAsFixed(1)})',
                      );
                    },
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

// ---------------------------------------------------------------------------
// 4. ADVANCE UTILITY (Complete Yamaha DTX700 Utility: General | Pad | Effect SW | MIDI)
// ---------------------------------------------------------------------------

final List<String> _kUtilityPadFuncItems = <String>[
  'off',
  'inc',
  'dec',
  'click',
  'strt/stop',
  for (var cc = 1; cc <= 95; cc++) 'CC${cc.toString().padLeft(2, '0')}',
];

final List<String> _kUtilityDeviceNoItems = <String>[
  for (var n = 1; n <= 16; n++) '$n',
  'all',
  'off',
];

class AdvanceUtilityPage extends StatefulWidget {
  const AdvanceUtilityPage({
    super.key,
    required this.studio,
    this.initialSubTab = 0,
  });

  final Dtx700StudioController studio;
  final int initialSubTab;

  @override
  State<AdvanceUtilityPage> createState() => _AdvanceUtilityPageState();
}

class _AdvanceUtilityPageState extends State<AdvanceUtilityPage> {
  late int _subTab = widget.initialSubTab.clamp(0, 3);

  static const List<String> _subTabs = <String>[
    'General',
    'Pad',
    'Effect SW',
    'MIDI',
  ];

  @override
  Widget build(BuildContext context) {
    const accent = DtxTouchColors.accentDetails;
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final studio = widget.studio;
        final u = studio.utility;

        return Column(
          children: <Widget>[
            // Top 4 Utility Sub-Menus matching Physical Yamaha DTX700:
            //   General | Pad | Effect SW | MIDI
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              decoration: BoxDecoration(
                color: DtxTouchColors.surface,
                border: Border(
                  bottom: BorderSide(
                    color: DtxTouchColors.border.withValues(alpha: 0.6),
                  ),
                ),
              ),
              child: Row(
                children: <Widget>[
                  for (var i = 0; i < _subTabs.length; i++)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: i < 3 ? 6 : 0),
                        child: InkWell(
                          onTap: () => setState(() => _subTab = i),
                          borderRadius: BorderRadius.circular(9),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _subTab == i
                                  ? accent.withValues(alpha: 0.22)
                                  : DtxTouchColors.bg,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: _subTab == i
                                    ? accent
                                    : DtxTouchColors.border
                                        .withValues(alpha: 0.55),
                              ),
                            ),
                            child: Text(
                              _subTabs[i],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: _subTab == i
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: _subTab == i
                                    ? accent
                                    : DtxTouchColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                children: <Widget>[
                  switch (_subTab) {
                    0 => _buildGeneralTab(studio, u, accent),
                    1 => _buildPadTab(studio, u, accent),
                    2 => _buildEffectSwTab(studio, u, accent),
                    _ => _buildMidiTab(studio, u, accent),
                  },
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // -------------------------------------------------------------------------
  // a. Utility -> General
  // -------------------------------------------------------------------------
  Widget _buildGeneralTab(
    Dtx700StudioController studio,
    UtilityMenuState u,
    Color accent,
  ) {
    const auxOutItems = <String>['Phones', 'L&R', 'All'];
    const autoPowerItems = <String>['off', '5', '10', '15', '30', '60', '120'];
    const lcdModeItems = <String>['Normal', 'Large', 'Contrast'];
    final safeAux = auxOutItems.contains(u.auxOutSel) ? u.auxOutSel : 'Phones';
    final safeAutoPwr =
        autoPowerItems.contains(u.autoPowerOff) ? u.autoPowerOff : '30';
    final safeLcd = lcdModeItems.contains(u.lcdMode) ? u.lcdMode : 'Normal';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionCard(
          title: 'Utility · General (Yamaha DTX700 System)',
          subtitle:
              'Master Volume (F0 7F 7F 04 01 00 mm F7), Master Tune, Pan Depth, Aux Out Sel, Play Count, Auto Power Off & LCD Mode',
          icon: Icons.tune_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              DtxHorizontalBarControl(
                label: 'Master Volume',
                value: u.masterVolume.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 115,
                accentColor: accent,
                onChanged: (v) {
                  final iv = v.round().clamp(0, 127);
                  studio.mutateParam(
                    () => u.masterVolume = iv,
                    addrHi: 0x00,
                    addrMid: 0x00,
                    addrLo: 0x00,
                    data: <int>[iv],
                    description: 'Master Volume ($iv)',
                  );
                  studio.midi.sendMasterVolume(iv);
                },
              ),
              DtxHorizontalBarControl(
                label: 'Master Tune',
                value: u.masterTuneCents,
                min: -102.4,
                max: 102.3,
                defaultValue: 0.0,
                decimals: 1,
                valueText:
                    '${u.masterTuneCents >= 0 ? '+' : ''}${u.masterTuneCents.toStringAsFixed(1)} cent',
                accentColor: accent,
                onChanged: (v) {
                  final raw = ((v * 10).round() + 1024).clamp(0, 2047);
                  studio.mutateParam(
                    () {
                      u.masterTuneCents = (v * 10).round() / 10.0;
                      u.masterTune = 440.0 + (u.masterTuneCents * 0.25);
                    },
                    addrHi: 0x00,
                    addrMid: 0x00,
                    addrLo: 0x01,
                    data: <int>[(raw >> 7) & 0x7F, raw & 0x7F],
                    description: 'Master Tune (${u.masterTuneCents} cent)',
                  );
                },
              ),
              DtxHorizontalBarControl(
                label: 'Pan Depth',
                value: u.panDepth.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 100,
                accentColor: accent,
                onChanged: (v) => studio.mutateParam(
                  () => u.panDepth = v.round(),
                  addrHi: 0x00,
                  addrMid: 0x00,
                  addrLo: 0x03,
                  data: <int>[v.round().clamp(0, 127)],
                  description: 'Pan Depth (${v.round()})',
                ),
              ),
              DtxHorizontalBarControl(
                label: 'Play Count',
                value: u.playCount.toDouble(),
                min: 0,
                max: 99,
                defaultValue: 0,
                valueText: u.playCount == 0 ? 'off' : '${u.playCount}',
                accentColor: accent,
                onChanged: (v) => studio.mutateParam(
                  () => u.playCount = v.round(),
                  addrHi: 0x00,
                  addrMid: 0x00,
                  addrLo: 0x05,
                  data: <int>[v.round().clamp(0, 99)],
                  description:
                      'Play Count (${v.round() == 0 ? 'off' : v.round()})',
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  ParamDropdownRow<String>(
                    label: 'Aux Out Sel',
                    value: safeAux,
                    items: auxOutItems,
                    width: 145,
                    onChanged: (v) => studio.mutateParam(
                      () => u.auxOutSel = v,
                      addrHi: 0x00,
                      addrMid: 0x00,
                      addrLo: 0x04,
                      data: <int>[auxOutItems.indexOf(v).clamp(0, 2)],
                      description: 'Aux Out Sel ($v)',
                    ),
                  ),
                  ParamDropdownRow<String>(
                    label: 'Auto Power Off',
                    value: safeAutoPwr,
                    items: autoPowerItems,
                    itemLabel: (s) => s == 'off' ? 'off' : '$s min',
                    width: 155,
                    onChanged: (v) => studio.mutateParam(
                      () => u.autoPowerOff = v,
                      addrHi: 0x00,
                      addrMid: 0x00,
                      addrLo: 0x06,
                      data: <int>[autoPowerItems.indexOf(v).clamp(0, 6)],
                      description: 'Auto Power Off ($v)',
                    ),
                  ),
                  ParamDropdownRow<String>(
                    label: 'LCD Mode',
                    value: safeLcd,
                    items: lcdModeItems,
                    width: 145,
                    onChanged: (v) => studio.mutateParam(
                      () => u.lcdMode = v,
                      addrHi: 0x00,
                      addrMid: 0x00,
                      addrLo: 0x07,
                      data: <int>[lcdModeItems.indexOf(v).clamp(0, 2)],
                      description: 'LCD Mode ($v)',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              DtxHorizontalBarControl(
                label: 'LCD Contrast (1–16)',
                value: u.lcdContrast.clamp(1, 16).toDouble(),
                min: 1,
                max: 16,
                defaultValue: 8,
                accentColor: accent,
                onChanged: (v) => studio.mutateParam(
                  () => u.lcdContrast = v.round(),
                  addrHi: 0x00,
                  addrMid: 0x00,
                  addrLo: 0x08,
                  data: <int>[v.round().clamp(1, 16)],
                  description: 'LCD Contrast (${v.round()})',
                ),
              ),
            ],
          ),
        ),

        // Auto-Connect MIDI & Auto-Sync Settings (DTXTools_700.exe workflow)
        SectionCard(
          title: 'Auto-Connect MIDI & Auto-Sync',
          subtitle:
              'Hot-plug USB MIDI/OTG, Auto-Receive Kit on Connect & Real-Time Parameter Sync',
          icon: Icons.sync_lock_rounded,
          child: Column(
            children: <Widget>[
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Auto-Connect Last MIDI Device',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Otomatis menyambungkan ke port YAMAHA DTX700 saat aplikasi dibuka / kabel USB dicolokkan (hot-plug)',
                  style: TextStyle(fontSize: 11),
                ),
                value: studio.autoConnectLastMidiDevice,
                onChanged: studio.setAutoConnectLastMidiDevice,
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Auto-Receive Kit on Connect',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Otomatis menarik data Kit & Layer A–D dari modul saat terhubung atau pindah Preset/User Kit',
                  style: TextStyle(fontSize: 11),
                ),
                value: studio.autoReceiveKitOnConnect,
                onChanged: studio.setAutoReceiveKitOnConnect,
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Auto-Sync Parameter Changes',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  AppI18n.t(
                    studio.utility.language,
                    id: 'Kirim perubahan Tuning, Voice, Layer A–D & EQ ke modul DTX700 secara real-time tanpa jeda',
                    en: 'Send Tuning, Voice, Layer A–D & EQ parameter changes to DTX700 module in real time',
                  ),
                  style: const TextStyle(fontSize: 11),
                ),
                value: studio.autoSyncParameterChanges,
                onChanged: studio.setAutoSyncParameterChanges,
              ),
            ],
          ),
        ),

        // Language Switcher (English | Bahasa Indonesia)
        SectionCard(
          title: AppI18n.t(
            studio.utility.language,
            id: 'Bahasa Aplikasi (Language)',
            en: 'App Language (English / Bahasa Indonesia)',
          ),
          subtitle: AppI18n.t(
            studio.utility.language,
            id: 'Pilih bahasa antarmuka tanpa mengubah istilah baku modul Yamaha DTX700',
            en: 'Switch UI language while keeping official Yamaha DTX700 hardware terms intact',
          ),
          icon: Icons.language_rounded,
          child: SegmentedButton<String>(
            key: const Key('utility_language_selector'),
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
            ),
            segments: const <ButtonSegment<String>>[
              ButtonSegment<String>(
                value: 'English',
                label: Text('English', style: TextStyle(fontSize: 12)),
                icon: Icon(Icons.translate_rounded, size: 15),
              ),
              ButtonSegment<String>(
                value: 'Indonesia',
                label: Text('Bahasa Indonesia', style: TextStyle(fontSize: 12)),
                icon: Icon(Icons.flag_outlined, size: 15),
              ),
            ],
            selected: <String>{
              AppI18n.isEnglish(studio.utility.language)
                  ? 'English'
                  : 'Indonesia',
            },
            onSelectionChanged: (sel) => studio.setAppLanguage(sel.first),
          ),
        ),

        // UI Layout Mode (Auto / Compact Phone / Studio Wide Tablet & Desktop)
        SectionCard(
          title: AppI18n.t(
            studio.utility.language,
            id: 'UI Layout Mode (Ponsel / Tablet / Desktop)',
            en: 'UI Layout Mode (Phone / Tablet / Desktop)',
          ),
          subtitle: AppI18n.t(
            studio.utility.language,
            id: 'Pilih tampilan otomatis, Compact (grid 3 baris mixer, header gabungan, hold-to-drag EQ), atau Studio Wide (tablet 10–13" & desktop) — tersimpan permanen & aktif seketika',
            en: 'Choose Auto, Compact (3-row mixer grid, merged headers, hold-to-drag EQ), or Studio Wide (10–13" tablet & desktop) — saved permanently & applied immediately',
          ),
          icon: Icons.devices_other_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<UiLayoutMode>(
                  key: const Key('utility_ui_layout_mode_selector'),
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                  segments: <ButtonSegment<UiLayoutMode>>[
                    ButtonSegment<UiLayoutMode>(
                      value: UiLayoutMode.auto,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 14),
                      label: Text(
                        AppI18n.t(
                          studio.utility.language,
                          id: 'Auto (Rekomendasi)',
                          en: 'Auto (Recommended)',
                        ),
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                    ButtonSegment<UiLayoutMode>(
                      value: UiLayoutMode.compact,
                      icon: const Icon(Icons.smartphone_rounded, size: 14),
                      label: Text(
                        AppI18n.t(
                          studio.utility.language,
                          id: 'Compact (Phone / Small Tablet)',
                          en: 'Compact (Phone / Small Tablet)',
                        ),
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                    ButtonSegment<UiLayoutMode>(
                      value: UiLayoutMode.studioWide,
                      icon: const Icon(Icons.tablet_mac_rounded, size: 14),
                      label: Text(
                        AppI18n.t(
                          studio.utility.language,
                          id: 'Studio Wide (Desktop / Large Tablet)',
                          en: 'Studio Wide (Desktop / Large Tablet)',
                        ),
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ],
                  selected: <UiLayoutMode>{studio.uiLayoutMode},
                  onSelectionChanged: (sel) =>
                      studio.setUiLayoutMode(sel.first),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                switch (studio.uiLayoutMode) {
                  UiLayoutMode.auto => AppI18n.t(
                      studio.utility.language,
                      id: 'Mode Aktif: Auto — otomatis Compact di ponsel/tablet kecil dan Studio Wide di tablet besar (10–13") / desktop.',
                      en: 'Active Mode: Auto — automatically uses Compact on phones/small tablets and Studio Wide on large tablets (10–13") / desktop.',
                    ),
                  UiLayoutMode.compact => AppI18n.t(
                      studio.utility.language,
                      id: 'Mode Aktif: Compact — memaksa tata letak ultra-padat (grid 3 baris mixer, header gabungan, hold-to-drag EQ).',
                      en: 'Active Mode: Compact — forces ultra-compact layout (3-row mixer grid, merged headers, hold-to-drag EQ).',
                    ),
                  UiLayoutMode.studioWide => AppI18n.t(
                      studio.utility.language,
                      id: 'Mode Aktif: Studio Wide — tata letak studio lapang untuk tablet besar (10–13") & monitor desktop.',
                      en: 'Active Mode: Studio Wide — spacious studio layout for large tablets (10–13") & desktop monitors.',
                    ),
                },
                style: const TextStyle(
                  fontSize: 10.5,
                  color: DtxTouchColors.textSecondary,
                ),
              ),
            ],
          ),
        ),

        // Global UI Zoom Scale (70% – 150%)
        SectionCard(
          title: AppI18n.t(
            studio.utility.language,
            id: 'Tampilan & Skala Zoom UI (${studio.uiZoomPercent}%)',
            en: 'Display & UI Zoom Scale (${studio.uiZoomPercent}%)',
          ),
          subtitle: AppI18n.t(
            studio.utility.language,
            id: 'Perbesar/perkecil tulisan, kenop, fader, dan tombol (70%–150% · Shortcut: Ctrl+= / Ctrl+- / Ctrl+0)',
            en: 'Scale text, knobs, faders, and buttons (70%–150% · Shortcuts: Ctrl+= / Ctrl+- / Ctrl+0)',
          ),
          icon: Icons.zoom_in_rounded,
          trailing: Wrap(
            spacing: 4,
            children: <Widget>[
              OutlinedButton(
                key: const Key('utility_zoom_out_button'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: studio.zoomOut,
                child: const Text('A-', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                key: const Key('utility_zoom_reset_button'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: studio.resetUiZoom,
                child: Text(
                  '${studio.uiZoomPercent}%',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              OutlinedButton(
                key: const Key('utility_zoom_in_button'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: studio.zoomIn,
                child: const Text('A+', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Slider(
                key: const Key('utility_zoom_slider'),
                value: studio.uiZoom.clamp(0.70, 1.50),
                min: 0.70,
                max: 1.50,
                divisions: 16,
                activeColor: accent,
                label: '${studio.uiZoomPercent}%',
                onChanged: studio.setUiZoom,
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: <Widget>[
                  for (final pct in const <int>[70, 85, 100, 115, 130, 150])
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text('$pct%', style: const TextStyle(fontSize: 11)),
                      selected: studio.uiZoomPercent == pct,
                      onSelected: (_) => studio.setUiZoom(pct / 100.0),
                    ),
                ],
              ),
            ],
          ),
        ),

        // Hold-to-Adjust Touch Protection (Fader & Rotary Knob & Android EQ Nodes)
        SectionCard(
          title: AppI18n.t(
            studio.utility.language,
            id: 'Fader / Knob / EQ Hold Delay (${studio.faderHoldDelayMs == 0 ? 'Instan' : '${(studio.faderHoldDelayMs / 1000.0).toStringAsFixed(2)} dtk'})',
            en: 'Fader / Knob / EQ Hold Delay (${studio.faderHoldDelayMs == 0 ? 'Instant' : '${(studio.faderHoldDelayMs / 1000.0).toStringAsFixed(2)} s'})',
          ),
          subtitle: AppI18n.t(
            studio.utility.language,
            id: 'Tahan sentuh/klik sebelum menggeser Fader, Knob & node EQ Android agar tidak tergeser saat scroll (0 ms = Instan s/d 1.0 dtk)',
            en: 'Touch & hold before dragging Faders, Knobs & Android EQ nodes to prevent accidental edits while scrolling (0 ms = Instant up to 1.0 s)',
          ),
          icon: Icons.touch_app_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Slider(
                key: const Key('utility_fader_hold_delay_slider'),
                value: studio.faderHoldDelayMs.toDouble().clamp(0, 1000),
                min: 0,
                max: 1000,
                divisions: 20,
                activeColor: accent,
                label: studio.faderHoldDelayMs == 0
                    ? AppI18n.t(
                        studio.utility.language,
                        id: '0 ms (Instan)',
                        en: '0 ms (Instant)',
                      )
                    : '${studio.faderHoldDelayMs} ms',
                onChanged: (v) => studio.setFaderHoldDelayMs(v.round()),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: <Widget>[
                  for (final ms in const <int>[0, 150, 250, 500, 750, 1000])
                    ChoiceChip(
                      key: Key('utility_hold_delay_chip_$ms'),
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        ms == 0
                            ? AppI18n.t(
                                studio.utility.language,
                                id: '0 ms (Instan)',
                                en: '0 ms (Instant)',
                              )
                            : ms == 1000
                                ? '1.0 s'
                                : '$ms ms',
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected: studio.faderHoldDelayMs == ms,
                      onSelected: (_) => studio.setFaderHoldDelayMs(ms),
                    ),
                ],
              ),
            ],
          ),
        ),

        // Output Level per Group
        SectionCard(
          title: 'Output Level (Per Instrument Group)',
          subtitle: 'Kick, Snare, Tom, HiHat, Crash, Ride & Misc',
          icon: Icons.volume_up_outlined,
          child: Column(
            children: <Widget>[
              for (final e in u.groupOutputLevels.entries)
                DtxHorizontalBarControl(
                  label: '${e.key} Output Level',
                  value: e.value.toDouble(),
                  min: 0,
                  max: 127,
                  defaultValue: 100,
                  accentColor: accent,
                  onChanged: (v) => studio.mutateParam(
                    () => u.groupOutputLevels[e.key] = v.round(),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // b. Utility -> Pad
  // -------------------------------------------------------------------------
  Widget _buildPadTab(
    Dtx700StudioController studio,
    UtilityMenuState u,
    Color accent,
  ) {
    final safePadFunc =
        _kUtilityPadFuncItems.contains(u.padFunc) ? u.padFunc : 'off';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionCard(
          title: 'Utility · Pad (Yamaha DTX700 System)',
          subtitle:
              'Pad Func (off/inc/dec/click/strt/stop/CC01–CC95), CC Ch, CC Val, Foot Close Pos, Foot Splash Sens, HH-Kick Vel Sens & Cymbal Choke Rate',
          icon: Icons.album_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  ParamDropdownRow<String>(
                    label: 'Pad Func',
                    value: safePadFunc,
                    items: _kUtilityPadFuncItems,
                    width: 175,
                    onChanged: (v) => studio.mutateParam(
                      () => u.padFunc = v,
                      addrHi: 0x00,
                      addrMid: 0x01,
                      addrLo: 0x00,
                      data: <int>[_kUtilityPadFuncItems.indexOf(v).clamp(0, 127)],
                      description: 'Pad Func ($v)',
                    ),
                  ),
                  ParamDropdownRow<int>(
                    label: 'CC Ch (1–16)',
                    value: u.padFuncCcCh.clamp(1, 16),
                    items: List<int>.generate(16, (i) => i + 1),
                    itemLabel: (ch) => 'Ch $ch',
                    width: 135,
                    onChanged: (v) => studio.mutateParam(
                      () => u.padFuncCcCh = v,
                      addrHi: 0x00,
                      addrMid: 0x01,
                      addrLo: 0x01,
                      data: <int>[(v - 1).clamp(0, 15)],
                      description: 'Pad Func CC Ch ($v)',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              DtxHorizontalBarControl(
                label: 'CC Val (0–127)',
                value: u.padFuncCcVal.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 64,
                accentColor: accent,
                onChanged: (v) => studio.mutateParam(
                  () => u.padFuncCcVal = v.round(),
                  addrHi: 0x00,
                  addrMid: 0x01,
                  addrLo: 0x02,
                  data: <int>[v.round().clamp(0, 127)],
                  description: 'Pad Func CC Val (${v.round()})',
                ),
              ),
              DtxHorizontalBarControl(
                label: 'Foot Close Pos (-32 .. +32)',
                value: u.footClosePos.toDouble(),
                min: -32,
                max: 32,
                defaultValue: 0,
                valueText:
                    '${u.footClosePos >= 0 ? '+' : ''}${u.footClosePos}',
                accentColor: accent,
                onChanged: (v) => studio.mutateParam(
                  () => u.footClosePos = v.round(),
                  addrHi: 0x00,
                  addrMid: 0x01,
                  addrLo: 0x03,
                  data: <int>[(v.round() + 64).clamp(32, 96)],
                  description: 'Foot Close Pos (${v.round()})',
                ),
              ),
              DtxHorizontalBarControl(
                label: 'Foot Splash Sens (off, 1–127)',
                value: u.footSplashSens.clamp(0, 127).toDouble(),
                min: 0,
                max: 127,
                defaultValue: 0,
                valueText: u.footSplashSens <= 0 ? 'off' : '${u.footSplashSens}',
                accentColor: accent,
                onChanged: (v) => studio.mutateParam(
                  () => u.footSplashSens = v.round(),
                  addrHi: 0x00,
                  addrMid: 0x01,
                  addrLo: 0x04,
                  data: <int>[v.round().clamp(0, 127)],
                  description:
                      'Foot Splash Sens (${v.round() == 0 ? 'off' : v.round()})',
                ),
              ),
              DtxHorizontalBarControl(
                label: 'HH-Kick Vel Sens (1–127)',
                value: u.hhKickVelSens.clamp(1, 127).toDouble(),
                min: 1,
                max: 127,
                defaultValue: 64,
                accentColor: accent,
                onChanged: (v) => studio.mutateParam(
                  () => u.hhKickVelSens = v.round(),
                  addrHi: 0x00,
                  addrMid: 0x01,
                  addrLo: 0x05,
                  data: <int>[v.round().clamp(1, 127)],
                  description: 'HH-Kick Vel Sens (${v.round()})',
                ),
              ),
              DtxHorizontalBarControl(
                label: 'Cymbal Choke Rate (1–127)',
                value: u.cymbalChokeRate.clamp(1, 127).toDouble(),
                min: 1,
                max: 127,
                defaultValue: 64,
                accentColor: accent,
                onChanged: (v) => studio.mutateParam(
                  () => u.cymbalChokeRate = v.round(),
                  addrHi: 0x00,
                  addrMid: 0x01,
                  addrLo: 0x06,
                  data: <int>[v.round().clamp(1, 127)],
                  description: 'Cymbal Choke Rate (${v.round()})',
                ),
              ),
            ],
          ),
        ),

        // Hi-Hat Controller & Calibration Monitor (CC#4)
        HiHatCalibrationMonitor(studio: studio, accentColor: accent),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // c. Utility -> Effect SW (Global Effect Bypass Switches: Enable / Disable)
  // -------------------------------------------------------------------------
  Widget _buildEffectSwTab(
    Dtx700StudioController studio,
    UtilityMenuState u,
    Color accent,
  ) {
    Widget buildSwitchRow({
      required String label,
      required String subtitle,
      required bool enabled,
      required int addrLo,
      required ValueChanged<bool> onApply,
    }) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      color: DtxTouchColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              segments: const <ButtonSegment<bool>>[
                ButtonSegment<bool>(
                  value: true,
                  label: Text('Enable', style: TextStyle(fontSize: 11.5)),
                ),
                ButtonSegment<bool>(
                  value: false,
                  label: Text('Disable', style: TextStyle(fontSize: 11.5)),
                ),
              ],
              selected: <bool>{enabled},
              onSelectionChanged: (s) {
                final next = s.first;
                studio.mutateParam(
                  () => onApply(next),
                  addrHi: 0x00,
                  addrMid: 0x04,
                  addrLo: addrLo,
                  data: <int>[next ? 1 : 0],
                  description: 'Effect SW $label (${next ? 'Enable' : 'Disable'})',
                );
              },
            ),
          ],
        ),
      );
    }

    return SectionCard(
      title: 'Utility · Effect SW (Global Effect Bypass Switches)',
      subtitle:
          'Enable / Disable global Yamaha DTX700 DSP blocks via System SysEx (0x00 0x04)',
      icon: Icons.power_settings_new_rounded,
      child: Column(
        children: <Widget>[
          buildSwitchRow(
            label: 'Variation',
            subtitle: 'Global Variation / Insertion DSP effect block',
            enabled: u.variationOn,
            addrLo: 0x00,
            onApply: (v) => u.variationOn = v,
          ),
          const Divider(height: 10),
          buildSwitchRow(
            label: 'Chorus',
            subtitle: 'Global Chorus / Flanger DSP effect block',
            enabled: u.chorusOn,
            addrLo: 0x01,
            onApply: (v) => u.chorusOn = v,
          ),
          const Divider(height: 10),
          buildSwitchRow(
            label: 'Reverb',
            subtitle: 'Global Reverb DSP effect block',
            enabled: u.reverbOn,
            addrLo: 0x02,
            onApply: (v) => u.reverbOn = v,
          ),
          const Divider(height: 10),
          buildSwitchRow(
            label: 'Snare Buzz',
            subtitle: 'Acoustic snare wire sympathetic buzz simulation',
            enabled: u.snareBuzzOn,
            addrLo: 0x03,
            onApply: (v) => u.snareBuzzOn = v,
          ),
          const Divider(height: 10),
          buildSwitchRow(
            label: 'Resonance',
            subtitle: 'Kit tom / shell acoustic resonance simulation',
            enabled: u.resonanceOn,
            addrLo: 0x04,
            onApply: (v) => u.resonanceOn = v,
          ),
          const Divider(height: 10),
          buildSwitchRow(
            label: 'Master EQ',
            subtitle: 'Global 5-Band Master Parametric EQ Switch',
            enabled: u.masterEqOn,
            addrLo: 0x05,
            onApply: (v) => studio.setMasterEqEnabled(v),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // d. Utility -> MIDI (All 13 Official DTX700 Utility/MIDI Parameters)
  // -------------------------------------------------------------------------
  Widget _buildMidiTab(
    Dtx700StudioController studio,
    UtilityMenuState u,
    Color accent,
  ) {
    const midiInOutItems = <String>['USB', 'MIDI'];
    const thruPortItems = <String>['off', 'MIDI', 'USB'];
    const midiSyncItems = <String>['int', 'ext', 'auto'];
    const seqCtrlItems = <String>['off', 'in', 'out', 'in/out'];

    final safeInOut =
        midiInOutItems.contains(u.midiInOut) ? u.midiInOut : 'USB';
    final safeThru = thruPortItems.contains(u.thruPort) ? u.thruPort : 'off';
    final safeSync = midiSyncItems.contains(u.midiSync) ? u.midiSync : 'int';
    final safeSeqCtrl =
        seqCtrlItems.contains(u.seqCtrlMode) ? u.seqCtrlMode : 'in/out';
    final safeDev = _kUtilityDeviceNoItems.contains(u.deviceNoMode)
        ? u.deviceNoMode
        : '${u.deviceNo.clamp(1, 16)}';

    return SectionCard(
      title: 'Utility · MIDI (Yamaha DTX700 System · 0x00 0x05)',
      subtitle:
          'MIDI IN/OUT, Thru Port, Local Ctrl, MIDI Sync, Clock Out, Seq Ctrl, Merge, Rcv 10ch, Rcv PC, Rcv PC 10ch, Poly After, Send HH & Device No.',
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
                value: safeInOut,
                items: midiInOutItems,
                width: 140,
                onChanged: (v) => studio.mutateParam(
                  () => u.midiInOut = v,
                  addrHi: 0x00,
                  addrMid: 0x05,
                  addrLo: 0x00,
                  data: <int>[midiInOutItems.indexOf(v).clamp(0, 1)],
                  description: 'MIDI IN/OUT ($v)',
                ),
              ),
              ParamDropdownRow<String>(
                label: 'Thru Port',
                value: safeThru,
                items: thruPortItems,
                width: 140,
                onChanged: (v) => studio.mutateParam(
                  () => u.thruPort = v,
                  addrHi: 0x00,
                  addrMid: 0x05,
                  addrLo: 0x01,
                  data: <int>[thruPortItems.indexOf(v).clamp(0, 2)],
                  description: 'Thru Port ($v)',
                ),
              ),
              ParamDropdownRow<String>(
                label: 'MIDI Sync',
                value: safeSync,
                items: midiSyncItems,
                width: 140,
                onChanged: (v) => studio.mutateParam(
                  () => u.midiSync = v,
                  addrHi: 0x00,
                  addrMid: 0x05,
                  addrLo: 0x03,
                  data: <int>[midiSyncItems.indexOf(v).clamp(0, 2)],
                  description: 'MIDI Sync ($v)',
                ),
              ),
              ParamDropdownRow<String>(
                label: 'Seq Ctrl',
                value: safeSeqCtrl,
                items: seqCtrlItems,
                width: 140,
                onChanged: (v) => studio.mutateParam(
                  () {
                    u.seqCtrlMode = v;
                    u.seqCtrl = v != 'off';
                  },
                  addrHi: 0x00,
                  addrMid: 0x05,
                  addrLo: 0x05,
                  data: <int>[seqCtrlItems.indexOf(v).clamp(0, 3)],
                  description: 'Seq Ctrl ($v)',
                ),
              ),
              ParamDropdownRow<String>(
                label: 'Device No.',
                value: safeDev,
                items: _kUtilityDeviceNoItems,
                width: 140,
                onChanged: (v) {
                  final idx = _kUtilityDeviceNoItems.indexOf(v);
                  studio.mutateParam(
                    () {
                      u.deviceNoMode = v;
                      final parsed = int.tryParse(v);
                      if (parsed != null) {
                        u.deviceNo = parsed.clamp(1, 16);
                      }
                    },
                    addrHi: 0x00,
                    addrMid: 0x05,
                    addrLo: 0x0C,
                    data: <int>[idx.clamp(0, 17)],
                    description: 'Device No. ($v)',
                  );
                  final parsed = int.tryParse(v);
                  if (parsed != null) {
                    studio.midi.setDeviceId(parsed - 1);
                  } else if (v == 'all') {
                    studio.midi.setDeviceId(0);
                  }
                },
              ),
            ],
          ),
          const Divider(height: 18),
          CompactParamGrid(
            minColumnWidth: 180,
            children: <Widget>[
              ParamSwitchTile(
                label: 'Local Ctrl',
                value: u.localCtrl,
                onChanged: (v) => studio.mutateParam(
                  () => u.localCtrl = v,
                  addrHi: 0x00,
                  addrMid: 0x05,
                  addrLo: 0x02,
                  data: <int>[v ? 1 : 0],
                  description: 'Local Ctrl (${v ? 'on' : 'off'})',
                ),
              ),
              ParamSwitchTile(
                label: 'Clock Out',
                value: u.clockOut,
                onChanged: (v) => studio.mutateParam(
                  () => u.clockOut = v,
                  addrHi: 0x00,
                  addrMid: 0x05,
                  addrLo: 0x04,
                  data: <int>[v ? 1 : 0],
                  description: 'Clock Out (${v ? 'on' : 'off'})',
                ),
              ),
              ParamSwitchTile(
                label: 'Merge',
                value: u.merge,
                onChanged: (v) => studio.mutateParam(
                  () => u.merge = v,
                  addrHi: 0x00,
                  addrMid: 0x05,
                  addrLo: 0x06,
                  data: <int>[v ? 1 : 0],
                  description: 'Merge (${v ? 'on' : 'off'})',
                ),
              ),
              ParamSwitchTile(
                label: 'Rcv 10ch',
                value: u.rcv10ch,
                onChanged: (v) => studio.mutateParam(
                  () => u.rcv10ch = v,
                  addrHi: 0x00,
                  addrMid: 0x05,
                  addrLo: 0x07,
                  data: <int>[v ? 1 : 0],
                  description: 'Rcv 10ch (${v ? 'on' : 'off'})',
                ),
              ),
              ParamSwitchTile(
                label: 'Rcv PC',
                value: u.rcvPc,
                onChanged: (v) => studio.mutateParam(
                  () => u.rcvPc = v,
                  addrHi: 0x00,
                  addrMid: 0x05,
                  addrLo: 0x08,
                  data: <int>[v ? 1 : 0],
                  description: 'Rcv PC (${v ? 'on' : 'off'})',
                ),
              ),
              ParamSwitchTile(
                label: 'Rcv PC 10ch',
                value: u.rcvPc10ch,
                onChanged: (v) => studio.mutateParam(
                  () => u.rcvPc10ch = v,
                  addrHi: 0x00,
                  addrMid: 0x05,
                  addrLo: 0x09,
                  data: <int>[v ? 1 : 0],
                  description: 'Rcv PC 10ch (${v ? 'on' : 'off'})',
                ),
              ),
              ParamSwitchTile(
                label: 'Poly After',
                value: u.polyAfter,
                onChanged: (v) => studio.mutateParam(
                  () => u.polyAfter = v,
                  addrHi: 0x00,
                  addrMid: 0x05,
                  addrLo: 0x0A,
                  data: <int>[v ? 1 : 0],
                  description: 'Poly After (${v ? 'on' : 'off'})',
                ),
              ),
              ParamSwitchTile(
                label: 'Send HH',
                value: u.sendHh,
                onChanged: (v) => studio.mutateParam(
                  () => u.sendHh = v,
                  addrHi: 0x00,
                  addrMid: 0x05,
                  addrLo: 0x0B,
                  data: <int>[v ? 1 : 0],
                  description: 'Send HH (${v ? 'on' : 'off'})',
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          Text(
            'MIDI Filter (RX / TX) & Note Map Presets (SysEx 0x00 0x05 0x20 / 0x22)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              for (final preset in Dtx700StudioController.kMidiNoteMapPresets.keys)
                ChoiceChip(
                  key: Key('midi_notemap_${preset.replaceAll(' ', '_')}'),
                  visualDensity: VisualDensity.compact,
                  selected: u.midiNoteMapPreset == preset,
                  selectedColor: accent.withValues(alpha: 0.25),
                  label: Text(preset, style: const TextStyle(fontSize: 11)),
                  onSelected: (_) => studio.applyMidiNoteMapPreset(preset),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              FilterChip(
                visualDensity: VisualDensity.compact,
                selected: u.rxNotes,
                label: const Text('RX Note', style: TextStyle(fontSize: 11)),
                onSelected: (v) => studio.updateMidiFilter(rxNotes: v),
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                selected: u.rxControlChange,
                label: const Text('RX CC', style: TextStyle(fontSize: 11)),
                onSelected: (v) => studio.updateMidiFilter(rxControlChange: v),
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                selected: u.rxProgramChange,
                label: const Text('RX PC', style: TextStyle(fontSize: 11)),
                onSelected: (v) => studio.updateMidiFilter(rxProgramChange: v),
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                selected: u.rxPitchBend,
                label: const Text('RX PitchBend', style: TextStyle(fontSize: 11)),
                onSelected: (v) => studio.updateMidiFilter(rxPitchBend: v),
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                selected: u.rxPolyAftertouch,
                label: const Text('RX Aftertouch', style: TextStyle(fontSize: 11)),
                onSelected: (v) => studio.updateMidiFilter(rxPolyAftertouch: v),
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                selected: u.rxRealtime,
                label: const Text('RX Clock/RT', style: TextStyle(fontSize: 11)),
                onSelected: (v) => studio.updateMidiFilter(rxRealtime: v),
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                selected: u.txNotes,
                label: const Text('TX Note', style: TextStyle(fontSize: 11)),
                onSelected: (v) => studio.updateMidiFilter(txNotes: v),
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                selected: u.txControlChange,
                label: const Text('TX CC', style: TextStyle(fontSize: 11)),
                onSelected: (v) => studio.updateMidiFilter(txControlChange: v),
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                selected: u.txProgramChange,
                label: const Text('TX PC', style: TextStyle(fontSize: 11)),
                onSelected: (v) => studio.updateMidiFilter(txProgramChange: v),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: () => studio.midi.sendRaw(
                  buildDtxIdentityRequest(
                    device: (u.deviceNo - 1).clamp(0, 15),
                  ),
                ),
                icon: const Icon(Icons.fingerprint, size: 16),
                label: const Text('Identity Request'),
              ),
              OutlinedButton.icon(
                onPressed: () => studio.midi.sendRaw(
                  buildDtxXgSystemOnSysex(
                    device: (u.deviceNo - 1).clamp(0, 15),
                  ),
                ),
                icon: const Icon(Icons.bolt_outlined, size: 16),
                label: const Text('XG System On'),
              ),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF541F24),
                  foregroundColor: const Color(0xFFFFDADA),
                ),
                onPressed: () => studio.executeFactoryReset(),
                icon: const Icon(Icons.restart_alt, size: 16),
                label: const Text('FactSet (Instrument Reset)'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
