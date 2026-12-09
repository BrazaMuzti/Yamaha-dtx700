// Compact MIDI IN / MIDI OUT header toolbar with:
//   - MIDI IN & MIDI OUT port selectors (ALSA Sequencer qpwgraph, RawMIDI, Android)
//   - TX & RX activity LEDs
//   - QWERTY Pad Play: ON/OFF toggle + Edit Key Mapping + Key Velocity (1-127)
//     slider + quick presets (Soft 45, Med 90, Hard 127) + Randomize ±10 toggle
//   - Auto-Select Pad on Hit (MIDI Learn) toggle

import 'package:flutter/material.dart';

import '../midi/midi_service.dart';
import '../models/dtx700_state.dart';
import '../models/qwerty_mapping.dart';
import 'qwerty_mapping_dialog.dart';

class MidiHeaderBar extends StatelessWidget {
  const MidiHeaderBar({
    super.key,
    required this.controller,
    this.studio,
    this.qwerty,
  });

  final Dtx700MidiController controller;
  final Dtx700StudioController? studio;
  final QwertyMappingController? qwerty;

  @override
  Widget build(BuildContext context) {
    final listenables = <Listenable>[
      controller,
      if (studio != null) studio!,
      if (qwerty != null) qwerty!,
    ];

    return ListenableBuilder(
      listenable: Listenable.merge(listenables),
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final inPorts = controller.inputPorts;
        final outPorts = controller.outputPorts;
        final selIn = controller.selectedInPort;
        final selOut = controller.selectedOutPort;
        final busy = controller.isConnecting || controller.isTransferring;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            border: Border(
              bottom: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _CompactPortDropdown(
                label: 'MIDI IN',
                icon: Icons.login_rounded,
                ports: inPorts,
                selected:
                    (selIn != null && inPorts.contains(selIn)) ? selIn : null,
                connected: controller.isInConnected,
                disabled: busy,
                onChanged: (port) => controller.selectInPort(port),
              ),
              _CompactPortDropdown(
                label: 'MIDI OUT',
                icon: Icons.logout_rounded,
                ports: outPorts,
                selected:
                    (selOut != null && outPorts.contains(selOut)) ? selOut : null,
                connected: controller.isOutConnected,
                disabled: busy,
                onChanged: (port) => controller.selectOutPort(port),
              ),
              IconButton.outlined(
                tooltip: 'Refresh MIDI IN/OUT ports (ALSA Seq & RawMIDI)',
                visualDensity: VisualDensity.compact,
                onPressed: (busy || controller.isScanning)
                    ? null
                    : () => controller.refreshPorts(),
                icon: Icon(
                  controller.isScanning
                      ? Icons.hourglass_top_rounded
                      : Icons.refresh,
                  size: 17,
                ),
              ),
              _ActivityLed(
                label: 'TX',
                count: controller.txCount,
                activeColor: Colors.amberAccent,
              ),
              _ActivityLed(
                label: 'RX',
                count: controller.rxCount,
                activeColor: Colors.greenAccent,
              ),
              if (controller.isConnected)
                TextButton.icon(
                  onPressed: busy ? null : controller.disconnect,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.link_off, size: 15),
                  label: const Text('Disconnect'),
                )
              else if (selOut != null || selIn != null)
                FilledButton.tonalIcon(
                  onPressed: busy
                      ? null
                      : () async {
                          if (selIn != null) {
                            await controller.connectInPort(selIn);
                          }
                          if (selOut != null) {
                            await controller.connectOutPort(selOut);
                          }
                        },
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.usb, size: 15),
                  label: const Text('Connect'),
                ),
              if (qwerty != null) ...<Widget>[
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(
                    Icons.keyboard_outlined,
                    size: 15,
                    color: qwerty!.enabled
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                  label: Text(
                    'QWERTY Pad Play: ${qwerty!.enabled ? 'ON' : 'OFF'}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  selected: qwerty!.enabled,
                  onSelected: qwerty!.setEnabled,
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () =>
                      showQwertyMappingDialog(context, controller: qwerty!),
                  icon: const Icon(Icons.tune, size: 14),
                  label: const Text(
                    'Edit Key Mapping',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                _QwertyVelocityControlStrip(qwerty: qwerty!),
              ],
              if (studio != null)
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.sensors, size: 15),
                  label: const Text(
                    'MIDI Learn (Auto-Select)',
                    style: TextStyle(fontSize: 12),
                  ),
                  selected: studio!.autoSelectPadOnHit,
                  onSelected: studio!.setAutoSelectPadOnHit,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _QwertyVelocityControlStrip extends StatelessWidget {
  const _QwertyVelocityControlStrip({required this.qwerty});

  final QwertyMappingController qwerty;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final vel = qwerty.keyVelocity;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Text(
            'Key Velocity: $vel',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
          ),
          SizedBox(
            width: 112,
            height: 24,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                value: vel.toDouble(),
                min: 1,
                max: 127,
                onChanged: (v) => qwerty.setKeyVelocity(v.round()),
              ),
            ),
          ),
          _VelPresetButton(
            label: 'Soft 45',
            selected: vel == 45,
            onPressed: () => qwerty.setKeyVelocity(45),
          ),
          _VelPresetButton(
            label: 'Med 90',
            selected: vel == 90,
            onPressed: () => qwerty.setKeyVelocity(90),
          ),
          _VelPresetButton(
            label: 'Hard 127',
            selected: vel == 127,
            onPressed: () => qwerty.setKeyVelocity(127),
          ),
          FilterChip(
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            label: const Text(
              'Randomize ±10',
              style: TextStyle(fontSize: 11),
            ),
            selected: qwerty.randomizeVelocity,
            onSelected: qwerty.setRandomizeVelocity,
          ),
        ],
      ),
    );
  }
}

class _VelPresetButton extends StatelessWidget {
  const _VelPresetButton({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 24,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor:
              selected ? scheme.primaryContainer : Colors.transparent,
          side: BorderSide(
            color: selected
                ? scheme.primary
                : scheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _CompactPortDropdown extends StatelessWidget {
  const _CompactPortDropdown({
    required this.label,
    required this.icon,
    required this.ports,
    required this.selected,
    required this.connected,
    required this.disabled,
    required this.onChanged,
  });

  final String label;
  final IconData icon;
  final List<MidiPort> ports;
  final MidiPort? selected;
  final bool connected;
  final bool disabled;
  final ValueChanged<MidiPort?> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 215,
      child: DropdownButtonFormField<MidiPort>(
        value: selected,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(
            icon,
            size: 15,
            color: connected ? Colors.greenAccent : scheme.onSurfaceVariant,
          ),
          hintText: ports.isEmpty ? 'No ports (qpwgraph ready)' : 'Select port',
          border: const OutlineInputBorder(),
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        ),
        items: <DropdownMenuItem<MidiPort>>[
          for (final p in ports)
            DropdownMenuItem<MidiPort>(
              value: p,
              child: Text(
                p.displayName,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
            ),
        ],
        onChanged: disabled ? null : onChanged,
      ),
    );
  }
}

class _ActivityLed extends StatelessWidget {
  const _ActivityLed({
    required this.label,
    required this.count,
    required this.activeColor,
  });

  final String label;
  final int count;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = count > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: active
              ? activeColor.withValues(alpha: 0.75)
              : scheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? activeColor : scheme.outline,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            '$label${active ? ' $count' : ''}',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: active ? activeColor : scheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}
