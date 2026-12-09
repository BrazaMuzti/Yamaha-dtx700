// Interactive Searchable Browser of the Official Yamaha DTX700 Data List
// (`dtx700_en_dl_a0.pdf`, all 20 pages — Preset Kits, Instruments, Voices,
// Songs, Master EQ, Trigger Setups, Effect Types & Parameters, MIDI Data Format,
// and both MIDI Implementation Charts).

import 'package:dtx700_app/core/dtx700_data_list.dart';
import 'package:flutter/material.dart';

import '../theme/dtx_touch_theme.dart';

class DataListReferenceScreen extends StatefulWidget {
  const DataListReferenceScreen({super.key});

  @override
  State<DataListReferenceScreen> createState() =>
      _DataListReferenceScreenState();
}

class _DataListReferenceScreenState extends State<DataListReferenceScreen> {
  int _section = 0;
  int _instCat = 0;
  int _voiceCat = 0;
  final TextEditingController _search = TextEditingController();

  static const List<String> _sections = <String>[
    'Preset Kits (50)',
    'Instruments (1,118)',
    'Voices (1,409)',
    'Songs (63)',
    'Master EQ (5)',
    'Trigger Setups (20)',
    'Effects & Params (46)',
    'MIDI Data Format',
  ];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const accent = DtxTouchColors.accentDetails;
    final q = _search.text.trim().toLowerCase();

