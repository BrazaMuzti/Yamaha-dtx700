// Pad Copy / Swap / Initialize Zone & Kit Quick Tools Dialog
//
// Mirrors DTXTools_700.exe (`Edit -> Copy Source / Paste Source / Initialize Drum Kit`
// and DTX700 `Kit -> Job -> CopyPad / ExchgPad / ClearPad / ClearKit`).

import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';

Future<void> showPadToolsDialog(
  BuildContext context, {
  required Dtx700StudioController studio,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _PadToolsDialog(studio: studio),
  );
}

class _PadToolsDialog extends StatefulWidget {
  const _PadToolsDialog({required this.studio});
  final Dtx700StudioController studio;

  @override
  State<_PadToolsDialog> createState() => _PadToolsDialogState();
}

class _PadToolsDialogState extends State<_PadToolsDialog> {
  late String _srcZone = widget.studio.selectedZoneId;
  String _dstZone = 'Tom1Hd';
  String? _status;

  @override
  void initState() {
    super.initState();
    if (_srcZone == _dstZone) {
      _dstZone = 'SnareOp';
    }
  }

  @override
  Widget build(BuildContext context) {
    final studio = widget.studio;
    final zoneIds = kAll36PadZones.map((z) => z.id).toList(growable: false);
    const accent = DtxTouchColors.accentKitEdit;

    return AlertDialog(
      backgroundColor: DtxTouchColors.surface,
      title: const Row(
        children: <Widget>[
          Icon(Icons.swap_horiz_rounded, color: accent),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Pad Copy / Swap / Initialize Tools',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Kit Aktif: ${studio.activeKitDisplayLabel}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: zoneIds.contains(_srcZone) ? _srcZone : zoneIds.first,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Source Zone (A)',
                      isDense: true,
                    ),
                    items: <DropdownMenuItem<String>>[
                      for (final id in zoneIds)
                        DropdownMenuItem<String>(
                          value: id,
                          child: Text(
                            '${studio.padDisplayName(id, fallback: id)} ($id)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _srcZone = v);
                    },
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.compare_arrows, color: accent),
                ),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: zoneIds.contains(_dstZone) ? _dstZone : zoneIds.first,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Target Zone (B)',
                      isDense: true,
                    ),
                    items: <DropdownMenuItem<String>>[
                      for (final id in zoneIds)
                        DropdownMenuItem<String>(
                          value: id,
                          child: Text(
                            '${studio.padDisplayName(id, fallback: id)} ($id)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _dstZone = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                FilledButton.tonalIcon(
                  onPressed: () {
                    final msg = studio.jobCopyPad(_srcZone, _dstZone);
                    setState(() => _status = '$msg (termasuk Layer A–D)');
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copy Pad A → B'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () {
                    final msg = studio.jobExchangePad(_srcZone, _dstZone);
                    setState(() => _status = '$msg (termasuk Layer A–D)');
                  },
                  icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                  label: const Text('Swap Pad A ↔ B'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    final msg = studio.jobClearPad(_srcZone);
                    setState(() => _status = msg);
                  },
                  icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                  label: Text('Init Zone ($_srcZone)'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                  ),
                  onPressed: () {
                    final msg = studio.jobClearActiveKit();
                    setState(() => _status = msg);
                  },
                  icon: const Icon(Icons.restart_alt, size: 16),
                  label: const Text('Initialize Active Kit'),
                ),
              ],
            ),
            if (_status != null) ...<Widget>[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: DtxTouchColors.bg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: accent.withValues(alpha: 0.45)),
                ),
                child: Text(
                  _status!,
                  style: const TextStyle(fontSize: 12, color: accent),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Selesai'),
        ),
      ],
    );
  }
}
