import 'package:flutter_test/flutter_test.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/ai/rf_solver.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:complex/complex.dart';
import 'dart:math' as math;

void main() {
  group('Textbook Regression Tests', () {
    test('Pozar Example 5.2 - Single Stub Matching', () {
      // ZL = 15 + j10, Z0 = 50. Find shortest d and l for shorted stub.
      // Textbook values: d1 = 0.052, l1 = 0.131. (Or d2 = 0.383, l2 = 0.369)
      Complex zLoad = Complex(15, 10);
      double zo = 50.0;
      double frequency = 1e9;
      
      final solutions = RFSolver.solveSingleStub(zLoad, zo, frequency);
      expect(solutions.isNotEmpty, true);

      // Sort by shortest d
      solutions.sort((a, b) => (a[0] as TransmissionLine).value.compareTo((b[0] as TransmissionLine).value));
      
      double d = (solutions[0][0] as TransmissionLine).value;
      double l = (solutions[0][1] as ShortStub).value;

      expect(d, closeTo(0.052, 0.005));
      expect(l, closeTo(0.131, 0.005));
    });

    test('Pozar Example 5.3 - Double Stub Matching', () {
      // ZL = 60 + j80, Z0 = 50. d = 0.125 lambda. Shorted stubs.
      // Textbook values: 
      // Solution 1: l1 = 0.114, l2 = 0.126
      // Solution 2: l1 = 0.320, l2 = 0.374
      Complex zLoad = Complex(60, 80);
      double zo = 50.0;
      double frequency = 1e9;
      double stubSpacing = 0.125;

      final solutions = RFSolver.solveDoubleStub(zLoad, zo, frequency, stubSpacing);
      expect(solutions.length, 2);

      // Extract lengths
      List<List<double>> lengths = solutions.map((s) => [
        (s[0] as ShortStub).value,
        (s[2] as ShortStub).value
      ]).toList();

      lengths.sort((a, b) => a[0].compareTo(b[0]));

      expect(lengths[0][0], closeTo(0.114, 0.005));
      expect(lengths[0][1], closeTo(0.126, 0.005));

      expect(lengths[1][0], closeTo(0.320, 0.005));
      expect(lengths[1][1], closeTo(0.374, 0.005));
    });

    test('Reverse Solver (SWR and d_min to ZL)', () {
      // SWR = 2.0, d_min = 0.1 lambda. Find ZL for Z0=50.
      double swr = 2.0;
      double dMin = 0.1;
      double zo = 50.0;

      double magGamma = (swr - 1) / (swr + 1); // 1/3
      double phaseRad = math.pi + 4 * math.pi * dMin;
      
      Complex gammaL = Complex(magGamma * math.cos(phaseRad), magGamma * math.sin(phaseRad));
      Complex zLNorm = (Complex.one + gammaL) / (Complex.one - gammaL);
      Complex zL = zLNorm * Complex(zo, 0);

      CircuitState state = CircuitState();
      state.zo = zo;
      state.elements.add(LoadElement(value: zL.real, imaginaryValue: zL.imaginary));

      expect(state.vswr, closeTo(2.0, 0.001));
      expect(state.distanceToVoltageMin, closeTo(0.1, 0.001));
    });

    test('Admittance Conversion', () {
      CircuitState state = CircuitState();
      state.zo = 50.0;
      state.elements.add(LoadElement(value: 100, imaginaryValue: 50));

      Complex yL = state.admittance;
      expect(yL.real, closeTo(0.4, 0.001));
      expect(yL.imaginary, closeTo(-0.2, 0.001));
    });

    test('VSWR and Reflection Coefficient Math', () {
      CircuitState state = CircuitState();
      state.zo = 50;
      state.elements.add(LoadElement(value: 0, imaginaryValue: 0));

      expect(state.reflectionCoefficient.real, closeTo(-1.0, 0.001));
      expect(state.reflectionCoefficient.imaginary, closeTo(0.0, 0.001));
      expect(state.vswr, greaterThan(998)); // Infinity handling

      state.elements.clear();
      state.elements.add(LoadElement(value: 50, imaginaryValue: 0));
      expect(state.reflectionCoefficient.real, closeTo(0.0, 0.001));
      expect(state.reflectionCoefficient.imaginary, closeTo(0.0, 0.001));
      expect(state.vswr, closeTo(1.0, 0.001));
    });
  });
}
