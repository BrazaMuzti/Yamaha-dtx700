// Pro-audio hardware-inspired RotaryKnob & StudioFader controls with:
//   - Vertical & circular drag on RotaryKnob
//   - Mouse scroll wheel support
//   - Shift / Ctrl Fine-Tune precision mode (1 unit or 0.01 decimal step)
//   - Double-click (onDoubleTap) instant reset to default value
//   - Clickable numeric value badge opening a precision numeric input box

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Global Hold-to-Adjust delay (in milliseconds) shared by all rotary knobs
/// and faders across Linux, Android, and Windows so quick scrolling never
/// accidentally alters mixer or voice parameters.
///
/// Default: `250 ms` (0.25 s). Configurable `0 ms (Instan)` .. `1000 ms (1.0 s)`
/// in `Details -> Utility -> General -> Fader / Knob Hold Delay`.
class DtxControlHoldConfig {
  DtxControlHoldConfig._();

  static final ValueNotifier<int> holdDelayMs = ValueNotifier<int>(250);

  static Duration get delay =>
      Duration(milliseconds: holdDelayMs.value.clamp(0, 1000));
  static bool get isInstant => holdDelayMs.value <= 0;
}

class _HoldAdjustGestureLayer extends StatefulWidget {
  const _HoldAdjustGestureLayer({
    required this.builder,
    required this.onDoubleTap,
    required this.onHoldStart,
    required this.onHoldMoveUpdate,
    required this.onHoldEnd,
    this.onPointerSignal,
    this.onInstantTapDown,
    this.onInstantVerticalDragStart,
    this.onInstantVerticalDragUpdate,
    this.onInstantVerticalDragEnd,
    this.onInstantHorizontalDragStart,
    this.onInstantHorizontalDragUpdate,
    this.onInstantHorizontalDragEnd,
    this.onInstantPanStart,
    this.onInstantPanUpdate,
  });

  final Widget Function(BuildContext context, bool holdUnlocked, int delayMs)
  builder;
  final VoidCallback onDoubleTap;
  final ValueChanged<LongPressStartDetails> onHoldStart;
  final ValueChanged<LongPressMoveUpdateDetails> onHoldMoveUpdate;
  final VoidCallback onHoldEnd;
  final ValueChanged<PointerSignalEvent>? onPointerSignal;
  final ValueChanged<TapDownDetails>? onInstantTapDown;
  final ValueChanged<DragStartDetails>? onInstantVerticalDragStart;
  final ValueChanged<DragUpdateDetails>? onInstantVerticalDragUpdate;
  final ValueChanged<DragEndDetails>? onInstantVerticalDragEnd;
  final ValueChanged<DragStartDetails>? onInstantHorizontalDragStart;
  final ValueChanged<DragUpdateDetails>? onInstantHorizontalDragUpdate;
  final ValueChanged<DragEndDetails>? onInstantHorizontalDragEnd;
  final ValueChanged<DragStartDetails>? onInstantPanStart;
  final ValueChanged<DragUpdateDetails>? onInstantPanUpdate;

  @override
  State<_HoldAdjustGestureLayer> createState() =>
      _HoldAdjustGestureLayerState();
}

class _HoldAdjustGestureLayerState extends State<_HoldAdjustGestureLayer> {
  bool _holdUnlocked = false;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: DtxControlHoldConfig.holdDelayMs,
      builder: (context, rawDelayMs, _) {
        final delayMs = rawDelayMs.clamp(0, 1000);
        if (delayMs <= 0) {
          return Listener(
            onPointerSignal: widget.onPointerSignal,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: widget.onDoubleTap,
              onTapDown: widget.onInstantTapDown,
              onVerticalDragStart: widget.onInstantVerticalDragStart,
              onVerticalDragUpdate: widget.onInstantVerticalDragUpdate,
              onVerticalDragEnd: widget.onInstantVerticalDragEnd,
              onHorizontalDragStart: widget.onInstantHorizontalDragStart,
              onHorizontalDragUpdate: widget.onInstantHorizontalDragUpdate,
              onHorizontalDragEnd: widget.onInstantHorizontalDragEnd,
              onPanStart: widget.onInstantPanStart,
              onPanUpdate: widget.onInstantPanUpdate,
              child: widget.builder(context, false, 0),
            ),
          );
        }

