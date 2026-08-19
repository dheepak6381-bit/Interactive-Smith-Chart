import 'package:flutter/material.dart';
import 'dart:math' as math;

class WaveVisualizer extends StatefulWidget {
  final double frequency;
  final double loadRho;
  final double loadTheta; // radians
  final double lengthMeters;

  const WaveVisualizer({
    required this.frequency,
    required this.loadRho,
    required this.loadTheta,
    required this.lengthMeters,
    super.key,
  });

  @override
  State<WaveVisualizer> createState() => _WaveVisualizerState();
}

class _WaveVisualizerState extends State<WaveVisualizer>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return CustomPaint(
          painter: WavePainter(
            frequency: widget.frequency,
            rho: widget.loadRho,
            theta: widget.loadTheta,
            length: widget.lengthMeters,
            time: _controller.value,
            isDark: Theme.of(context).brightness == Brightness.dark,
          ),
          size: Size.infinite,
        );
      },
    );
  }
}

class WavePainter extends CustomPainter {
  final double frequency;
  final double rho;
  final double theta;
  final double length;
  final double time;
  final bool isDark;

  WavePainter({
    required this.frequency,
    required this.rho,
    required this.theta,
    required this.length,
    required this.time,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paintLine = Paint()
      ..color = isDark ? Colors.white24 : Colors.black12
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    final paintWave = Paint()
      ..color = const Color(0xFF00FF88)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final paintEnvelope = Paint()
      ..color = Colors.red.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;

    // Draw baseline
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      paintLine,
    );

    // λ = c/f
    const c = 3e8;
    final lambda = c / frequency;
    final beta = 2 * math.pi / lambda;

    final steps = size.width.toInt();
    final path = Path();
    final envUpper = Path();
    final envLower = Path();

    // Instantaneous wave: V(z, t) = Re( V(z) e^(jωt) )
    // We use a normalized time for visual speed
    double visualTime = time * 2 * math.pi;

    double maxVolt = 0;
    double minVolt = double.infinity;
    Offset maxPos = Offset.zero;
    Offset minPos = Offset.zero;

    for (int i = 0; i <= steps; i++) {
      double t = i / steps;
      double distFromLoad = (1 - t) * length;

      double phase = theta - 2 * beta * distFromLoad;
      double magnitude = math.sqrt(1 + rho * rho + 2 * rho * math.cos(phase));

      if (magnitude > maxVolt) {
        maxVolt = magnitude;
        maxPos = Offset(
          t * size.width,
          size.height / 2 - magnitude * (size.height / 4),
        );
      }
      if (magnitude < minVolt) {
        minVolt = magnitude;
        minPos = Offset(
          t * size.width,
          size.height / 2 - magnitude * (size.height / 4),
        );
      }

      double inst =
          math.cos(visualTime + beta * distFromLoad) +
          rho * math.cos(visualTime + theta - beta * distFromLoad);

      double x = t * size.width;
      double yBase = size.height / 2;
      double amplitude = size.height / 4;

      double yInst = yBase - inst * amplitude;
      double yEnvU = yBase - magnitude * amplitude;
      double yEnvL = yBase + magnitude * amplitude;

      if (i == 0) {
        path.moveTo(x, yInst);
        envUpper.moveTo(x, yEnvU);
        envLower.moveTo(x, yEnvL);
      } else {
        path.lineTo(x, yInst);
        envUpper.lineTo(x, yEnvU);
        envLower.lineTo(x, yEnvL);
      }
    }

    canvas.drawPath(envUpper, paintEnvelope);
    canvas.drawPath(envLower, paintEnvelope);
    canvas.drawPath(path, paintWave);

    // Markers for Max/Min
    final markerPaint = Paint()..style = PaintingStyle.fill;

    markerPaint.color = Colors.orange;
    canvas.drawCircle(maxPos, 4, markerPaint);
    _drawText(canvas, "Vmax", maxPos + const Offset(-15, -15), Colors.orange);

    markerPaint.color = Colors.cyan;
    canvas.drawCircle(minPos, 4, markerPaint);
    _drawText(canvas, "Vmin", minPos + const Offset(-15, 10), Colors.cyan);

    // λ Label
    _drawText(
      canvas,
      "λ = ${lambda.toStringAsFixed(3)}m",
      Offset(size.width / 2 - 20, size.height - 20),
      isDark ? Colors.white70 : Colors.black54,
    );

    // Labels
    _drawText(
      canvas,
      "GENERATOR",
      const Offset(10, 10),
      isDark ? Colors.white : Colors.black,
    );
    _drawText(
      canvas,
      "LOAD",
      Offset(size.width - 45, 10),
      isDark ? Colors.white : Colors.black,
    );
  }

  void _drawText(Canvas canvas, String text, Offset position, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
          backgroundColor: isDark ? Colors.black45 : Colors.white70,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, position);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
