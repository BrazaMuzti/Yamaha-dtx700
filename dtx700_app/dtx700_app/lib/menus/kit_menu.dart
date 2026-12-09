// Menu A — Kit (Yamaha DTX-700)
//
// Compact multi-column studio layout using hardware-style RotaryKnobs &
// StudioFaders, 4-Layer AWM2 Voice Editor (Layer A, B, C, D + Velocity Range),
// and complete sub-menus:
//   Common | Voice (4 Layers) | MIDI | Effect | EQ (4-Band) | Pad | Job

import 'package:dtx700_app/core/dtx700_data_list.dart';
import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../widgets/midi_assign_panel.dart';
import '../widgets/param_controls.dart';
import '../widgets/parametric_eq_widget.dart';
import '../widgets/rotary_controls.dart';
import '../widgets/studio_widgets.dart';

class KitMenuPage extends StatefulWidget {
  const KitMenuPage({
    super.key,
    required this.studio,
  });

  final Dtx700StudioController studio;

  @override
  State<KitMenuPage> createState() => _KitMenuPageState();
}

class _KitMenuPageState extends State<KitMenuPage> {
  int _subIndex = 1; // Default directly to Voice (4-Layer) for instant pad editing!
  int _midiSub = 0; // 0:Assign, 1:TG/MIDI Sw, 2:Other
  int _effectSub = 0; // 0:Mixer, 1:Variation, 2:Chorus, 3:Reverb

  String _copyPad1 = 'SnareHd';
  String _copyPad2 = 'SnareOp';
  String _exchgPad1 = 'Tom1Hd';
  String _exchgPad2 = 'Tom2Hd';
  String _clearPadId = 'Pad11Hd';
  String _copyKitBank = 'User';
  int _copyKitNum = 0;
  int _exchgKit1 = 0;
  int _exchgKit2 = 1;