        return Listener(
          onPointerSignal: widget.onPointerSignal,
          child: RawGestureDetector(
            key: ValueKey<int>(delayMs),
            behavior: HitTestBehavior.opaque,
            gestures: <Type, GestureRecognizerFactory>{
              DoubleTapGestureRecognizer: GestureRecognizerFactoryWithHandlers<
                DoubleTapGestureRecognizer
              >(() => DoubleTapGestureRecognizer(), (
                DoubleTapGestureRecognizer instance,
              ) {
                instance.onDoubleTap = widget.onDoubleTap;
              }),
              LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<
                LongPressGestureRecognizer
              >(
                () => LongPressGestureRecognizer(
                  duration: Duration(milliseconds: delayMs),
                ),
                (LongPressGestureRecognizer instance) {
                  instance.onLongPressStart = (details) {
                    if (mounted) {
                      setState(() => _holdUnlocked = true);
                    }
                    HapticFeedback.selectionClick();
                    widget.onHoldStart(details);
                  };
                  instance.onLongPressMoveUpdate = (details) {
                    if (_holdUnlocked) {
                      widget.onHoldMoveUpdate(details);
                    }
                  };
                  instance.onLongPressEnd = (_) {
                    if (mounted && _holdUnlocked) {
                      setState(() => _holdUnlocked = false);
                    }
                    widget.onHoldEnd();
                  };
                  instance.onLongPressCancel = () {
                    if (mounted && _holdUnlocked) {
                      setState(() => _holdUnlocked = false);
                    }
                    widget.onHoldEnd();
                  };
                },
              ),
            },
            child: widget.builder(context, _holdUnlocked, delayMs),
          ),
        );
      },
    );
  }
}

/// True when the user is holding either Shift or Ctrl for Fine-Tune precision.
bool isFineTuneModifierPressed() {
  final kb = HardwareKeyboard.instance;
  return kb.isShiftPressed || kb.isControlPressed;
}

/// Snap [value] to [step] and clamp within [[min], [max]].
double snapAndClamp(double value, double min, double max, double step) {
  final clamped = value.clamp(min, max);
  if (step <= 0) return clamped;
  final snapped = ((clamped - min) / step).round() * step + min;
  // Avoid floating point noise like -0.000000000001.
  final clean = double.parse(snapped.toStringAsFixed(4));
  return clean.clamp(min, max);
}

/// Open a compact precision number input dialog when tapping a parameter value.
Future<double?> showPrecisionValueDialog(
  BuildContext context, {
  required String label,
  required double currentValue,
  required double min,
  required double max,
  required int decimals,
}) {
  return showDialog<double>(
    context: context,
    builder:
        (ctx) => _PrecisionValueDialog(
          label: label,
          currentValue: currentValue,
          min: min,
          max: max,
          decimals: decimals,
        ),
  );
}

class _PrecisionValueDialog extends StatefulWidget {
  const _PrecisionValueDialog({
    required this.label,
    required this.currentValue,
    required this.min,
    required this.max,
    required this.decimals,
  });

  final String label;
  final double currentValue;
  final double min;
  final double max;
  final int decimals;

  @override
  State<_PrecisionValueDialog> createState() => _PrecisionValueDialogState();
}

class _PrecisionValueDialogState extends State<_PrecisionValueDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final initial =
        widget.decimals == 0
            ? widget.currentValue.round().toString()
            : widget.currentValue.toStringAsFixed(widget.decimals);
    _controller = TextEditingController(text: initial);
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: initial.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = double.tryParse(
      _controller.text.trim().replaceAll(',', '.'),
    );
    if (parsed != null) {
      Navigator.of(context).pop(parsed.clamp(widget.min, widget.max));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Set ${widget.label}'),
      content: SizedBox(
        width: 240,
        child: TextField(
          controller: _controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(
            signed: true,
            decimal: true,
          ),
          decoration: InputDecoration(
            labelText:
                'Value (${widget.decimals == 0 ? widget.min.round() : widget.min} .. '
                '${widget.decimals == 0 ? widget.max.round() : widget.max})',
            border: const OutlineInputBorder(),
            isDense: true,
          ),
          onSubmitted: (_) => _submit(),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Apply')),
      ],
    );
  }
}

