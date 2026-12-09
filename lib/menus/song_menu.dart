// Menu B — Unified Song, Audio Backing Track & Drum Recorder (Yamaha DTX-700)
//
// Two Primary Sub-Tabs + Pinnable Mini Transport Bar:
//   1. Module Song (01–63) : Real-time DTX700 Song Select (0xF3 + SysEx 05 00 03),
//                            MIDI Real-Time Start (0xFA), Continue (0xFB), Stop (0xFC),
//                            24 PPQN MIDI Clock (0xF8) synced to Tempo, plus Common / MIDI / Job / MemInfo.
//   2. Audio Backing Track & Drum Recorder :
//                            Open local audio (.wav/.mp3/.ogg/.flac), Volume, Loop A–B,
//                            Tempo/Pitch adjustment, Drum Recorder (`Rec` capturing MIDI IN &
//                            External Sampler hits), and Export to `.mid` (SMF) or `.wav`!

import 'dart:io';

import 'package:dtx700_app/core/dtx700_data_list.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';
import '../widgets/embedded_transport_bar.dart';
import '../widgets/external_sampler_panel.dart';
import '../widgets/param_controls.dart';
import '../widgets/studio_widgets.dart';

String _defaultRecordingExportBase() {
  if (kIsWeb) return 'dtx700_recording';
  try {
    final home =
        Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (home != null && home.isNotEmpty) {
      final sep = Platform.pathSeparator;
      return '$home$sep.dtx700_studio${sep}dtx700_recording';
    }
  } catch (_) {}
  return '${Directory.systemTemp.path}${Platform.pathSeparator}dtx700_recording';
}

class SongMenuPage extends StatefulWidget {
  const SongMenuPage({super.key, required this.studio});

  final Dtx700StudioController studio;

  @override
  State<SongMenuPage> createState() => _SongMenuPageState();
}

class _SongMenuPageState extends State<SongMenuPage> {
  int _primaryTab = 0; // 0: Module Song (01–63), 1: Audio Backing Track & Recorder
  int _moduleSub = 0; // 0:Common, 1:MIDI, 2:Job, 3:MemInfo
  late final TextEditingController _nameCtrl =
      TextEditingController(text: widget.studio.song.name);
  final TextEditingController _smfPath =
      TextEditingController(text: '/tmp/song.mid');
  late final TextEditingController _exportPathCtrl = TextEditingController(
    text: _defaultRecordingExportBase(),
  );
  String _copyBank = 'User';
  int _copyNumber = 1;

  static const List<String> _moduleSubTabs = <String>[
    'Common',
    'MIDI',
    'Job',
    'MemInfo',
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _smfPath.dispose();
    _exportPathCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _browseBackingTrack(Dtx700StudioController studio) async {
    final picked = await showExternalWavBrowserDialog(
      context,
      title: 'Open Audio Backing Track (.wav · .mp3 · .ogg · .flac)',
      initialPath: studio.backingAndRecorder.backingTrackPath,
      allowedExtensions: const <String>['.wav', '.mp3', '.ogg', '.flac'],
    );
    if (picked == null || !mounted) return;
    studio.setBackingTrackPath(picked);
    _snack('Backing Track dimuat: ${studio.backingAndRecorder.backingTrackName}');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final studio = widget.studio;
        final s = studio.song;
        final accent = DtxTouchColors.accentDetails;

        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: <Widget>[
            // Permanently Embedded Transport Bar (Play / Stop / Rec)
            EmbeddedTransportBar(studio: studio, accentColor: accent),

            // Top Unified Switcher: Module Song (01–63) vs Audio Backing Track / Recorder
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
              child: SegmentedButton<int>(
                key: const Key('song_primary_tab_selector'),
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                ),
                segments: const <ButtonSegment<int>>[
                  ButtonSegment<int>(
                    value: 0,
                    icon: Icon(Icons.queue_music_rounded, size: 15),
                    label: Text(
                      'Module Song (01–63)',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
                  ButtonSegment<int>(
                    value: 1,
                    icon: Icon(Icons.fiber_manual_record_rounded, size: 15),
                    label: Text(
                      'Audio Backing Track / Recorder',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
                ],
                selected: <int>{_primaryTab},
                onSelectionChanged: (sel) =>
                    setState(() => _primaryTab = sel.first),
              ),
            ),

            if (_primaryTab == 0)
              ..._buildModuleSongTab(studio, s, accent)
            else
              ..._buildBackingTrackAndRecorderTab(studio, accent),
          ],
        );
      },
    );
  }

