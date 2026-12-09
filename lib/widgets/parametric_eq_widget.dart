// Authentic Yamaha DTX Touch 5-Band Parametric EQ Graph & Table
// Supports both `Master EQ` and `Phones EQ`:
//   - Vertical Gain axis: 12.0, 9.0, 6.0, 3.0, 0.0, -3.0, -6.0, -9.0, -12.0 dB
//   - Logarithmic Horizontal Freq axis: 20, 50, 100, 500, 1K, 5K, 10K, 20K Hz
//   - 5 Color-Coded Draggable Band Control Points:
//       Low (#FFB300 Yellow), Low-Mid (#9CE800 Lime), Mid (#00E5FF Cyan),
//       High-Mid (#B388FF Purple), High (#FF5C8D Pink)
//   - Official DTX700 Master EQ Presets (1 Flat .. 5 Low Cut)
//   - 5-Column Table (Low, Low-Mid, Mid, High-Mid, High) with rows:
//       Freq | Gain | Q | Shape (Graphic Shelving vs Peaking toggle for Low & High)

import 'dart:math' as math;

import 'package:dtx700_app/core/dtx700_data_list.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../core/app_i18n.dart';
import '../core/ui_layout_mode.dart';
import '../models/dtx700_state.dart';
import '../theme/dtx_touch_theme.dart';
import 'rotary_controls.dart';

const double _kMinEqFreq = 20.0;
const double _kMaxEqFreq = 20000.0;

/// Eager pan recognizer for the 5-Band EQ graph: wins vertical & diagonal drags
/// immediately after 3 px of movement so dragging an EQ node up/down (Gain)
/// never scrolls the outer `ListView`, while preserving taps & double-taps.
class _EagerEqPanGestureRecognizer extends PanGestureRecognizer {
  Offset? _downPos;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _downPos = event.position;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent && _downPos != null) {
      if ((event.position - _downPos!).distance > 3.0) {
        resolve(GestureDisposition.accepted);
      }
    }
    super.handleEvent(event);
  }
}

double _freqToNormX(double freq) {
  final clamped = freq.clamp(_kMinEqFreq, _kMaxEqFreq);
  final lo = math.log(_kMinEqFreq);
  final hi = math.log(_kMaxEqFreq);
  return ((math.log(clamped) - lo) / (hi - lo)).clamp(0.0, 1.0);
}

double _normXToFreq(double normX) {
  final x = normX.clamp(0.0, 1.0);
  final lo = math.log(_kMinEqFreq);
  final hi = math.log(_kMaxEqFreq);
  return math.exp(lo + x * (hi - lo)).clamp(_kMinEqFreq, _kMaxEqFreq);
}

/// Evaluate composite dB gain of all 5 parametric/shelving bands at [freqHz].
double evaluateParametricEqDb(List<EqBandParams> bands, double freqHz) {
  var total = 0.0;
  final logF = math.log(freqHz.clamp(10.0, 30000.0));
  for (var i = 0; i < bands.length; i++) {
    final b = bands[i];
    if (b.gain.abs() < 0.001) continue;
    final logFc = math.log(b.freq.clamp(20.0, 20000.0));
    final diffOct = (logF - logFc) / math.ln2;

    if (b.isShelf && i == 0) {
      final slope = 2.0 + (b.q * 1.2);
      final weight = 1.0 / (1.0 + math.exp(slope * diffOct));
      total += b.gain * weight;
    } else if (b.isShelf && i == bands.length - 1) {
      final slope = 2.0 + (b.q * 1.2);
      final weight = 1.0 / (1.0 + math.exp(-slope * diffOct));
      total += b.gain * weight;
    } else {
      final bw = (1.6 / b.q.clamp(0.1, 12.0)).clamp(0.18, 4.0);
      final exponent = -math.pow(diffOct / bw, 2) * 1.386;
      total += b.gain * math.exp(exponent);
    }
  }
  return total.clamp(-14.0, 14.0);
}

class ParametricEq5BandWidget extends StatefulWidget {
  const ParametricEq5BandWidget({
    super.key,
    required this.studio,
    this.isPhonesEq = false,
    this.forceTouchHoldMode,
  });

  final Dtx700StudioController studio;
  final bool isPhonesEq;

  /// Overrides automatic Android detection for touch Hold-to-Drag on the 5 EQ
  /// nodes. Defaults to `!kIsWeb && Platform.isAndroid` (Desktop keeps direct
  /// click/drag).
  final bool? forceTouchHoldMode;

