// Menu G — File (Yamaha DTX-700)
// Sub-menus: Save | Load | Rename | Delete | Format | MemInfo
// Directly integrated with local `.kit700` file loading/saving AND SysEx
// Bulk Dump transfer!

import 'dart:io';

import 'package:dtx700_app/core/dtx700_core.dart';
import 'package:flutter/material.dart';

import '../models/dtx700_state.dart';
import '../tabs/bulk_dump_tab.dart';
import '../widgets/kit_job_dialog.dart';
import '../widgets/param_controls.dart';
import '../widgets/studio_widgets.dart';

class FileMenuPage extends StatefulWidget {
  const FileMenuPage({
    super.key,
    required this.studio,
    required this.defaultKitPath,
  });

  final Dtx700StudioController studio;
  final String defaultKitPath;

  @override
  State<FileMenuPage> createState() => _FileMenuPageState();
}

class _FileMenuPageState extends State<FileMenuPage> {
  int _sub = 0; // 0:Save, 1:Load, 2:Rename, 3:Delete, 4:Format, 5:MemInfo, 6:Bulk Dump
  late final TextEditingController _filePath = TextEditingController(
    text: widget.studio.kitPath ?? widget.defaultKitPath,
  );
  final TextEditingController _renameTo =
      TextEditingController(text: '/tmp/MY_KITS.kit700');

  static const List<String> _tabs = <String>[
    'Save',
    'Load',
    'Rename',
    'Delete',
    'Format',
    'MemInfo',
    'Bulk Dump',
  ];

  static const List<String> _fileTypes = <String>[
    'All Kit (.kit700)',
    'All Data (.T7A)',
    'Single Kit (.T7K / .kit)',
    'Trigger Setup (.T7T)',
  ];

