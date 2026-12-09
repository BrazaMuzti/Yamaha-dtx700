// Authentic Yamaha DTX700 `Kit -> Voice` & Insertion Effect Editor
// Shown inside `Kit Edit -> Edit Kit -> Individual Pad -> Effect / Voice`:
//   - Tab 1: `EG & Filter` — Attack (CC#73), Decay (CC#75), Release (CC#72),
//                            Filter Cutoff (CC#74), Filter Q / Resonance (CC#71)
//                            + real-time ADSR & Filter Contour visualizer
//   - Tab 2: `Effect Send` — VarSend (CC#94), ChoSend (CC#93), RevSend (CC#91)
//   - Tab 3: `Play Mode & Slider` — Mono/Poly, AltGroup (off, 1–15),
//                                   Slider Select (off, Volume, Tuning, Decay,
//                                   Filter, Q, VarSend, ChoSend, RevSend, Pan)
//   - Tab 4: `Insertion / Variation` — Official DTX700 Variation Effect Type
//                                      list + Depth knob + Live Effect Params
//
// Strictly authentic to the physical Yamaha DTX700 hardware architecture:
// NO fake Per-Pad EQ, NO fake Transient Shaper, NO fake Per-Pad Compressor!

import 'dart:math' as math;

import 'package:dtx700_app/core/dtx700_data_list.dart';
import 'package:dtx700_app/kit_model.dart';
import 'package:flutter/material.dart';

import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';
import 'rotary_controls.dart';

class PadEffectPage extends StatefulWidget {
  const PadEffectPage({super.key, required this.studio});

  final Dtx700StudioController studio;

  @override
  State<PadEffectPage> createState() => _PadEffectPageState();
}

class _PadEffectPageState extends State<PadEffectPage> {
  int _tab = 0; // 0=EG & Filter, 1=Effect Send, 2=Play Mode & Slider, 3=Insertion

  static String _fmtSigned(int v) => v > 0 ? '+$v' : '$v';

