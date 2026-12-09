// Authentic Full Yamaha DTX700 `Kit -> MIDI -> Assign` Editor Panel
//
// Supports all 6 official DTX700 MessageTypes:
//   A. Note     : Layer 1/A..4/D, Mode (Stack/Alternate/Hold), Note (Off, C-2/0..G8/127, Skip),
//                 MIDI Ch (1–16), GateTime (0.0s–9.9s), RcvKeyOff (on/off), TrgLink (off/1–8),
//                 MaskTime (0–64), VelLimitLo (1–127), VelLimitHi (1–127), VelCrossFade (0–127),
//                 TrgVel (variable / fix 1–127), TrgMonoPoly (Mono/Poly), TrgAltGrp (off/1–15)
//                 + Interactive MIDI Note 0–127 Occupancy Board!
//   B. CC       : CC No. (001–095), CC Val (0–127), MIDI Ch (1–16)
//   C. PC       : MSB (off / 0–127), LSB (off / 0–127), PC (1–128), MIDI Ch (1–16)
//   D. Start    : Transmits MIDI Real-Time Start (0xFA) on pad strike
//   E. Continue : Transmits MIDI Real-Time Continue (0xFB) on pad strike
//   F. Stop     : Transmits MIDI Real-Time Stop (0xFC) on pad strike

import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';
import 'midi_note_occupancy_board.dart';
import 'param_controls.dart';
import 'studio_widgets.dart';

class MidiAssignPanel extends StatelessWidget {
  const MidiAssignPanel({
    super.key,
    required this.studio,
    this.accentColor = DtxTouchColors.accentDetails,
    this.embedded = false,
  });

