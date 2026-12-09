// Authentic Yamaha DTX700 `Kit -> Job` Dialog:
//   - Copy Kit (Uxx -> Uyy)
//   - Exchange / Swap Kits (Uxx <-> Uyy)
//   - Initialize Kit (Reset slot to clean Init Kit template)
//   - Export / Import Single Kit (.T7K / .kit / .syx)

import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';

Future<void> showKitJobDialog(
  BuildContext context, {
  required Dtx700StudioController studio,
}) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => _KitJobDialog(studio: studio),
  );
}

class _KitJobDialog extends StatefulWidget {
  const _KitJobDialog({required this.studio});
  final Dtx700StudioController studio;

  @override
  State<_KitJobDialog> createState() => _KitJobDialogState();
}

class _KitJobDialogState extends State<_KitJobDialog> {
  int _tab = 0; // 0=Copy, 1=Exchange, 2=Initialize, 3=Single .T7K/.kit
  late int _srcIdx = widget.studio.selectedKitIndex.clamp(
    0,
    (widget.studio.container?.records.length ?? 1) - 1,
  );
  late int _dstIdx = (_srcIdx + 1) %
      (widget.studio.container?.records.length ?? 1).clamp(1, 60);
  final TextEditingController _initName =
      TextEditingController(text: 'Init Kit');
  final TextEditingController _singleKitPath =
      TextEditingController(text: '/tmp/dtx700_single_kit.T7K');
  String? _statusMsg;

