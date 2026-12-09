// Tab — User Kit Librarian & Kit Manager (U01–U60)
//
// Displays all 60 User Kits (`U01`–`U60`) with decoded ASCII names,
// drag-and-drop reordering + Move Up/Down buttons, inline Rename dialog,
// and Edit buttons that immediately open the Kit editor and sync with
// hardware via MIDI Program Change.

import 'package:dtx700_app/core/dtx700_core.dart';
import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../widgets/studio_widgets.dart';

class LibrarianTab extends StatefulWidget {
  const LibrarianTab({
    super.key,
    required this.container,
    required this.kitPath,
    required this.defaultKitPath,
    required this.error,
    required this.selected,
    required this.hasUnsavedChanges,
    required this.onLoaded,
    required this.onError,
    required this.onSelect,
    required this.onRenameKit,
    required this.onEditKit,
    required this.onSaved,
    this.onReorderKit,
  });

  final Kit700Container? container;
  final String? kitPath;
  final String defaultKitPath;
  final String? error;
  final int selected;
  final bool hasUnsavedChanges;
  final void Function(Kit700Container, String) onLoaded;
  final void Function(String) onError;
  final void Function(int) onSelect;
  final void Function(int index, String newName) onRenameKit;
  final void Function(int index) onEditKit;
  final VoidCallback onSaved;
  final void Function(int oldIndex, int newIndex)? onReorderKit;

  @override
  State<LibrarianTab> createState() => _LibrarianTabState();
}

class _LibrarianTabState extends State<LibrarianTab> {
  late final TextEditingController _path =
      TextEditingController(text: widget.kitPath ?? widget.defaultKitPath);
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _path.dispose();
    _search.dispose();
    super.dispose();
  }

  void _load() {
    final path = _path.text.trim();
    if (path.isEmpty) {
      widget.onError('Please enter the path to a .kit700 file.');
      return;
    }
    try {
      final container = Kit700Container.fromFile(path);
      widget.onLoaded(container, path);
      _snack('Loaded ${container.records.length} drum kits.');
    } catch (_) {
      widget.onError(
        'Could not open that kit file. Check the file path and make sure it '
        'is a valid Yamaha DTX700 (.kit700) bank.',
      );
    }
  }

  void _saveAs() {
    final container = widget.container;
    if (container == null) return;
    final path = _path.text.trim();
    if (path.isEmpty) {
      widget.onError('Please enter a destination path to save the kit bank.');
      return;
    }
    try {
      container.writeFile(path);
      widget.onSaved();
      _snack('Saved ${container.records.length} kits to file.');
    } catch (_) {
      widget.onError('Could not save the kit bank. Check write permissions.');
    }
  }

  Future<void> _renameKit(int index, String currentName) async {
    final kitNumber = formatKitNumber(index);
    final updated = await showRenameKitDialog(
      context,
      kitNumber: kitNumber,
      currentName: currentName,
    );
    if (updated == null || updated == currentName) return;
    widget.onRenameKit(index, updated);
    _snack('Renamed $kitNumber to "$updated".');
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final container = widget.container;
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final canReorder =
        query.isEmpty && widget.onReorderKit != null && container != null;

    final visibleIndices = <int>[];
    if (container != null) {
      for (var i = 0; i < container.records.length; i++) {
        final number = formatKitNumber(i).toLowerCase();
        final name = readKitName(container.records[i], fallbackIndex: i);
        if (query.isEmpty ||
            number.contains(query) ||
            name.toLowerCase().contains(query)) {
          visibleIndices.add(i);
        }
      }
    }

    return CustomScrollView(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: SectionCard(
            title: 'Kit Bank File (U01–U60 Manager)',
            subtitle:
                'Drag or use Up/Down arrows to reorder User Kits, rename, or edit',
            icon: Icons.library_music_outlined,
            trailing: Wrap(
              spacing: 8,
              children: <Widget>[
                FilledButton.tonalIcon(
                  onPressed: _load,
                  icon: const Icon(Icons.folder_open, size: 18),
                  label: const Text('Load'),
                ),
                FilledButton.icon(
                  onPressed: container == null ? null : _saveAs,
                  icon: const Icon(Icons.save_alt, size: 18),
                  label: const Text('Save'),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextField(
                  controller: _path,
                  decoration: const InputDecoration(
                    labelText: 'Kit bank file (.kit700)',
                    prefixIcon: Icon(Icons.audio_file_outlined),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                if (widget.error != null) ...<Widget>[
                  const SizedBox(height: 10),
                  StatusBanner(message: widget.error!, isError: true),
                ],
                if (container != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      InfoChip(
                        icon: Icons.queue_music,
                        label: 'User Kits',
                        value: container.records.isEmpty
                            ? '0 kits'
                            : 'U01–${formatKitNumber(container.records.length - 1)} '
                                '(${container.records.length})',
                      ),
                      if (widget.selected >= 0 &&
                          widget.selected < container.records.length)
                        InfoChip(
                          icon: Icons.star_outline,
                          label: 'Selected Kit',
                          value: '${formatKitNumber(widget.selected)} · '
                              '${readKitName(container.records[widget.selected], fallbackIndex: widget.selected)}',
                        ),
                      if (widget.hasUnsavedChanges)
                        const InfoChip(
                          icon: Icons.edit_note,
                          label: 'Status',
                          value: 'Unsaved edits',
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        if (container == null)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.album_outlined,
                      size: 56,
                      color: theme.colorScheme.primary.withValues(alpha: 0.7),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No Kit Bank Loaded',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tap Load above to open your DTX700 kits (U01–U60), '
                      'reorder slots, rename them, and dial in your drum pads.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.folder_open),
                      label: const Text('Load Kit Bank'),
                    ),
                  ],
                ),
              ),
            ),
          )
        else ...<Widget>[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Filter kits by number (U01–U60) or name...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear filter',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            setState(() {});
                          },
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  isDense: true,
                ),
              ),
            ),
          ),
          if (visibleIndices.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    'No kits match "${_search.text.trim()}".',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            )
          else if (canReorder)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
              sliver: SliverReorderableList(
                itemCount: container.records.length,
                onReorder: (oldIndex, newIndex) {
                  widget.onReorderKit!(oldIndex, newIndex);
                },
                itemBuilder: (context, index) {
                  final record = container.records[index];
                  final kitNumber = formatKitNumber(index);
                  final kitName = readKitName(record, fallbackIndex: index);
                  final isSelected = index == widget.selected;

                  return Padding(
                    key: ValueKey<String>('kit_row_${index}_$kitName'),
                    padding: const EdgeInsets.only(bottom: 6),
                    child: _KitListTile(
                      index: index,
                      total: container.records.length,
                      kitNumber: kitNumber,
                      kitName: kitName,
                      selected: isSelected,
                      reorderable: true,
                      onTap: () => widget.onSelect(index),
                      onRename: () => _renameKit(index, kitName),
                      onEdit: () => widget.onEditKit(index),
                      onMoveUp: index > 0
                          ? () => widget.onReorderKit!(index, index - 1)
                          : null,
                      onMoveDown: index < container.records.length - 1
                          ? () => widget.onReorderKit!(index, index + 2)
                          : null,
                    ),
                  );
                },
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
              sliver: SliverList.separated(
                itemCount: visibleIndices.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, pos) {
                  final index = visibleIndices[pos];
                  final record = container.records[index];
                  final kitNumber = formatKitNumber(index);
                  final kitName = readKitName(record, fallbackIndex: index);
                  final isSelected = index == widget.selected;

                  return _KitListTile(
                    index: index,
                    total: container.records.length,
                    kitNumber: kitNumber,
                    kitName: kitName,
                    selected: isSelected,
                    reorderable: false,
                    onTap: () => widget.onSelect(index),
                    onRename: () => _renameKit(index, kitName),
                    onEdit: () => widget.onEditKit(index),
                  );
                },
              ),
            ),
        ],
      ],
    );
  }
}

