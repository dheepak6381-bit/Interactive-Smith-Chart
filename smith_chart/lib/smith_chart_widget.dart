import 'package:complex/complex.dart';
import 'package:flutter/material.dart';
import 'package:smith_chart/smith_chart_painter.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'dart:math' as math;
import 'package:smith_chart/state/circuit_state.dart' show MatchingMode;

class SmithChartWidget extends StatefulWidget {
  final List<Complex> trajectory;
  final List<CircuitElement> elements;
  final bool isAdmittanceView;
  final double frequency;
  final bool isTowardsGenerator;
  final MatchingMode matchingMode;
  final double doubleStubSpacing;
  final void Function(double r, double x)? onUpdateLoad;
  final void Function(double deltaWavelengths)? onUpdateLineLength;
  final VoidCallback? onDragStart;
  final GlobalKey? chartKey;
  final List<Complex>? sweepTrace;
  final bool isColorblindMode;

  const SmithChartWidget({
    required this.trajectory,
    required this.elements,
    this.isAdmittanceView = false,
    this.frequency = 1e9,
    this.isTowardsGenerator = true,
    this.matchingMode = MatchingMode.none,
    this.doubleStubSpacing = 0.125,
    this.onUpdateLoad,
    this.onUpdateLineLength,
    this.onDragStart,
    this.chartKey,
    this.sweepTrace,
    this.isColorblindMode = false,
    super.key,
  });

  @override
  State<SmithChartWidget> createState() => _SmithChartWidgetState();
}

class _SmithChartWidgetState extends State<SmithChartWidget> with SingleTickerProviderStateMixin {
  final ValueNotifier<Offset?> _hoverPosNotifier = ValueNotifier<Offset?>(null);
  bool _panEnabled = true;
  bool _isDraggingLoad = false;
  bool _isDraggingRim = false;
  double _lastRimAngle = 0.0;
  final TransformationController _transformController = TransformationController();
  double _currentScale = 1.0;

  late AnimationController _animController;
  late Animation<double> _animation;
  List<Complex> _oldTrajectory = [];

  @override
  void initState() {
    super.initState();
    _oldTrajectory = List.from(widget.trajectory);
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _animation = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _animController.addListener(() {
      setState(() {});
    });
  }

  @override
  void didUpdateWidget(SmithChartWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isSameTrajectory(oldWidget.trajectory, widget.trajectory)) {
      _oldTrajectory = List.from(oldWidget.trajectory);
      _animController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _hoverPosNotifier.dispose();
    _transformController.dispose();
    _animController.dispose();
    super.dispose();
  }

