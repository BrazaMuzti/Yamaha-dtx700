// Tab 3 — Hardware USB-MIDI Bulk Dump (Receive & Transmit)
//
// Musician-friendly DTX-700 hardware transfer hub with automatic USB-MIDI port
// selection, Receive (pull 60 User Kits or current kit via SysEx Bulk Dump
// Request), Transmit (send selected kit or full .kit700 library to the module),
// integrity verification, and live progress bars — with zero raw hex dumps.

import 'dart:io';
import 'dart:typed_data';

import 'package:dtx700_app/core/dtx700_core.dart';
import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../midi/midi_service.dart';
import '../widgets/midi_port_selector.dart';
import '../widgets/studio_widgets.dart';

class BulkDumpTab extends StatefulWidget {
  const BulkDumpTab({
    super.key,
    required this.container,
    required this.selected,
    required this.midiController,
    required this.onBankReceived,
    required this.onSingleKitReceived,
  });

  final Kit700Container? container;
  final int selected;
  final Dtx700MidiController midiController;
  final void Function(Kit700Container container, String sourceLabel)
      onBankReceived;
  final void Function(int targetIndex, Uint8List record) onSingleKitReceived;

  @override
  State<BulkDumpTab> createState() => _BulkDumpTabState();
}

class _BulkDumpTabState extends State<BulkDumpTab> {
  final TextEditingController _syxPath =
      TextEditingController(text: '/tmp/dtx700_kit_backup.syx');

  bool _busy = false;
  bool _cancelRequested = false;
  double _progress = 0.0;
  String _stageText = 'Ready for Yamaha DTX700 USB-MIDI transfer';
  String? _resultMessage;
  bool _resultIsError = false;

  @override
  void dispose() {
    _syxPath.dispose();
    super.dispose();
  }

  void _cancelTransfer() {
    if (!_busy) return;
    setState(() {
      _cancelRequested = true;
      _stageText = 'Cancelling transfer...';
    });
  }

