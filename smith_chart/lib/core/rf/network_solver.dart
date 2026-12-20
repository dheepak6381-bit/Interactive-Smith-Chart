import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'complex_math.dart';
import 'impedance.dart';
import 'power_metrics.dart';
import 'reflection.dart';
import 'transmission_line.dart';

/// Pure Dart representation of a single circuit element in a cascaded
/// one-port matching network (ordered from Load index 0 toward Source).
enum RfElementKind {
  load,
  seriesResistor,
  shuntResistor,
  seriesInductor,
  seriesCapacitor,
  shuntInductor,
  shuntCapacitor,
  transmissionLine,
  shortStub,
  openStub,
}

class RfElementSpec {
  final String id;
  final RfElementKind kind;
  final double value; // Ω, nH, pF, m, or λ (see unit/isElectricalLength)
  final double imaginaryValue; // For load X (Ω)
  final double velocityFactor; // For lines/stubs (0 < VF <= 1)
  final bool isElectricalLength; // If true, value is in λ at designFrequencyHz
  final double? designFrequencyHz; // Used to convert electrical -> physical length on sweep
  final double? characteristicImpedance; // Optional independent Z0 for line/stub
  final double attenuationDbPerMeter; // Optional loss model (dB/m)

  const RfElementSpec({
    required this.id,
    required this.kind,
    required this.value,
    this.imaginaryValue = 0.0,
    this.velocityFactor = 1.0,
    this.isElectricalLength = false,
    this.designFrequencyHz,
    this.characteristicImpedance,
    this.attenuationDbPerMeter = 0.0,
  });
}

/// Complete step-by-step evaluation result of a cascaded RF network.
class NetworkEvaluation {
  final List<ImpedanceValue> impedanceSteps;
  final List<Complex?> gammaSteps;
  final ImpedanceValue inputImpedance;
  final ImpedanceValue inputAdmittance; // Physical Y in Siemens
  final ImpedanceValue normalizedInputImpedance;
  final ImpedanceValue normalizedInputAdmittance;
  final ReflectionMetrics reflection;
  final PowerMetrics power;
  final List<String> warnings;
  final bool isValid;

  const NetworkEvaluation({
    required this.impedanceSteps,
    required this.gammaSteps,
    required this.inputImpedance,
    required this.inputAdmittance,
    required this.normalizedInputImpedance,
    required this.normalizedInputAdmittance,
    required this.reflection,
    required this.power,
    required this.warnings,
    required this.isValid,
  });
}

/// Single authoritative RF calculation engine for charts, results panels,
/// matching validation, frequency sweeps, AI tutor, and reports.
class NetworkSolver {
  NetworkSolver._();

