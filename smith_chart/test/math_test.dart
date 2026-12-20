import 'package:complex/complex.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/circuit_state.dart';

void main() {
  group('Core RF Math Tests (CircuitState)', () {
    test('zToGamma (Reflection Coefficient)', () {
      final state = CircuitState();

      // Matched Load
      state.updateLoad(50.0, 0.0);
      expect(state.reflectionCoefficient.real, closeTo(0.0, 1e-9));
      expect(state.reflectionCoefficient.imaginary, closeTo(0.0, 1e-9));

      // Short Circuit
      state.updateLoad(0.0, 0.0);
      expect(state.reflectionCoefficient.real, closeTo(-1.0, 1e-9));
      expect(state.reflectionCoefficient.imaginary, closeTo(0.0, 1e-9));

      // High-impedance Open Circuit proxy
      state.updateLoad(1e13, 0.0);
      expect(state.reflectionCoefficient.real, closeTo(1.0, 1e-9));
      expect(state.reflectionCoefficient.imaginary, closeTo(0.0, 1e-9));
    });

    test('VSWR & Return Loss (exact infinity handling)', () {
      final state = CircuitState();

      // Perfect match
      state.updateLoad(50.0, 0.0);
      expect(state.vswr, closeTo(1.0, 1e-9));
      expect(state.returnLoss.isInfinite, isTrue);

      // Total reflection (Short)
      state.updateLoad(0.0, 0.0);
      expect(state.vswr.isInfinite, isTrue);
      expect(state.returnLoss, closeTo(0.0, 1e-9));

      // 2:1 VSWR (Z = 100 Ohm)
      state.updateLoad(100.0, 0.0);
      expect(state.vswr, closeTo(2.0, 1e-9));
      expect(state.returnLoss, closeTo(9.542425, 1e-5));
    });

    test('autoSolveCurrentLoad single stub solver', () {
      final state = CircuitState();
      state.updateLoad(100.0, 100.0);
      final result = state.autoSolveCurrentLoad();

      expect(result.hasSolutions, isTrue);
      expect(state.elements.length, 3);
      expect(state.elements[0] is LoadElement, isTrue);
      expect(state.elements[1] is TransmissionLine, isTrue);
      expect(state.elements[2] is ShortStub || state.elements[2] is OpenStub, isTrue);

      final Complex zIn = state.inputImpedance;
      expect(zIn.real, closeTo(50.0, 1e-3));
      expect(zIn.imaginary, closeTo(0.0, 1e-3));
    });
  });
}
