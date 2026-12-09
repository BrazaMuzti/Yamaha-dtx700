// Tab 4 — WAV Sample Converter
//
// Musician-friendly sample converter that prepares any WAV audio file for the
// Yamaha DTX-700 (44.1 kHz, 16-bit, Mono, silence-trimmed & normalized) using
// clean action buttons and a live progress bar — without any raw dumps.

import 'dart:io';
import 'dart:typed_data';

import 'package:dtx700_app/core/dtx700_core.dart';
import 'package:flutter/material.dart';

import '../wav_encoder.dart';
import '../widgets/studio_widgets.dart';

class WavTab extends StatefulWidget {
  const WavTab({super.key});

  @override
  State<WavTab> createState() => _WavTabState();
}

class _WavTabState extends State<WavTab> {
  final TextEditingController _input = TextEditingController();
  final TextEditingController _output =
      TextEditingController(text: '/tmp/dtx700_export.wav');

  bool _busy = false;
  double _progress = 0.0;
  String _stageText = 'Select a WAV audio file to prepare for DTX700';
  String? _statusMessage;
  bool _statusIsError = false;

  Int16List? _pcm;
  int? _sourceRate;
  int? _sourceChannels;
  double? _durationSeconds;

  @override
  void dispose() {
    _input.dispose();
    _output.dispose();
    super.dispose();
  }

  Future<void> _convert() async {
    if (_busy) return;
    final path = _input.text.trim();
    if (path.isEmpty) {
      setState(() {
        _statusMessage = 'Please enter the path to an input WAV sample.';
        _statusIsError = true;
      });
      return;
    }

    setState(() {
      _busy = true;
      _progress = 0.1;
      _stageText = 'Reading audio file...';
      _statusMessage = null;
      _statusIsError = false;
      _pcm = null;
    });

    try {
      final raw = File(path).readAsBytesSync();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return;

      setState(() {
        _progress = 0.3;
        _stageText = 'Decoding audio & mixing to mono...';
      });
      final decoded = decodeWav(raw);
      final mono = decoded.toMono();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return;

      setState(() {
        _progress = 0.55;
        _stageText = 'Trimming silence & normalizing volume...';
      });
      final trimmed = trimAndNormalize(mono);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return;

      setState(() {
        _progress = 0.8;
        _stageText = 'Resampling to 44.1 kHz (16-bit PCM)...';
      });
      final resampled =
          resample(trimmed.samples, trimmed.sampleRate, kTargetSampleRate);
      final pcm = quantize16(resampled);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!mounted) return;

      final duration = pcm.length / kTargetSampleRate;
      setState(() {
        _busy = false;
        _progress = 1.0;
        _stageText = 'Sample converted and ready to export';
        _pcm = pcm;
        _sourceRate = decoded.sampleRate;
        _sourceChannels = decoded.channels;
        _durationSeconds = duration;
        _statusMessage =
            'Audio optimized for Yamaha DTX700 (${duration.toStringAsFixed(2)} s · 44.1 kHz Mono).';
        _statusIsError = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _progress = 0.0;
        _stageText = 'Conversion could not be completed';
        _pcm = null;
        _sourceRate = null;
        _sourceChannels = null;
        _durationSeconds = null;
        _statusMessage =
            'Could not convert that file. Make sure the path exists and is a '
            'valid uncompressed WAV audio file.';
        _statusIsError = true;
      });
    }
  }

  Future<void> _export() async {
    if (_busy) return;
    final pcm = _pcm;
    if (pcm == null) return;
    final outPath = _output.text.trim();
    if (outPath.isEmpty) {
      setState(() {
        _statusMessage = 'Please enter a destination path for the exported WAV.';
        _statusIsError = true;
      });
      return;
    }

    setState(() {
      _busy = true;
      _progress = 0.4;
      _stageText = 'Saving 44.1 kHz 16-bit Mono WAV...';
      _statusMessage = null;
      _statusIsError = false;
    });

    try {
      final bytes = encodeWav16(pcm, kTargetSampleRate);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      File(outPath).writeAsBytesSync(bytes);
      if (!mounted) return;

      setState(() {
        _busy = false;
        _progress = 1.0;
        _stageText = 'Export complete';
        _statusMessage = 'Saved DTX700-ready WAV sample to $outPath.';
        _statusIsError = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Exported sample to $outPath')),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _progress = 0.0;
        _stageText = 'Export failed';
        _statusMessage = 'Could not save the exported WAV file. Check permissions.';
        _statusIsError = true;
      });
    }
  }

  String _formatRate(int hz) => '${(hz / 1000).toStringAsFixed(1)} kHz';

  String _formatChannels(int ch) {
    if (ch == 1) return 'Mono';
    if (ch == 2) return 'Stereo';
    return '$ch ch';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percentText = '${(_progress * 100).round()}%';

    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: <Widget>[
        SectionCard(
          title: 'WAV Sample Converter',
          subtitle:
              'Automatically trims silence, normalizes level, and formats to '
              '44.1 kHz 16-bit Mono for DTX700',
          icon: Icons.graphic_eq,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              TextField(
                controller: _input,
                enabled: !_busy,
                decoration: const InputDecoration(
                  labelText: 'Source audio file (.wav)',
                  hintText: '/path/to/your_drum_hit.wav',
                  prefixIcon: Icon(Icons.audio_file_outlined),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _output,
                enabled: !_busy,
                decoration: const InputDecoration(
                  labelText: 'Export destination (.wav)',
                  prefixIcon: Icon(Icons.save_alt_outlined),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: _busy ? null : _convert,
                    icon: const Icon(Icons.auto_fix_high_outlined),
                    label: const Text('Convert Sample'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: (_busy || _pcm == null) ? null : _export,
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Export WAV'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _stageText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Text(
                    percentText,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: _progress,
                  minHeight: 10,
                ),
              ),
              if (_statusMessage != null) ...<Widget>[
                const SizedBox(height: 12),
                StatusBanner(
                  message: _statusMessage!,
                  isError: _statusIsError,
                ),
              ],
            ],
          ),
        ),
        if (_pcm != null && _durationSeconds != null)
          SectionCard(
            title: 'Converted Sample Summary',
            subtitle: 'Ready to load onto your Yamaha DTX700',
            icon: Icons.check_circle_outline,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                InfoChip(
                  icon: Icons.timer_outlined,
                  label: 'Duration',
                  value: '${_durationSeconds!.toStringAsFixed(2)} s',
                ),
                const InfoChip(
                  icon: Icons.high_quality_outlined,
                  label: 'Output Format',
                  value: '44.1 kHz · 16-bit Mono',
                ),
                if (_sourceRate != null && _sourceChannels != null)
                  InfoChip(
                    icon: Icons.input_outlined,
                    label: 'Original Source',
                    value:
                        '${_formatRate(_sourceRate!)} · ${_formatChannels(_sourceChannels!)}',
                  ),
                const InfoChip(
                  icon: Icons.tune,
                  label: 'Audio Prep',
                  value: 'Trimmed & Normalized',
                ),
              ],
            ),
          ),
      ],
    );
  }
}
