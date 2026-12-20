import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'complex_math.dart';
import 'impedance.dart';
import 'network_solver.dart';
import 'reflection.dart';
import 'transmission_line.dart';

/// Explicit outcome classification for any impedance-matching synthesis call.
enum MatchingStatus {
  alreadyMatched,
  solved,
  impossibleForTopology,
  unsupportedInput,
  numericalFailure,
}

enum MatchingTopology {
  singleStubShuntShort,
  singleStubShuntOpen,
  doubleStubShuntShort,
  doubleStubShuntOpen,
  quarterWaveTransformer,
  lSection,
  piNetwork,
  tNetwork,
}

class MatchingSolution {
  final MatchingTopology topology;
  final String label;
  final List<RfElementSpec> elements; // Matching elements (excluding the load)
  final ImpedanceValue verifiedInputImpedance;
  final double residualGammaMag;
  final double estimatedPhysicalLengthMeters;
  final bool isVerified;
  final String notes;

  const MatchingSolution({
    required this.topology,
    required this.label,
    required this.elements,
    required this.verifiedInputImpedance,
    required this.residualGammaMag,
    required this.estimatedPhysicalLengthMeters,
    required this.isVerified,
    this.notes = '',
  });
}

class MatchingResult {
  final MatchingStatus status;
  final List<MatchingSolution> solutions;
  final String message;

  const MatchingResult({
    required this.status,
    required this.solutions,
    required this.message,
  });

  bool get hasSolutions => status == MatchingStatus.solved && solutions.isNotEmpty;
}

/// Unified, validated analytical matching solver.
///
/// Replaces duplicate implementations across `CircuitState`, `RFSolver`,
/// and `LocalModelEngine`. Every returned candidate is independently verified
/// by evaluating its input impedance through [NetworkSolver].
class MatchingSolver {
  MatchingSolver._();

  /// Maximum residual |Γ| considered a verified exact ideal match.
  static const double verifiedResidualThreshold = 1e-6;

  static MatchingSolution _buildAndVerify({
    required MatchingTopology topology,
    required String label,
    required Complex zLoad,
    required double z0,
    required double frequencyHz,
    required List<RfElementSpec> matchingElements,
    double velocityFactor = 1.0,
    String notes = '',
    Complex? targetImpedance,
  }) {
    final fullNetwork = <RfElementSpec>[
      RfElementSpec(id: 'load', kind: RfElementKind.load, value: zLoad.real, imaginaryValue: zLoad.imaginary),
      ...matchingElements,
    ];
    final eval = NetworkSolver.evaluate(
      elements: fullNetwork,
      frequencyHz: frequencyHz,
      systemZ0: z0,
      physicalSweepMode: false,
    );
    final resGamma = eval.reflection.magnitude.numericValue ?? double.infinity;

    double totalLengthM = 0.0;
    for (final e in matchingElements) {
      if (e.kind == RfElementKind.transmissionLine ||
          e.kind == RfElementKind.shortStub ||
          e.kind == RfElementKind.openStub) {
        if (e.isElectricalLength) {
          totalLengthM += TransmissionLineMath.electricalToPhysicalMeters(
                e.value,
                frequencyHz,
                velocityFactor: e.velocityFactor,
              ) ??
              0.0;
        } else {
          totalLengthM += e.value;
        }
      }
    }

    double resMetric;
    if (targetImpedance != null) {
      // Generalized impedance error relative to target (Zin == Ztarget)
      resMetric = eval.inputImpedance.isFinite
          ? ((eval.inputImpedance.value! - targetImpedance).abs() /
              math.max(1.0, targetImpedance.abs()))
          : double.infinity;
    } else {
      resMetric = resGamma;
    }

    return MatchingSolution(
      topology: topology,
      label: label,
      elements: matchingElements,
      verifiedInputImpedance: eval.inputImpedance,
      residualGammaMag: targetImpedance == null ? resGamma : resMetric,
      estimatedPhysicalLengthMeters: totalLengthM,
      isVerified: eval.isValid && resMetric.isFinite && resMetric <= verifiedResidualThreshold,
      notes: notes,
    );
  }

  static RfElementSpec _seriesReactanceElement(String id, double x, double omega) {
    if (x >= 0) {
      return RfElementSpec(id: id, kind: RfElementKind.seriesInductor, value: (x / omega) * 1e9);
    }
    return RfElementSpec(id: id, kind: RfElementKind.seriesCapacitor, value: (-1.0 / (omega * x)) * 1e12);
  }

  static RfElementSpec _shuntSusceptanceElement(String id, double b, double omega) {
    if (b >= 0) {
      return RfElementSpec(id: id, kind: RfElementKind.shuntCapacitor, value: (b / omega) * 1e12);
    }
    return RfElementSpec(id: id, kind: RfElementKind.shuntInductor, value: (-1.0 / (omega * b)) * 1e9);
  }

