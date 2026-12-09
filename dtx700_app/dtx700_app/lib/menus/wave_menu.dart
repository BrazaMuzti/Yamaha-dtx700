// Menu F — Wave (Yamaha DTX-700)
// Sub-menus:
//   - Wave List (001–500) : Complete 500-slot User Wave Manager with:
//       * Columns: Slot No (001–500), Nama Custom / Aktif, Nama Default / File Asli,
//         Status (Default / Renamed / Linked File), & Quick Actions
//       * "Sync / Scan Folder USB DTX700" (.wav & .kit700 auto-linker)
//       * Fast Inline Rename (click edit icon ✎ or double-click name -> Enter to save)
//       * "Import / Paste Daftar Nama (.txt / .csv)" & "Export Daftar Nama"
//       * "Simpan Perubahan (Save Wave Names)" -> persistent dtx700_wave_names.json
//       * "Reset ke Default" per slot & Reset All with confirmation
//       * Reorder slots with automatic Kit User Wave reference remapping
//   - Common    : PlayMode, Start, Loop, End, Decay, HHCtrlSens, Name +
//                 16-bit 44.1 kHz WAV converter & waveform preview
//   - Job       : Import (Wave, PadAssign), ImportAll, Normalize (Ratio),
//                 Delete, DeleteAll, Optimize
//   - MemInfo   : 64 MB internal Wave memory readout

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dtx700_app/core/dtx700_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';
import '../wav_encoder.dart';
import '../widgets/external_sampler_panel.dart';
import '../widgets/param_controls.dart';
import '../widgets/rotary_controls.dart';
import '../widgets/studio_widgets.dart';

class WaveMenuPage extends StatefulWidget {
  const WaveMenuPage({
    super.key,
    required this.studio,
    this.initialSubTab = 0,
  });

  final Dtx700StudioController studio;
  final int initialSubTab;

  @override
  State<WaveMenuPage> createState() => _WaveMenuPageState();
}

class _WaveMenuPageState extends State<WaveMenuPage> {
  late int _sub = widget.initialSubTab.clamp(0, 4); // 0:Wave List, 1:Common, 2:Job, 3:MemInfo, 4:External Sampler
  late final TextEditingController _waveName =
      TextEditingController(text: widget.studio.wave.name);
  final TextEditingController _inputWav = TextEditingController();
  final TextEditingController _outputWav =
      TextEditingController(text: '/tmp/dtx700_export.wav');
  final TextEditingController _waveSearch = TextEditingController();
  final TextEditingController _usbFolderCtrl = TextEditingController(
    text: '/media',
  );

  // Inline editing state for fast row rename (001–500)
  int? _inlineEditIndex;
  final TextEditingController _inlineCtrl = TextEditingController();

  bool _hideDefaultWaves = false;
  bool _scanningUsb = false;
  String? _usbScanBanner;
  bool _usbScanError = false;

  bool _busy = false;
  double _progress = 0.0;
  String _stageText = 'Select a WAV sample to convert (44.1 kHz 16-bit Mono)';
  String? _statusMsg;
  bool _statusIsError = false;
  Int16List? _pcm;
  double? _durationSec;

  static const List<String> _tabs = <String>[
    'Wave List (001–500)',
    'Common',
    'Job',
    'MemInfo',
    'External Sampler',
  ];

  @override
  void dispose() {
    _waveName.dispose();
    _inputWav.dispose();
    _outputWav.dispose();
    _waveSearch.dispose();
    _usbFolderCtrl.dispose();
    _inlineCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _startInlineEdit(int index, DtxWaveItem item) {
    setState(() {
      _inlineEditIndex = index;
      _inlineCtrl.text = item.customName ?? item.name;
      _inlineCtrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _inlineCtrl.text.length,
      );
    });
  }

  void _commitInlineEdit(int index) {
    final text = _inlineCtrl.text.trim();
    if (text.isNotEmpty) {
      widget.studio.renameWaveSlot(index, text, autoSave: true);
      _snack(
        'Slot ${(index + 1).toString().padLeft(3, '0')} disimpan permanen sebagai "$text".',
      );
    }
    setState(() => _inlineEditIndex = null);
  }

