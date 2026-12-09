// Interactive "Edit Key Mapping" modal dialog allowing users to assign any
// custom QWERTY key to any of the 36 DTX-700 pad zones and save locally.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../kit_model.dart';
import '../models/qwerty_mapping.dart';

Future<void> showQwertyMappingDialog(
  BuildContext context, {
  required QwertyMappingController controller,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _QwertyMappingDialog(controller: controller),
  );
}

class _QwertyMappingDialog extends StatefulWidget {
  const _QwertyMappingDialog({required this.controller});

  final QwertyMappingController controller;

  @override
  State<_QwertyMappingDialog> createState() => _QwertyMappingDialogState();
}

class _QwertyMappingDialogState extends State<_QwertyMappingDialog> {
  String? _listeningZoneId;
  final FocusNode _captureFocus = FocusNode();

  @override
  void dispose() {
    _captureFocus.dispose();
    super.dispose();
  }

  void _startListening(String zoneId) {
    setState(() => _listeningZoneId = zoneId);
    _captureFocus.requestFocus();
  }

  KeyEventResult _handleKeyCapture(FocusNode node, KeyEvent event) {
    final target = _listeningZoneId;
    if (target == null || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      setState(() => _listeningZoneId = null);
      return KeyEventResult.handled;
    }
    final label = event.logicalKey == LogicalKeyboardKey.space
        ? 'SPACE'
        : event.logicalKey.keyLabel;
    if (label.isNotEmpty) {
      widget.controller.assignKey(target, label);
      setState(() => _listeningZoneId = null);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Focus(
      focusNode: _captureFocus,
      onKeyEvent: _handleKeyCapture,
      child: AlertDialog(
        title: Row(
          children: <Widget>[
            Icon(Icons.keyboard_outlined, color: scheme.primary),
            const SizedBox(width: 10),
            const Expanded(child: Text('Edit Key Mapping (QWERTY Pad Play)')),
          ],
        ),
        content: SizedBox(
          width: 520,
          height: 440,
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _listeningZoneId != null
                        ? 'Press any letter/number key (A–Z, 0–9, Space) for $_listeningZoneId (Esc to cancel)...'
                        : 'Click "Set Key" next to any pad zone, then press a keyboard key.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: _listeningZoneId != null
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                      fontWeight: _listeningZoneId != null
                          ? FontWeight.w700
                          : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.separated(
                      itemCount: kAll36PadZones.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final zone = kAll36PadZones[index];
                        final assigned = widget.controller.keyForZone(zone.id);
                        final listening = _listeningZoneId == zone.id;
                        return ListTile(
                          dense: true,
                          title: Text(
                            '${zone.id} (${zone.group.label} · ${zone.shortLabel})',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Container(
                                constraints: const BoxConstraints(minWidth: 44),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: listening
                                      ? scheme.primary
                                      : assigned != null
                                          ? scheme.secondaryContainer
                                          : scheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  listening ? '...' : (assigned ?? '—'),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: listening
                                        ? scheme.onPrimary
                                        : assigned != null
                                            ? scheme.onSecondaryContainer
                                            : scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () => _startListening(zone.id),
                                child: const Text('Set Key'),
                              ),
                              if (assigned != null) ...<Widget>[
                                const SizedBox(width: 4),
                                IconButton(
                                  tooltip: 'Clear key',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.close, size: 16),
                                  onPressed: () =>
                                      widget.controller.assignKey(zone.id, null),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        actions: <Widget>[
          TextButton.icon(
            onPressed: () {
              widget.controller.resetDefaults();
              setState(() => _listeningZoneId = null);
            },
            icon: const Icon(Icons.restart_alt, size: 18),
            label: const Text('Reset Defaults'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}