class _KitListTile extends StatelessWidget {
  const _KitListTile({
    required this.index,
    required this.total,
    required this.kitNumber,
    required this.kitName,
    required this.selected,
    required this.reorderable,
    required this.onTap,
    required this.onRename,
    required this.onEdit,
    this.onMoveUp,
    this.onMoveDown,
  });

  final int index;
  final int total;
  final String kitNumber;
  final String kitName;
  final bool selected;
  final bool reorderable;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onEdit;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Material(
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.35)
          : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.7)
                  : scheme.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: <Widget>[
              if (reorderable) ...<Widget>[
                ReorderableDragStartListener(
                  index: index,
                  child: Icon(
                    Icons.drag_indicator,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              KitNumberBadge(kitNumber: kitNumber, highlighted: selected),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      kitName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'User Kit $kitNumber',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (reorderable) ...<Widget>[
                IconButton(
                  tooltip: 'Move Up',
                  visualDensity: VisualDensity.compact,
                  onPressed: onMoveUp,
                  icon: const Icon(Icons.arrow_upward, size: 16),
                ),
                IconButton(
                  tooltip: 'Move Down',
                  visualDensity: VisualDensity.compact,
                  onPressed: onMoveDown,
                  icon: const Icon(Icons.arrow_downward, size: 16),
                ),
              ],
              OutlinedButton.icon(
                onPressed: onRename,
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.drive_file_rename_outline, size: 15),
                label: const Text('Rename'),
              ),
              const SizedBox(width: 6),
              FilledButton.tonalIcon(
                onPressed: onEdit,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.tune, size: 15),
                label: const Text('Edit'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
