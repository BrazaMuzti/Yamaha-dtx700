// Startup Diagnostic & Quick Setup Connection Checklist Dialog (DTX700 Studio)
//
// Displays 5 live diagnostic items with automatic [✓] green / [!] warning badges
// and direct one-click action shortcuts:
//   1. Koneksi Port MIDI IN & OUT (YAMAHA DTX700) -> Connect Now / Pilih Port
//   2. Handshake & Device ID Check (F0 7E 7F 06 01 F7) -> Ping Modul
//   3. Receive Current Kit & System Data (Bulk Dump) -> Receive Kits Now
//   4. MIDI Local Control / RcvPC Status -> Buka Utility MIDI
//   5. Wave Names Database (001–500) -> Scan USB / Wave Manager

import 'package:flutter/material.dart';

import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';

Future<void> showStartupChecklistDialog(
  BuildContext context, {
  required Dtx700StudioController studio,
  required VoidCallback onOpenMidiSheet,
  required VoidCallback onOpenUtilityMidi,
  required VoidCallback onOpenWaveManager,
  required VoidCallback onOpenBulkDump,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _StartupChecklistDialog(
      studio: studio,
      onOpenMidiSheet: onOpenMidiSheet,
      onOpenUtilityMidi: onOpenUtilityMidi,
      onOpenWaveManager: onOpenWaveManager,
      onOpenBulkDump: onOpenBulkDump,
    ),
  );
}

class _StartupChecklistDialog extends StatefulWidget {
  const _StartupChecklistDialog({
    required this.studio,
    required this.onOpenMidiSheet,
    required this.onOpenUtilityMidi,
    required this.onOpenWaveManager,
    required this.onOpenBulkDump,
  });

  final Dtx700StudioController studio;
  final VoidCallback onOpenMidiSheet;
  final VoidCallback onOpenUtilityMidi;
  final VoidCallback onOpenWaveManager;
  final VoidCallback onOpenBulkDump;

  @override
  State<_StartupChecklistDialog> createState() =>
      _StartupChecklistDialogState();
}

class _StartupChecklistDialogState extends State<_StartupChecklistDialog> {
  bool _pinging = false;
  bool _receiving = false;
  String? _liveMessage;

  Dtx700StudioController get studio => widget.studio;

  Future<void> _connectNow() async {
    await studio.midi.refreshPorts(autoConnectDtx: true);
    if (!mounted) return;
    if (studio.midi.isInConnected && studio.midi.isOutConnected) {
      setState(() {
        _liveMessage =
            'Terhubung ke ${studio.midi.connectedOutPort?.name ?? 'YAMAHA DTX700'}.';
      });
    } else {
      Navigator.of(context).pop();
      widget.onOpenMidiSheet();
    }
  }

  Future<void> _pingModule() async {
    if (_pinging) return;
    setState(() {
      _pinging = true;
      _liveMessage = 'Mengirim Identity Request (F0 7E 7F 06 01 F7)...';
    });
    final ok = await studio.midi.pingIdentity();
    if (!mounted) return;
    setState(() {
      _pinging = false;
      _liveMessage = ok
          ? (studio.midi.identitySummary ?? 'Handshake Yamaha DTX700 berhasil!')
          : (studio.midi.identitySummary ??
              'Belum ada balasan dari modul. Cek port MIDI IN/OUT & Device ID.');
    });
  }