  @override
  State<ParametricEq5BandWidget> createState() =>
      _ParametricEq5BandWidgetState();
}

class _ParametricEq5BandWidgetState extends State<ParametricEq5BandWidget> {
  int _selectedBand = 2; // Mid default
  int? _draggingBand;
  int? _hoveredBand;
  int? _doubleTapBand;
  bool _holdUnlocked = false;

  bool _useTouchHoldMode(BuildContext context) =>
      widget.forceTouchHoldMode ?? UiLayoutConfig.useTouchHoldEq(context);

  static const List<Color> _bandColors = <Color>[
    DtxTouchColors.eqLow,      // Low (Yellow)
    DtxTouchColors.eqLowMid,   // Low-Mid (Lime)
    DtxTouchColors.eqMid,      // Mid (Cyan)
    DtxTouchColors.eqHighMid,  // High-Mid (Purple)
    DtxTouchColors.eqHigh,     // High (Pink)
  ];

  static const double _padLeft = 44;
  static const double _padRight = 14;
  static const double _padTop = 14;
  static const double _padBottom = 26;

  List<EqBandParams> get _bands => widget.isPhonesEq
      ? widget.studio.phonesEqBands
      : widget.studio.masterEqBands;

  void _updateBand(
    int idx, {
    double? freq,
    double? gain,
    double? q,
    bool throttle = false,
  }) {
    if (widget.isPhonesEq) {
      widget.studio.updatePhonesEqBand(
        idx,
        freq: freq,
        gain: gain,
        q: q,
        throttle: throttle,
      );
    } else {
      widget.studio.updateMasterEqBand(
        idx,
        freq: freq,
        gain: gain,
        q: q,
        throttle: throttle,
      );
    }
  }

  void _flushBand(int? idx) {
    if (widget.isPhonesEq) {
      widget.studio.flushPhonesEqBand(idx);
    } else {
      widget.studio.flushMasterEqBand(idx);
    }
  }

  void _toggleShape(int idx) {
    if (widget.isPhonesEq) {
      widget.studio.togglePhonesEqShape(idx);
    } else {
      widget.studio.toggleMasterEqShape(idx);
    }
  }

  void _resetAll() {
    if (widget.isPhonesEq) {
      widget.studio.resetPhonesEq();
    } else {
      widget.studio.resetMasterEq();
    }
  }

  int? _findBandAt(Offset localPos, Size size, {double maxRadius = 36.0}) {
    final plotW = (size.width - _padLeft - _padRight).clamp(1.0, 10000.0);
    final plotH = (size.height - _padTop - _padBottom).clamp(1.0, 10000.0);
    final bands = _bands;
    int? bestIdx;
    var bestDist = maxRadius;
    for (var i = 0; i < bands.length; i++) {
      final nx = _padLeft + _freqToNormX(bands[i].freq) * plotW;
      final ny = _padTop + ((12.0 - bands[i].gain) / 24.0) * plotH;
      final d = (Offset(nx, ny) - localPos).distance;
      if (d <= bestDist) {
        bestDist = d;
        bestIdx = i;
      }
    }
    return bestIdx;
  }

