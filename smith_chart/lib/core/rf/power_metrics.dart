import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'complex_math.dart';

/// Power-transfer and mismatch metrics for a passive one-port load.
///
/// NOTE: Accepted power fraction (1 - |Γ|²) represents power accepted into the
/// load terminals relative to incident power. It does NOT include antenna
/// radiation efficiency or conductive/dielectric losses elsewhere in the system.
class PowerMetrics {
  final RfScalar reflectedPowerFraction;
  final RfScalar acceptedPowerFraction;
  final RfScalar reflectedPowerPercent;
  final RfScalar acceptedPowerPercent;
  final RfScalar mismatchLossDb;
  final RfScalar incidentPowerW;
  final RfScalar reflectedPowerW;
  final RfScalar acceptedPowerW;

  const PowerMetrics({
    required this.reflectedPowerFraction,
    required this.acceptedPowerFraction,
    required this.reflectedPowerPercent,
    required this.acceptedPowerPercent,
    required this.mismatchLossDb,
    required this.incidentPowerW,
    required this.reflectedPowerW,
    required this.acceptedPowerW,
  });
}

class PowerCalculator {
  PowerCalculator._();

  /// Computes mismatch and power-flow metrics for a reflection coefficient [gamma]
  /// and incident power [incidentPowerW] (default 1.0 W).
  static PowerMetrics fromGamma(Complex? gamma, {double incidentPowerW = 1.0}) {
    if (gamma == null || ComplexMath.isNaNComplex(gamma) || ComplexMath.isInfiniteComplex(gamma)) {
      return const PowerMetrics(
        reflectedPowerFraction: RfScalar.invalid(),
        acceptedPowerFraction: RfScalar.invalid(),
        reflectedPowerPercent: RfScalar.invalid(),
        acceptedPowerPercent: RfScalar.invalid(),
        mismatchLossDb: RfScalar.invalid(),
        incidentPowerW: RfScalar.invalid(),
        reflectedPowerW: RfScalar.invalid(),
        acceptedPowerW: RfScalar.invalid(),
      );
    }

    if (!incidentPowerW.isFinite || incidentPowerW < 0) {
      return const PowerMetrics(
        reflectedPowerFraction: RfScalar.invalid('Incident power must be non-negative.'),
        acceptedPowerFraction: RfScalar.invalid(),
        reflectedPowerPercent: RfScalar.invalid(),
        acceptedPowerPercent: RfScalar.invalid(),
        mismatchLossDb: RfScalar.invalid(),
        incidentPowerW: RfScalar.invalid(),
        reflectedPowerW: RfScalar.invalid(),
        acceptedPowerW: RfScalar.invalid(),
      );
    }

    final mag = gamma.abs();
    final refFrac = mag * mag;

    if (mag > 1.0 + RfConstants.unityGammaTolerance) {
      return PowerMetrics(
        reflectedPowerFraction: RfScalar.finite(refFrac),
        acceptedPowerFraction: const RfScalar.undefined('Active load (|Γ| > 1): net power leaves the load.'),
        reflectedPowerPercent: RfScalar.finite(refFrac * 100.0),
        acceptedPowerPercent: const RfScalar.undefined('Active load (|Γ| > 1).'),
        mismatchLossDb: const RfScalar.undefined('Mismatch loss applies only to passive loads (|Γ| ≤ 1).'),
        incidentPowerW: RfScalar.finite(incidentPowerW),
        reflectedPowerW: RfScalar.finite(incidentPowerW * refFrac),
        acceptedPowerW: const RfScalar.undefined('Active load (|Γ| > 1).'),
      );
    }

    final clampedRef = refFrac.clamp(0.0, 1.0);
    final accFrac = (1.0 - clampedRef).clamp(0.0, 1.0);
    final RfScalar mlDb;
    if (accFrac <= RfConstants.epsilon) {
      mlDb = const RfScalar.infinite('Total reflection: zero accepted power.');
    } else if (clampedRef <= RfConstants.matchTolerance * RfConstants.matchTolerance) {
      mlDb = const RfScalar.finite(0.0);
    } else {
      mlDb = RfScalar.finite(-10.0 * math.log(accFrac) / math.ln10);
    }

    return PowerMetrics(
      reflectedPowerFraction: RfScalar.finite(clampedRef),
      acceptedPowerFraction: RfScalar.finite(accFrac),
      reflectedPowerPercent: RfScalar.finite(clampedRef * 100.0),
      acceptedPowerPercent: RfScalar.finite(accFrac * 100.0),
      mismatchLossDb: mlDb,
      incidentPowerW: RfScalar.finite(incidentPowerW),
      reflectedPowerW: RfScalar.finite(incidentPowerW * clampedRef),
      acceptedPowerW: RfScalar.finite(incidentPowerW * accFrac),
    );
  }
}
