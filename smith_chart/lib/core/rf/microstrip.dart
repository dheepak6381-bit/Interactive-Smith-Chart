import 'dart:math' as math;
import 'complex_math.dart';

/// Hammerstad-Jensen / Wheeler quasi-static microstrip line calculator.
///
/// Validity limits:
/// - Zero-thickness strip approximation (t = 0)
/// - Quasi-TEM assumption (accurate for low-to-moderate frequencies well below dispersion onset)
/// - Typical valid range: `0.05 <= W/h <= 20`, `1 <= er <= 20`
class MicrostripResult {
  final double z0Ohm;
  final double effectivePermittivity;
  final double velocityFactor;
  final double guidedWavelengthMeters;
  final double widthToHeightRatio;
  final List<String> warnings;

  const MicrostripResult({
    required this.z0Ohm,
    required this.effectivePermittivity,
    required this.velocityFactor,
    required this.guidedWavelengthMeters,
    required this.widthToHeightRatio,
    this.warnings = const [],
  });
}

class MicrostripCalculator {
  MicrostripCalculator._();

  /// Calculates characteristic impedance `Z0`, effective permittivity `ε_eff`,
  /// velocity factor, and guided wavelength for a microstrip trace.
  static MicrostripResult? analyze({
    required double widthMm,
    required double substrateHeightMm,
    required double relativePermittivity,
    required double frequencyHz,
  }) {
    if (!widthMm.isFinite ||
        !substrateHeightMm.isFinite ||
        !relativePermittivity.isFinite ||
        !frequencyHz.isFinite ||
        widthMm <= 0 ||
        substrateHeightMm <= 0 ||
        relativePermittivity < 1.0 ||
        frequencyHz <= 0) {
      return null;
    }

    final u = widthMm / substrateHeightMm;
    final er = relativePermittivity;
    final warnings = <String>[];
    if (u < 0.05 || u > 20.0) {
      warnings.add('W/h = ${u.toStringAsFixed(3)} is outside the recommended quasi-static range [0.05, 20].');
    }
    if (er > 20.0) {
      warnings.add('Relative permittivity εr = $er is outside typical FR-4/ceramic range [1, 20].');
    }

    final epsEff = (er + 1.0) / 2.0 +
        ((er - 1.0) / 2.0) *
            (u <= 1.0
                ? (1.0 / math.sqrt(1.0 + 12.0 / u) + 0.04 * math.pow(1.0 - u, 2).toDouble())
                : (1.0 / math.sqrt(1.0 + 12.0 / u)));

    final double z0;
    if (u <= 1.0) {
      z0 = (60.0 / math.sqrt(epsEff)) * math.log(8.0 / u + u / 4.0);
    } else {
      z0 = (120.0 * math.pi) / (math.sqrt(epsEff) * (u + 1.393 + 0.667 * math.log(u + 1.444)));
    }

    final vf = 1.0 / math.sqrt(epsEff);
    final lambdaG = (RfConstants.speedOfLight * vf) / frequencyHz;

    return MicrostripResult(
      z0Ohm: z0,
      effectivePermittivity: epsEff,
      velocityFactor: vf,
      guidedWavelengthMeters: lambdaG,
      widthToHeightRatio: u,
      warnings: warnings,
    );
  }
}
