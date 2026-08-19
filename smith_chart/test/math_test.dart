import 'package:flutter_test/flutter_test.dart';
import 'package:complex/complex.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/models/circuit_element.dart';

void main() {
  group('Core RF Math Tests', () {
    test('zToGamma (Reflection Coefficient)', () {
      final state = CircuitState();
      
      // Matched Load
      state.updateLoad(50.0, 0.0);
      expect(state.reflectionCoefficient.real, closeTo(0.0, 1e-4));
      expect(state.reflectionCoefficient.imaginary, closeTo(0.0, 1e-4));

      // Short Circuit
      state.updateLoad(0.0, 0.0);
      expect(state.reflectionCoefficient.real, closeTo(-1.0, 1e-4));
      expect(state.reflectionCoefficient.imaginary, closeTo(0.0, 1e-4));

      // Open Circuit (High Impedance)
      state.updateLoad(999999.0, 0.0);
      expect(state.reflectionCoefficient.real, closeTo(1.0, 1e-4));
      expect(state.reflectionCoefficient.imaginary, closeTo(0.0, 1e-4));
    });

    test('VSWR & Return Loss', () {
      final state = CircuitState();

      // Perfect match
      state.updateLoad(50.0, 0.0);
      expect(state.vswr, closeTo(1.0, 1e-4));
      // Return loss for perfect match is very high (the implementation clamps it to 999.0 for perfect match, or very large)
      expect(state.returnLoss, greaterThan(100.0));

      // Total reflection (Short)
      state.updateLoad(0.0, 0.0);
      // VSWR for total reflection is capped at 999.0 in current logic
      expect(state.vswr, greaterThan(900.0));
      expect(state.returnLoss, closeTo(0.0, 1e-4));

      // 2:1 VSWR (e.g. Z = 100 Ohm)
      state.updateLoad(100.0, 0.0);
      expect(state.vswr, closeTo(2.0, 1e-4));
      // Gamma = (100-50)/(100+50) = 1/3
      // Return Loss = -20*log10(1/3) = 9.54 dB
      expect(state.returnLoss, closeTo(9.54, 0.01));
    });

    test('autoSolveCurrentLoad single stub solver', () {
      final state = CircuitState();
      
      // Known textbook load: ZL = 100 + j100, Zo = 50
      state.updateLoad(100.0, 100.0);
      
      // Auto solve
      state.autoSolveCurrentLoad();
      
      // After auto solve, elements should be Load -> TransmissionLine -> Stub
      expect(state.elements.length, 3);
      expect(state.elements[0] is LoadElement, isTrue);
      expect(state.elements[1] is TransmissionLine, isTrue);
      expect(state.elements[2] is ShortStub || state.elements[2] is OpenStub, isTrue);
      
      // And the final input impedance (admittance) should have Re(y) ~ 1.0 (or Re(z) ~ 50, Im(z) ~ 0)
      Complex zIn = state.inputImpedance;
      expect(zIn.real, closeTo(50.0, 1e-2)); // Allow small rounding error
      expect(zIn.imaginary, closeTo(0.0, 1e-2));
    });
  });
}