  void _cancelInlineEdit() {
    setState(() => _inlineEditIndex = null);
  }

  Future<void> _syncAndAutoMatchFromModule() async {
    if (_scanningUsb) return;
    setState(() {
      _scanningUsb = true;
      _usbScanBanner =
          'Menarik Kit aktif dari modul DTX700 & mencocokkan User Wave #001–500...';
      _usbScanError = false;
    });
    final res = await widget.studio.syncActiveKitFromModule(
      onProgress: (_, status) {
        if (mounted) setState(() => _usbScanBanner = status);
      },
    );
    if (!mounted) return;
    setState(() {
      _scanningUsb = false;
      _usbScanBanner = res.message;
      _usbScanError = !res.success;
    });
    _snack(res.message);
  }

  Future<void> _scanUsbFolder() async {
    if (_scanningUsb) return;
    setState(() {
      _scanningUsb = true;
      _usbScanBanner = null;
      _usbScanError = false;
    });
    final res = await widget.studio.scanUsbFolderForWavs(_usbFolderCtrl.text);
    if (res.wavCount > 0 && widget.studio.persistWaveNames) {
      widget.studio.saveWaveNamesToDisk();
    }
    if (!mounted) return;
    setState(() {
      _scanningUsb = false;
      _usbScanBanner = res.message;
      _usbScanError = res.isError;
    });
    _snack(res.message);
  }

  Future<void> _showBulkImportDialog() async {
    final raw = await showDialog<String>(
      context: context,
      builder: (_) => const _BulkWaveImportDialog(),
    );
    if (raw == null || raw.trim().isEmpty || !mounted) return;
    final count = widget.studio.importWaveNamesFromText(raw);
    _snack(
      count > 0
          ? 'Berhasil mengimpor $count nama Wave ke tabel 001–500.'
          : 'Tidak ada baris nama Wave yang valid untuk diimpor.',
    );
  }