  void _handleGraphScroll(PointerSignalEvent event, Size size) {
    if (event is! PointerScrollEvent) return;
    final hit = _findBandAt(event.localPosition, size, maxRadius: 38.0);
    if (hit == null) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (resolved) {
      if (resolved is! PointerScrollEvent || !mounted) return;
      final step = isFineTuneModifierPressed() ? 0.1 : 0.3;
      final dir = resolved.scrollDelta.dy < 0 ? 1.0 : -1.0;
      final curQ = _bands[hit].q;
      final nextQ =
          (((curQ + dir * step).clamp(0.1, 12.0)) * 10.0).round() / 10.0;
      setState(() {
        _selectedBand = hit;
        _hoveredBand = hit;
      });
      _updateBand(hit, q: nextQ);
    });
  }

  int _closestBandTo(Offset localPos, Size size) {
    final plotW = (size.width - _padLeft - _padRight).clamp(1.0, 10000.0);
    final plotH = (size.height - _padTop - _padBottom).clamp(1.0, 10000.0);
    final bands = _bands;
    var bestIdx = _selectedBand;
    var bestDist = double.infinity;
    for (var i = 0; i < bands.length; i++) {
      final nx = _padLeft + _freqToNormX(bands[i].freq) * plotW;
      final ny = _padTop + ((12.0 - bands[i].gain) / 24.0) * plotH;
      final d = (Offset(nx, ny) - localPos).distance;
      if (d < bestDist) {
        bestDist = d;
        bestIdx = i;
      }
    }
    return bestIdx;
  }

  void _handleGraphHoldStart(Offset localPos, Size size) {
    final hit = _findBandAt(localPos, size, maxRadius: 56.0) ??
        _closestBandTo(localPos, size);
    HapticFeedback.selectionClick();
    setState(() {
      _selectedBand = hit;
      _draggingBand = hit;
      _holdUnlocked = true;
    });
  }

  void _handleGraphHoldEnd() {
    final idx = _draggingBand ?? _selectedBand;
    _flushBand(idx);
    if (mounted) {
      setState(() {
        _draggingBand = null;
        _holdUnlocked = false;
      });
    }
  }

  void _handleGraphPointer(
    Offset localPos,
    Size size, {
    required bool isStart,
    bool selectOnlyIfOnNode = false,
    bool throttle = false,
  }) {
    final plotW = (size.width - _padLeft - _padRight).clamp(1.0, 10000.0);
    final plotH = (size.height - _padTop - _padBottom).clamp(1.0, 10000.0);

    final bands = _bands;
    if (isStart) {
      var bestIdx = _selectedBand;
      var bestDist = double.infinity;
      for (var i = 0; i < bands.length; i++) {
        final nx = _padLeft + _freqToNormX(bands[i].freq) * plotW;
        final ny = _padTop + ((12.0 - bands[i].gain) / 24.0) * plotH;
        final d = (Offset(nx, ny) - localPos).distance;
        if (d < bestDist) {
          bestDist = d;
          bestIdx = i;
        }
      }
      setState(() {
        _selectedBand = bestIdx;
        _draggingBand = bestIdx;
      });
      // When simply clicking directly on a node (e.g. preparing to double-click
      // to reset to 0.0 dB), select the node cleanly without jittering its freq!
      if (selectOnlyIfOnNode && bestDist <= 24.0) {
        return;
      }
    }

    final targetIdx = _draggingBand ?? _selectedBand;
    final normX = ((localPos.dx - _padLeft) / plotW).clamp(0.0, 1.0);
    final normY = ((localPos.dy - _padTop) / plotH).clamp(0.0, 1.0);
    final freq = _normXToFreq(normX);
    final gain = (12.0 - normY * 24.0).clamp(-12.0, 12.0);
    _updateBand(targetIdx, freq: freq, gain: gain, throttle: throttle);
  }

  Future<void> _editCellNumeric(
    int bandIdx,
    String paramName,
    double current,
    double min,
    double max,
    int decimals,
    ValueChanged<double> onApply,
  ) async {
    final band = _bands[bandIdx];
    final entered = await showPrecisionValueDialog(
      context,
      label: '${band.label} · $paramName',
      currentValue: current,
      min: min,
      max: max,
      decimals: decimals,
    );
    if (entered != null) {
      onApply(entered);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.studio,
      builder: (context, _) {
        final studio = widget.studio;
        final bands = _bands;
        final activeBand = bands[_selectedBand.clamp(0, bands.length - 1)];
        final scheme = Theme.of(context).colorScheme;
        final activeColor = _bandColors[_selectedBand % _bandColors.length];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Top bar: Official Master EQ Preset (1 Flat .. 5 Low Cut) + Reset
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                if (!widget.isPhonesEq) ...<Widget>[
                  FilterChip(
                    key: const Key('master_eq_switch_chip'),
                    visualDensity: VisualDensity.compact,
                    selected: studio.masterEqEnabled,
                    selectedColor: DtxTouchColors.accentMixer.withValues(alpha: 0.28),
                    avatar: Icon(
                      Icons.power_settings_new_rounded,
                      size: 15,
                      color: studio.masterEqEnabled
                          ? DtxTouchColors.accentMixer
                          : DtxTouchColors.textSecondary,
                    ),
                    label: Text(
                      studio.masterEqEnabled ? 'EQ ON' : 'EQ OFF',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: studio.masterEqEnabled
                            ? DtxTouchColors.accentMixer
                            : DtxTouchColors.textSecondary,
                      ),
                    ),
                    onSelected: (next) => studio.setMasterEqEnabled(next),
                  ),
                  SizedBox(
                    width: 225,
                    child: DropdownButtonFormField<int>(
                      value: studio.masterEqPresetNumber,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Master EQ Preset (Data List)',
                        isDense: true,
                      ),
                      items: <DropdownMenuItem<int>>[
                        for (final preset in kDtxMasterEqList)
                          DropdownMenuItem<int>(
                            value: preset.number,
                            child: Text(
                              preset.formatted,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) studio.applyMasterEqPreset(v);
                      },
                    ),
                  ),
                ],
                OutlinedButton.icon(
                  onPressed: _resetAll,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.restart_alt, size: 16),
                  label: const Text('Flat (0.0 dB)'),
                ),
                Text(
                  _useTouchHoldMode(context)
                      ? AppI18n.t(
                          studio.utility.language,
                          id: 'Ketuk & Tahan titik untuk geser Freq/Gain · Ketuk 2x titik untuk 0.0 dB',
                          en: 'Tap & Hold node to drag Freq/Gain · Double-tap node for 0.0 dB',
                        )
                      : AppI18n.t(
                          studio.utility.language,
                          id: 'Drag titik untuk Freq/Gain · Scroll mouse di titik untuk Q · Klik 2x titik untuk 0.0 dB',
                          en: 'Drag node for Freq/Gain · Scroll wheel on node for Q · Double-click node for 0.0 dB',
                        ),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: DtxTouchColors.textSecondary,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Interactive 5-Band Parametric EQ Graph
            ValueListenableBuilder<UiLayoutMode>(
              valueListenable: UiLayoutConfig.mode,
              builder: (context, _, __) => ValueListenableBuilder<int>(
              valueListenable: DtxControlHoldConfig.holdDelayMs,
              builder: (context, holdDelayMs, _) {
                final useHoldToDrag =
                    _useTouchHoldMode(context) && holdDelayMs > 0;
                return Container(
                  height: 225,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFF16181D),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _holdUnlocked
                          ? activeColor
                          : DtxTouchColors.border.withValues(alpha: 0.7),
                      width: _holdUnlocked ? 1.8 : 1.0,
                    ),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final size =
                          Size(constraints.maxWidth, constraints.maxHeight);
                      final painterWidget = Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          CustomPaint(
                            painter: _ParametricEqPainter(
                              bands: bands,
                              selectedBand: _selectedBand,
                              hoveredBand: _hoveredBand,
                              holdUnlockedBand:
                                  _holdUnlocked ? _draggingBand : null,
                              bandColors: _bandColors,
                              curveColor: scheme.primary,
                            ),
                          ),
                          if (useHoldToDrag)
                            Positioned(
                              top: 6,
                              right: 8,
                              child: IgnorePointer(
                                child: Container(
                                  key: const Key('eq_hold_status_badge'),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (_holdUnlocked
                                            ? activeColor
                                            : DtxTouchColors.surfaceElevated)
                                        .withValues(
                                      alpha: _holdUnlocked ? 0.28 : 0.85,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: _holdUnlocked
                                          ? activeColor
                                          : DtxTouchColors.border,
                                    ),
                                  ),
                                  child: Text(
                                    _holdUnlocked
                                        ? AppI18n.t(
                                            studio.utility.language,
                                            id: 'GESER AKTIF',
                                            en: 'DRAG ACTIVE',
                                          )
                                        : AppI18n.t(
                                            studio.utility.language,
                                            id: 'Tahan ${holdDelayMs}ms',
                                            en: 'Hold ${holdDelayMs}ms',
                                          ),
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: _holdUnlocked
                                          ? activeColor
                                          : DtxTouchColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );

                      final Widget interactiveGraph = useHoldToDrag
                          ? RawGestureDetector(
                              key: ValueKey<String>(
                                'eq_android_hold_$holdDelayMs',
                              ),
                              behavior: HitTestBehavior.opaque,
                              gestures: <Type, GestureRecognizerFactory>{
                                LongPressGestureRecognizer:
                                    GestureRecognizerFactoryWithHandlers<
                                        LongPressGestureRecognizer>(
                                  () => LongPressGestureRecognizer(
                                    duration:
                                        Duration(milliseconds: holdDelayMs),
                                  ),
                                  (LongPressGestureRecognizer instance) {
                                    instance.onLongPressStart = (d) =>
                                        _handleGraphHoldStart(
                                          d.localPosition,
                                          size,
                                        );
                                    instance.onLongPressMoveUpdate = (d) {
                                      if (!_holdUnlocked) return;
                                      _handleGraphPointer(
                                        d.localPosition,
                                        size,
                                        isStart: false,
                                        throttle: true,
                                      );
                                    };
                                    instance.onLongPressEnd =
                                        (_) => _handleGraphHoldEnd();
                                    instance.onLongPressCancel =
                                        _handleGraphHoldEnd;
                                  },
                                ),
                              },
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapDown: (d) {
                                  final hit = _findBandAt(
                                    d.localPosition,
                                    size,
                                    maxRadius: 38.0,
                                  );
                                  if (hit != null && hit != _selectedBand) {
                                    setState(() => _selectedBand = hit);
                                  }
                                },
                                onDoubleTapDown: (d) {
                                  _doubleTapBand = _findBandAt(
                                    d.localPosition,
                                    size,
                                    maxRadius: 42.0,
                                  );
                                },
                                onDoubleTap: () {
                                  final idx = _doubleTapBand ?? _selectedBand;
                                  _doubleTapBand = null;
                                  setState(() => _selectedBand = idx);
                                  _updateBand(idx, gain: 0.0);
                                },
                                child: painterWidget,
                              ),
                            )
                          : RawGestureDetector(
                              behavior: HitTestBehavior.opaque,
                              gestures: <Type, GestureRecognizerFactory>{
                                _EagerEqPanGestureRecognizer:
                                    GestureRecognizerFactoryWithHandlers<
                                        _EagerEqPanGestureRecognizer>(
                                  () => _EagerEqPanGestureRecognizer(),
                                  (_EagerEqPanGestureRecognizer instance) {
                                    instance.onStart = (d) =>
                                        _handleGraphPointer(
                                          d.localPosition,
                                          size,
                                          isStart: true,
                                          throttle: true,
                                        );
                                    instance.onUpdate = (d) =>
                                        _handleGraphPointer(
                                          d.localPosition,
                                          size,
                                          isStart: false,
                                          throttle: true,
                                        );
                                    instance.onEnd = (_) {
                                      final idx =
                                          _draggingBand ?? _selectedBand;
                                      _flushBand(idx);
                                      setState(() => _draggingBand = null);
                                    };
                                    instance.onCancel = () {
                                      final idx = _draggingBand;
                                      if (idx != null) _flushBand(idx);
                                      setState(() => _draggingBand = null);
                                    };
                                  },
                                ),
                              },
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapDown: (d) => _handleGraphPointer(
                                  d.localPosition,
                                  size,
                                  isStart: true,
                                  selectOnlyIfOnNode: true,
                                ),
                                onDoubleTapDown: (d) {
                                  _doubleTapBand = _findBandAt(
                                    d.localPosition,
                                    size,
                                    maxRadius: 38.0,
                                  );
                                },
                                onDoubleTap: () {
                                  final idx = _doubleTapBand ?? _selectedBand;
                                  _doubleTapBand = null;
                                  setState(() => _selectedBand = idx);
                                  _updateBand(idx, gain: 0.0);
                                },
                                child: painterWidget,
                              ),
                            );

                      return MouseRegion(
                        cursor: _hoveredBand != null
                            ? SystemMouseCursors.grab
                            : SystemMouseCursors.precise,
                        onHover: (ev) {
                          final h = _findBandAt(
                            ev.localPosition,
                            size,
                            maxRadius: 32.0,
                          );
                          if (h != _hoveredBand) {
                            setState(() => _hoveredBand = h);
                          }
                        },
                        onExit: (_) {
                          if (_hoveredBand != null) {
                            setState(() => _hoveredBand = null);
                          }
                        },
                        child: Listener(
                          key: const Key('parametric_eq_graph'),
                          onPointerSignal: (ev) =>
                              _handleGraphScroll(ev, size),
                          child: interactiveGraph,
                        ),
                      );
                    },
                  ),
                );
              },
            ),
            ),
            const SizedBox(height: 12),

            // Active Band Color-Coded Rotary Knobs
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: DtxTouchColors.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: activeColor.withValues(alpha: 0.65),
                ),
              ),
              child: Wrap(
                spacing: 14,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: <ButtonSegment<int>>[
                      for (var i = 0; i < bands.length; i++)
                        ButtonSegment<int>(
                          value: i,
                          label: Text(
                            bands[i].label,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                    ],
                    selected: <int>{_selectedBand},
                    onSelectionChanged: (s) =>
                        setState(() => _selectedBand = s.first),
                  ),
                  RotaryKnob(
                    label: '${activeBand.label} Gain',
                    value: activeBand.gain,
                    min: -12,
                    max: 12,
                    defaultValue: 0,
                    decimals: 1,
                    valueText: activeBand.gainLabel,
                    size: 52,
                    accentColor: activeColor,
                    onChanged: (v) => _updateBand(_selectedBand, gain: v),
                  ),
                  RotaryKnob(
                    label: '${activeBand.label} Freq',
                    value: activeBand.freq,
                    min: activeBand.minFreq,
                    max: activeBand.maxFreq,
                    defaultValue: const <double>[80, 320, 1000, 3200, 10000]
                        [_selectedBand],
                    valueText: activeBand.freqLabel,
                    size: 52,
                    accentColor: activeColor,
                    onChanged: (v) => _updateBand(_selectedBand, freq: v),
                  ),
                  RotaryKnob(
                    label: '${activeBand.label} Q',
                    value: activeBand.q,
                    min: 0.1,
                    max: 12.0,
                    defaultValue: activeBand.isShelf ? 0.7 : 1.2,
                    decimals: 1,
                    fineStep: 0.1,
                    coarseStep: 0.5,
                    valueText: activeBand.q.toStringAsFixed(1),
                    size: 52,
                    accentColor: activeColor,
                    onChanged: (v) => _updateBand(_selectedBand, q: v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 5-Column EQ Table (Low, Low-Mid, Mid, High-Mid, High) x (Freq, Gain, Q, Shape)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 540),
                child: Table(
                  border: TableBorder.all(
                    color: DtxTouchColors.border.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  columnWidths: const <int, TableColumnWidth>{
                    0: FixedColumnWidth(68),
                    1: FlexColumnWidth(),
                    2: FlexColumnWidth(),
                    3: FlexColumnWidth(),
                    4: FlexColumnWidth(),
                    5: FlexColumnWidth(),
                  },
                  children: <TableRow>[
                    TableRow(
                      decoration: const BoxDecoration(
                        color: DtxTouchColors.surfaceElevated,
                      ),
                      children: <Widget>[
                        const _EqTableHeaderCell('Band'),
                        for (var i = 0; i < bands.length; i++)
                          InkWell(
                            onTap: () => setState(() => _selectedBand = i),
                            child: _EqTableHeaderCell(
                              bands[i].label,
                              accentColor: _bandColors[i],
                              selected: _selectedBand == i,
                            ),
                          ),
                      ],
                    ),
                    // Row 1: Gain (-12dB .. +12dB — matching DTX700 module screen order!)
                    TableRow(
                      children: <Widget>[
                        const _EqTableRowLabel('Gain'),
                        for (var i = 0; i < bands.length; i++)
                          _EqTableValueCell(
                            valueText: bands[i].gainLabel,
                            selected: _selectedBand == i,
                            accentColor: _bandColors[i],
                            highlightGain: bands[i].gain.abs() >= 0.1,
                            onTap: () {
                              setState(() => _selectedBand = i);
                              _editCellNumeric(
                                i,
                                'Gain (dB)',
                                bands[i].gain,
                                -12,
                                12,
                                1,
                                (v) => _updateBand(i, gain: v),
                              );
                            },
                          ),
                      ],
                    ),
                    // Row 2: Freq (20Hz .. 20kHz)
                    TableRow(
                      children: <Widget>[
                        const _EqTableRowLabel('Freq'),
                        for (var i = 0; i < bands.length; i++)
                          _EqTableValueCell(
                            valueText: bands[i].freqLabel,
                            selected: _selectedBand == i,
                            onTap: () {
                              setState(() => _selectedBand = i);
                              _editCellNumeric(
                                i,
                                'Freq (Hz)',
                                bands[i].freq,
                                bands[i].minFreq,
                                bands[i].maxFreq,
                                0,
                                (v) => _updateBand(i, freq: v),
                              );
                            },
                          ),
                      ],
                    ),
                    // Row 3: Q (0.1 .. 12.0)
                    TableRow(
                      children: <Widget>[
                        const _EqTableRowLabel('Q'),
                        for (var i = 0; i < bands.length; i++)
                          _EqTableValueCell(
                            valueText: bands[i].q.toStringAsFixed(1),
                            selected: _selectedBand == i,
                            onTap: () {
                              setState(() => _selectedBand = i);
                              _editCellNumeric(
                                i,
                                'Q',
                                bands[i].q,
                                0.1,
                                12.0,
                                1,
                                (v) => _updateBand(i, q: v),
                              );
                            },
                          ),
                      ],
                    ),
                    // Row: Shape (Graphic Shelving vs Peaking toggle for Low & High)
                    TableRow(
                      children: <Widget>[
                        const _EqTableRowLabel('Shape'),
                        for (var i = 0; i < bands.length; i++)
                          (i == 0 || i == 4)
                              ? _EqShapeCell(
                                  isLow: i == 0,
                                  isShelf: bands[i].isShelf,
                                  color: _bandColors[i],
                                  onTap: () {
                                    setState(() => _selectedBand = i);
                                    _toggleShape(i);
                                  },
                                )
                              : const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 8),
                                  child: Text(
                                    'Peaking',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: DtxTouchColors.textSecondary,
                                    ),
                                  ),
                                ),
                      ],
                    ),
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

class _EqShapeCell extends StatelessWidget {
  const _EqShapeCell({
    required this.isLow,
    required this.isShelf,
    required this.color,
    required this.onTap,
  });

  final bool isLow;
  final bool isShelf;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 24,
              height: 16,
              child: CustomPaint(
                painter: _EqShapeIconPainter(
                  isLow: isLow,
                  isShelf: isShelf,
                  color: color,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              isShelf ? 'Shelf' : 'Peak',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EqShapeIconPainter extends CustomPainter {
  const _EqShapeIconPainter({
    required this.isLow,
    required this.isShelf,
    required this.color,
  });

  final bool isLow;
  final bool isShelf;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    if (!isShelf) {
      // Peaking bell shape
      path.moveTo(1, size.height * 0.78);
      path.quadraticBezierTo(
        size.width * 0.25,
        size.height * 0.78,
        size.width * 0.5,
        size.height * 0.18,
      );
      path.quadraticBezierTo(
        size.width * 0.75,
        size.height * 0.78,
        size.width - 1,
        size.height * 0.78,
      );
    } else if (isLow) {
      // Low shelving shape
      path.moveTo(1, size.height * 0.22);
      path.lineTo(size.width * 0.42, size.height * 0.22);
      path.lineTo(size.width * 0.65, size.height * 0.78);
      path.lineTo(size.width - 1, size.height * 0.78);
    } else {
      // High shelving shape
      path.moveTo(1, size.height * 0.78);
      path.lineTo(size.width * 0.35, size.height * 0.78);
      path.lineTo(size.width * 0.58, size.height * 0.22);
      path.lineTo(size.width - 1, size.height * 0.22);
    }
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _EqShapeIconPainter oldDelegate) =>
      oldDelegate.isShelf != isShelf ||
      oldDelegate.isLow != isLow ||
      oldDelegate.color != color;
}

class _EqTableHeaderCell extends StatelessWidget {
  const _EqTableHeaderCell(
    this.text, {
    this.accentColor,
    this.selected = false,
  });

  final String text;
  final Color? accentColor;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
      color: selected && accentColor != null
          ? accentColor!.withValues(alpha: 0.22)
          : null,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (accentColor != null) ...<Widget>[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accentColor,
              ),
            ),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EqTableRowLabel extends StatelessWidget {
  const _EqTableRowLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: DtxTouchColors.textSecondary,
            ),
      ),
    );
  }
}

class _EqTableValueCell extends StatelessWidget {
  const _EqTableValueCell({
    required this.valueText,
    required this.selected,
    required this.onTap,
    this.accentColor,
    this.highlightGain = false,
  });

  final String valueText;
  final bool selected;
  final VoidCallback onTap;
  final Color? accentColor;
  final bool highlightGain;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        color: selected
            ? scheme.primary.withValues(alpha: 0.12)
            : null,
        alignment: Alignment.center,
        child: Text(
          valueText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: highlightGain && accentColor != null
                    ? accentColor
                    : DtxTouchColors.textPrimary,
              ),
        ),
      ),
    );
  }
}