  bool _isSameTrajectory(List<Complex> a, List<Complex> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].real != b[i].real || a[i].imaginary != b[i].imaginary) return false;
    }
    return true;
  }

  Complex _gammaToZ(Complex gamma) {
    if (gamma.real >= 0.9999 && gamma.imaginary.abs() < 1e-4) {
      return Complex(99999.0, 0); // Open proxy
    }
    return (Complex.one + gamma) / (Complex.one - gamma);
  }

  List<Complex> _getInterpolatedTrajectory() {
    if (!_animController.isAnimating || _oldTrajectory.isEmpty || widget.trajectory.isEmpty) {
      return widget.trajectory;
    }

    final t = _animation.value;
    final int maxLen = math.max(_oldTrajectory.length, widget.trajectory.length);
    List<Complex> result = [];

    for (int i = 0; i < maxLen; i++) {
      final oldZ = i < _oldTrajectory.length ? _oldTrajectory[i] : _oldTrajectory.last;
      final newZ = i < widget.trajectory.length ? widget.trajectory[i] : widget.trajectory.last;
      
      final oldG = _zToGamma(oldZ);
      final newG = _zToGamma(newZ);
      
      final interpG = Complex(
        oldG.real + (newG.real - oldG.real) * t,
        oldG.imaginary + (newG.imaginary - oldG.imaginary) * t,
      );
      
      result.add(_gammaToZ(interpG));
    }
    return result;
  }

  Complex _zToGamma(Complex z) {
    if (z.real.isInfinite || z.imaginary.isInfinite) {
      return const Complex(1, 0);
    }
    return (z - Complex.one) / (z + Complex.one);
  }

  void _handlePointerDown(PointerDownEvent event, double size) {
    if (widget.trajectory.isEmpty) return;
    
    final center = size / 2;
    final radius = size / 2 * 0.85;
    
    Complex loadZ = widget.trajectory.first;
    Complex loadGamma = _zToGamma(loadZ);
    
    double px = center + loadGamma.real * radius;
    double py = center - loadGamma.imaginary * radius;
    if (widget.isAdmittanceView) {
      px = center - loadGamma.real * radius;
      py = center + loadGamma.imaginary * radius;
    }
    
    Offset loadScreenPos = Offset(px, py);
    if ((event.localPosition - loadScreenPos).distance <= 22.0) {
      if (widget.onDragStart != null) widget.onDragStart!();
      setState(() {
        _isDraggingLoad = true;
        _panEnabled = false;
      });
      _hoverPosNotifier.value = event.localPosition;
    } else {
      double distFromCenter = (event.localPosition - Offset(center, center)).distance;
      if (distFromCenter >= radius * 0.85 && distFromCenter <= radius * 1.15) {
        if (widget.onDragStart != null) widget.onDragStart!();
        setState(() {
          _isDraggingRim = true;
          _panEnabled = false;
          _lastRimAngle = math.atan2(event.localPosition.dy - center, event.localPosition.dx - center);
        });
      }
    }
  }

  void _handlePointerMove(PointerMoveEvent event, double size) {
    if (_isDraggingLoad && widget.onUpdateLoad != null) {
      _hoverPosNotifier.value = event.localPosition;

      final center = size / 2;
      final radius = size / 2 * 0.85;

      double dx = (event.localPosition.dx - center) / radius;
      double dy = (center - event.localPosition.dy) / radius;

      if (widget.isAdmittanceView) {
        dx = -dx;
        dy = -dy;
      }

      // Constrain inside chart
      double mag = math.sqrt(dx * dx + dy * dy);
      if (mag > 0.999) {
        dx = dx / mag * 0.999;
        dy = dy / mag * 0.999;
      }

      Complex gamma = Complex(dx, dy);
      Complex z = (Complex.one + gamma) / (Complex.one - gamma);

      // Snap to Grid (optional simple snapping logic)
      double r = z.real;
      double x = z.imaginary;
      
      List<double> snapVals = [0.0, 0.2, 0.5, 1.0, 2.0, 5.0];
      for (double v in snapVals) {
        if ((r - v).abs() < 0.05) r = v;
        if ((x - v).abs() < 0.05) x = v;
        if ((x + v).abs() < 0.05) x = -v;
      }
      
      widget.onUpdateLoad!(r, x);
    } else if (_isDraggingRim && widget.onUpdateLineLength != null) {
      final center = size / 2;
      double currentAngle = math.atan2(event.localPosition.dy - center, event.localPosition.dx - center);
      
      double deltaAngle = currentAngle - _lastRimAngle;
      if (deltaAngle > math.pi) deltaAngle -= 2 * math.pi;
      if (deltaAngle < -math.pi) deltaAngle += 2 * math.pi;
      
      double deltaWavelengths = (deltaAngle / (2 * math.pi)) * 0.5;
      if (!widget.isTowardsGenerator) {
        deltaWavelengths = -deltaWavelengths;
      }
      
      widget.onUpdateLineLength!(deltaWavelengths);
      _lastRimAngle = currentAngle;
    }
  }

  void _handlePointerUp(PointerUpEvent event) {
    if (_isDraggingLoad) {
      setState(() {
        _isDraggingLoad = false;
        _panEnabled = true;
      });
    }
    if (_isDraggingRim) {
      setState(() {
        _isDraggingRim = false;
        _panEnabled = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        InteractiveViewer(
          transformationController: _transformController,
          panEnabled: _panEnabled,
          minScale: 0.6,
          maxScale: 5.0,
          boundaryMargin: const EdgeInsets.all(240),
          onInteractionUpdate: (_) {
            final scale = _transformController.value.getMaxScaleOnAxis();
            if ((scale - _currentScale).abs() > 0.04) {
              setState(() => _currentScale = scale);
            }
          },
          child: LayoutBuilder(
        builder: (context, constraints) {
          double size = constraints.maxWidth < constraints.maxHeight
              ? constraints.maxWidth
              : constraints.maxHeight;

          bool isMatched = false;
          Offset? matchedPoint;
          if (widget.trajectory.isNotEmpty) {
            final z = widget.trajectory.last;
            final zAbs = z.abs();
            final gamma = (zAbs < 1e-9)
                ? const Complex(-1, 0)
                : (z.real > 1e6 || z.real.isInfinite)
                    ? const Complex(1, 0)
                    : (z - Complex.one) / (z + Complex.one);

            final mag = gamma.abs();
            final vswr = mag >= 0.999 ? 999.0 : (1 + mag) / (1 - mag);

            if (vswr < 1.5) {
              isMatched = true;
              Complex pGamma = widget.isAdmittanceView ? gamma * const Complex(-1, 0) : gamma;
              final radius = size / 2 * 0.85;
              matchedPoint = Offset(
                size / 2 + pGamma.real * radius,
                size / 2 - pGamma.imaginary * radius,
              );
            }
          }

          return Center(
            child: MouseRegion(
              onHover: (event) {
                if (!_isDraggingLoad) {
                  _hoverPosNotifier.value = event.localPosition;
                }
              },
              onExit: (_) {
                if (!_isDraggingLoad) {
                  _hoverPosNotifier.value = null;
                }
              },
              child: Listener(
                onPointerDown: (e) => _handlePointerDown(e, size),
                onPointerMove: (e) => _handlePointerMove(e, size),
                onPointerUp: _handlePointerUp,
                onPointerCancel: (_) => _handlePointerUp(const PointerUpEvent()),
                child: RepaintBoundary(
                  key: widget.chartKey,
                  child: Stack(
                    children: [
                      Semantics(
                        label: "Smith Chart displaying RF circuit. Current normalized impedance: ${widget.trajectory.isNotEmpty ? '${widget.trajectory.last.real.toStringAsFixed(2)} + j${widget.trajectory.last.imaginary.toStringAsFixed(2)}' : 'Unknown'}.",
                        child: CustomPaint(
                    painter: SmithChartPainter(
                      trajectory: _getInterpolatedTrajectory(),
                      elements: widget.elements,
                      isAdmittanceView: widget.isAdmittanceView,
                      brightness: Theme.of(context).brightness,
                      frequency: widget.frequency,
                      isTowardsGenerator: widget.isTowardsGenerator,
                      matchingMode: widget.matchingMode,
                      doubleStubSpacing: widget.doubleStubSpacing,
                      sweepTrace: widget.sweepTrace,
                      isColorblindMode: widget.isColorblindMode,
                    ),
                    size: Size(size, size),
                  ),
                ),
                if (isMatched && matchedPoint != null)
                  Positioned(
                    left: matchedPoint.dx - 18,
                    top: matchedPoint.dy - 18,
                    child: IgnorePointer(
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.greenAccent.withValues(alpha: 0.25),
                          border: Border.all(
                            color: Colors.greenAccent.withValues(alpha: 0.8),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ValueListenableBuilder<Offset?>(
                  valueListenable: _hoverPosNotifier,
                  builder: (_, hoverPos, __) {
                    if (hoverPos == null) return const SizedBox.shrink();
                    return _buildTooltip(size, hoverPos);
                  },
                ),
              ],
            ),
            ),
          ),
        ),
      );
        },
      ),
    ),
        if ((_currentScale - 1.0).abs() > 0.08)
          Positioned(
            right: 8,
            top: 8,
            child: ActionChip(
              avatar: const Icon(Icons.zoom_out_map, size: 15),
              label: Text('${_currentScale.toStringAsFixed(1)}x Reset',
                  style: const TextStyle(fontSize: 11)),
              onPressed: () {
                _transformController.value = Matrix4.identity();
                setState(() => _currentScale = 1.0);
              },
            ),
          ),
      ],
    );
  }

  Widget _buildTooltip(double size, Offset hoverPos) {
    // Convert Offset to Complex Gamma
    final center = size / 2;
    final radius = size / 2 * 0.85; // Matches SmithChartPainter's radius factor

    double dx = (hoverPos.dx - center) / radius;
    double dy = (center - hoverPos.dy) / radius;

    if (widget.isAdmittanceView) {
      dx = -dx;
      dy = -dy;
    }

    if (math.sqrt(dx * dx + dy * dy) > 1.05) return const SizedBox.shrink();

    Complex gamma = Complex(dx, dy);
    // z = (1 + gamma) / (1 - gamma)
    Complex z = (Complex.one + gamma) / (Complex.one - gamma);

    return Positioned(
      left: hoverPos.dx + 10,
      top: hoverPos.dy + 10,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.black87,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: Colors.white24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.isAdmittanceView ? "ADMITTANCE (y)" : "IMPEDANCE (z)",
                style: const TextStyle(
                  color: Colors.cyan,
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                "${z.real.toStringAsFixed(2)} ${z.imaginary >= 0 ? '+' : '-'} j${z.imaginary.abs().toStringAsFixed(2)}",
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 4),
              Text(
                "GAMMA (\u0393)",
                style: const TextStyle(
                  color: Colors.pinkAccent,
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                "${gamma.abs().toStringAsFixed(3)} \u2220 ${(gamma.argument() * 180 / math.pi).toStringAsFixed(1)}\u00b0",
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
