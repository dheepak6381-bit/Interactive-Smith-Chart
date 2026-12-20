import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'complex_math.dart';
import 'impedance.dart';

/// Pure SI transmission-line and stub calculations (lossless and optional α loss).
class TransmissionLineMath {
  TransmissionLineMath._();

  /// Guided wavelength `λ_g = c * VF / f` in meters.
  static double? guidedWavelengthMeters(double frequencyHz, {double velocityFactor = 1.0}) {
    if (!frequencyHz.isFinite || frequencyHz <= 0) return null;
    if (!velocityFactor.isFinite || velocityFactor <= 0 || velocityFactor > 1.0) return null;
    return (RfConstants.speedOfLight * velocityFactor) / frequencyHz;
  }

  /// Phase constant `β = 2π / λ_g` in rad/m.
  static double? phaseConstantRadPerMeter(double frequencyHz, {double velocityFactor = 1.0}) {
    final lambda = guidedWavelengthMeters(frequencyHz, velocityFactor: velocityFactor);
    if (lambda == null) return null;
    return 2.0 * math.pi / lambda;
  }

  /// Converts electrical length in wavelengths (`l / λ_g`) at [designFrequencyHz]
  /// to physical length in meters using [velocityFactor].
  static double? electricalToPhysicalMeters(
    double electricalLengthLambda,
    double designFrequencyHz, {
    double velocityFactor = 1.0,
  }) {
    final lambda = guidedWavelengthMeters(designFrequencyHz, velocityFactor: velocityFactor);
    if (lambda == null || !electricalLengthLambda.isFinite) return null;
    return electricalLengthLambda * lambda;
  }

  /// Converts physical length in meters to electrical length in wavelengths (`l / λ_g`).
  static double? physicalToElectricalLambda(
    double physicalLengthMeters,
    double frequencyHz, {
    double velocityFactor = 1.0,
  }) {
    final lambda = guidedWavelengthMeters(frequencyHz, velocityFactor: velocityFactor);
    if (lambda == null || !physicalLengthMeters.isFinite) return null;
    return physicalLengthMeters / lambda;
  }

  /// Complex propagation constant `γ = α + jβ` (Np/m + j rad/m).
  static Complex? propagationConstant(
    double frequencyHz, {
    double velocityFactor = 1.0,
    double attenuationNpPerMeter = 0.0,
  }) {
    final beta = phaseConstantRadPerMeter(frequencyHz, velocityFactor: velocityFactor);
    if (beta == null || !attenuationNpPerMeter.isFinite || attenuationNpPerMeter < 0) {
      return null;
    }
    return Complex(attenuationNpPerMeter, beta);
  }

