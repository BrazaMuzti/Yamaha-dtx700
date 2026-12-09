// Tab 2 — Kit & Pad Editor
//
// Musician-friendly drum kit & pad sound editor. Lets the drummer pick one of
// the six core drum pads (Kick, Snare, Tom, Hi-Hat, Crash, Ride), select a
// hardware USB-MIDI port, and shape Volume, Tuning, Pan, and Decay with
// intuitive sliders — sending real-time Yamaha DTX-700 Parameter Change SysEx
// directly to connected hardware while keeping the session kit updated.

import 'dart:typed_data';

import 'package:dtx700_app/core/dtx700_core.dart';
import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../midi/midi_service.dart';
import '../widgets/midi_port_selector.dart';
import '../widgets/studio_widgets.dart';

class KitPadTab extends StatefulWidget {
  const KitPadTab({
    super.key,
    required this.container,
    required this.selected,
    required this.midiController,
    required this.onSelect,
    required this.onRenameKit,
    required this.onRecordChanged,
    required this.onOpenLibrarian,
  });

  final Kit700Container? container;
  final int selected;
  final Dtx700MidiController midiController;
  final void Function(int) onSelect;
  final void Function(int index, String newName) onRenameKit;
  final void Function(int, Uint8List) onRecordChanged;
  final VoidCallback onOpenLibrarian;

  @override
  State<KitPadTab> createState() => _KitPadTabState();
}

class _KitPadTabState extends State<KitPadTab> {
  DrumPad _selectedPad = DrumPad.kick;

  void _updatePadParams(PadParamKind kind, PadParameters next) {
    final c = widget.container;
    final idx = widget.selected;
    if (c != null && idx >= 0 && idx < c.records.length) {
      final updatedRecord =
          writePadParameters(c.records[idx], _selectedPad, next);
      widget.onRecordChanged(idx, updatedRecord);
    }
    // Send real-time Parameter Change SysEx to connected Yamaha DTX700.
    widget.midiController.sendLivePadParameter(_selectedPad, kind, next);
  }

  Future<void> _renameCurrentKit() async {
    final c = widget.container;
    final idx = widget.selected;
    if (c == null || idx < 0 || idx >= c.records.length) return;
    final kitNumber = formatKitNumber(idx);
    final currentName = readKitName(c.records[idx], fallbackIndex: idx);
    final updated = await showRenameKitDialog(
      context,
      kitNumber: kitNumber,
      currentName: currentName,
    );
    if (updated == null || updated == currentName) return;
    widget.onRenameKit(idx, updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Renamed $kitNumber to "$updated".')),
    );
  }

