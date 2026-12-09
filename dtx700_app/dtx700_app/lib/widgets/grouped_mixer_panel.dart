// Bottom Tab `Mixer` -> Grouped & Custom Pad Fader Mixer
//
// Provides:
//   1. 7 Standard Yamaha DTX700 Category Groups (Kick, Snare, Tom, Hi-Hat,
//      Crash, Ride, Misc / Perc) controlling Volume & Pan of all zones inside
//      each group proportionally in real time.
//   2. Custom Group Channels (`+ Add Custom Group`): user chooses any custom
//      combination of the 36 Pad Zones into one fader strip, saved per Kit.

import 'package:flutter/material.dart';

import '../kit_model.dart';
import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';
import 'rotary_controls.dart';
import 'studio_widgets.dart';

class GroupedMixerPanel extends StatelessWidget {
  const GroupedMixerPanel({
    super.key,
    required this.studio,
    this.accentColor = DtxTouchColors.accentMixer,
  });

  final Dtx700StudioController studio;
  final Color accentColor;

  Future<void> _showCustomGroupDialog(
    BuildContext context, {
    CustomMixerGroup? editing,
  }) async {
    final nameCtrl = TextEditingController(
      text: editing?.name ?? 'Custom Group ${studio.customMixerGroupsForActiveKit.length + 1}',
    );
    final selectedZones = Set<String>.from(
      editing?.zoneIds ?? const <String>['SnareHd', 'Kick'],
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: DtxTouchColors.surface,
          title: Row(
            children: <Widget>[
              Icon(Icons.tune_rounded, color: accentColor, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  editing == null
                      ? 'Tambah Custom Group Fader'
                      : 'Edit Custom Group: ${editing.name}',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 440,
            height: 410,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TextField(
                  key: const Key('custom_group_name_field'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Group Channel',
                    hintText: 'Contoh: All Cymbals / Kick + Snare',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Pilih Pad / Zona yang digabungkan (${selectedZones.length} dipilih):',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: DtxTouchColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: DtxTouchColors.bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: DtxTouchColors.border),
                    ),
                    child: ListView(
                      children: <Widget>[
                        for (final z in kAll36PadZones)
                          CheckboxListTile(
                            dense: true,
                            title: Text(
                              '${studio.padDisplayName(z.id)} (${z.id})',
                              style: const TextStyle(fontSize: 12),
                            ),
                            subtitle: Text(
                              'Note ${z.defaultMidiNote} · ${z.shortLabel}',
                              style: const TextStyle(fontSize: 10),
                            ),
                            value: selectedZones.contains(z.id),
                            onChanged: (checked) {
                              setLocal(() {
                                if (checked == true) {
                                  selectedZones.add(z.id);
                                } else {
                                  selectedZones.remove(z.id);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              key: const Key('custom_group_save_button'),
              onPressed: selectedZones.isEmpty
                  ? null
                  : () => Navigator.of(ctx).pop(true),
              child: const Text('Simpan Group'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      if (editing == null) {
        studio.addCustomMixerGroup(
          name: nameCtrl.text,
          zoneIds: selectedZones.toList(growable: false),
        );
      } else {
        studio.updateCustomMixerGroup(
          editing.id,
          name: nameCtrl.text,
          zoneIds: selectedZones.toList(growable: false),
        );
      }
    }
    nameCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) {
        final customGroups = studio.customMixerGroupsForActiveKit;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // 1. STANDARD 7 DTX700 CATEGORY GROUPS
            SectionCard(
              title: 'Standard DTX700 Category Group Mixer',
              subtitle:
                  'Volume & Pan proporsional serentak untuk seluruh zona di dalam tiap grup (Kick · Snare · Tom · Hi-Hat · Crash · Ride · Misc)',
              icon: Icons.equalizer_rounded,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 680;
                  final stripW = wide
                      ? ((constraints.maxWidth - 6 * 6) / 7).clamp(84.0, 150.0)
                      : 104.0;
                  final strips = <Widget>[
                    for (var i = 0; i < kStandardDtxMixerGroups.length; i++)
                      SizedBox(
                        width: stripW,
                        height: 368,
                        child: _GroupFaderStrip(
                          key: Key('std_group_${kStandardDtxMixerGroups[i].id}'),
                          title: kStandardDtxMixerGroups[i].name,
                          subtitle: kStandardDtxMixerGroups[i].subtitle,
                          zoneCount: kStandardDtxMixerGroups[i].zoneIds.length,
                          volume: studio.groupAverageVolume(
                            kStandardDtxMixerGroups[i].zoneIds,
                          ),
                          pan: studio.groupAveragePan(
                            kStandardDtxMixerGroups[i].zoneIds,
                          ),
                          accent: accentColor,
                          onVolumeChanged: (v) => studio.setGroupVolume(
                            kStandardDtxMixerGroups[i].zoneIds,
                            v,
                          ),
                          onPanChanged: (p) => studio.setGroupPan(
                            kStandardDtxMixerGroups[i].zoneIds,
                            p,
                          ),
                        ),
                      ),
                  ];
                  if (wide) {
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: strips,
                    );
                  }
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        for (var i = 0; i < strips.length; i++) ...<Widget>[
                          strips[i],
                          if (i < strips.length - 1) const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),

            // 2. CUSTOM GROUP CHANNELS (SAVED PER KIT)
            SectionCard(
              title: 'Custom Group Channels (${studio.activeKitDisplayLabel})',
              subtitle:
                  'Gabungkan kombinasi pad/zona pilihan Anda ke dalam satu fader channel kustom (tersimpan per Kit)',
              icon: Icons.playlist_add_check_rounded,
              trailing: FilledButton.icon(
                key: const Key('add_custom_group_button'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _showCustomGroupDialog(context),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('+ Add Custom Group'),
              ),
              child: customGroups.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Belum ada Custom Group untuk Kit ini. Klik "+ Add Custom Group" untuk membuat fader gabungan pad kustom.',
                        style: TextStyle(
                          fontSize: 12,
                          color: DtxTouchColors.textSecondary,
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: <Widget>[
                          for (final grp in customGroups) ...<Widget>[
                            SizedBox(
                              width: 126,
                              height: 396,
                              child: _GroupFaderStrip(
                                key: Key('custom_group_${grp.id}'),
                                title: grp.name,
                                subtitle: grp.zoneIds.join(', '),
                                zoneCount: grp.zoneIds.length,
                                volume: studio.groupAverageVolume(grp.zoneIds),
                                pan: studio.groupAveragePan(grp.zoneIds),
                                accent: DtxTouchColors.accentKitEdit,
                                onVolumeChanged: (v) =>
                                    studio.setGroupVolume(grp.zoneIds, v),
                                onPanChanged: (p) =>
                                    studio.setGroupPan(grp.zoneIds, p),
                                onEdit: () => _showCustomGroupDialog(
                                  context,
                                  editing: grp,
                                ),
                                onDelete: () =>
                                    studio.removeCustomMixerGroup(grp.id),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _GroupFaderStrip extends StatelessWidget {
  const _GroupFaderStrip({
    super.key,
    required this.title,
    required this.subtitle,
    required this.zoneCount,
    required this.volume,
    required this.pan,
    required this.accent,
    required this.onVolumeChanged,
    required this.onPanChanged,
    this.onEdit,
    this.onDelete,
  });

  final String title;
  final String subtitle;
  final int zoneCount;
  final int volume;
  final int pan;
  final Color accent;
  final ValueChanged<int> onVolumeChanged;
  final ValueChanged<int> onPanChanged;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  String get _panLabel => pan == 0 ? 'C' : (pan < 0 ? 'L${-pan}' : 'R$pan');

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      decoration: BoxDecoration(
        color: DtxTouchColors.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        children: <Widget>[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Column(
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 8.5,
                    color: DtxTouchColors.textSecondary,
                  ),
                ),
                Text(
                  '$zoneCount zona',
                  style: const TextStyle(
                    fontSize: 8.5,
                    color: DtxTouchColors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          DtxBlockFader(
            label: 'Vol',
            value: volume.toDouble(),
            min: 0,
            max: 127,
            defaultValue: 100,
            height: 140,
            width: 42,
            accentColor: accent,
            onChanged: (v) => onVolumeChanged(v.round()),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: RotaryKnob(
              label: 'Pan',
              value: pan.toDouble(),
              min: -64,
              max: 63,
              defaultValue: 0,
              size: 42,
              valueText: _panLabel,
              onChanged: (v) => onPanChanged(v.round()),
            ),
          ),
          if (onEdit != null || onDelete != null) ...<Widget>[
            const Spacer(),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                if (onEdit != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 24),
                    tooltip: 'Edit Group',
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 15),
                  ),
                if (onDelete != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 24),
                    tooltip: 'Hapus Group',
                    onPressed: onDelete,
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 15,
                      color: Colors.redAccent,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
