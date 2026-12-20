import 'package:complex/complex.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/models/circuit_element.dart';

/// Analytical Impedance Matching facade delegating to the unified [MatchingSolver].
class RFSolver {
  /// Solves for Single Shunt-Stub Matching.
  /// Returns a list of solutions. Each solution is `[TransmissionLine, Stub]`
  /// with lengths in **wavelengths** (`isElectricalLength: true`) by default
  /// or **meters** when [returnElectricalLength] is `false`.
  static List<List<CircuitElement>> solveSingleStub(
    Complex zLoad,
    double zo,
    double frequency, {
    bool openStub = false,
    double velocityFactor = 1.0,
    bool returnElectricalLength = true,
  }) {
    final result = MatchingSolver.solveSingleStub(
      zLoad: zLoad,
      z0: zo,
      frequencyHz: frequency,
      openStub: openStub,
      velocityFactor: velocityFactor,
      returnElectricalLength: returnElectricalLength,
    );
    if (!result.hasSolutions) return [];
    return result.solutions.map((s) => s.elements.map(circuitElementFromSpec).toList()).toList();
  }

  /// Solves for Double Shunt-Stub Matching.
  /// Returns a list of solutions. Each solution is `[Stub1, TransmissionLine, Stub2]`.
  static List<List<CircuitElement>> solveDoubleStub(
    Complex zLoad,
    double zo,
    double frequency,
    double stubSpacingLambda, {
    bool openStub = false,
    double velocityFactor = 1.0,
    bool returnElectricalLength = true,
  }) {
    final result = MatchingSolver.solveDoubleStub(
      zLoad: zLoad,
      z0: zo,
      frequencyHz: frequency,
      stubSpacingLambda: stubSpacingLambda,
      openStub: openStub,
      velocityFactor: velocityFactor,
      returnElectricalLength: returnElectricalLength,
    );
    if (!result.hasSolutions) return [];
    return result.solutions.map((s) => s.elements.map(circuitElementFromSpec).toList()).toList();
  }
}