  Future<void> _receiveAllUserKits() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _cancelRequested = false;
      _progress = 0.0;
      _stageText = 'Starting 60 User Kit receive (U01–U60)...';
      _resultMessage = null;
      _resultIsError = false;
    });

    final result = await widget.midiController.receiveUserKits(
      kitCount: 60,
      onProgress: (p, status) {
        if (!mounted) return;
        setState(() {
          _progress = p;
          _stageText = status;
        });
      },
      isCancelled: () => _cancelRequested || !mounted,
    );

    if (!mounted) return;
    if (result.success && result.container != null) {
      widget.onBankReceived(
        result.container!,
        'DTX700 Hardware (${widget.midiController.connectedPort?.name ?? 'USB-MIDI'})',
      );
    }

    setState(() {
      _busy = false;
      _progress = result.success ? 1.0 : _progress;
      _stageText = result.success ? 'Receive complete' : 'Transfer stopped';
      _resultMessage = result.message;
      _resultIsError = !result.success;
    });
  }

  Future<void> _receiveCurrentKit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _cancelRequested = false;
      _progress = 0.0;
      _stageText = 'Requesting current kit from DTX700...';
      _resultMessage = null;
      _resultIsError = false;
    });

    final result = await widget.midiController.receiveCurrentKit(
      onProgress: (p, status) {
        if (!mounted) return;
        setState(() {
          _progress = p;
          _stageText = status;
        });
      },
      isCancelled: () => _cancelRequested || !mounted,
    );

    if (!mounted) return;
    if (result.success && result.singleKitRecord != null) {
      final target = widget.selected >= 0 ? widget.selected : 0;
      widget.onSingleKitReceived(target, result.singleKitRecord!);
    }

    setState(() {
      _busy = false;
      _progress = result.success ? 1.0 : _progress;
      _stageText = result.success ? 'Current kit received' : 'Transfer stopped';
      _resultMessage = result.message;
      _resultIsError = !result.success;
    });
  }

  Future<void> _transmitSelectedKit() async {
    if (_busy) return;
    final container = widget.container;
    if (container == null || container.records.isEmpty) {
      setState(() {
        _resultMessage =
            'Load a .kit700 file in the Librarian tab first to transmit a kit.';
        _resultIsError = true;
      });
      return;
    }

    final safeIndex = widget.selected.clamp(0, container.records.length - 1);
    setState(() {
      _busy = true;
      _cancelRequested = false;
      _progress = 0.0;
      _stageText = 'Preparing kit ${formatKitNumber(safeIndex)} for transmit...';
      _resultMessage = null;
      _resultIsError = false;
    });

    final result = await widget.midiController.transmitKit(
      container.records[safeIndex],
      targetKitIndex: safeIndex,
      onProgress: (p, status) {
        if (!mounted) return;
        setState(() {
          _progress = p;
          _stageText = status;
        });
      },
      isCancelled: () => _cancelRequested || !mounted,
    );

    if (!mounted) return;
    setState(() {
      _busy = false;
      _progress = result.success ? 1.0 : _progress;
      _stageText = result.success ? 'Transmit complete' : 'Transmit stopped';
      _resultMessage = result.message;
      _resultIsError = !result.success;
    });
  }

  Future<void> _transmitAllKits() async {
    if (_busy) return;
    final container = widget.container;
    if (container == null || container.records.isEmpty) {
      setState(() {
        _resultMessage =
            'Load a .kit700 library in the Librarian tab first to transmit.';
        _resultIsError = true;
      });
      return;
    }

    setState(() {
      _busy = true;
      _cancelRequested = false;
      _progress = 0.0;
      _stageText = 'Starting library transmit (${container.records.length} kits)...';
      _resultMessage = null;
      _resultIsError = false;
    });

    final result = await widget.midiController.transmitBank(
      container,
      onProgress: (p, status) {
        if (!mounted) return;
        setState(() {
          _progress = p;
          _stageText = status;
        });
      },
      isCancelled: () => _cancelRequested || !mounted,
    );

    if (!mounted) return;
    setState(() {
      _busy = false;
      _progress = result.success ? 1.0 : _progress;
      _stageText = result.success ? 'Library transmit complete' : 'Transmit stopped';
      _resultMessage = result.message;
      _resultIsError = !result.success;
    });
  }

  Future<void> _verifyLoadedBank() async {
    if (_busy) return;
    final container = widget.container;
    if (container == null || container.records.isEmpty) {
      setState(() {
        _resultMessage =
            'Load a .kit700 file in the Librarian tab first to verify its kits.';
        _resultIsError = true;
      });
      return;
    }

    setState(() {
      _busy = true;
      _cancelRequested = false;
      _progress = 0.0;
      _stageText = 'Checking kit bank integrity...';
      _resultMessage = null;
      _resultIsError = false;
    });

    final totalKits = container.records.length;
    var validKits = 0;
    var totalPackets = 0;
    var validPackets = 0;

    final batchSize = (totalKits / 6).ceil().clamp(1, totalKits);
    for (var i = 0; i < totalKits; i++) {
      final res = verifyKitRecord(container.records[i]);
      totalPackets += res.total;
      validPackets += res.valid;
      if (res.total > 0 && res.total == res.valid) {
        validKits++;
      }
      if ((i + 1) % batchSize == 0 || i == totalKits - 1) {
        await Future<void>.delayed(const Duration(milliseconds: 16));
        if (!mounted) return;
        setState(() {
          _progress = (i + 1) / totalKits;
          _stageText = 'Verified ${i + 1} of $totalKits kits...';
        });
      }
    }

    if (!mounted) return;
    final allGood = validKits == totalKits && validPackets == totalPackets;
    setState(() {
      _busy = false;
      _progress = 1.0;
      _stageText = allGood ? 'Bank verification complete' : 'Issues detected';
      _resultMessage = allGood
          ? 'All $validKits kits verified ($validPackets packets passed integrity check).'
          : '$validKits of $totalKits kits passed integrity check.';
      _resultIsError = !allGood;
    });
  }

  Future<void> _exportSelectedKitSyx() async {
    if (_busy) return;
    final container = widget.container;
    if (container == null || container.records.isEmpty) {
      setState(() {
        _resultMessage =
            'Load a .kit700 file in the Librarian tab first to export a backup.';
        _resultIsError = true;
      });
      return;
    }

    final path = _syxPath.text.trim();
    if (path.isEmpty) {
      setState(() {
        _resultMessage =
            'Please enter a destination file path for the .syx backup.';
        _resultIsError = true;
      });
      return;
    }

    final safeIndex = widget.selected.clamp(0, container.records.length - 1);
    final kitNumber = formatKitNumber(safeIndex);
    final kitName =
        readKitName(container.records[safeIndex], fallbackIndex: safeIndex);

    setState(() {
      _busy = true;
      _progress = 0.3;
      _stageText = 'Packaging $kitNumber ($kitName)...';
      _resultMessage = null;
      _resultIsError = false;
    });

    try {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      File(path).writeAsBytesSync(container.records[safeIndex]);
      if (!mounted) return;

      setState(() {
        _busy = false;
        _progress = 1.0;
        _stageText = 'Export complete';
        _resultMessage = 'Exported kit $kitNumber ($kitName) to $path.';
        _resultIsError = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _progress = 0.0;
        _stageText = 'Export failed';
        _resultMessage =
            'Could not write the backup file. Check folder permissions.';
        _resultIsError = true;
      });
    }
  }

  Future<void> _receiveSystemMemory() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _cancelRequested = false;
      _progress = 0.0;
      _stageText = 'Requesting System / Utility dump from DTX700...';
      _resultMessage = null;
      _resultIsError = false;
    });
    final res = await widget.midiController.receiveSystemDump(
      onProgress: (p, status) {
        if (mounted) setState(() { _progress = p; _stageText = status; });
      },
      isCancelled: () => _cancelRequested || !mounted,
    );
    if (!mounted) return;
    if (res.success && res.rawSysexBytes != null) {
      try {
        final path = _syxPath.text.trim().isEmpty
            ? '/tmp/dtx700_system_backup.syx'
            : _syxPath.text.trim();
        File(path).writeAsBytesSync(res.rawSysexBytes!);
      } catch (_) {}
    }
    setState(() {
      _busy = false;
      _progress = res.success ? 1.0 : _progress;
      _stageText = res.success ? 'System dump received' : 'Transfer stopped';
      _resultMessage = res.message;
      _resultIsError = !res.success;
    });
  }

  Future<void> _receiveTriggerSetups() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _cancelRequested = false;
      _progress = 0.0;
      _stageText = 'Requesting Trigger Setups (01–20) from DTX700...';
      _resultMessage = null;
      _resultIsError = false;
    });
    final res = await widget.midiController.receiveTriggerSetups(
      onProgress: (p, status) {
        if (mounted) setState(() { _progress = p; _stageText = status; });
      },
      isCancelled: () => _cancelRequested || !mounted,
    );
    if (!mounted) return;
    if (res.success && res.rawSysexBytes != null) {
      try {
        final path = _syxPath.text.trim().isEmpty
            ? '/tmp/dtx700_triggers_backup.syx'
            : _syxPath.text.trim();
        File(path).writeAsBytesSync(res.rawSysexBytes!);
      } catch (_) {}
    }
    setState(() {
      _busy = false;
      _progress = res.success ? 1.0 : _progress;
      _stageText = res.success ? 'Trigger Setups received' : 'Transfer stopped';
      _resultMessage = res.message;
      _resultIsError = !res.success;
    });
  }

  Future<void> _importAndTransmitSyx() async {
    if (_busy) return;
    final path = _syxPath.text.trim();
    if (path.isEmpty || !File(path).existsSync()) {
      setState(() {
        _resultMessage = 'File .syx tidak ditemukan: $path';
        _resultIsError = true;
      });
      return;
    }
    setState(() {
      _busy = true;
      _cancelRequested = false;
      _progress = 0.0;
      _stageText = 'Transmitting $path to DTX700...';
      _resultMessage = null;
      _resultIsError = false;
    });
    final raw = File(path).readAsBytesSync();
    final res = await widget.midiController.transmitRawSysex(
      raw,
      label: path.split(Platform.pathSeparator).last,
      onProgress: (p, status) {
        if (mounted) setState(() { _progress = p; _stageText = status; });
      },
      isCancelled: () => _cancelRequested || !mounted,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _progress = res.success ? 1.0 : _progress;
      _stageText = res.success ? 'SysEx transmit complete' : 'Transmit stopped';
      _resultMessage = res.message;
      _resultIsError = !res.success;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final container = widget.container;
    final hasLoadedBank = container != null && container.records.isNotEmpty;
    final safeIndex =
        hasLoadedBank ? widget.selected.clamp(0, container.records.length - 1) : 0;
    final selectedLabel = hasLoadedBank
        ? '${formatKitNumber(safeIndex)} · '
            '${readKitName(container.records[safeIndex], fallbackIndex: safeIndex)}'
        : 'None loaded';
    final percentText = '${(_progress * 100).round()}%';

    return ListenableBuilder(
      listenable: widget.midiController,
      builder: (context, _) {
        final connected = widget.midiController.isConnected;
        return ListView(
          padding: const EdgeInsets.only(bottom: 20),
          children: <Widget>[
            MidiConnectionCard(
              controller: widget.midiController,
              showDeviceSelector: true,
            ),
            SectionCard(
              title: 'Receive & Transmit Kits',
              subtitle:
                  'Sync User Kits (U01–U60) between this app and your Yamaha DTX700',
              icon: Icons.swap_vert_circle_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      InfoChip(
                        icon: Icons.music_note_outlined,
                        label: 'Active Kit',
                        value: selectedLabel,
                      ),
                      InfoChip(
                        icon: Icons.library_music_outlined,
                        label: 'Loaded Bank',
                        value: hasLoadedBank
                            ? '${container.records.length} kits'
                            : 'Empty',
                      ),
                      InfoChip(
                        icon: Icons.layers_outlined,
                        label: 'Packets / Kit',
                        value:
                            '${BulkRequestBuilder.editBufferRequestAddresses().length}',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      FilledButton.icon(
                        onPressed:
                            (_busy || !connected) ? null : _receiveAllUserKits,
                        icon: const Icon(Icons.download_rounded),
                        label: const Text('Receive (60 Kits)'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed:
                            (_busy || !connected) ? null : _receiveCurrentKit,
                        icon: const Icon(Icons.download_for_offline_outlined),
                        label: const Text('Receive Current Kit'),
                      ),
                      FilledButton.icon(
                        onPressed: (_busy || !connected || !hasLoadedBank)
                            ? null
                            : _transmitSelectedKit,
                        icon: const Icon(Icons.upload_rounded),
                        label: const Text('Transmit Kit'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: (_busy || !connected || !hasLoadedBank)
                            ? null
                            : _transmitAllKits,
                        icon: const Icon(Icons.drive_folder_upload_outlined),
                        label: const Text('Transmit All Kits'),
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            (_busy || !connected) ? null : _receiveTriggerSetups,
                        icon: const Icon(Icons.sensors_outlined, size: 17),
                        label: const Text('Receive Triggers (01–20)'),
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            (_busy || !connected) ? null : _receiveSystemMemory,
                        icon: const Icon(Icons.settings_backup_restore, size: 17),
                        label: const Text('Receive System/Utility'),
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            (_busy || !connected) ? null : _importAndTransmitSyx,
                        icon: const Icon(Icons.file_upload_outlined, size: 17),
                        label: const Text('Transmit .syx File'),
                      ),
                      if (_busy)
                        OutlinedButton.icon(
                          onPressed: _cancelTransfer,
                          icon: const Icon(Icons.stop_circle_outlined),
                          label: const Text('Cancel'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          _stageText,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Text(
                        percentText,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: _progress,
                      minHeight: 10,
                    ),
                  ),
                  if (_resultMessage != null) ...<Widget>[
                    const SizedBox(height: 12),
                    StatusBanner(
                      message: _resultMessage!,
                      isError: _resultIsError,
                    ),
                  ],
                ],
              ),
            ),
            SectionCard(
              title: 'Offline Verification & Backup',
              subtitle:
                  'Check bank integrity or save the active kit as a .syx file',
              icon: Icons.verified_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  TextField(
                    controller: _syxPath,
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      labelText: 'Kit backup destination (.syx)',
                      prefixIcon: Icon(Icons.save_outlined),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      FilledButton.tonalIcon(
                        onPressed: _busy ? null : _verifyLoadedBank,
                        icon: const Icon(Icons.verified_outlined),
                        label: const Text('Verify Kit Bank'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _exportSelectedKitSyx,
                        icon: const Icon(Icons.upload_file_outlined),
                        label: const Text('Export Kit Backup'),
                      ),
                    ],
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
