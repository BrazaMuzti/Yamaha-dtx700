// Authentic Yamaha DTX700 Training Mode:
//   - Groove Check (Real-Time Timing Accuracy -100ms..+100ms + Velocity Dynamics)
//   - Rhythm Gate (Easy ±60ms / Normal ±35ms / Strict ±18ms Window)
//   - Measure Break (Play N bars with Click -> M silent bars to test internal groove)
//   - Built-in Tap Tempo (30–300 BPM) + Metronome Start/Stop synced to DTX700

import 'package:flutter/material.dart';

import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';
import '../widgets/rotary_controls.dart';
import '../widgets/studio_widgets.dart';

class TrainingScreen extends StatelessWidget {
  const TrainingScreen({super.key, required this.studio});

  final Dtx700StudioController studio;

  @override
  Widget build(BuildContext context) {
    const accent = DtxTouchColors.accentDetails;

    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) {
        final t = studio.training;
        final c = studio.click;
        final gateMs = t.gateWindowMs;
        final lastDelta = t.lastDeltaMs;

        final String verdict;
        final Color verdictColor;
        if (t.totalHits == 0) {
          verdict = 'READY · Pukul Pad atau QWERTY';
          verdictColor = DtxTouchColors.textSecondary;
        } else if (lastDelta.abs() <= (gateMs * 0.45).round()) {
          verdict = 'JUST! (${lastDelta >= 0 ? '+$lastDelta' : lastDelta} ms)';
          verdictColor = DtxTouchColors.connectedGreen;
        } else if (t.lastInGate) {
          verdict =
              '${lastDelta < 0 ? 'SLIGHTLY EARLY' : 'SLIGHTLY LATE'} (${lastDelta >= 0 ? '+$lastDelta' : lastDelta} ms)';
          verdictColor = Colors.amber;
        } else {
          verdict =
              '${lastDelta < 0 ? 'EARLY (OUT OF GATE)' : 'LATE (OUT OF GATE)'} (${lastDelta >= 0 ? '+$lastDelta' : lastDelta} ms)';
          verdictColor = Colors.redAccent;
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
          children: <Widget>[
            // Top Control Strip: Mode + Enable + Click Start/Stop + TAP TEMPO
            SectionCard(
              title: 'DTX700 Training · Groove Check & Rhythm Gate',
              subtitle:
                  'Analisis akurasi tempo real-time (Early / Just / Late) & konsistensi dinamika pukulan dari modul DTX700 / QWERTY',
              icon: Icons.speed_rounded,
              trailing: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  FilledButton.tonalIcon(
                    key: const Key('training_tap_tempo_btn'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: studio.tapTempo,
                    icon: const Icon(Icons.touch_app_rounded, size: 16),
                    label: Text(
                      'TAP (${c.tempo} BPM)',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    key: const Key('training_click_toggle_btn'),
                    style: FilledButton.styleFrom(
                      backgroundColor: c.running ? Colors.redAccent : accent,
                      foregroundColor: const Color(0xFF0A1014),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () {
                      if (!t.enabled) studio.setTrainingEnabled(true);
                      studio.toggleClick();
                    },
                    icon: Icon(
                      c.running ? Icons.stop : Icons.play_arrow,
                      size: 16,
                    ),
                    label: Text(
                      c.running ? 'Stop Click' : 'Start Click',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      SegmentedButton<int>(
                        key: const Key('training_mode_selector'),
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                        ),
                        segments: const <ButtonSegment<int>>[
                          ButtonSegment<int>(
                            value: 0,
                            label: Text(
                              'Groove Check',
                              style: TextStyle(fontSize: 11.5),
                            ),
                          ),
                          ButtonSegment<int>(
                            value: 1,
                            label: Text(
                              'Rhythm Gate',
                              style: TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ],
                        selected: <int>{t.mode},
                        onSelectionChanged: (s) =>
                            studio.setTrainingMode(s.first),
                      ),
                      FilterChip(
                        key: const Key('training_enable_chip'),
                        visualDensity: VisualDensity.compact,
                        selected: t.enabled,
                        selectedColor: accent.withValues(alpha: 0.26),
                        label: Text(
                          t.enabled ? 'Training: ACTIVE' : 'Training: OFF',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: t.enabled
                                ? accent
                                : DtxTouchColors.textSecondary,
                          ),
                        ),
                        onSelected: studio.setTrainingEnabled,
                      ),
                      SegmentedButton<String>(
                        key: const Key('training_difficulty_selector'),
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                        ),
                        segments: const <ButtonSegment<String>>[
                          ButtonSegment<String>(
                            value: 'Easy',
                            label: Text('Easy (±60ms)', style: TextStyle(fontSize: 11)),
                          ),
                          ButtonSegment<String>(
                            value: 'Normal',
                            label: Text('Normal (±35ms)', style: TextStyle(fontSize: 11)),
                          ),
                          ButtonSegment<String>(
                            value: 'Strict',
                            label: Text('Strict (±18ms)', style: TextStyle(fontSize: 11)),
                          ),
                        ],
                        selected: <String>{t.gateDifficulty},
                        onSelectionChanged: (s) =>
                            studio.setTrainingDifficulty(s.first),
                      ),
                      OutlinedButton.icon(
                        key: const Key('training_reset_btn'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: studio.resetTrainingStats,
                        icon: const Icon(Icons.restart_alt, size: 15),
                        label: const Text(
                          'Reset Skor',
                          style: TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Timing Accuracy Meter (Early <- JUST -> Late)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF14171D),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: verdictColor.withValues(alpha: 0.55),
                        width: 1.4,
                      ),
                    ),
                    child: Column(
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Text(
                              'Last Pad: ${t.lastPadLabel} (Vel ${t.lastVelocity})',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: DtxTouchColors.textSecondary,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: verdictColor.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: verdictColor),
                              ),
                              child: Text(
                                verdict,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  color: verdictColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 78,
                          width: double.infinity,
                          child: CustomPaint(
                            key: const Key('groove_check_meter_canvas'),
                            painter: _GrooveCheckMeterPainter(
                              deltaMs: lastDelta,
                              gateWindowMs: gateMs,
                              hasHit: t.totalHits > 0,
                              verdictColor: verdictColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        // 4 Live KPI Chips
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: <Widget>[
                            InfoChip(
                              icon: Icons.verified_outlined,
                              label: 'Akurasi Gate',
                              value: '${t.accuracyPercent.toStringAsFixed(1)}%',
                            ),
                            InfoChip(
                              icon: Icons.timer_outlined,
                              label: 'Rata-rata Offset',
                              value: '${t.avgAbsDeltaMs.toStringAsFixed(1)} ms',
                            ),
                            InfoChip(
                              icon: Icons.equalizer_rounded,
                              label: 'Konsistensi Vel',
                              value: '${t.velocityConsistencyPercent}%',
                            ),
                            InfoChip(
                              icon: Icons.sports_score_outlined,
                              label: 'Total Hit',
                              value: '${t.inGateHits} / ${t.totalHits}',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Measure Break + Tempo Controls (2-column responsive layout)
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 820;
                final measureBreakCard = SectionCard(
                  title: 'Measure Break (Latihan Internal Groove)',
                  subtitle:
                      'Mematikan bunyi Click otomatis selama beberapa bar untuk melatih stabilitas tempo internal',
                  icon: Icons.volume_off_outlined,
                  trailing: Switch(
                    key: const Key('measure_break_switch'),
                    value: t.measureBreakActive,
                    onChanged: (v) => studio.setMeasureBreak(active: v),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (t.measureBreakActive)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: (t.isInBreakBar
                                      ? Colors.amber
                                      : DtxTouchColors.connectedGreen)
                                  .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: t.isInBreakBar
                                    ? Colors.amber
                                    : DtxTouchColors.connectedGreen,
                              ),
                            ),
                            child: Text(
                              t.isInBreakBar
                                  ? 'BREAK BAR (Click Muted — Jaga Tempo!)'
                                  : 'PLAY BAR (Click Aktif)',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: t.isInBreakBar
                                    ? Colors.amber
                                    : DtxTouchColors.connectedGreen,
                              ),
                            ),
                          ),
                        ),
                      DtxHorizontalBarControl(
                        label: 'Play Bars (Click ON)',
                        value: t.playBars.toDouble(),
                        min: 1,
                        max: 8,
                        defaultValue: 4,
                        valueText: '${t.playBars} bar',
                        accentColor: accent,
                        onChanged: (v) =>
                            studio.setMeasureBreak(playBars: v.round()),
                      ),
                      DtxHorizontalBarControl(
                        label: 'Break Bars (Click Muted)',
                        value: t.breakBars.toDouble(),
                        min: 1,
                        max: 4,
                        defaultValue: 1,
                        valueText: '${t.breakBars} bar',
                        accentColor: Colors.amber,
                        onChanged: (v) =>
                            studio.setMeasureBreak(breakBars: v.round()),
                      ),
                    ],
                  ),
                );

                final historyCard = SectionCard(
                  title: 'Riwayat Pukulan Terbaru (24 Hit Terakhir)',
                  subtitle:
                      'Setiap batang menunjukkan deviasi ms (kiri = Early, kanan = Late) dan kekuatan Velocity',
                  icon: Icons.bar_chart_rounded,
                  child: t.history.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 18),
                          child: Center(
                            child: Text(
                              'Aktifkan Training & pukul pad (atau tekan Start Click) untuk melihat grafik histori tempo.',
                              style: TextStyle(
                                fontSize: 12,
                                color: DtxTouchColors.textSecondary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : Column(
                          children: <Widget>[
                            for (final h in t.history.take(8))
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 3),
                                child: Row(
                                  children: <Widget>[
                                    SizedBox(
                                      width: 82,
                                      child: Text(
                                        h.padLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 62,
                                      child: Text(
                                        '${h.deltaMs >= 0 ? '+${h.deltaMs}' : h.deltaMs} ms',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: h.inGate
                                              ? DtxTouchColors.connectedGreen
                                              : Colors.redAccent,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: LinearProgressIndicator(
                                          value: h.velocity / 127.0,
                                          minHeight: 7,
                                          color: h.inGate
                                              ? accent
                                              : Colors.redAccent,
                                          backgroundColor: DtxTouchColors.track,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 44,
                                      child: Text(
                                        'V:${h.velocity}',
                                        textAlign: TextAlign.right,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: DtxTouchColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                );

                if (!isWide) {
                  return Column(
                    children: <Widget>[
                      measureBreakCard,
                      historyCard,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: measureBreakCard),
                    const SizedBox(width: 10),
                    Expanded(child: historyCard),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _GrooveCheckMeterPainter extends CustomPainter {
  const _GrooveCheckMeterPainter({
    required this.deltaMs,
    required this.gateWindowMs,
    required this.hasHit,
    required this.verdictColor,
  });

  final int deltaMs;
  final int gateWindowMs;
  final bool hasHit;
  final Color verdictColor;

  @override
  void paint(Canvas canvas, Size size) {
    const padX = 24.0;
    final w = size.width - padX * 2;
    if (w <= 20) return;
    final midX = padX + w * 0.5;
    final trackY = size.height * 0.50;

    // Background track (-100ms .. +100ms)
    final trackRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(padX, trackY - 8, w, 16),
      const Radius.circular(8),
    );
    canvas.drawRRect(trackRect, Paint()..color = const Color(0xFF232833));

    // Gate pass band (highlighted green zone around center)
    final gateHalfPx = ((gateWindowMs / 100.0).clamp(0.05, 0.95)) * (w * 0.5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(midX - gateHalfPx, trackY - 9, midX + gateHalfPx, trackY + 9),
        const Radius.circular(6),
      ),
      Paint()..color = DtxTouchColors.connectedGreen.withValues(alpha: 0.28),
    );

    // Center "JUST" line
    canvas.drawLine(
      Offset(midX, trackY - 18),
      Offset(midX, trackY + 18),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.75)
        ..strokeWidth = 2,
    );

    // Axis captions
    final labelStyle = TextStyle(
      fontSize: 10,
      fontWeight: FontWeight.w700,
      color: Colors.white.withValues(alpha: 0.65),
    );
    void drawLabel(String text, double cx, double y) {
      final tp = TextPainter(
        text: TextSpan(text: text, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, y));
    }

    drawLabel('-100ms EARLY', padX + 36, trackY + 18);
    drawLabel('JUST (0ms)', midX, trackY + 18);
    drawLabel('LATE +100ms', padX + w - 36, trackY + 18);

    // Live hit indicator needle
    if (hasHit) {
      final norm = (deltaMs.clamp(-100, 100) / 100.0);
      final hitX = midX + norm * (w * 0.5);
      canvas.drawCircle(
        Offset(hitX, trackY),
        13,
        Paint()..color = verdictColor.withValues(alpha: 0.30),
      );
      canvas.drawCircle(Offset(hitX, trackY), 7.5, Paint()..color = verdictColor);
      canvas.drawCircle(
        Offset(hitX, trackY),
        7.5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GrooveCheckMeterPainter oldDelegate) =>
      oldDelegate.deltaMs != deltaMs ||
      oldDelegate.gateWindowMs != gateWindowMs ||
      oldDelegate.hasHit != hasHit;
}