  static const List<String> _subTabs = <String>[
    'Common',
    'Voice',
    'MIDI',
    'Effect',
    'EQ',
    'Pad',
    'Job',
  ];

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _renameActiveKit() async {
    final studio = widget.studio;
    final updated = await showRenameKitDialog(
      context,
      kitNumber: studio.activeKitNumber,
      currentName: studio.activeKitName,
    );
    if (updated == null || updated == studio.activeKitName) return;
    if (studio.selectedKitIndex >= 0) {
      studio.renameKit(studio.selectedKitIndex, updated);
      _snack('Renamed ${studio.activeKitNumber} to "$updated".');
    } else {
      _snack('Load a .kit700 bank in Librarian/File to save kit renames.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final studio = widget.studio;
        final container = studio.container;

        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: <Widget>[
            // Compact Active Kit bar + Sub-menu chips
            SectionCard(
              title: '${studio.activeKitNumber} · ${studio.activeKitName}',
              subtitle:
                  'Double-click any knob/fader to reset · Shift/Ctrl = Fine-Tune · Tap value to type',
              icon: Icons.music_note_outlined,
              trailing: OutlinedButton.icon(
                onPressed: _renameActiveKit,
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.drive_file_rename_outline, size: 16),
                label: const Text('Rename'),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (container != null && container.records.isNotEmpty)
                    DropdownButtonFormField<int>(
                      value: studio.selectedKitIndex
                          .clamp(0, container.records.length - 1),
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Active User Kit (U01–U60 · Two-Way MIDI Sync)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: <DropdownMenuItem<int>>[
                        for (var i = 0; i < container.records.length; i++)
                          DropdownMenuItem<int>(
                            value: i,
                            child: Text(
                              '${formatKitNumber(i)} — '
                              '${readKitName(container.records[i], fallbackIndex: i)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) studio.selectKit(v);
                      },
                    ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        for (var i = 0; i < _subTabs.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(_subTabs[i]),
                              selected: _subIndex == i,
                              onSelected: (_) => setState(() => _subIndex = i),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Quick Kit Edit Pad Bar: Tuning (Knob), Muffling (Fader), Layer Sound (A-D), Effect, Master EQ
            _buildQuickPadControlBar(studio),

            switch (_subIndex) {
              0 => _buildCommon(studio),
              1 => _buildVoice4Layer(studio),
              2 => _buildMidi(studio),
              3 => _buildEffect(studio),
              4 => _buildEq4Band(studio),
              5 => _buildPad(studio),
              _ => _buildJob(studio),
            },
          ],
        );
      },
    );
  }

  Widget _buildQuickPadControlBar(Dtx700StudioController studio) {
    final v = studio.activeVoiceParams;
    final targetLabel = studio.usingExtendedNote
        ? formatMidiNoteName(studio.selectedMidiNote)
        : studio.selectedZone.id;
    return SectionCard(
      title: 'Quick Pad Edit · $targetLabel (${studio.activeVoiceLabel})',
      subtitle: 'Tuning Knob · Muffling Fader · Layer Sound A–D · Effect & Master EQ',
      icon: Icons.tune,
      child: Wrap(
        spacing: 14,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          RotaryKnob(
            label: 'Tuning',
            value: v.tune,
            min: -24.0,
            max: 24.0,
            defaultValue: 0.0,
            decimals: 2,
            fineStep: 0.01,
            coarseStep: 0.5,
            valueText: v.tuneLabel,
            size: 52,
            onChanged: (val) {
              final raw = ((val * 100).round() + 2400).clamp(0, 4800);
              studio.updateActiveVoice(
                v.copyWith(tune: val),
                sysexOffset: 0x08,
                sysexData: <int>[(raw >> 7) & 0x7F, raw & 0x7F],
                description: '$targetLabel Tuning',
              );
            },
          ),
          SizedBox(
            width: 220,
            child: StudioFader(
              label: 'Muffling',
              value: studio.activeMuffling.toDouble(),
              min: 0,
              max: 127,
              defaultValue: 0,
              icon: Icons.blur_on_outlined,
              onChanged: (val) => studio.setActiveMuffling(val.round()),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'Layer Sound',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 4),
              SegmentedButton<int>(
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                segments: const <ButtonSegment<int>>[
                  ButtonSegment<int>(value: 0, label: Text('A')),
                  ButtonSegment<int>(value: 1, label: Text('B')),
                  ButtonSegment<int>(value: 2, label: Text('C')),
                  ButtonSegment<int>(value: 3, label: Text('D')),
                ],
                selected: <int>{studio.activeLayerIndex},
                onSelectionChanged: (s) {
                  studio.selectVoiceLayer(s.first);
                  setState(() => _subIndex = 1);
                },
              ),
            ],
          ),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: () => setState(() => _subIndex = 3),
            icon: const Icon(Icons.auto_awesome_outlined, size: 16),
            label: const Text('Effect'),
          ),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: () => setState(() => _subIndex = 4),
            icon: const Icon(Icons.equalizer, size: 16),
            label: const Text('Master EQ'),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Kit > Common (Compact Multi-Column)
  // -------------------------------------------------------------------------
  Widget _buildCommon(Dtx700StudioController studio) {
    final c = studio.kitCommon;
    final trgLinks = <String>[
      'Off',
      for (final e in kDtxTriggerSetupList) e.formatted,
      for (var i = 1; i <= 10; i++) 'User $i',
    ];
    final safeTrgLink = trgLinks.contains(c.trgSetupLink) ? c.trgSetupLink : 'Off';

    return SectionCard(
      title: 'Kit · Common',
      subtitle:
          'Kit level, selection tempo, official Preset Kits (001–050), trigger link & icon',
      icon: Icons.tune,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DropdownButtonFormField<int>(
            value: c.presetKitNumber.clamp(1, kDtxPresetKitList.length),
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Preset Kit Browser (Official DTX700 Data List 001–050 · MSB 125/LSB 0)',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: <DropdownMenuItem<int>>[
              for (final p in kDtxPresetKitList)
                DropdownMenuItem<int>(
                  value: p.number,
                  child: Text(p.formatted, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (presetNum) {
              if (presetNum == null) return;
              final entry = kDtxPresetKitList.firstWhere(
                (p) => p.number == presetNum,
                orElse: () => kDtxPresetKitList.first,
              );
              studio.selectPresetKit(entry);
            },
          ),
          const SizedBox(height: 12),
          CompactParamGrid(
            children: <Widget>[
              StudioFader(
                label: 'Volume (Kit Volume)',
                value: c.volume.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 110,
                icon: Icons.volume_up_outlined,
                onChanged: (v) => studio.updateKitCommon(volume: v.round()),
              ),
              StudioFader(
                label: 'Tempo (Kit Selection)',
                valueText: '${c.tempo} BPM',
                value: c.tempo.toDouble(),
                min: 30,
                max: 300,
                defaultValue: 120,
                icon: Icons.speed,
                onChanged: (v) => studio.updateKitCommon(tempo: v.round()),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              ParamDropdownRow<String>(
                label: 'TrgSetupLink',
                value: safeTrgLink,
                items: trgLinks,
                width: 210,
                onChanged: (v) => studio.updateKitCommon(trgSetupLink: v),
              ),
              ParamDropdownRow<String>(
                label: 'Icon (Change Icon)',
                value: c.iconMode,
                items: const <String>['Voice', 'MIDI', 'Category'],
                width: 180,
                onChanged: (v) => studio.updateKitCommon(iconMode: v),
              ),
              OutlinedButton.icon(
                onPressed: _renameActiveKit,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text('Name: ${studio.activeKitName}'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Kit > Voice — 4-Layer AWM2 Editor (Layer A, B, C, D) + Rotary Knobs & Faders
  // -------------------------------------------------------------------------
  Widget _buildVoice4Layer(Dtx700StudioController studio) {
    final layerIdx = studio.activeLayerIndex;
    final layer = studio.activeLayerParams;
    final v = layer.voice;
    final targetLabel = studio.usingExtendedNote
        ? formatMidiNoteName(studio.selectedMidiNote)
        : '${studio.selectedZone.id} (${formatMidiNoteName(studio.selectedMidiNote)})';

    return SectionCard(
      title: 'Kit · Voice — $targetLabel',
      subtitle: '4-Layer AWM2 stacking (Layer A/B/C/D) with Velocity Range',
      icon: Icons.layers_outlined,
      trailing: TextButton.icon(
        onPressed: () {
          studio.updateActiveLayer(
            DtxVoiceLayerParams.defaultForLayer(layerIdx).copyWith(enabled: true),
            sysexOffset: 0x03,
            sysexData: const <int>[100],
            description: 'Reset ${kVoiceLayerNames[layerIdx]}',
          );
          _snack('Reset ${kVoiceLayerNames[layerIdx]} on $targetLabel.');
        },
        icon: const Icon(Icons.restart_alt, size: 18),
        label: const Text('Reset Layer'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Layer A / B / C / D Selector Tabs + Active Switch
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              SegmentedButton<int>(
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                ),
                segments: <ButtonSegment<int>>[
                  for (var i = 0; i < 4; i++)
                    ButtonSegment<int>(
                      value: i,
                      label: Text(kVoiceLayerNames[i]),
                    ),
                ],
                selected: <int>{layerIdx},
                onSelectionChanged: (s) => studio.selectVoiceLayer(s.first),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Switch(
                    value: layer.enabled,
                    onChanged: (en) => studio.updateActiveLayer(
                      layer.copyWith(enabled: en),
                    ),
                  ),
                  Text(
                    layer.enabled ? 'Layer Active' : 'Layer Off',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Row 1: Voice Selection & Routing Dropdowns (Official Data List + User Wave 001–500)
          Builder(
            builder: (context) {
              final safeCat =
                  v.voiceCategory.clamp(0, kVoiceCategories.length - 1);
              final isUserWave = safeCat == kUserWaveCategoryIndex;
              final List<int> voiceNumbers;
              if (isUserWave) {
                voiceNumbers = List<int>.generate(
                  studio.waveLibrary.length,
                  (i) => i + 1,
                );
              } else {
                voiceNumbers = kDtxVoiceCategories[safeCat]
                    .entries
                    .map((e) => e.number)
                    .toList(growable: false);
              }
              final safeVoiceNum = voiceNumbers.contains(v.voiceNumber)
                  ? v.voiceNumber
                  : (voiceNumbers.isNotEmpty ? voiceNumbers.first : 1);

              return Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  ParamDropdownRow<int>(
                    label: 'VoiceCategory',
                    value: safeCat,
                    items: List<int>.generate(kVoiceCategories.length, (i) => i),
                    itemLabel: (i) => kVoiceCategories[i],
                    width: 195,
                    onChanged: (cat) {
                      final defaultNum = cat == kUserWaveCategoryIndex
                          ? 1
                          : (kDtxVoiceCategories[cat].entries.length > 1
                              ? kDtxVoiceCategories[cat].entries[1].number
                              : 0);
                      studio.assignVoiceToActiveLayer(
                        cat,
                        defaultNum,
                        previewHit: true,
                      );
                    },
                  ),
                  ParamDropdownRow<int>(
                    label: isUserWave
                        ? 'User Wave (001–500 · Custom Names)'
                        : 'Voice (${kVoiceCategories[safeCat]})',
                    value: safeVoiceNum,
                    items: voiceNumbers,
                    itemLabel: (voiceNum) =>
                        studio.formatVoiceLabel(safeCat, voiceNum),
                    width: 245,
                    onChanged: (voiceNum) => studio.assignVoiceToActiveLayer(
                      safeCat,
                      voiceNum,
                      previewHit: true,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      IconButton.outlined(
                        tooltip: 'Previous Voice',
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            studio.stepActiveVoice(-1, previewHit: true),
                        icon: const Icon(Icons.chevron_left, size: 18),
                      ),
                      IconButton.outlined(
                        tooltip: 'Next Voice',
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            studio.stepActiveVoice(1, previewHit: true),
                        icon: const Icon(Icons.chevron_right, size: 18),
                      ),
                    ],
                  ),
                  ParamDropdownRow<int>(
                    label: 'Mono / Poly',
                    value: v.monoPoly,
                    items: const <int>[0, 1],
                    itemLabel: (m) => m == 0 ? 'Poly' : 'Mono',
                    width: 120,
                    onChanged: (m) => studio.updateActiveVoice(
                      v.copyWith(monoPoly: m),
                      sysexOffset: 0x12,
                      sysexData: <int>[m],
                      description: '$targetLabel Mono/Poly',
                    ),
                  ),
                  ParamDropdownRow<int>(
                    label: 'AltGroup',
                    value: v.altGroup.clamp(0, 15),
                    items: List<int>.generate(16, (i) => i),
                    itemLabel: (g) => g == 0 ? 'off' : '$g',
                    width: 118,
                    onChanged: (g) => studio.updateActiveVoicePlayMode(
                      altGroup: g,
                    ),
                  ),
                  ParamDropdownRow<int>(
                    label: 'SliderSelect',
                    value: v.sliderSelect.clamp(0, kDtxVoiceSliderSelectOptions.length - 1),
                    items: List<int>.generate(kDtxVoiceSliderSelectOptions.length, (i) => i),
                    itemLabel: (s) => kDtxVoiceSliderSelectOptions[s],
                    width: 130,
                    onChanged: (s) => studio.updateActiveVoicePlayMode(
                      sliderSelect: s,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),

          // Row 2: Compact 2-Column Faders (Volume, VoiceNumber, Velocity Range Min/Max)
          CompactParamGrid(
            minColumnWidth: 230,
            children: <Widget>[
              StudioFader(
                label: 'Volume',
                value: v.volume.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 100,
                icon: Icons.volume_up_outlined,
                onChanged: (val) {
                  final vol = val.round();
                  studio.updateActiveVoice(
                    v.copyWith(volume: vol),
                    sysexOffset: 0x03,
                    sysexData: <int>[vol],
                    description: '$targetLabel Volume',
                  );
                },
              ),
              StudioFader(
                label: 'VoiceNumber',
                valueText: studio.formatVoiceLabel(
                  v.voiceCategory,
                  v.voiceNumber,
                ),
                value: v.voiceNumber.toDouble().clamp(
                      v.voiceCategory == kUserWaveCategoryIndex ? 1 : 0,
                      maxVoiceNumberForCategory(v.voiceCategory).toDouble(),
                    ),
                min: v.voiceCategory == kUserWaveCategoryIndex ? 1 : 0,
                max: maxVoiceNumberForCategory(v.voiceCategory).toDouble(),
                defaultValue: 1,
                icon: Icons.music_note_outlined,
                onChanged: (val) {
                  final n = val.round();
                  studio.updateActiveVoice(
                    v.copyWith(voiceNumber: n),
                    sysexOffset: 0x02,
                    sysexData: <int>[n.clamp(0, 127)],
                    description:
                        '$targetLabel ${studio.formatVoiceLabel(v.voiceCategory, n)}',
                  );
                },
              ),
              StudioFader(
                label: 'Min Velocity',
                valueText: 'Vel ${layer.minVelocity}',
                value: layer.minVelocity.toDouble(),
                min: 1,
                max: 127,
                defaultValue: 1,
                icon: Icons.trending_up,
                onChanged: (val) {
                  final lo = val.round().clamp(1, layer.maxVelocity);
                  studio.updateActiveLayer(layer.copyWith(minVelocity: lo));
                },
              ),
              StudioFader(
                label: 'Max Velocity',
                valueText: 'Vel ${layer.maxVelocity}',
                value: layer.maxVelocity.toDouble(),
                min: 1,
                max: 127,
                defaultValue: 127,
                icon: Icons.trending_flat,
                onChanged: (val) {
                  final hi = val.round().clamp(layer.minVelocity, 127);
                  studio.updateActiveLayer(layer.copyWith(maxVelocity: hi));
                },
              ),
            ],
          ),

          const Divider(height: 22),

          // Row 3: Hardware Rotary Knob Bank (Pitch/Pan, Envelope, Filter, Effect Sends)
          Wrap(
            spacing: 12,
            runSpacing: 14,
            children: <Widget>[
              RotaryKnob(
                label: 'Tune',
                value: v.tune,
                min: -24.0,
                max: 24.0,
                defaultValue: 0.0,
                decimals: 2,
                fineStep: 0.01,
                coarseStep: 0.5,
                valueText: v.tuneLabel,
                onChanged: (val) {
                  final raw = ((val * 100).round() + 2400).clamp(0, 4800);
                  studio.updateActiveVoice(
                    v.copyWith(tune: val),
                    sysexOffset: 0x08,
                    sysexData: <int>[(raw >> 7) & 0x7F, raw & 0x7F],
                    description: '$targetLabel Tune',
                  );
                },
              ),
              RotaryKnob(
                label: 'Pan',
                value: v.pan.toDouble(),
                min: -64,
                max: 63,
                defaultValue: 0,
                valueText: v.panLabel,
                onChanged: (val) {
                  final p = val.round();
                  studio.updateActiveVoice(
                    v.copyWith(pan: p),
                    sysexOffset: 0x04,
                    sysexData: <int>[(p + 64).clamp(0, 127)],
                    description: '$targetLabel Pan',
                  );
                },
              ),
              RotaryKnob(
                label: 'Filter',
                value: v.filter.toDouble(),
                min: -64,
                max: 63,
                defaultValue: 0,
                valueText: '${v.filter >= 0 ? '+' : ''}${v.filter}',
                onChanged: (val) {
                  final f = val.round();
                  studio.updateActiveVoice(
                    v.copyWith(filter: f),
                    sysexOffset: 0x0C,
                    sysexData: <int>[(f + 64).clamp(0, 127)],
                    description: '$targetLabel Filter',
                  );
                },
              ),
              RotaryKnob(
                label: 'Q (Res)',
                value: v.q.toDouble(),
                min: -64,
                max: 63,
                defaultValue: 0,
                valueText: '${v.q >= 0 ? '+' : ''}${v.q}',
                onChanged: (val) {
                  final q = val.round();
                  studio.updateActiveVoice(
                    v.copyWith(q: q),
                    sysexOffset: 0x0D,
                    sysexData: <int>[(q + 64).clamp(0, 127)],
                    description: '$targetLabel Q',
                  );
                },
              ),
              RotaryKnob(
                label: 'Attack',
                value: v.attack.toDouble(),
                min: -64,
                max: 63,
                defaultValue: 0,
                valueText: '${v.attack >= 0 ? '+' : ''}${v.attack}',
                onChanged: (val) {
                  final a = val.round();
                  studio.updateActiveVoice(
                    v.copyWith(attack: a),
                    sysexOffset: 0x0E,
                    sysexData: <int>[(a + 64).clamp(0, 127)],
                    description: '$targetLabel Attack',
                  );
                },
              ),
              RotaryKnob(
                label: 'Decay',
                value: v.decay.toDouble(),
                min: -64,
                max: 63,
                defaultValue: 0,
                valueText: '${v.decay >= 0 ? '+' : ''}${v.decay}',
                onChanged: (val) {
                  final d = val.round();
                  studio.updateActiveVoice(
                    v.copyWith(decay: d),
                    sysexOffset: 0x0F,
                    sysexData: <int>[(d + 64).clamp(0, 127)],
                    description: '$targetLabel Decay',
                  );
                },
              ),
              RotaryKnob(
                label: 'Release',
                value: v.release.toDouble(),
                min: -64,
                max: 63,
                defaultValue: 0,
                valueText: '${v.release >= 0 ? '+' : ''}${v.release}',
                onChanged: (val) {
                  final r = val.round();
                  studio.updateActiveVoice(
                    v.copyWith(release: r),
                    sysexOffset: 0x10,
                    sysexData: <int>[(r + 64).clamp(0, 127)],
                    description: '$targetLabel Release',
                  );
                },
              ),
              RotaryKnob(
                label: 'VarSend',
                value: v.varSend.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 0,
                onChanged: (val) {
                  final x = val.round();
                  studio.updateActiveVoice(
                    v.copyWith(varSend: x),
                    sysexOffset: 0x07,
                    sysexData: <int>[x],
                    description: '$targetLabel VarSend',
                  );
                },
              ),
              RotaryKnob(
                label: 'ChoSend',
                value: v.choSend.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 0,
                onChanged: (val) {
                  final x = val.round();
                  studio.updateActiveVoice(
                    v.copyWith(choSend: x),
                    sysexOffset: 0x06,
                    sysexData: <int>[x],
                    description: '$targetLabel ChoSend',
                  );
                },
              ),
              RotaryKnob(
                label: 'RevSend',
                value: v.revSend.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 40,
                onChanged: (val) {
                  final x = val.round();
                  studio.updateActiveVoice(
                    v.copyWith(revSend: x),
                    sysexOffset: 0x05,
                    sysexData: <int>[x],
                    description: '$targetLabel RevSend',
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Kit > MIDI (Compact 2-3 Column Layout)
  // -------------------------------------------------------------------------
  Widget _buildMidi(Dtx700StudioController studio) {
    final sw = studio.kitMidiTgSw;
    final o = studio.kitMidiOther;

    return SectionCard(
      title: 'Kit · MIDI',
      subtitle: 'Pad MIDI assignment, TG/MIDI routing switches & CC/PC output',
      icon: Icons.cable_outlined,
      trailing: SegmentedButton<int>(
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: const <ButtonSegment<int>>[
          ButtonSegment<int>(value: 0, label: Text('Assign')),
          ButtonSegment<int>(value: 1, label: Text('TG/MIDI Sw')),
          ButtonSegment<int>(value: 2, label: Text('Other')),
        ],
        selected: <int>{_midiSub},
        onSelectionChanged: (s) => setState(() => _midiSub = s.first),
      ),
      child: switch (_midiSub) {
        0 => MidiAssignPanel(
            studio: studio,
            embedded: true,
          ),
        1 => CompactParamGrid(
            children: <Widget>[
              ParamSwitchTile(
                label: 'TG Switch',
                subtitle: 'Route triggers to internal DTX700 Tone Generator',
                value: sw.tgSwitch,
                onChanged: (v) => studio.mutateParam(
                  () => sw.tgSwitch = v,
                  addrHi: 0x11,
                  addrMid: studio.selectedZone.padNumber,
                  addrLo: 0x10,
                  data: <int>[v ? 1 : 0],
                  description: 'TG Switch',
                ),
              ),
              ParamSwitchTile(
                label: 'MIDI Switch',
                subtitle: 'Transmit triggers to MIDI OUT / USB-MIDI',
                value: sw.midiSwitch,
                onChanged: (v) => studio.mutateParam(
                  () => sw.midiSwitch = v,
                  addrHi: 0x11,
                  addrMid: studio.selectedZone.padNumber,
                  addrLo: 0x11,
                  data: <int>[v ? 1 : 0],
                  description: 'MIDI Switch',
                ),
              ),
            ],
          ),
        _ => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ParamSwitchTile(
                label: 'Transmit',
                value: o.transmit,
                onChanged: (v) => studio.mutateParam(() => o.transmit = v),
              ),
              CompactParamGrid(
                children: <Widget>[
                  StudioFader(
                    label: 'Volume',
                    value: o.volume.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 100,
                    onChanged: (v) =>
                        studio.mutateParam(() => o.volume = v.round()),
                  ),
                  ParamSliderRow(
                    label: 'MSB',
                    valueText: '${o.msb}',
                    value: o.msb.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 127,
                    onChanged: (v) =>
                        studio.mutateParam(() => o.msb = v.round()),
                  ),
                  ParamSliderRow(
                    label: 'LSB',
                    valueText: '${o.lsb}',
                    value: o.lsb.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 0,
                    onChanged: (v) =>
                        studio.mutateParam(() => o.lsb = v.round()),
                  ),
                  ParamSliderRow(
                    label: 'PC',
                    valueText: '${o.pc}',
                    value: o.pc.toDouble(),
                    min: 1,
                    max: 128,
                    defaultValue: 1,
                    onChanged: (v) =>
                        studio.mutateParam(() => o.pc = v.round()),
                  ),
                  ParamSliderRow(
                    label: 'CC No',
                    valueText: 'CC #${o.ccNo}',
                    value: o.ccNo.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 1,
                    onChanged: (v) =>
                        studio.mutateParam(() => o.ccNo = v.round()),
                  ),
                  ParamSliderRow(
                    label: 'CC Val',
                    valueText: '${o.ccVal}',
                    value: o.ccVal.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 64,
                    onChanged: (v) =>
                        studio.mutateParam(() => o.ccVal = v.round()),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 12,
                children: <Widget>[
                  RotaryKnob(
                    label: 'Pan',
                    value: o.pan.toDouble(),
                    min: -64,
                    max: 63,
                    defaultValue: 0,
                    valueText: o.pan == 0
                        ? 'Center'
                        : (o.pan < 0 ? 'L${-o.pan}' : 'R${o.pan}'),
                    onChanged: (v) =>
                        studio.mutateParam(() => o.pan = v.round()),
                  ),
                  RotaryKnob(
                    label: 'VarSend',
                    value: o.varSend.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 0,
                    onChanged: (v) =>
                        studio.mutateParam(() => o.varSend = v.round()),
                  ),
                  RotaryKnob(
                    label: 'ChoSend',
                    value: o.choSend.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 0,
                    onChanged: (v) =>
                        studio.mutateParam(() => o.choSend = v.round()),
                  ),
                  RotaryKnob(
                    label: 'RevSend',
                    value: o.revSend.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 40,
                    onChanged: (v) =>
                        studio.mutateParam(() => o.revSend = v.round()),
                  ),
                ],
              ),
            ],
          ),
      },
    );
  }

  // -------------------------------------------------------------------------
  // Kit > Effect (Mixer with Vertical Faders + Rotary Knobs)
  // -------------------------------------------------------------------------
  Widget _buildEffect(Dtx700StudioController studio) {
    final m = studio.kitEffectMixer;
    final t = studio.kitEffectTypes;

    final varEffects = kDtxVariationEffects;
    final varTypes = varEffects.map((e) => e.name).toList(growable: false);
    final chorusTypes =
        kDtxChorusEffects.map((e) => e.name).toList(growable: false);
    final reverbTypes =
        kDtxReverbEffects.map((e) => e.name).toList(growable: false);

    final safeVarCat = kDtxEffectCategories.contains(t.varCategory)
        ? t.varCategory
        : kDtxEffectCategories[1];
    final safeVarType =
        varTypes.contains(t.varType) ? t.varType : varTypes.first;
    final safeChoType =
        chorusTypes.contains(t.chorusType) ? t.chorusType : chorusTypes.first;
    final safeRevType =
        reverbTypes.contains(t.reverbType) ? t.reverbType : reverbTypes.first;

    Widget specChips(String effectName) {
      final entry = findDtxEffectType(effectName);
      if (entry.parameters.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Wrap(
          spacing: 8,
          runSpacing: 6,
          children: <Widget>[
            for (final p in entry.parameters)
              InfoChip(label: p.name, value: p.range),
          ],
        ),
      );
    }

    return SectionCard(
      title: 'Kit · Effect',
      subtitle: 'Effect return mixer faders, send knobs & DSP types',
      icon: Icons.auto_awesome_outlined,
      trailing: SegmentedButton<int>(
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: const <ButtonSegment<int>>[
          ButtonSegment<int>(value: 0, label: Text('Mixer')),
          ButtonSegment<int>(value: 1, label: Text('Variation')),
          ButtonSegment<int>(value: 2, label: Text('Chorus')),
          ButtonSegment<int>(value: 3, label: Text('Reverb')),
        ],
        selected: <int>{_effectSub},
        onSelectionChanged: (s) => setState(() => _effectSub = s.first),
      ),
      child: switch (_effectSub) {
        0 => Wrap(
            spacing: 16,
            runSpacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              // Vertical Return Faders
              StudioFader(
                label: 'VarRet',
                value: m.varReturn.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 64,
                vertical: true,
                onChanged: (v) => studio.mutateParam(
                  () => m.varReturn = v.round(),
                  addrHi: 0x14,
                  addrMid: 0x40,
                  addrLo: 0x00,
                  data: <int>[v.round()],
                  description: 'VarReturn',
                ),
              ),
              StudioFader(
                label: 'ChoRet',
                value: m.choReturn.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 64,
                vertical: true,
                onChanged: (v) => studio.mutateParam(
                  () => m.choReturn = v.round(),
                  addrHi: 0x14,
                  addrMid: 0x30,
                  addrLo: 0x00,
                  data: <int>[v.round()],
                  description: 'ChoReturn',
                ),
              ),
              StudioFader(
                label: 'RevRet',
                value: m.revReturn.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 64,
                vertical: true,
                onChanged: (v) => studio.mutateParam(
                  () => m.revReturn = v.round(),
                  addrHi: 0x14,
                  addrMid: 0x20,
                  addrLo: 0x00,
                  data: <int>[v.round()],
                  description: 'RevReturn',
                ),
              ),
              // Pan & Cross-Send Rotary Knobs
              RotaryKnob(
                label: 'VarPan',
                value: m.varPan.toDouble(),
                min: -64,
                max: 63,
                defaultValue: 0,
                valueText: m.varPan == 0
                    ? 'C'
                    : (m.varPan < 0 ? 'L${-m.varPan}' : 'R${m.varPan}'),
                onChanged: (v) =>
                    studio.mutateParam(() => m.varPan = v.round()),
              ),
              RotaryKnob(
                label: 'VarToRev',
                value: m.varToRev.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 0,
                onChanged: (v) =>
                    studio.mutateParam(() => m.varToRev = v.round()),
              ),
              RotaryKnob(
                label: 'VarToCho',
                value: m.varToCho.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 0,
                onChanged: (v) =>
                    studio.mutateParam(() => m.varToCho = v.round()),
              ),
              RotaryKnob(
                label: 'ChoSend',
                value: m.choSend.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 0,
                onChanged: (v) =>
                    studio.mutateParam(() => m.choSend = v.round()),
              ),
              RotaryKnob(
                label: 'ChoPan',
                value: m.choPan.toDouble(),
                min: -64,
                max: 63,
                defaultValue: 0,
                valueText: m.choPan == 0
                    ? 'C'
                    : (m.choPan < 0 ? 'L${-m.choPan}' : 'R${m.choPan}'),
                onChanged: (v) =>
                    studio.mutateParam(() => m.choPan = v.round()),
              ),
              RotaryKnob(
                label: 'ChoToRev',
                value: m.choToRev.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 0,
                onChanged: (v) =>
                    studio.mutateParam(() => m.choToRev = v.round()),
              ),
              RotaryKnob(
                label: 'RevSend',
                value: m.revSend.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 40,
                onChanged: (v) =>
                    studio.mutateParam(() => m.revSend = v.round()),
              ),
              RotaryKnob(
                label: 'RevPan',
                value: m.revPan.toDouble(),
                min: -64,
                max: 63,
                defaultValue: 0,
                valueText: m.revPan == 0
                    ? 'C'
                    : (m.revPan < 0 ? 'L${-m.revPan}' : 'R${m.revPan}'),
                onChanged: (v) =>
                    studio.mutateParam(() => m.revPan = v.round()),
              ),
            ],
          ),
        1 => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: <Widget>[
                  ParamDropdownRow<String>(
                    label: 'Category',
                    value: safeVarCat,
                    items: kDtxEffectCategories,
                    width: 140,
                    onChanged: (v) =>
                        studio.mutateParam(() => t.varCategory = v),
                  ),
                  ParamDropdownRow<String>(
                    label: 'Variation Type (Official Effect List)',
                    value: safeVarType,
                    items: varTypes,
                    itemLabel: (name) {
                      final e = findDtxEffectType(name);
                      return '[${e.category}] ${e.name}';
                    },
                    width: 245,
                    onChanged: (v) => studio.mutateParam(
                      () {
                        t.varType = v;
                        t.varCategory = findDtxEffectType(v).category;
                      },
                      addrHi: 0x14,
                      addrMid: 0x40,
                      addrLo: 0x02,
                      data: <int>[varTypes.indexOf(v).clamp(0, 127)],
                      description: 'Variation Type ($v)',
                    ),
                  ),
                ],
              ),
              specChips(safeVarType),
            ],
          ),
        2 => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ParamDropdownRow<String>(
                label: 'Chorus Type (Official Effect List)',
                value: safeChoType,
                items: chorusTypes,
                width: 240,
                onChanged: (v) => studio.mutateParam(
                  () => t.chorusType = v,
                  addrHi: 0x14,
                  addrMid: 0x30,
                  addrLo: 0x02,
                  data: <int>[chorusTypes.indexOf(v).clamp(0, 127)],
                  description: 'Chorus Type ($v)',
                ),
              ),
              specChips(safeChoType),
            ],
          ),
        _ => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ParamDropdownRow<String>(
                label: 'Reverb Type (Official Effect List)',
                value: safeRevType,
                items: reverbTypes,
                width: 240,
                onChanged: (v) => studio.mutateParam(
                  () => t.reverbType = v,
                  addrHi: 0x14,
                  addrMid: 0x20,
                  addrLo: 0x02,
                  data: <int>[reverbTypes.indexOf(v).clamp(0, 127)],
                  description: 'Reverb Type ($v)',
                ),
              ),
              specChips(safeRevType),
            ],
          ),
      },
    );
  }

  // -------------------------------------------------------------------------
  // Kit > EQ — Interactive 5-Band Parametric Master EQ Graph + Table + 4-Band Kit EQ
  // -------------------------------------------------------------------------
  Widget _buildEq4Band(Dtx700StudioController studio) {
    final eq = studio.kitEq;
    return Column(
      children: <Widget>[
        SectionCard(
          title: 'Master EQ · 5-Band Parametric Graph & Table',
          subtitle:
              'Real-time 5-band frequency response (+12 to -12 dB · 20Hz to 20kHz) + Low/Low-Mid/Mid/High-Mid/High table',
          icon: Icons.show_chart,
          child: ParametricEq5BandWidget(studio: studio),
        ),
        SectionCard(
          title: 'Kit · 4-Band EQ',
          subtitle: 'Compact side-by-side 4-band parametric kit equalizer',
          icon: Icons.equalizer,
          child: CompactParamGrid(
        minColumnWidth: 230,
        children: <Widget>[
          _EqBandBox(
            title: 'Low Band',
            knobs: <Widget>[
              RotaryKnob(
                label: 'LowGain',
                value: eq.lowGain.toDouble(),
                min: -12,
                max: 12,
                defaultValue: 0,
                valueText: '${eq.lowGain >= 0 ? '+' : ''}${eq.lowGain} dB',
                onChanged: (v) => studio.mutateParam(
                  () => eq.lowGain = v.round(),
                  addrHi: 0x14,
                  addrMid: 0x50,
                  addrLo: 0x00,
                  data: <int>[v.round() + 64],
                  description: 'Kit EQ LowGain',
                ),
              ),
              RotaryKnob(
                label: 'LowFreq',
                value: eq.lowFreq.toDouble(),
                min: 32,
                max: 2000,
                defaultValue: 80,
                valueText: '${eq.lowFreq} Hz',
                onChanged: (v) =>
                    studio.mutateParam(() => eq.lowFreq = v.round()),
              ),
              RotaryKnob(
                label: 'LowQ',
                value: eq.lowQ,
                min: 0.1,
                max: 12.0,
                defaultValue: 1.0,
                decimals: 1,
                onChanged: (v) => studio.mutateParam(() => eq.lowQ = v),
              ),
            ],
            footer: ParamDropdownRow<String>(
              label: 'LowShape',
              value: eq.lowShape,
              items: const <String>['Shelving', 'Peaking'],
              width: 180,
              onChanged: (v) => studio.mutateParam(() => eq.lowShape = v),
            ),
          ),
          _EqBandBox(
            title: 'Low-Mid Band',
            knobs: <Widget>[
              RotaryKnob(
                label: 'LM Gain',
                value: eq.lowMidGain.toDouble(),
                min: -12,
                max: 12,
                defaultValue: 0,
                valueText:
                    '${eq.lowMidGain >= 0 ? '+' : ''}${eq.lowMidGain} dB',
                onChanged: (v) => studio.mutateParam(
                  () => eq.lowMidGain = v.round(),
                  addrHi: 0x14,
                  addrMid: 0x50,
                  addrLo: 0x04,
                  data: <int>[v.round() + 64],
                  description: 'Kit EQ LowMidGain',
                ),
              ),
              RotaryKnob(
                label: 'LM Freq',
                value: eq.lowMidFreq.toDouble(),
                min: 100,
                max: 10000,
                defaultValue: 400,
                valueText: '${eq.lowMidFreq} Hz',
                onChanged: (v) =>
                    studio.mutateParam(() => eq.lowMidFreq = v.round()),
              ),
              RotaryKnob(
                label: 'LM Q',
                value: eq.lowMidQ,
                min: 0.1,
                max: 12.0,
                defaultValue: 1.0,
                decimals: 1,
                onChanged: (v) => studio.mutateParam(() => eq.lowMidQ = v),
              ),
            ],
          ),
          _EqBandBox(
            title: 'High-Mid Band',
            knobs: <Widget>[
              RotaryKnob(
                label: 'HM Gain',
                value: eq.highMidGain.toDouble(),
                min: -12,
                max: 12,
                defaultValue: 0,
                valueText:
                    '${eq.highMidGain >= 0 ? '+' : ''}${eq.highMidGain} dB',
                onChanged: (v) => studio.mutateParam(
                  () => eq.highMidGain = v.round(),
                  addrHi: 0x14,
                  addrMid: 0x50,
                  addrLo: 0x08,
                  data: <int>[v.round() + 64],
                  description: 'Kit EQ HighMidGain',
                ),
              ),
              RotaryKnob(
                label: 'HM Freq',
                value: eq.highMidFreq.toDouble(),
                min: 100,
                max: 10000,
                defaultValue: 2500,
                valueText: '${eq.highMidFreq} Hz',
                onChanged: (v) =>
                    studio.mutateParam(() => eq.highMidFreq = v.round()),
              ),
              RotaryKnob(
                label: 'HM Q',
                value: eq.highMidQ,
                min: 0.1,
                max: 12.0,
                defaultValue: 1.0,
                decimals: 1,
                onChanged: (v) => studio.mutateParam(() => eq.highMidQ = v),
              ),
            ],
          ),
          _EqBandBox(
            title: 'High Band',
            knobs: <Widget>[
              RotaryKnob(
                label: 'HighGain',
                value: eq.highGain.toDouble(),
                min: -12,
                max: 12,
                defaultValue: 0,
                valueText: '${eq.highGain >= 0 ? '+' : ''}${eq.highGain} dB',
                onChanged: (v) => studio.mutateParam(
                  () => eq.highGain = v.round(),
                  addrHi: 0x14,
                  addrMid: 0x50,
                  addrLo: 0x0C,
                  data: <int>[v.round() + 64],
                  description: 'Kit EQ HighGain',
                ),
              ),
              RotaryKnob(
                label: 'HighFreq',
                value: eq.highFreq.toDouble(),
                min: 500,
                max: 16000,
                defaultValue: 8000,
                valueText: '${eq.highFreq} Hz',
                onChanged: (v) =>
                    studio.mutateParam(() => eq.highFreq = v.round()),
              ),
              RotaryKnob(
                label: 'HighQ',
                value: eq.highQ,
                min: 0.1,
                max: 12.0,
                defaultValue: 1.0,
                decimals: 1,
                onChanged: (v) => studio.mutateParam(() => eq.highQ = v),
              ),
            ],
            footer: ParamDropdownRow<String>(
              label: 'HighShape',
              value: eq.highShape,
              items: const <String>['Shelving', 'Peaking'],
              width: 180,
              onChanged: (v) => studio.mutateParam(() => eq.highShape = v),
            ),
          ),
        ],
      ),
    ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Kit > Pad (Compact)
  // -------------------------------------------------------------------------
  Widget _buildPad(Dtx700StudioController studio) {
    final p = studio.kitPadCtrl;
    return SectionCard(
      title: 'Kit · Pad',
      subtitle: 'Pad controller, Hi-Hat pedal function, and Snare wire realism',
      icon: Icons.album_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              ParamDropdownRow<String>(
                label: 'PadCtrlType',
                value: p.padCtrlType,
                items: const <String>['Normal', 'Tuning', 'Snare', 'Tempo'],
                width: 160,
                onChanged: (v) => studio.mutateParam(() => p.padCtrlType = v),
              ),
              ParamDropdownRow<String>(
                label: 'HH Func',
                value: p.hhFunc,
                items: const <String>['Hi-Hat', 'Kick', 'CC'],
                width: 150,
                onChanged: (v) => studio.mutateParam(() => p.hhFunc = v),
              ),
              ParamDropdownRow<String>(
                label: 'HH MIDI Type',
                value: p.hhMidiType,
                items: const <String>['CC4 (Foot)', 'CC1 (Mod)', 'Off'],
                width: 160,
                onChanged: (v) => studio.mutateParam(() => p.hhMidiType = v),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ParamSwitchTile(
            label: 'SnareOn/Off',
            subtitle: 'Engage or disengage snare wires (strainer)',
            value: p.snareOnOff,
            onChanged: (v) => studio.mutateParam(
              () => p.snareOnOff = v,
              addrHi: 0x14,
              addrMid: 0x10,
              addrLo: 0x02,
              data: <int>[v ? 1 : 0],
              description: 'Snare On/Off',
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 12,
            children: <Widget>[
              RotaryKnob(
                label: 'HH MIDI Ch',
                value: p.hhMidiCh.toDouble(),
                min: 1,
                max: 16,
                defaultValue: 10,
                valueText: 'Ch ${p.hhMidiCh}',
                onChanged: (v) =>
                    studio.mutateParam(() => p.hhMidiCh = v.round()),
              ),
              RotaryKnob(
                label: 'SnaresAdj',
                value: p.snaresAdjust.toDouble(),
                min: -64,
                max: 63,
                defaultValue: 0,
                valueText:
                    '${p.snaresAdjust >= 0 ? '+' : ''}${p.snaresAdjust}',
                onChanged: (v) => studio.mutateParam(
                  () => p.snaresAdjust = v.round(),
                  addrHi: 0x14,
                  addrMid: 0x10,
                  addrLo: 0x03,
                  data: <int>[v.round() + 64],
                  description: 'SnaresAdjust',
                ),
              ),
              RotaryKnob(
                label: 'SnareBuzz',
                value: p.snareBuzz.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 20,
                onChanged: (v) => studio.mutateParam(
                  () => p.snareBuzz = v.round(),
                  addrHi: 0x14,
                  addrMid: 0x10,
                  addrLo: 0x04,
                  data: <int>[v.round()],
                  description: 'SnareBuzz',
                ),
              ),
              RotaryKnob(
                label: 'Resonance',
                value: p.resonanceLevel.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 25,
                onChanged: (v) => studio.mutateParam(
                  () => p.resonanceLevel = v.round(),
                  addrHi: 0x14,
                  addrMid: 0x10,
                  addrLo: 0x05,
                  data: <int>[v.round()],
                  description: 'ResonanceLevel',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Kit > Job
  // -------------------------------------------------------------------------
  Widget _buildJob(Dtx700StudioController studio) {
    final zoneIds = kAll36PadZones.map((z) => z.id).toList(growable: false);
    final kitCount = studio.container?.records.length ?? 60;
    final kitIndices = List<int>.generate(kitCount.clamp(1, 60), (i) => i);

    return SectionCard(
      title: 'Kit · Job',
      subtitle: 'Copy, exchange, or clear pads and kits',
      icon: Icons.build_outlined,
      child: CompactParamGrid(
        minColumnWidth: 320,
        children: <Widget>[
          _JobBlock(
            title: 'CopyPad',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                ParamDropdownRow<String>(
                  label: 'Pad 1',
                  value: _copyPad1,
                  items: zoneIds,
                  width: 135,
                  onChanged: (v) => setState(() => _copyPad1 = v),
                ),
                ParamDropdownRow<String>(
                  label: 'Pad 2',
                  value: _copyPad2,
                  items: zoneIds,
                  width: 135,
                  onChanged: (v) => setState(() => _copyPad2 = v),
                ),
                FilledButton.tonal(
                  onPressed: () =>
                      _snack(studio.jobCopyPad(_copyPad1, _copyPad2)),
                  child: const Text('CopyPad'),
                ),
              ],
            ),
          ),
          _JobBlock(
            title: 'ExchgPad',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                ParamDropdownRow<String>(
                  label: 'Pad 1',
                  value: _exchgPad1,
                  items: zoneIds,
                  width: 135,
                  onChanged: (v) => setState(() => _exchgPad1 = v),
                ),
                ParamDropdownRow<String>(
                  label: 'Pad 2',
                  value: _exchgPad2,
                  items: zoneIds,
                  width: 135,
                  onChanged: (v) => setState(() => _exchgPad2 = v),
                ),
                FilledButton.tonal(
                  onPressed: () =>
                      _snack(studio.jobExchangePad(_exchgPad1, _exchgPad2)),
                  child: const Text('ExchgPad'),
                ),
              ],
            ),
          ),
          _JobBlock(
            title: 'CopyKit',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                ParamDropdownRow<String>(
                  label: 'Bank',
                  value: _copyKitBank,
                  items: const <String>['User', 'Preset'],
                  width: 120,
                  onChanged: (v) => setState(() => _copyKitBank = v),
                ),
                ParamDropdownRow<int>(
                  label: 'Number',
                  value: _copyKitNum.clamp(0, kitIndices.length - 1),
                  items: kitIndices,
                  itemLabel: formatKitNumber,
                  width: 120,
                  onChanged: (v) => setState(() => _copyKitNum = v),
                ),
                FilledButton.tonal(
                  onPressed: () => _snack(
                    studio.jobCopyKit(
                      _copyKitNum,
                      studio.selectedKitIndex < 0 ? 0 : studio.selectedKitIndex,
                    ),
                  ),
                  child: const Text('CopyKit'),
                ),
              ],
            ),
          ),
          _JobBlock(
            title: 'ExchgKit',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                ParamDropdownRow<int>(
                  label: 'Kit 1',
                  value: _exchgKit1.clamp(0, kitIndices.length - 1),
                  items: kitIndices,
                  itemLabel: formatKitNumber,
                  width: 120,
                  onChanged: (v) => setState(() => _exchgKit1 = v),
                ),
                ParamDropdownRow<int>(
                  label: 'Kit 2',
                  value: _exchgKit2.clamp(0, kitIndices.length - 1),
                  items: kitIndices,
                  itemLabel: formatKitNumber,
                  width: 120,
                  onChanged: (v) => setState(() => _exchgKit2 = v),
                ),
                FilledButton.tonal(
                  onPressed: () =>
                      _snack(studio.jobExchangeKit(_exchgKit1, _exchgKit2)),
                  child: const Text('ExchgKit'),
                ),
              ],
            ),
          ),
          _JobBlock(
            title: 'ClearPad & ClearKit',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                ParamDropdownRow<String>(
                  label: 'Pad',
                  value: _clearPadId,
                  items: zoneIds,
                  width: 135,
                  onChanged: (v) => setState(() => _clearPadId = v),
                ),
                OutlinedButton(
                  onPressed: () => _snack(studio.jobClearPad(_clearPadId)),
                  child: const Text('ClearPad'),
                ),
                OutlinedButton(
                  onPressed: () => _snack(studio.jobClearActiveKit()),
                  child: const Text('ClearKit'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EqBandBox extends StatelessWidget {
  const _EqBandBox({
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
          Wrap(
            spacing: 6,
            runSpacing: 8,
            children: knobs,
          ),
          if (footer != null) ...<Widget>[
            const SizedBox(height: 10),
            footer!,
          ],
        ],
      ),
    );
  }
}

class _JobBlock extends StatelessWidget {
  const _JobBlock({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.4),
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
          child,
        ],
      ),
    );
  }
}
