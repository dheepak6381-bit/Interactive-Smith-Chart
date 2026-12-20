import 'package:complex/complex.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/circuit_state.dart' show MatchingMode;

class SmithChartPainter extends CustomPainter {
  final List<Complex> trajectory;
  final List<CircuitElement> elements;
  final bool isAdmittanceView;
  final Brightness brightness;
  final double frequency;
  final bool isTowardsGenerator;
  final MatchingMode matchingMode;
  final double doubleStubSpacing;
  final List<Complex>? sweepTrace;
  final bool isColorblindMode;

  SmithChartPainter({
    required this.trajectory,
    required this.elements,
    this.isAdmittanceView = false,
    this.brightness = Brightness.light,
    this.frequency = 1e9,
    this.isTowardsGenerator = true,
    this.matchingMode = MatchingMode.none,
    this.doubleStubSpacing = 0.125,
    this.sweepTrace,
    this.isColorblindMode = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    // Use a large native radius for crisp vector strokes; InteractiveViewer manages edge padding
    final radius = math.min(size.width, size.height) / 2 * 0.85;

    final isDark = brightness == Brightness.dark;

    // Colors
    final bgColor = isDark ? const Color(0xFF1E1E2F) : Colors.white;
    // Enhanced Colors
    final gridLineColor = isDark
        ? Colors.white.withValues(alpha: 0.25)
        : Colors.black.withValues(alpha: 0.2);
    final gridHighlightColor = isDark
        ? Colors.white.withValues(alpha: 0.6)
        : Colors.black.withValues(alpha: 0.5);
    final labelColor = isDark ? Colors.white : Colors.black87;
    
    final primaryPathColor = isColorblindMode 
        ? const Color(0xFF0072B2) // Colorblind Blue
        : const Color(0xFF00E5FF); // More vivid Cyan
        
    final accentPathColor = isColorblindMode
        ? const Color(0xFFD55E00) // Colorblind Orange
        : const Color(0xFFFF0055); // More vivid Pink

    final paintGrid = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5
      ..color = gridLineColor;

    final paintHighlight = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = gridHighlightColor;

    // 1. Draw Background
    canvas.drawCircle(center, radius, Paint()..color = bgColor);

    // 2. Draw Constant R/G Circles
    final rValues = [
      0.1,
      0.2,
      0.3,
      0.4,
      0.5,
      0.6,
      0.7,
      0.8,
      0.9,
      1.0,
      1.2,
      1.4,
      1.6,
      1.8,
      2.0,
      3.0,
      4.0,
      5.0,
      10.0,
      20.0,
      50.0,
    ];
    final labelRValues = [0.2, 0.5, 1.0, 2.0, 5.0, 10.0, 50.0];
    for (double r in rValues) {
      final rRadius = radius * (1 / (r + 1));
      final sign = isAdmittanceView ? -1 : 1;
      final xOffset = center.dx + sign * radius * (r / (r + 1));

      canvas.drawCircle(
        Offset(xOffset, center.dy),
        rRadius,
        r == 1.0 ? paintHighlight : paintGrid,
      );

      // Label on the horizontal axis
      if (labelRValues.contains(r)) {
        _drawText(
          canvas,
          r.toStringAsFixed(r < 1 ? 1 : 0),
          Offset(xOffset - sign * rRadius, center.dy + 8),
          labelColor,
          8,
          align: sign > 0 ? TextAlign.left : TextAlign.right,
        );
      }
    }

    // 3. Draw Constant X/B Arcs
    final xValues = [
      0.1,
      0.2,
      0.3,
      0.4,
      0.5,
      0.6,
      0.7,
      0.8,
      0.9,
      1.0,
      1.2,
      1.4,
      1.6,
      1.8,
      2.0,
      3.0,
      4.0,
      5.0,
      10.0,
      20.0,
      50.0,
    ];
    final labelXValues = [0.2, 0.5, 1.0, 2.0, 5.0, 10.0, 50.0];
    for (double x in xValues) {
      final xRadius = radius / x;
      final sign = isAdmittanceView ? -1 : 1;

      // Positive X/B
      canvas.drawCircle(
        Offset(center.dx + sign * radius, center.dy - radius / x),
        xRadius,
        paintGrid,
      );
      // Negative X/B
      canvas.drawCircle(
        Offset(center.dx + sign * radius, center.dy + radius / x),
        xRadius,
        paintGrid,
      );

      // Labels on the rim
      if (labelXValues.contains(x)) {
        _drawArcLabel(
          canvas,
          center,
          radius,
          x,
          true,
          labelColor,
          isAdmittanceView,
        );
        _drawArcLabel(
          canvas,
          center,
          radius,
          x,
          false,
          labelColor,
          isAdmittanceView,
        );
      }
    }

    // 4. Draw Axis and Rim
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      paintHighlight,
    );
    canvas.drawCircle(center, radius, paintHighlight);

    // Draw "Wavelengths toward Generator" labels and Angles
    _drawRimLabels(canvas, center, radius, labelColor);

    // 5. DRAW THEORY CIRCLES FOR MATCHING
    if (matchingMode != MatchingMode.none) {
      _drawMatchingCircles(canvas, center, radius, isDark);
    }

    // 6. Draw SWR Circle and Radial Lines matches textbook drawings
    if (trajectory.isNotEmpty) {
      final swrPaint = Paint()
        ..style = PaintingStyle.stroke
        ..color = (isDark ? Colors.redAccent : Colors.red).withValues(alpha: 0.8)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
        
      final radialLinePaint = Paint()
        ..style = PaintingStyle.stroke
        ..color = (isDark ? Colors.orangeAccent : Colors.orange).withValues(alpha: 0.6)
        ..strokeWidth = 1.0;

      Complex loadGamma = _zToGamma(trajectory.first);
      double rho = loadGamma.abs();
      // Draw SWR circle for the Load
      if (rho > 0 && rho < 0.999) {
        canvas.drawCircle(center, rho * radius, swrPaint);
      }

      // Draw radial lines and WTG text for each point in trajectory
      List<double> drawnAngles = [];
      for (int i = 0; i < trajectory.length; i++) {
        Complex z = trajectory[i];
        Complex gamma = _zToGamma(z);
        // Only draw indicator if it's not the exact center
        if (gamma.abs() > 0) {
          Complex pGamma = _getPhysicalGamma(gamma);
          double angle = pGamma.argument();
          
          Offset rimPoint = Offset(
             center.dx + radius * math.cos(angle),
             center.dy - radius * math.sin(angle),
          );
          // Radial line from center (user preference)
          canvas.drawLine(center, rimPoint, radialLinePaint);
          
          // Draw a small dot at the point
          Offset pPos = Offset(
             center.dx + pGamma.real * radius,
             center.dy - pGamma.imaginary * radius,
          );
          canvas.drawCircle(pPos, 3, Paint()..color = (isDark ? Colors.orangeAccent : Colors.deepOrange));
          
          // Print WTG/WTL at the rim
          double wavelength;
          if (isTowardsGenerator) {
            wavelength = (math.pi - angle) / (4 * math.pi);
          } else {
            wavelength = (angle + math.pi) / (4 * math.pi);
          }
          if (wavelength < 0) wavelength += 0.5;
          if (wavelength >= 0.5) wavelength -= 0.5;
          
          // Anti-collision staggering for WTG labels
          double textRadiusOffset = 25.0;
          for (double drawn in drawnAngles) {
              double diff = (drawn - angle).abs();
              if (diff > math.pi) diff = 2 * math.pi - diff;
              if (diff < 0.15) {
                  textRadiusOffset += 20.0;
              }
          }
          drawnAngles.add(angle);
          
          Offset textPos = Offset(
             center.dx + (radius + textRadiusOffset) * math.cos(angle),
             center.dy - (radius + textRadiusOffset) * math.sin(angle),
          );
          String unitLabel = isTowardsGenerator ? "λ(G)" : "λ(L)";
          _drawText(canvas, "${wavelength.toStringAsFixed(3)}$unitLabel", textPos, (isDark ? Colors.orangeAccent : Colors.deepOrange), 11);
        }
      }
    }

    // 7. Draw Trajectory
    if (trajectory.isNotEmpty) {
      final paintPath = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = isDark ? primaryPathColor : accentPathColor
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = const MaskFilter.blur(
          BlurStyle.solid,
          0.5,
        ); // Subtle glow base

      // 6.2 Draw Shadow/Glow Path
      final glowPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.0
        ..color = (isDark ? primaryPathColor : accentPathColor).withValues(alpha: 0.15)
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);

      Offset startPos = _gammaToOffset(
        _zToGamma(trajectory[0]),
        center,
        radius,
      );

      // Shadow for path
      canvas.drawCircle(
        startPos,
        5,
        Paint()
          ..color = Colors.black26
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
      canvas.drawCircle(startPos, 4, Paint()..color = Colors.orange);

      for (int i = 1; i < trajectory.length; i++) {
        Complex zStart = trajectory[i - 1];
        Complex zEnd = trajectory[i];
        CircuitElement element = elements[i];
        _drawSegment(canvas, zStart, zEnd, element, center, radius, glowPaint);
        _drawSegment(canvas, zStart, zEnd, element, center, radius, paintPath);
      }

      Offset endPos = _gammaToOffset(
        _zToGamma(trajectory.last),
        center,
        radius,
      );

      // Indicator for end point
      canvas.drawCircle(
        endPos,
        10,
        Paint()
          ..color = paintPath.color.withValues(alpha: 0.2)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(endPos, 5, Paint()..color = paintPath.color);
    }

    // 8. Draw Outer Dimension Arcs (Stub lengths, Line Distances)
    _drawAllDimensionArcs(canvas, center, radius);

    // Draw Sweep Trace (using the SAME physical reflection coefficient convention)
    if (sweepTrace != null && sweepTrace!.isNotEmpty) {
      final sweepPath = Path();
      bool isFirst = true;
      for (final zNorm in sweepTrace!) {
        final gamma = _zToGamma(zNorm);
        final pt = _gammaToOffset(gamma, center, radius);

        if (isFirst) {
          sweepPath.moveTo(pt.dx, pt.dy);
          isFirst = false;
        } else {
          sweepPath.lineTo(pt.dx, pt.dy);
        }
      }

      final sweepPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..color = const Color(0xFFFFFF00).withValues(alpha: 0.8) // Bright Yellow
        ..strokeJoin = StrokeJoin.round;

      // Glow effect for sweep trace
      canvas.drawPath(
        sweepPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8.0
          ..color = const Color(0xFFFFFF00).withValues(alpha: 0.3)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
      );
      canvas.drawPath(sweepPath, sweepPaint);
    }
  }

  void _drawMatchingCircles(
      Canvas canvas, Offset center, double radius, bool isDark) {
    final paintUnity = Paint()
      ..color = Colors.green.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final paintAux = Paint()
      ..color = Colors.orange.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    // 1. Unity Conductance Circle (g=1)
    // Center at (-0.5, 0) in Gamma plane
    canvas.drawCircle(
      Offset(center.dx - 0.5 * radius, center.dy),
      0.5 * radius,
      paintUnity,
    );
    _drawText(canvas, "g=1", Offset(center.dx - radius, center.dy - 10),
        Colors.green, 9);

    // 2. Auxiliary Circle (for Double Stub)
    if (matchingMode == MatchingMode.doubleStub) {
      // Rotate g=1 circle CCW by 4*pi*d
      double angle = 4 * math.pi * doubleStubSpacing;
      double cx = -0.5 * math.cos(angle);
      double cy = -0.5 * math.sin(angle);

      canvas.drawCircle(
        Offset(center.dx + radius * cx, center.dy - radius * cy),
        0.5 * radius,
        paintAux,
      );

      final labPos = Offset(
          center.dx + radius * cx * 1.5, center.dy - radius * cy * 1.5 - 15);
      _drawText(
          canvas,
          "Aux Circle (d=${doubleStubSpacing.toStringAsFixed(3)}\u03bb)",
          labPos,
          Colors.orange,
          9);
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset position,
    Color color,
    double fontSize, {
    TextAlign align = TextAlign.center,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.bold,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: align,
    )..layout();

    tp.paint(
      canvas,
      Offset(
        position.dx -
            (align == TextAlign.center
                ? tp.width / 2
                : (align == TextAlign.right ? tp.width : 0)),
        position.dy - tp.height / 2,
      ),
    );
  }

  void _drawRimLabels(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
  ) {
    final tickPaintMinor = Paint()..color = color.withValues(alpha: 0.3)..strokeWidth = 1;
    final tickPaintMajor = Paint()..color = color.withValues(alpha: 0.7)..strokeWidth = 1.5;

    // Outer rim: Wavelengths Toward Generator (WTG) or Toward Load (WTL)
    for (int i = 0; i <= 50; i++) {
      double wavelength = i / 100.0;
      double angle;
      if (isTowardsGenerator) {
        angle = math.pi - (wavelength * 4 * math.pi);
      } else {
        angle = math.pi + (wavelength * 4 * math.pi);
      }

      bool isMajor = i % 5 == 0;
      double tickLength = isMajor ? 8.0 : 4.0;

      final p1 = Offset(
        center.dx + radius * math.cos(angle),
        center.dy - radius * math.sin(angle),
      );
      final p2 = Offset(
        center.dx + (radius + tickLength) * math.cos(angle),
        center.dy - (radius + tickLength) * math.sin(angle),
      );

      canvas.drawLine(p1, p2, isMajor ? tickPaintMajor : tickPaintMinor);

      if (isMajor) {
        final labelPos = Offset(
          center.dx + (radius + 18) * math.cos(angle),
          center.dy - (radius + 18) * math.sin(angle),
        );
        _drawText(canvas, wavelength == 0.0 || wavelength == 0.5 ? "0.0/0.5" : wavelength.toStringAsFixed(2), labelPos, color.withValues(alpha: 0.8), 9);
      }
    }

    // Directional hint
    double hintAngle = isTowardsGenerator ? math.pi / 2 : -math.pi / 2;
    _drawText(
      canvas,
      isTowardsGenerator ? "WAVELENGTHS TOWARD GENERATOR \u{27F3}" : "WAVELENGTHS TOWARD LOAD \u{27F2}",
      Offset(center.dx + (radius + 45) * math.cos(hintAngle), center.dy - (radius + 45) * math.sin(hintAngle)),
      color.withValues(alpha: 0.5),
      10,
    );
    
    // Inner rim: Angle of Reflection Coefficient
    for (int deg = -180; deg <= 180; deg += 10) {
      double angle = deg * math.pi / 180.0;
      bool isMajor = deg % 30 == 0;
      double tickLength = isMajor ? -6.0 : -3.0; // Draw inward

      final p1 = Offset(
        center.dx + radius * math.cos(angle),
        center.dy - radius * math.sin(angle),
      );
      final p2 = Offset(
        center.dx + (radius + tickLength) * math.cos(angle),
        center.dy - (radius + tickLength) * math.sin(angle),
      );

      canvas.drawLine(p1, p2, isMajor ? tickPaintMajor : tickPaintMinor);

      if (isMajor && deg != 0 && deg != 180 && deg != -180) {
        final labelPos = Offset(
          center.dx + (radius - 14) * math.cos(angle), // Label inside
          center.dy - (radius - 14) * math.sin(angle),
        );
        _drawText(canvas, "$deg°", labelPos, color.withValues(alpha: 0.6), 8);
      }
    }
  }

  void _drawArcLabel(
    Canvas canvas,
    Offset center,
    double radius,
    double x,
    bool positive,
    Color color,
    bool isY,
  ) {
    // Determine the angle on the outer circle for this X value
    // Gamma = (z-1)/(z+1). For r=0, z = jx.
    // Gamma = (jx-1)/(jx+1) = (jx-1)(-jx+1) / (x^2+1) = (x^2 - 1 + j2x) / (x^2+1)

    double real = (x * x - 1) / (x * x + 1);
    double imag = (2 * x) / (x * x + 1);
    if (!positive) imag = -imag;

    // Rotate if admittance view
    if (isY) {
      real = -real;
      imag = -imag;
    }

    final angle = math.atan2(imag, real);
    final pos = Offset(
      center.dx + radius * 1.05 * math.cos(angle),
      center.dy - radius * 1.05 * math.sin(angle),
    );

    _drawText(canvas, "${positive ? '+' : '-'}j$x", pos, color, 8);
  }

  void _drawSegment(
    Canvas canvas,
    Complex zStart,
    Complex zEnd,
    CircuitElement element,
    Offset center,
    double radius,
    Paint paint,
  ) {
    Complex gStart = _zToGamma(zStart);
    Complex gEnd = _zToGamma(zEnd);

    if (element.type == ElementType.transmissionLine) {
      _drawInterpolatedArc(
        canvas,
        gStart,
        gEnd,
        center,
        radius,
        paint,
        isCircular: true,
        element: element,
      );
    } else if (element.type == ElementType.seriesInductor ||
        element.type == ElementType.seriesCapacitor ||
        element.type == ElementType.seriesResistor) {
      _drawInterpolatedArc(
        canvas,
        gStart,
        gEnd,
        center,
        radius,
        paint,
        constantR: true,
      );
    } else if (element.type == ElementType.shuntInductor ||
        element.type == ElementType.shuntCapacitor ||
        element.type == ElementType.shortStub ||
        element.type == ElementType.openStub ||
        element.type == ElementType.shuntResistor) {
      _drawInterpolatedArc(
        canvas,
        gStart,
        gEnd,
        center,
        radius,
        paint,
        constantG: true,
      );
    } else {
      Offset p1 = _gammaToOffset(gStart, center, radius);
      Offset p2 = _gammaToOffset(gEnd, center, radius);
      canvas.drawCircle(p1, 6, paint);
      canvas.drawCircle(p2, 6, paint);
    }
  }

  void _drawInterpolatedArc(
    Canvas canvas,
    Complex gStart,
    Complex gEnd,
    Offset center,
    double radius,
    Paint paint, {
    bool constantR = false,
    bool constantG = false,
    bool isCircular = false,
    CircuitElement? element,
  }) {
    int steps = 60; // Higher steps for smooth wrapping TLs
    Offset prev = _gammaToOffset(gStart, center, radius);

    Complex zStart = (Complex.one + gStart) / (Complex.one - gStart);
    Complex zEnd = (Complex.one + gEnd) / (Complex.one - gEnd);

    for (int i = 1; i <= steps; i++) {
      double t = i / steps.toDouble();
      Complex gInterp = gStart;

      if (isCircular) {
        double startAng = gStart.argument();
        double endAng = gEnd.argument();
        double delta = endAng - startAng;
        
        // Ensure clockwise shortest path fallback
        if (delta > 0) delta -= 2 * math.pi;

        if (element != null && element is TransmissionLine) {
          if (element.isElectricalLength) {
            // Electrical length in lambda: phase = 2 * beta * l = 2 * 2π * (l/λ) = 4π * l
            double betaL = 2.0 * math.pi * element.value;
            delta = -2.0 * betaL; // Rotation on Smith Chart = -2βl (clockwise)
          } else {
            // Physical length: compute betaL from frequency
            const c = 299792458.0;
            final lambda = (c * element.velocityFactor) / frequency;
            final beta = 2 * math.pi / lambda;
            final betaL = beta * element.value;
            delta = -2.0 * betaL; // Rotation on Smith Chart = -2βl (clockwise)
          }
        }

        double angle = startAng + delta * t;
        double mag = gStart.abs();
        gInterp = Complex.polar(mag, angle);
      } else if (constantR) {
        double xStart = zStart.imaginary;
        double xEnd = zEnd.imaginary;
        double r = zStart.real;
        Complex zInterp = Complex(r, xStart + (xEnd - xStart) * t);
        gInterp = (zInterp - Complex.one) / (zInterp + Complex.one);
      } else {
        Complex yStart = Complex.one / zStart;
        Complex yEnd = Complex.one / zEnd;
        double bStart = yStart.imaginary;
        double bEnd = yEnd.imaginary;
        double g = yStart.real;
        Complex yInterp = Complex(g, bStart + (bEnd - bStart) * t);
        gInterp =
            ((Complex.one / yInterp) - Complex.one) /
            ((Complex.one / yInterp) + Complex.one);
      }

      Offset curr = _gammaToOffset(gInterp, center, radius);
      canvas.drawLine(prev, curr, paint);
      prev = curr;
    }
  }

  void _drawAllDimensionArcs(Canvas canvas, Offset center, double radius) {
    if (trajectory.length < 2) return;
    
    final isDark = brightness == Brightness.dark;
    final dimColor = isDark ? Colors.blue.withValues(alpha: 0.9) : const Color(0xFF0055FF);
    double topOffset = 80.0;
    double bottomOffset = 80.0; 

    for (int i = 1; i < trajectory.length; i++) {
      CircuitElement element = elements[i];

      if (element is TransmissionLine) {
         final lambda = (299792458.0 * element.velocityFactor) / frequency;
         double displayValue = element.value;
         double lambdaFraction;
         if (element.isElectricalLength) {
             // value is already in wavelengths; convert to physical meters using VF
             displayValue = element.value * lambda;
             lambdaFraction = element.value;
         } else {
             // value is in meters; compute electrical wavelength fraction using VF
             lambdaFraction = element.value / lambda;
         }
         String valStr = "${displayValue.toStringAsFixed(3)} m (${lambdaFraction.toStringAsFixed(3)}\u03bb)";
         if (element.value == 0) continue;

         double startAng = math.pi / 2 + math.pi / 6; // 120 degrees
         double sweep = -math.pi / 3; // clockwise 60 degrees

         _drawDimensionArc(canvas, center, radius, radius + topOffset, startAng, sweep, "Stub distance = $valStr", dimColor);
         topOffset += 45.0;
      } 
      else if (element is ShortStub || element is OpenStub) {
         bool isElec = false;
         double val = 0;
         double vf = 1.0;
         if (element is ShortStub) {
            isElec = element.isElectricalLength;
            val = element.value;
            vf = element.velocityFactor;
         } else if (element is OpenStub) {
            isElec = element.isElectricalLength;
            val = element.value;
            vf = element.velocityFactor;
         }

         final lambda = (299792458.0 * vf) / frequency;
         double displayValue = val;
         double lambdaFraction;
         if (isElec) {
             // value is already in wavelengths; convert to meters for display
             displayValue = val * lambda;
             lambdaFraction = val;
         } else {
             // value is in meters; compute wavelength fraction
             lambdaFraction = val / lambda;
         }
         String valStr = "${displayValue.toStringAsFixed(3)} m (${lambdaFraction.toStringAsFixed(3)}\u03bb)";
         if (val == 0) continue;

         double startAng = -math.pi / 2 + math.pi / 6; // -60 degrees
         double sweep = -math.pi / 3; // clockwise 60 degrees

         _drawDimensionArc(canvas, center, radius, radius + bottomOffset, startAng, sweep, "Stub length = $valStr", dimColor);
         bottomOffset += 45.0;
      }
    }
  }

  void _drawDimensionArc(
    Canvas canvas,
    Offset center,
    double baseRadius,
    double r,
    double startAng,
    double sweep,
    String text,
    Color color,
  ) {
    if (sweep > 0) sweep -= 2 * math.pi; // Force clockwise interpretation
    if (sweep.abs() < 0.001) return;

    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..color = color
      ..strokeWidth = 1.2;

    double flutterStart = -startAng;
    double flutterSweep = -sweep;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r),
      flutterStart,
      flutterSweep,
      false,
      arcPaint,
    );

    void drawDimensionArrow(double fAngle, bool isForward) {
       Offset p = Offset(center.dx + r * math.cos(fAngle), center.dy + r * math.sin(fAngle));
       double dir = fAngle + (isForward ? math.pi/2 : -math.pi/2);
       double arrowLen = 10.0;
       double spread = math.pi / 6; 
       
       Offset p1 = Offset(p.dx - arrowLen * math.cos(dir + spread), p.dy - arrowLen * math.sin(dir + spread));
       Offset p2 = Offset(p.dx - arrowLen * math.cos(dir - spread), p.dy - arrowLen * math.sin(dir - spread));
       
       canvas.drawLine(p, p1, arcPaint);
       canvas.drawLine(p, p2, arcPaint);
       
       // Draw radial tick connecting to the main chart rim
       canvas.drawLine(
           Offset(center.dx + baseRadius * math.cos(fAngle), center.dy + baseRadius * math.sin(fAngle)),
           Offset(center.dx + (r + 8) * math.cos(fAngle), center.dy + (r + 8) * math.sin(fAngle)),
           Paint()..color=color.withValues(alpha: 0.4)..strokeWidth=1.0..style=PaintingStyle.stroke
       );
    }
    
    drawDimensionArrow(flutterStart, false);
    drawDimensionArrow(flutterStart + flutterSweep, true);

    double midAng = startAng + sweep / 2;
    double fMid = -midAng;
    Offset textPos = Offset(
      center.dx + (r + 14) * math.cos(fMid),
      center.dy + (r + 14) * math.sin(fMid),
    );
    
    final textPainter = TextPainter(
      text: TextSpan(
        text: text, 
        style: TextStyle(
          color: color, 
          fontSize: 11, 
          fontWeight: FontWeight.bold,
          shadows: [
            Shadow(color: (color.computeLuminance() > 0.5 ? Colors.black : Colors.white).withValues(alpha: 0.8), blurRadius: 4)
          ]
        )
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    
    canvas.save();
    canvas.translate(textPos.dx, textPos.dy);
    textPainter.paint(canvas, Offset(-textPainter.width / 2, -textPainter.height / 2));
    canvas.restore();
  }

  Complex _zToGamma(Complex z) {
    if (z.abs() < 1e-9) return const Complex(-1, 0);
    if (z.real > 1e6 || z.real.isInfinite) return const Complex(1, 0);
    return (z - Complex.one) / (z + Complex.one);
  }

  Complex _getPhysicalGamma(Complex gamma) {
    if (isAdmittanceView) return gamma * const Complex(-1, 0);
    return gamma;
  }

  Offset _gammaToOffset(Complex gamma, Offset center, double radius) {
    Complex pGamma = _getPhysicalGamma(gamma);
    return Offset(
      center.dx + pGamma.real * radius,
      center.dy - pGamma.imaginary * radius,
    );
  }

  @override
  bool shouldRepaint(covariant SmithChartPainter oldDelegate) {
    if (isAdmittanceView != oldDelegate.isAdmittanceView) return true;
    if (brightness != oldDelegate.brightness) return true;
    if (frequency != oldDelegate.frequency) return true;
    if (isTowardsGenerator != oldDelegate.isTowardsGenerator) return true;
    if (matchingMode != oldDelegate.matchingMode) return true;
    if (doubleStubSpacing != oldDelegate.doubleStubSpacing) return true;
    if (isColorblindMode != oldDelegate.isColorblindMode) return true;
    if (sweepTrace != oldDelegate.sweepTrace) return true;
    if (trajectory.length != oldDelegate.trajectory.length) return true;
    if (elements.length != oldDelegate.elements.length) return true;

    for (int i = 0; i < trajectory.length; i++) {
      if (trajectory[i].real != oldDelegate.trajectory[i].real || 
          trajectory[i].imaginary != oldDelegate.trajectory[i].imaginary) {
        return true;
      }
    }

    // Checking element lengths is sufficient as changes in elements
    // usually result in changes in trajectory.
    
    return false;
  }
}
