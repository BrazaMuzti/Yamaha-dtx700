// Interactive Visual "Papan Peta MIDI Note (0–127 Occupancy Board)"
//
// Displays all 128 MIDI Notes (`0: C-2` .. `127: G8`) with live occupancy status
// across all 36 Pad Zones x 4 Layers (A/B/C/D) of the active Yamaha DTX700 Kit:
//   - Occupied cell: e.g. `38 (D1): Snare1 - BirchCustm [SnareHd]`
//   - Available cell: green `[KOSONG / AVAILABLE]` badge
//   - Left-Click (`onTap`): Preview / Audition MIDI Note ONLY (1x MIDI Note-On
//     + temporary visual highlight) WITHOUT modifying the active Layer/Pad Note.
//   - Right-Click (`onSecondaryTap`) or Android Long-Press (`onLongPress`):
//     Opens a confirmation dialog showing Note number/name & occupancy status,
//     assigning to the active Layer/Pad + sending SysEx only upon confirmation.

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../core/app_i18n.dart';
import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';

String _notePitchOnly(int midiNote) {
  const names = <String>[
    'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B',
  ];
  final n = midiNote.clamp(0, 127);
  return '${names[n % 12]}${(n ~/ 12) - 2}';
}

/// Modal dialog wrapper for the 0–127 MIDI Note Occupancy Board (invoked from Layer Sound).
Future<int?> showMidiNoteOccupancyDialog(
  BuildContext context, {
  required Dtx700StudioController studio,
  required int padMidiNote,
  required int layerIndex,
  Color accentColor = DtxTouchColors.accentKitEdit,
}) {
  return showDialog<int>(
    context: context,
    builder: (ctx) {
      final sz = MediaQuery.sizeOf(ctx);
      final viewInsets = MediaQuery.viewInsetsOf(ctx);
      final viewPad = MediaQuery.viewPaddingOf(ctx);
      final isCompact =
          (!kIsWeb && Platform.isAndroid) || sz.width < 920 || sz.height < 520;
      final maxHeight = (sz.height - viewInsets.bottom - viewPad.top - 16)
          .clamp(220.0, isCompact ? sz.height * 0.92 : sz.height * 0.86);
      final dialogWidth = isCompact ? (sz.width - 12).clamp(280.0, 960.0) : 780.0;
      final lang = studio.utility.language;

      return Dialog(
        key: const Key('midi_note_occupancy_dialog'),
        alignment: Alignment.topCenter,
        backgroundColor: DtxTouchColors.surface,
        insetPadding: EdgeInsets.fromLTRB(
          isCompact ? 6 : 14,
          isCompact ? 4 : 10,
          isCompact ? 6 : 14,
          isCompact ? 4 : 10,
        ),
        child: SizedBox(
          width: dialogWidth,
          height: maxHeight,
          child: Column(
            children: <Widget>[
              Padding(
                padding: EdgeInsets.fromLTRB(
                  10,
                  isCompact ? 4 : 8,
                  4,
                  isCompact ? 2 : 4,
                ),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.grid_on_rounded, color: accentColor, size: 17),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${AppI18n.t(lang, id: 'Peta Note (0–127)', en: 'Note Map (0–127)')} · ${studio.selectedZone.id} ${kVoiceLayerNames[layerIndex.clamp(0, 3)]}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 30,
                        minHeight: 30,
                      ),
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.all(isCompact ? 6 : 8),
                  child: MidiNoteOccupancyBoard(
                    studio: studio,
                    padMidiNote: padMidiNote,
                    layerIndex: layerIndex,
                    accentColor: accentColor,
                    scrollable: true,
                    onNoteAssigned: (assignedNote) =>
                        Navigator.of(ctx).pop(assignedNote),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

enum _NoteBoardFilter {
  all('All', 'All'),
  available('Kosong / Available', 'Available'),
  occupied('Terpakai', 'Used'),
  dtxVoiceRange('DTX700 Voice', 'DTX700 Voice');

  const _NoteBoardFilter(this.labelId, this.labelEn);
  final String labelId;
  final String labelEn;

  String labelFor(String lang) =>
      AppI18n.isEnglish(lang) ? labelEn : labelId;
}

class MidiNoteOccupancyBoard extends StatefulWidget {
  const MidiNoteOccupancyBoard({
    super.key,
    required this.studio,
    required this.padMidiNote,
    required this.layerIndex,
    this.accentColor = DtxTouchColors.accentKitEdit,
    this.scrollable = false,
    this.onNoteAssigned,
  });

  final Dtx700StudioController studio;
  final int padMidiNote;
  final int layerIndex;
  final Color accentColor;
  final bool scrollable;
  final ValueChanged<int>? onNoteAssigned;

  @override
  State<MidiNoteOccupancyBoard> createState() => _MidiNoteOccupancyBoardState();
}

class _MidiNoteOccupancyBoardState extends State<MidiNoteOccupancyBoard> {
  _NoteBoardFilter _filter = _NoteBoardFilter.all;
  final TextEditingController _searchCtrl = TextEditingController();
  int? _previewingNote;
  Timer? _previewClearTimer;
  int _portraitCols = 2; // 1..4 on Portrait
  int _landscapeCols = 4; // 1..8 on Landscape

  @override
  void dispose() {
    _previewClearTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  /// Left-Click (`onTap`): ONLY preview/audition 1x MIDI Note-On & briefly
  /// highlight the cell — NEVER alters the active Pad/Layer Note assignment!
  void _handleNotePreview(int note) {
    widget.studio.previewMidiNote(note);
    _previewClearTimer?.cancel();
    setState(() => _previewingNote = note);
    _previewClearTimer = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      if (_previewingNote == note) {
        setState(() => _previewingNote = null);
      }
    });
  }

  /// Right-Click (`onSecondaryTap`) or Android Touch Long-Press (`onLongPress`):
  /// Opens a clear Confirmation Dialog showing Note number/name & occupancy
  /// status before assigning to the active Layer/Pad + sending SysEx!
  Future<void> _handleNoteAssignConfirm(
    int note,
    List<MidiNoteOccupant> occupants,
  ) async {
    final studio = widget.studio;
    final activeZone = kAll36PadZones
            .where((z) => z.defaultMidiNote == widget.padMidiNote)
            .cast<DtxPadZone?>()
            .firstOrNull ??
        studio.selectedZone;
    final layerLabel = kVoiceLayerNames[widget.layerIndex.clamp(0, 3)];
    final pitch = _notePitchOnly(note);
    final conflicts = occupants
        .where(
          (o) => !(o.zoneId == activeZone.id && o.layerIndex == widget.layerIndex),
        )
        .toList(growable: false);
    final hasConflicts = conflicts.isNotEmpty;
    final conflictText = conflicts.map((c) => '• ${c.summary}').join('\n');

    final lang = studio.utility.language;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('occupancy_assign_confirm_dialog'),
        backgroundColor: DtxTouchColors.surface,
        title: Row(
          children: <Widget>[
            Icon(
              hasConflicts
                  ? Icons.warning_amber_rounded
                  : Icons.check_circle_outline_rounded,
              color: hasConflicts
                  ? Colors.amberAccent
                  : DtxTouchColors.connectedGreen,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                AppI18n.t(
                  lang,
                  id: 'Konfirmasi Penempatan Note $note ($pitch)',
                  en: 'Confirm Note Assignment $note ($pitch)',
                ),
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: (hasConflicts
                        ? Colors.amberAccent
                        : DtxTouchColors.connectedGreen)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: hasConflicts
                      ? Colors.amberAccent
                      : DtxTouchColors.connectedGreen,
                ),
              ),
              child: Text(
                hasConflicts
                    ? AppI18n.t(
                        lang,
                        id: 'Status: SUDAH DIPAKAI oleh pad/layer lain:\n$conflictText',
                        en: 'Status: ALREADY USED by another pad/layer:\n$conflictText',
                      )
                    : AppI18n.t(
                        lang,
                        id: 'Status: KOSONG / TERSEDIA — belum dipakai pad/layer lain.',
                        en: 'Status: AVAILABLE — not currently assigned to any other pad/layer.',
                      ),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: hasConflicts
                      ? Colors.amberAccent
                      : DtxTouchColors.connectedGreen,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              AppI18n.t(
                lang,
                id: 'Tetapkan MIDI Note $note ($pitch) ke:\n'
                    '• Pad / Zona: ${studio.padDisplayName(activeZone.id)} (${activeZone.id})\n'
                    '• Layer Aktif: $layerLabel',
                en: 'Assign MIDI Note $note ($pitch) to:\n'
                    '• Pad / Zone: ${studio.padDisplayName(activeZone.id)} (${activeZone.id})\n'
                    '• Active Layer: $layerLabel',
              ),
              style: const TextStyle(fontSize: 12.5),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('occupancy_assign_cancel_button'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppI18n.t(lang, id: 'Batal', en: 'Cancel')),
          ),
          FilledButton(
            key: const Key('occupancy_confirm_assign_button'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              AppI18n.t(
                lang,
                id: 'Terapkan ke Layer/Pad Aktif',
                en: 'Apply to Active Layer/Pad',
              ),
            ),
          ),
        ],
      ),
    );
    if (proceed != true || !mounted) return;

    studio.assignMidiNoteToLayer(
      note,
      padMidiNote: widget.padMidiNote,
      layerIndex: widget.layerIndex,
    );
    widget.onNoteAssigned?.call(note);
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.accentColor;
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final studio = widget.studio;
        final occupancy = studio.computeMidiNoteOccupancyMap();
        final layers = studio.layersForNote(widget.padMidiNote);
        final currentLayer = layers[widget.layerIndex.clamp(0, 3)];
        final currentNote = currentLayer.midiAssignNoteValue;
        final query = _searchCtrl.text.trim().toLowerCase();

        final occupiedCount = occupancy.length;
        final availableCount = 128 - occupiedCount;

        final notes = <int>[];
        for (var n = 0; n <= 127; n++) {
          final occ = occupancy[n] ?? const <MidiNoteOccupant>[];
          if (_filter == _NoteBoardFilter.available && occ.isNotEmpty) continue;
          if (_filter == _NoteBoardFilter.occupied && occ.isEmpty) continue;
          if (_filter == _NoteBoardFilter.dtxVoiceRange &&
              (n < kMinVoiceMidiNote || n > kMaxVoiceMidiNote)) {
            continue;
          }
          if (query.isNotEmpty) {
            final pitch = _notePitchOnly(n).toLowerCase();
            final summary = occ.map((e) => e.summary.toLowerCase()).join(' ');
            final availText = occ.isEmpty ? 'kosong available' : '';
            if (!'$n'.contains(query) &&
                !pitch.contains(query) &&
                !summary.contains(query) &&
                !availText.contains(query)) {
              continue;
            }
          }
          notes.add(n);
        }

        final lang = studio.utility.language;
        final sz = MediaQuery.sizeOf(context);
        final isPortrait = sz.height >= sz.width;
        final isAndroid = !kIsWeb && Platform.isAndroid;
        final maxSelectableCols = isPortrait ? 4 : 8;
        final activeCols = (isPortrait ? _portraitCols : _landscapeCols)
            .clamp(1, maxSelectableCols);

        final header = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Row 1 (Merged Horizontal): Column Selector (1-4 Portrait / 1-8 Landscape) + Legend (Terpakai / Kosong / Aktif) + Filters
            SingleChildScrollView(
              key: const Key('occupancy_legend_filter_row'),
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: DtxTouchColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: accent.withValues(alpha: 0.55)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<int>(
                        key: const Key('occupancy_cols_selector'),
                        value: activeCols,
                        isDense: true,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: DtxTouchColors.textPrimary,
                        ),
                        items: <DropdownMenuItem<int>>[
                          for (var c = 1; c <= maxSelectableCols; c++)
                            DropdownMenuItem<int>(
                              value: c,
                              child: Text(
                                '$c ${AppI18n.t(lang, id: 'Kol', en: 'Col')}',
                                style: const TextStyle(fontSize: 10.5),
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() {
                            if (isPortrait) {
                              _portraitCols = v;
                            } else {
                              _landscapeCols = v;
                            }
                          });
                        },
                      ),
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 18,
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    color: DtxTouchColors.border,
                  ),
                  _StatusBadge(
                    label: '${AppI18n.t(lang, id: 'Terpakai', en: 'Used')}: $occupiedCount',
                    color: accent,
                  ),
                  const SizedBox(width: 4),
                  _StatusBadge(
                    label: '${AppI18n.t(lang, id: 'Kosong', en: 'Free')}: $availableCount',
                    color: DtxTouchColors.connectedGreen,
                  ),
                  const SizedBox(width: 4),
                  _StatusBadge(
                    label:
                        '${AppI18n.t(lang, id: 'Aktif', en: 'Active')} ${kVoiceLayerNames[widget.layerIndex.clamp(0, 3)].replaceFirst('Layer ', '')}: ${formatDtxMidiAssignNote(currentNote)}',
                    color: DtxTouchColors.accentTriggerEdit,
                  ),
                  Container(
                    width: 1,
                    height: 18,
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    color: DtxTouchColors.border,
                  ),
                  for (final f in _NoteBoardFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: ChoiceChip(
                        visualDensity: const VisualDensity(
                          horizontal: -3,
                          vertical: -3,
                        ),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        labelPadding: const EdgeInsets.symmetric(horizontal: 5),
                        label: Text(
                          f.labelFor(lang),
                          style: const TextStyle(fontSize: 10.5),
                        ),
                        selected: _filter == f,
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 5),

            // Row 2 (Merged Horizontal): Search Input + Concise Interaction Hint
            Row(
              key: const Key('occupancy_search_hint_row'),
              children: <Widget>[
                Expanded(
                  flex: isPortrait ? 5 : 4,
                  child: SizedBox(
                    height: 32,
                    child: TextField(
                      key: const Key('occupancy_board_search'),
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 11.5),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        prefixIcon: const Icon(Icons.search, size: 15),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        hintText: AppI18n.t(
                          lang,
                          id: 'Cari Note / Nada / Pad...',
                          en: 'Search Note / Pitch / Pad...',
                        ),
                        hintStyle: const TextStyle(fontSize: 11),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: isPortrait ? 5 : 6,
                  child: Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: accent.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          Icons.info_outline_rounded,
                          size: 13,
                          color: accent,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            isAndroid
                                ? AppI18n.t(
                                    lang,
                                    id: 'Klik: Preview | Tahan: Terapkan ke Layer',
                                    en: 'Tap: Preview | Hold: Apply to Layer',
                                  )
                                : AppI18n.t(
                                    lang,
                                    id: 'Klik Kiri: Preview Suara | Klik Kanan (Tahan di HP): Terapkan ke Layer',
                                    en: 'Left-Click: Preview Sound | Right-Click (Hold on Phone): Apply to Layer',
                                  ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: DtxTouchColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
        );

        Widget buildGrid(double maxWidth) {
          final cols = activeCols;
          final ultraDense = cols >= 5 || (isPortrait && cols >= 3);
          return GridView.builder(
            key: const Key('midi_note_occupancy_grid'),
            shrinkWrap: !widget.scrollable,
            physics: widget.scrollable
                ? null
                : const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              crossAxisSpacing: ultraDense ? 4 : 6,
              mainAxisSpacing: ultraDense ? 4 : 6,
              mainAxisExtent: cols >= 6 ? 44 : (ultraDense ? 48 : 56),
            ),
            itemCount: notes.length,
            itemBuilder: (context, idx) {
              final n = notes[idx];
              final occ = occupancy[n] ?? const <MidiNoteOccupant>[];
              final isOccupied = occ.isNotEmpty;
              final isCurrent = n == currentNote;
              final isPreviewing = n == _previewingNote;
              final inDtxVoiceRange =
                  n >= kMinVoiceMidiNote && n <= kMaxVoiceMidiNote;
              final pitch = _notePitchOnly(n);

              return InkWell(
                key: Key('occupancy_note_cell_$n'),
                onTap: () => _handleNotePreview(n),
                onSecondaryTap: () => _handleNoteAssignConfirm(n, occ),
                onLongPress: () => _handleNoteAssignConfirm(n, occ),
                borderRadius: BorderRadius.circular(ultraDense ? 7 : 9),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  padding: EdgeInsets.symmetric(
                    horizontal: ultraDense ? 5 : 8,
                    vertical: ultraDense ? 3 : 5,
                  ),
                  decoration: BoxDecoration(
                    color: isPreviewing
                        ? DtxTouchColors.accentKitEdit.withValues(alpha: 0.34)
                        : isCurrent
                            ? accent.withValues(alpha: 0.22)
                            : isOccupied
                                ? DtxTouchColors.surfaceElevated
                                : DtxTouchColors.bg,
                    borderRadius: BorderRadius.circular(ultraDense ? 7 : 9),
                    border: Border.all(
                      width: (isPreviewing || isCurrent) ? 2.0 : 1.0,
                      color: isPreviewing
                          ? DtxTouchColors.accentKitEdit
                          : isCurrent
                              ? accent
                              : isOccupied
                                  ? accent.withValues(alpha: 0.42)
                                  : DtxTouchColors.connectedGreen
                                      .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              '$n ($pitch)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: ultraDense ? 10 : 11.5,
                                fontWeight: FontWeight.w800,
                                color: isCurrent
                                    ? accent
                                    : DtxTouchColors.textPrimary,
                              ),
                            ),
                          ),
                          if (!ultraDense) ...<Widget>[
                            const SizedBox(width: 4),
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: !inDtxVoiceRange
                                    ? const Text(
                                        'EXT',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 8.5,
                                          color: DtxTouchColors.textSecondary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      )
                                    : !isOccupied
                                        ? Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 4,
                                              vertical: 1,
                                            ),
                                            decoration: BoxDecoration(
                                              color: DtxTouchColors
                                                  .connectedGreen
                                                  .withValues(alpha: 0.16),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              AppI18n.t(
                                                lang,
                                                id: '[KOSONG / AVAILABLE]',
                                                en: '[AVAILABLE]',
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 8.5,
                                                fontWeight: FontWeight.w800,
                                                color: DtxTouchColors
                                                    .connectedGreen,
                                              ),
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 1),
                      Text(
                        isOccupied
                            ? occ.map((e) => e.summary).join(' · ')
                            : inDtxVoiceRange
                                ? AppI18n.t(
                                    lang,
                                    id: ultraDense
                                        ? 'KOSONG'
                                        : 'Siap dipakai untuk Layer A/B/C/D',
                                    en: ultraDense
                                        ? 'FREE'
                                        : 'Available for Layer A/B/C/D',
                                  )
                                : AppI18n.t(
                                    lang,
                                    id: 'KOSONG (MIDI Out)',
                                    en: 'FREE (MIDI Out)',
                                  ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: ultraDense ? 9 : 10,
                          color: isOccupied
                              ? DtxTouchColors.textPrimary
                              : DtxTouchColors.connectedGreen
                                  .withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        }

        if (widget.scrollable) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              header,
              Expanded(
                child: LayoutBuilder(
                  builder: (_, c) => buildGrid(c.maxWidth),
                ),
              ),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            header,
            LayoutBuilder(
              builder: (_, c) => buildGrid(c.maxWidth),
            ),
          ],
        );
      },
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}
