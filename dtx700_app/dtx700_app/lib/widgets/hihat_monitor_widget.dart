// Real-Time Hi-Hat Controller & Calibration Monitor (`CC#4 Foot Control` 0–127)
//
// Matches Yamaha DTX700 `Drum:Instr:Setup:HiHat` & `Utility -> Pad`:
//   - Live animated top/bottom hi-hat cymbal gap driven by incoming MIDI CC#4
//   - Real-time 0..127 Foot Control gauge + Open / Half-Open / Closed / Splash badge
//   - Foot Close Position (`-64..+63`), Foot Splash Sensitivity (`-64..+63`),
//     HH Kick Vel Sens (`0..127`) & interactive calibration test slider

import 'package:flutter/material.dart';

import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';
import 'rotary_controls.dart';
import 'studio_widgets.dart';

class HiHatCalibrationMonitor extends StatelessWidget {
  const HiHatCalibrationMonitor({
    super.key,
    required this.studio,
    this.accentColor,
  });

  final Dtx700StudioController studio;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final accent = accentColor ?? DtxTouchColors.accentTriggerEdit;
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) {
        final cc4 = studio.hiHatCc4Value.clamp(0, 127);
        final u = studio.utility;
        final closeThreshold = (96 + (u.footClosePos ~/ 2)).clamp(50, 124);
        final halfOpenThreshold = (38 + (u.hhHalfOpenOffset ~/ 2)).clamp(12, closeThreshold - 8);
        final String stateLabel;
        final Color stateColor;
        if (cc4 >= closeThreshold) {
          stateLabel = 'CLOSED (Tight)';
          stateColor = DtxTouchColors.connectedGreen;
        } else if (cc4 >= halfOpenThreshold) {
          stateLabel = 'HALF-OPEN';
          stateColor = accent;
        } else {
          stateLabel = 'OPEN';
          stateColor = DtxTouchColors.accentKitEdit;
        }

        // Visual cymbal gap in pixels (open = 24px, closed = 2px)
        final gapPx = 2.0 + (1.0 - cc4 / 127.0) * 22.0;

        return SectionCard(
          title: 'Hi-Hat Controller & Calibration Monitor (CC#4)',
          subtitle:
              'Posisi pedal real-time (0–127), Foot Close Position & Foot Splash Sensitivity',
          icon: Icons.hdr_weak,
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: stateColor.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: stateColor),
            ),
            child: Text(
              '$stateLabel · CC#4=$cc4',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: stateColor,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Visual Hi-Hat Top/Bottom Cymbal Gap + Meter
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: DtxTouchColors.bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: DtxTouchColors.border),
                ),
                child: Row(
                  children: <Widget>[
                    // Animated Hi-Hat Pair Silhouette
                    SizedBox(
                      width: 96,
                      height: 62,
                      child: Stack(
                        alignment: Alignment.center,
                        children: <Widget>[
                          // Stand rod
                          Container(
                            width: 3,
                            height: 58,
                            color: DtxTouchColors.border,
                          ),
                          // Top cymbal moves smoothly with CC#4
                          AnimatedPositioned(
                            duration: const Duration(milliseconds: 60),
                            top: 28 - gapPx,
                            child: Container(
                              width: 78,
                              height: 7,
                              decoration: BoxDecoration(
                                color: stateColor,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                          // Bottom stationary cymbal
                          Positioned(
                            top: 38,
                            child: Container(
                              width: 78,
                              height: 7,
                              decoration: BoxDecoration(
                                color: DtxTouchColors.textSecondary
                                    .withValues(alpha: 0.8),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              const Expanded(
                                child: Text(
                                  'Pedal Position (CC#4)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  '$cc4 / 127 (Close ≥ $closeThreshold)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: stateColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: cc4 / 127.0,
                              minHeight: 10,
                              color: stateColor,
                              backgroundColor: DtxTouchColors.track,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: <Widget>[
                              const Text(
                                'Simulasi Pedal:',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: DtxTouchColors.textSecondary,
                                ),
                              ),
                              Expanded(
                                child: SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 3,
                                    thumbShape: const RoundSliderThumbShape(
                                      enabledThumbRadius: 6,
                                    ),
                                  ),
                                  child: Slider(
                                    value: cc4.toDouble(),
                                    min: 0,
                                    max: 127,
                                    activeColor: stateColor,
                                    onChanged: (v) =>
                                        studio.simulateHiHatPedal(v.round()),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // Live 1-Click Pedal Calibration Buttons (captures real hardware CC#4!)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  FilledButton.tonalIcon(
                    key: const Key('hh_calibrate_closed_btn'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () =>
                        studio.calibrateHiHatFromCurrentCc4(isClosed: true),
                    icon: const Icon(Icons.compress_rounded, size: 15),
                    label: const Text(
                      'Calibrate Closed (CC#4)',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    key: const Key('hh_calibrate_half_btn'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () =>
                        studio.calibrateHiHatFromCurrentCc4(isClosed: false),
                    icon: const Icon(Icons.tune_rounded, size: 15),
                    label: const Text(
                      'Calibrate Half-Open',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('hh_calibrate_reset_btn'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: studio.resetHiHatCalibration,
                    icon: const Icon(Icons.restart_alt, size: 15),
                    label: const Text('Reset', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Point 7a: Compact 2-Column (2x2) Grid for Foot Close, Half-Open, Foot Splash, HH Kick Vel
              Column(
                key: const Key('hihat_params_2col_grid'),
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: DtxHorizontalBarControl(
                          label: 'Foot Close Pos',
                          value: u.footClosePos.clamp(-32, 32).toDouble(),
                          min: -32,
                          max: 32,
                          defaultValue: 0,
                          height: 32,
                          valueText:
                              '${u.footClosePos >= 0 ? '+' : ''}${u.footClosePos}',
                          accentColor: accent,
                          onChanged: (v) => studio.mutateParam(
                            () => u.footClosePos = v.round(),
                            addrHi: 0x00,
                            addrMid: 0x01,
                            addrLo: 0x03,
                            data: <int>[(v.round() + 64).clamp(32, 96)],
                            description: 'HH Foot Close Position (${v.round()})',
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: DtxHorizontalBarControl(
                          label: 'Half-Open Offset',
                          value: u.hhHalfOpenOffset.clamp(-32, 32).toDouble(),
                          min: -32,
                          max: 32,
                          defaultValue: 0,
                          height: 32,
                          valueText:
                              '${u.hhHalfOpenOffset >= 0 ? '+' : ''}${u.hhHalfOpenOffset}',
                          accentColor: accent,
                          onChanged: (v) => studio.mutateParam(
                            () => u.hhHalfOpenOffset = v.round(),
                            addrHi: 0x00,
                            addrMid: 0x01,
                            addrLo: 0x07,
                            data: <int>[(v.round() + 64).clamp(32, 96)],
                            description: 'HH Half-Open Offset (${v.round()})',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: DtxHorizontalBarControl(
                          label: 'Foot Splash Sens',
                          value: u.footSplashSens.clamp(0, 127).toDouble(),
                          min: 0,
                          max: 127,
                          defaultValue: 0,
                          height: 32,
                          valueText: u.footSplashSens <= 0
                              ? 'off'
                              : '${u.footSplashSens}',
                          accentColor: accent,
                          onChanged: (v) => studio.mutateParam(
                            () => u.footSplashSens = v.round(),
                            addrHi: 0x00,
                            addrMid: 0x01,
                            addrLo: 0x04,
                            data: <int>[v.round().clamp(0, 127)],
                            description:
                                'HH Foot Splash Sensitivity (${v.round()})',
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: DtxHorizontalBarControl(
                          label: 'HH Kick Vel Sens',
                          value: u.hhKickVelSens.clamp(1, 127).toDouble(),
                          min: 1,
                          max: 127,
                          defaultValue: 64,
                          height: 32,
                          valueText: '${u.hhKickVelSens}',
                          accentColor: accent,
                          onChanged: (v) => studio.mutateParam(
                            () => u.hhKickVelSens = v.round(),
                            addrHi: 0x00,
                            addrMid: 0x01,
                            addrLo: 0x05,
                            data: <int>[v.round().clamp(1, 127)],
                            description: 'HH Kick Vel Sens (${v.round()})',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