  List<Widget> _buildModuleSongTab(
    Dtx700StudioController studio,
    SongMenuState s,
    Color accent,
  ) {
    return <Widget>[
      // Real-Time Hardware MIDI Transport Card (0xF3 / 0xFA / 0xFB / 0xFC / 0xF8 Clock)
      SectionCard(
        title: 'Module Song Transport · Sync Real-Time DTX700',
        subtitle:
            'Song Select (0xF3) · Start (0xFA) · Continue (0xFB) · Stop (0xFC) · MIDI Clock (0xF8 @ ${s.tempo} BPM)',
        icon: Icons.play_circle_outline_rounded,
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: (studio.moduleSongPlaying
                    ? DtxTouchColors.connectedGreen
                    : DtxTouchColors.border)
                .withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            studio.moduleSongPlaying
                ? 'PLAYING · CLK ${studio.songClockTicks}'
                : 'STOPPED',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: studio.moduleSongPlaying
                  ? DtxTouchColors.connectedGreen
                  : DtxTouchColors.textSecondary,
            ),
          ),
        ),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            FilledButton.icon(
              key: const Key('module_song_play_button'),
              onPressed: studio.playModuleSong,
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('Play (0xFA + Clock)'),
            ),
            FilledButton.tonalIcon(
              key: const Key('module_song_continue_button'),
              onPressed: studio.continueModuleSong,
              icon: const Icon(Icons.fast_forward_rounded, size: 17),
              label: const Text('Continue (0xFB)'),
            ),
            OutlinedButton.icon(
              key: const Key('module_song_stop_button'),
              onPressed: studio.stopModuleSong,
              icon: const Icon(Icons.stop_rounded, size: 18),
              label: const Text('Stop (0xFC)'),
            ),
          ],
        ),
      ),

      Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        child: Wrap(
          spacing: 6,
          children: <Widget>[
            for (var i = 0; i < _moduleSubTabs.length; i++)
              ChoiceChip(
                label: Text(_moduleSubTabs[i]),
                selected: _moduleSub == i,
                onSelected: (_) => setState(() => _moduleSub = i),
              ),
          ],
        ),
      ),

      switch (_moduleSub) {
        0 => SectionCard(
            title: 'Song · Common (01–63)',
            subtitle: 'Preset Song Select (0xF3), Loop, Tempo (MIDI Clock) & Name',
            icon: Icons.queue_music_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                DropdownButtonFormField<int>(
                  key: const Key('module_song_dropdown'),
                  value: s.songNumber.clamp(1, kDtxSongList.length),
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Preset Song (Official DTX700 Song List 01–63)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: <DropdownMenuItem<int>>[
                    for (final entry in kDtxSongList)
                      DropdownMenuItem<int>(
                        value: entry.number,
                        child: Text(
                          entry.formatted,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (songNum) {
                    if (songNum == null) return;
                    final entry = kDtxSongList.firstWhere(
                      (e) => e.number == songNum,
                      orElse: () => kDtxSongList.first,
                    );
                    _nameCtrl.text = entry.name;
                    studio.selectModuleSong(entry.number);
                  },
                ),
                const SizedBox(height: 10),
                ParamSwitchTile(
                  label: 'Loop',
                  subtitle: 'Repeat song continuously during playback',
                  value: s.loop,
                  onChanged: (v) => studio.mutateParam(
                    () => s.loop = v,
                    addrHi: 0x05,
                    addrMid: 0x00,
                    addrLo: 0x00,
                    data: <int>[v ? 1 : 0],
                    description: 'Song Loop',
                  ),
                ),
                ParamSliderRow(
                  label: 'Tempo',
                  valueText: '${s.tempo} BPM',
                  value: s.tempo.toDouble(),
                  min: 30,
                  max: 300,
                  divisions: 270,
                  onChanged: (v) => studio.updateSongTempo(v.round()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _nameCtrl,
                  maxLength: 16,
                  decoration: const InputDecoration(
                    labelText: 'Name (Song Name)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => studio.mutateParam(() => s.name = v),
                ),
              ],
            ),
          ),
        1 => SectionCard(
            title: 'Song · MIDI',
            subtitle: 'Song channel MIDI transmit & mixer settings',
            icon: Icons.cable_outlined,
            child: Column(
              children: <Widget>[
                ParamSwitchTile(
                  label: 'Transmit',
                  value: s.transmit,
                  onChanged: (v) => studio.mutateParam(() => s.transmit = v),
                ),
                ParamSliderRow(
                  label: 'Volume',
                  valueText: '${s.volume}',
                  value: s.volume.toDouble(),
                  min: 0,
                  max: 127,
                  divisions: 127,
                  onChanged: (v) =>
                      studio.mutateParam(() => s.volume = v.round()),
                ),
                ParamSliderRow(
                  label: 'Pan',
                  valueText: s.pan == 0
                      ? 'Center'
                      : (s.pan < 0 ? 'L${-s.pan}' : 'R${s.pan}'),
                  value: s.pan.toDouble(),
                  min: -64,
                  max: 63,
                  divisions: 127,
                  onChanged: (v) => studio.mutateParam(() => s.pan = v.round()),
                ),
                ParamSliderRow(
                  label: 'MSB',
                  valueText: '${s.msb}',
                  value: s.msb.toDouble(),
                  min: 0,
                  max: 127,
                  divisions: 127,
                  onChanged: (v) => studio.mutateParam(() => s.msb = v.round()),
                ),
                ParamSliderRow(
                  label: 'LSB',
                  valueText: '${s.lsb}',
                  value: s.lsb.toDouble(),
                  min: 0,
                  max: 127,
                  divisions: 127,
                  onChanged: (v) => studio.mutateParam(() => s.lsb = v.round()),
                ),
                ParamSliderRow(
                  label: 'PC',
                  valueText: '${s.pc}',
                  value: s.pc.toDouble(),
                  min: 1,
                  max: 128,
                  divisions: 127,
                  onChanged: (v) => studio.mutateParam(() => s.pc = v.round()),
                ),
                ParamSliderRow(
                  label: 'VarSend (Dry)',
                  valueText: '${s.varSend}',
                  value: s.varSend.toDouble(),
                  min: 0,
                  max: 127,
                  divisions: 127,
                  onChanged: (v) =>
                      studio.mutateParam(() => s.varSend = v.round()),
                ),
                ParamSliderRow(
                  label: 'ChoSend',
                  valueText: '${s.choSend}',
                  value: s.choSend.toDouble(),
                  min: 0,
                  max: 127,
                  divisions: 127,
                  onChanged: (v) =>
                      studio.mutateParam(() => s.choSend = v.round()),
                ),
                ParamSliderRow(
                  label: 'RevSend',
                  valueText: '${s.revSend}',
                  value: s.revSend.toDouble(),
                  min: 0,
                  max: 127,
                  divisions: 127,
                  onChanged: (v) =>
                      studio.mutateParam(() => s.revSend = v.round()),
                ),
              ],
            ),
          ),
        2 => SectionCard(
            title: 'Song · Job',
            subtitle: 'Copy, Clear, and Import SMF (.mid)',
            icon: Icons.build_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    ParamDropdownRow<String>(
                      label: 'Copy Bank',
                      value: _copyBank,
                      items: const <String>['User', 'Preset'],
                      onChanged: (v) => setState(() => _copyBank = v),
                    ),
                    SizedBox(
                      width: 140,
                      child: DropdownButtonFormField<int>(
                        value: _copyNumber,
                        decoration: const InputDecoration(
                          labelText: 'Song #',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: List<DropdownMenuItem<int>>.generate(
                          30,
                          (i) => DropdownMenuItem<int>(
                            value: i + 1,
                            child: Text('Song ${i + 1}'),
                          ),
                        ),
                        onChanged: (v) {
                          if (v != null) setState(() => _copyNumber = v);
                        },
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        studio.mutateParam(() {
                          s.usedKb = (s.usedKb + 16).clamp(0, s.totalKb);
                        });
                        _snack('Copied $_copyBank Song $_copyNumber.');
                      },
                      icon: const Icon(Icons.copy_outlined),
                      label: const Text('Copy'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        studio.mutateParam(() {
                          s.usedKb = (s.usedKb - 16).clamp(0, s.totalKb);
                        });
                        _snack('Cleared active User Song.');
                      },
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Clear'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _smfPath,
                        decoration: const InputDecoration(
                          labelText: 'Standard MIDI File (.mid)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () {
                        studio.mutateParam(() {
                          s.userSongsCount =
                              (s.userSongsCount + 1).clamp(1, 30);
                          s.usedKb = (s.usedKb + 24).clamp(0, s.totalKb);
                        });
                        _snack('Imported SMF: ${_smfPath.text.trim()}');
                      },
                      icon: const Icon(Icons.file_download_outlined),
                      label: const Text('ImprtSMF'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        _ => SectionCard(
            title: 'Song · MemInfo',
            subtitle: 'Internal User Song memory utilization',
            icon: Icons.memory_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: <Widget>[
                    InfoChip(
                      icon: Icons.storage_outlined,
                      label: 'Used Memory',
                      value: '${s.usedKb} KB / ${s.totalKb} KB',
                    ),
                    InfoChip(
                      icon: Icons.pie_chart_outline,
                      label: 'Free Space',
                      value: '${s.totalKb - s.usedKb} KB',
                    ),
                    InfoChip(
                      icon: Icons.music_note_outlined,
                      label: 'User Songs',
                      value: '${s.userSongsCount} / 30',
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: (s.usedKb / s.totalKb).clamp(0.0, 1.0),
                    minHeight: 12,
                  ),
                ),
              ],
            ),
          ),
      },
    ];
  }

  List<Widget> _buildBackingTrackAndRecorderTab(
    Dtx700StudioController studio,
    Color accent,
  ) {
    final br = studio.backingAndRecorder;
    return <Widget>[
      // 1. AUDIO BACKING TRACK PLAYER
      SectionCard(
        title: 'Audio Backing Track Player (.wav · .mp3 · .ogg · .flac)',
        subtitle:
            'Buka file lagu pengiring lokal dengan Volume, Loop A–B, Tempo/Speed & Pitch',
        icon: Icons.library_music_rounded,
        trailing: FilledButton.tonalIcon(
          key: const Key('backing_open_audio_button'),
          style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
          onPressed: () => _browseBackingTrack(studio),
          icon: const Icon(Icons.folder_open_rounded, size: 16),
          label: const Text('Open Audio'),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.audio_file_rounded, color: accent, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    br.backingTrackName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const Key('backing_play_stop_button'),
                  onPressed: br.backingTrackPath == null
                      ? null
                      : () => studio.toggleBackingTrackPlayback(),
                  icon: Icon(
                    br.isBackingPlaying
                        ? Icons.stop_rounded
                        : Icons.play_arrow_rounded,
                    size: 18,
                  ),
                  label: Text(br.isBackingPlaying ? 'Stop' : 'Play'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ParamSliderRow(
              label: 'Backing Track Volume',
              valueText: '${(br.backingVolume * 100).round()}%',
              value: br.backingVolume,
              min: 0.0,
              max: 1.5,
              defaultValue: 0.85,
              decimals: 2,
              onChanged: (v) => studio.updateBackingTrackSettings(volume: v),
            ),
            ParamSliderRow(
              label: 'Tempo / Speed',
              valueText: '${(br.tempoScale * 100).round()}%',
              value: br.tempoScale,
              min: 0.5,
              max: 1.5,
              defaultValue: 1.0,
              decimals: 2,
              onChanged: (v) => studio.updateBackingTrackSettings(tempoScale: v),
            ),
            ParamSliderRow(
              label: 'Pitch Shift',
              valueText: br.pitchSemitones == 0
                  ? '0 st'
                  : '${br.pitchSemitones > 0 ? '+' : ''}${br.pitchSemitones} st',
              value: br.pitchSemitones.toDouble(),
              min: -12,
              max: 12,
              defaultValue: 0,
              onChanged: (v) =>
                  studio.updateBackingTrackSettings(pitchSemitones: v.round()),
            ),
            ParamSwitchTile(
              label: 'Loop A–B',
              subtitle:
                  'A: ${br.loopStartSec.toStringAsFixed(1)}s  →  B: ${br.loopEndSec.toStringAsFixed(1)}s',
              value: br.loopAbEnabled,
              onChanged: (v) =>
                  studio.updateBackingTrackSettings(loopAbEnabled: v),
            ),
            if (br.loopAbEnabled)
              Row(
                children: <Widget>[
                  Expanded(
                    child: ParamSliderRow(
                      label: 'Loop A (Start)',
                      valueText: '${br.loopStartSec.toStringAsFixed(1)}s',
                      value: br.loopStartSec,
                      min: 0,
                      max: 300,
                      defaultValue: 0,
                      decimals: 1,
                      onChanged: (v) =>
                          studio.updateBackingTrackSettings(loopStartSec: v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ParamSliderRow(
                      label: 'Loop B (End)',
                      valueText: '${br.loopEndSec.toStringAsFixed(1)}s',
                      value: br.loopEndSec.clamp(1.0, 360.0),
                      min: 1,
                      max: 360,
                      defaultValue: 30,
                      decimals: 1,
                      onChanged: (v) =>
                          studio.updateBackingTrackSettings(loopEndSec: v),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),

      // 2. DRUM PERFORMANCE RECORDER & EXPORT (.WAV / .MID)
      SectionCard(
        title: 'Drum Recorder & Export (.WAV / .MID)',
        subtitle:
            'Rekam pukulan MIDI IN dari modul DTX700 + External WAV Sampler bersamaan dengan Backing Track',
        icon: Icons.fiber_manual_record_rounded,
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: (br.isRecording ? Colors.redAccent : accent)
                .withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            br.isRecording
                ? 'REC ● ${br.recordedEventCount} hits'
                : '${br.recordedEventCount} hits terekam',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: br.isRecording ? Colors.redAccent : accent,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                FilledButton.icon(
                  key: const Key('recorder_rec_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: br.isRecording
                        ? Colors.redAccent
                        : Colors.redAccent.withValues(alpha: 0.25),
                    foregroundColor:
                        br.isRecording ? Colors.white : Colors.redAccent,
                  ),
                  onPressed: () => studio.toggleDrumRecording(),
                  icon: Icon(
                    br.isRecording
                        ? Icons.stop_rounded
                        : Icons.fiber_manual_record_rounded,
                    size: 17,
                  ),
                  label: Text(br.isRecording ? 'Stop Rec' : 'Rec'),
                ),
                OutlinedButton.icon(
                  key: const Key('recorder_export_mid_button'),
                  onPressed: () async {
                    final msg = await studio.exportRecordingToMidi(
                      _exportPathCtrl.text.trim(),
                    );
                    _snack(msg);
                  },
                  icon: const Icon(Icons.piano_rounded, size: 16),
                  label: const Text('Export .MID'),
                ),
                FilledButton.tonalIcon(
                  key: const Key('recorder_export_wav_button'),
                  onPressed: () async {
                    final msg = await studio.exportRecordingToWav(
                      _exportPathCtrl.text.trim(),
                    );
                    _snack(msg);
                  },
                  icon: const Icon(Icons.audiotrack_rounded, size: 16),
                  label: const Text('Export .WAV'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _exportPathCtrl,
              style: const TextStyle(fontSize: 12),
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'Path Export Rekaman (ekstensi .mid / .wav otomatis)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    ];
  }
}
