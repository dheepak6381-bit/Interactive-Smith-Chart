import 'package:flutter_test/flutter_test.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/features/virtual_lab/lab_session.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/circuit_state.dart';

void main() {
  group('Virtual Lab Observation Snapshot Tests', () {
    test('Changing active CircuitState changes recorded observation (never hardcoded preset)', () {
      final state = CircuitState();
      state.updateZo(50.0);
      state.updateFrequency(1e9);
      state.updateLoad(100.0, 0.0);

      final obs1 = LabObservationSnapshot.fromCircuitState(experimentId: 5, state: state);
      expect(obs1.vswr, closeTo(2.0, 1e-9));
      expect(obs1.vswrState, RfValueState.finite.name);
      expect(obs1.gammaMag, closeTo(1.0 / 3.0, 1e-9));

      // Now student modifies the active circuit to match the load via λ/4 line (Z0 = 70.71 Ω)
      state.addElement(TransmissionLine(
        id: 'qw_test',
        length: 0.25,
        isElectricalLength: true,
        designFrequencyHz: 1e9,
        characteristicImpedance: 70.71067811865476,
      ));

      final obs2 = LabObservationSnapshot.fromCircuitState(experimentId: 5, state: state);
      expect(obs2.vswr, closeTo(1.0, 1e-6));
      expect(obs2.gammaMag, closeTo(0.0, 1e-6));
      expect(obs2.returnLossState, RfValueState.infinite.name);
      expect(obs2.circuitElementsJson.length, 2);
      expect(obs2.observationId, isNot(equals(obs1.observationId)));
    });

    test('Short-circuit observation preserves exact infinite VSWR state', () {
      final state = CircuitState();
      state.updateLoad(0.0, 0.0);
      final obs = LabObservationSnapshot.fromCircuitState(experimentId: 5, state: state);
      expect(obs.vswr, isNull);
      expect(obs.vswrState, RfValueState.infinite.name);
      expect(LabObservationSnapshot.formatStored(obs.vswr, obs.vswrState), '∞');
      expect(obs.gammaMag, closeTo(1.0, 1e-9));
    });

    test('LabSession JSON round-trip preserves observations and engine version', () {
      final state = CircuitState();
      state.updateLoad(60.0, 40.0);
      final snap = LabObservationSnapshot.fromCircuitState(
        experimentId: 4,
        state: state,
        studentGammaMag: 0.35,
      );
      final session = LabSession(
        sessionId: 'sess_test_1',
        experimentId: 4,
        observations: [snap],
        updatedAt: DateTime(2026, 12, 19),
      );
      final restored = LabSession.fromJson(session.toJson());
      expect(restored.experimentId, 4);
      expect(restored.observations.length, 1);
      expect(restored.observations.first.gammaMag, closeTo(0.352260686, 1e-7));
      expect(restored.observations.first.engineVersion, RfConstants.engineVersion);
      expect(restored.observations.first.gammaErrorPct, isNotNull);
    });
  });

  group('Microstrip & Non-Finite Input Validation', () {
    test('MicrostripCalculator rejects non-finite and invalid geometry', () {
      expect(
        MicrostripCalculator.analyze(
          widthMm: double.nan,
          substrateHeightMm: 1.6,
          relativePermittivity: 4.4,
          frequencyHz: 2.4e9,
        ),
        isNull,
      );
      expect(
        MicrostripCalculator.analyze(
          widthMm: 3.0,
          substrateHeightMm: 0,
          relativePermittivity: 4.4,
          frequencyHz: 2.4e9,
        ),
        isNull,
      );
    });

    test('Typical 50-ohm FR-4 microstrip (W=3.0 mm, h=1.6 mm, er=4.4) returns realistic Z0', () {
      final r = MicrostripCalculator.analyze(
        widthMm: 3.0,
        substrateHeightMm: 1.6,
        relativePermittivity: 4.4,
        frequencyHz: 2.4e9,
      )!;
      expect(r.z0Ohm, greaterThan(45.0));
      expect(r.z0Ohm, lessThan(55.0));
      expect(r.velocityFactor, greaterThan(0.4));
      expect(r.velocityFactor, lessThan(0.7));
    });
  });
}