  Future<void> _receiveNow() async {
    if (_receiving) return;
    if (!studio.midi.isOutConnected) {
      Navigator.of(context).pop();
      widget.onOpenBulkDump();
      return;
    }
    setState(() {
      _receiving = true;
      _liveMessage = 'Menarik Kit & Layer A–D aktif dari modul DTX700...';
    });
    final res = await studio.syncActiveKitFromModule(
      onProgress: (_, msg) {
        if (mounted) setState(() => _liveMessage = msg);
      },
    );
    if (!mounted) return;
    setState(() {
      _receiving = false;
      _liveMessage = res.success
          ? 'Tersinkron: ${studio.activeKitDisplayLabel} (${studio.activeKitTotalEnabledLayers} layer A–D aktif)'
          : res.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[studio, studio.midi]),
      builder: (context, _) {
        final midi = studio.midi;
        final midiOk = midi.isInConnected && midi.isOutConnected;
        final handshakeOk = midi.identityVerified;
        final kitOk = studio.hasReceivedKitThisSession;
        final utilityOk = studio.utility.localCtrl &&
            studio.utility.rcvPc &&
            studio.utility.rcvPc10ch;
        final waveCount =
            studio.waveLibrary.where((w) => !w.isEmpty).length;
        final waveOk = waveCount > 0;

        return AlertDialog(
          backgroundColor: DtxTouchColors.surface,
          titlePadding: const EdgeInsets.fromLTRB(18, 16, 12, 8),
          contentPadding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
          title: Row(
            children: <Widget>[
              Icon(
                studio.allStartupChecklistItemsReady
                    ? Icons.verified_rounded
                    : Icons.checklist_rtl_rounded,
                color: studio.allStartupChecklistItemsReady
                    ? DtxTouchColors.connectedGreen
                    : DtxTouchColors.accentKitEdit,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Quick Setup & Connection Checklist',
                      style:
                          TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'Diagnostik koneksi 2-arah Yamaha DTX700',
                      style: TextStyle(
                        fontSize: 11,
                        color: DtxTouchColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Pilih Port MIDI',
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onOpenMidiSheet();
                },
                icon: const Icon(Icons.usb, size: 20),
              ),
            ],
          ),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _ChecklistRow(
                    ok: midiOk,
                    isCritical: true,
                    title: '1. Koneksi Port MIDI IN & OUT (YAMAHA DTX700)',
                    subtitle: midiOk
                        ? 'IN: ${midi.connectedInPort?.name} · OUT: ${midi.connectedOutPort?.name}'
                        : 'Belum terhubung penuh (IN: ${midi.isInConnected ? 'OK' : 'Off'}, OUT: ${midi.isOutConnected ? 'OK' : 'Off'})',
                    actionLabel: midiOk ? 'Pilih Port' : 'Connect Now',
                    onAction: midiOk
                        ? () {
                            Navigator.of(context).pop();
                            widget.onOpenMidiSheet();
                          }
                        : _connectNow,
                  ),
                  _ChecklistRow(
                    ok: handshakeOk,
                    title: '2. Handshake & Device ID Check (F0 7E 7F 06 01 F7)',
                    subtitle: midi.identitySummary ??
                        'Device ID ${midi.deviceId + 1} · Klik Ping Modul untuk verifikasi DTX700',
                    actionLabel: _pinging ? 'Pinging...' : 'Ping Modul',
                    onAction: _pinging ? null : _pingModule,
                  ),
                  _ChecklistRow(
                    ok: kitOk,
                    title: '3. Sync Layer & Kit from Module (Bulk Dump)',
                    subtitle: kitOk
                        ? 'Tersinkron: ${studio.activeKitDisplayLabel} · ${studio.activeKitTotalEnabledLayers} layer A–D aktif'
                        : 'Tarik 1 Kit aktif beserta Layer A–D (${studio.activeKitTotalEnabledLayers} layer) · Auto-sync saat ganti Kit',
                    actionLabel:
                        _receiving ? 'Syncing...' : 'Sync Layer & Kit Now',
                    onAction: _receiving ? null : _receiveNow,
                  ),
                  _ChecklistRow(
                    ok: utilityOk,
                    title: '4. MIDI Local Control / RcvPC Status',
                    subtitle:
                        'Local: ${studio.utility.localCtrl ? 'ON' : 'OFF'} · RcvPC: ${studio.utility.rcvPc ? 'ON' : 'OFF'} · RcvPC 10ch: ${studio.utility.rcvPc10ch ? 'ON' : 'OFF'}',
                    actionLabel: 'Buka Utility MIDI',
                    onAction: () {
                      Navigator.of(context).pop();
                      widget.onOpenUtilityMidi();
                    },
                  ),
                  _ChecklistRow(
                    ok: waveOk,
                    title: '5. Wave Names Database (001–500)',
                    subtitle: waveOk
                        ? '$waveCount slot Wave custom / tertaut siap ditampilkan di Pad'
                        : 'Belum ada slot Wave custom/USB yang dipindai (opsional)',
                    actionLabel: 'Scan USB / Wave Manager',
                    onAction: () {
                      Navigator.of(context).pop();
                      widget.onOpenWaveManager();
                    },
                  ),
                  if (_liveMessage != null) ...<Widget>[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: DtxTouchColors.bg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: DtxTouchColors.accentKitEdit
                              .withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        _liveMessage!,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: DtxTouchColors.accentKitEdit,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: studio.suppressStartupChecklistWhenAllGreen,
                    onChanged: (v) =>
                        studio.setSuppressStartupChecklistWhenAllGreen(
                      v ?? false,
                    ),
                    title: const Text(
                      'Jangan tampilkan otomatis jika semua sudah [✓] terhubung',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                widget.onOpenBulkDump();
              },
              child: const Text('Bulk Dump Manager'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: DtxTouchColors.accentKitEdit,
                foregroundColor: const Color(0xFF0A1014),
              ),
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('Tutup / Mulai Bermain'),
            ),
          ],
        );
      },
    );
  }
}

class _ChecklistRow extends StatelessWidget {
  const _ChecklistRow({
    required this.ok,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
    this.isCritical = false,
  });

  final bool ok;
  final bool isCritical;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final statusColor = ok
        ? DtxTouchColors.connectedGreen
        : (isCritical ? Colors.redAccent : Colors.amber);
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: DtxTouchColors.bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: statusColor.withValues(alpha: ok ? 0.45 : 0.6),
        ),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.18),
              shape: BoxShape.circle,
              border: Border.all(color: statusColor),
            ),
            child: Text(
              ok ? '✓' : '!',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: statusColor,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: DtxTouchColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            onPressed: onAction,
            child: Text(
              actionLabel,
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}
