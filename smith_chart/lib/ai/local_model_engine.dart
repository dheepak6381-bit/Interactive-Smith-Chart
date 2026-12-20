import 'package:complex/complex.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/models/circuit_element.dart';

/// Deterministic Offline Analytical Matching Engine.
///
/// NOTE: This class wraps the exact analytical [MatchingSolver] and does NOT
/// use a trained MLP or neural network.
class LocalModelEngine {
  /// Solves for matching components using the unified analytical [MatchingSolver].
  /// Returns an empty list (never a misleading zero-length fallback circuit)
  /// when the load is already matched, unmatchable by the chosen topology, or invalid.
  static List<CircuitElement> solveForLoad(
    Complex zL,
    double zo,
    double frequency, {
    bool isDoubleStub = false,
    double doubleStubSpacing = 0.125,
    bool openStub = false,
    double velocityFactor = 1.0,
  }) {
    final result = solveWithStatus(
      zL,
      zo,
      frequency,
      isDoubleStub: isDoubleStub,
      doubleStubSpacing: doubleStubSpacing,
      openStub: openStub,
      velocityFactor: velocityFactor,
    );
    if (!result.hasSolutions) return [];
    return result.solutions.first.elements.map(circuitElementFromSpec).toList();
  }

  /// Returns full structured [MatchingResult] including status, residuals,
  /// and all distinct valid solution branches.
  static MatchingResult solveWithStatus(
    Complex zL,
    double zo,
    double frequency, {
    bool isDoubleStub = false,
    double doubleStubSpacing = 0.125,
    bool openStub = false,
    double velocityFactor = 1.0,
  }) {
    if (isDoubleStub) {
      return MatchingSolver.solveDoubleStub(
        zLoad: zL,
        z0: zo,
        frequencyHz: frequency,
        stubSpacingLambda: doubleStubSpacing,
        openStub: openStub,
        velocityFactor: velocityFactor,
        returnElectricalLength: true,
      );
    }
    return MatchingSolver.solveSingleStub(
      zLoad: zL,
      z0: zo,
      frequencyHz: frequency,
      openStub: openStub,
      velocityFactor: velocityFactor,
      returnElectricalLength: true,
    );
  }

  static String getReasoning(Complex zL, {bool isDoubleStub = false}) {
    if (isDoubleStub) {
      return "Using the **exact analytical double-stub matching solver** (Gamma-plane intersection method, not a neural network), "
          "candidate stub lengths were calculated for load **${ComplexMath.formatRect(zL, decimals: 2, unit: 'Ω')}**.\n\n"
          "The first stub moves the load admittance onto the rotated `g = 1` auxiliary circle, "
          "and the second stub cancels the remaining susceptance at the generator plane. "
          "Each returned branch is re-evaluated through the core `NetworkSolver`.";
    }
    return "Using the **exact analytical single-stub matching solver** (Gamma-plane intersection method, not a neural network), "
        "candidate solutions were calculated for load **${ComplexMath.formatRect(zL, decimals: 2, unit: 'Ω')}**.\n\n"
        "The transmission-line section rotates the load along a constant-VSWR circle onto the `g = 1` circle, "
        "and the shunt stub cancels the remaining susceptance. "
        "Each returned branch is re-evaluated through the core `NetworkSolver`.";
  }
}