  /// Input impedance looking into a transmission line of characteristic impedance
  /// [lineZ0] (real, positive), electrical length [betaLRad] (radians), and
  /// optional attenuation [alphaL] (Nepers, default 0 for lossless).
  static ImpedanceValue inputImpedance({
    required ImpedanceValue load,
    required double lineZ0,
    required double betaLRad,
    double alphaL = 0.0,
  }) {
    if (!lineZ0.isFinite || lineZ0 <= 0 || !betaLRad.isFinite || !alphaL.isFinite || alphaL < 0) {
      return const ImpedanceValue.invalid('Invalid transmission line parameters.');
    }
    if (load.isInvalid) return load;

    final z0c = Complex(lineZ0, 0.0);

    // Exact lossless form avoiding tan(π/2) overflow via sin/cos.
    if (alphaL <= RfConstants.epsilon) {
      final s = math.sin(betaLRad);
      final c = math.cos(betaLRad);

      if (load.isOpen) {
        if (s.abs() <= RfConstants.epsilon) return const ImpedanceValue.open();
        if (c.abs() <= RfConstants.epsilon) return const ImpedanceValue.short();
        return ImpedanceValue.finite(Complex(0.0, -lineZ0 * c / s));
      }
      if (load.isShort) {
        if (c.abs() <= RfConstants.epsilon) return const ImpedanceValue.open();
        if (s.abs() <= RfConstants.epsilon) return const ImpedanceValue.short();
        return ImpedanceValue.finite(Complex(0.0, lineZ0 * s / c));
      }

      final zL = load.value!;
      final num = zL * Complex(c, 0.0) + Complex(0.0, lineZ0 * s);
      final den = z0c * Complex(c, 0.0) + zL * Complex(0.0, s);
      if (den.abs() <= RfConstants.epsilon) {
        return const ImpedanceValue.open('Quarter-wave / resonant pole');
      }
      final zIn = z0c * (num / den);
      return ImpedanceValue.fromComplex(zIn);
    }

    // Lossy line: use tanh(γl) = (1 - e^{-2γl}) / (1 + e^{-2γl}) for numerical stability.
    final eNeg2 = math.exp(-2.0 * alphaL);
    final expNeg2GammaL = Complex(
      eNeg2 * math.cos(-2.0 * betaLRad),
      eNeg2 * math.sin(-2.0 * betaLRad),
    );
    final tanhGL = (ComplexMath.one - expNeg2GammaL) / (ComplexMath.one + expNeg2GammaL);

    if (load.isOpen) {
      final zIn = ComplexMath.safeDivide(z0c, tanhGL);
      return zIn == null ? const ImpedanceValue.open() : ImpedanceValue.fromComplex(zIn);
    }
    if (load.isShort) {
      return ImpedanceValue.fromComplex(z0c * tanhGL);
    }

    final zL = load.value!;
    final num = zL + z0c * tanhGL;
    final den = z0c + zL * tanhGL;
    final ratio = ComplexMath.safeDivide(num, den);
    if (ratio == null) return const ImpedanceValue.open();
    return ImpedanceValue.fromComplex(z0c * ratio);
  }

  /// Input impedance of a short-circuited stub with characteristic impedance [stubZ0].
  static ImpedanceValue shortStubImpedance({
    required double stubZ0,
    required double betaLRad,
    double alphaL = 0.0,
  }) {
    return inputImpedance(
      load: const ImpedanceValue.short(),
      lineZ0: stubZ0,
      betaLRad: betaLRad,
      alphaL: alphaL,
    );
  }

  /// Input impedance of an open-circuited stub with characteristic impedance [stubZ0].
  static ImpedanceValue openStubImpedance({
    required double stubZ0,
    required double betaLRad,
    double alphaL = 0.0,
  }) {
    return inputImpedance(
      load: const ImpedanceValue.open(),
      lineZ0: stubZ0,
      betaLRad: betaLRad,
      alphaL: alphaL,
    );
  }

  /// Adds a shunt admittance `Y_stub` in parallel with `load`.
  static ImpedanceValue addShuntImpedance(ImpedanceValue load, ImpedanceValue shuntBranch) {
    if (load.isInvalid || shuntBranch.isInvalid) {
      return const ImpedanceValue.invalid('Invalid shunt branch.');
    }
    if (load.isShort || shuntBranch.isShort) {
      return const ImpedanceValue.short('Shorted shunt branch');
    }
    if (load.isOpen) return shuntBranch;
    if (shuntBranch.isOpen) return load;

    final yLoad = load.toAdmittance();
    final yShunt = shuntBranch.toAdmittance();
    if (!yLoad.isFinite || !yShunt.isFinite) {
      return const ImpedanceValue.short();
    }
    final yTotal = yLoad.value! + yShunt.value!;
    return ImpedanceValue.fromComplex(yTotal).toAdmittance();
  }

  /// Converts attenuation from dB/m to Np/m.
  static double dbPerMeterToNpPerMeter(double dbPerMeter) => dbPerMeter / 8.685889638065035;

  /// Converts attenuation from Np/m to dB/m.
  static double npPerMeterToDbPerMeter(double npPerMeter) => npPerMeter * 8.685889638065035;
}