class _ParametricEqPainter extends CustomPainter {
  const _ParametricEqPainter({
    required this.bands,
    required this.selectedBand,
    this.hoveredBand,
    this.holdUnlockedBand,
    required this.bandColors,
    required this.curveColor,
  });

  final List<EqBandParams> bands;
  final int selectedBand;
  final int? hoveredBand;
  final int? holdUnlockedBand;
  final List<Color> bandColors;
  final Color curveColor;

  static const double _padLeft = 44;
  static const double _padRight = 14;
  static const double _padTop = 14;
  static const double _padBottom = 26;

  static const List<double> _gainTicks = <double>[
    12.0, 9.0, 6.0, 3.0, 0.0, -3.0, -6.0, -9.0, -12.0,
  ];
  static const List<(double, String)> _freqTicks = <(double, String)>[
    (20, '20'),
    (50, '50'),
    (100, '100'),
    (500, '500'),
    (1000, '1K'),
    (5000, '5K'),
    (10000, '10K'),
    (20000, '20K'),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = size.width - _padLeft - _padRight;
    final plotH = size.height - _padTop - _padBottom;
    if (plotW <= 10 || plotH <= 10) return;

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.09)
      ..strokeWidth = 1;
    final zeroPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..strokeWidth = 1.2;

    final textStyle = TextStyle(
      color: Colors.white.withValues(alpha: 0.62),
      fontSize: 8.8,
      fontWeight: FontWeight.w500,
    );