  Future<void> _showExportDialog() async {
    final csv = widget.studio.exportWaveNamesAsCsv(includeDefault: false);
    final displayCsv = csv.trim().split('\n').length <= 1
        ? widget.studio.exportWaveNamesAsCsv(includeDefault: true)
        : csv;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Export Daftar Nama Wave (.csv)'),
        content: SizedBox(
          width: 460,
          height: 300,
          child: SingleChildScrollView(
            child: SelectableText(
              displayCsv,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: displayCsv));
              if (!ctx.mounted) return;
              Navigator.of(ctx).pop();
              _snack('Daftar nama Wave (.csv) disalin ke clipboard.');
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Salin CSV'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmResetAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Semua Wave ke Default?'),
        content: const Text(
          'Semua nama custom dan tautan file pada slot 001–500 akan '
          'dikembalikan ke UserWave_001 .. UserWave_500. Lanjutkan?',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset Semua'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _inlineEditIndex = null;
    widget.studio.resetAllWavesToDefault();
    _snack('Seluruh 500 slot Wave telah dikembalikan ke Default.');
  }

  void _saveWaveNames() {
    final ok = widget.studio.saveWaveNamesToDisk();
    if (ok) {
      _snack(
        'Tersimpan permanen ke ${widget.studio.lastWaveNamesSavedPath ?? 'dtx700_wave_names.json'}.',
      );
    } else {
      _snack('Gagal menyimpan file dtx700_wave_names.json.');
    }
  }

  Future<void> _convertWav() async {
    if (_busy) return;
    final path = _inputWav.text.trim();
    if (path.isEmpty) {
      setState(() {
        _statusMsg = 'Enter the path to an uncompressed .wav file.';
        _statusIsError = true;
      });
      return;
    }

    setState(() {
      _busy = true;
      _progress = 0.15;
      _stageText = 'Decoding WAV audio...';
      _statusMsg = null;
      _statusIsError = false;
    });

    try {
      final raw = File(path).readAsBytesSync();
      final decoded = decodeWav(raw);
      await Future<void>.delayed(const Duration(milliseconds: 16));
      if (!mounted) return;

      setState(() {
        _progress = 0.5;
        _stageText = 'Mixing to mono, trimming silence & normalizing...';
      });
      final trimmed = trimAndNormalize(decoded.toMono());
      await Future<void>.delayed(const Duration(milliseconds: 16));
      if (!mounted) return;

      setState(() {
        _progress = 0.85;
        _stageText = 'Resampling to 44.1 kHz (16-bit PCM)...';
      });
      final resampled =
          resample(trimmed.samples, trimmed.sampleRate, kTargetSampleRate);
      final pcm = quantize16(resampled);
      final dur = pcm.length / kTargetSampleRate;

      widget.studio.mutateParam(() {
        widget.studio.wave.start = 0;
        widget.studio.wave.loopPoint = 0;
        widget.studio.wave.end = pcm.length;
      });

      if (!mounted) return;
      setState(() {
        _busy = false;
        _progress = 1.0;
        _pcm = pcm;
        _durationSec = dur;
        _stageText = 'Ready to export (44.1 kHz 16-bit Mono)';
        _statusMsg =
            'Converted WAV (${dur.toStringAsFixed(2)} s · ${pcm.length} samples · 44.1 kHz 16-bit Mono).';
        _statusIsError = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _progress = 0.0;
        _pcm = null;
        _durationSec = null;
        _stageText = 'Conversion failed';
        _statusMsg = 'Could not read or decode that WAV file.';
        _statusIsError = true;
      });
    }
  }

  Future<void> _exportWav() async {
    final pcm = _pcm;
    if (_busy || pcm == null) return;
    final outPath = _outputWav.text.trim();
    if (outPath.isEmpty) return;

    setState(() {
      _busy = true;
      _progress = 0.5;
      _stageText = 'Writing 16-bit 44.1 kHz WAV...';
    });

    try {
      final bytes = encodeWav16(pcm, kTargetSampleRate);
      File(outPath).writeAsBytesSync(bytes);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _progress = 1.0;
        _stageText = 'Export complete';
        _statusMsg = 'Saved DTX700 WAV to $outPath.';
        _statusIsError = false;
      });
      _snack('Exported WAV to $outPath');
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _progress = 0.0;
        _stageText = 'Export failed';
        _statusMsg = 'Could not write output WAV file.';
        _statusIsError = true;
      });
    }
  }

  void _previewSample() {
    final zone = findPadZoneById(widget.studio.wave.assignPadId);
    widget.studio.triggerPadZone(zone, 100);
    _snack(
      'Previewing "${widget.studio.wave.name}" on ${zone.id} '
      '(${widget.studio.wave.playMode}).',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final studio = widget.studio;
        final w = studio.wave;
        final zoneIds = kAll36PadZones.map((z) => z.id).toList(growable: false);

        return Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: <Widget>[
                    for (var i = 0; i < _tabs.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          key: Key('wave_subtab_$i'),
                          label: Text(_tabs[i]),
                          selected: _sub == i,
                          onSelected: (_) => setState(() => _sub = i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _sub == 4
                  ? ExternalSamplerPanel(
                      studio: studio,
                      accentColor: DtxTouchColors.accentDetails,
                    )
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 24),
                      children: <Widget>[
                        switch (_sub) {
                          0 => _buildWaveTable(context, studio),
                          1 => _buildCommon(context, studio, w),
                          2 => _buildJob(studio, w, zoneIds),
                          _ => _buildMemInfo(w),
                        },
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  // -------------------------------------------------------------------------
  // 500-SLOT WAVE MANAGER (001–500) + USB SCAN + INLINE RENAME + JSON SAVE
  // -------------------------------------------------------------------------
  Widget _buildWaveTable(BuildContext context, Dtx700StudioController studio) {
    final scheme = Theme.of(context).colorScheme;
    final q = _waveSearch.text.trim().toLowerCase();
    final filteredIndices = <int>[];
    for (var i = 0; i < studio.waveLibrary.length; i++) {
      final item = studio.waveLibrary[i];
      if (_hideDefaultWaves && item.isEmpty) continue;
      if (q.isEmpty ||
          item.formattedNumber.contains(q) ||
          item.name.toLowerCase().contains(q) ||
          item.originalOrDefaultLabel.toLowerCase().contains(q)) {
        filteredIndices.add(i);
      }
    }

    return Column(
      children: <Widget>[
        // USB Folder Scan + Bulk Import / Export / Save Wave Names toolbar
        SectionCard(
          title: 'Wave Manager (Slot 001–500) · Persistent Rename & USB Sync',
          subtitle:
              'Klik ikon ✎ atau double-click nama untuk inline rename (Enter = simpan) · Otomatis tampil di Kit → Voice (User Wave)',
          icon: Icons.format_list_numbered,
          trailing: FilledButton.icon(
            onPressed: _saveWaveNames,
            icon: Icon(
              studio.waveNamesDirty ? Icons.save : Icons.check_circle_outline,
              size: 16,
            ),
            label: Text(
              studio.waveNamesDirty
                  ? 'Simpan Perubahan (Save Wave Names) *'
                  : 'Simpan Perubahan (Save Wave Names)',
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // Sync / Scan Folder USB DTX700 (responsive on narrow mobile screens)
              LayoutBuilder(
                builder: (context, constraints) {
                  final narrow = constraints.maxWidth < 600;
                  final folderField = TextField(
                    controller: _usbFolderCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Folder USB DTX700 (.wav / .kit700)',
                      hintText: '/media/user/DTX700_USB atau D:\\DTX700',
                      prefixIcon: Icon(Icons.usb_outlined),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  );
                  final scanBtn = FilledButton.tonalIcon(
                    onPressed: _scanningUsb ? null : _scanUsbFolder,
                    icon: Icon(
                      _scanningUsb
                          ? Icons.hourglass_top_rounded
                          : Icons.folder_open_outlined,
                      size: 18,
                    ),
                    label: const Text('Sync / Scan Folder USB DTX700'),
                  );
                  final autoMatchBtn = OutlinedButton.icon(
                    onPressed:
                        _scanningUsb ? null : _syncAndAutoMatchFromModule,
                    icon: const Icon(Icons.sync_rounded, size: 17),
                    label: const Text('SysEx Auto-Match'),
                  );
                  if (narrow) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        folderField,
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[scanBtn, autoMatchBtn],
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: <Widget>[
                      Expanded(child: folderField),
                      const SizedBox(width: 8),
                      scanBtn,
                      const SizedBox(width: 6),
                      autoMatchBtn,
                    ],
                  );
                },
              ),
              if (_usbScanBanner != null) ...<Widget>[
                const SizedBox(height: 8),
                StatusBanner(
                  message: _usbScanBanner!,
                  isError: _usbScanError,
                ),
              ],
              const SizedBox(height: 10),
              // Import / Export / Reset All buttons
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: _showBulkImportDialog,
                    icon: const Icon(Icons.paste_outlined, size: 16),
                    label: const Text('Import / Paste Daftar Nama (.txt / .csv)'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _showExportDialog,
                    icon: const Icon(Icons.file_upload_outlined, size: 16),
                    label: const Text('Export Daftar Nama'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _confirmResetAll,
                    icon: const Icon(Icons.restart_alt, size: 16),
                    label: const Text('Reset Semua ke Default'),
                  ),
                  InfoChip(
                    label: 'Terisi/Renamed',
                    value: '${studio.wave.userWaveCount} / 500',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Search & Filter
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _waveSearch,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText:
                            'Cari slot (001–500), nama custom, atau file asli...',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilterChip(
                    label: const Text('Renamed / Linked Only'),
                    selected: _hideDefaultWaves,
                    onSelected: (v) => setState(() => _hideDefaultWaves = v),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Table Column Header
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.65),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(10),
                  ),
                ),
                child: const Row(
                  children: <Widget>[
                    SizedBox(
                      width: 56,
                      child: Text(
                        'Slot',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        'Nama Custom / Aktif (Double-click / ✎)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'Nama Default / File Asli',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 84,
                      child: Text(
                        'Status',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 148,
                      child: Text(
                        'Aksi',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 500-Slot Scrollable Table
              Container(
                height: 390,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.45),
                  ),
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(10),
                  ),
                ),
                child: ListView.separated(
                  itemCount: filteredIndices.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, pos) {
                    final idx = filteredIndices[pos];
                    final item = studio.waveLibrary[idx];
                    final editing = _inlineEditIndex == idx;

                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      color: editing
                          ? scheme.primaryContainer.withValues(alpha: 0.25)
                          : null,
                      child: Row(
                        children: <Widget>[
                          // 1. Slot No (001–500)
                          SizedBox(
                            width: 56,
                            child: KitNumberBadge(
                              kitNumber: item.formattedNumber,
                              highlighted: !item.isEmpty,
                            ),
                          ),
                          // 2. Nama Custom / Aktif (Inline TextField or double-click)
                          Expanded(
                            flex: 3,
                            child: editing
                                ? Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: TextField(
                                          controller: _inlineCtrl,
                                          autofocus: true,
                                          maxLength: 24,
                                          style: const TextStyle(fontSize: 12.5),
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            counterText: '',
                                            contentPadding:
                                                EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 6,
                                            ),
                                            border: OutlineInputBorder(),
                                          ),
                                          onSubmitted: (_) =>
                                              _commitInlineEdit(idx),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Simpan (Enter)',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () => _commitInlineEdit(idx),
                                        icon: const Icon(
                                          Icons.check,
                                          size: 16,
                                          color: Colors.greenAccent,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Batal',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: _cancelInlineEdit,
                                        icon: const Icon(Icons.close, size: 16),
                                      ),
                                    ],
                                  )
                                : GestureDetector(
                                    onDoubleTap: () =>
                                        _startInlineEdit(idx, item),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 4,
                                      ),
                                      child: Text(
                                        item.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: item.isEmpty
                                              ? FontWeight.normal
                                              : FontWeight.w700,
                                          color: item.status ==
                                                  WaveSlotStatus.renamed
                                              ? scheme.primary
                                              : scheme.onSurface,
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                          // 3. Nama Default / File Asli
                          Expanded(
                            flex: 2,
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Text(
                                    item.originalOrDefaultLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  if (studio
                                      .linkedZonesForWaveSlot(item.number)
                                      .isNotEmpty)
                                    Text(
                                      'Auto-Match: ${studio.linkedZonesForWaveSlot(item.number).join(', ')}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.primary,
                                      ),
                                    ),
                                  if (item.durationSec > 0)
                                    Text(
                                      '${item.durationSec.toStringAsFixed(2)}s · ${item.format}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        color: scheme.onSurfaceVariant
                                            .withValues(alpha: 0.75),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          // 4. Status Badge
                          SizedBox(
                            width: 84,
                            child: _WaveStatusBadge(status: item.status),
                          ),
                          // 5. Actions (Play/Stop, ✎, ↑, ↓, Reset)
                          SizedBox(
                            width: 148,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Builder(
                                  builder: (context) {
                                    final isPlaying =
                                        studio.isAuditionPlaying('wave:$idx');
                                    return IconButton(
                                      key: Key('wave_row_play_$idx'),
                                      tooltip: isPlaying
                                          ? 'Stop WAV'
                                          : 'Play Full WAV (Auto-Stop previous)',
                                      visualDensity: VisualDensity.compact,
                                      style: IconButton.styleFrom(
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        padding: const EdgeInsets.all(2),
                                        minimumSize: const Size(26, 26),
                                      ),
                                      onPressed: () =>
                                          studio.toggleWaveSlotPlayStop(idx),
                                      icon: Icon(
                                        isPlaying
                                            ? Icons.stop_circle_rounded
                                            : Icons.play_arrow_rounded,
                                        size: 18,
                                        color: isPlaying
                                            ? Colors.redAccent
                                            : scheme.primary,
                                      ),
                                    );
                                  },
                                ),
                                IconButton(
                                  tooltip: 'Rename Inline (✎)',
                                  visualDensity: VisualDensity.compact,
                                  style: IconButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.all(2),
                                    minimumSize: const Size(26, 26),
                                  ),
                                  onPressed: () => _startInlineEdit(idx, item),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 15,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Move Up (syncs kit references)',
                                  visualDensity: VisualDensity.compact,
                                  style: IconButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.all(2),
                                    minimumSize: const Size(26, 26),
                                  ),
                                  onPressed: idx > 0
                                      ? () {
                                          _inlineEditIndex = null;
                                          studio.reorderWaveItem(idx, idx - 1);
                                        }
                                      : null,
                                  icon: const Icon(
                                    Icons.arrow_upward,
                                    size: 15,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Move Down (syncs kit references)',
                                  visualDensity: VisualDensity.compact,
                                  style: IconButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.all(2),
                                    minimumSize: const Size(26, 26),
                                  ),
                                  onPressed: idx < studio.waveLibrary.length - 1
                                      ? () {
                                          _inlineEditIndex = null;
                                          studio.reorderWaveItem(idx, idx + 1);
                                        }
                                      : null,
                                  icon: const Icon(
                                    Icons.arrow_downward,
                                    size: 15,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Reset ke Default',
                                  visualDensity: VisualDensity.compact,
                                  style: IconButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.all(2),
                                    minimumSize: const Size(26, 26),
                                  ),
                                  onPressed: item.isEmpty
                                      ? null
                                      : () {
                                          if (_inlineEditIndex == idx) {
                                            _inlineEditIndex = null;
                                          }
                                          studio.resetWaveSlotToDefault(idx);
                                          _snack(
                                            'Slot ${item.formattedNumber} dikembalikan ke Default.',
                                          );
                                        },
                                  icon: const Icon(
                                    Icons.restart_alt,
                                    size: 15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Wave > Common + WAV Converter
  // -------------------------------------------------------------------------
  Widget _buildCommon(
    BuildContext context,
    Dtx700StudioController studio,
    WaveMenuState w,
  ) {
    return Column(
      children: <Widget>[
        SectionCard(
          title: 'Wave · Common',
          subtitle: 'User sample playback parameters & waveform preview',
          icon: Icons.graphic_eq,
          trailing: FilledButton.tonalIcon(
            onPressed: _previewSample,
            icon: const Icon(Icons.play_arrow, size: 18),
            label: const Text('Preview'),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: <Widget>[
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: _waveName,
                      maxLength: 16,
                      decoration: const InputDecoration(
                        labelText: 'Name (Wave Name)',
                        border: OutlineInputBorder(),
                        isDense: true,
                        counterText: '',
                      ),
                      onChanged: (v) => studio.mutateParam(() => w.name = v),
                    ),
                  ),
                  ParamDropdownRow<String>(
                    label: 'PlayMode',
                    value: w.playMode,
                    items: const <String>['OneShot', 'Loop', 'Reverse'],
                    width: 160,
                    onChanged: (v) => studio.mutateParam(() => w.playMode = v),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                height: 88,
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: CustomPaint(
                  painter: _WaveformPreviewPainter(
                    pcm: _pcm,
                    startFraction: w.end > 0
                        ? (w.start / math.max(1, w.end)).clamp(0.0, 1.0)
                        : 0.0,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              CompactParamGrid(
                children: <Widget>[
                  ParamSliderRow(
                    label: 'Start',
                    valueText: '${w.start} smp',
                    value: w.start.toDouble(),
                    min: 0,
                    max: math.max(1, w.end).toDouble(),
                    defaultValue: 0,
                    onChanged: (v) =>
                        studio.mutateParam(() => w.start = v.round()),
                  ),
                  ParamSliderRow(
                    label: 'Loop',
                    valueText: '${w.loopPoint} smp',
                    value: w.loopPoint.toDouble(),
                    min: 0,
                    max: math.max(1, w.end).toDouble(),
                    defaultValue: 0,
                    onChanged: (v) =>
                        studio.mutateParam(() => w.loopPoint = v.round()),
                  ),
                  ParamSliderRow(
                    label: 'End',
                    valueText: '${w.end} smp',
                    value: w.end.toDouble(),
                    min: 1,
                    max: math.max(44100, _pcm?.length ?? 88200).toDouble(),
                    defaultValue: 44100,
                    onChanged: (v) =>
                        studio.mutateParam(() => w.end = v.round()),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 12,
                children: <Widget>[
                  RotaryKnob(
                    label: 'Decay',
                    value: w.decay.toDouble(),
                    min: -64,
                    max: 63,
                    defaultValue: 0,
                    valueText: '${w.decay >= 0 ? '+' : ''}${w.decay}',
                    onChanged: (v) =>
                        studio.mutateParam(() => w.decay = v.round()),
                  ),
                  RotaryKnob(
                    label: 'HHCtrlSens',
                    value: w.hhCtrlSens.toDouble(),
                    min: -64,
                    max: 63,
                    defaultValue: 0,
                    valueText:
                        '${w.hhCtrlSens >= 0 ? '+' : ''}${w.hhCtrlSens}',
                    onChanged: (v) =>
                        studio.mutateParam(() => w.hhCtrlSens = v.round()),
                  ),
                ],
              ),
            ],
          ),
        ),
        SectionCard(
          title: 'WAV Converter (16-bit 44.1 kHz Mono)',
          subtitle: 'Trim silence, peak-normalize, and format audio for DTX700',
          icon: Icons.auto_fix_high_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              CompactParamGrid(
                children: <Widget>[
                  TextField(
                    controller: _inputWav,
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      labelText: 'Source audio file (.wav)',
                      hintText: '/path/to/drum_sample.wav',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  TextField(
                    controller: _outputWav,
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      labelText: 'Export destination (.wav)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: _busy ? null : _convertWav,
                    icon: const Icon(Icons.tune),
                    label: const Text('Convert Sample'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: (_busy || _pcm == null) ? null : _exportWav,
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Export WAV'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(_stageText, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: _progress,
                  minHeight: 10,
                ),
              ),
              if (_statusMsg != null) ...<Widget>[
                const SizedBox(height: 10),
                StatusBanner(message: _statusMsg!, isError: _statusIsError),
              ],
              if (_durationSec != null) ...<Widget>[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    InfoChip(
                      label: 'Duration',
                      value: '${_durationSec!.toStringAsFixed(2)} s',
                    ),
                    const InfoChip(
                      label: 'Format',
                      value: '44.1 kHz · 16-bit Mono',
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildJob(
    Dtx700StudioController studio,
    WaveMenuState w,
    List<String> zoneIds,
  ) {
    return SectionCard(
      title: 'Wave · Job',
      subtitle:
          'Import WAV samples to pads, normalize, delete, or optimize memory',
      icon: Icons.build_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'Import (Wave, PadAssign)',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              ParamDropdownRow<String>(
                label: 'PadAssign',
                value: w.assignPadId,
                items: zoneIds,
                width: 170,
                onChanged: (v) => studio.mutateParam(() => w.assignPadId = v),
              ),
              FilledButton.tonalIcon(
                onPressed: () {
                  studio.mutateParam(() {
                    w.userWaveCount++;
                    w.usedMb = (w.usedMb + 0.8).clamp(0.0, WaveMenuState.totalMb);
                  });
                  _snack('Imported "${w.name}" and assigned to ${w.assignPadId}.');
                },
                icon: const Icon(Icons.file_download_outlined),
                label: const Text('Import'),
              ),
              OutlinedButton(
                onPressed: () =>
                    _snack('ImportAll queued for USB WAV folder.'),
                child: const Text('ImportAll'),
              ),
            ],
          ),
          const Divider(height: 24),
          ParamSliderRow(
            label: 'Normalize (Ratio)',
            valueText: '${w.normalizeRatio.round()}%',
            value: w.normalizeRatio,
            min: 10,
            max: 100,
            defaultValue: 97,
            onChanged: (v) => studio.mutateParam(() => w.normalizeRatio = v),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              FilledButton.tonal(
                onPressed: () => _snack(
                  'Normalized "${w.name}" to ${w.normalizeRatio.round()}%.',
                ),
                child: const Text('Normalize'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  studio.mutateParam(() {
                    if (w.userWaveCount > 0) w.userWaveCount--;
                    w.usedMb = (w.usedMb - 0.8).clamp(0.0, 64.0);
                  });
                  _snack('Deleted selected User Wave.');
                },
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  studio.mutateParam(() {
                    w.userWaveCount = 0;
                    w.usedMb = 0.0;
                  });
                  _snack('Deleted all User Waves.');
                },
                icon: const Icon(Icons.delete_sweep_outlined),
                label: const Text('DeleteAll'),
              ),
              FilledButton.tonalIcon(
                onPressed: () =>
                    _snack('Wave memory defragmented & optimized (64 MB).'),
                icon: const Icon(Icons.cleaning_services_outlined),
                label: const Text('Optimize'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMemInfo(WaveMenuState w) {
    return SectionCard(
      title: 'Wave · MemInfo (64 MB Flash)',
      subtitle: 'Remaining Yamaha DTX700 internal Wave memory',
      icon: Icons.memory_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              InfoChip(
                icon: Icons.sd_storage_outlined,
                label: 'Used Wave RAM',
                value: '${w.usedMb.toStringAsFixed(1)} MB / 64.0 MB',
              ),
              InfoChip(
                icon: Icons.check_circle_outline,
                label: 'Remaining',
                value:
                    '${(WaveMenuState.totalMb - w.usedMb).toStringAsFixed(1)} MB',
              ),
              InfoChip(
                icon: Icons.audiotrack_outlined,
                label: 'Active Slots',
                value: '${w.userWaveCount} / 500',
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: (w.usedMb / WaveMenuState.totalMb).clamp(0.0, 1.0),
              minHeight: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _WaveStatusBadge extends StatelessWidget {
  const _WaveStatusBadge({required this.status});
  final WaveSlotStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Color bg, Color fg) = switch (status) {
      WaveSlotStatus.renamed => (
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
        ),
      WaveSlotStatus.linkedFile => (
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
        ),
      WaveSlotStatus.defaultSlot => (
          scheme.surfaceContainerHighest,
          scheme.onSurfaceVariant,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status.label,
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _BulkWaveImportDialog extends StatefulWidget {
  const _BulkWaveImportDialog();

  @override
  State<_BulkWaveImportDialog> createState() => _BulkWaveImportDialogState();
}

class _BulkWaveImportDialogState extends State<_BulkWaveImportDialog> {
  final TextEditingController _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Import / Paste Daftar Nama (.txt / .csv)'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Tempel daftar nama Wave per baris. Format didukung:\n'
              '• 001,Kendang Kempul\n'
              '• 002 - Gong Ageng\n'
              '• Atau satu nama per baris (mulai dari slot 001)',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ctrl,
              maxLines: 8,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '001,Kendang Kempul\n002,Ketipung Tak\n003,Gong Ageng',
                border: OutlineInputBorder(),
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
        FilledButton.icon(
          onPressed: () => Navigator.of(context).pop(_ctrl.text),
          icon: const Icon(Icons.check, size: 16),
          label: const Text('Impor Nama'),
        ),
      ],
    );
  }
}

class _WaveformPreviewPainter extends CustomPainter {
  const _WaveformPreviewPainter({
    required this.pcm,
    required this.startFraction,
    required this.color,
  });

  final Int16List? pcm;
  final double startFraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final axisPaint = Paint()
      ..color = color.withValues(alpha: 0.25)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), axisPaint);

    final wavePaint = Paint()
      ..color = color
      ..strokeWidth = 2;

    const bars = 64;
    final stepX = size.width / bars;
    for (var i = 0; i < bars; i++) {
      final double amp;
      if (pcm != null && pcm!.isNotEmpty) {
        final idx =
            ((i / bars) * pcm!.length).floor().clamp(0, pcm!.length - 1);
        amp = (pcm![idx].abs() / 32768.0).clamp(0.05, 1.0);
      } else {
        final t = i / bars;
        amp = (math.exp(-t * 4.2) * (0.65 + 0.35 * math.sin(i * 1.9).abs()))
            .clamp(0.04, 1.0);
      }
      final halfH = amp * (size.height * 0.44);
      final x = i * stepX + stepX / 2;
      canvas.drawLine(
        Offset(x, midY - halfH),
        Offset(x, midY + halfH),
        wavePaint,
      );
    }

    final startX = startFraction * size.width;
    canvas.drawLine(
      Offset(startX, 0),
      Offset(startX, size.height),
      Paint()
        ..color = Colors.amberAccent
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _WaveformPreviewPainter oldDelegate) =>
      oldDelegate.pcm != pcm || oldDelegate.startFraction != startFraction;
}