  @override
  void dispose() {
    _filePath.dispose();
    _renameTo.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _executeLoad() {
    final path = _filePath.text.trim();
    if (path.isEmpty) {
      _snack('Please enter a file path.');
      return;
    }
    final type = widget.studio.file.fileType;
    if (type.contains('.T7A') || path.toLowerCase().endsWith('.t7a')) {
      _snack(widget.studio.importNativeAllData(path));
      return;
    }
    if (type.contains('.T7T') || path.toLowerCase().endsWith('.t7t')) {
      _snack(widget.studio.importTriggerSetupFile(path));
      return;
    }
    if (type.contains('.T7K') ||
        path.toLowerCase().endsWith('.t7k') ||
        path.toLowerCase().endsWith('.kit')) {
      final idx = widget.studio.selectedKitIndex.clamp(
        0,
        (widget.studio.container?.records.length ?? 1) - 1,
      );
      _snack(widget.studio.importSingleKitFile(idx, path));
      return;
    }
    try {
      final container = Kit700Container.fromFile(path);
      widget.studio.setLoadedContainer(container, path);
      _snack('Loaded ${container.records.length} kits from $path.');
    } catch (_) {
      widget.studio.setLoadError('Could not load .kit700 file at $path.');
      _snack('Failed to load .kit700 file.');
    }
  }

  void _executeSave() {
    final path = _filePath.text.trim();
    if (path.isEmpty) return;
    final type = widget.studio.file.fileType;
    if (type.contains('.T7A') || path.toLowerCase().endsWith('.t7a')) {
      _snack(widget.studio.exportNativeAllData(path));
      return;
    }
    if (type.contains('.T7T') || path.toLowerCase().endsWith('.t7t')) {
      _snack(widget.studio.exportTriggerSetupFile(path));
      return;
    }
    if (type.contains('.T7K') ||
        path.toLowerCase().endsWith('.t7k') ||
        path.toLowerCase().endsWith('.kit')) {
      final idx = widget.studio.selectedKitIndex.clamp(
        0,
        (widget.studio.container?.records.length ?? 1) - 1,
      );
      _snack(widget.studio.exportSingleKitFile(idx, path));
      return;
    }
    final container = widget.studio.container;
    if (container == null) {
      _snack('Load or receive a kit bank first before saving.');
      return;
    }
    try {
      container.writeFile(path);
      widget.studio.markSaved();
      _snack('Saved ${container.records.length} kits to $path.');
    } catch (_) {
      _snack('Could not save file. Check folder permissions.');
    }
  }

  void _executeRename() {
    final srcPath = _filePath.text.trim();
    final dstPath = _renameTo.text.trim();
    if (srcPath.isEmpty || dstPath.isEmpty) return;
    try {
      final f = File(srcPath);
      if (!f.existsSync()) {
        _snack('Source file not found: $srcPath');
        return;
      }
      f.renameSync(dstPath);
      _filePath.text = dstPath;
      _snack('Renamed file to $dstPath.');
    } catch (_) {
      _snack('Could not rename file.');
    }
  }

  Future<void> _executeDelete() async {
    final path = _filePath.text.trim();
    if (path.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Delete File'),
        content: Text('Delete "$path" from disk?'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final f = File(path);
      if (f.existsSync()) {
        f.deleteSync();
        _snack('Deleted $path.');
      } else {
        _snack('File does not exist: $path');
      }
    } catch (_) {
      _snack('Could not delete file.');
    }
  }

  Future<void> _executeFormat() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Format USB Memory'),
        content: const Text(
          'Format command will prepare DTX700 USB storage structure. Continue?',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Format'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    widget.studio.mutateParam(() => widget.studio.file.usbUsedMb = 0.0);
    _snack('USB memory format completed.');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final studio = widget.studio;
        final f = studio.file;

        if (_sub == 6) {
          return Column(
            children: <Widget>[
              _buildTabStrip(),
              Expanded(
                child: BulkDumpTab(
                  container: studio.container,
                  selected: studio.selectedKitIndex,
                  midiController: studio.midi,
                  onBankReceived: studio.setReceivedBank,
                  onSingleKitReceived: studio.setReceivedSingleKit,
                ),
              ),
            ],
          );
        }

        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: <Widget>[
            _buildTabStrip(),
            switch (_sub) {
              0 => SectionCard(
                  title: 'File · Save',
                  subtitle: 'Save your active .kit700 bank or DTX700 data file',
                  icon: Icons.save_alt,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      ParamDropdownRow<String>(
                        label: 'Type',
                        value: _fileTypes.contains(f.fileType)
                            ? f.fileType
                            : _fileTypes.first,
                        items: _fileTypes,
                        onChanged: (v) =>
                            studio.mutateParam(() => f.fileType = v),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _filePath,
                        decoration: const InputDecoration(
                          labelText: 'File (.kit700 / .T7A / .T7K / .T7T)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          FilledButton.icon(
                            onPressed: _executeSave,
                            icon: const Icon(Icons.save_alt),
                            label: const Text('Save File'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => showKitJobDialog(
                              context,
                              studio: studio,
                            ),
                            icon: const Icon(Icons.build_circle_outlined, size: 17),
                            label: const Text('Kit Job (Copy / Swap / Init)'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              1 => SectionCard(
                  title: 'File · Load',
                  subtitle: 'Load a .kit700 bank into Librarian & Kit Editor',
                  icon: Icons.folder_open,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      ParamDropdownRow<String>(
                        label: 'Type',
                        value: _fileTypes.contains(f.fileType)
                            ? f.fileType
                            : _fileTypes.first,
                        items: _fileTypes,
                        onChanged: (v) =>
                            studio.mutateParam(() => f.fileType = v),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _filePath,
                        decoration: const InputDecoration(
                          labelText: 'File (.kit700)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _executeLoad,
                        icon: const Icon(Icons.folder_open),
                        label: const Text('Load File'),
                      ),
                    ],
                  ),
                ),
              2 => SectionCard(
                  title: 'File · Rename',
                  subtitle: 'Rename a local DTX700 file on disk',
                  icon: Icons.drive_file_rename_outline,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      ParamDropdownRow<String>(
                        label: 'Type',
                        value: _fileTypes.contains(f.fileType)
                            ? f.fileType
                            : _fileTypes.first,
                        items: _fileTypes,
                        onChanged: (v) =>
                            studio.mutateParam(() => f.fileType = v),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _filePath,
                        decoration: const InputDecoration(
                          labelText: 'File (Current Path)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _renameTo,
                        decoration: const InputDecoration(
                          labelText: 'Name (New File Path)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: _executeRename,
                        icon: const Icon(Icons.drive_file_rename_outline),
                        label: const Text('Rename File'),
                      ),
                    ],
                  ),
                ),
              3 => SectionCard(
                  title: 'File · Delete',
                  subtitle: 'Delete a saved DTX700 file',
                  icon: Icons.delete_outline,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      ParamDropdownRow<String>(
                        label: 'Type',
                        value: _fileTypes.contains(f.fileType)
                            ? f.fileType
                            : _fileTypes.first,
                        items: _fileTypes,
                        onChanged: (v) =>
                            studio.mutateParam(() => f.fileType = v),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _filePath,
                        decoration: const InputDecoration(
                          labelText: 'File to Delete',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _executeDelete,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Delete File'),
                      ),
                    ],
                  ),
                ),
              4 => SectionCard(
                  title: 'File · Format',
                  subtitle: 'Initialize DTX700 USB storage structure',
                  icon: Icons.disc_full_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const StatusBanner(
                        icon: Icons.info_outline,
                        message:
                            'Formatting prepares a clean Yamaha DTX700 folder layout.',
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: _executeFormat,
                        icon: const Icon(Icons.warning_amber_rounded),
                        label: const Text('Format USB Memory'),
                      ),
                    ],
                  ),
                ),
              _ => SectionCard(
                  title: 'File · MemInfo',
                  subtitle: 'Loaded bank & USB storage overview',
                  icon: Icons.storage_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: <Widget>[
                          InfoChip(
                            icon: Icons.library_music_outlined,
                            label: 'Loaded Kits',
                            value: studio.container != null
                                ? '${studio.container!.records.length} kits'
                                : 'None',
                          ),
                          InfoChip(
                            icon: Icons.usb,
                            label: 'USB Used',
                            value:
                                '${f.usbUsedMb.toStringAsFixed(1)} MB / ${f.usbTotalMb.toStringAsFixed(0)} MB',
                          ),
                          InfoChip(
                            icon: Icons.check_circle_outline,
                            label: 'Status',
                            value: studio.hasUnsavedChanges
                                ? 'Unsaved changes'
                                : 'Saved',
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: (f.usbUsedMb / f.usbTotalMb).clamp(0.0, 1.0),
                          minHeight: 12,
                        ),
                      ),
                    ],
                  ),
                ),
            },
          ],
        );
      },
    );
  }

  Widget _buildTabStrip() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: <Widget>[
            for (var i = 0; i < _tabs.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(_tabs[i]),
                  selected: _sub == i,
                  onSelected: (_) => setState(() => _sub = i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
