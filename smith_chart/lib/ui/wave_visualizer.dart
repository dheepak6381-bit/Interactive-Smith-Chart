import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';

class WaveVisualizer extends StatefulWidget {
  final double frequency;
  final double loadRho;
  final double loadTheta; // radians
  final double lengthMeters;
  final double velocityFactor;

  const WaveVisualizer({
    required this.frequency,
    required this.loadRho,
    required this.loadTheta,
    required this.lengthMeters,
    this.velocityFactor = 1.0,
    super.key,
  });

  @override
  State<WaveVisualizer> createState() => _WaveVisualizerState();
}

class _WaveVisualizerState extends State<WaveVisualizer>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  bool _isPlaying = true;
  bool _showIncident = true;
  bool _showReflected = true;
  bool _showEnvelope = true;
  double _speedFactor = 1.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _togglePlay() {
    setState(() {
      _isPlaying = !_isPlaying;
      if (_isPlaying) {
        _controller.repeat();
      } else {
        _controller.stop();
      }
    });
  }

  void _reset() {
    setState(() {
      _controller.reset();
      if (_isPlaying) _controller.repeat();
    });
  }

  void _setSpeed(double speed) {
    setState(() {
      _speedFactor = speed;
      _controller.duration = Duration(milliseconds: (2400 / speed).round().clamp(400, 12000));
      if (_isPlaying) _controller.repeat();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              return CustomPaint(
                painter: WavePainter(
                  frequency: widget.frequency,
                  rho: widget.loadRho,
                  theta: widget.loadTheta,
                  length: widget.lengthMeters,
                  velocityFactor: widget.velocityFactor,
                  time: _controller.value,
                  isDark: Theme.of(context).brightness == Brightness.dark,
                  showIncident: _showIncident,
                  showReflected: _showReflected,
                  showEnvelope: _showEnvelope,
                ),
                size: Size.infinite,
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              icon: Icon(_isPlaying ? Icons.pause_circle : Icons.play_circle),
              tooltip: _isPlaying ? 'Pause' : 'Play',
              onPressed: _togglePlay,
            ),
            IconButton(
              icon: const Icon(Icons.replay),
              tooltip: 'Reset',
              onPressed: _reset,
            ),
            ChoiceChip(
              label: const Text('0.25×', style: TextStyle(fontSize: 10)),
              selected: _speedFactor == 0.25,
              onSelected: (_) => _setSpeed(0.25),
            ),
            ChoiceChip(
              label: const Text('1×', style: TextStyle(fontSize: 10)),
              selected: _speedFactor == 1.0,
              onSelected: (_) => _setSpeed(1.0),
            ),
            FilterChip(
              label: const Text('V+', style: TextStyle(fontSize: 10)),
              selected: _showIncident,
              onSelected: (v) => setState(() => _showIncident = v),
            ),
            FilterChip(
              label: const Text('V−', style: TextStyle(fontSize: 10)),
              selected: _showReflected,
              onSelected: (v) => setState(() => _showReflected = v),
            ),
            FilterChip(
              label: const Text('Envelope', style: TextStyle(fontSize: 10)),
              selected: _showEnvelope,
              onSelected: (v) => setState(() => _showEnvelope = v),
            ),
          ],
        ),
        Text(
          'Normalized animation phase (slow-motion; not actual RF cycle time). Distance measured from Load toward Generator.',
          style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor, fontStyle: FontStyle.italic),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class WavePainter extends CustomPainter {
  final double frequency;
  final double rho;
  final double theta;
  final double length;
  final double velocityFactor;
  final double time;
  final bool isDark;
  final bool showIncident;
  final bool showReflected;
  final bool showEnvelope;

  WavePainter({
    required this.frequency,
    required this.rho,
    required this.theta,
    required this.length,
    required this.velocityFactor,
    required this.time,
    required this.isDark,
    this.showIncident = true,
    this.showReflected = true,
    this.showEnvelope = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paintLine = Paint()
      ..color = isDark ? Colors.white24 : Colors.black12
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    final paintWave = Paint()
      ..color = const Color(0xFF00C853)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;

    final paintInc = Paint()
      ..color = Colors.blueAccent.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final paintRef = Paint()
      ..color = Colors.orangeAccent.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final paintEnvelope = Paint()
      ..color = Colors.red.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final yBase = size.height / 2;
    final amplitude = size.height / 4.2;

    canvas.drawLine(Offset(0, yBase), Offset(size.width, yBase), paintLine);

    final lambda = TransmissionLineMath.guidedWavelengthMeters(
          frequency,
          velocityFactor: velocityFactor,
        ) ??
        (RfConstants.speedOfLight / math.max(1.0, frequency));
    final beta = 2.0 * math.pi / lambda;
    final effectiveLen = length > 0 ? length : lambda;

    final steps = math.max(100, size.width.toInt());
    final pathTotal = Path();
    final pathInc = Path();
    final pathRef = Path();
    final envUpper = Path();
    final envLower = Path();

    final visualTime = time * 2.0 * math.pi;

    double maxVolt = -1.0;
    double minVolt = double.infinity;
    Offset maxPos = Offset.zero;
    Offset minPos = Offset.zero;

    for (int i = 0; i <= steps; i++) {
      final t = i / steps;
      // Distance d measured from Load (right, t=1) toward Generator (left, t=0)
      final d = (1.0 - t) * effectiveLen;

      final phase = theta - 2.0 * beta * d;
      final mag = math.sqrt(1.0 + rho * rho + 2.0 * rho * math.cos(phase));

      final x = t * size.width;
      if (mag > maxVolt) {
        maxVolt = mag;
        maxPos = Offset(x, yBase - mag * amplitude);
      }
      if (mag < minVolt) {
        minVolt = mag;
        minPos = Offset(x, yBase - mag * amplitude);
      }

      final vInc = math.cos(visualTime + beta * d);
      final vRef = rho * math.cos(visualTime + theta - beta * d);
      final vTot = vInc + vRef;

      final yTot = yBase - vTot * amplitude;
      final yInc = yBase - vInc * amplitude;
      final yRef = yBase - vRef * amplitude;
      final yEnvU = yBase - mag * amplitude;
      final yEnvL = yBase + mag * amplitude;

      if (i == 0) {
        pathTotal.moveTo(x, yTot);
        pathInc.moveTo(x, yInc);
        pathRef.moveTo(x, yRef);
        envUpper.moveTo(x, yEnvU);
        envLower.moveTo(x, yEnvL);
      } else {
        pathTotal.lineTo(x, yTot);
        pathInc.lineTo(x, yInc);
        pathRef.lineTo(x, yRef);
        envUpper.lineTo(x, yEnvU);
        envLower.lineTo(x, yEnvL);
      }
    }

    if (showEnvelope) {
      canvas.drawPath(envUpper, paintEnvelope);
      canvas.drawPath(envLower, paintEnvelope);
    }
    if (showIncident) canvas.drawPath(pathInc, paintInc);
    if (showReflected) canvas.drawPath(pathRef, paintRef);
    canvas.drawPath(pathTotal, paintWave);

    if (rho > 1e-3) {
      canvas.drawCircle(maxPos, 4, Paint()..color = Colors.orange);
      _drawText(canvas, 'Vmax', maxPos + const Offset(-14, -16), Colors.orange);
      canvas.drawCircle(minPos, 4, Paint()..color = Colors.cyan);
      _drawText(canvas, 'Vmin', minPos + const Offset(-14, 8), Colors.cyan);
    }

    _drawText(
      canvas,
      'λg = ${lambda.toStringAsFixed(4)} m (VF = ${velocityFactor.toStringAsFixed(2)})',
      Offset(size.width / 2 - 60, size.height - 20),
      isDark ? Colors.white70 : Colors.black54,
    );
    _drawText(canvas, 'GENERATOR', const Offset(10, 8), isDark ? Colors.white : Colors.black);
    _drawText(canvas, 'LOAD (d = 0)', Offset(size.width - 78, 8), isDark ? Colors.white : Colors.black);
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
  bool shouldRepaint(covariant WavePainter oldDelegate) => true;
}