    // Horizontal Gain gridlines (12.0 .. -12.0)
    for (final db in _gainTicks) {
      final y = _padTop + ((12.0 - db) / 24.0) * plotH;
      canvas.drawLine(
        Offset(_padLeft, y),
        Offset(_padLeft + plotW, y),
        db == 0.0 ? zeroPaint : gridPaint,
      );
      final label = db.toStringAsFixed(1);
      final tp = TextPainter(
        text: TextSpan(text: label, style: textStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(_padLeft - tp.width - 5, y - tp.height / 2));
    }

    // Logarithmic Vertical Frequency gridlines (20 .. 20K)
    for (final (freq, label) in _freqTicks) {
      final x = _padLeft + _freqToNormX(freq) * plotW;
      canvas.drawLine(
        Offset(x, _padTop),
        Offset(x, _padTop + plotH),
        gridPaint,
      );
      final tp = TextPainter(
        text: TextSpan(text: label, style: textStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final tx = (x - tp.width / 2).clamp(2.0, size.width - tp.width - 2.0);
      tp.paint(canvas, Offset(tx, _padTop + plotH + 6));
    }

    // Composite 5-Band EQ response curve
    final curvePath = Path();
    final fillPath = Path();
    final zeroY = _padTop + 0.5 * plotH;
    const samples = 140;

    for (var s = 0; s <= samples; s++) {
      final t = s / samples;
      final freq = _normXToFreq(t);
      final db = evaluateParametricEqDb(bands, freq).clamp(-12.0, 12.0);
      final x = _padLeft + t * plotW;
      final y = _padTop + ((12.0 - db) / 24.0) * plotH;
      if (s == 0) {
        curvePath.moveTo(x, y);
        fillPath.moveTo(x, zeroY);
        fillPath.lineTo(x, y);
      } else {
        curvePath.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }
    fillPath
      ..lineTo(_padLeft + plotW, zeroY)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..color = curveColor.withValues(alpha: 0.2)
        ..style = PaintingStyle.fill,
    );

    canvas.drawPath(
      curvePath,
      Paint()
        ..color = curveColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // 5 Color-Coded Band Nodes
    for (var i = 0; i < bands.length; i++) {
      final b = bands[i];
      final x = _padLeft + _freqToNormX(b.freq) * plotW;
      final y = _padTop + ((12.0 - b.gain) / 24.0) * plotH;
      final col = bandColors[i % bandColors.length];
      final isSel = i == selectedBand;
      final isHov = i == hoveredBand;
      final isHoldActive = i == holdUnlockedBand;

      if (isHoldActive) {
        canvas.drawCircle(
          Offset(x, y),
          20,
          Paint()..color = col.withValues(alpha: 0.24),
        );
        canvas.drawCircle(
          Offset(x, y),
          20,
          Paint()
            ..color = col
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0,
        );
      } else if (isSel || isHov) {
        canvas.drawCircle(
          Offset(x, y),
          isHov ? 15 : 12,
          Paint()..color = col.withValues(alpha: isHov ? 0.36 : 0.28),
        );
      }
      canvas.drawCircle(
        Offset(x, y),
        (isSel || isHov || isHoldActive) ? 7.2 : 5.5,
        Paint()..color = col,
      );
      canvas.drawCircle(
        Offset(x, y),
        (isSel || isHov || isHoldActive) ? 7.2 : 5.5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = (isSel || isHov || isHoldActive) ? 1.8 : 1.0,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ParametricEqPainter oldDelegate) => true;
}
