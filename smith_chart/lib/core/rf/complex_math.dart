import 'dart:math' as math;
import 'package:complex/complex.dart';

/// Physical and numerical constants for the SMITH CHART.IO 3.0 RF engine.
class RfConstants {
  RfConstants._();

  /// Engine semantic version for traceability in reports and validation panels.
  static const String engineVersion = '3.0.0';

  /// Exact speed of light in vacuum (SI, m/s).
  static const double speedOfLight = 299792458.0;

  /// Default tolerance for distinguishing exact zero / singularities.
  static const double epsilon = 1e-12;

  /// Tolerance for classifying a reflection coefficient as perfectly matched.
  static const double matchTolerance = 1e-9;

  /// Tolerance for classifying a passive reflection coefficient magnitude as unity.
  static const double unityGammaTolerance = 1e-9;

  /// Threshold above which a finite resistance/impedance magnitude is treated as open circuit.
  static const double openCircuitThreshold = 1e12;

  /// Threshold below which an impedance magnitude is treated as short circuit.
  static const double shortCircuitThreshold = 1e-12;
}

/// Explicit mathematical state of a computed scalar quantity.
enum RfValueState {
  finite,
  infinite,
  undefined,
  invalid,
}

/// Represents a real RF metric that can legitimately be finite, infinite,
/// undefined (e.g., reflection phase at perfect match), or invalid.
class RfScalar {
  final double? value;
  final RfValueState state;
  final String? reason;

  const RfScalar.finite(double v)
      : value = v,
        state = RfValueState.finite,
        reason = null;

  const RfScalar.infinite([this.reason])
      : value = double.infinity,
        state = RfValueState.infinite;

  const RfScalar.undefined([this.reason])
      : value = null,
        state = RfValueState.undefined;

  const RfScalar.invalid([this.reason])
      : value = null,
        state = RfValueState.invalid;

  bool get isFinite => state == RfValueState.finite && value != null && value!.isFinite;
  bool get isInfinite => state == RfValueState.infinite;
  bool get isUndefined => state == RfValueState.undefined;
  bool get isInvalid => state == RfValueState.invalid;

  /// Safe numeric value for calculations/charts that require a double,
  /// returning `null` if undefined or invalid.
  double? get numericValue => isFinite ? value : (isInfinite ? double.infinity : null);

  /// User-facing formatting that never emits `NaN`.
  String format({
    int decimals = 2,
    String unit = '',
    String undefinedLabel = 'Undefined',
    String invalidLabel = 'Invalid',
    String infinityLabel = '∞',
  }) {
    final suffix = unit.isEmpty ? '' : ' $unit';
    switch (state) {
      case RfValueState.finite:
        final v = value;
        if (v == null || v.isNaN) return undefinedLabel;
        if (v.isInfinite) return v.isNegative ? '-$infinityLabel' : infinityLabel;
        final clean = v.abs() < 1e-12 ? 0.0 : v;
        return '${clean.toStringAsFixed(decimals)}$suffix';
      case RfValueState.infinite:
        return infinityLabel;
      case RfValueState.undefined:
        return undefinedLabel;
      case RfValueState.invalid:
        return invalidLabel;
    }
  }

  @override
  String toString() => format(decimals: 4);
}

/// Safe complex-number utilities independent of Flutter.
class ComplexMath {
  ComplexMath._();

  static const Complex zero = Complex(0.0, 0.0);
  static const Complex one = Complex(1.0, 0.0);
  static const Complex j = Complex(0.0, 1.0);

  /// True when both real and imaginary components are finite (not NaN/Inf).
  static bool isFiniteComplex(Complex c) => c.real.isFinite && c.imaginary.isFinite;

  /// True when either component is infinite.
  static bool isInfiniteComplex(Complex c) => c.real.isInfinite || c.imaginary.isInfinite;

  /// True when either component is NaN.
  static bool isNaNComplex(Complex c) => c.real.isNaN || c.imaginary.isNaN;

  /// Creates a complex number from polar coordinates (magnitude, radians).
  static Complex fromPolar(double magnitude, double angleRad) {
    return Complex(magnitude * math.cos(angleRad), magnitude * math.sin(angleRad));
  }

  /// Wraps an angle in radians into `(-pi, pi]`.
  static double wrapAngleRad(double angleRad) {
    var a = angleRad % (2.0 * math.pi);
    if (a > math.pi) a -= 2.0 * math.pi;
    if (a <= -math.pi) a += 2.0 * math.pi;
    return a;
  }

  /// Converts radians to degrees.
  static double radToDeg(double rad) => rad * 180.0 / math.pi;

  /// Converts degrees to radians.
  static double degToRad(double deg) => deg * math.pi / 180.0;

  /// Base-10 logarithm.
  static double log10(double x) => math.log(x) / math.ln10;

  /// Safe complex division returning `null` if denominator is zero or near-singular.
  static Complex? safeDivide(Complex a, Complex b, {double tol = RfConstants.epsilon}) {
    if (isNaNComplex(a) || isNaNComplex(b)) return null;
    if (isInfiniteComplex(b)) return zero;
    final bMag = b.abs();
    if (bMag <= tol) return null;
    final result = a / b;
    return isNaNComplex(result) ? null : result;
  }

  /// Safe complex reciprocal `1 / z`.
  static Complex? safeReciprocal(Complex z, {double tol = RfConstants.epsilon}) {
    return safeDivide(one, z, tol: tol);
  }

  /// Cleans tiny `-0.0` or numerical noise below [tol].
  static Complex clean(Complex z, {double tol = 1e-15}) {
    final re = z.real.abs() < tol ? 0.0 : z.real;
    final im = z.imaginary.abs() < tol ? 0.0 : z.imaginary;
    return Complex(re, im);
  }

  /// Formats a complex number as `R ± jX` without ever printing `NaN`.
  static String formatRect(
    Complex? z, {
    int decimals = 2,
    String unit = '',
    String openLabel = '∞ (Open)',
    String undefinedLabel = 'Undefined',
  }) {
    if (z == null || isNaNComplex(z)) return undefinedLabel;
    if (isInfiniteComplex(z)) return openLabel;
    final re = z.real.abs() < 1e-12 ? 0.0 : z.real;
    final im = z.imaginary.abs() < 1e-12 ? 0.0 : z.imaginary;
    final sign = im >= 0 ? '+' : '-';
    final suffix = unit.isEmpty ? '' : ' $unit';
    return '${re.toStringAsFixed(decimals)} $sign j${im.abs().toStringAsFixed(decimals)}$suffix';
  }

  /// Formats a complex number as `|c| ∠ θ°`.
  static String formatPolar(
    Complex? c, {
    int magDecimals = 3,
    int angleDecimals = 1,
    String undefinedLabel = 'Undefined',
  }) {
    if (c == null || isNaNComplex(c) || isInfiniteComplex(c)) return undefinedLabel;
    final mag = c.abs();
    if (mag < RfConstants.matchTolerance) {
      return '${0.0.toStringAsFixed(magDecimals)} ∠ undefined';
    }
    final deg = radToDeg(c.argument());
    return '${mag.toStringAsFixed(magDecimals)} ∠ ${deg.toStringAsFixed(angleDecimals)}°';
  }
}