/// Hardware-style rotary knob supporting vertical/circular drag, mouse scroll
/// wheel, Shift/Ctrl fine-tune, double-click reset to [defaultValue], and
/// tap-on-value precision numeric entry.
class RotaryKnob extends StatefulWidget {
  const RotaryKnob({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.onChanged,
    this.valueText,
    this.size = 54,
    this.decimals = 0,
    this.fineStep,
    this.coarseStep,
    this.accentColor,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final double defaultValue;
  final ValueChanged<double> onChanged;
  final String? valueText;
  final double size;
  final int decimals;
  final double? fineStep;
  final double? coarseStep;
  final Color? accentColor;

  @override
  State<RotaryKnob> createState() => _RotaryKnobState();
}

class _RotaryKnobState extends State<RotaryKnob> {
  double? _dragValue;
  Offset _lastHoldOffset = Offset.zero;

  double get _fineStep =>
      widget.fineStep ??
      (widget.decimals >= 2 ? 0.01 : (widget.decimals == 1 ? 0.1 : 1.0));

  double get _coarseStep =>
      widget.coarseStep ??
      (widget.decimals >= 2
          ? 0.25
          : (widget.decimals == 1
              ? 0.5
              : math.max(
                1.0,
                ((widget.max - widget.min) / 32).roundToDouble(),
              )));

  bool get _bipolar => widget.min < 0 && widget.max > 0;

  String get _displayValue {
    if (widget.valueText != null) return widget.valueText!;
    if (widget.decimals == 0) return '${widget.value.round()}';
    return widget.value.toStringAsFixed(widget.decimals);
  }

  void _applyDelta(double rawDeltaPixels) {
    final range = widget.max - widget.min;
    if (range <= 0) return;
    final fine = isFineTuneModifierPressed();
    final sensitivity = fine ? 1200.0 : 140.0;
    final step =
        fine ? _fineStep : (widget.decimals == 0 ? 1.0 : _fineStep * 5);
    final base = _dragValue ?? widget.value;
    final nextRaw = (base + (rawDeltaPixels / sensitivity) * range).clamp(
      widget.min,
      widget.max,
    );
    _dragValue = nextRaw;
    final snapped = snapAndClamp(nextRaw, widget.min, widget.max, step);
    if ((snapped - widget.value).abs() >= 1e-6) {
      widget.onChanged(snapped);
    }
  }

  /// Jump value directly when tapping anywhere on the knob's outer ring area.
  void _applyTapPosition(Offset localPos, double boxSize) {
    final center = Offset(boxSize / 2, boxSize / 2);
    final v = localPos - center;
    if (v.distance < boxSize * 0.18) {
      return; // Center tap leaves value unchanged for double-tap reset
    }
    // Start angle = 135° (3π/4), total sweep = 270° (3π/2) clockwise
    var angle = math.atan2(v.dy, v.dx);
    if (angle < 0) angle += 2 * math.pi;
    var rel = angle - (135.0 * math.pi / 180.0);
    if (rel < 0) rel += 2 * math.pi;
    const sweep = 270.0 * math.pi / 180.0;
    if (rel > sweep) {
      // In dead zone at bottom (45°..135°): snap to min or max
      rel = rel > sweep + (45.0 * math.pi / 180.0) ? 0.0 : sweep;
    }
    final norm = (rel / sweep).clamp(0.0, 1.0);
    final range = widget.max - widget.min;
    final next = snapAndClamp(
      widget.min + norm * range,
      widget.min,
      widget.max,
      _fineStep,
    );
    _dragValue = next;
    if ((next - widget.value).abs() >= 1e-6) {
      widget.onChanged(next);
    }
  }

  void _handleScroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final fine = isFineTuneModifierPressed();
    final step = fine ? _fineStep : _coarseStep;
    final dir = event.scrollDelta.dy < 0 ? 1.0 : -1.0;
    final next = snapAndClamp(
      widget.value + dir * step,
      widget.min,
      widget.max,
      step,
    );
    widget.onChanged(next);
  }

  Future<void> _openPrecisionInput() async {
    final entered = await showPrecisionValueDialog(
      context,
      label: widget.label,
      currentValue: widget.value,
      min: widget.min,
      max: widget.max,
      decimals: widget.decimals,
    );
    if (entered != null) {
      widget.onChanged(
        snapAndClamp(entered, widget.min, widget.max, _fineStep),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = widget.accentColor ?? scheme.primary;
    final norm = ((widget.value - widget.min) /
            math.max(1e-6, widget.max - widget.min))
        .clamp(0.0, 1.0);
    final zeroNorm =
        _bipolar
            ? ((0.0 - widget.min) / (widget.max - widget.min)).clamp(0.0, 1.0)
            : 0.0;

    return Tooltip(
      message:
          '${widget.label}: drag/scroll · Shift/Ctrl = Fine · Double-click = Reset · Tap value to type',
      waitDuration: const Duration(milliseconds: 600),
      child: SizedBox(
        width: math.max(widget.size + 36, 88),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            _HoldAdjustGestureLayer(
              onPointerSignal: _handleScroll,
              onDoubleTap:
                  () => widget.onChanged(
                    widget.defaultValue.clamp(widget.min, widget.max),
                  ),
              onInstantTapDown:
                  (d) => _applyTapPosition(d.localPosition, widget.size),
              onInstantVerticalDragStart: (_) => _dragValue = widget.value,
              onInstantVerticalDragUpdate: (details) {
                _applyDelta(-details.delta.dy);
              },
              onInstantVerticalDragEnd: (_) => _dragValue = null,
              onInstantHorizontalDragStart: (_) => _dragValue = widget.value,
              onInstantHorizontalDragUpdate: (details) {
                _applyDelta(details.delta.dx * 0.9);
              },
              onInstantHorizontalDragEnd: (_) => _dragValue = null,
              onHoldStart: (_) {
                _dragValue = widget.value;
                _lastHoldOffset = Offset.zero;
              },
              onHoldMoveUpdate: (details) {
                final delta = details.offsetFromOrigin - _lastHoldOffset;
                _lastHoldOffset = details.offsetFromOrigin;
                _applyDelta(-delta.dy + delta.dx * 0.9);
              },
              onHoldEnd: () {
                _dragValue = null;
                _lastHoldOffset = Offset.zero;
              },
              builder:
                  (context, holdUnlocked, _) => AnimatedContainer(
                    duration: const Duration(milliseconds: 100),
                    width: widget.size,
                    height: widget.size,
                    decoration:
                        holdUnlocked
                            ? BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: accent.withValues(alpha: 0.55),
                                  blurRadius: 10,
                                  spreadRadius: 1.5,
                                ),
                              ],
                            )
                            : null,
                    child: CustomPaint(
                      painter: _RotaryKnobPainter(
                        norm: norm,
                        zeroNorm: zeroNorm,
                        bipolar: _bipolar,
                        accentColor: accent,
                        bodyColor: scheme.surfaceContainerHighest,
                        trackColor: scheme.outlineVariant.withValues(
                          alpha: 0.45,
                        ),
                        pointerColor: scheme.onSurface,
                        holdUnlocked: holdUnlocked,
                      ),
                    ),
                  ),
            ),
            const SizedBox(height: 4),
            InkWell(
              onTap: _openPrecisionInput,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _displayValue,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RotaryKnobPainter extends CustomPainter {
  const _RotaryKnobPainter({
    required this.norm,
    required this.zeroNorm,
    required this.bipolar,
    required this.accentColor,
    required this.bodyColor,
    required this.trackColor,
    required this.pointerColor,
    this.holdUnlocked = false,
  });

  final double norm;
  final double zeroNorm;
  final bool bipolar;
  final Color accentColor;
  final Color bodyColor;
  final Color trackColor;
  final Color pointerColor;
  final bool holdUnlocked;

  static const double _startAngle = 135.0 * math.pi / 180.0;
  static const double _sweepTotal = 270.0 * math.pi / 180.0;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = (math.min(size.width, size.height) / 2) - 4;
    final knobRadius = outerRadius - 6;

    // Background arc track
    final trackPaint =
        Paint()
          ..color = trackColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round;

    final arcRect = Rect.fromCircle(center: center, radius: outerRadius);
    canvas.drawArc(arcRect, _startAngle, _sweepTotal, false, trackPaint);

    // Active value arc (bipolar from center or unipolar from start)
    final activePaint =
        Paint()
          ..color = accentColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.2
          ..strokeCap = StrokeCap.round;

    final currentAngle = _startAngle + norm * _sweepTotal;
    if (bipolar) {
      final zeroAngle = _startAngle + zeroNorm * _sweepTotal;
      canvas.drawArc(
        arcRect,
        zeroAngle,
        currentAngle - zeroAngle,
        false,
        activePaint,
      );
    } else if (norm > 0.005) {
      canvas.drawArc(
        arcRect,
        _startAngle,
        norm * _sweepTotal,
        false,
        activePaint,
      );
    }

    // Metallic knob cap
    final bodyPaint =
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.3, -0.35),
            colors: <Color>[
              bodyColor.withValues(alpha: 1.0),
              Colors.black.withValues(alpha: 0.65),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: knobRadius));
    canvas.drawCircle(center, knobRadius, bodyPaint);

    final rimPaint =
        Paint()
          ..color =
              holdUnlocked ? accentColor : accentColor.withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = holdUnlocked ? 2.4 : 1.2;
    canvas.drawCircle(center, knobRadius, rimPaint);

    if (holdUnlocked) {
      final unlockRing =
          Paint()
            ..color = accentColor.withValues(alpha: 0.75)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6;
      canvas.drawCircle(center, outerRadius + 2.5, unlockRing);
    }

    // Indicator pointer needle
    final innerPt = Offset(
      center.dx + math.cos(currentAngle) * (knobRadius * 0.25),
      center.dy + math.sin(currentAngle) * (knobRadius * 0.25),
    );
    final outerPt = Offset(
      center.dx + math.cos(currentAngle) * (knobRadius * 0.85),
      center.dy + math.sin(currentAngle) * (knobRadius * 0.85),
    );
    final needlePaint =
        Paint()
          ..color = pointerColor
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round;
    canvas.drawLine(innerPt, outerPt, needlePaint);
  }

  @override
  bool shouldRepaint(covariant _RotaryKnobPainter oldDelegate) =>
      oldDelegate.norm != norm ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.bipolar != bipolar ||
      oldDelegate.holdUnlocked != holdUnlocked;
}

/// Studio Fader (mixer-style level control) supporting:
///   - Double-click (onDoubleTap) reset to [defaultValue]
///   - Shift / Ctrl Fine-Tune drag & mouse scroll wheel
///   - Tap-on-value precision numeric input
class StudioFader extends StatefulWidget {
  const StudioFader({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.onChanged,
    this.valueText,
    this.decimals = 0,
    this.fineStep,
    this.icon,
    this.vertical = false,
    this.height = 140,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final double defaultValue;
  final ValueChanged<double> onChanged;
  final String? valueText;
  final int decimals;
  final double? fineStep;
  final IconData? icon;
  final bool vertical;
  final double height;

  @override
  State<StudioFader> createState() => _StudioFaderState();
}

class _StudioFaderState extends State<StudioFader> {
  double? _fineAnchorValue;
  Offset _lastHoldOffset = Offset.zero;

  double get _fineStep =>
      widget.fineStep ??
      (widget.decimals >= 2 ? 0.01 : (widget.decimals == 1 ? 0.1 : 1.0));

  String get _displayValue {
    if (widget.valueText != null) return widget.valueText!;
    if (widget.decimals == 0) return '${widget.value.round()}';
    return widget.value.toStringAsFixed(widget.decimals);
  }

  void _handleScroll(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final fine = isFineTuneModifierPressed();
    final step =
        fine
            ? _fineStep
            : (widget.decimals == 0
                ? math.max(
                  1.0,
                  ((widget.max - widget.min) / 25).roundToDouble(),
                )
                : _fineStep * 10);
    final dir = event.scrollDelta.dy < 0 ? 1.0 : -1.0;
    widget.onChanged(
      snapAndClamp(widget.value + dir * step, widget.min, widget.max, step),
    );
  }

  Future<void> _openPrecisionInput() async {
    final entered = await showPrecisionValueDialog(
      context,
      label: widget.label,
      currentValue: widget.value,
      min: widget.min,
      max: widget.max,
      decimals: widget.decimals,
    );
    if (entered != null) {
      widget.onChanged(
        snapAndClamp(entered, widget.min, widget.max, _fineStep),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (widget.vertical) {
      return SizedBox(
        width: 72,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            _HoldAdjustGestureLayer(
              onPointerSignal: _handleScroll,
              onDoubleTap:
                  () => widget.onChanged(
                    widget.defaultValue.clamp(widget.min, widget.max),
                  ),
              onHoldStart: (d) {
                _fineAnchorValue = widget.value;
                _lastHoldOffset = Offset.zero;
              },
              onHoldMoveUpdate: (d) {
                final range = widget.max - widget.min;
                if (range <= 0) return;
                if (isFineTuneModifierPressed()) {
                  final delta = d.offsetFromOrigin - _lastHoldOffset;
                  _lastHoldOffset = d.offsetFromOrigin;
                  final next = (widget.value +
                          ((-delta.dy) / (widget.height * 5.0)) * range)
                      .clamp(widget.min, widget.max);
                  widget.onChanged(
                    snapAndClamp(next, widget.min, widget.max, _fineStep),
                  );
                } else {
                  final ratio = (1.0 - (d.localPosition.dy / widget.height))
                      .clamp(0.0, 1.0);
                  widget.onChanged(
                    snapAndClamp(
                      widget.min + ratio * range,
                      widget.min,
                      widget.max,
                      _fineStep,
                    ),
                  );
                }
              },
              onHoldEnd: () {
                _fineAnchorValue = null;
                _lastHoldOffset = Offset.zero;
              },
              builder:
                  (context, holdUnlocked, delayMs) => AnimatedContainer(
                    duration: const Duration(milliseconds: 100),
                    height: widget.height,
                    decoration:
                        holdUnlocked
                            ? BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: scheme.primary,
                                width: 1.8,
                              ),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: scheme.primary.withValues(alpha: 0.4),
                                  blurRadius: 8,
                                ),
                              ],
                            )
                            : null,
                    child: IgnorePointer(
                      ignoring: delayMs > 0,
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: Slider(
                          value: widget.value.clamp(widget.min, widget.max),
                          min: widget.min,
                          max: widget.max,
                          onChangeStart: (v) => _fineAnchorValue = v,
                          onChanged: _onSliderMoved,
                          onChangeEnd: (_) => _fineAnchorValue = null,
                        ),
                      ),
                    ),
                  ),
            ),
            InkWell(
              onTap: _openPrecisionInput,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _displayValue,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            if (widget.icon != null) ...<Widget>[
              Icon(widget.icon, size: 15, color: scheme.primary),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            InkWell(
              onTap: _openPrecisionInput,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _displayValue,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              ),
            ),
          ],
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final barW =
                constraints.maxWidth > 0 ? constraints.maxWidth : 220.0;
            return _HoldAdjustGestureLayer(
              onPointerSignal: _handleScroll,
              onDoubleTap:
                  () => widget.onChanged(
                    widget.defaultValue.clamp(widget.min, widget.max),
                  ),
              onHoldStart: (_) {
                _fineAnchorValue = widget.value;
                _lastHoldOffset = Offset.zero;
              },
              onHoldMoveUpdate: (d) {
                final range = widget.max - widget.min;
                if (range <= 0) return;
                if (isFineTuneModifierPressed()) {
                  final delta = d.offsetFromOrigin - _lastHoldOffset;
                  _lastHoldOffset = d.offsetFromOrigin;
                  final next = (widget.value +
                          (delta.dx / (barW * 5.0)) * range)
                      .clamp(widget.min, widget.max);
                  widget.onChanged(
                    snapAndClamp(next, widget.min, widget.max, _fineStep),
                  );
                } else {
                  final ratio = (d.localPosition.dx / barW).clamp(0.0, 1.0);
                  widget.onChanged(
                    snapAndClamp(
                      widget.min + ratio * range,
                      widget.min,
                      widget.max,
                      _fineStep,
                    ),
                  );
                }
              },
              onHoldEnd: () {
                _fineAnchorValue = null;
                _lastHoldOffset = Offset.zero;
              },
              builder:
                  (context, holdUnlocked, delayMs) => AnimatedContainer(
                    duration: const Duration(milliseconds: 100),
                    decoration:
                        holdUnlocked
                            ? BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: scheme.primary,
                                width: 1.8,
                              ),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: scheme.primary.withValues(alpha: 0.38),
                                  blurRadius: 8,
                                ),
                              ],
                            )
                            : null,
                    child: IgnorePointer(
                      ignoring: delayMs > 0,
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 7,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 14,
                          ),
                        ),
                        child: Slider(
                          value: widget.value.clamp(widget.min, widget.max),
                          min: widget.min,
                          max: widget.max,
                          onChangeStart: (v) => _fineAnchorValue = v,
                          onChanged: _onSliderMoved,
                          onChangeEnd: (_) => _fineAnchorValue = null,
                        ),
                      ),
                    ),
                  ),
            );
          },
        ),
      ],
    );
  }

  void _onSliderMoved(double raw) {
    if (isFineTuneModifierPressed()) {
      final anchor = _fineAnchorValue ?? widget.value;
      final scaled = anchor + (raw - anchor) * 0.12;
      widget.onChanged(snapAndClamp(scaled, widget.min, widget.max, _fineStep));
      return;
    }
    _fineAnchorValue = raw;
    widget.onChanged(snapAndClamp(raw, widget.min, widget.max, _fineStep));
  }
}

