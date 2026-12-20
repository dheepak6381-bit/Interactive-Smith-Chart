import 'package:complex/complex.dart';
import 'complex_math.dart';
import 'impedance.dart';
import 'reflection.dart';

/// Scientific verification status displayed in the Trust & Verification Panel.
enum VerificationStatus {
  analyticalCompleted,
  independentlyBenchmarked,
  approximateModel,
  unsupportedCondition,
  invalidInput,
  notIndependentlyValidated,
}

extension VerificationStatusLabel on VerificationStatus {
  String get label {
    switch (this) {
      case VerificationStatus.analyticalCompleted:
        return 'Analytical calculation completed';
      case VerificationStatus.independentlyBenchmarked:
        return 'Independently benchmarked';
      case VerificationStatus.approximateModel:
        return 'Approximate model';
      case VerificationStatus.unsupportedCondition:
        return 'Unsupported condition';
      case VerificationStatus.invalidInput:
        return 'Invalid input';
      case VerificationStatus.notIndependentlyValidated:
        return 'Not independently validated';
    }
  }
}

/// Summary of a verification check for display in UI and reports.
class VerificationReport {
  final String engineVersion;
  final VerificationStatus status;
  final String formulaSource;
  final List<String> assumptions;
  final List<String> limitations;
  final List<String> warnings;
  final double? roundTripImpedanceErrorOhm;

  const VerificationReport({
    required this.engineVersion,
    required this.status,
    required this.formulaSource,
    required this.assumptions,
    required this.limitations,
    required this.warnings,
    this.roundTripImpedanceErrorOhm,
  });
}

class NumericalValidator {
  NumericalValidator._();

  /// Checks round-trip consistency: `Z -> Gamma -> Z` for a real, positive [z0].
  static double? roundTripErrorOhm(ImpedanceValue z, double z0) {
    if (!z.isFinite || !z0.isFinite || z0 <= 0) return null;
    final gamma = ReflectionCalculator.impedanceToGamma(z, z0);
    if (gamma == null) return null;
    final zRecovered = ReflectionCalculator.gammaToImpedance(gamma, z0);
    if (!zRecovered.isFinite) return null;
    return (zRecovered.value! - z.value!).abs();
  }

  /// Generates an honest verification report for the current network state.
  static VerificationReport buildReport({
    required ImpedanceValue inputImpedance,
    required double systemZ0,
    required bool hasLossyLines,
    required bool hasS1PData,
    required bool physicalSweepMode,
    required List<String> warnings,
  }) {
    final err = roundTripErrorOhm(inputImpedance, systemZ0);
    final isPassive = () {
      final g = ReflectionCalculator.impedanceToGamma(inputImpedance, systemZ0);
      if (g == null) return true;
      return g.abs() <= 1.0 + RfConstants.unityGammaTolerance;
    }();

    VerificationStatus status;
    if (!systemZ0.isFinite || systemZ0 <= 0 || inputImpedance.isInvalid) {
      status = VerificationStatus.invalidInput;
    } else if (!isPassive) {
      status = VerificationStatus.unsupportedCondition;
    } else if (hasS1PData) {
      status = VerificationStatus.approximateModel;
    } else {
      status = VerificationStatus.analyticalCompleted;
    }

    return VerificationReport(
      engineVersion: RfConstants.engineVersion,
      status: status,
      formulaSource: 'Standard traveling-wave equations for real, positive Z0 (Pozar, Microwave Engineering)',
      assumptions: [
        'Real, positive reference impedance Z0 = ${systemZ0.toStringAsFixed(2)} Ω.',
        'IEEE-754 double-precision arithmetic with exact c = 299,792,458 m/s.',
        if (!hasLossyLines) 'Lossless ideal transmission lines and lumped elements (unless α > 0 is specified).',
        if (physicalSweepMode) 'Frequency sweeps preserve physical line lengths using λ_g = c × VF / f.',
        if (!physicalSweepMode) 'Constant-electrical-length mode active (educational only).',
      ],
      limitations: [
        'Does not model parasitic capacitance/inductance of physical SMD components.',
        'Accepted power fraction (1 − |Γ|²) excludes antenna radiation efficiency and end-to-end system losses.',
        'Complex reference impedance (Kurokawa power waves) is not enabled in this model.',
      ],
      warnings: warnings,
      roundTripImpedanceErrorOhm: err,
    );
  }

  /// Checks whether two complex values match within combined absolute + relative tolerance.
  static bool complexCloseTo(Complex actual, Complex expected, {double absTol = 1e-9, double relTol = 1e-9}) {
    final diff = (actual - expected).abs();
    return diff <= absTol + relTol * expected.abs();
  }
}