    return Column(
      children: <Widget>[
        // Section Chips
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          color: DtxTouchColors.surface,
          child: Column(
            children: <Widget>[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (var i = 0; i < _sections.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(_sections[i]),
                          selected: _section == i,
                          selectedColor: accent.withValues(alpha: 0.22),
                          onSelected: (_) => setState(() => _section = i),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Cari di dtx700_en_dl_a0.pdf...',
                  prefixIcon: Icon(Icons.search, size: 18),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: switch (_section) {
            0 => _buildPresetKits(q, accent),
            1 => _buildCategoryBrowser(
                kDtxInstrumentCategories,
                _instCat,
                (i) => setState(() => _instCat = i),
                q,
                accent,
              ),
            2 => _buildCategoryBrowser(
                kDtxVoiceCategories,
                _voiceCat,
                (i) => setState(() => _voiceCat = i),
                q,
                accent,
              ),
            3 => _buildSongs(q, accent),
            4 => _buildMasterEq(accent),
            5 => _buildTriggerSetups(q, accent),
            6 => _buildEffects(q, accent),
            _ => _buildMidiDataFormat(q, accent),
          },
        ),
      ],
    );
  }

  Widget _buildPresetKits(String q, Color accent) {
    final items = kDtxPresetKitList
        .where((e) => q.isEmpty || e.formatted.toLowerCase().contains(q))
        .toList(growable: false);
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final e = items[i];
        return ListTile(
          dense: true,
          leading: Text(
            'P${e.number.toString().padLeft(3, '0')}',
            style: TextStyle(fontWeight: FontWeight.w800, color: accent),
          ),
          title: Text(e.name),
          trailing: Text(
            classifyPresetKitCategory(e.number, e.name),
            style: const TextStyle(
              fontSize: 11,
              color: DtxTouchColors.textSecondary,
            ),
          ),
        );
      },
    );
  }

  Widget _buildCategoryBrowser(
    List<DtxCategoryList> cats,
    int selectedCat,
    ValueChanged<int> onSelectCat,
    String q,
    Color accent,
  ) {
    final cat = cats[selectedCat.clamp(0, cats.length - 1)];
    final items = cat.entries
        .where((e) => q.isEmpty || e.formatted.toLowerCase().contains(q))
        .toList(growable: false);

    return Column(
      children: <Widget>[
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: <Widget>[
              for (var i = 0; i < cats.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text('${cats[i].name} (${cats[i].entries.length})'),
                    selected: selectedCat == i,
                    selectedColor: accent.withValues(alpha: 0.2),
                    onSelected: (_) => onSelectCat(i),
                  ),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final e = items[i];
              return ListTile(
                dense: true,
                leading: Text(
                  e.number.toString().padLeft(3, '0'),
                  style: TextStyle(fontWeight: FontWeight.w800, color: accent),
                ),
                title: Text(e.name),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSongs(String q, Color accent) {
    final items = kDtxSongList
        .where((e) => q.isEmpty || e.formatted.toLowerCase().contains(q))
        .toList(growable: false);
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final s = items[i];
        return ListTile(
          dense: true,
          leading: Text(
            s.number.toString().padLeft(2, '0'),
            style: TextStyle(fontWeight: FontWeight.w800, color: accent),
          ),
          title: Text(s.name),
          trailing: Text(
            s.genre,
            style: const TextStyle(
              fontSize: 11,
              color: DtxTouchColors.textSecondary,
            ),
          ),
        );
      },
    );
  }

  Widget _buildMasterEq(Color accent) {
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: kDtxMasterEqList.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final e = kDtxMasterEqList[i];
        return ListTile(
          leading: Text(
            '${e.number}',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: accent,
            ),
          ),
          title: Text(e.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
            '5-Band Gains: ${e.gains.map((g) => '${g >= 0 ? '+' : ''}$g dB').join(' · ')}',
            style: const TextStyle(fontSize: 11.5),
          ),
        );
      },
    );
  }

  Widget _buildTriggerSetups(String q, Color accent) {
    final items = kDtxTriggerSetupList
        .where((e) =>
            q.isEmpty ||
            e.formatted.toLowerCase().contains(q) ||
            e.description.toLowerCase().contains(q))
        .toList(growable: false);
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final e = items[i];
        return ListTile(
          dense: true,
          leading: Text(
            e.number.toString().padLeft(2, '0'),
            style: TextStyle(fontWeight: FontWeight.w800, color: accent),
          ),
          title: Text(e.name),
          subtitle: Text(e.description),
        );
      },
    );
  }

  Widget _buildEffects(String q, Color accent) {
    final items = kDtxEffectTypeList
        .where((e) =>
            q.isEmpty ||
            e.name.toLowerCase().contains(q) ||
            e.category.toLowerCase().contains(q) ||
            e.fullCategory.toLowerCase().contains(q))
        .toList(growable: false);
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final e = items[i];
        final blocks = <String>[
          if (e.inReverb) 'Rev',
          if (e.inChorus) 'Cho',
          if (e.inVariation) 'Var',
        ].join(' / ');
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ExpansionTile(
            dense: true,
            leading: Container(
              width: 38,
              padding: const EdgeInsets.symmetric(vertical: 3),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                e.category,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ),
            title: Text(
              e.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '${e.fullCategory} · Blocks: $blocks · ${e.parameters.length} params',
              style: const TextStyle(fontSize: 11),
            ),
            children: <Widget>[
              if (e.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    e.note,
                    style: const TextStyle(
                      fontSize: 11,
                      color: DtxTouchColors.textSecondary,
                    ),
                  ),
                ),
              for (final p in e.parameters)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          p.name,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        p.range,
                        style: TextStyle(fontSize: 11.5, color: accent),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMidiDataFormat(String q, Color accent) {
    final allSpecs = <DtxMidiMessageSpec>[
      ...kDtxMidiChannelOtherSpecs,
      ...kDtxMidiControlChangeSpecs,
      ...kDtxMidiChannelModeSpecs,
      ...kDtxMidiSysexSpecs,
      ...kDtxMidiSystemSpecs,
    ].where((m) =>
        q.isEmpty ||
        m.name.toLowerCase().contains(q) ||
        m.description.toLowerCase().contains(q) ||
        (m.hexFormat?.toLowerCase().contains(q) ?? false));

    return ListView(
      padding: const EdgeInsets.all(12),
      children: <Widget>[
        const Text(
          'MIDI DATA FORMAT (SECTIONS 1–5 · PAGES 16–17)',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w900,
            color: DtxTouchColors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        for (final m in allSpecs)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              dense: true,
              title: Text(
                '${m.section} ${m.name}'
                '${m.ccNumber != null ? ' (CC ${m.ccNumber})' : ''}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (m.hexFormat != null)
                    Text(
                      m.hexFormat!,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: DtxTouchColors.accentKitEdit,
                      ),
                    ),
                  Text(
                    'TX: ${m.transmitted ? 'Yes' : 'No'} · RX: ${m.received ? 'Yes' : 'No'} — ${m.description}',
                    style: const TextStyle(fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        const Text(
          'MIDI IMPLEMENTATION CHART — PANEL & TG PART (PAGE 18)',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w900,
            color: DtxTouchColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        for (final row in kDtxMidiImplChartPanelTg)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: <Widget>[
                Expanded(
                  flex: 3,
                  child: Text(
                    row.functionName,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'TX: ${row.transmitted}',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'RX: ${row.recognized}',
                    style: TextStyle(fontSize: 11, color: accent),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