  @override
  void dispose() {
    _initName.dispose();
    _singleKitPath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio;
    final container = studio.container;
    final count = container?.records.length ?? 0;
    const accent = DtxTouchColors.accentKitEdit;

    String kitLabel(int i) {
      if (container == null || i < 0 || i >= count) return formatKitNumber(i);
      return '${formatKitNumber(i)}: ${readKitName(container.records[i], fallbackIndex: i)}';
    }

    return AlertDialog(
      backgroundColor: DtxTouchColors.surface,
      title: const Row(
        children: <Widget>[
          Icon(Icons.build_circle_outlined, color: accent, size: 22),
          SizedBox(width: 8),
          Text(
            'Kit Job (Copy · Exchange · Init · .T7K)',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: count == 0
            ? const Text('Muat bank User Kit (.kit700) terlebih dahulu.')
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: const <ButtonSegment<int>>[
                      ButtonSegment<int>(
                        value: 0,
                        label: Text('Copy Kit', style: TextStyle(fontSize: 11.5)),
                      ),
                      ButtonSegment<int>(
                        value: 1,
                        label: Text('Exchange', style: TextStyle(fontSize: 11.5)),
                      ),
                      ButtonSegment<int>(
                        value: 2,
                        label: Text('Initialize', style: TextStyle(fontSize: 11.5)),
                      ),
                      ButtonSegment<int>(
                        value: 3,
                        label: Text('.T7K / .kit', style: TextStyle(fontSize: 11.5)),
                      ),
                    ],
                    selected: <int>{_tab},
                    onSelectionChanged: (s) => setState(() {
                      _tab = s.first;
                      _statusMsg = null;
                    }),
                  ),
                  const SizedBox(height: 14),
                  if (_tab == 0 || _tab == 1) ...<Widget>[
                    DropdownButtonFormField<int>(
                      value: _srcIdx.clamp(0, count - 1),
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: _tab == 0 ? 'Source Kit (Dari)' : 'Kit A',
                        isDense: true,
                      ),
                      items: <DropdownMenuItem<int>>[
                        for (var i = 0; i < count; i++)
                          DropdownMenuItem<int>(
                            value: i,
                            child: Text(kitLabel(i), overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _srcIdx = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      value: _dstIdx.clamp(0, count - 1),
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: _tab == 0 ? 'Destination Kit (Ke)' : 'Kit B',
                        isDense: true,
                      ),
                      items: <DropdownMenuItem<int>>[
                        for (var i = 0; i < count; i++)
                          DropdownMenuItem<int>(
                            value: i,
                            child: Text(kitLabel(i), overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _dstIdx = v);
                      },
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      key: Key(_tab == 0 ? 'kit_job_copy_exec' : 'kit_job_exchange_exec'),
                      onPressed: () {
                        final ok = _tab == 0
                            ? studio.copyKit(_srcIdx, _dstIdx)
                            : studio.exchangeKits(_srcIdx, _dstIdx);
                        setState(() {
                          _statusMsg = ok
                              ? (_tab == 0
                                  ? 'Berhasil menyalin ${formatKitNumber(_srcIdx)} -> ${formatKitNumber(_dstIdx)}.'
                                  : 'Berhasil menukar ${formatKitNumber(_srcIdx)} <-> ${formatKitNumber(_dstIdx)}.')
                              : 'Pilih 2 slot Kit yang berbeda.';
                        });
                      },
                      icon: Icon(
                        _tab == 0 ? Icons.copy_all_rounded : Icons.swap_horiz_rounded,
                        size: 18,
                      ),
                      label: Text(_tab == 0 ? 'Execute Copy Kit' : 'Execute Exchange Kits'),
                    ),
                  ] else if (_tab == 2) ...<Widget>[
                    DropdownButtonFormField<int>(
                      value: _srcIdx.clamp(0, count - 1),
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Target Kit untuk Initialize',
                        isDense: true,
                      ),
                      items: <DropdownMenuItem<int>>[
                        for (var i = 0; i < count; i++)
                          DropdownMenuItem<int>(
                            value: i,
                            child: Text(kitLabel(i), overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _srcIdx = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _initName,
                      maxLength: 12,
                      decoration: const InputDecoration(
                        labelText: 'Nama Kit Baru (maks 12 karakter)',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.tonalIcon(
                      key: const Key('kit_job_init_exec'),
                      onPressed: () {
                        final ok = studio.initializeKit(
                          _srcIdx,
                          name: _initName.text.trim().isEmpty
                              ? 'Init Kit'
                              : _initName.text.trim(),
                        );
                        setState(() {
                          _statusMsg = ok
                              ? 'Kit ${formatKitNumber(_srcIdx)} berhasil di-initialize ke default.'
                              : 'Gagal initialize Kit.';
                        });
                      },
                      icon: const Icon(Icons.restart_alt, size: 18),
                      label: const Text('Execute Initialize Kit'),
                    ),
                  ] else ...<Widget>[
                    DropdownButtonFormField<int>(
                      value: _srcIdx.clamp(0, count - 1),
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Slot Kit',
                        isDense: true,
                      ),
                      items: <DropdownMenuItem<int>>[
                        for (var i = 0; i < count; i++)
                          DropdownMenuItem<int>(
                            value: i,
                            child: Text(kitLabel(i), overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _srcIdx = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _singleKitPath,
                      decoration: const InputDecoration(
                        labelText: 'Path File Single Kit (.T7K / .kit / .syx)',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        FilledButton.icon(
                          key: const Key('kit_job_export_t7k_btn'),
                          onPressed: () {
                            final msg = studio.exportSingleKitFile(
                              _srcIdx,
                              _singleKitPath.text,
                            );
                            setState(() => _statusMsg = msg);
                          },
                          icon: const Icon(Icons.upload_file_rounded, size: 17),
                          label: const Text('Export Single (.T7K/.kit)'),
                        ),
                        OutlinedButton.icon(
                          key: const Key('kit_job_import_t7k_btn'),
                          onPressed: () {
                            final msg = studio.importSingleKitFile(
                              _srcIdx,
                              _singleKitPath.text,
                            );
                            setState(() => _statusMsg = msg);
                          },
                          icon: const Icon(Icons.download_rounded, size: 17),
                          label: const Text('Import Single (.T7K/.kit)'),
                        ),
                      ],
                    ),
                  ],
                  if (_statusMsg != null) ...<Widget>[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: accent.withValues(alpha: 0.5)),
                      ),
                      child: Text(
                        _statusMsg!,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ],
              ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Tutup'),
        ),
      ],
    );
  }
}
