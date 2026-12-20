import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'complex_math.dart';
import 'impedance.dart';

/// Complete reflection-coefficient and standing-wave metrics for a given load
/// and real, positive reference impedance `Z0`.
class ReflectionMetrics {
  final Complex? gamma;
  final RfScalar magnitude;
  final RfScalar phaseRad;
  final RfScalar phaseDeg;
  final RfScalar vswr;
  final RfScalar returnLossDb;
  final RfScalar s11Db;
  final RfScalar distanceToVmaxLambda;
  final RfScalar distanceToVminLambda;
  final bool isActiveLoad;
  final bool isMatched;
  final bool isTotalReflection;
  final String? warning;

  const ReflectionMetrics({
    required this.gamma,
    required this.magnitude,
    required this.phaseRad,
    required this.phaseDeg,
    required this.vswr,
    required this.returnLossDb,
    required this.s11Db,
    required this.distanceToVmaxLambda,
    required this.distanceToVminLambda,
    required this.isActiveLoad,
    required this.isMatched,
    required this.isTotalReflection,
    this.warning,
  });
}

/// Pure reflection-coefficient calculations using the standard power-wave /
/// traveling-wave convention for real, positive `Z0`:
///   Gamma = (Z - Z0) / (Z + Z0)
///   Z     = Z0 * (1 + Gamma) / (1 - Gamma)
class ReflectionCalculator {
  ReflectionCalculator._();

  /// Computes `Gamma` from physical impedance [impedance] and real positive [z0].
  static Complex? impedanceToGamma(ImpedanceValue impedance, double z0) {
    if (!z0.isFinite || z0 <= 0) return null;
    switch (impedance.kind) {
      case ImpedanceKind.openCircuit:
        return ComplexMath.one;
      case ImpedanceKind.shortCircuit:
        return const Complex(-1.0, 0.0);
      case ImpedanceKind.invalid:
        return null;
      case ImpedanceKind.finite:
        final z = impedance.value!;
        final z0c = Complex(z0, 0.0);
        final num = z - z0c;
        final den = z + z0c;
        final g = ComplexMath.safeDivide(num, den);
        return g == null ? null : ComplexMath.clean(g);
    }
  }

  /// Computes `Gamma` directly from normalized impedance `z = Z / Z0`.
  static Complex? normalizedImpedanceToGamma(ImpedanceValue zNorm) {
    switch (zNorm.kind) {
      case ImpedanceKind.openCircuit:
        return ComplexMath.one;
      case ImpedanceKind.shortCircuit:
        return const Complex(-1.0, 0.0);
      case ImpedanceKind.invalid:
        return null;
      case ImpedanceKind.finite:
        final z = zNorm.value!;
        final g = ComplexMath.safeDivide(z - ComplexMath.one, z + ComplexMath.one);
        return g == null ? null : ComplexMath.clean(g);
    }
  }

  /// Converts reflection coefficient `Gamma` to normalized impedance `z = (1 + Gamma) / (1 - Gamma)`.
  static ImpedanceValue gammaToNormalizedImpedance(Complex gamma) {
    if (ComplexMath.isNaNComplex(gamma) || ComplexMath.isInfiniteComplex(gamma)) {
      return const ImpedanceValue.invalid('Non-finite reflection coefficient.');
    }
    final den = ComplexMath.one - gamma;
    if (den.abs() <= RfConstants.unityGammaTolerance) {
      return const ImpedanceValue.open('Gamma = +1 (open circuit)');
    }
    final num = ComplexMath.one + gamma;
    if (num.abs() <= RfConstants.unityGammaTolerance) {
      return const ImpedanceValue.short('Gamma = -1 (short circuit)');
    }
    final z = ComplexMath.safeDivide(num, den);
    if (z == null) return const ImpedanceValue.open();
    return ImpedanceValue.fromComplex(z);
  }

  /// Converts reflection coefficient `Gamma` to physical impedance `Z = Z0 * (1 + Gamma) / (1 - Gamma)`.
  static ImpedanceValue gammaToImpedance(Complex gamma, double z0) {
    if (!z0.isFinite || z0 <= 0) {
      return const ImpedanceValue.invalid('Reference impedance Z0 must be real and positive.');
    }
    final zNorm = gammaToNormalizedImpedance(gamma);
    if (!zNorm.isFinite) return zNorm;
    return ImpedanceValue.fromComplex(zNorm.value! * Complex(z0, 0.0));
  }

