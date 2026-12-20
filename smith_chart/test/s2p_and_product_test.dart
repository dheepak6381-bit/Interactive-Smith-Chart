import 'dart:convert';
import 'dart:io';
import 'package:complex/complex.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';

void main() {
  group('Touchstone S2P Two-Port Parser & Conversions', () {
    test('Ideal matched lossless thru line (S11=0, S21=1, S12=1, S22=0)', () {
      const s2p = '''
! Synthetic ideal thru line
# GHZ S RI R 50
1.0   0 0   1 0   1 0   0 0
''';
      final ds = S2PParser.parse(s2p, name: 'Ideal Thru');
      expect(ds.points.length, 1);
      final p = ds.points.first;
      expect(p.returnLossDb.isInfinite, isTrue);
      expect(p.insertionLossDb.value, closeTo(0.0, 1e-12));
      expect(p.isPassivePort1, isTrue);

      // For an ideal thru line, ABCD == identity matrix [[1, 0], [0, 1]]
      final abcd = p.toAbcdParameters()!;
      expect(abcd.m11.real, closeTo(1.0, 1e-12));
      expect(abcd.m12.abs(), closeTo(0.0, 1e-12));
      expect(abcd.m21.abs(), closeTo(0.0, 1e-12));
      expect(abcd.m22.real, closeTo(1.0, 1e-12));

      // Z and Y matrices are singular for zero-length ideal thru
      expect(p.toZParameters(), isNull);
      expect(p.toYParameters(), isNull);
    });

    test('50-Ohm series resistor (Z = 50 Ω) gives exact analytical S, ABCD, and Y', () {
      // Series R = 50 Ω in Z0 = 50 Ω system:
      // S11 = S22 = 1/3, S21 = S12 = 2/3
      const s2p = '''
# MHZ S RI R 50
100   0.3333333333 0   0.6666666667 0   0.6666666667 0   0.3333333333 0
''';
      final ds = S2PParser.parse(s2p);
      final p = ds.points.first;
      expect(p.frequencyHz, closeTo(100e6, 1e-6));
      expect(p.isPassivePort1, isTrue);
      expect(p.insertionLossDb.value, closeTo(3.521825, 1e-4));

      // ABCD for series R=50 Ω is [[1, 50], [0, 1]]
      final abcd = p.toAbcdParameters()!;
      expect(abcd.m11.real, closeTo(1.0, 1e-6));
      expect(abcd.m12.real, closeTo(50.0, 1e-5));
      expect(abcd.m21.abs(), closeTo(0.0, 1e-6));
      expect(abcd.m22.real, closeTo(1.0, 1e-6));

      // Y for series R=50 Ω is [[0.02, -0.02], [-0.02, 0.02]] S
      final y = p.toYParameters()!;
      expect(y.m11.real, closeTo(0.02, 1e-6));
      expect(y.m12.real, closeTo(-0.02, 1e-6));
    });

    test('S2P parser handles MA/DB formats and rejects invalid files', () {
      const s2pDb = '''
# GHZ S DB R 50
2.4   -20 0   -3 -90   -3 -90   -20 0
''';
      final ds = S2PParser.parse(s2pDb);
      final p = ds.points.first;
      expect(p.s11Mag, closeTo(0.1, 1e-9));
      expect(p.s21Mag, closeTo(0.707945784, 1e-6));
      expect(p.insertionLossDb.value, closeTo(3.0, 1e-6));

      expect(() => S2PParser.parse('! empty'), throwsA(isA<FormatException>()));
    });
  });

  group('Pi, T, and Custom Target Matching Synthesis vs Python Fixtures', () {
    test('Pi-network solves Z_L = 100+j50 Ω matching Python reference fixture and rejects Q < Q_min', () {
      final raw = File('validation/reference_fixtures.json').readAsStringSync();
      final fixtures = jsonDecode(raw) as Map<String, dynamic>;
      final piRef = fixtures['pi_network_lowpass_1ghz'] as Map<String, dynamic>;

      final res = MatchingSolver.solvePiNetwork(
        zLoad: const Complex(100.0, 50.0),
        z0: 50.0,
        frequencyHz: 1.0e9,
        qualityFactor: 3.0,
      );
      expect(res.status, MatchingStatus.solved);
      expect(res.solutions.length, 2);

      final lp = res.solutions.firstWhere((s) => s.label.contains('Low-Pass'));
      expect(lp.isVerified, isTrue);
      expect(lp.residualGammaMag, lessThan(1e-6));
      expect(lp.verifiedInputImpedance.value!.real, closeTo(50.0, 1e-6));
      expect(lp.verifiedInputImpedance.value!.imaginary, closeTo(0.0, 1e-6));
      expect(lp.elements[0].value, closeTo((piRef['c1_pf'] as num).toDouble(), 1e-5));
      expect(lp.elements[1].value, closeTo((piRef['l2_nh'] as num).toDouble(), 1e-5));
      expect(lp.elements[2].value, closeTo((piRef['c3_pf'] as num).toDouble(), 1e-5));

      final impossible = MatchingSolver.solvePiNetwork(
        zLoad: const Complex(100.0, 50.0),
        z0: 50.0,
        frequencyHz: 1.0e9,
        qualityFactor: 0.5,
      );
      expect(impossible.status, MatchingStatus.impossibleForTopology);
    });

    test('T-network solves Z_L = 25-j20 Ω matching Python reference fixture and rejects Q < Q_min', () {
      final raw = File('validation/reference_fixtures.json').readAsStringSync();
      final fixtures = jsonDecode(raw) as Map<String, dynamic>;
      final tRef = fixtures['t_network_lowpass_1ghz'] as Map<String, dynamic>;

      final res = MatchingSolver.solveTNetwork(
        zLoad: const Complex(25.0, -20.0),
        z0: 50.0,
        frequencyHz: 1.0e9,
        qualityFactor: 3.0,
      );
      expect(res.status, MatchingStatus.solved);
      expect(res.solutions.length, 2);

      final lp = res.solutions.firstWhere((s) => s.label.contains('Low-Pass'));
      expect(lp.isVerified, isTrue);
      expect(lp.residualGammaMag, lessThan(1e-6));
      expect(lp.verifiedInputImpedance.value!.real, closeTo(50.0, 1e-6));
      expect(lp.elements[0].value, closeTo((tRef['l1_nh'] as num).toDouble(), 1e-5));
      expect(lp.elements[1].value, closeTo((tRef['c2_pf'] as num).toDouble(), 1e-5));
      expect(lp.elements[2].value, closeTo((tRef['l3_nh'] as num).toDouble(), 1e-5));

      final impossible = MatchingSolver.solveTNetwork(
        zLoad: const Complex(25.0, -20.0),
        z0: 50.0,
        frequencyHz: 1.0e9,
        qualityFactor: 0.4,
      );
      expect(impossible.status, MatchingStatus.impossibleForTopology);
    });

    test('Custom complex target Zin matching (L, Pi, T) verifies directly against targetZin (never 50 Ω)', () {
      const load = Complex(120.0, 40.0);
      const target = Complex(35.0, -25.0);

      for (final res in [
        MatchingSolver.solveCustomTarget(zLoad: load, targetZin: target, z0: 50.0, frequencyHz: 2.0e9),
        MatchingSolver.solvePiNetwork(zLoad: load, z0: 50.0, frequencyHz: 2.0e9, qualityFactor: 3.0, targetZin: target),
        MatchingSolver.solveTNetwork(zLoad: load, z0: 50.0, frequencyHz: 2.0e9, qualityFactor: 3.0, targetZin: target),
      ]) {
        expect(res.status, MatchingStatus.solved);
        expect(res.solutions, isNotEmpty);
        for (final s in res.solutions) {
          expect(s.isVerified, isTrue);
          expect(s.verifiedInputImpedance.value!.real, closeTo(35.0, 1e-4));
          expect(s.verifiedInputImpedance.value!.imaginary, closeTo(-25.0, 1e-4));
          // Must explicitly NOT match 50+j0 Ω
          expect((s.verifiedInputImpedance.value! - const Complex(50.0, 0.0)).abs(), greaterThan(20.0));
        }
      }
    });

    test('S2P conversions, Physical-VF sweep, Microstrip, and Monte Carlo match Python reference fixtures', () {
      final raw = File('validation/reference_fixtures.json').readAsStringSync();
      final fixtures = jsonDecode(raw) as Map<String, dynamic>;

      // 1. S2P Z/Y/ABCD matrix cross-check
      final s2pRef = fixtures['s2p_two_port_conversion'] as Map<String, dynamic>;
      final s2pDs = S2PParser.parse('''
# GHZ S MA R 50
1.0   0.20 -30   0.80 -60   0.80 -60   0.25 -45
''');
      final pt = s2pDs.points.first;
      final zMat = pt.toZParameters()!;
      final yMat = pt.toYParameters()!;
      final abcdMat = pt.toAbcdParameters()!;
      final z11Ref = s2pRef['z11'] as List<dynamic>;
      final z12Ref = s2pRef['z12'] as List<dynamic>;
      final y11Ref = s2pRef['y11'] as List<dynamic>;
      final aRef = s2pRef['abcd_a'] as List<dynamic>;
      final bRef = s2pRef['abcd_b'] as List<dynamic>;
      expect(zMat.m11.real, closeTo((z11Ref[0] as num).toDouble(), 1e-6));
      expect(zMat.m11.imaginary, closeTo((z11Ref[1] as num).toDouble(), 1e-6));
      expect(zMat.m12.real, closeTo((z12Ref[0] as num).toDouble(), 1e-6));
      expect(yMat.m11.real, closeTo((y11Ref[0] as num).toDouble(), 1e-6));
      expect(abcdMat.m11.real, closeTo((aRef[0] as num).toDouble(), 1e-6));
      expect(abcdMat.m12.real, closeTo((bRef[0] as num).toDouble(), 1e-5));

      // 2. Physical-VF frequency sweep cross-check at 0.8 GHz
      final swRef = fixtures['frequency_sweep_qw_08ghz'] as Map<String, dynamic>;
      final sweep = FrequencySweepEngine.run(
        elements: [
          const RfElementSpec(id: 'load', kind: RfElementKind.load, value: 100.0, imaginaryValue: 0.0),
          RfElementSpec(
            id: 'qw',
            kind: RfElementKind.transmissionLine,
            value: 0.25,
            velocityFactor: 0.66,
            isElectricalLength: true,
            designFrequencyHz: 1.0e9,
            characteristicImpedance: (swRef['line_z0'] as num).toDouble(),
          ),
        ],
        systemZ0: 50.0,
        startFreqHz: 0.8e9,
        endFreqHz: 1.2e9,
        points: 3,
        physicalLengthMode: true,
        designFrequencyHz: 1.0e9,
      );
      final s08 = sweep.samples.first;
      expect(s08.inputImpedance.value!.real, closeTo((swRef['zin_real'] as num).toDouble(), 1e-5));
      expect(s08.inputImpedance.value!.imaginary, closeTo((swRef['zin_imag'] as num).toDouble(), 1e-5));

      // 3. Hammerstad-Jensen microstrip cross-check
      final msRef = fixtures['microstrip_fr4_1ghz'] as Map<String, dynamic>;
      final ms = MicrostripCalculator.analyze(
        widthMm: 3.0,
        substrateHeightMm: 1.6,
        relativePermittivity: 4.4,
        frequencyHz: 1.0e9,
      )!;
      expect(ms.z0Ohm, closeTo((msRef['z0_ohm'] as num).toDouble(), 1e-6));
      expect(ms.effectivePermittivity, closeTo((msRef['eps_eff'] as num).toDouble(), 1e-6));
      expect(ms.guidedWavelengthMeters, closeTo((msRef['lambda_g_m'] as num).toDouble(), 1e-6));

      // 4. Deterministic seeded Monte Carlo reproducibility
      final mcElems = [
        const RfElementSpec(id: 'load', kind: RfElementKind.load, value: 75.0, imaginaryValue: 20.0),
        const RfElementSpec(id: 'l', kind: RfElementKind.seriesInductor, value: 5.0),
      ];
      final mc1 = ToleranceAnalyzer.runMonteCarlo(
        elements: mcElems,
        frequencyHz: 1.0e9,
        systemZ0: 50.0,
        config: const ToleranceConfig(trials: 100, seed: 2026),
      );
      final mc2 = ToleranceAnalyzer.runMonteCarlo(
        elements: mcElems,
        frequencyHz: 1.0e9,
        systemZ0: 50.0,
        config: const ToleranceConfig(trials: 100, seed: 2026),
      );
      expect(mc1.meanVswr, equals(mc2.meanVswr));
      expect(mc1.passPercentage, equals(mc2.passPercentage));
      expect(mc1.worstObservedVswr, equals(mc2.worstObservedVswr));
    });

    test('Double-stub returns alreadyMatched for Z_L = Z0 (never emits 0-length short stub)', () {
      final matched = MatchingSolver.solveDoubleStub(
        zLoad: const Complex(50.0, 0.0),
        z0: 50.0,
        frequencyHz: 1.0e9,
        stubSpacingLambda: 0.125,
      );
      expect(matched.status, MatchingStatus.alreadyMatched);
      expect(matched.solutions, isEmpty);

      final unmatched = MatchingSolver.solveDoubleStub(
        zLoad: const Complex(100.0, 100.0),
        z0: 50.0,
        frequencyHz: 1.0e9,
        stubSpacingLambda: 0.125,
      );
      expect(unmatched.status, MatchingStatus.solved);
      expect(unmatched.solutions, isNotEmpty);
      expect(unmatched.solutions.every((s) => s.isVerified), isTrue);
    });
  });
}
