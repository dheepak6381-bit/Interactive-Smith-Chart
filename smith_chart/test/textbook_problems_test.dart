import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smith_chart/ai/rf_solver.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/circuit_state.dart';

void main() {
  group('Textbook Regression Tests (corrected units & conventions)', () {
    test('Single Stub Matching — ZL = 15 + j10, Z0 = 50 (exact analytical branches in λ)', () {
      const zLoad = Complex(15, 10);
      const zo = 50.0;
      const frequency = 1e9;

      final solutions = RFSolver.solveSingleStub(zLoad, zo, frequency, returnElectricalLength: true);
      expect(solutions.length, 2);

      // Sort by shortest line distance d (in wavelengths)
      solutions.sort((a, b) => (a[0] as TransmissionLine).value.compareTo((b[0] as TransmissionLine).value));

      final d1 = (solutions[0][0] as TransmissionLine).value;
      final l1 = (solutions[0][1] as ShortStub).value;
      final d2 = (solutions[1][0] as TransmissionLine).value;
      final l2 = (solutions[1][1] as ShortStub).value;

      // Exact Gamma-plane shunt-stub solutions verified independently in Python:
      // Branch 1: d1 = 0.044029 λ, l1 = 0.397344 λ
      // Branch 2: d2 = 0.387383 λ, l2 = 0.102656 λ
      expect((solutions[0][0] as TransmissionLine).isElectricalLength, isTrue);
      expect((solutions[0][1] as ShortStub).isElectricalLength, isTrue);
      expect(d1, closeTo(0.044029, 1e-5));
      expect(l1, closeTo(0.397344, 1e-5));
      expect(d2, closeTo(0.387383, 1e-5));
      expect(l2, closeTo(0.102656, 1e-5));

      // Independently verify both branches match Z0 through CircuitState
      for (final sol in solutions) {
        final state = CircuitState();
        state.updateZo(zo);
        state.updateFrequency(frequency);
        state.loadLabQuestion(zo, [
          LoadElement(value: zLoad.real, imaginaryValue: zLoad.imaginary),
          ...sol,
        ]);
        expect(state.inputImpedance.real, closeTo(50.0, 1e-4));
        expect(state.inputImpedance.imaginary, closeTo(0.0, 1e-4));
      }
    });

    test('Double Stub Matching — ZL = 60 + j80, Z0 = 50, d = 0.125 λ', () {
      const zLoad = Complex(60, 80);
      const zo = 50.0;
      const frequency = 1e9;
      const stubSpacing = 0.125;

      final solutions = RFSolver.solveDoubleStub(zLoad, zo, frequency, stubSpacing, returnElectricalLength: true);
      expect(solutions.length, 2);

      // Verify each branch independently matches Z0 via CircuitState
      for (final sol in solutions) {
        final state = CircuitState();
        state.updateZo(zo);
        state.updateFrequency(frequency);
        state.loadLabQuestion(zo, [
          LoadElement(value: zLoad.real, imaginaryValue: zLoad.imaginary),
          ...sol,
        ]);
        expect(state.inputImpedance.real, closeTo(50.0, 1e-3));
        expect(state.inputImpedance.imaginary, closeTo(0.0, 1e-3));
      }
    });

    test('Reverse Solver (VSWR = 2.0, d_min = 0.1 λ)', () {
      const swr = 2.0;
      const dMin = 0.1;
      const zo = 50.0;

      const magGamma = (swr - 1.0) / (swr + 1.0);
      const phaseRad = math.pi + 4.0 * math.pi * dMin;

      final gammaL = Complex(magGamma * math.cos(phaseRad), magGamma * math.sin(phaseRad));
      final zLNorm = (Complex.one + gammaL) / (Complex.one - gammaL);
      final zL = zLNorm * const Complex(zo, 0);

      final state = CircuitState();
      state.updateZo(zo);
      state.updateLoad(zL.real, zL.imaginary);

      expect(state.vswr, closeTo(2.0, 1e-6));
      expect(state.distanceToVoltageMin, closeTo(0.1, 1e-6));
    });

    test('Physical vs Normalized Admittance Conversion (ZL = 100 + j50, Z0 = 50)', () {
      final state = CircuitState();
      state.updateZo(50.0);
      state.updateLoad(100, 50);

      // Physical admittance Y = 1 / Z in Siemens
      expect(state.admittance.real, closeTo(0.008, 1e-9));
      expect(state.admittance.imaginary, closeTo(-0.004, 1e-9));

      // Normalized admittance y = Z0 / Z (dimensionless)
      expect(state.normalizedAdmittance.real, closeTo(0.4, 1e-9));
      expect(state.normalizedAdmittance.imaginary, closeTo(-0.2, 1e-9));
    });

    test('VSWR and Reflection Coefficient Limits', () {
      final state = CircuitState();
      state.updateZo(50);
      state.updateLoad(0, 0);

      expect(state.reflectionCoefficient.real, closeTo(-1.0, 1e-9));
      expect(state.reflectionCoefficient.imaginary, closeTo(0.0, 1e-9));
      expect(state.vswr.isInfinite, isTrue);

      state.updateLoad(50, 0);
      expect(state.reflectionCoefficient.real, closeTo(0.0, 1e-9));
      expect(state.reflectionCoefficient.imaginary, closeTo(0.0, 1e-9));
      expect(state.vswr, closeTo(1.0, 1e-9));
      expect(state.returnLoss.isInfinite, isTrue);
    });
  });
}