  /// Evaluates all reflection and standing-wave quantities from [gamma].
  static ReflectionMetrics fromGamma(Complex? gamma) {
    if (gamma == null || ComplexMath.isNaNComplex(gamma) || ComplexMath.isInfiniteComplex(gamma)) {
      return const ReflectionMetrics(
        gamma: null,
        magnitude: RfScalar.invalid('Invalid reflection coefficient'),
        phaseRad: RfScalar.invalid('Invalid reflection coefficient'),
        phaseDeg: RfScalar.invalid('Invalid reflection coefficient'),
        vswr: RfScalar.invalid('Invalid reflection coefficient'),
        returnLossDb: RfScalar.invalid('Invalid reflection coefficient'),
        s11Db: RfScalar.invalid('Invalid reflection coefficient'),
        distanceToVmaxLambda: RfScalar.invalid('Invalid reflection coefficient'),
        distanceToVminLambda: RfScalar.invalid('Invalid reflection coefficient'),
        isActiveLoad: false,
        isMatched: false,
        isTotalReflection: false,
        warning: 'Reflection coefficient is invalid or singular.',
      );
    }

    final mag = gamma.abs();
    final isMatched = mag <= RfConstants.matchTolerance;
    final isActive = mag > 1.0 + RfConstants.unityGammaTolerance;
    final isTotalReflection = !isActive && (1.0 - mag).abs() <= RfConstants.unityGammaTolerance;

    // Phase & standing-wave positions are undefined under perfect matching.
    final RfScalar phaseRad;
    final RfScalar phaseDeg;
    final RfScalar dMax;
    final RfScalar dMin;

    if (isMatched) {
      phaseRad = const RfScalar.undefined('Phase is undefined for |Γ| = 0 (perfect match).');
      phaseDeg = const RfScalar.undefined('Phase is undefined for |Γ| = 0 (perfect match).');
      dMax = const RfScalar.undefined('No unique voltage maximum exists for a matched load.');
      dMin = const RfScalar.undefined('No unique voltage minimum exists for a matched load.');
    } else {
      final rad = gamma.argument();
      final deg = ComplexMath.radToDeg(rad);
      phaseRad = RfScalar.finite(rad);
      phaseDeg = RfScalar.finite(deg);

      var dMaxVal = rad / (4.0 * math.pi);
      if (dMaxVal < 0) dMaxVal += 0.5;
      if (dMaxVal >= 0.5) dMaxVal -= 0.5;
      var dMinVal = dMaxVal - 0.25;
      if (dMinVal < 0) dMinVal += 0.5;
      dMax = RfScalar.finite(dMaxVal);
      dMin = RfScalar.finite(dMinVal);
    }

    final RfScalar vswr;
    final RfScalar rlDb;
    final RfScalar s11Db;
    String? warning;

    if (isActive) {
      vswr = const RfScalar.undefined('VSWR formula is defined only for passive loads (|Γ| ≤ 1).');
      rlDb = RfScalar.finite(-20.0 * ComplexMath.log10(mag));
      s11Db = RfScalar.finite(20.0 * ComplexMath.log10(mag));
      warning = 'Active load detected (|Γ| > 1, negative resistance). Ordinary passive VSWR does not apply.';
    } else if (isMatched) {
      vswr = const RfScalar.finite(1.0);
      rlDb = const RfScalar.infinite('Perfect match (|Γ| = 0).');
      s11Db = const RfScalar.infinite('Perfect match (S11 = -∞ dB).');
    } else if (isTotalReflection) {
      vswr = const RfScalar.infinite('Total reflection (|Γ| = 1).');
      rlDb = const RfScalar.finite(0.0);
      s11Db = const RfScalar.finite(0.0);
    } else {
      vswr = RfScalar.finite((1.0 + mag) / (1.0 - mag));
      final rl = -20.0 * ComplexMath.log10(mag);
      rlDb = RfScalar.finite(rl.abs() < 1e-12 ? 0.0 : rl);
      s11Db = RfScalar.finite(-rlDb.value!);
    }

    return ReflectionMetrics(
      gamma: ComplexMath.clean(gamma),
      magnitude: RfScalar.finite(isMatched ? 0.0 : (isTotalReflection ? 1.0 : mag)),
      phaseRad: phaseRad,
      phaseDeg: phaseDeg,
      vswr: vswr,
      returnLossDb: rlDb,
      s11Db: s11Db,
      distanceToVmaxLambda: dMax,
      distanceToVminLambda: dMin,
      isActiveLoad: isActive,
      isMatched: isMatched,
      isTotalReflection: isTotalReflection,
      warning: warning,
    );
  }

  /// Evaluates all reflection metrics directly from physical impedance [z] and [z0].
  static ReflectionMetrics fromImpedance(ImpedanceValue z, double z0) {
    return fromGamma(impedanceToGamma(z, z0));
  }

  /// Reverse-solves a passive load impedance from measured `VSWR` and `d_min` (in λ).
  static ImpedanceValue fromVswrAndDMin({
    required double vswr,
    required double dMinLambda,
    required double z0,
  }) {
    if (!z0.isFinite || z0 <= 0) {
      return const ImpedanceValue.invalid('Z0 must be real and positive.');
    }
    if (!vswr.isFinite && vswr.isInfinite && vswr > 0) {
      final phaseRad = ComplexMath.wrapAngleRad(math.pi + 4.0 * math.pi * dMinLambda);
      return gammaToImpedance(ComplexMath.fromPolar(1.0, phaseRad), z0);
    }
    if (!vswr.isFinite || vswr < 1.0) {
      return const ImpedanceValue.invalid('VSWR must be ≥ 1.0 for passive loads.');
    }
    if (!dMinLambda.isFinite) {
      return const ImpedanceValue.invalid('d_min must be finite.');
    }
    final mag = (vswr - 1.0) / (vswr + 1.0);
    if (mag <= RfConstants.matchTolerance) {
      return ImpedanceValue.finite(Complex(z0, 0.0));
    }
    final phaseRad = ComplexMath.wrapAngleRad(math.pi + 4.0 * math.pi * dMinLambda);
    return gammaToImpedance(ComplexMath.fromPolar(mag, phaseRad), z0);
  }
}
