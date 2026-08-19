import 'package:complex/complex.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/ai/rf_solver.dart';

/// Local AI Inference Engine
/// Wraps the analytic RFSolver to provide offline-first, textbook-accurate matching.
class LocalModelEngine {
  /// Solves for the required matching components for a given load zL using
  /// analytic single-stub matching formulae (Gamma-plane intersection method).
  ///
  /// Returns the best solution: [TransmissionLine, Stub].
  static List<CircuitElement> solveForLoad(
    Complex zL,
    double zo,
    double frequency, {
    bool isDoubleStub = false,
    double doubleStubSpacing = 0.125,
  }) {
    if (isDoubleStub) {
      final solutions = RFSolver.solveDoubleStub(zL, zo, frequency, doubleStubSpacing);
      if (solutions.isEmpty) return [];

      final best = solutions.reduce((a, b) {
        final dA = a[0].value + a[2].value;
        final dB = b[0].value + b[2].value;
        return dA <= dB ? a : b;
      });
      
      int ts = DateTime.now().millisecondsSinceEpoch;
      return [
        ShortStub(id: 'ai_ds_stub1_$ts', length: (best[0] as ShortStub).value, velocityFactor: 1.0),
        TransmissionLine(id: 'ai_ds_tline_$ts', length: (best[1] as TransmissionLine).value, velocityFactor: 1.0),
        ShortStub(id: 'ai_ds_stub2_$ts', length: (best[2] as ShortStub).value, velocityFactor: 1.0),
      ];
    } else {
      final solutions = RFSolver.solveSingleStub(zL, zo, frequency);

      if (solutions.isEmpty) {
        return [
          TransmissionLine(id: 'ai_tline_${DateTime.now().millisecond}', length: 0.0),
          ShortStub(id: 'ai_stub_${DateTime.now().millisecond}', length: 0.0),
        ];
      }

      final best = solutions.reduce((a, b) {
        final dA = (a[0] as TransmissionLine).value;
        final dB = (b[0] as TransmissionLine).value;
        return dA <= dB ? a : b;
      });

      int ts = DateTime.now().millisecondsSinceEpoch;
      return [
        TransmissionLine(id: 'ai_tline_$ts', length: (best[0] as TransmissionLine).value, velocityFactor: 1.0),
        ShortStub(id: 'ai_stub_$ts', length: (best[1] as ShortStub).value, velocityFactor: 1.0),
      ];
    }
  }

  static String getReasoning(Complex zL, {bool isDoubleStub = false}) {
    if (isDoubleStub) {
      return "Using the **analytic double-stub matching** algorithm, I found the optimal susceptance values for your load "
          "**${zL.real.toStringAsFixed(1)} + j${zL.imaginary.toStringAsFixed(1)} Ω**.\n\n"
          "The first stub moves your admittance onto the rotated g=1 auxiliary circle, and the second stub cancels the remaining susceptance at that point.";
    }
    return "Using the **analytic single-stub matching** algorithm (Gamma-plane "
        "intersection method), I found the shortest physical solution for your load "
        "**${zL.real.toStringAsFixed(1)} + j${zL.imaginary.toStringAsFixed(1)} Ω**.\n\n"
        "The transmission-line distance *d* moves your load admittance onto the **g=1 circle**, "
        "and the shunt short stub cancels the remaining susceptance, achieving a perfect match.";
  }
}