  static const ButtonStyle _microSegStyle = ButtonStyle(
    visualDensity: VisualDensity(horizontal: -4, vertical: -4),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    minimumSize: WidgetStatePropertyAll<Size>(Size(0, 26)),
    padding: WidgetStatePropertyAll<EdgeInsets>(
      EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final studio = widget.studio;
        final zone = studio.selectedZone;
        final voice = studio.activeVoiceParams;
        final layerLetter =
            const <String>['A', 'B', 'C', 'D'][studio.activeLayerIndex.clamp(0, 3)];
        final fx = studio.activePadEffect;
        const accent = DtxTouchColors.accentKitEdit;

        final sz = MediaQuery.sizeOf(context);
        final isLandscape = sz.width > sz.height && sz.width >= 600;
        final isCompactLandscape = isLandscape && sz.height < 620;

        final layerSeg = SegmentedButton<int>(
          key: const Key('voice_effect_layer_selector'),
          showSelectedIcon: false,
          style: _microSegStyle,
          segments: const <ButtonSegment<int>>[
            ButtonSegment<int>(
              value: 0,
              label: Text('A', style: TextStyle(fontSize: 10)),
            ),
            ButtonSegment<int>(
              value: 1,
              label: Text('B', style: TextStyle(fontSize: 10)),
            ),
            ButtonSegment<int>(
              value: 2,
              label: Text('C', style: TextStyle(fontSize: 10)),
            ),
            ButtonSegment<int>(
              value: 3,
              label: Text('D', style: TextStyle(fontSize: 10)),
            ),
          ],
          selected: <int>{studio.activeLayerIndex},
          onSelectionChanged: (s) => studio.selectVoiceLayer(s.first),
        );

        final tabsSeg = SegmentedButton<int>(
          key: const Key('voice_effect_tabs_selector'),
          showSelectedIcon: false,
          style: _microSegStyle,
          segments: const <ButtonSegment<int>>[
            ButtonSegment<int>(
              value: 0,
              label: Text(
                'EG & Filter',
                key: Key('voice_tab_eg_filter'),
                style: TextStyle(fontSize: 10),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ButtonSegment<int>(
              value: 1,
              label: Text(
                'Effect Send',
                key: Key('voice_tab_effect_send'),
                style: TextStyle(fontSize: 10),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ButtonSegment<int>(
              value: 2,
              label: Text(
                'Play Mode & Slider',
                key: Key('voice_tab_play_mode'),
                style: TextStyle(fontSize: 10),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ButtonSegment<int>(
              value: 3,
              label: Text(
                'Insertion / Variation',
                key: Key('voice_tab_insertion'),
                style: TextStyle(fontSize: 10),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
          selected: <int>{_tab},
          onSelectionChanged: (s) => setState(() => _tab = s.first),
        );

        final hitBtn = OutlinedButton.icon(
          onPressed: () => studio.triggerPadZone(zone, 110),
          style: OutlinedButton.styleFrom(
            visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          ),
          icon: const Icon(Icons.volume_up_rounded, size: 13),
          label: const Text('Hit', style: TextStyle(fontSize: 10)),
        );

        return Column(
          children: <Widget>[
            // Point 3: Single-row unified header on Landscape; 1-row Title+Layer + sub-tabs on Portrait
            Container(
              padding: EdgeInsets.fromLTRB(
                8,
                isCompactLandscape ? 4 : 5,
                8,
                isCompactLandscape ? 4 : 5,
              ),
              decoration: BoxDecoration(
                color: DtxTouchColors.surface,
                border: Border(
                  bottom: BorderSide(
                    color: DtxTouchColors.border.withValues(alpha: 0.7),
                  ),
                ),
              ),
              child: isLandscape
                  ? SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        key: const Key('voice_effect_landscape_single_header'),
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(Icons.tune_rounded, size: 14, color: accent),
                          const SizedBox(width: 4),
                          Text(
                            '${studio.padDisplayName(zone.id)} · N${studio.selectedMidiNote} ($layerLetter)',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                          const SizedBox(width: 6),
                          layerSeg,
                          const SizedBox(width: 6),
                          tabsSeg,
                          const SizedBox(width: 6),
                          hitBtn,
                        ],
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Row(
                          key: const Key('voice_effect_portrait_top_header'),
                          children: <Widget>[
                            const Icon(Icons.tune_rounded, size: 14, color: accent),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                '${studio.padDisplayName(zone.id)} · L$layerLetter (${voice.categoryName})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: accent,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            layerSeg,
                            const SizedBox(width: 4),
                            hitBtn,
                          ],
                        ),
                        const SizedBox(height: 4),
                        tabsSeg,
                      ],
                    ),
            ),

            // Tab 3 (Insertion / Variation) uses independent split scroll on Landscape
            if (_tab == 3)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                  child: _buildInsertion(
                    studio,
                    fx,
                    isLandscape: isLandscape,
                    isCompactLandscape: isCompactLandscape,
                  ),
                ),
              )
            else
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    8,
                    isCompactLandscape ? 5 : 7,
                    8,
                    12,
                  ),
                  children: <Widget>[
                    if (_tab == 0)
                      _buildEgAndFilter(
                        studio,
                        voice,
                        isPortrait: !isLandscape,
                        isCompactLandscape: isCompactLandscape,
                      ),
                    if (_tab == 1)
                      _buildEffectSend(
                        studio,
                        voice,
                        isCompact: !isLandscape || isCompactLandscape,
                      ),
                    if (_tab == 2)
                      _buildPlayModeAndSlider(
                        studio,
                        voice,
                        isCompact: !isLandscape || isCompactLandscape,
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  // -------------------------------------------------------------------------
  // TAB 1: EG & Filter (Split 2 Columns: Left = Amplifier EG, Right = Filter)
  // -------------------------------------------------------------------------
  Widget _buildEgAndFilter(
    Dtx700StudioController studio,
    DtxVoiceParams voice, {
    required bool isPortrait,
    required bool isCompactLandscape,
  }) {
    const accent = DtxTouchColors.accentKitEdit;
    final knobSize = isPortrait ? 44.0 : (isCompactLandscape ? 50.0 : 62.0);
    final barH = (isPortrait || isCompactLandscape) ? 28.0 : 34.0;

    final egCard = Container(
      padding: EdgeInsets.all(isPortrait ? 7 : 10),
      decoration: BoxDecoration(
        color: DtxTouchColors.surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: DtxTouchColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text(
            'Amplifier Envelope (EG)',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _VoiceKnobTile(
                    knobKey: const Key('voice_attack_knob'),
                    label: 'Attack',
                    ccTag: isPortrait ? 'CC#73' : 'CC#73 · 0x0E',
                    value: voice.attack,
                    accent: accent,
                    size: knobSize,
                    onChanged: (v) =>
                        studio.updateActiveVoiceEgFilter(attack: v),
                  ),
                ),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _VoiceKnobTile(
                    knobKey: const Key('voice_decay_knob'),
                    label: 'Decay',
                    ccTag: isPortrait ? 'CC#75' : 'CC#75 · 0x0F',
                    value: voice.decay,
                    accent: accent,
                    size: knobSize,
                    onChanged: (v) =>
                        studio.updateActiveVoiceEgFilter(decay: v),
                  ),
                ),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _VoiceKnobTile(
                    knobKey: const Key('voice_release_knob'),
                    label: 'Release',
                    ccTag: isPortrait ? 'CC#72' : 'CC#72 · 0x10',
                    value: voice.release,
                    accent: accent,
                    size: knobSize,
                    onChanged: (v) =>
                        studio.updateActiveVoiceEgFilter(release: v),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          DtxHorizontalBarControl(
            label: isPortrait ? 'Atk' : 'Attack (CC#73)',
            value: voice.attack.toDouble(),
            min: -64,
            max: 63,
            defaultValue: 0,
            height: barH,
            valueText: _fmtSigned(voice.attack),
            accentColor: accent,
            onChanged: (v) =>
                studio.updateActiveVoiceEgFilter(attack: v.round()),
          ),
          DtxHorizontalBarControl(
            label: isPortrait ? 'Dec' : 'Decay (CC#75)',
            value: voice.decay.toDouble(),
            min: -64,
            max: 63,
            defaultValue: 0,
            height: barH,
            valueText: _fmtSigned(voice.decay),
            accentColor: accent,
            onChanged: (v) =>
                studio.updateActiveVoiceEgFilter(decay: v.round()),
          ),
          DtxHorizontalBarControl(
            label: isPortrait ? 'Rel' : 'Release (CC#72)',
            value: voice.release.toDouble(),
            min: -64,
            max: 63,
            defaultValue: 0,
            height: barH,
            valueText: _fmtSigned(voice.release),
            accentColor: accent,
            onChanged: (v) =>
                studio.updateActiveVoiceEgFilter(release: v.round()),
          ),
        ],
      ),
    );

    final filterCard = Container(
      padding: EdgeInsets.all(isPortrait ? 7 : 10),
      decoration: BoxDecoration(
        color: DtxTouchColors.surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: DtxTouchColors.eqMid.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text(
            'Voice Filter',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: DtxTouchColors.eqMid,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _VoiceKnobTile(
                    knobKey: const Key('voice_filter_knob'),
                    label: 'Filter',
                    ccTag: isPortrait ? 'CC#74' : 'CC#74 · 0x0C',
                    value: voice.filter,
                    accent: DtxTouchColors.eqMid,
                    size: knobSize,
                    onChanged: (v) =>
                        studio.updateActiveVoiceEgFilter(filter: v),
                  ),
                ),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _VoiceKnobTile(
                    knobKey: const Key('voice_q_knob'),
                    label: 'Q',
                    ccTag: isPortrait ? 'CC#71' : 'CC#71 · 0x0D',
                    value: voice.q,
                    accent: DtxTouchColors.eqHighMid,
                    size: knobSize,
                    onChanged: (v) => studio.updateActiveVoiceEgFilter(q: v),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          DtxHorizontalBarControl(
            label: isPortrait ? 'Cutoff' : 'Filter Cutoff (CC#74)',
            value: voice.filter.toDouble(),
            min: -64,
            max: 63,
            defaultValue: 0,
            height: barH,
            valueText: _fmtSigned(voice.filter),
            accentColor: DtxTouchColors.eqMid,
            onChanged: (v) =>
                studio.updateActiveVoiceEgFilter(filter: v.round()),
          ),
          DtxHorizontalBarControl(
            label: isPortrait ? 'Q Res' : 'Q Resonance (CC#71)',
            value: voice.q.toDouble(),
            min: -64,
            max: 63,
            defaultValue: 0,
            height: barH,
            valueText: _fmtSigned(voice.q),
            accentColor: DtxTouchColors.eqHighMid,
            onChanged: (v) => studio.updateActiveVoiceEgFilter(q: v.round()),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Real-time ADSR Envelope + Filter Contour Graph
        Container(
          height: isCompactLandscape ? 82 : (isPortrait ? 96 : 132),
          decoration: BoxDecoration(
            color: const Color(0xFF16181D),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: DtxTouchColors.border),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: CustomPaint(
              key: const Key('voice_eg_filter_graph'),
              size: Size.infinite,
              painter: _VoiceEgFilterPainter(
                attack: voice.attack,
                decay: voice.decay,
                release: voice.release,
                filter: voice.filter,
                q: voice.q,
                accent: accent,
              ),
            ),
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: <Widget>[
            const Expanded(
              child: Text(
                'EG & Filter · SysEx 0x10 0x0C–0x10 + CC#71–75',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: DtxTouchColors.textSecondary,
                ),
              ),
            ),
            OutlinedButton.icon(
              key: const Key('voice_eg_filter_reset_btn'),
              onPressed: studio.resetActiveVoiceEgFilter,
              style: OutlinedButton.styleFrom(
                visualDensity:
                    const VisualDensity(horizontal: -3, vertical: -3),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              ),
              icon: const Icon(Icons.restart_alt, size: 13),
              label: const Text('Reset (0)', style: TextStyle(fontSize: 10)),
            ),
          ],
        ),
        const SizedBox(height: 6),

        // Point 3: Split 2 Columns (Left: Amplifier EG, Right: Voice Filter)
        Row(
          key: const Key('voice_eg_filter_split_row'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(flex: 6, child: egCard),
            const SizedBox(width: 6),
            Expanded(flex: 5, child: filterCard),
          ],
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // TAB 2: Effect Send (Compact 3-Column VarSend / ChoSend / RevSend — Point 4)
  // -------------------------------------------------------------------------
  Widget _buildEffectSend(
    Dtx700StudioController studio,
    DtxVoiceParams voice, {
    required bool isCompact,
  }) {
    final varName = studio.kitEffectTypes.varType;
    final choName = studio.kitEffectTypes.chorusType;
    final revName = studio.kitEffectTypes.reverbType;

    final cards = <Widget>[
      _EffectSendCard(
        cardKey: const Key('voice_varsend_card'),
        title: 'VarSend',
        subtitle: varName,
        ccBadge: isCompact ? 'CC#94' : 'CC#94 · 0x07',
        value: voice.varSend,
        accent: DtxTouchColors.eqHigh,
        compact: isCompact,
        onChanged: (v) => studio.updateActiveVoiceEffectSends(varSend: v),
      ),
      _EffectSendCard(
        cardKey: const Key('voice_chosend_card'),
        title: 'ChoSend',
        subtitle: choName,
        ccBadge: isCompact ? 'CC#93' : 'CC#93 · 0x06',
        value: voice.choSend,
        accent: DtxTouchColors.eqHighMid,
        compact: isCompact,
        onChanged: (v) => studio.updateActiveVoiceEffectSends(choSend: v),
      ),
      _EffectSendCard(
        cardKey: const Key('voice_revsend_card'),
        title: 'RevSend',
        subtitle: revName,
        ccBadge: isCompact ? 'CC#91' : 'CC#91 · 0x05',
        value: voice.revSend,
        accent: DtxTouchColors.accentKitEdit,
        compact: isCompact,
        onChanged: (v) => studio.updateActiveVoiceEffectSends(revSend: v),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Expanded(
              child: Text(
                'Per-Pad Sends · SysEx 0x10 0x05–0x07 + CC#91/93/94',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: DtxTouchColors.textSecondary,
                ),
              ),
            ),
            OutlinedButton.icon(
              key: const Key('voice_effect_send_reset_btn'),
              onPressed: studio.resetActiveVoiceEffectSends,
              style: OutlinedButton.styleFrom(
                visualDensity:
                    const VisualDensity(horizontal: -3, vertical: -3),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              ),
              icon: const Icon(Icons.restart_alt, size: 13),
              label: const Text('Reset Sends', style: TextStyle(fontSize: 10)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (var i = 0; i < cards.length; i++) ...<Widget>[
              Expanded(child: cards[i]),
              if (i < cards.length - 1) const SizedBox(width: 6),
            ],
          ],
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // TAB 3: Play Mode & Slider (Ultra-Compact Cards & Chips — Point 5)
  // -------------------------------------------------------------------------
  Widget _buildPlayModeAndSlider(
    Dtx700StudioController studio,
    DtxVoiceParams voice, {
    required bool isCompact,
  }) {
    const accent = DtxTouchColors.accentKitEdit;
    final sliderIdx =
        voice.sliderSelect.clamp(0, kDtxVoiceSliderSelectOptions.length - 1);
    final pad = isCompact ? 8.0 : 11.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // 1. Mono / Poly
        Container(
          padding: EdgeInsets.symmetric(horizontal: pad, vertical: 6),
          decoration: BoxDecoration(
            color: DtxTouchColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: DtxTouchColors.border),
          ),
          child: Row(
            children: <Widget>[
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Mono / Poly',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                    Text(
                      'Poly: tumpang tindih · Mono: potong suara sebelumnya (0x10 0x12)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.8,
                        color: DtxTouchColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              SegmentedButton<int>(
                key: const Key('voice_mono_poly_toggle'),
                showSelectedIcon: false,
                style: _microSegStyle,
                segments: const <ButtonSegment<int>>[
                  ButtonSegment<int>(
                    value: 0,
                    label: Text('Poly', style: TextStyle(fontSize: 10.5)),
                  ),
                  ButtonSegment<int>(
                    value: 1,
                    label: Text('Mono', style: TextStyle(fontSize: 10.5)),
                  ),
                ],
                selected: <int>{voice.monoPoly.clamp(0, 1)},
                onSelectionChanged: (s) =>
                    studio.updateActiveVoicePlayMode(monoPoly: s.first),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),

        // 2. Alternate Group (off, 1..15)
        Container(
          padding: EdgeInsets.all(pad),
          decoration: BoxDecoration(
            color: DtxTouchColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: DtxTouchColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      'AltGroup (Alternate Group)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      voice.altGroup == 0 ? 'off' : 'Group ${voice.altGroup}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: <Widget>[
                  for (var g = 0; g <= 15; g++)
                    ChoiceChip(
                      key: Key('voice_altgroup_$g'),
                      labelPadding:
                          const EdgeInsets.symmetric(horizontal: 5, vertical: 0),
                      padding: EdgeInsets.zero,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: Text(
                        g == 0 ? 'off' : '$g',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      selected: voice.altGroup == g,
                      visualDensity:
                          const VisualDensity(horizontal: -4, vertical: -4),
                      selectedColor: accent.withValues(alpha: 0.28),
                      onSelected: (_) =>
                          studio.updateActiveVoicePlayMode(altGroup: g),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),

        // 3. Slider Select
        Container(
          padding: EdgeInsets.all(pad),
          decoration: BoxDecoration(
            color: DtxTouchColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: DtxTouchColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      'Slider Select (Drum Pad Slider Target)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      kDtxVoiceSliderSelectOptions[sliderIdx],
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: <Widget>[
                  for (var s = 0; s < kDtxVoiceSliderSelectOptions.length; s++)
                    ChoiceChip(
                      key: Key('voice_slider_select_$s'),
                      labelPadding:
                          const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                      padding: EdgeInsets.zero,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: Text(
                        kDtxVoiceSliderSelectOptions[s],
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      selected: sliderIdx == s,
                      visualDensity:
                          const VisualDensity(horizontal: -4, vertical: -4),
                      selectedColor: accent.withValues(alpha: 0.28),
                      onSelected: (_) =>
                          studio.updateActiveVoicePlayMode(sliderSelect: s),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // TAB 4: Insertion / Variation (3-Col Preset Grid + Landscape Right Panel — Point 6)
  // -------------------------------------------------------------------------
  Widget _buildInsertion(
    Dtx700StudioController studio,
    PadEffectState fx, {
    required bool isLandscape,
    required bool isCompactLandscape,
  }) {
    const accent = DtxTouchColors.accentKitEdit;
    final effects = kDtxVariationEffects;
    final selectedEntry = findDtxEffectType(fx.insertionType);

    final presetGrid = Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: DtxTouchColors.surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: DtxTouchColors.border),
      ),
      child: GridView.builder(
        key: const Key('voice_insertion_preset_grid'),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 5,
          mainAxisSpacing: 5,
          mainAxisExtent: 42,
        ),
        itemCount: effects.length,
        itemBuilder: (context, idx) {
          final e = effects[idx];
          final sel = e.name == fx.insertionType;
          return InkWell(
            onTap: () => studio.setPadInsertionEffect(effectType: e.name),
            borderRadius: BorderRadius.circular(7),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
              decoration: BoxDecoration(
                color: sel
                    ? accent.withValues(alpha: 0.22)
                    : DtxTouchColors.bg,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: sel ? accent : DtxTouchColors.border,
                  width: sel ? 1.4 : 0.9,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    e.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 8.2,
                      fontWeight: FontWeight.w800,
                      color: sel ? accent : DtxTouchColors.textSecondary,
                    ),
                  ),
                  Text(
                    e.name == 'No Effect' ? 'Thru (Off)' : e.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                      color: sel ? Colors.white : DtxTouchColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    final depthAndParamsPanel = Container(
      key: const Key('voice_insertion_right_params_panel'),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: DtxTouchColors.surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: DtxTouchColors.border),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Center(
              child: RotaryKnob(
                label: 'Depth',
                value: fx.insertionDepth.toDouble(),
                min: 0,
                max: 127,
                defaultValue: 64,
                size: isCompactLandscape ? 58 : 74,
                accentColor: accent,
                onChanged: (v) =>
                    studio.setPadInsertionEffect(depth: v.round()),
              ),
            ),
            if (fx.insertionType != 'No Effect' &&
                selectedEntry.parameters.isNotEmpty) ...<Widget>[
              const Divider(height: 12),
              Text(
                'Real Parameters · ${fx.insertionType}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.8,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
              const SizedBox(height: 4),
              for (var i = 0; i < selectedEntry.parameters.length; i++)
                Builder(
                  builder: (_) {
                    final p = selectedEntry.parameters[i];
                    final key = '${fx.insertionType}:${p.name}';
                    final val = studio.ambience.varParamValues[key] ?? 64;
                    return DtxHorizontalBarControl(
                      label: '${p.name} (${p.range})',
                      value: val.toDouble(),
                      min: 0,
                      max: 127,
                      defaultValue: 64,
                      height: 30,
                      accentColor: accent,
                      onChanged: (v) => studio.setVariationParam(
                        i + 1,
                        v.round(),
                        paramKey: key,
                        label: '${fx.insertionType} ${p.name}',
                      ),
                    );
                  },
                ),
            ],
          ],
        ),
      ),
    );

    if (isLandscape) {
      return Row(
        key: const Key('voice_insertion_landscape_split'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(flex: 6, child: presetGrid),
          const SizedBox(width: 8),
          Expanded(flex: 5, child: depthAndParamsPanel),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(flex: 5, child: presetGrid),
        const SizedBox(height: 6),
        Expanded(flex: 5, child: depthAndParamsPanel),
      ],
    );
  }
}

class _VoiceKnobTile extends StatelessWidget {
  const _VoiceKnobTile({
    this.knobKey,
    required this.label,
    required this.ccTag,
    required this.value,
    required this.accent,
    required this.onChanged,
    this.size = 64,
  });

  final Key? knobKey;
  final String label;
  final String ccTag;
  final int value;
  final Color accent;
  final ValueChanged<int> onChanged;
  final double size;

  @override
  Widget build(BuildContext context) {
    final textVal = value > 0 ? '+$value' : '$value';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        RotaryKnob(
          key: knobKey,
          label: label,
          value: value.toDouble(),
          min: -64,
          max: 63,
          defaultValue: 0,
          size: size,
          accentColor: accent,
          valueText: textVal,
          onChanged: (v) => onChanged(v.round()),
        ),
        const SizedBox(height: 2),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            ccTag,
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
        ),
      ],
    );
  }
}

class _EffectSendCard extends StatelessWidget {
  const _EffectSendCard({
    this.cardKey,
    required this.title,
    required this.subtitle,
    required this.ccBadge,
    required this.value,
    required this.accent,
    required this.onChanged,
    this.compact = false,
  });

  final Key? cardKey;
  final String title;
  final String subtitle;
  final String ccBadge;
  final int value;
  final Color accent;
  final ValueChanged<int> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: cardKey,
      padding: EdgeInsets.all(compact ? 7 : 10),
      decoration: BoxDecoration(
        color: DtxTouchColors.surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: accent.withValues(alpha: 0.55)),
      ),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 11.5 : 13,
                        fontWeight: FontWeight.w800,
                        color: accent,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 9 : 10,
                        color: DtxTouchColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  ccBadge,
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 8),
          DtxBlockFader(
            label: title,
            value: value.toDouble(),
            min: 0,
            max: 127,
            defaultValue: 0,
            height: compact ? 84 : 118,
            width: compact ? 38 : 48,
            accentColor: accent,
            onChanged: (v) => onChanged(v.round()),
          ),
          SizedBox(height: compact ? 4 : 6),
          DtxHorizontalBarControl(
            label: compact ? 'Lvl' : 'Level (0–127)',
            value: value.toDouble(),
            min: 0,
            max: 127,
            defaultValue: 0,
            height: compact ? 28 : 34,
            valueText: '$value',
            accentColor: accent,
            onChanged: (v) => onChanged(v.round()),
          ),
        ],
      ),
    );
  }
}

/// Live visual preview of Yamaha DTX700 Voice EG (Attack/Decay/Release) +
/// Low-Pass Filter Cutoff & Q Resonance response.
class _VoiceEgFilterPainter extends CustomPainter {
  const _VoiceEgFilterPainter({
    required this.attack,
    required this.decay,
    required this.release,
    required this.filter,
    required this.q,
    required this.accent,
  });

  final int attack;
  final int decay;
  final int release;
  final int filter;
  final int q;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    const padL = 16.0;
    const padR = 16.0;
    const padT = 22.0;
    const padB = 22.0;
    final totalW = size.width - padL - padR;
    final h = size.height - padT - padB;
    if (totalW <= 40 || h <= 20) return;

    final splitX = padL + totalW * 0.54;
    final envW = (splitX - padL) - 12;
    final filtL = splitX + 12;
    final filtW = (padL + totalW) - filtL;

    // Divider between EG (left) and Filter (right)
    canvas.drawLine(
      Offset(splitX, padT - 6),
      Offset(splitX, padT + h + 6),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.14)
        ..strokeWidth = 1,
    );

    // Baseline
    final baseY = padT + h;
    canvas.drawLine(
      Offset(padL, baseY),
      Offset(padL + envW, baseY),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.22)
        ..strokeWidth = 1,
    );
    canvas.drawLine(
      Offset(filtL, baseY),
      Offset(filtL + filtW, baseY),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.22)
        ..strokeWidth = 1,
    );

    // --- Left: ADSR Envelope Contour ---
    final atkNorm = ((attack + 64) / 127.0).clamp(0.05, 1.0);
    final decNorm = ((decay + 64) / 127.0).clamp(0.1, 1.0);
    final relNorm = ((release + 64) / 127.0).clamp(0.1, 1.0);

    final x0 = padL;
    final xAtk = x0 + envW * (0.04 + atkNorm * 0.24);
    final xDec = xAtk + envW * (0.14 + decNorm * 0.30);
    final xRel = (xDec + envW * (0.12 + relNorm * 0.28)).clamp(xDec + 8, padL + envW);

    final yPeak = padT + 4;
    final ySus = padT + h * 0.42;

    final envFill = Path()
      ..moveTo(x0, baseY)
      ..lineTo(xAtk, yPeak)
      ..lineTo(xDec, ySus)
      ..lineTo(xRel, baseY)
      ..close();
    canvas.drawPath(
      envFill,
      Paint()
        ..color = accent.withValues(alpha: 0.20)
        ..style = PaintingStyle.fill,
    );

    final envStroke = Path()
      ..moveTo(x0, baseY)
      ..lineTo(xAtk, yPeak)
      ..lineTo(xDec, ySus)
      ..lineTo(xRel, baseY);
    canvas.drawPath(
      envStroke,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round,
    );

    for (final pt in <Offset>[Offset(xAtk, yPeak), Offset(xDec, ySus), Offset(xRel, baseY)]) {
      canvas.drawCircle(pt, 4.5, Paint()..color = accent);
      canvas.drawCircle(
        pt,
        4.5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }

    // --- Right: Low-Pass Filter Cutoff + Q Resonance Curve ---
    final cutNorm = ((filter + 64) / 127.0).clamp(0.12, 0.92);
    final qNorm = ((q + 64) / 127.0).clamp(0.0, 1.0);
    final passY = padT + h * 0.48;
    final filtPath = Path();
    const steps = 48;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final x = filtL + t * filtW;
      final dist = t - cutNorm;
      // Resonant peak near cutoff + 12 dB/oct rolloff above cutoff
      final peak = (qNorm * 0.38) * math.exp(-math.pow(dist / 0.09, 2));
      final rolloff = dist > 0 ? math.min(1.0, math.pow(dist / (1.0 - cutNorm + 0.08), 1.6) * 0.85) : 0.0;
      final y = (passY - peak * h + rolloff * (baseY - passY)).clamp(padT + 4, baseY);
      if (i == 0) {
        filtPath.moveTo(x, y);
      } else {
        filtPath.lineTo(x, y);
      }
    }
    canvas.drawPath(
      filtPath,
      Paint()
        ..color = DtxTouchColors.eqMid
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );

    // Cutoff marker dot
    final cutX = filtL + cutNorm * filtW;
    final cutY = (passY - (qNorm * 0.38) * h).clamp(padT + 4, baseY);
    canvas.drawCircle(
      Offset(cutX, cutY),
      5.5,
      Paint()..color = DtxTouchColors.eqHighMid,
    );
    canvas.drawCircle(
      Offset(cutX, cutY),
      5.5,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );

    // Section captions
    final captionStyle = TextStyle(
      color: Colors.white.withValues(alpha: 0.72),
      fontSize: 10,
      fontWeight: FontWeight.w700,
    );
    final egCaption = TextPainter(
      text: TextSpan(
        text: 'AMP EG  A:$attack  D:$decay  R:$release',
        style: captionStyle,
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    egCaption.paint(canvas, const Offset(padL, 4));

    final filtCaption = TextPainter(
      text: TextSpan(
        text: 'LPF  Cutoff:$filter  Q:$q',
        style: captionStyle,
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    filtCaption.paint(canvas, Offset(filtL, 4));
  }

  @override
  bool shouldRepaint(covariant _VoiceEgFilterPainter oldDelegate) =>
      oldDelegate.attack != attack ||
      oldDelegate.decay != decay ||
      oldDelegate.release != release ||
      oldDelegate.filter != filter ||
      oldDelegate.q != q;
}
