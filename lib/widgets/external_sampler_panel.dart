// External Low-Latency Polyphonic WAV Sampler Panel & Cross-Platform File Browser
//
// Features:
//   - Audio Output Device selector (Linux ALSA/PipeWire, Windows WASAPI, Android AAudio/Oboe)
//   - Sample Rate (44.1 kHz / 48 kHz) & Buffer Size (64 / 128 / 256 / 512 / 1024 frames)
//     with live estimated latency readout (ms) & 64-voice polyphony meter
//   - Sampler Master Volume (0%–150%) + Soft-Knee Limiter toggle + Stop All Panic
//   - Save / Load Sampler Bank (.smp700) per-kit external WAV presets
//   - Quick Assign for Active Pad Zone & Layer A–D + Full Active Kit WAV Mappings table
//   - Built-in Cross-Platform WAV & .smp700 File Browser (Linux, Windows, Android)
//     with optional native Linux zenity/kdialog system picker button

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../audio/external_wav_sampler.dart';
import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';

/// Default path for saving/loading `.smp700` Sampler Bank files.
String defaultSamplerBankPath() {
  if (kIsWeb) return 'dtx700_sampler_bank.smp700';
  try {
    final home = Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        Platform.environment['APPDATA'];
    if (home != null && home.isNotEmpty) {
      final sep = Platform.pathSeparator;
      return '$home$sep.dtx700_studio${sep}dtx700_bank.smp700';
    }
  } catch (_) {
    // Fallback below.
  }
  return '${Directory.systemTemp.path}${Platform.pathSeparator}dtx700_bank.smp700';
}

String _resolveInitialDirectory(String? initialPath) {
  if (initialPath != null && initialPath.trim().isNotEmpty) {
    final trimmed = initialPath.trim();
    final f = File(trimmed);
    if (f.existsSync()) return f.parent.path;
    final d = Directory(trimmed);
    if (d.existsSync()) return d.path;
    if (f.parent.existsSync()) return f.parent.path;
  }
  if (!kIsWeb) {
    if (Platform.isAndroid) {
      for (final candidate in const <String>[
        '/storage/emulated/0/Music',
        '/storage/emulated/0/Download',
        '/storage/emulated/0',
        '/sdcard',
      ]) {
        if (Directory(candidate).existsSync()) return candidate;
      }
    }
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (home != null && Directory(home).existsSync()) {
      return home;
    }
  }
  return Directory.current.path;
}

Future<String?> _trySystemNativePicker({
  required String title,
  required List<String> allowedExtensions,
  required bool saveMode,
  String? initialPath,
}) async {
  if (kIsWeb || !Platform.isLinux) return null;
  final extFilter = allowedExtensions.map((e) => '*$e').join(' ');
  try {
    final args = <String>[
      '--file-selection',
      '--title=$title',
      if (saveMode) '--save',
      if (saveMode) '--confirm-overwrite',
      if (initialPath != null && initialPath.isNotEmpty) '--filename=$initialPath',
      '--file-filter=Audio / Bank ($extFilter) | $extFilter',
      '--file-filter=All Files | *',
    ];
    final res = await Process.run('zenity', args);
    if (res.exitCode == 0) {
      final picked = (res.stdout as String).trim();
      if (picked.isNotEmpty) return picked;
    }
    return null;
  } catch (_) {
    // Try kdialog as secondary fallback on KDE desktops.
    try {
      final res = await Process.run('kdialog', <String>[
        saveMode ? '--getsavefilename' : '--getopenfilename',
        _resolveInitialDirectory(initialPath),
        extFilter,
        '--title',
        title,
      ]);
      if (res.exitCode == 0) {
        final picked = (res.stdout as String).trim();
        if (picked.isNotEmpty) return picked;
      }
    } catch (_) {
      // Built-in browser remains available.
    }
    return null;
  }
}