  /// Applies a single element [el] to the current impedance [zPrev].
  ///
  /// When [physicalSweepMode] is `true` and an element has
  /// `isElectricalLength == true` with a valid [designFrequencyHz] (or
  /// [fallbackDesignFreqHz]), its electrical length is converted to physical
  /// length at the design frequency and preserved as frequency varies.
  static ImpedanceValue applyElement({
    required RfElementSpec el,
    required ImpedanceValue zPrev,
    required double frequencyHz,
    required double systemZ0,
    bool physicalSweepMode = true,
    double? fallbackDesignFreqHz,
    List<String>? warnings,
  }) {
    if (!systemZ0.isFinite || systemZ0 <= 0) {
      warnings?.add('Reference impedance Z0 must be real and positive.');
      return const ImpedanceValue.invalid('Invalid Z0');
    }
    if (!frequencyHz.isFinite || frequencyHz <= 0) {
      if (el.kind == RfElementKind.load ||
          el.kind == RfElementKind.seriesResistor ||
          el.kind == RfElementKind.shuntResistor) {
        // DC/zero-freq resistors and loads remain valid.
      } else {
        warnings?.add('Frequency must be strictly positive for reactive/distributed element "${el.id}".');
        return const ImpedanceValue.invalid('Frequency must be > 0 Hz');
      }
    }

    final omega = 2.0 * math.pi * frequencyHz;

    switch (el.kind) {
      case RfElementKind.load:
        return ImpedanceValue.fromComplex(Complex(el.value, el.imaginaryValue));

      case RfElementKind.seriesResistor:
        if (!el.value.isFinite) return const ImpedanceValue.invalid('Invalid resistance.');
        if (el.value < 0) warnings?.add('Negative series resistance (${el.value} Ω) modeled as active element.');
        if (zPrev.isOpen) return const ImpedanceValue.open();
        if (zPrev.isInvalid) return zPrev;
        return ImpedanceValue.fromComplex((zPrev.value ?? ComplexMath.zero) + Complex(el.value, 0.0));

      case RfElementKind.shuntResistor:
        if (!el.value.isFinite) return const ImpedanceValue.invalid('Invalid resistance.');
        if (el.value == 0.0) return const ImpedanceValue.short('0 Ω shunt resistor (short circuit)');
        if (el.value < 0) warnings?.add('Negative shunt resistance (${el.value} Ω) modeled as active element.');
        return TransmissionLineMath.addShuntImpedance(zPrev, ImpedanceValue.finite(Complex(el.value, 0.0)));

      case RfElementKind.seriesInductor:
        if (!el.value.isFinite || el.value < 0) {
          warnings?.add('Series inductance must be finite and non-negative.');
          return const ImpedanceValue.invalid('Invalid inductance');
        }
        if (el.value == 0.0) return zPrev; // Zero inductance = short
        if (zPrev.isOpen) return const ImpedanceValue.open();
        if (zPrev.isInvalid) return zPrev;
        final xL = omega * (el.value * 1e-9);
        return ImpedanceValue.fromComplex((zPrev.value ?? ComplexMath.zero) + Complex(0.0, xL));

      case RfElementKind.seriesCapacitor:
        if (!el.value.isFinite || el.value < 0) {
          warnings?.add('Series capacitance must be finite and non-negative.');
          return const ImpedanceValue.invalid('Invalid capacitance');
        }
        if (el.value == 0.0) return const ImpedanceValue.open('Zero series capacitance (open circuit)');
        if (zPrev.isOpen) return const ImpedanceValue.open();
        if (zPrev.isInvalid) return zPrev;
        final denom = omega * (el.value * 1e-12);
        if (denom.abs() <= RfConstants.epsilon) {
          return const ImpedanceValue.open('DC / near-zero capacitive reactance pole');
        }
        final xC = -1.0 / denom;
        return ImpedanceValue.fromComplex((zPrev.value ?? ComplexMath.zero) + Complex(0.0, xC));

      case RfElementKind.shuntInductor:
        if (!el.value.isFinite || el.value < 0) {
          warnings?.add('Shunt inductance must be finite and non-negative.');
          return const ImpedanceValue.invalid('Invalid inductance');
        }
        if (el.value == 0.0) return const ImpedanceValue.short('Zero shunt inductance (short circuit)');
        final xL = omega * (el.value * 1e-9);
        if (xL.abs() <= RfConstants.epsilon) {
          return const ImpedanceValue.short('DC / near-zero inductive reactance');
        }
        return TransmissionLineMath.addShuntImpedance(zPrev, ImpedanceValue.finite(Complex(0.0, xL)));

      case RfElementKind.shuntCapacitor:
        if (!el.value.isFinite || el.value < 0) {
          warnings?.add('Shunt capacitance must be finite and non-negative.');
          return const ImpedanceValue.invalid('Invalid capacitance');
        }
        if (el.value == 0.0) return zPrev; // Zero capacitance = open
        final denom = omega * (el.value * 1e-12);
        if (denom.abs() <= RfConstants.epsilon) return zPrev;
        final xC = -1.0 / denom;
        return TransmissionLineMath.addShuntImpedance(zPrev, ImpedanceValue.finite(Complex(0.0, xC)));

      case RfElementKind.transmissionLine:
      case RfElementKind.shortStub:
      case RfElementKind.openStub:
        final lineZ0 = el.characteristicImpedance ?? systemZ0;
        if (!lineZ0.isFinite || lineZ0 <= 0) {
          warnings?.add('Line Z0 must be real and positive.');
          return const ImpedanceValue.invalid('Invalid line Z0');
        }
        final vf = el.velocityFactor;
        if (!vf.isFinite || vf <= 0 || vf > 1.0) {
          warnings?.add('Velocity factor must be in (0, 1].');
          return const ImpedanceValue.invalid('Invalid velocity factor');
        }
        if (!el.value.isFinite || el.value < 0) {
          warnings?.add('Line/stub length must be finite and non-negative.');
          return const ImpedanceValue.invalid('Invalid line/stub length');
        }

        double betaL;
        double physicalLengthM;
        if (el.isElectricalLength) {
          final designF = el.designFrequencyHz ?? fallbackDesignFreqHz;
          if (physicalSweepMode && designF != null && designF.isFinite && designF > 0) {
            // Preserve physical length across frequency sweeps!
            physicalLengthM = TransmissionLineMath.electricalToPhysicalMeters(
                  el.value,
                  designF,
                  velocityFactor: vf,
                ) ??
                0.0;
            final beta = TransmissionLineMath.phaseConstantRadPerMeter(
              frequencyHz,
              velocityFactor: vf,
            );
            if (beta == null) return const ImpedanceValue.invalid('Invalid frequency/VF');
            betaL = beta * physicalLengthM;
          } else {
            // Constant electrical length mode (educational only)
            betaL = 2.0 * math.pi * el.value;
            physicalLengthM = TransmissionLineMath.electricalToPhysicalMeters(
                  el.value,
                  frequencyHz,
                  velocityFactor: vf,
                ) ??
                0.0;
          }
        } else {
          physicalLengthM = el.value;
          final beta = TransmissionLineMath.phaseConstantRadPerMeter(
            frequencyHz,
            velocityFactor: vf,
          );
          if (beta == null) return const ImpedanceValue.invalid('Invalid frequency/VF');
          betaL = beta * physicalLengthM;
        }

        final alphaL = TransmissionLineMath.dbPerMeterToNpPerMeter(el.attenuationDbPerMeter) * physicalLengthM;

        if (el.kind == RfElementKind.transmissionLine) {
          return TransmissionLineMath.inputImpedance(
            load: zPrev,
            lineZ0: lineZ0,
            betaLRad: betaL,
            alphaL: alphaL,
          );
        } else if (el.kind == RfElementKind.shortStub) {
          final zStub = TransmissionLineMath.shortStubImpedance(
            stubZ0: lineZ0,
            betaLRad: betaL,
            alphaL: alphaL,
          );
          return TransmissionLineMath.addShuntImpedance(zPrev, zStub);
        } else {
          final zStub = TransmissionLineMath.openStubImpedance(
            stubZ0: lineZ0,
            betaLRad: betaL,
            alphaL: alphaL,
          );
          return TransmissionLineMath.addShuntImpedance(zPrev, zStub);
        }
    }
  }

