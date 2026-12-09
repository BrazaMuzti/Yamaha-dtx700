// Real-Time MIDI Monitor & SysEx Inspector (TX / RX Hex + Parameter Decoder)
//
// Features:
//   - Live stream of all outgoing (TX) and incoming (RX) MIDI & SysEx packets
//   - Filter pills: Semua | TX Only | RX Only | SysEx Only | Channel MIDI
//   - Human-readable translation (Preset/User Kit Bank+PC, Voice Assign,
//     Layer A–D Slot, Master/Phones EQ, Hi-Hat CC#4, Identity Ping, Bulk Dump)
//   - One-click "Copy Last SysEx" (just like DTXEdit.exe!), "Ping Identity",
//     and "Clear Log".

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../midi/midi_service.dart';
import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';
import '../widgets/studio_widgets.dart';

enum _MonitorFilter {
  all('Semua'),
  tx('TX Out'),
  rx('RX In'),
  sysex('SysEx Only'),
  channel('Channel MIDI');

  const _MonitorFilter(this.label);
  final String label;
}

class MidiMonitorScreen extends StatefulWidget {
  const MidiMonitorScreen({super.key, required this.studio});
  final Dtx700StudioController studio;

  @override
  State<MidiMonitorScreen> createState() => _MidiMonitorScreenState();
}

class _MidiMonitorScreenState extends State<MidiMonitorScreen> {
  _MonitorFilter _filter = _MonitorFilter.all;

  String _formatTime(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    final s = t.second.toString().padLeft(2, '0');
    final ms = t.millisecond.toString().padLeft(3, '0');
    return '$h:$m:$s.$ms';
  }

  @override
  Widget build(BuildContext context) {
    const accent = DtxTouchColors.accentDetails;
    return ListenableBuilder(
      listenable: widget.studio.midi,
      builder: (context, _) {
        final midi = widget.studio.midi;
        final entries = midi.monitorLog.reversed.where((e) {
          return switch (_filter) {
            _MonitorFilter.all => true,
            _MonitorFilter.tx => e.direction == MidiMonitorDirection.tx,
            _MonitorFilter.rx => e.direction == MidiMonitorDirection.rx,
            _MonitorFilter.sysex => e.isSysex,
            _MonitorFilter.channel => !e.isSysex,
          };
        }).toList(growable: false);

        return Column(
          children: <Widget>[
            // Top Controls & Status
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: SectionCard(
                title: 'MIDI Monitor & SysEx Inspector',
                subtitle:
                    'TX: ${midi.txCount} · RX: ${midi.rxCount} · Port: ${midi.connectedPort?.name ?? 'Disconnected'}',
                icon: Icons.terminal_rounded,
                trailing: Wrap(
                  spacing: 6,
                  children: <Widget>[
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () async {
                        final ok = await midi.pingIdentity();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? (midi.identitySummary ?? 'Identity OK')
                                  : (midi.identitySummary ?? 'No reply'),
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.radar_rounded, size: 15),
                      label: const Text('Ping', style: TextStyle(fontSize: 11)),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: midi.lastSentSysexHex == null
                          ? null
                          : () {
                              Clipboard.setData(
                                ClipboardData(text: midi.lastSentSysexHex!),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Last SysEx hex disalin ke clipboard.',
                                  ),
                                ),
                              );
                            },
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label: const Text(
                        'Copy Last SysEx',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Clear Log',
                      visualDensity: VisualDensity.compact,
                      onPressed: midi.clearMonitorLog,
                      icon: const Icon(Icons.delete_outline, size: 18),
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (final f in _MonitorFilter.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(
                              f.label,
                              style: const TextStyle(fontSize: 11),
                            ),
                            selected: _filter == f,
                            selectedColor: accent.withValues(alpha: 0.22),
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // Live Packet Log List
            Expanded(
              child: entries.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Belum ada paket MIDI / SysEx yang terekam.\n'
                          'Pukul pad, ubah parameter, atau tekan Ping untuk memantau lalu-lintas real-time.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: DtxTouchColors.textSecondary,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                      itemCount: entries.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 5),
                      itemBuilder: (context, idx) {
                        final e = entries[idx];
                        final isTx = e.direction == MidiMonitorDirection.tx;
                        final dirColor = isTx
                            ? DtxTouchColors.accentKitEdit
                            : DtxTouchColors.connectedGreen;
                        return InkWell(
                          onTap: () {
                            Clipboard.setData(
                              ClipboardData(text: e.fullHexString),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Disalin: ${e.decodedSummary}',
                                ),
                                duration: const Duration(milliseconds: 1200),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: DtxTouchColors.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: e.isSysex
                                    ? dirColor.withValues(alpha: 0.45)
                                    : DtxTouchColors.border,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: dirColor.withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(5),
                                        border: Border.all(color: dirColor),
                                      ),
                                      child: Text(
                                        isTx ? 'TX' : 'RX',
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w900,
                                          color: dirColor,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _formatTime(e.timestamp),
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontFamily: 'monospace',
                                        color: DtxTouchColors.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        e.decodedSummary,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  e.hexString,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontFamily: 'monospace',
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
          ],
        );
      },
    );
  }
}