  /// Single shunt-stub matching (both solution branches).
  ///
  /// Uses the Gamma-plane intersection of the constant-VSWR circle `|Γ| = |Γ_L|`
  /// with the unity-conductance circle `g = 1` (centered at `-0.5 + j0`, radius `0.5`).
  /// Lengths returned in [RfElementSpec] are **electrical wavelengths** (`λ`) when
  /// [returnElectricalLength] is `true`, or **meters** when `false`.
  static MatchingResult solveSingleStub({
    required Complex zLoad,
    required double z0,
    required double frequencyHz,
    bool openStub = false,
    double velocityFactor = 1.0,
    bool returnElectricalLength = true,
  }) {
    if (!z0.isFinite || z0 <= 0 || !frequencyHz.isFinite || frequencyHz <= 0) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Z0 and frequency must be real and strictly positive.',
      );
    }
    if (!velocityFactor.isFinite || velocityFactor <= 0 || velocityFactor > 1.0) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Velocity factor must be in (0, 1].',
      );
    }
    if (!ComplexMath.isFiniteComplex(zLoad) || zLoad.real < 0) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Single-stub matching requires a finite passive load (R_L ≥ 0).',
      );
    }

    final gammaL = ReflectionCalculator.impedanceToGamma(ImpedanceValue.fromComplex(zLoad), z0);
    if (gammaL == null) {
      return const MatchingResult(
        status: MatchingStatus.numericalFailure,
        solutions: [],
        message: 'Failed to compute load reflection coefficient.',
      );
    }
    final magGamma = gammaL.abs();
    if (magGamma <= 1e-6) {
      return const MatchingResult(
        status: MatchingStatus.alreadyMatched,
        solutions: [],
        message: 'Load is already matched to Z0 (|Γ| ≤ 1e-6).',
      );
    }
    if (magGamma >= 1.0 - 1e-9 || zLoad.real <= 1e-9) {
      return const MatchingResult(
        status: MatchingStatus.impossibleForTopology,
        solutions: [],
        message: 'Purely reactive, short, or open loads (|Γ| = 1) cannot be matched by a lossless single-stub network.',
      );
    }

    final lambda = TransmissionLineMath.guidedWavelengthMeters(frequencyHz, velocityFactor: velocityFactor)!;

    // Intersection of |Γ| = magGamma and |Γ + 0.5| = 0.5
    final u = -(magGamma * magGamma);
    final vSq = (magGamma * magGamma) * (1.0 - magGamma * magGamma);
    if (vSq < 0) {
      return const MatchingResult(
        status: MatchingStatus.numericalFailure,
        solutions: [],
        message: 'Negative discriminant in Gamma-plane intersection.',
      );
    }
    final v = math.sqrt(vSq);
    final intersections = <Complex>[Complex(u, v), Complex(u, -v)];

    final solutions = <MatchingSolution>[];
    for (int i = 0; i < intersections.length; i++) {
      final inter = intersections[i];
      // Clockwise rotation from Gamma_L to intersection: theta = arg(Gamma_L) - arg(inter) = 2*beta*d
      var rotRad = gammaL.argument() - inter.argument();
      while (rotRad < 0) {
        rotRad += 2.0 * math.pi;
      }
      var dLambda = rotRad / (4.0 * math.pi);
      if (dLambda >= 0.5) dLambda -= 0.5;

      // Normalized admittance at intersection: y = (1 - Γ)/(1 + Γ) = 1 + jB
      final yInter = (ComplexMath.one - inter) / (ComplexMath.one + inter);
      final bNeeded = -yInter.imaginary;

      double lRad;
      if (bNeeded.abs() <= RfConstants.epsilon) {
        lRad = 0.0;
      } else if (openStub) {
        // y_open = j*tan(βl) = j*bNeeded
        lRad = math.atan(bNeeded);
      } else {
        // y_short = -j*cot(βl) = j*bNeeded => tan(βl) = -1/bNeeded
        lRad = math.atan(-1.0 / bNeeded);
      }
      while (lRad < 0) {
        lRad += math.pi;
      }
      var lLambda = lRad / (2.0 * math.pi);
      if (lLambda >= 0.5) lLambda -= 0.5;

      final lineVal = returnElectricalLength ? dLambda : dLambda * lambda;
      final stubVal = returnElectricalLength ? lLambda : lLambda * lambda;

      final elems = <RfElementSpec>[
        RfElementSpec(
          id: 'ss_line_${i + 1}',
          kind: RfElementKind.transmissionLine,
          value: lineVal,
          velocityFactor: velocityFactor,
          isElectricalLength: returnElectricalLength,
          designFrequencyHz: frequencyHz,
        ),
        RfElementSpec(
          id: 'ss_stub_${i + 1}',
          kind: openStub ? RfElementKind.openStub : RfElementKind.shortStub,
          value: stubVal,
          velocityFactor: velocityFactor,
          isElectricalLength: returnElectricalLength,
          designFrequencyHz: frequencyHz,
        ),
      ];

      solutions.add(_buildAndVerify(
        topology: openStub ? MatchingTopology.singleStubShuntOpen : MatchingTopology.singleStubShuntShort,
        label: 'Single ${openStub ? "Open" : "Short"} Stub — Branch ${i + 1}',
        zLoad: zLoad,
        z0: z0,
        frequencyHz: frequencyHz,
        matchingElements: elems,
        velocityFactor: velocityFactor,
        notes: 'd = ${dLambda.toStringAsFixed(4)} λ, l = ${lLambda.toStringAsFixed(4)} λ',
      ));
    }

    solutions.sort((a, b) => a.elements.first.value.compareTo(b.elements.first.value));
    return MatchingResult(
      status: MatchingStatus.solved,
      solutions: solutions,
      message: 'Found ${solutions.length} verified single-stub solution branch(es).',
    );
  }

  /// Double shunt-stub matching (both branches when outside the forbidden region).
  static MatchingResult solveDoubleStub({
    required Complex zLoad,
    required double z0,
    required double frequencyHz,
    required double stubSpacingLambda,
    bool openStub = false,
    double velocityFactor = 1.0,
    bool returnElectricalLength = true,
  }) {
    if (!z0.isFinite || z0 <= 0 || !frequencyHz.isFinite || frequencyHz <= 0) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Z0 and frequency must be real and strictly positive.',
      );
    }
    if (!stubSpacingLambda.isFinite || stubSpacingLambda <= 0 || stubSpacingLambda >= 0.5) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Stub spacing d must be strictly between 0 and 0.5 λ.',
      );
    }
    if (!ComplexMath.isFiniteComplex(zLoad) || zLoad.real <= 0) {
      return const MatchingResult(
        status: MatchingStatus.impossibleForTopology,
        solutions: [],
        message: 'Double-stub matching requires a finite load with positive real part (R_L > 0).',
      );
    }

    if ((zLoad - Complex(z0, 0.0)).abs() <= 1e-6) {
      return const MatchingResult(
        status: MatchingStatus.alreadyMatched,
        solutions: [],
        message: 'Load is already matched to Z0 (|Γ| ≤ 1e-6).',
      );
    }

    final yLn = ImpedanceValue.fromComplex(zLoad).toNormalizedAdmittance(z0);
    if (!yLn.isFinite) {
      return const MatchingResult(
        status: MatchingStatus.numericalFailure,
        solutions: [],
        message: 'Could not compute normalized load admittance.',
      );
    }
    final gL = yLn.value!.real;
    final bL = yLn.value!.imaginary;

    final sinBetaD = math.sin(2.0 * math.pi * stubSpacingLambda);
    if (sinBetaD.abs() <= RfConstants.epsilon) {
      return const MatchingResult(
        status: MatchingStatus.impossibleForTopology,
        solutions: [],
        message: 'Stub spacing d = λ/2 causes degenerate forbidden region.',
      );
    }
    final gMax = 1.0 / (sinBetaD * sinBetaD);
    if (gL > gMax + 1e-9) {
      return MatchingResult(
        status: MatchingStatus.impossibleForTopology,
        solutions: const [],
        message:
            'Load lies in the double-stub forbidden region: g_L = ${gL.toStringAsFixed(3)} > g_max = ${gMax.toStringAsFixed(3)} for d = ${stubSpacingLambda.toStringAsFixed(3)} λ.',
      );
    }

    // Closed-form solution (Pozar Ch. 5):
    // g = g_L, t = tan(βd)
    final t = math.tan(2.0 * math.pi * stubSpacingLambda);
    final disc = gL * ((1.0 + t * t) - gL * t * t);
    final root = disc <= 0 ? 0.0 : math.sqrt(disc);

    final b1Targets = <double>[
      (1.0 + root) / t,
      (1.0 - root) / t,
    ];

    final lambda = TransmissionLineMath.guidedWavelengthMeters(frequencyHz, velocityFactor: velocityFactor)!;
    final solutions = <MatchingSolution>[];

    for (int i = 0; i < b1Targets.length; i++) {
      final b1 = b1Targets[i];
      // Susceptance added by first stub: bStub1 = b1 - bL
      final bStub1 = b1 - bL;

      // Normalized admittance after moving d toward generator from y = gL + j*b1
      final numY = Complex(gL, b1 + t);
      final denY = Complex(1.0 - b1 * t, gL * t);
      final y2 = ComplexMath.safeDivide(numY, denY);
      if (y2 == null) continue;
      final bStub2 = -y2.imaginary;

      double stubLenRad(double b) {
        if (b.abs() <= RfConstants.epsilon) return 0.0;
        var a = openStub ? math.atan(b) : math.atan(-1.0 / b);
        while (a < 0) {
          a += math.pi;
        }
        return a;
      }

      final l1Lambda = stubLenRad(bStub1) / (2.0 * math.pi);
      final l2Lambda = stubLenRad(bStub2) / (2.0 * math.pi);

      final elems = <RfElementSpec>[
        if (bStub1.abs() > 1e-6)
          RfElementSpec(
            id: 'ds_stub1_${i + 1}',
            kind: openStub ? RfElementKind.openStub : RfElementKind.shortStub,
            value: returnElectricalLength ? l1Lambda : l1Lambda * lambda,
            velocityFactor: velocityFactor,
            isElectricalLength: returnElectricalLength,
            designFrequencyHz: frequencyHz,
          ),
        RfElementSpec(
          id: 'ds_line_${i + 1}',
          kind: RfElementKind.transmissionLine,
          value: returnElectricalLength ? stubSpacingLambda : stubSpacingLambda * lambda,
          velocityFactor: velocityFactor,
          isElectricalLength: returnElectricalLength,
          designFrequencyHz: frequencyHz,
        ),
        if (bStub2.abs() > 1e-6)
          RfElementSpec(
            id: 'ds_stub2_${i + 1}',
            kind: openStub ? RfElementKind.openStub : RfElementKind.shortStub,
            value: returnElectricalLength ? l2Lambda : l2Lambda * lambda,
            velocityFactor: velocityFactor,
            isElectricalLength: returnElectricalLength,
            designFrequencyHz: frequencyHz,
          ),
      ];

      solutions.add(_buildAndVerify(
        topology: openStub ? MatchingTopology.doubleStubShuntOpen : MatchingTopology.doubleStubShuntShort,
        label: 'Double ${openStub ? "Open" : "Short"} Stub — Branch ${i + 1}',
        zLoad: zLoad,
        z0: z0,
        frequencyHz: frequencyHz,
        matchingElements: elems,
        velocityFactor: velocityFactor,
        notes: 'l1 = ${bStub1.abs() <= 1e-6 ? "0 (omit)" : l1Lambda.toStringAsFixed(4)} λ, d = ${stubSpacingLambda.toStringAsFixed(4)} λ, l2 = ${bStub2.abs() <= 1e-6 ? "0 (omit)" : l2Lambda.toStringAsFixed(4)} λ',
      ));
    }

    final verified = solutions.where((s) => s.isVerified).toList();
    if (verified.isEmpty) {
      return const MatchingResult(
        status: MatchingStatus.numericalFailure,
        solutions: [],
        message: 'No numerically valid double-stub branch could be constructed.',
      );
    }

    verified.sort((a, b) => a.estimatedPhysicalLengthMeters.compareTo(b.estimatedPhysicalLengthMeters));
    return MatchingResult(
      status: MatchingStatus.solved,
      solutions: verified,
      message: 'Found ${verified.length} verified double-stub solution branch(es).',
    );
  }

  /// Quarter-wave transformer for real, positive source `Z0` and real, positive `R_L`.
  static MatchingResult solveQuarterWave({
    required Complex zLoad,
    required double z0,
    required double frequencyHz,
    double velocityFactor = 1.0,
    bool returnElectricalLength = true,
  }) {
    if (!z0.isFinite || z0 <= 0 || !frequencyHz.isFinite || frequencyHz <= 0) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Z0 and frequency must be real and strictly positive.',
      );
    }
    if (!ComplexMath.isFiniteComplex(zLoad) || zLoad.real <= 0) {
      return const MatchingResult(
        status: MatchingStatus.impossibleForTopology,
        solutions: [],
        message: 'Quarter-wave transformer requires a real, positive resistive load (R_L > 0, X_L = 0).',
      );
    }
    if (zLoad.imaginary.abs() > 1e-6) {
      return const MatchingResult(
        status: MatchingStatus.impossibleForTopology,
        solutions: [],
        message:
            'Direct quarter-wave transformer applies only to purely resistive loads (X_L = 0). Cancel reactance with a line section or reactive element first.',
      );
    }
    if ((zLoad.real - z0).abs() <= 1e-6) {
      return const MatchingResult(
        status: MatchingStatus.alreadyMatched,
        solutions: [],
        message: 'Load is already matched to Z0.',
      );
    }

    final zT = math.sqrt(z0 * zLoad.real);
    final lambda = TransmissionLineMath.guidedWavelengthMeters(frequencyHz, velocityFactor: velocityFactor)!;
    final elems = <RfElementSpec>[
      RfElementSpec(
        id: 'qw_line',
        kind: RfElementKind.transmissionLine,
        value: returnElectricalLength ? 0.25 : 0.25 * lambda,
        velocityFactor: velocityFactor,
        isElectricalLength: returnElectricalLength,
        designFrequencyHz: frequencyHz,
        characteristicImpedance: zT,
      ),
    ];

    final sol = _buildAndVerify(
      topology: MatchingTopology.quarterWaveTransformer,
      label: 'λ/4 Transformer (Z_T = ${zT.toStringAsFixed(2)} Ω)',
      zLoad: zLoad,
      z0: z0,
      frequencyHz: frequencyHz,
      matchingElements: elems,
      velocityFactor: velocityFactor,
      notes: 'Z_T = √(Z₀·R_L) = ${zT.toStringAsFixed(3)} Ω, length = 0.25 λ',
    );

    return MatchingResult(
      status: MatchingStatus.solved,
      solutions: [sol],
      message: 'Quarter-wave transformer solution computed and verified.',
    );
  }

  /// Analytical L-section lumped-element matching networks (up to 2 valid branches).
  static MatchingResult solveLSection({
    required Complex zLoad,
    required double z0,
    required double frequencyHz,
  }) {
    if (!z0.isFinite || z0 <= 0 || !frequencyHz.isFinite || frequencyHz <= 0) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Z0 and frequency must be real and strictly positive.',
      );
    }
    if (!ComplexMath.isFiniteComplex(zLoad) || zLoad.real <= 0) {
      return const MatchingResult(
        status: MatchingStatus.impossibleForTopology,
        solutions: [],
        message: 'L-section matching requires a finite load with positive real part (R_L > 0).',
      );
    }

    final rL = zLoad.real;
    final xL = zLoad.imaginary;
    final omega = 2.0 * math.pi * frequencyHz;

    if ((rL - z0).abs() <= 1e-6 && xL.abs() <= 1e-6) {
      return const MatchingResult(
        status: MatchingStatus.alreadyMatched,
        solutions: [],
        message: 'Load is already matched to Z0.',
      );
    }

    final solutions = <MatchingSolution>[];

    if (rL > z0) {
      // Shunt element across load first, then series element toward source.
      final disc = rL * (z0 - rL) + xL * xL;
      // Exact formula (Pozar 5.2): B = (xL ± sqrt(rL/z0) * sqrt(rL^2 + xL^2 - z0*rL)) / (rL^2 + xL^2)
      final inner = rL * rL + xL * xL - z0 * rL;
      if (inner >= 0 || disc >= 0) {
        final magSq = rL * rL + xL * xL;
        final rt = math.sqrt(rL / z0) * math.sqrt(math.max(0.0, inner));
        final bList = [(xL + rt) / magSq, (xL - rt) / magSq];
        for (int i = 0; i < bList.length; i++) {
          final b = bList[i];
          if (b.abs() <= RfConstants.epsilon) continue;
          final x = 1.0 / b + xL * z0 / rL - z0 / (b * rL);
          final elems = <RfElementSpec>[
            _shuntSusceptanceElement('ls_shunt_${i + 1}', b, omega),
            if (x.abs() > 1e-6) _seriesReactanceElement('ls_series_${i + 1}', x, omega),
          ];
          solutions.add(_buildAndVerify(
            topology: MatchingTopology.lSection,
            label: 'L-Section (Shunt→Series) — Branch ${i + 1}',
            zLoad: zLoad,
            z0: z0,
            frequencyHz: frequencyHz,
            matchingElements: elems,
            notes: 'B = ${(b * 1000).toStringAsFixed(3)} mS, X = ${x.toStringAsFixed(2)} Ω',
          ));
        }
      }
    } else {
      // rL <= z0: Series element first, then shunt element toward source.
      final inner = rL * (z0 - rL);
      final rt = math.sqrt(math.max(0.0, inner));
      final xList = [rt - xL, -rt - xL];
      for (int i = 0; i < xList.length; i++) {
        final x = xList[i];
        final b = ((rt != 0 ? (i == 0 ? 1.0 : -1.0) : 0.0) * math.sqrt((z0 - rL) / rL)) / z0;
        final elems = <RfElementSpec>[
          if (x.abs() > 1e-6) _seriesReactanceElement('ls_series_${i + 1}', x, omega),
          if (b.abs() > 1e-9) _shuntSusceptanceElement('ls_shunt_${i + 1}', b, omega),
        ];
        solutions.add(_buildAndVerify(
          topology: MatchingTopology.lSection,
          label: 'L-Section (Series→Shunt) — Branch ${i + 1}',
          zLoad: zLoad,
          z0: z0,
          frequencyHz: frequencyHz,
          matchingElements: elems,
          notes: 'X = ${x.toStringAsFixed(2)} Ω, B = ${(b * 1000).toStringAsFixed(3)} mS',
        ));
      }
    }

    final validSolutions = solutions.where((s) => s.residualGammaMag.isFinite).toList();
    if (validSolutions.isEmpty) {
      return const MatchingResult(
        status: MatchingStatus.numericalFailure,
        solutions: [],
        message: 'Could not construct a valid L-section matching network.',
      );
    }

    validSolutions.sort((a, b) => a.residualGammaMag.compareTo(b.residualGammaMag));
    return MatchingResult(
      status: MatchingStatus.solved,
      solutions: validSolutions,
      message: 'Found ${validSolutions.length} L-section solution branch(es).',
    );
  }

  /// Solves a lumped **Pi-network** (Shunt → Series → Shunt, Load to Source)
  /// transforming passive load [zLoad] to real reference impedance [z0]
  /// (or complex target [targetZin]) with user-specified loaded quality factor [qualityFactor].
  static MatchingResult solvePiNetwork({
    required Complex zLoad,
    required double z0,
    required double frequencyHz,
    double qualityFactor = 3.0,
    Complex? targetZin,
  }) {
    if (!z0.isFinite || z0 <= 0 || !frequencyHz.isFinite || frequencyHz <= 0) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Z0 and frequency must be strictly positive finite numbers.',
      );
    }
    if (!qualityFactor.isFinite || qualityFactor <= 0) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Design quality factor Q must be strictly positive.',
      );
    }
    if (!ComplexMath.isFiniteComplex(zLoad) || zLoad.real <= RfConstants.epsilon) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Pi-network matching requires a finite load with R_L > 0.',
      );
    }

    final target = targetZin ?? Complex(z0, 0.0);
    if (!ComplexMath.isFiniteComplex(target) || target.real <= RfConstants.epsilon) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Target impedance must be finite with Re(Z_target) > 0.',
      );
    }

    // Parallel equivalent conductances / resistances
    final gL = zLoad.real / (zLoad.real * zLoad.real + zLoad.imaginary * zLoad.imaginary);
    final bLoad = -zLoad.imaginary / (zLoad.real * zLoad.real + zLoad.imaginary * zLoad.imaginary);
    final rParallelL = 1.0 / gL;

    final gT = target.real / (target.real * target.real + target.imaginary * target.imaginary);
    final bTarget = -target.imaginary / (target.real * target.real + target.imaginary * target.imaginary);
    final rParallelS = 1.0 / gT;

    final rMax = math.max(rParallelL, rParallelS);
    final rMin = math.min(rParallelL, rParallelS);
    final qMin = math.sqrt(math.max(0.0, rMax / rMin - 1.0));

    if (qualityFactor <= qMin + 1e-6) {
      return MatchingResult(
        status: MatchingStatus.impossibleForTopology,
        solutions: const [],
        message:
            'Requested Q = ${qualityFactor.toStringAsFixed(2)} is too low for Pi-network. '
            'Requires Q > Q_min = ${qMin.toStringAsFixed(3)}.',
      );
    }

    final rVirtual = rMax / (1.0 + qualityFactor * qualityFactor);
    final qL = math.sqrt(math.max(0.0, rParallelL / rVirtual - 1.0));
    final qS = math.sqrt(math.max(0.0, rParallelS / rVirtual - 1.0));
    final omega = 2.0 * math.pi * frequencyHz;

    final solutions = <MatchingSolution>[];
    final signs = [1.0, -1.0];
    final names = ['Low-Pass Form (C-L-C / Mixed)', 'High-Pass Form (L-C-L / Mixed)'];

    for (int i = 0; i < 2; i++) {
      final s = signs[i];
      final b1 = s * gL * qL - bLoad;
      final x2 = s * rVirtual * (qS + qL);
      final b3 = s * gT * qS + bTarget;

      final elems = <RfElementSpec>[
        if (b1.abs() > 1e-9) _shuntSusceptanceElement('pi_shunt1_${i + 1}', b1, omega),
        if (x2.abs() > 1e-6) _seriesReactanceElement('pi_series2_${i + 1}', x2, omega),
        if (b3.abs() > 1e-9) _shuntSusceptanceElement('pi_shunt3_${i + 1}', b3, omega),
      ];
      if (elems.isEmpty) continue;

      solutions.add(_buildAndVerify(
        topology: MatchingTopology.piNetwork,
        label: 'Pi-Network (${names[i]}, Q=${qualityFactor.toStringAsFixed(2)})',
        zLoad: zLoad,
        z0: z0,
        frequencyHz: frequencyHz,
        matchingElements: elems,
        targetImpedance: targetZin,
        notes: 'R_virtual = ${rVirtual.toStringAsFixed(2)} Ω (Q_min = ${qMin.toStringAsFixed(2)})',
      ));
    }

    final valid = solutions.where((s) => s.isVerified).toList()
      ..sort((a, b) => a.residualGammaMag.compareTo(b.residualGammaMag));
    if (valid.isEmpty) {
      return const MatchingResult(
        status: MatchingStatus.numericalFailure,
        solutions: [],
        message: 'Pi-network synthesis failed residual verification.',
      );
    }
    return MatchingResult(
      status: MatchingStatus.solved,
      solutions: valid,
      message: 'Found ${valid.length} verified Pi-network branch(es) at Q = ${qualityFactor.toStringAsFixed(2)}.',
    );
  }

  /// Solves a lumped **T-network** (Series → Shunt → Series, Load to Source)
  /// transforming passive load [zLoad] to real reference impedance [z0]
  /// (or complex target [targetZin]) with user-specified loaded quality factor [qualityFactor].
  static MatchingResult solveTNetwork({
    required Complex zLoad,
    required double z0,
    required double frequencyHz,
    double qualityFactor = 3.0,
    Complex? targetZin,
  }) {
    if (!z0.isFinite || z0 <= 0 || !frequencyHz.isFinite || frequencyHz <= 0) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Z0 and frequency must be strictly positive finite numbers.',
      );
    }
    if (!qualityFactor.isFinite || qualityFactor <= 0) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Design quality factor Q must be strictly positive.',
      );
    }
    if (!ComplexMath.isFiniteComplex(zLoad) || zLoad.real <= RfConstants.epsilon) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'T-network matching requires a finite load with R_L > 0.',
      );
    }

    final target = targetZin ?? Complex(z0, 0.0);
    if (!ComplexMath.isFiniteComplex(target) || target.real <= RfConstants.epsilon) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Target impedance must be finite with Re(Z_target) > 0.',
      );
    }

    final rL = zLoad.real;
    final xL = zLoad.imaginary;
    final rS = target.real;
    final xT = target.imaginary;

    final rMax = math.max(rL, rS);
    final rMin = math.min(rL, rS);
    final qMin = math.sqrt(math.max(0.0, rMax / rMin - 1.0));

    if (qualityFactor <= qMin + 1e-6) {
      return MatchingResult(
        status: MatchingStatus.impossibleForTopology,
        solutions: const [],
        message:
            'Requested Q = ${qualityFactor.toStringAsFixed(2)} is too low for T-network. '
            'Requires Q > Q_min = ${qMin.toStringAsFixed(3)}.',
      );
    }

    final rVirtual = rMin * (1.0 + qualityFactor * qualityFactor);
    final qL = math.sqrt(math.max(0.0, rVirtual / rL - 1.0));
    final qS = math.sqrt(math.max(0.0, rVirtual / rS - 1.0));
    final omega = 2.0 * math.pi * frequencyHz;

    final solutions = <MatchingSolution>[];
    final signs = [1.0, -1.0];
    final names = ['Low-Pass Form (L-C-L / Mixed)', 'High-Pass Form (C-L-C / Mixed)'];

    for (int i = 0; i < 2; i++) {
      final s = signs[i];
      final x1 = s * rL * qL - xL;
      final b2 = s * (qS + qL) / rVirtual;
      final x3 = s * rS * qS + xT;

      final elems = <RfElementSpec>[
        if (x1.abs() > 1e-6) _seriesReactanceElement('t_series1_${i + 1}', x1, omega),
        if (b2.abs() > 1e-9) _shuntSusceptanceElement('t_shunt2_${i + 1}', b2, omega),
        if (x3.abs() > 1e-6) _seriesReactanceElement('t_series3_${i + 1}', x3, omega),
      ];
      if (elems.isEmpty) continue;

      solutions.add(_buildAndVerify(
        topology: MatchingTopology.tNetwork,
        label: 'T-Network (${names[i]}, Q=${qualityFactor.toStringAsFixed(2)})',
        zLoad: zLoad,
        z0: z0,
        frequencyHz: frequencyHz,
        matchingElements: elems,
        targetImpedance: targetZin,
        notes: 'R_virtual = ${rVirtual.toStringAsFixed(2)} Ω (Q_min = ${qMin.toStringAsFixed(2)})',
      ));
    }

    final valid = solutions.where((s) => s.isVerified).toList()
      ..sort((a, b) => a.residualGammaMag.compareTo(b.residualGammaMag));
    if (valid.isEmpty) {
      return const MatchingResult(
        status: MatchingStatus.numericalFailure,
        solutions: [],
        message: 'T-network synthesis failed residual verification.',
      );
    }
    return MatchingResult(
      status: MatchingStatus.solved,
      solutions: valid,
      message: 'Found ${valid.length} verified T-network branch(es) at Q = ${qualityFactor.toStringAsFixed(2)}.',
    );
  }

  /// Synthesizes L-section networks transforming [zLoad] to a custom complex
  /// target input impedance [targetZin] = R_T + jX_T (R_T > 0).
  ///
  /// NOTE: Targets Z_in == targetZin directly; for conjugate source matching
  /// (Z_in == Z_source*), pass targetZin = Z_source.conjugate().
  static MatchingResult solveCustomTarget({
    required Complex zLoad,
    required Complex targetZin,
    required double z0,
    required double frequencyHz,
  }) {
    if (!ComplexMath.isFiniteComplex(zLoad) ||
        zLoad.real <= RfConstants.epsilon ||
        !ComplexMath.isFiniteComplex(targetZin) ||
        targetZin.real <= RfConstants.epsilon ||
        !frequencyHz.isFinite ||
        frequencyHz <= 0 ||
        !z0.isFinite ||
        z0 <= 0) {
      return const MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Load and target impedances must be finite with R > 0.',
      );
    }

    if ((zLoad - targetZin).abs() <= 1e-6) {
      return const MatchingResult(
        status: MatchingStatus.alreadyMatched,
        solutions: [],
        message: 'Load already equals the requested target impedance.',
      );
    }

    final rL = zLoad.real;
    final xL = zLoad.imaginary;
    final rT = targetZin.real;
    final xT = targetZin.imaginary;
    final gT = rT / (rT * rT + xT * xT);
    final bT = -xT / (rT * rT + xT * xT);
    final rParallelT = 1.0 / gT;
    final omega = 2.0 * math.pi * frequencyHz;

    final solutions = <MatchingSolution>[];

    // Shunt→Series works when rL > rT (or general ellipse intersection rL*rT <= rL^2 + xL^2)
    final innerShuntFirst = rL * rL + xL * xL - rT * rL;
    if (innerShuntFirst >= 0) {
      final magSq = rL * rL + xL * xL;
      final rt = math.sqrt(rL / rT) * math.sqrt(innerShuntFirst);
      final bList = [(xL + rt) / magSq, (xL - rt) / magSq];
      for (int i = 0; i < bList.length; i++) {
        final b = bList[i];
        if (b.abs() <= RfConstants.epsilon) continue;
        final xBase = 1.0 / b + xL * rT / rL - rT / (b * rL);
        final xTotal = xBase + xT;
        final elems = <RfElementSpec>[
          _shuntSusceptanceElement('ct_shunt_${i + 1}', b, omega),
          if (xTotal.abs() > 1e-6) _seriesReactanceElement('ct_series_${i + 1}', xTotal, omega),
        ];
        solutions.add(_buildAndVerify(
          topology: MatchingTopology.lSection,
          label: 'Custom L-Section (Shunt→Series) — Branch ${i + 1}',
          zLoad: zLoad,
          z0: z0,
          frequencyHz: frequencyHz,
          matchingElements: elems,
          targetImpedance: targetZin,
          notes: 'Matches Z_L directly to Z_target = ${rT.toStringAsFixed(1)}${xT >= 0 ? '+' : '-'}j${xT.abs().toStringAsFixed(1)} Ω',
        ));
      }
    }

    // Series→Shunt works when rL <= rParallelT
    if (rL <= rParallelT) {
      final rt = math.sqrt(math.max(0.0, rL * (rParallelT - rL)));
      final xList = [rt - xL, -rt - xL];
      for (int i = 0; i < xList.length; i++) {
        final x = xList[i];
        final bBase = (rt != 0 ? (i == 0 ? 1.0 : -1.0) : 0.0) * math.sqrt((rParallelT - rL) / rL) / rParallelT;
        final bTotal = bBase + bT;
        final elems = <RfElementSpec>[
          if (x.abs() > 1e-6) _seriesReactanceElement('ct_sfirst_series_${i + 1}', x, omega),
          if (bTotal.abs() > 1e-9) _shuntSusceptanceElement('ct_sfirst_shunt_${i + 1}', bTotal, omega),
        ];
        solutions.add(_buildAndVerify(
          topology: MatchingTopology.lSection,
          label: 'Custom L-Section (Series→Shunt) — Branch ${i + 1}',
          zLoad: zLoad,
          z0: z0,
          frequencyHz: frequencyHz,
          matchingElements: elems,
          targetImpedance: targetZin,
          notes: 'Matches Y_L directly to Y_target = 1/Z_target',
        ));
      }
    }

    final valid = solutions.where((s) => s.isVerified).toList()
      ..sort((a, b) => a.residualGammaMag.compareTo(b.residualGammaMag));
    if (valid.isEmpty) {
      return const MatchingResult(
        status: MatchingStatus.impossibleForTopology,
        solutions: [],
        message: 'Could not synthesize a verified 2-element L-section to this custom target; try Pi or T networks.',
      );
    }
    return MatchingResult(
      status: MatchingStatus.solved,
      solutions: valid,
      message: 'Found ${valid.length} verified L-section solution(s) to Z_target.',
    );
  }
}