/// Cross-platform WAV / `.smp700` file browser dialog (works on Linux, Windows,
/// and Android internal storage / SD Card without requiring external packages).
Future<String?> showExternalWavBrowserDialog(
  BuildContext context, {
  String title = 'Browse WAV File (16-bit / 24-bit · 44.1 / 48 kHz)',
  String? initialPath,
  List<String> allowedExtensions = const <String>['.wav'],
  bool saveMode = false,
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _CrossPlatformFileBrowserDialog(
      title: title,
      initialPath: initialPath,
      allowedExtensions: allowedExtensions,
      saveMode: saveMode,
    ),
  );
}

class _CrossPlatformFileBrowserDialog extends StatefulWidget {
  const _CrossPlatformFileBrowserDialog({
    required this.title,
    this.initialPath,
    required this.allowedExtensions,
    required this.saveMode,
  });

  final String title;
  final String? initialPath;
  final List<String> allowedExtensions;
  final bool saveMode;

  @override
  State<_CrossPlatformFileBrowserDialog> createState() =>
      _CrossPlatformFileBrowserDialogState();
}

class _CrossPlatformFileBrowserDialogState
    extends State<_CrossPlatformFileBrowserDialog> {
  late String _currentDir;
  late final TextEditingController _pathCtrl;
  List<FileSystemEntity> _entries = <FileSystemEntity>[];
  String? _error;

  @override
  void initState() {
    super.initState();
    _currentDir = _resolveInitialDirectory(widget.initialPath);
    _pathCtrl = TextEditingController(
      text: widget.initialPath ?? _currentDir,
    );
    _loadDirectory(_currentDir);
  }

  @override
  void dispose() {
    _pathCtrl.dispose();
    super.dispose();
  }

  void _loadDirectory(String path) {
    if (kIsWeb) return;
    try {
      final dir = Directory(path);
      if (!dir.existsSync()) {
        setState(() => _error = 'Folder tidak ditemukan: $path');
        return;
      }
      final raw = dir.listSync(followLinks: false);
      final dirs = <Directory>[];
      final files = <File>[];
      for (final e in raw) {
        final name = e.path.split(RegExp(r'[/\\]')).last;
        if (name.startsWith('.')) continue;
        if (e is Directory) {
          dirs.add(e);
        } else if (e is File) {
          final lower = name.toLowerCase();
          if (widget.allowedExtensions.isEmpty ||
              widget.allowedExtensions.any(lower.endsWith)) {
            files.add(e);
          }
        }
      }
      dirs.sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
      files.sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
      setState(() {
        _currentDir = dir.path;
        _entries = <FileSystemEntity>[...dirs, ...files];
        _error = null;
      });
    } catch (e) {
      setState(() => _error = 'Tidak dapat membuka folder: $e');
    }
  }

  void _goUp() {
    final parent = Directory(_currentDir).parent;
    if (parent.path != _currentDir) {
      _loadDirectory(parent.path);
    }
  }

  List<(String, String)> _quickRoots() {
    if (kIsWeb) return const <(String, String)>[];
    final out = <(String, String)>[];
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (home != null && Directory(home).existsSync()) {
      out.add(('Home', home));
    }
    if (Platform.isAndroid) {
      for (final r in const <(String, String)>[
        ('Internal Storage', '/storage/emulated/0'),
        ('Music', '/storage/emulated/0/Music'),
        ('Download', '/storage/emulated/0/Download'),
        ('SD Card', '/storage'),
      ]) {
        if (Directory(r.$2).existsSync()) out.add(r);
      }
    } else if (Platform.isLinux) {
      for (final r in const <(String, String)>[
        ('/media (USB)', '/media'),
        ('/tmp', '/tmp'),
      ]) {
        if (Directory(r.$2).existsSync()) out.add(r);
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final accent = DtxTouchColors.accentKitEdit;
    final roots = _quickRoots();
    return AlertDialog(
      backgroundColor: DtxTouchColors.surface,
      title: Row(
        children: <Widget>[
          Icon(Icons.folder_open_rounded, color: accent, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 540,
        height: 410,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Direct Path input + Native System Picker (Linux)
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _pathCtrl,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: widget.saveMode
                          ? 'File Path Tujuan'
                          : 'Path File (${widget.allowedExtensions.join(', ')})',
                      border: const OutlineInputBorder(),
                    ),
                    style: const TextStyle(fontSize: 12),
                    onSubmitted: (v) {
                      final trimmed = v.trim();
                      if (Directory(trimmed).existsSync()) {
                        _loadDirectory(trimmed);
                      } else if (trimmed.isNotEmpty) {
                        Navigator.of(context).pop(trimmed);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 6),
                if (!kIsWeb && Platform.isLinux)
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await _trySystemNativePicker(
                        title: widget.title,
                        allowedExtensions: widget.allowedExtensions,
                        saveMode: widget.saveMode,
                        initialPath: _pathCtrl.text.trim(),
                      );
                      if (picked != null && context.mounted) {
                        Navigator.of(context).pop(picked);
                      }
                    },
                    icon: const Icon(Icons.open_in_new, size: 14),
                    label: const Text('System', style: TextStyle(fontSize: 11)),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // Quick Root Shortcuts + Up button
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.arrow_upward, size: 14),
                  label: const Text('Up', style: TextStyle(fontSize: 11)),
                  onPressed: _goUp,
                ),
                for (final r in roots)
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(r.$1, style: const TextStyle(fontSize: 11)),
                    onPressed: () => _loadDirectory(r.$2),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _currentDir,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                color: DtxTouchColors.textSecondary,
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(height: 6),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  _error!,
                  style: const TextStyle(fontSize: 11, color: Colors.orangeAccent),
                ),
              ),

            // Folder & WAV list
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: DtxTouchColors.bg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: DtxTouchColors.border),
                ),
                child: _entries.isEmpty
                    ? Center(
                        child: Text(
                          'Tidak ada file ${widget.allowedExtensions.join('/')} di folder ini.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: DtxTouchColors.textSecondary,
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _entries.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, idx) {
                          final e = _entries[idx];
                          final isDir = e is Directory;
                          final name = e.path.split(RegExp(r'[/\\]')).last;
                          String? sizeLabel;
                          if (e is File) {
                            try {
                              final bytes = e.lengthSync();
                              sizeLabel = bytes >= 1024 * 1024
                                  ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
                                  : '${(bytes / 1024).toStringAsFixed(0)} KB';
                            } catch (_) {}
                          }
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              isDir
                                  ? Icons.folder_rounded
                                  : Icons.audio_file_rounded,
                              size: 18,
                              color: isDir ? Colors.amberAccent : accent,
                            ),
                            title: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5),
                            ),
                            trailing: sizeLabel != null
                                ? Text(
                                    sizeLabel,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: DtxTouchColors.textSecondary,
                                    ),
                                  )
                                : null,
                            onTap: () {
                              if (isDir) {
                                _loadDirectory(e.path);
                              } else {
                                _pathCtrl.text = e.path;
                                if (!widget.saveMode) {
                                  Navigator.of(context).pop(e.path);
                                }
                              }
                            },
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            final p = _pathCtrl.text.trim();
            if (p.isNotEmpty) {
              Navigator.of(context).pop(p);
            }
          },
          child: Text(widget.saveMode ? 'Simpan Path' : 'Pilih File'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// EXTERNAL SAMPLER BANK PANEL (Used in Details -> Wave & Header Quick Access)
// ---------------------------------------------------------------------------

class ExternalSamplerPanel extends StatefulWidget {
  const ExternalSamplerPanel({
    super.key,
    required this.studio,
    this.accentColor = DtxTouchColors.accentKitEdit,
  });

  final Dtx700StudioController studio;
  final Color accentColor;

  @override
  State<ExternalSamplerPanel> createState() => _ExternalSamplerPanelState();
}

class _ExternalSamplerPanelState extends State<ExternalSamplerPanel> {
  late final TextEditingController _bankPathCtrl = TextEditingController(
    text: widget.studio.sampler.lastBankPath ?? defaultSamplerBankPath(),
  );

  Dtx700StudioController get studio => widget.studio;
  ExternalWavSamplerController get sampler => widget.studio.sampler;

  @override
  void dispose() {
    _bankPathCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _browseAndAssignWav({
    required int midiNote,
    required int layerIndex,
  }) async {
    final current = studio.samplerSlotFor(midiNote, layerIndex);
    final picked = await showExternalWavBrowserDialog(
      context,
      initialPath: current.wavFilePath,
    );
    if (picked == null || !mounted) return;
    final status = await studio.assignExternalWavToLayer(
      picked,
      midiNote: midiNote,
      layerIndex: layerIndex,
    );
    _snack(status);
  }

  Future<void> _saveBank() async {
    var path = _bankPathCtrl.text.trim();
    if (path.isEmpty) path = defaultSamplerBankPath();
    if (!path.toLowerCase().endsWith('.smp700')) {
      path = '$path.smp700';
      _bankPathCtrl.text = path;
    }
    final msg = await sampler.saveBankToFile(path);
    _snack(msg);
  }

  Future<void> _loadBank() async {
    var path = _bankPathCtrl.text.trim();
    if (path.isEmpty || !File(path).existsSync()) {
      final picked = await showExternalWavBrowserDialog(
        context,
        title: 'Load Sampler Bank (.smp700)',
        initialPath: path,
        allowedExtensions: const <String>['.smp700'],
      );
      if (picked == null || !mounted) return;
      path = picked;
      _bankPathCtrl.text = path;
    }
    final msg = await sampler.loadBankFromFile(path);
    _snack(msg);
  }

  String _padLabelForNote(int midiNote) {
    final match = kAll36PadZones
        .where((z) => z.defaultMidiNote == midiNote)
        .cast<DtxPadZone?>()
        .firstOrNull;
    if (match != null) {
      return '${studio.padDisplayName(match.id, fallback: match.id)} (Note $midiNote)';
    }
    return 'MIDI Note $midiNote';
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.accentColor;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[studio, sampler]),
      builder: (context, _) {
        final activeKitKey = studio.activeKitStorageKey;
        final activeSlot = studio.activeLayerSamplerSlot;
        final kitSlots = sampler.slotsForKit(activeKitKey);
        final mappedEntries = kitSlots.entries
            .where((e) =>
                e.value.hasWav ||
                e.value.soundSource != PadSoundSource.moduleInternal)
            .toList(growable: false);

        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
          children: <Widget>[
            // 1. ENGINE STATUS BANNER + STOP ALL PANIC
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: DtxTouchColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: accent.withValues(alpha: 0.45)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(Icons.graphic_eq_rounded, color: accent, size: 22),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'External Low-Latency WAV Sampler Engine',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'Polyphonic 64-Voice · 16/24-bit WAV (44.1/48 kHz) · Unlimited RAM (>64 MB DTX700)',
                              style: TextStyle(
                                fontSize: 11,
                                color: DtxTouchColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.tonalIcon(
                        key: const Key('sampler_panic_stop_button'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.redAccent.withValues(alpha: 0.2),
                          foregroundColor: Colors.redAccent,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => sampler.stopAllVoices(),
                        icon: const Icon(Icons.stop_circle_outlined, size: 16),
                        label: const Text(
                          'Stop All',
                          style: TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      _MetricPill(
                        label: 'Latency',
                        value:
                            '~${sampler.estimatedLatencyMs.toStringAsFixed(1)} ms',
                        color: accent,
                      ),
                      _MetricPill(
                        label: 'Polyphony',
                        value:
                            '${sampler.activeVoiceCount} / ${ExternalWavSamplerController.kMaxPolyphonyVoices}',
                        color: DtxTouchColors.connectedGreen,
                      ),
                      _MetricPill(
                        label: 'Loaded WAVs',
                        value:
                            '${sampler.loadedSampleCount} (${sampler.loadedSamplesMb.toStringAsFixed(1)} MB)',
                        color: DtxTouchColors.accentMixer,
                      ),
                      _MetricPill(
                        label: 'Active Kit',
                        value:
                            '${studio.activeKitDisplayLabel} · ${mappedEntries.length} slot',
                        color: DtxTouchColors.accentTriggerEdit,
                      ),
                    ],
                  ),
                  if (sampler.lastStatus != null) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      sampler.lastStatus!,
                      style: TextStyle(
                        fontSize: 11,
                        color: accent.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 2. AUDIO OUTPUT DEVICE, SAMPLE RATE, BUFFER SIZE, MASTER VOLUME & LIMITER
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: DtxTouchColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: DtxTouchColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Audio Engine & Low-Latency Settings',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: const Key('sampler_audio_device_dropdown'),
                          value: sampler.devices
                                  .any((d) => d.id == sampler.selectedDeviceId)
                              ? sampler.selectedDeviceId
                              : sampler.devices.first.id,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText:
                                'Audio Output Device (ALSA/PipeWire · WASAPI · AAudio)',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: sampler.devices
                              .map(
                                (d) => DropdownMenuItem<String>(
                                  value: d.id,
                                  child: Text(
                                    '${d.name} [${d.backend}]',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              )
                              .toList(growable: false),
                          onChanged: (v) {
                            if (v != null) sampler.selectAudioDevice(v);
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Refresh Audio Devices',
                        onPressed: () => sampler.refreshDevices(),
                        icon: Icon(Icons.refresh_rounded, color: accent),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Text(
                            'Sample Rate',
                            style: TextStyle(
                              fontSize: 11,
                              color: DtxTouchColors.textSecondary,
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
                              ButtonSegment<int>(
                                value: 44100,
                                label: Text('44.1 kHz',
                                    style: TextStyle(fontSize: 11)),
                              ),
                              ButtonSegment<int>(
                                value: 48000,
                                label: Text('48 kHz',
                                    style: TextStyle(fontSize: 11)),
                              ),
                            ],
                            selected: <int>{sampler.sampleRate},
                            onSelectionChanged: (s) =>
                                sampler.setSampleRate(s.first),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Buffer Size (Frames · ~${sampler.estimatedLatencyMs.toStringAsFixed(1)} ms)',
                            style: const TextStyle(
                              fontSize: 11,
                              color: DtxTouchColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: <Widget>[
                              for (final sz
                                  in ExternalWavSamplerController
                                      .kSupportedBufferSizes)
                                ChoiceChip(
                                  key: Key('sampler_buffer_$sz'),
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    '$sz',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  selected: sampler.bufferSizeFrames == sz,
                                  onSelected: (_) => sampler.setBufferSize(sz),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: <Widget>[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(Icons.volume_up_rounded, size: 18),
                          const SizedBox(width: 6),
                          Text(
                            'Master Volume: ${(sampler.masterVolume * 100).round()}%',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Text(
                            'Soft-Knee Limiter',
                            style: TextStyle(fontSize: 11.5),
                          ),
                          const SizedBox(width: 4),
                          Switch(
                            key: const Key('sampler_limiter_switch'),
                            value: sampler.limiterEnabled,
                            onChanged: (v) => sampler.setLimiterEnabled(v),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Slider(
                    key: const Key('sampler_master_volume_slider'),
                    value: sampler.masterVolume.clamp(0.0, 1.5),
                    min: 0.0,
                    max: 1.5,
                    activeColor: accent,
                    onChanged: (v) => sampler.setMasterVolume(v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 3. SAVE / LOAD SAMPLER BANK (.smp700)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: DtxTouchColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: DtxTouchColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Sampler Bank Preset (.smp700)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Simpan / muat seluruh pemetaan file .wav eksternal per Kit agar siap dipakai manggung & latihan.',
                    style: TextStyle(
                      fontSize: 11,
                      color: DtxTouchColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _bankPathCtrl,
                          style: const TextStyle(fontSize: 12),
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'File Sampler Bank (.smp700)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Browse .smp700 File',
                        onPressed: () async {
                          final p = await showExternalWavBrowserDialog(
                            context,
                            title: 'Pilih Lokasi Sampler Bank (.smp700)',
                            initialPath: _bankPathCtrl.text.trim(),
                            allowedExtensions: const <String>['.smp700'],
                            saveMode: true,
                          );
                          if (p != null) {
                            _bankPathCtrl.text = p;
                          }
                        },
                        icon: const Icon(Icons.folder_open_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      FilledButton.icon(
                        key: const Key('sampler_save_bank_button'),
                        onPressed: _saveBank,
                        icon: const Icon(Icons.save_outlined, size: 16),
                        label: const Text('Save Sampler Bank (.smp700)'),
                      ),
                      FilledButton.tonalIcon(
                        key: const Key('sampler_load_bank_button'),
                        onPressed: _loadBank,
                        icon: const Icon(Icons.file_open_outlined, size: 16),
                        label: const Text('Load Sampler Bank (.smp700)'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 4. QUICK ASSIGN FOR CURRENTLY SELECTED PAD ZONE & LAYER A-D
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: DtxTouchColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: accent.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Pad Aktif: ${_padLabelForNote(studio.selectedMidiNote)} · ${kVoiceLayerNames[studio.activeLayerIndex]}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: 4,
                        children: <Widget>[
                          for (var i = 0; i < 4; i++)
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                const <String>['A', 'B', 'C', 'D'][i],
                                style: const TextStyle(fontSize: 11),
                              ),
                              selected: studio.activeLayerIndex == i,
                              onSelected: (_) => studio.selectVoiceLayer(i),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<PadSoundSource>(
                    key: const Key('sampler_panel_source_selector'),
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    segments: const <ButtonSegment<PadSoundSource>>[
                      ButtonSegment<PadSoundSource>(
                        value: PadSoundSource.moduleInternal,
                        label: Text('Module Internal',
                            style: TextStyle(fontSize: 11)),
                      ),
                      ButtonSegment<PadSoundSource>(
                        value: PadSoundSource.externalSampler,
                        label: Text('External WAV',
                            style: TextStyle(fontSize: 11)),
                      ),
                      ButtonSegment<PadSoundSource>(
                        value: PadSoundSource.hybrid,
                        label: Text('Hybrid', style: TextStyle(fontSize: 11)),
                      ),
                    ],
                    selected: <PadSoundSource>{activeSlot.soundSource},
                    onSelectionChanged: (s) => studio.setLayerSoundSource(s.first),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              activeSlot.wavFileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (activeSlot.formatBadge != null)
                              Text(
                                activeSlot.formatBadge!,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: DtxTouchColors.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        key: const Key('sampler_panel_browse_wav_button'),
                        onPressed: () => _browseAndAssignWav(
                          midiNote: studio.selectedMidiNote,
                          layerIndex: studio.activeLayerIndex,
                        ),
                        icon: const Icon(Icons.audio_file_outlined, size: 16),
                        label: const Text('Browse WAV File'),
                      ),
                      if (activeSlot.hasWav) ...<Widget>[
                        const SizedBox(width: 6),
                        Builder(
                          builder: (context) {
                            final activeKey =
                                'sampler:${studio.activeKitStorageKey}|${ExternalWavSamplerController.slotKey(studio.selectedMidiNote, studio.activeLayerIndex)}';
                            final isPlaying = studio.isAuditionPlaying(activeKey);
                            return IconButton(
                              key: const Key('sampler_quick_play_stop_button'),
                              tooltip: isPlaying
                                  ? 'Stop WAV'
                                  : 'Play Full WAV (Auto-Stop previous)',
                              onPressed: () => studio.toggleSamplerSlotPlayStop(
                                midiNote: studio.selectedMidiNote,
                                layerIndex: studio.activeLayerIndex,
                              ),
                              icon: Icon(
                                isPlaying
                                    ? Icons.stop_circle_rounded
                                    : Icons.play_arrow_rounded,
                                color: isPlaying ? Colors.redAccent : accent,
                              ),
                            );
                          },
                        ),
                        IconButton(
                          tooltip: 'Hapus WAV',
                          onPressed: () => studio.clearExternalWavOnLayer(),
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.redAccent,
                            size: 19,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: activeSlot.muteGroup.clamp(0, 10),
                          isExpanded: true,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'Mute / Alternate Group (Hi-Hat / Choke)',
                            border: OutlineInputBorder(),
                          ),
                          items: <DropdownMenuItem<int>>[
                            for (var g = 0;
                                g <
                                    ExternalWavSamplerController
                                        .kMuteGroupLabels.length;
                                g++)
                              DropdownMenuItem<int>(
                                value: g,
                                child: Text(
                                  ExternalWavSamplerController
                                      .kMuteGroupLabels[g],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) studio.setLayerMuteGroup(v);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          const Text(
                            'Mute Module Voice',
                            style: TextStyle(fontSize: 10.5),
                          ),
                          Switch(
                            value: activeSlot.muteModuleVoice,
                            onChanged: (v) =>
                                studio.setLayerMuteModuleVoice(v),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 5. ACTIVE KIT EXTERNAL WAV MAPPINGS LIST
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: DtxTouchColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: DtxTouchColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Active Kit External WAV Mappings (${mappedEntries.length})',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (mappedEntries.isEmpty)
                    const Text(
                      'Belum ada file .wav eksternal yang dipetakan untuk Kit ini. '
                      'Klik "Browse WAV File" di atas atau buka modal Layer Sound (A–D) pada pad mana saja.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: DtxTouchColors.textSecondary,
                      ),
                    )
                  else
                    for (final entry in mappedEntries)
                      _buildMappedRow(entry.key, entry.value, accent),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMappedRow(String slotKey, ExternalSamplerSlot slot, Color accent) {
    final parts = slotKey.split(':');
    final note = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 38) : 38;
    final layerIdx = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    const letters = <String>['A', 'B', 'C', 'D'];
    final layerLetter = letters[layerIdx.clamp(0, 3)];
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: DtxTouchColors.bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DtxTouchColors.border),
      ),
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'L$layerLetter',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${_padLabelForNote(note)} · ${slot.soundSource.shortLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${slot.wavFileName}${slot.formatBadge != null ? ' · ${slot.formatBadge}' : ''}'
                  '${slot.muteGroup > 0 ? ' · MuteGrp ${slot.muteGroup}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: DtxTouchColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Builder(
            builder: (context) {
              final rowKey =
                  'sampler:${studio.activeKitStorageKey}|${ExternalWavSamplerController.slotKey(note, layerIdx)}';
              final isPlaying = studio.isAuditionPlaying(rowKey);
              return IconButton(
                key: Key('sampler_row_play_${note}_$layerIdx'),
                visualDensity: VisualDensity.compact,
                tooltip: isPlaying ? 'Stop WAV' : 'Play Full WAV',
                onPressed: () => studio.toggleSamplerSlotPlayStop(
                  midiNote: note,
                  layerIndex: layerIdx,
                ),
                icon: Icon(
                  isPlaying
                      ? Icons.stop_circle_rounded
                      : Icons.play_arrow_rounded,
                  color: isPlaying ? Colors.redAccent : accent,
                  size: 19,
                ),
              );
            },
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Change WAV',
            onPressed: () => _browseAndAssignWav(
              midiNote: note,
              layerIndex: layerIdx,
            ),
            icon: const Icon(Icons.folder_open_rounded, size: 17),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Clear WAV',
            onPressed: () => studio.clearExternalWavOnLayer(
              midiNote: note,
              layerIndex: layerIdx,
            ),
            icon: const Icon(
              Icons.delete_outline,
              color: Colors.redAccent,
              size: 17,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '$label: ',
            style: const TextStyle(
              fontSize: 10.5,
              color: DtxTouchColors.textSecondary,
            ),
          ),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