  final Dtx700StudioController studio;
  final Color accentColor;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) {
        final zone = studio.selectedZone;
        final assign = studio.midiAssignForZone(zone.id);
        final layers = studio.layersForNote(studio.selectedMidiNote);
        final activeLayerIdx = studio.activeLayerIndex.clamp(0, 3);
        final activeLayer = layers[activeLayerIdx];
        final activeNoteOption = activeLayer.midiAssignNoteValue;

        // Build complete official DTX700 Note list: Off (-1), 0..127 (C-2..G8), Skip (128)
        final noteItems = <int>[
          kDtxMidiNoteOff,
          for (var n = 0; n <= 127; n++) n,
          kDtxMidiNoteSkip,
        ];

        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // 1. PAD ZONE SELECTOR & MESSAGE TYPE
            SectionCard(
              title: 'MIDI Assign · ${studio.padDisplayName(zone.id)}',
              subtitle:
                  'Konfigurasi penuh Yamaha DTX700 MessageType (Note / CC / PC / Start / Continue / Stop)',
              icon: Icons.cable_rounded,
              trailing: FilledButton.tonalIcon(
                key: const Key('midi_assign_test_trigger_button'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => studio.triggerPadZone(zone, 100),
                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                label: Text('Test ${assign.messageType}'),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      ParamDropdownRow<String>(
                        label: 'Pad Zone',
                        value: zone.id,
                        items: kAll36PadZones
                            .map((z) => z.id)
                            .toList(growable: false),
                        width: 170,
                        onChanged: (id) =>
                            studio.selectPadZone(findPadZoneById(id)),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Text(
                            'MessageType',
                            style: TextStyle(
                              fontSize: 11,
                              color: DtxTouchColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            key: const Key('midi_assign_message_type_bar'),
                            spacing: 5,
                            runSpacing: 5,
                            children: <Widget>[
                              for (final mt in kDtxMidiMessageTypes)
                                ChoiceChip(
                                  key: Key('midi_msg_type_$mt'),
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    mt,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  selected: assign.messageType == mt,
                                  selectedColor:
                                      accentColor.withValues(alpha: 0.25),
                                  onSelected: (_) => studio.updateActiveMidiAssign(
                                    (a) => a.messageType = mt,
                                    paramOffset: 0x00,
                                    paramData: <int>[
                                      kDtxMidiMessageTypes.indexOf(mt),
                                    ],
                                    description: 'MIDI MessageType -> $mt',
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 2. MESSAGE-TYPE SPECIFIC PARAMETERS
            if (assign.messageType == 'Note')
              _buildNoteAssignSection(
                context,
                assign: assign,
                layers: layers,
                activeLayerIdx: activeLayerIdx,
                activeNoteOption: activeNoteOption,
                noteItems: noteItems,
              )
            else if (assign.messageType == 'CC')
              _buildCcAssignSection(assign)
            else if (assign.messageType == 'PC')
              _buildPcAssignSection(assign)
            else
              _buildRealTimeSection(assign),

            // 3. EMBEDDED MIDI NOTE (0–127) OCCUPANCY BOARD (always available in Note mode)
            if (assign.messageType == 'Note')
              SectionCard(
                title: 'Papan Peta MIDI Note (0–127 Occupancy Board)',
                subtitle:
                    'Klik Kiri: Preview Suara | Klik Kanan (Tahan di HP): Terapkan ke ${kVoiceLayerNames[activeLayerIdx]} (${zone.id})',
                icon: Icons.grid_on_rounded,
                child: MidiNoteOccupancyBoard(
                  studio: studio,
                  padMidiNote: studio.selectedMidiNote,
                  layerIndex: activeLayerIdx,
                  accentColor: accentColor,
                ),
              ),
          ],
        );

        if (embedded) return content;
        return ListView(
          padding: const EdgeInsets.only(top: 6, bottom: 24),
          children: <Widget>[content],
        );
      },
    );
  }

  Widget _buildNoteAssignSection(
    BuildContext context, {
    required KitMidiAssignState assign,
    required List<DtxVoiceLayerParams> layers,
    required int activeLayerIdx,
    required int activeNoteOption,
    required List<int> noteItems,
  }) {
    const letters = <String>['A', 'B', 'C', 'D'];
    return SectionCard(
      title: 'A. Note Assign (4 Layer: Note 1–4 ↔ Layer A–D)',
      subtitle:
          'Mode Stack/Alternate/Hold · Note Off/0–127/Skip · GateTime · MaskTime · VelLimit · TrgAltGrp',
      icon: Icons.music_note_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Layer 1/A .. Layer 4/D selector synced with Layer Sound!
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (var i = 0; i < 4; i++)
                ChoiceChip(
                  key: Key('midi_assign_layer_$i'),
                  visualDensity: VisualDensity.compact,
                  selected: activeLayerIdx == i,
                  selectedColor: accentColor.withValues(alpha: 0.24),
                  label: Text(
                    'Note ${i + 1} (Layer ${letters[i]}): ${formatDtxMidiAssignNote(layers[i].midiAssignNoteValue)}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  onSelected: (_) => studio.selectVoiceLayer(i),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Mode (Stack / Alternate / Hold), Note (Off / 0..127 / Skip), TrgLink, TrgMonoPoly
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: <Widget>[
              ParamDropdownRow<String>(
                label: 'Mode',
                value: kDtxMidiAssignModes.contains(assign.mode)
                    ? assign.mode
                    : 'Stack',
                items: kDtxMidiAssignModes,
                width: 145,
                onChanged: (v) => studio.updateActiveMidiAssign(
                  (a) => a.mode = v,
                  paramOffset: 0x01,
                  paramData: <int>[kDtxMidiAssignModes.indexOf(v)],
                  description: 'MIDI Assign Mode -> $v',
                ),
              ),
              SizedBox(
                width: 195,
                child: DropdownButtonFormField<int>(
                  key: const Key('midi_assign_note_dropdown'),
                  value: noteItems.contains(activeNoteOption)
                      ? activeNoteOption
                      : kDtxMidiNoteOff,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Note (${kVoiceLayerNames[activeLayerIdx]})',
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: noteItems
                      .map(
                        (v) => DropdownMenuItem<int>(
                          value: v,
                          child: Text(
                            formatDtxMidiAssignNote(v),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (v) {
                    if (v != null) {
                      studio.assignMidiNoteToLayer(
                        v,
                        padMidiNote: studio.selectedMidiNote,
                        layerIndex: activeLayerIdx,
                      );
                    }
                  },
                ),
              ),
              ParamDropdownRow<String>(
                label: 'TrgLink',
                value: assign.trgLink,
                items: const <String>['Off', '1', '2', '3', '4', '5', '6', '7', '8'],
                width: 120,
                onChanged: (v) => studio.updateActiveMidiAssign(
                  (a) => a.trgLink = v,
                  paramOffset: 0x06,
                  paramData: <int>[v == 'Off' ? 0 : (int.tryParse(v) ?? 0)],
                  description: 'TrgLink -> $v',
                ),
              ),
              ParamDropdownRow<String>(
                label: 'TrgMonoPoly',
                value: assign.trgMonoPoly,
                items: const <String>['Poly', 'Mono'],
                width: 125,
                onChanged: (v) => studio.updateActiveMidiAssign(
                  (a) => a.trgMonoPoly = v,
                  paramOffset: 0x0B,
                  paramData: <int>[v == 'Mono' ? 1 : 0],
                  description: 'TrgMonoPoly -> $v',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Full DTX700 Note Parameter Sliders & Switches
          CompactParamGrid(
            children: <Widget>[
              ParamSliderRow(
                label: 'MIDI Ch',
                valueText: 'Ch ${assign.midiCh}',
                value: assign.midiCh.toDouble(),
                min: 1,
                max: 16,
                defaultValue: 10,
                onChanged: (v) => studio.updateActiveMidiAssign(
                  (a) => a.midiCh = v.round(),
                  paramOffset: 0x03,
                  paramData: <int>[v.round() - 1],
                  description: 'MIDI Ch -> ${v.round()}',
                ),
              ),
              ParamSliderRow(
                label: 'GateTime',
                valueText: '${assign.gateTime.toStringAsFixed(1)} s',
                value: assign.gateTime,
                min: 0.0,
                max: 9.9,
                defaultValue: 0.2,
                decimals: 1,
                onChanged: (v) => studio.updateActiveMidiAssign(
                  (a) => a.gateTime = (v * 10).round() / 10.0,
                  paramOffset: 0x04,
                  paramData: <int>[(v * 10).round().clamp(0, 99)],
                  description: 'GateTime',
                ),
              ),
              ParamSliderRow(
                label: 'MaskTime',
                valueText: '${assign.maskTime}',
                value: assign.maskTime.toDouble(),
                min: 0,
                max: 64,
                defaultValue: 0,
                onChanged: (v) => studio.updateActiveMidiAssign(
                  (a) => a.maskTime = v.round(),
                  paramOffset: 0x07,
                  paramData: <int>[v.round().clamp(0, 64)],
                  description: 'MaskTime',
                ),
              ),
              ParamSliderRow(
                label: 'VelLimitLo',
                valueText: '${assign.velLimitLo}',
                value: assign.velLimitLo.toDouble(),
                min: 1,
                max: 127,
                defaultValue: 1,
                onChanged: (v) => studio.updateActiveMidiAssign(
                  (a) => a.velLimitLo = v.round().clamp(1, a.velLimitHi),
                  description: 'VelLimitLo',
                ),
              ),
              ParamSliderRow(
                label: 'VelLimitHi',
                valueText: '${assign.velLimitHi}',
                value: assign.velLimitHi.toDouble(),
                min: 1,
                max: 127,
                defaultValue: 127,
                onChanged: (v) => studio.updateActiveMidiAssign(
                  (a) => a.velLimitHi = v.round().clamp(a.velLimitLo, 127),
                  description: 'VelLimitHi',
                ),
              ),
              ParamSliderRow(
                label: 'VelCrossFade',
                valueText: '${assign.velCrossFade}',
                value: assign.velCrossFade.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 0,
                onChanged: (v) => studio.updateActiveMidiAssign(
                  (a) => a.velCrossFade = v.round(),
                  paramOffset: 0x09,
                  paramData: <int>[v.round().clamp(0, 127)],
                  description: 'VelCrossFade',
                ),
              ),
              ParamSliderRow(
                label: 'TrgVel',
                valueText:
                    assign.trgVel == 0 ? 'variable' : 'fix ${assign.trgVel}',
                value: assign.trgVel.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 0,
                onChanged: (v) => studio.updateActiveMidiAssign(
                  (a) => a.trgVel = v.round(),
                  paramOffset: 0x0A,
                  paramData: <int>[v.round().clamp(0, 127)],
                  description: 'TrgVel',
                ),
              ),
              ParamSliderRow(
                label: 'TrgAltGrp',
                valueText:
                    assign.trgAltGrp == 0 ? 'off' : 'Group ${assign.trgAltGrp}',
                value: assign.trgAltGrp.toDouble(),
                min: 0,
                max: 15,
                defaultValue: 0,
                onChanged: (v) => studio.updateActiveMidiAssign(
                  (a) => a.trgAltGrp = v.round(),
                  paramOffset: 0x0C,
                  paramData: <int>[v.round().clamp(0, 15)],
                  description: 'TrgAltGrp',
                ),
              ),
              ParamSwitchTile(
                label: 'RcvKeyOff',
                subtitle: assign.rcvKeyOff ? 'on' : 'off',
                value: assign.rcvKeyOff,
                onChanged: (v) => studio.updateActiveMidiAssign(
                  (a) => a.rcvKeyOff = v,
                  paramOffset: 0x05,
                  paramData: <int>[v ? 1 : 0],
                  description: 'RcvKeyOff -> ${v ? 'on' : 'off'}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCcAssignSection(KitMidiAssignState assign) {
    return SectionCard(
      title: 'B. CC (Control Change) Assign',
      subtitle:
          'Mengirim Control Change (CC No. 001–095, CC Val 0–127) pada MIDI Ch 1–16 saat pad dipukul',
      icon: Icons.tune_rounded,
      child: CompactParamGrid(
        children: <Widget>[
          ParamSliderRow(
            label: 'CC No.',
            valueText: assign.ccNo.toString().padLeft(3, '0'),
            value: assign.ccNo.toDouble(),
            min: 1,
            max: 95,
            defaultValue: 1,
            onChanged: (v) => studio.updateActiveMidiAssign(
              (a) => a.ccNo = v.round(),
              paramOffset: 0x02,
              paramData: <int>[v.round().clamp(1, 95)],
              description: 'MIDI Assign CC No. ${v.round()}',
            ),
          ),
          ParamSliderRow(
            label: 'CC Val',
            valueText: '${assign.ccVal}',
            value: assign.ccVal.toDouble(),
            min: 0,
            max: 127,
            defaultValue: 64,
            onChanged: (v) => studio.updateActiveMidiAssign(
              (a) => a.ccVal = v.round(),
              paramOffset: 0x04,
              paramData: <int>[v.round().clamp(0, 127)],
              description: 'MIDI Assign CC Val ${v.round()}',
            ),
          ),
          ParamSliderRow(
            label: 'MIDI Ch',
            valueText: 'Ch ${assign.midiCh}',
            value: assign.midiCh.toDouble(),
            min: 1,
            max: 16,
            defaultValue: 10,
            onChanged: (v) => studio.updateActiveMidiAssign(
              (a) => a.midiCh = v.round(),
              paramOffset: 0x03,
              paramData: <int>[v.round() - 1],
              description: 'MIDI Ch ${v.round()}',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPcAssignSection(KitMidiAssignState assign) {
    return SectionCard(
      title: 'C. PC (Program Change) Assign',
      subtitle:
          'Mengirim Bank Select MSB/LSB (off / 0–127) + Program Change (1–128) pada MIDI Ch 1–16 saat pad dipukul',
      icon: Icons.swap_horiz_rounded,
      child: CompactParamGrid(
        children: <Widget>[
          ParamSliderRow(
            label: 'MSB',
            valueText: assign.pcMsb < 0 ? 'off' : '${assign.pcMsb}',
            value: assign.pcMsb.toDouble(),
            min: -1,
            max: 127,
            defaultValue: -1,
            onChanged: (v) => studio.updateActiveMidiAssign(
              (a) => a.pcMsb = v.round(),
              paramOffset: 0x04,
              paramData: <int>[v.round() < 0 ? 128 : v.round().clamp(0, 127)],
              description: 'MIDI Assign PC MSB',
            ),
          ),
          ParamSliderRow(
            label: 'LSB',
            valueText: assign.pcLsb < 0 ? 'off' : '${assign.pcLsb}',
            value: assign.pcLsb.toDouble(),
            min: -1,
            max: 127,
            defaultValue: -1,
            onChanged: (v) => studio.updateActiveMidiAssign(
              (a) => a.pcLsb = v.round(),
              paramOffset: 0x05,
              paramData: <int>[v.round() < 0 ? 128 : v.round().clamp(0, 127)],
              description: 'MIDI Assign PC LSB',
            ),
          ),
          ParamSliderRow(
            label: 'PC',
            valueText: '${assign.pcNumber}',
            value: assign.pcNumber.toDouble(),
            min: 1,
            max: 128,
            defaultValue: 1,
            onChanged: (v) => studio.updateActiveMidiAssign(
              (a) => a.pcNumber = v.round(),
              paramOffset: 0x02,
              paramData: <int>[(v.round() - 1).clamp(0, 127)],
              description: 'MIDI Assign PC ${v.round()}',
            ),
          ),
          ParamSliderRow(
            label: 'MIDI Ch',
            valueText: 'Ch ${assign.midiCh}',
            value: assign.midiCh.toDouble(),
            min: 1,
            max: 16,
            defaultValue: 10,
            onChanged: (v) => studio.updateActiveMidiAssign(
              (a) => a.midiCh = v.round(),
              paramOffset: 0x03,
              paramData: <int>[v.round() - 1],
              description: 'MIDI Ch ${v.round()}',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRealTimeSection(KitMidiAssignState assign) {
    final (String hex, String desc) = switch (assign.messageType) {
      'Start' => (
          '0xFA',
          'Mengirim MIDI Real-Time Start (0xFA) untuk memulai sequencer / DAW / drum machine eksternal saat pad dipukul.',
        ),
      'Continue' => (
          '0xFB',
          'Mengirim MIDI Real-Time Continue (0xFB) untuk melanjutkan playback sequencer eksternal dari posisi terakhir saat pad dipukul.',
        ),
      _ => (
          '0xFC',
          'Mengirim MIDI Real-Time Stop (0xFC) untuk menghentikan playback sequencer eksternal saat pad dipukul.',
        ),
    };
    return SectionCard(
      title: 'MIDI Real-Time: ${assign.messageType} ($hex)',
      subtitle: desc,
      icon: Icons.bolt_rounded,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              'Status byte keluar: $hex saat pad ${studio.selectedZone.id} dipukul.',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: () => studio.triggerPadZone(studio.selectedZone, 100),
            icon: const Icon(Icons.send_rounded, size: 15),
            label: Text('Kirim $hex'),
          ),
        ],
      ),
    );
  }
}