  /// Evaluates an ordered list of elements starting from load (index 0) toward source.
  static NetworkEvaluation evaluate({
    required List<RfElementSpec> elements,
    required double frequencyHz,
    required double systemZ0,
    bool physicalSweepMode = true,
    double? designFrequencyHz,
    double incidentPowerW = 1.0,
  }) {
    final warnings = <String>[];
    if (!systemZ0.isFinite || systemZ0 <= 0) {
      warnings.add('System Z0 must be real and positive.');
      return NetworkEvaluation(
        impedanceSteps: const [],
        gammaSteps: const [],
        inputImpedance: const ImpedanceValue.invalid('Invalid Z0'),
        inputAdmittance: const ImpedanceValue.invalid('Invalid Z0'),
        normalizedInputImpedance: const ImpedanceValue.invalid('Invalid Z0'),
        normalizedInputAdmittance: const ImpedanceValue.invalid('Invalid Z0'),
        reflection: ReflectionCalculator.fromGamma(null),
        power: PowerCalculator.fromGamma(null),
        warnings: warnings,
        isValid: false,
      );
    }

    if (elements.isEmpty) {
      const z = ImpedanceValue.open('No load defined');
      final g = ReflectionCalculator.impedanceToGamma(z, systemZ0);
      return NetworkEvaluation(
        impedanceSteps: const [],
        gammaSteps: const [],
        inputImpedance: z,
        inputAdmittance: z.toAdmittance(),
        normalizedInputImpedance: z.normalize(systemZ0),
        normalizedInputAdmittance: z.toNormalizedAdmittance(systemZ0),
        reflection: ReflectionCalculator.fromGamma(g),
        power: PowerCalculator.fromGamma(g, incidentPowerW: incidentPowerW),
        warnings: const ['Circuit is empty.'],
        isValid: false,
      );
    }

    final steps = <ImpedanceValue>[];
    final gSteps = <Complex?>[];
    var current = const ImpedanceValue.short();
    var valid = true;

    for (int i = 0; i < elements.length; i++) {
      current = applyElement(
        el: elements[i],
        zPrev: current,
        frequencyHz: frequencyHz,
        systemZ0: systemZ0,
        physicalSweepMode: physicalSweepMode,
        fallbackDesignFreqHz: designFrequencyHz,
        warnings: warnings,
      );
      if (current.isInvalid) valid = false;
      steps.add(current);
      gSteps.add(ReflectionCalculator.impedanceToGamma(current, systemZ0));
    }

    final gammaIn = ReflectionCalculator.impedanceToGamma(current, systemZ0);
    final ref = ReflectionCalculator.fromGamma(gammaIn);
    if (ref.warning != null) warnings.add(ref.warning!);

    return NetworkEvaluation(
      impedanceSteps: steps,
      gammaSteps: gSteps,
      inputImpedance: current,
      inputAdmittance: current.toAdmittance(),
      normalizedInputImpedance: current.normalize(systemZ0),
      normalizedInputAdmittance: current.toNormalizedAdmittance(systemZ0),
      reflection: ref,
      power: PowerCalculator.fromGamma(gammaIn, incidentPowerW: incidentPowerW),
      warnings: warnings,
      isValid: valid,
    );
  }
}
