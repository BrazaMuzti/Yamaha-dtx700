// Authentic Yamaha DTX Touch 2-Column "Inst Selection" Sheet
//
// Left Column  : All 14 Official DTX700 Voice Categories + User Wave (001–500)
// Right Column : Complete Voice List for selected category (or renamed User Waves
//                like `001 - Kendang Kempul`) with instant search & audition preview!

import 'package:dtx700_app/core/dtx700_data_list.dart';
import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';

Future<void> showInstSelectionSheet(
  BuildContext context, {
  required Dtx700StudioController studio,
  int? layerIndex,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    enableDrag: false,
    useSafeArea: true,
    backgroundColor: DtxTouchColors.surface,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.82,
      child: _InstSelectionBody(studio: studio, layerIndex: layerIndex),
    ),
  );
}

class _InstSelectionBody extends StatefulWidget {
  const _InstSelectionBody({
    required this.studio,
    this.layerIndex,
  });

  final Dtx700StudioController studio;
  final int? layerIndex;

  @override
  State<_InstSelectionBody> createState() => _InstSelectionBodyState();
}

class _InstSelectionBodyState extends State<_InstSelectionBody> {
  late int _selectedCat;
  final TextEditingController _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.layerIndex != null) {
      widget.studio.selectVoiceLayer(widget.layerIndex!);
    }
    _selectedCat = widget.studio.activeVoiceParams.voiceCategory
        .clamp(0, kVoiceCategories.length - 1);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final studio = widget.studio;
        final accent = DtxTouchColors.accentKitEdit;
        final activeVoice = studio.activeVoiceParams;
        final q = _search.text.trim().toLowerCase();
        final isUserWave = _selectedCat == kUserWaveCategoryIndex;

        final List<(int, String)> rightItems;
        if (isUserWave) {
          rightItems = <(int, String)>[
            for (final w in studio.waveLibrary)
              if (q.isEmpty ||
                  w.formattedNumber.contains(q) ||
                  w.name.toLowerCase().contains(q))
                (w.number, w.formattedWithName),
          ];
        } else {
          final entries = kDtxVoiceCategories[_selectedCat].entries;
          rightItems = <(int, String)>[
            for (final e in entries)
              if (q.isEmpty ||
                  e.formatted.toLowerCase().contains(q))
                (e.number, e.formatted),
          ];
        }

        return Column(
          children: <Widget>[
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 10, 6),
              child: Row(
                children: <Widget>[
                  Icon(Icons.library_music_outlined, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Inst Selection · ${studio.selectedZone.id} (${kVoiceLayerNames[studio.activeLayerIndex]})',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Aktif: ${kVoiceCategories[activeVoice.voiceCategory.clamp(0, kVoiceCategories.length - 1)]} / ${studio.activeVoiceLabel}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: accent),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    key: const Key('inst_stop_preview_button'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: studio.isAnyAuditionPlaying
                          ? Colors.redAccent.withValues(alpha: 0.24)
                          : DtxTouchColors.surfaceElevated,
                      foregroundColor: studio.isAnyAuditionPlaying
                          ? Colors.redAccent
                          : DtxTouchColors.textPrimary,
                    ),
                    onPressed: studio.stopAllAudition,
                    icon: const Icon(Icons.stop_rounded, size: 16),
                    label: const Text(
                      'Stop Preview',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      studio.stopAllAudition();
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),

            // Search bar
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: isUserWave
                      ? 'Cari User Wave (001–500 atau nama custom)...'
                      : 'Cari Voice di ${kVoiceCategories[_selectedCat]}...',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  isDense: true,
                ),
              ),
            ),

            const Divider(height: 1),

            // 2-Column Split: Categories (Left) | Voices (Right)
            Expanded(
              child: Row(
                children: <Widget>[
                  // Left Column: Categories
                  Container(
                    width: 152,
                    decoration: BoxDecoration(
                      color: DtxTouchColors.bg,
                      border: Border(
                        right: BorderSide(
                          color: DtxTouchColors.border.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                    child: ListView.builder(
                      itemCount: kVoiceCategories.length,
                      itemBuilder: (context, idx) {
                        final selected = idx == _selectedCat;
                        final count = idx == kUserWaveCategoryIndex
                            ? studio.waveLibrary.length
                            : kDtxVoiceCategories[idx].entries.length;
                        return InkWell(
                          onTap: () => setState(() => _selectedCat = idx),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? accent.withValues(alpha: 0.2)
                                  : Colors.transparent,
                              border: Border(
                                left: BorderSide(
                                  width: 3,
                                  color: selected ? accent : Colors.transparent,
                                ),
                              ),
                            ),
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    kVoiceCategories[idx],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: selected
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                      color: selected
                                          ? accent
                                          : DtxTouchColors.textPrimary,
                                    ),
                                  ),
                                ),
                                Text(
                                  '$count',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: DtxTouchColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  // Right Column: Voices / User Waves
                  Expanded(
                    child: ListView.separated(
                      itemCount: rightItems.length,
                      separatorBuilder: (_, __) => Divider(
                        height: 1,
                        color: DtxTouchColors.border.withValues(alpha: 0.3),
                      ),
                      itemBuilder: (context, idx) {
                        final (voiceNum, label) = rightItems[idx];
                        final isSelected =
                            activeVoice.voiceCategory == _selectedCat &&
                                activeVoice.voiceNumber == voiceNum;
                        final isFav =
                            studio.isVoiceFavorite(_selectedCat, voiceNum);
                        final isPlaying =
                            studio.isAuditionPlaying('voice:$_selectedCat:$voiceNum');
                        return ListTile(
                          dense: true,
                          selected: isSelected,
                          selectedTileColor: accent.withValues(alpha: 0.16),
                          leading: IconButton(
                            key: Key('inst_play_stop_${_selectedCat}_$voiceNum'),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 28,
                            ),
                            tooltip: isPlaying ? 'Stop Preview' : 'Play Full Preview',
                            onPressed: () {
                              if (isPlaying) {
                                studio.stopAllAudition();
                              } else {
                                studio.assignVoiceToActiveLayer(
                                  _selectedCat,
                                  voiceNum,
                                  previewHit: true,
                                  enableLayer: true,
                                );
                              }
                            },
                            icon: Icon(
                              isPlaying
                                  ? Icons.stop_circle_rounded
                                  : Icons.play_circle_outline_rounded,
                              size: 20,
                              color: isPlaying
                                  ? Colors.redAccent
                                  : accent,
                            ),
                          ),
                          title: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                              color: isSelected
                                  ? accent
                                  : DtxTouchColors.textPrimary,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (isFav)
                                const Icon(
                                  Icons.star_rounded,
                                  size: 16,
                                  color: Colors.amberAccent,
                                ),
                              if (isSelected)
                                Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: Icon(
                                    Icons.check_circle,
                                    size: 17,
                                    color: accent,
                                  ),
                                ),
                            ],
                          ),
                          onTap: () {
                            studio.assignVoiceToActiveLayer(
                              _selectedCat,
                              voiceNum,
                              previewHit: true,
                              enableLayer: true,
                            );
                          },
                        );
                      },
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
