import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';

void main() {
  group('Cross-Validation Against Independent Python Fixtures', () {
    test('Cases A–J match validation/reference_fixtures.json', () {
      final fixtureFile = File('validation/reference_fixtures.json');
      expect(fixtureFile.existsSync(), isTrue, reason: 'Run python validation/validate_rf_engine.py first');
      final data = jsonDecode(fixtureFile.readAsStringSync()) as Map<String, dynamic>;

      final cases = data['one_port_cases'] as List<dynamic>;
      for (final raw in cases) {
        final c = raw as Map<String, dynamic>;
        final name = c['case'] as String;
        final z0 = (c['z0_ohm'] as num).toDouble();
        final zlReal = c['zl_real'];
        final zlImag = (c['zl_imag'] as num).toDouble();

        final ImpedanceValue zL = zlReal == 'INF'
            ? const ImpedanceValue.open()
            : ImpedanceValue.finite(Complex((zlReal as num).toDouble(), zlImag));

        final ref = ReflectionCalculator.fromImpedance(zL, z0);
        final pwr = PowerCalculator.fromGamma(ref.gamma);
        final yPhys = zL.toAdmittance();
        final yNorm = zL.toNormalizedAdmittance(z0);

        expect(ref.gamma!.real, closeTo((c['gamma_real'] as num).toDouble(), 1e-9), reason: '$name gamma.real');
        expect(ref.gamma!.imaginary, closeTo((c['gamma_imag'] as num).toDouble(), 1e-9), reason: '$name gamma.imag');
        expect(ref.magnitude.value, closeTo((c['gamma_mag'] as num).toDouble(), 1e-9), reason: '$name |gamma|');

        if (c['gamma_phase_deg'] == null) {
          expect(ref.phaseDeg.isUndefined, isTrue, reason: '$name phase undefined');
        } else {
          expect(ref.phaseDeg.value, closeTo((c['gamma_phase_deg'] as num).toDouble(), 1e-6), reason: '$name phase');
        }

        if (c['vswr'] == 'INF') {
          expect(ref.vswr.isInfinite, isTrue, reason: '$name vswr infinite');
        } else {
          expect(ref.vswr.value, closeTo((c['vswr'] as num).toDouble(), 1e-8), reason: '$name vswr');
        }

        if (c['return_loss_db'] == 'INF') {
          expect(ref.returnLossDb.isInfinite, isTrue, reason: '$name RL infinite');
        } else {
          expect(ref.returnLossDb.value, closeTo((c['return_loss_db'] as num).toDouble(), 1e-7), reason: '$name RL');
        }

        expect(pwr.reflectedPowerPercent.value, closeTo((c['reflected_power_pct'] as num).toDouble(), 1e-6),
            reason: '$name reflected %');
        expect(pwr.acceptedPowerPercent.value, closeTo((c['accepted_power_pct'] as num).toDouble(), 1e-6),
            reason: '$name accepted %');

        if (c['mismatch_loss_db'] == 'INF') {
          expect(pwr.mismatchLossDb.isInfinite, isTrue, reason: '$name ML infinite');
        } else {
          expect(pwr.mismatchLossDb.value, closeTo((c['mismatch_loss_db'] as num).toDouble(), 1e-7),
              reason: '$name ML');
        }

        if (c['y_phys_real_s'] == null) {
          expect(yPhys.isOpen, isTrue, reason: '$name short -> infinite admittance');
          expect(yNorm.isOpen, isTrue, reason: '$name short -> infinite norm admittance');
        } else {
          expect(yPhys.value!.real, closeTo((c['y_phys_real_s'] as num).toDouble(), 1e-10), reason: '$name Y.real');
          expect(yPhys.value!.imaginary, closeTo((c['y_phys_imag_s'] as num).toDouble(), 1e-10), reason: '$name Y.imag');
          expect(yNorm.value!.real, closeTo((c['y_norm_real'] as num).toDouble(), 1e-10), reason: '$name y.real');
          expect(yNorm.value!.imaginary, closeTo((c['y_norm_imag'] as num).toDouble(), 1e-10), reason: '$name y.imag');
        }
      }

      // Case I: Quarter-wave lossless line
      final qw = data['case_I_quarter_wave'] as Map<String, dynamic>;
      final zQw = TransmissionLineMath.inputImpedance(
        load: ImpedanceValue.finite(Complex((qw['zl'] as num).toDouble(), 0)),
        lineZ0: (qw['z0'] as num).toDouble(),
        betaLRad: math.pi / 2.0,
      );
      expect(zQw.value!.real, closeTo((qw['zin_real'] as num).toDouble(), 1e-9));
      expect(zQw.value!.imaginary, closeTo((qw['zin_imag'] as num).toDouble(), 1e-9));

      // Case J: Half-wave lossless line
      final hw = data['case_J_half_wave'] as Map<String, dynamic>;
      final zHw = TransmissionLineMath.inputImpedance(
        load: ImpedanceValue.finite(Complex((hw['zl_real'] as num).toDouble(), (hw['zl_imag'] as num).toDouble())),
        lineZ0: (hw['z0'] as num).toDouble(),
        betaLRad: math.pi,
      );
      expect(zHw.value!.real, closeTo((hw['zin_real'] as num).toDouble(), 1e-9));
      expect(zHw.value!.imaginary, closeTo((hw['zin_imag'] as num).toDouble(), 1e-9));
    });
  });

  group('Matching Solver & Verification', () {
    test('Single-stub solver returns two verified branches', () {
      final res = MatchingSolver.solveSingleStub(
        zLoad: const Complex(15, 10),
        z0: 50,
        frequencyHz: 1e9,
      );
      expect(res.status, MatchingStatus.solved);
      expect(res.solutions.length, 2);
      for (final s in res.solutions) {
        expect(s.isVerified, isTrue);
        expect(s.residualGammaMag, lessThanOrEqualTo(1e-6));
      }
    });

    test('Double-stub solver rejects forbidden region', () {
      final res = MatchingSolver.solveDoubleStub(
        zLoad: const Complex(10, 0),
        z0: 50,
        frequencyHz: 1e9,
        stubSpacingLambda: 0.125,
      );
      expect(res.status, MatchingStatus.impossibleForTopology);
      expect(res.solutions, isEmpty);
    });

    test('Quarter-wave transformer rejects reactive load and verifies real load', () {
      final bad = MatchingSolver.solveQuarterWave(zLoad: const Complex(100, 25), z0: 50, frequencyHz: 1e9);
      expect(bad.status, MatchingStatus.impossibleForTopology);

      final good = MatchingSolver.solveQuarterWave(zLoad: const Complex(100, 0), z0: 50, frequencyHz: 1e9);
      expect(good.status, MatchingStatus.solved);
      expect(good.solutions.first.residualGammaMag, lessThanOrEqualTo(1e-6));
    });

    test('L-section solver verifies residuals for RL > Z0 and RL < Z0', () {
      for (final zL in [const Complex(100, 50), const Complex(20, -15)]) {
        final res = MatchingSolver.solveLSection(zLoad: zL, z0: 50, frequencyHz: 1e9);
        expect(res.status, MatchingStatus.solved);
        expect(res.solutions.isNotEmpty, isTrue);
        expect(res.solutions.first.residualGammaMag, lessThanOrEqualTo(1e-6));
      }
    });
  });

  group('Physical Sweep, Touchstone S1P & Tolerance', () {
    test('Physical-length sweep differs from constant-electrical-length sweep', () {
      const elems = [
        RfElementSpec(id: 'load', kind: RfElementKind.load, value: 100, imaginaryValue: 0),
        RfElementSpec(
          id: 'tl',
          kind: RfElementKind.transmissionLine,
          value: 0.25,
          isElectricalLength: true,
          designFrequencyHz: 1e9,
        ),
      ];
      final phys = FrequencySweepEngine.run(
        elements: elems,
        systemZ0: 50,
        startFreqHz: 0.5e9,
        endFreqHz: 1.5e9,
        points: 101,
        physicalLengthMode: true,
        designFrequencyHz: 1e9,
      );
      final constant = FrequencySweepEngine.run(
        elements: elems,
        systemZ0: 50,
        startFreqHz: 0.5e9,
        endFreqHz: 1.5e9,
        points: 101,
        physicalLengthMode: false,
      );
      // At 0.5 GHz (λ/8 instead of λ/4), physical Zin must NOT equal 25 Ω.
      expect(phys.samples.first.inputImpedance.value!.imaginary.abs(), greaterThan(10.0));
      expect(constant.samples.first.inputImpedance.value!.real, closeTo(25.0, 1e-6));
    });

    test('Touchstone parser handles inline comments, RI, and no extrapolation', () {
      const s1p = '''
! Comment line
# GHZ S RI R 50 ! inline comment
1.0   0.0   0.0
2.0   0.5   0.0
''';
      final ds = TouchstoneParser.parseS1P(s1p, name: 'Test');
      expect(ds.points.length, 2);
      final inRange = ds.evaluateAt(1.5e9);
      expect(inRange.isOutOfRange, isFalse);
      expect(inRange.s11!.real, closeTo(0.25, 1e-12));

      final outOfRange = ds.evaluateAt(3.0e9);
      expect(outOfRange.isOutOfRange, isTrue);
      expect(outOfRange.s11, isNull);
    });

    test('Seeded Monte Carlo tolerance analysis is reproducible', () {
      const elems = [
        RfElementSpec(id: 'load', kind: RfElementKind.load, value: 100, imaginaryValue: 20),
        RfElementSpec(id: 'l1', kind: RfElementKind.seriesInductor, value: 5.0),
        RfElementSpec(id: 'c1', kind: RfElementKind.shuntCapacitor, value: 2.0),
      ];
      const cfg = ToleranceConfig(trials: 100, seed: 12345);
      final r1 = ToleranceAnalyzer.runMonteCarlo(elements: elems, frequencyHz: 1e9, systemZ0: 50, config: cfg);
      final r2 = ToleranceAnalyzer.runMonteCarlo(elements: elems, frequencyHz: 1e9, systemZ0: 50, config: cfg);
      expect(r1.meanVswr, closeTo(r2.meanVswr, 1e-12));
      expect(r1.passPercentage, closeTo(r2.passPercentage, 1e-12));
    });

    test('Velocity factor preserves guided wavelength λg = c * VF / f', () {
      final lg = TransmissionLineMath.guidedWavelengthMeters(1e9, velocityFactor: 0.66)!;
      expect(lg, closeTo(299792458.0 * 0.66 / 1e9, 1e-12));
    });
  });
}
