import 'dart:math' as math;
import 'network_solver.dart';

/// Component tolerance configuration for reproducible Monte Carlo simulations.
///
/// NOTE: Simulated pass percentages reflect the assumed probability distribution
/// and sample count — NOT actual manufacturing yield.
class ToleranceConfig {
  final int trials;
  final int seed;
  final double resistorTolerancePct;
  final double inductorTolerancePct;
  final double capacitorTolerancePct;
  final double lengthTolerancePct;
  final double velocityFactorTolerancePct;
  final double lineZ0TolerancePct;
  final double targetMaxVswr;

  const ToleranceConfig({
    this.trials = 500,
    this.seed = 42,
    this.resistorTolerancePct = 1.0,
    this.inductorTolerancePct = 5.0,
    this.capacitorTolerancePct = 5.0,
    this.lengthTolerancePct = 2.0,
    this.velocityFactorTolerancePct = 1.0,
    this.lineZ0TolerancePct = 2.0,
    this.targetMaxVswr = 2.0,
  });
}

class ToleranceResult {
  final int trials;
  final int seed;
  final String distributionDescription;
  final double nominalVswr;
  final double worstObservedVswr;
  final double meanVswr;
  final double stdDevVswr;
  final double p50Vswr;
  final double p95Vswr;
  final double passPercentage;
  final List<double> vswrSamples;

  const ToleranceResult({
    required this.trials,
    required this.seed,
    required this.distributionDescription,
    required this.nominalVswr,
    required this.worstObservedVswr,
    required this.meanVswr,
    required this.stdDevVswr,
    required this.p50Vswr,
    required this.p95Vswr,
    required this.passPercentage,
    required this.vswrSamples,
  });
}

class ToleranceAnalyzer {
  ToleranceAnalyzer._();

  /// Runs a reproducible seeded Monte Carlo simulation using uniform distributions
  /// over `[-tol%, +tol%]` for each configured component class.
  static ToleranceResult runMonteCarlo({
    required List<RfElementSpec> elements,
    required double frequencyHz,
    required double systemZ0,
    required ToleranceConfig config,
  }) {
    final rng = math.Random(config.seed);

    double perturb(double base, double tolPct) {
      if (tolPct <= 0 || base == 0) return base;
      final u = rng.nextDouble() * 2.0 - 1.0; // Uniform [-1, +1]
      return math.max(1e-12, base * (1.0 + u * (tolPct / 100.0)));
    }

    final nomEval = NetworkSolver.evaluate(
      elements: elements,
      frequencyHz: frequencyHz,
      systemZ0: systemZ0,
      physicalSweepMode: false,
    );
    final nominalVswr = nomEval.reflection.vswr.numericValue ?? double.infinity;

    final samples = <double>[];
    int passCount = 0;

    for (int t = 0; t < config.trials; t++) {
      final perturbed = elements.map((el) {
        switch (el.kind) {
          case RfElementKind.load:
            return el;
          case RfElementKind.seriesResistor:
          case RfElementKind.shuntResistor:
            return RfElementSpec(
              id: el.id,
              kind: el.kind,
              value: perturb(el.value, config.resistorTolerancePct),
            );
          case RfElementKind.seriesInductor:
          case RfElementKind.shuntInductor:
            return RfElementSpec(
              id: el.id,
              kind: el.kind,
              value: perturb(el.value, config.inductorTolerancePct),
            );
          case RfElementKind.seriesCapacitor:
          case RfElementKind.shuntCapacitor:
            return RfElementSpec(
              id: el.id,
              kind: el.kind,
              value: perturb(el.value, config.capacitorTolerancePct),
            );
          case RfElementKind.transmissionLine:
          case RfElementKind.shortStub:
          case RfElementKind.openStub:
            final newVf = perturb(el.velocityFactor, config.velocityFactorTolerancePct).clamp(0.01, 1.0);
            final newZ0 = perturb(el.characteristicImpedance ?? systemZ0, config.lineZ0TolerancePct);
            return RfElementSpec(
              id: el.id,
              kind: el.kind,
              value: perturb(el.value, config.lengthTolerancePct),
              velocityFactor: newVf,
              isElectricalLength: el.isElectricalLength,
              designFrequencyHz: el.designFrequencyHz,
              characteristicImpedance: newZ0,
              attenuationDbPerMeter: el.attenuationDbPerMeter,
            );
        }
      }).toList();

      final eval = NetworkSolver.evaluate(
        elements: perturbed,
        frequencyHz: frequencyHz,
        systemZ0: systemZ0,
        physicalSweepMode: false,
      );
      final vswr = eval.reflection.vswr.numericValue ?? double.infinity;
      if (vswr.isFinite) {
        samples.add(vswr);
        if (vswr <= config.targetMaxVswr) passCount++;
      }
    }

    if (samples.isEmpty) {
      return ToleranceResult(
        trials: config.trials,
        seed: config.seed,
        distributionDescription: 'Uniform [-tol%, +tol%] (seeded PRNG)',
        nominalVswr: nominalVswr,
        worstObservedVswr: double.infinity,
        meanVswr: double.infinity,
        stdDevVswr: 0.0,
        p50Vswr: double.infinity,
        p95Vswr: double.infinity,
        passPercentage: 0.0,
        vswrSamples: const [],
      );
    }

    samples.sort();
    final mean = samples.reduce((a, b) => a + b) / samples.length;
    final variance = samples.fold(0.0, (s, x) => s + (x - mean) * (x - mean)) / samples.length;
    final p50 = samples[(samples.length * 0.50).floor().clamp(0, samples.length - 1)];
    final p95 = samples[(samples.length * 0.95).floor().clamp(0, samples.length - 1)];

    return ToleranceResult(
      trials: config.trials,
      seed: config.seed,
      distributionDescription: 'Uniform [-tol%, +tol%] (seeded PRNG, seed=${config.seed})',
      nominalVswr: nominalVswr,
      worstObservedVswr: samples.last,
      meanVswr: mean,
      stdDevVswr: math.sqrt(variance),
      p50Vswr: p50,
      p95Vswr: p95,
      passPercentage: (passCount / config.trials) * 100.0,
      vswrSamples: samples,
    );
  }
}
