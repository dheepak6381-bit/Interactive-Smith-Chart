import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math' as math;

class TuningKnob extends StatefulWidget {
  final double value;
  final double min;
  final double max;
  final Function(double) onChanged;
  final VoidCallback? onDragStart;
  final String label;

  const TuningKnob({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.onDragStart,
    this.label = 'TUNE',
    super.key,
  });

  @override
  State<TuningKnob> createState() => _TuningKnobState();
}

class _TuningKnobState extends State<TuningKnob> {
  double _angle = 0.0;
  Offset _knobCenter = Offset.zero;
  double _lastDragAngle = 0.0;

  @override
  void initState() {
    super.initState();
    // Map initial value to angle (-150 to +150 degrees usually)
    _angle = _valueToAngle(widget.value);
  }

  double _valueToAngle(double v) {
    // Linear map: min -> -pi*0.8, max -> +pi*0.8
    double t = (v - widget.min) / (widget.max - widget.min);
    return -2.5 + (t * 5.0); // Range approx -2.5 to +2.5 radians
  }

  double _angleToValue(double a) {
    // Clamp angle
    double clamped = a.clamp(-2.5, 2.5);
    double t = (clamped + 2.5) / 5.0;
    return widget.min + t * (widget.max - widget.min);
  }

  @override
  void didUpdateWidget(covariant TuningKnob oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _angle = _valueToAngle(widget.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanStart: (details) {
        RenderBox box = context.findRenderObject() as RenderBox;
        _knobCenter = box.localToGlobal(box.size.center(Offset.zero));
        _lastDragAngle = math.atan2(
          details.globalPosition.dy - _knobCenter.dy,
          details.globalPosition.dx - _knobCenter.dx,
        );
        if (widget.onDragStart != null) {
          widget.onDragStart!();
        }
      },
      onPanUpdate: (details) {
        double currentAngle = math.atan2(
          details.globalPosition.dy - _knobCenter.dy,
          details.globalPosition.dx - _knobCenter.dx,
        );
        double deltaAngle = currentAngle - _lastDragAngle;
        
        if (deltaAngle > math.pi) deltaAngle -= 2 * math.pi;
        if (deltaAngle < -math.pi) deltaAngle += 2 * math.pi;

        if (deltaAngle.abs() > 0.02) {
          HapticFeedback.selectionClick();
        }

        setState(() {
          _angle += deltaAngle;
          _angle = _angle.clamp(-2.5, 2.5);
          widget.onChanged(_angleToValue(_angle));
          _lastDragAngle = currentAngle;
        });
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Colors.grey[800]!, Colors.black],
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.cyan.withValues(alpha: 0.3),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ],
              border: Border.all(color: Colors.grey[700]!, width: 2),
            ),
            child: Transform.rotate(
              angle: _angle,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Marker
                  Positioned(
                    top: 10,
                    child: Container(
                      width: 6,
                      height: 15,
                      color: const Color(0xFF00F0FF), // Neon Cyan
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        boxShadow: const [
                          BoxShadow(color: Color(0xFF00F0FF), blurRadius: 5),
                        ],
                      ),
                    ),
                  ),
                  // Texture lines
                  /* ... decorative lines ... */
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            widget.label,
            style: const TextStyle(
              fontSize: 10,
              letterSpacing: 1.5,
              color: Colors.grey,
            ),
          ),
          Text(
            widget.value.toStringAsFixed(2),
            style: const TextStyle(
              color: Color(0xFF00F0FF),
              fontFamily: 'monospace',
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
