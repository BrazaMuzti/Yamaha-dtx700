// Authentic Yamaha DTX Touch "Presets & User Kits" Selection Sheet
//
// Features:
//   - Category filter chips: All, Acoustic, Electronic, Hybrid, Percussion, User U01–U60
//   - Official 50 Preset Kits (P001–P050 from dtx700_en_dl_a0.pdf) + User Kits (U01–U60)
//   - Kit illustration banner & category description
//   - Search filter, User Kit Rename & Reorder (Move Up/Down)

import 'package:dtx700_app/core/dtx700_data_list.dart';
import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../midi/midi_service.dart';
import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';
import 'studio_widgets.dart';

Future<void> showKitSelectionSheet(
  BuildContext context, {
  required Dtx700StudioController studio,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: DtxTouchColors.surface,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.84,
      child: _KitSelectionSheetBody(studio: studio),
    ),
  );
}

class _KitSelectionSheetBody extends StatefulWidget {
  const _KitSelectionSheetBody({required this.studio});
  final Dtx700StudioController studio;

  @override
  State<_KitSelectionSheetBody> createState() => _KitSelectionSheetBodyState();
}

class _KitSelectionSheetBodyState extends State<_KitSelectionSheetBody> {
  // Dedicated Bank selector: 0 = Preset Kits (P001–P050, LSB=0), 1 = User Kits (U01–U60, LSB=1)
  late int _bankTab = widget.studio.kitCommon.usingPresetKit ? 0 : 1;
  String _category = 'All';
  final TextEditingController _search = TextEditingController();

  static const List<String> _presetCategories = <String>[
    'All',
    'Acoustic',
    'Electronic',
    'Hybrid',
    'Percussion',
  ];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _descriptionFor() {
    if (_bankTab == 1) {
      return '10 User Kits Internal DTX700 (U01–U10 · Kit 51–60) · Bank MSB 125 / LSB 1 · PC 50..59 (Ch 10) — tap untuk pilih, rename, atau ubah urutan.';
    }
    return switch (_category) {
      'Acoustic' => 'Natural birch, maple, oak & studio acoustic drum sets (MSB 125 / LSB 1 · PC 0..49).',
      'Electronic' => 'Classic TR/RX drum machines, Hip Hop, Dance & Techno kits (MSB 125 / LSB 1 · PC 0..49).',
      'Hybrid' => 'Layered acoustic + synth FX, bass lines, scratch & gated kits (MSB 125 / LSB 1 · PC 0..49).',
      'Percussion' => 'World percussion ensembles — Latin, Africa, Arabic, Asia, Orch (MSB 125 / LSB 1 · PC 0..49).',
      _ => '50 Official Yamaha DTX700 Preset Kits (P001: DTX700 – P050: GM Kit · Kit 01–50) · Bank MSB 125 / LSB 1 · PC 0..49 (Ch 10).',
    };
  }