  void _resetPad() {
    const defaults = PadParameters.defaults;
    final c = widget.container;
    final idx = widget.selected;
    if (c != null && idx >= 0 && idx < c.records.length) {
      final updatedRecord =
          writePadParameters(c.records[idx], _selectedPad, defaults);
      widget.onRecordChanged(idx, updatedRecord);
    }
    if (widget.midiController.isConnected) {
      widget.midiController
          .sendLivePadParameter(_selectedPad, PadParamKind.volume, defaults);
      widget.midiController
          .sendLivePadParameter(_selectedPad, PadParamKind.tuning, defaults);
      widget.midiController
          .sendLivePadParameter(_selectedPad, PadParamKind.pan, defaults);
      widget.midiController
          .sendLivePadParameter(_selectedPad, PadParamKind.decay, defaults);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${_selectedPad.label} reset to studio defaults.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.container;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (c == null || c.records.isEmpty) {
      return ListView(
        padding: const EdgeInsets.only(bottom: 20),
        children: <Widget>[
          MidiConnectionCard(
            controller: widget.midiController,
            subtitle: 'Connect USB-MIDI for real-time pad editing on your DTX700',
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.grid_view_outlined,
                  size: 56,
                  color: scheme.primary.withValues(alpha: 0.7),
                ),
                const SizedBox(height: 12),
                Text(
                  'Select a Kit to Edit',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  'Load a .kit700 file in the Librarian tab first.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: widget.onOpenLibrarian,
                  icon: const Icon(Icons.library_music_outlined),
                  label: const Text('Go to Librarian'),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final safeIndex = widget.selected.clamp(0, c.records.length - 1);
    final record = c.records[safeIndex];
    final kitNumber = formatKitNumber(safeIndex);
    final kitName = readKitName(record, fallbackIndex: safeIndex);
    final params = readPadParameters(record, _selectedPad);

    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: <Widget>[
        MidiConnectionCard(
          controller: widget.midiController,
          subtitle: 'Sliders send live Parameter Change directly to your DTX700',
        ),
        SectionCard(
          title: '$kitNumber · $kitName',
          subtitle: 'Active drum kit',
          icon: Icons.music_note_outlined,
          trailing: OutlinedButton.icon(
            onPressed: _renameCurrentKit,
            icon: const Icon(Icons.drive_file_rename_outline, size: 16),
            label: const Text('Rename'),
          ),
          child: DropdownButtonFormField<int>(
            value: safeIndex,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Switch Kit (U01–U60)',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: <DropdownMenuItem<int>>[
              for (var i = 0; i < c.records.length; i++)
                DropdownMenuItem<int>(
                  value: i,
                  child: Text(
                    '${formatKitNumber(i)} — '
                    '${readKitName(c.records[i], fallbackIndex: i)}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) {
              if (v != null) widget.onSelect(v);
            },
          ),
        ),
        SectionCard(
          title: 'Drum Pads',
          subtitle: 'Tap a pad to adjust its tone and mix',
          icon: Icons.grid_view_rounded,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 600 ? 6 : 3;
              return GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: constraints.maxWidth >= 600 ? 1.1 : 1.25,
                children: <Widget>[
                  for (final pad in DrumPad.values)
                    _PadTile(
                      pad: pad,
                      params: readPadParameters(record, pad),
                      selected: pad == _selectedPad,
                      onTap: () => setState(() => _selectedPad = pad),
                    ),
                ],
              );
            },
          ),
        ),
        SectionCard(
          title: '${_selectedPad.label} Controls',
          subtitle: _selectedPad.subtitle,
          icon: _selectedPad.icon,
          trailing: TextButton.icon(
            onPressed: _resetPad,
            icon: const Icon(Icons.restart_alt, size: 18),
            label: const Text('Reset Pad'),
          ),
          child: Column(
            children: <Widget>[
              _ParameterSlider(
                label: 'Volume',
                valueText: params.volumeLabel,
                icon: Icons.volume_up_outlined,
                value: params.volume.toDouble(),
                min: 0,
                max: 127,
                divisions: 127,
                minHint: 'Quiet',
                midHint: 'Balanced',
                maxHint: 'Full',
                onChanged: (v) => _updatePadParams(
                  PadParamKind.volume,
                  params.copyWith(volume: v.round()),
                ),
              ),
              const Divider(height: 20),
              _ParameterSlider(
                label: 'Tuning',
                valueText: params.tuningLabel,
                icon: Icons.graphic_eq,
                value: params.tuningSemitones.clamp(-24.0, 24.0),
                min: -24.0,
                max: 24.0,
                divisions: 480,
                minHint: '-24 st (Deep)',
                midHint: '0.0 st',
                maxHint: '+24 st (High)',
                onChanged: (v) {
                  final snapped = (v * 10).round() / 10.0;
                  _updatePadParams(
                    PadParamKind.tuning,
                    params.copyWith(tuningSemitones: snapped),
                  );
                },
              ),
              const Divider(height: 20),
              _ParameterSlider(
                label: 'Pan',
                valueText: params.panLabel,
                icon: Icons.surround_sound_outlined,
                value: params.pan.toDouble(),
                min: -64,
                max: 63,
                divisions: 127,
                minHint: 'Left (L64)',
                midHint: 'Center',
                maxHint: 'Right (R63)',
                onChanged: (v) => _updatePadParams(
                  PadParamKind.pan,
                  params.copyWith(pan: v.round()),
                ),
              ),
              const Divider(height: 20),
              _ParameterSlider(
                label: 'Decay',
                valueText: params.decayLabel,
                icon: Icons.timelapse_outlined,
                value: params.decay.toDouble(),
                min: -64,
                max: 63,
                divisions: 127,
                minHint: 'Shorter / Tight',
                midHint: 'Normal',
                maxHint: 'Longer / Open',
                onChanged: (v) => _updatePadParams(
                  PadParamKind.decay,
                  params.copyWith(decay: v.round()),
                ),
              ),
              const SizedBox(height: 12),
              ListenableBuilder(
                listenable: widget.midiController,
                builder: (context, _) {
                  final midi = widget.midiController;
                  if (midi.isConnected) {
                    return StatusBanner(
                      icon: Icons.sensors,
                      message: midi.lastLiveParamStatus ??
                          'Live MIDI active — slider adjustments are sent in '
                              'real time to ${midi.connectedPort!.name}.',
                    );
                  }
                  return const StatusBanner(
                    icon: Icons.info_outline,
                    message:
                        'Changes apply immediately to this kit session. Connect '
                        'a USB-MIDI port above for real-time DTX700 control.',
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PadTile extends StatelessWidget {
  const _PadTile({
    required this.pad,
    required this.params,
    required this.selected,
    required this.onTap,
  });

  final DrumPad pad;
  final PadParameters params;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Material(
      color: selected
          ? scheme.primaryContainer
          : scheme.surfaceContainerHighest.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              width: selected ? 2 : 1,
              color: selected
                  ? scheme.primary
                  : scheme.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                pad.icon,
                size: 22,
                color: selected ? scheme.onPrimaryContainer : scheme.primary,
              ),
              const SizedBox(height: 4),
              Text(
                pad.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Vol ${params.volume}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: selected
                      ? scheme.onPrimaryContainer.withValues(alpha: 0.8)
                      : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ParameterSlider extends StatelessWidget {
  const _ParameterSlider({
    required this.label,
    required this.valueText,
    required this.icon,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.minHint,
    required this.midHint,
    required this.maxHint,
    required this.onChanged,
  });

  final String label;
  final String valueText;
  final IconData icon;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String minHint;
  final String midHint;
  final String maxHint;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(icon, size: 18, color: scheme.primary),
            const SizedBox(width: 8),
            Text(
              label,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                valueText,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSecondaryContainer,
                ),
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          label: valueText,
          onChanged: onChanged,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                minHint,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                midHint,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                maxHint,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