// ---------------------------------------------------------------------------
// YAMAHA DTX TOUCH VERTICAL BLOCK FADER
// ---------------------------------------------------------------------------

/// Tall vertical block fader styled after Yamaha DTX Touch (used for Muffling,
/// Transient Attack/Release, Comp Threshold/Ratio/Attack/Release, Mixer Volume).
/// Supports drag, Shift/Ctrl fine-tune, scroll wheel, double-tap reset, and
/// tap-on-value numeric precision input.
class DtxBlockFader extends StatefulWidget {
  const DtxBlockFader({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.onChanged,
    this.valueText,
    this.height = 132,
    this.width = 48,
    this.decimals = 0,
    this.accentColor,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final double defaultValue;
  final ValueChanged<double> onChanged;
  final String? valueText;
  final double height;
  final double width;
  final int decimals;
  final Color? accentColor;

  @override
  State<DtxBlockFader> createState() => _DtxBlockFaderState();
}

class _DtxBlockFaderState extends State<DtxBlockFader> {
  double? _dragBase;
  Offset _lastHoldOffset = Offset.zero;

  double get _fineStep =>
      widget.decimals >= 2 ? 0.01 : (widget.decimals == 1 ? 0.1 : 1.0);

  String get _displayValue =>
      widget.valueText ??
      (widget.decimals == 0
          ? '${widget.value.round()}'
          : widget.value.toStringAsFixed(widget.decimals));

  void _updateFromLocalY(double localY) {
    final range = widget.max - widget.min;
    if (range <= 0) return;
    final ratio = (1.0 - (localY / widget.height)).clamp(0.0, 1.0);
    final next = widget.min + ratio * range;
    _dragBase = next;
    widget.onChanged(snapAndClamp(next, widget.min, widget.max, _fineStep));
  }

  void _updateFromDelta(Offset delta) {
    final range = widget.max - widget.min;
    if (range <= 0) return;
    final fine = isFineTuneModifierPressed();
    final denom = fine ? widget.height * 6.0 : widget.height;
    final base = _dragBase ?? widget.value;
    final combined = -delta.dy + delta.dx * 0.5;
    final next = (base + (combined / denom) * range).clamp(
      widget.min,
      widget.max,
    );
    _dragBase = next;
    widget.onChanged(snapAndClamp(next, widget.min, widget.max, _fineStep));
  }

  Future<void> _openPrecisionInput() async {
    final entered = await showPrecisionValueDialog(
      context,
      label: widget.label,
      currentValue: widget.value,
      min: widget.min,
      max: widget.max,
      decimals: widget.decimals,
    );
    if (entered != null) {
      widget.onChanged(
        snapAndClamp(entered, widget.min, widget.max, _fineStep),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = widget.accentColor ?? scheme.primary;
    final range = (widget.max - widget.min).abs();
    final frac =
        range > 0 ? ((widget.value - widget.min) / range).clamp(0.0, 1.0) : 0.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          widget.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 5),
        _HoldAdjustGestureLayer(
          onPointerSignal: (ev) {
            if (ev is PointerScrollEvent) {
              final step =
                  isFineTuneModifierPressed()
                      ? _fineStep
                      : math.max(_fineStep, range / 25.0);
              final dir = ev.scrollDelta.dy < 0 ? 1.0 : -1.0;
              widget.onChanged(
                snapAndClamp(
                  widget.value + dir * step,
                  widget.min,
                  widget.max,
                  _fineStep,
                ),
              );
            }
          },
          onDoubleTap:
              () => widget.onChanged(
                widget.defaultValue.clamp(widget.min, widget.max),
              ),
          onInstantTapDown: (d) => _updateFromLocalY(d.localPosition.dy),
          onInstantVerticalDragStart: (d) {
            if (isFineTuneModifierPressed()) {
              _dragBase = widget.value;
            } else {
              _updateFromLocalY(d.localPosition.dy);
            }
          },
          onInstantVerticalDragUpdate: (d) {
            if (isFineTuneModifierPressed()) {
              _updateFromDelta(d.delta);
            } else {
              _updateFromLocalY(d.localPosition.dy);
            }
          },
          onInstantVerticalDragEnd: (_) => _dragBase = null,
          onHoldStart: (d) {
            _dragBase = widget.value;
            _lastHoldOffset = Offset.zero;
          },
          onHoldMoveUpdate: (d) {
            final delta = d.offsetFromOrigin - _lastHoldOffset;
            _lastHoldOffset = d.offsetFromOrigin;
            if (isFineTuneModifierPressed()) {
              _updateFromDelta(delta);
            } else {
              _updateFromLocalY(d.localPosition.dy);
            }
          },
          onHoldEnd: () {
            _dragBase = null;
            _lastHoldOffset = Offset.zero;
          },
          builder:
              (context, holdUnlocked, _) => AnimatedContainer(
                duration: const Duration(milliseconds: 100),
                width: widget.width,
                height: widget.height,
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1C21),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color:
                        holdUnlocked
                            ? accent
                            : scheme.outlineVariant.withValues(alpha: 0.7),
                    width: holdUnlocked ? 2.0 : 1.0,
                  ),
                  boxShadow:
                      holdUnlocked
                          ? <BoxShadow>[
                            BoxShadow(
                              color: accent.withValues(alpha: 0.48),
                              blurRadius: 8,
                              spreadRadius: 1,
                            ),
                          ]
                          : null,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: <Widget>[
                      // Background tick marks
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _BlockFaderTicksPainter(
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                      ),
                      // Active filled bar
                      FractionallySizedBox(
                        heightFactor: frac,
                        widthFactor: 1.0,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                accent,
                                accent.withValues(alpha: 0.35),
                              ],
                            ),
                          ),
                        ),
                      ),
                      // Bright top cap indicator
                      Positioned(
                        bottom: (frac * widget.height - 3).clamp(
                          0.0,
                          widget.height - 4,
                        ),
                        left: 3,
                        right: 3,
                        child: Container(
                          height: 3.5,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ),
        const SizedBox(height: 5),
        InkWell(
          onTap: _openPrecisionInput,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              _displayValue,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BlockFaderTicksPainter extends CustomPainter {
  const _BlockFaderTicksPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p =
        Paint()
          ..color = color
          ..strokeWidth = 1;
    for (var i = 1; i < 8; i++) {
      final y = size.height * (i / 8);
      canvas.drawLine(Offset(5, y), Offset(size.width - 5, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant _BlockFaderTicksPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// YAMAHA DTX TOUCH HORIZONTAL FILLED BAR CONTROL
// ---------------------------------------------------------------------------

/// Sleek horizontal filled parameter bar used in DTX Touch Trigger Detail,
/// Mixer `Kit Volume`, and Advance Settings pages.
class DtxHorizontalBarControl extends StatefulWidget {
  const DtxHorizontalBarControl({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.defaultValue,
    required this.onChanged,
    this.valueText,
    this.decimals = 0,
    this.accentColor,
    this.height = 36,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final double defaultValue;
  final ValueChanged<double> onChanged;
  final String? valueText;
  final int decimals;
  final Color? accentColor;
  final double height;

  @override
  State<DtxHorizontalBarControl> createState() =>
      _DtxHorizontalBarControlState();
}

class _DtxHorizontalBarControlState extends State<DtxHorizontalBarControl> {
  Offset _lastHoldOffset = Offset.zero;

  double get _fineStep =>
      widget.decimals >= 2 ? 0.01 : (widget.decimals == 1 ? 0.1 : 1.0);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = widget.accentColor ?? scheme.primary;
    final range = (widget.max - widget.min).abs();
    final frac =
        range > 0 ? ((widget.value - widget.min) / range).clamp(0.0, 1.0) : 0.0;
    final display =
        widget.valueText ??
        (widget.decimals == 0
            ? '${widget.value.round()}'
            : widget.value.toStringAsFixed(widget.decimals));

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final barW = constraints.maxWidth > 0 ? constraints.maxWidth : 240.0;
          return _HoldAdjustGestureLayer(
            onPointerSignal: (ev) {
              if (ev is PointerScrollEvent) {
                final step =
                    isFineTuneModifierPressed()
                        ? _fineStep
                        : math.max(_fineStep, range / 40.0);
                final dir = ev.scrollDelta.dy < 0 ? 1.0 : -1.0;
                widget.onChanged(
                  snapAndClamp(
                    widget.value + dir * step,
                    widget.min,
                    widget.max,
                    _fineStep,
                  ),
                );
              }
            },
            onDoubleTap:
                () => widget.onChanged(
                  widget.defaultValue.clamp(widget.min, widget.max),
                ),
            onInstantTapDown: (d) {
              final ratio = (d.localPosition.dx / barW).clamp(0.0, 1.0);
              widget.onChanged(
                snapAndClamp(
                  widget.min + ratio * range,
                  widget.min,
                  widget.max,
                  _fineStep,
                ),
              );
            },
            onInstantPanStart: (d) {
              if (!isFineTuneModifierPressed()) {
                final ratio = (d.localPosition.dx / barW).clamp(0.0, 1.0);
                widget.onChanged(
                  snapAndClamp(
                    widget.min + ratio * range,
                    widget.min,
                    widget.max,
                    _fineStep,
                  ),
                );
              }
            },
            onInstantPanUpdate: (d) {
              final fine = isFineTuneModifierPressed();
              final next =
                  fine
                      ? widget.value +
                          ((d.delta.dx - d.delta.dy * 0.5) / (barW * 5.0)) *
                              range
                      : widget.min +
                          (d.localPosition.dx / barW).clamp(0.0, 1.0) * range;
              widget.onChanged(
                snapAndClamp(next, widget.min, widget.max, _fineStep),
              );
            },
            onHoldStart: (_) => _lastHoldOffset = Offset.zero,
            onHoldMoveUpdate: (d) {
              final delta = d.offsetFromOrigin - _lastHoldOffset;
              _lastHoldOffset = d.offsetFromOrigin;
              final fine = isFineTuneModifierPressed();
              final next =
                  fine
                      ? widget.value +
                          ((delta.dx - delta.dy * 0.5) / (barW * 5.0)) * range
                      : widget.min +
                          (d.localPosition.dx / barW).clamp(0.0, 1.0) * range;
              widget.onChanged(
                snapAndClamp(next, widget.min, widget.max, _fineStep),
              );
            },
            onHoldEnd: () => _lastHoldOffset = Offset.zero,
            builder:
                (context, holdUnlocked, _) => AnimatedContainer(
                  duration: const Duration(milliseconds: 100),
                  height: widget.height,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A1C21),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color:
                          holdUnlocked
                              ? accent
                              : scheme.outlineVariant.withValues(alpha: 0.6),
                      width: holdUnlocked ? 2.0 : 1.0,
                    ),
                    boxShadow:
                        holdUnlocked
                            ? <BoxShadow>[
                              BoxShadow(
                                color: accent.withValues(alpha: 0.42),
                                blurRadius: 8,
                              ),
                            ]
                            : null,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Stack(
                      children: <Widget>[
                        FractionallySizedBox(
                          widthFactor: frac,
                          heightFactor: 1.0,
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: <Color>[
                                  accent.withValues(alpha: 0.25),
                                  accent.withValues(alpha: 0.55),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: (frac * barW - 2).clamp(
                            0.0,
                            math.max(0.0, barW - 3),
                          ),
                          top: 2,
                          bottom: 2,
                          child: Container(width: 2.5, color: accent),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  widget.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () async {
                                  final entered =
                                      await showPrecisionValueDialog(
                                        context,
                                        label: widget.label,
                                        currentValue: widget.value,
                                        min: widget.min,
                                        max: widget.max,
                                        decimals: widget.decimals,
                                      );
                                  if (entered != null) {
                                    widget.onChanged(
                                      snapAndClamp(
                                        entered,
                                        widget.min,
                                        widget.max,
                                        _fineStep,
                                      ),
                                    );
                                  }
                                },
                                borderRadius: BorderRadius.circular(6),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.38),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    display,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: accent,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          );
        },
      ),
    );
  }
}
