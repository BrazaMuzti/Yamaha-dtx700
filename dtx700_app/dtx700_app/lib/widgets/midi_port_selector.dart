// Reusable USB-MIDI hardware port selector shared between Bulk Dump and
// Kit & Pad tabs. Automatically lists Linux ALSA & Android USB-MIDI ports
// such as `YAMAHA DTX700 MIDI 1 (hw:3,0,0)`.

import 'package:flutter/material.dart';

import '../midi/midi_service.dart';
import 'studio_widgets.dart';

class MidiConnectionCard extends StatelessWidget {
  const MidiConnectionCard({
    super.key,
    required this.controller,
    this.showDeviceSelector = false,
    this.subtitle,
  });

  final Dtx700MidiController controller;
  final bool showDeviceSelector;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final ports = controller.ports;
        final selected = controller.selectedPort;
        final connected = controller.isConnected;
        final busy = controller.isConnecting || controller.isTransferring;

        return SectionCard(
          title: 'USB-MIDI Hardware Connection',
          subtitle: subtitle ??
              (connected
                  ? 'Connected to ${controller.connectedPort!.displayName}'
                  : 'Select your Yamaha DTX700 USB-MIDI port'),
          icon: connected ? Icons.usb : Icons.usb_off_outlined,
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: connected
                  ? Colors.green.withValues(alpha: 0.2)
                  : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: connected
                    ? Colors.greenAccent.withValues(alpha: 0.6)
                    : scheme.outlineVariant,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.circle,
                  size: 8,
                  color: connected ? Colors.greenAccent : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  connected ? 'Connected' : 'Disconnected',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: connected ? Colors.greenAccent : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: DropdownButtonFormField<MidiPort>(
                      value: (selected != null && ports.contains(selected))
                          ? selected
                          : null,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'MIDI Port',
                        hintText: controller.isScanning
                            ? 'Scanning USB-MIDI ports...'
                            : ports.isEmpty
                                ? 'No USB-MIDI port detected'
                                : 'Choose a MIDI port',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: <DropdownMenuItem<MidiPort>>[
                        for (final port in ports)
                          DropdownMenuItem<MidiPort>(
                            value: port,
                            child: Text(
                              port.displayName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: busy
                          ? null
                          : (port) => controller.selectPort(port),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'Refresh MIDI ports',
                    onPressed: (busy || controller.isScanning)
                        ? null
                        : () => controller.refreshPorts(),
                    icon: Icon(
                      controller.isScanning
                          ? Icons.hourglass_top_rounded
                          : Icons.refresh,
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (connected)
                    OutlinedButton.icon(
                      onPressed: busy ? null : controller.disconnect,
                      icon: const Icon(Icons.link_off, size: 18),
                      label: const Text('Disconnect'),
                    )
                  else
                    FilledButton.tonalIcon(
                      onPressed: (busy || selected == null)
                          ? null
                          : () => controller.connectPort(selected),
                      icon: const Icon(Icons.link, size: 18),
                      label: const Text('Connect'),
                    ),
                ],
              ),
              if (showDeviceSelector) ...<Widget>[
                const SizedBox(height: 12),
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<int>(
                    value: controller.deviceId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'MIDI Device ID',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: <DropdownMenuItem<int>>[
                      for (var d = 0; d < 16; d++)
                        DropdownMenuItem<int>(
                          value: d,
                          child: Text(
                            'Device ${d + 1}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (v) {
                            if (v != null) controller.setDeviceId(v);
                          },
                  ),
                ),
              ],
              if (controller.lastError != null) ...<Widget>[
                const SizedBox(height: 10),
                StatusBanner(
                  message: controller.lastError!,
                  isError: true,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
