// Menu E — Click / Metronome (Yamaha DTX-700)
// Complete parameters: Voice, OutputSel, MIDI In, MIDI Out, MIDI NoteAcc,
// MIDI Note, Start/Stop, Tempo, and Time Signature.

import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../widgets/param_controls.dart';
import '../widgets/studio_widgets.dart';

class ClickMenuPage extends StatelessWidget {
  const ClickMenuPage({super.key, required this.studio});

  final Dtx700StudioController studio;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) {
        final c = studio.click;
        final scheme = Theme.of(context).colorScheme;
        final beatsPerBar =
            int.tryParse(c.timeSignature.split('/').first) ?? 4;

        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: <Widget>[
            SectionCard(
              title: 'Click · Metronome Transport',
              subtitle:
                  'Live click transport with tempo, time signature, and MIDI beat output',
              icon: Icons.av_timer_outlined,
              trailing: FilledButton.icon(
                onPressed: studio.toggleClick,
                icon: Icon(c.running ? Icons.stop : Icons.play_arrow),
                label: Text(c.running ? 'Stop' : 'Start'),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  // Beat indicator LEDs
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      for (var b = 0; b < beatsPerBar; b++)
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          width: b == 0 ? 22 : 16,
                          height: b == 0 ? 22 : 16,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: c.running && c.currentBeat == b
                                ? (b == 0
                                    ? Colors.amberAccent
                                    : scheme.primary)
                                : scheme.surfaceContainerHighest,
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ParamSliderRow(
                    label: 'Tempo',
                    valueText: '${c.tempo} BPM',
                    value: c.tempo.toDouble(),
                    min: 30,
                    max: 300,
                    divisions: 270,
                    icon: Icons.speed,
                    onChanged: (v) => studio.setClickTempo(v.round()),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: <Widget>[
                      ParamDropdownRow<String>(
                        label: 'Time Signature',
                        value: c.timeSignature,
                        items: const <String>[
                          '2/4',
                          '3/4',
                          '4/4',
                          '5/4',
                          '6/8',
                          '7/8',
                        ],
                        width: 150,
                        onChanged: (v) =>
                            studio.mutateParam(() => c.timeSignature = v),
                      ),
                      ParamDropdownRow<String>(
                        label: 'Voice',
                        value: c.voice,
                        items: const <String>[
                          'Metronome',
                          'Cowbell',
                          'Woodblock',
                          'Rimshot',
                          'Voice',
                        ],
                        width: 170,
                        onChanged: (v) => studio.mutateParam(
                          () => c.voice = v,
                          addrHi: 0x04,
                          addrMid: 0x00,
                          addrLo: 0x00,
                          data: <int>[
                            const <String>[
                              'Metronome',
                              'Cowbell',
                              'Woodblock',
                              'Rimshot',
                              'Voice',
                            ].indexOf(v),
                          ],
                          description: 'Click Voice ($v)',
                        ),
                      ),
                      ParamDropdownRow<String>(
                        label: 'OutputSel',
                        value: c.outputSel,
                        items: const <String>[
                          'Phones Only',
                          'Main + Phones',
                          'Aux',
                        ],
                        width: 180,
                        onChanged: (v) =>
                            studio.mutateParam(() => c.outputSel = v),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SectionCard(
              title: 'Click · MIDI Settings',
              subtitle: 'MIDI click input/output routing and accent/beat notes',
              icon: Icons.cable_outlined,
              child: Column(
                children: <Widget>[
                  ParamSwitchTile(
                    label: 'MIDI In',
                    subtitle: 'Sync Click start/stop with external MIDI Clock',
                    value: c.midiIn,
                    onChanged: (v) => studio.mutateParam(() => c.midiIn = v),
                  ),
                  ParamSwitchTile(
                    label: 'MIDI Out',
                    subtitle: 'Send Click notes to connected MIDI OUT port',
                    value: c.midiOut,
                    onChanged: (v) => studio.mutateParam(() => c.midiOut = v),
                  ),
                  ParamSliderRow(
                    label: 'MIDI NoteAcc (Accent Beat)',
                    valueText: formatMidiNoteName(c.midiNoteAcc),
                    value: c.midiNoteAcc.toDouble(),
                    min: 0,
                    max: 127,
                    divisions: 127,
                    onChanged: (v) =>
                        studio.mutateParam(() => c.midiNoteAcc = v.round()),
                  ),
                  ParamSliderRow(
                    label: 'MIDI Note (Regular Beat)',
                    valueText: formatMidiNoteName(c.midiNote),
                    value: c.midiNote.toDouble(),
                    min: 0,
                    max: 127,
                    divisions: 127,
                    onChanged: (v) =>
                        studio.mutateParam(() => c.midiNote = v.round()),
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