  Future<void> _renameUserKit(int index) async {
    widget.studio.ensureUserKitBank();
    final c = widget.studio.container;
    if (c == null || index < 0 || index >= c.records.length) return;
    final currentName = readKitName(c.records[index], fallbackIndex: index);
    final updated = await showRenameKitDialog(
      context,
      kitNumber: formatKitNumber(index),
      currentName: currentName,
    );
    if (updated == null || updated == currentName) return;
    widget.studio.renameKit(index, updated);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final studio = widget.studio;
        final accent = DtxTouchColors.accentKitEdit;
        final query = _search.text.trim().toLowerCase();
        final userRecords = studio.container?.records ?? const <dynamic>[];
        const totalUserSlots = kDtxUserKitCount; // 10 User Kits (U01–U10, Kit 51–60)

        final showPresets = _bankTab == 0;
        final showUsers = _bankTab == 1;

        final filteredPresets = showPresets
            ? kDtxPresetKitList.where((p) {
                final cat = classifyPresetKitCategory(p.number, p.name);
                if (_category != 'All' && cat != _category) return false;
                if (query.isEmpty) return true;
                return p.formatted.toLowerCase().contains(query) ||
                    'p${p.number.toString().padLeft(3, '0')}'.contains(query) ||
                    cat.toLowerCase().contains(query);
              }).toList(growable: false)
            : const <DtxPresetKitEntry>[];

        final filteredUsers = <int>[];
        if (showUsers) {
          for (var i = 0; i < totalUserSlots; i++) {
            final numStr = formatKitNumber(i);
            final nm = i < userRecords.length
                ? readKitName(studio.container!.records[i], fallbackIndex: i)
                : 'User Kit ${i + 1}';
            if (query.isEmpty ||
                numStr.toLowerCase().contains(query) ||
                nm.toLowerCase().contains(query)) {
              filteredUsers.add(i);
            }
          }
        }

        return Column(
          children: <Widget>[
            // Sheet Handle + Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 6),
              child: Row(
                children: <Widget>[
                  Icon(Icons.album, color: accent),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Presets (P001–P050) & User Kits (U01–U10)',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),

            // Strict Bank Switcher: Preset Kits (LSB=0) vs User Kits (LSB=1)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                  segments: const <ButtonSegment<int>>[
                    ButtonSegment<int>(
                      value: 0,
                      icon: Icon(Icons.library_music_outlined, size: 15),
                      label: Text('Preset Kits (P001–P050)'),
                    ),
                    ButtonSegment<int>(
                      value: 1,
                      icon: Icon(Icons.person_outline, size: 15),
                      label: Text('User Kits (U01–U10)'),
                    ),
                  ],
                  selected: <int>{_bankTab},
                  onSelectionChanged: (s) => setState(() => _bankTab = s.first),
                ),
              ),
            ),

            // Preset Category Filter Chips (when viewing Preset Bank)
            if (showPresets)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                child: Row(
                  children: <Widget>[
                    for (final cat in _presetCategories)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(cat),
                          selected: _category == cat,
                          selectedColor: accent.withValues(alpha: 0.24),
                          onSelected: (_) => setState(() => _category = cat),
                        ),
                      ),
                  ],
                ),
              ),

            // Kit Illustration & Description Banner
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: <Color>[
                      accent.withValues(alpha: 0.16),
                      DtxTouchColors.bg,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: accent.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.music_note_rounded, color: accent, size: 26),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            studio.activeKitDisplayLabel,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _descriptionFor(),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: DtxTouchColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Search Field
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: showPresets
                      ? 'Cari Preset Kit (P001–P050)...'
                      : 'Cari User Kit (U01–U10 · Kit 51–60)...',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  isDense: true,
                ),
              ),
            ),

            // Kit List
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                children: <Widget>[
                  if (showUsers && filteredUsers.isNotEmpty) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        'USER KITS (${filteredUsers.length} · U01–U10 · Kit 51–60 · CC#0=125 · CC#32=1 · PC=50..59)',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: DtxTouchColors.textSecondary,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    for (final i in filteredUsers)
                      Builder(
                        builder: (context) {
                          final selected = !studio.kitCommon.usingPresetKit &&
                              studio.selectedKitIndex == i;
                          final nm = i < userRecords.length
                              ? readKitName(studio.container!.records[i], fallbackIndex: i)
                              : 'User Kit ${i + 1}';
                          return Card(
                            margin: const EdgeInsets.only(bottom: 6),
                            color: selected
                                ? accent.withValues(alpha: 0.16)
                                : DtxTouchColors.bg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                color: selected
                                    ? accent
                                    : DtxTouchColors.border.withValues(alpha: 0.45),
                              ),
                            ),
                            child: ListTile(
                              dense: true,
                              leading: KitNumberBadge(
                                kitNumber: formatKitNumber(i),
                                highlighted: selected,
                              ),
                              title: Text(
                                nm,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: selected
                                      ? accent
                                      : DtxTouchColors.textPrimary,
                                ),
                              ),
                              subtitle: Text(
                                'User Kit · Modul Kit #${51 + i} · MSB 125 / LSB 1 · PC ${50 + i}',
                                style: const TextStyle(fontSize: 10.5),
                              ),
                              onTap: () {
                                studio.selectKit(i);
                                Navigator.of(context).pop();
                              },
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (i < userRecords.length) ...<Widget>[
                                    IconButton(
                                      tooltip: 'Move Up',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: i > 0
                                          ? () => studio.reorderKit(i, i - 1)
                                          : null,
                                      icon: const Icon(Icons.arrow_upward, size: 15),
                                    ),
                                    IconButton(
                                      tooltip: 'Move Down',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: i < userRecords.length - 1
                                          ? () => studio.reorderKit(i, i + 2)
                                          : null,
                                      icon: const Icon(Icons.arrow_downward, size: 15),
                                    ),
                                  ],
                                  IconButton(
                                    tooltip: 'Rename',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => _renameUserKit(i),
                                    icon: const Icon(Icons.edit_outlined, size: 16),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                  if (showPresets && filteredPresets.isNotEmpty) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        'PRESET KITS (${filteredPresets.length} · P001–P050 · Kit 01–50 · CC#0=125 · CC#32=1 · PC=0..49)',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: DtxTouchColors.textSecondary,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    for (final preset in filteredPresets)
                      Builder(
                        builder: (context) {
                          final selected = studio.kitCommon.usingPresetKit &&
                              studio.kitCommon.presetKitNumber == preset.number;
                          final cat =
                              classifyPresetKitCategory(preset.number, preset.name);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 6),
                            color: selected
                                ? accent.withValues(alpha: 0.16)
                                : DtxTouchColors.bg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                color: selected
                                    ? accent
                                    : DtxTouchColors.border.withValues(alpha: 0.45),
                              ),
                            ),
                            child: ListTile(
                              dense: true,
                              leading: KitNumberBadge(
                                kitNumber:
                                    'P${preset.number.toString().padLeft(3, '0')}',
                                highlighted: selected,
                              ),
                              title: Text(
                                preset.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: selected
                                      ? accent
                                      : DtxTouchColors.textPrimary,
                                ),
                              ),
                              subtitle: Text(
                                '$cat · Modul Kit #${preset.number.toString().padLeft(2, '0')} · MSB 125 / LSB 1 · PC ${preset.number - 1}',
                                style: const TextStyle(fontSize: 10.5),
                              ),
                              trailing: selected
                                  ? Icon(Icons.check_circle, color: accent, size: 18)
                                  : null,
                              onTap: () {
                                studio.selectPresetKit(preset);
                                Navigator.of(context).pop();
                              },
                            ),
                          );
                        },
                      ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
