import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'complex_math.dart';
import 'impedance.dart';
import 'network_solver.dart';
import 'power_metrics.dart';

/// Represents a single contiguous passband interval where `VSWR <= threshold`.
class BandwidthInterval {
  final double startFreqHz;
  final double endFreqHz;
  final bool clippedAtStart;
  final bool clippedAtEnd;

  const BandwidthInterval({
    required this.startFreqHz,
    required this.endFreqHz,
    required this.clippedAtStart,
    required this.clippedAtEnd,
  });

  double get bandwidthHz => math.max(0.0, endFreqHz - startFreqHz);
  double get centerFreqHz => 0.5 * (startFreqHz + endFreqHz);
  double get fractionalPercent => centerFreqHz > 0 ? (bandwidthHz / centerFreqHz) * 100.0 : 0.0;
}

class SweepSample {
  final double frequencyHz;
  final ImpedanceValue inputImpedance;
  final Complex? gamma;
  final RfScalar vswr;
  final RfScalar returnLossDb;
  final RfScalar s11Db;
  final RfScalar phaseDeg;
  final PowerMetrics power;

  const SweepSample({
    required this.frequencyHz,
    required this.inputImpedance,
    required this.gamma,
    required this.vswr,
    required this.returnLossDb,
    required this.s11Db,
    required this.phaseDeg,
    required this.power,
  });
}

class SweepResult {
  final List<SweepSample> samples;
  final double startFreqHz;
  final double endFreqHz;
  final bool isLogScale;
  final bool physicalLengthMode;
  final List<BandwidthInterval> passbands;
  final double thresholdVswr;
  final SweepSample? bestMatch;

  const SweepResult({
    required this.samples,
    required this.startFreqHz,
    required this.endFreqHz,
    required this.isLogScale,
    required this.physicalLengthMode,
    required this.passbands,
    required this.thresholdVswr,
    required this.bestMatch,
  });

  double get totalPassbandBandwidthHz {
    return passbands.fold(0.0, (sum, interval) => sum + interval.bandwidthHz);
  }

  /// Exports sweep results to CSV string.
  String toCsv() {
    final sb = StringBuffer();
    sb.writeln('Frequency_Hz,R_Ohm,X_Ohm,Gamma_Mag,Gamma_Deg,VSWR,S11_dB,RL_dB,Reflected_Pct,Accepted_Pct');
    for (final s in samples) {
      final r = s.inputImpedance.isFinite ? s.inputImpedance.value!.real.toStringAsFixed(6) : '';
      final x = s.inputImpedance.isFinite ? s.inputImpedance.value!.imaginary.toStringAsFixed(6) : '';
      final gMag = s.gamma != null ? s.gamma!.abs().toStringAsFixed(6) : '';
      final gDeg = s.gamma != null ? ComplexMath.radToDeg(s.gamma!.argument()).toStringAsFixed(4) : '';
      final vswrStr = s.vswr.isFinite ? s.vswr.value!.toStringAsFixed(6) : (s.vswr.isInfinite ? 'INF' : '');
      final s11Str = s.s11Db.isFinite ? s.s11Db.value!.toStringAsFixed(6) : '';
      final rlStr = s.returnLossDb.isFinite ? s.returnLossDb.value!.toStringAsFixed(6) : (s.returnLossDb.isInfinite ? 'INF' : '');
      final refPct = s.power.reflectedPowerPercent.isFinite ? s.power.reflectedPowerPercent.value!.toStringAsFixed(4) : '';
      final accPct = s.power.acceptedPowerPercent.isFinite ? s.power.acceptedPowerPercent.value!.toStringAsFixed(4) : '';
      sb.writeln('${s.frequencyHz.toStringAsFixed(2)},$r,$x,$gMag,$gDeg,$vswrStr,$s11Str,$rlStr,$refPct,$accPct');
    }
    return sb.toString();
  }
}

/// Frequency-sweep engine with physical-length preservation, linear/log spacing,
/// linearly interpolated threshold crossings, and disconnected passband reporting.
class FrequencySweepEngine {
  FrequencySweepEngine._();

  static SweepResult run({
    required List<RfElementSpec> elements,
    required double systemZ0,
    required double startFreqHz,
    required double endFreqHz,
    required int points,
    bool isLogScale = false,
    bool physicalLengthMode = true,
    double? designFrequencyHz,
    double thresholdVswr = 2.0,
    double incidentPowerW = 1.0,
  }) {
    if (points < 2 || startFreqHz <= 0 || endFreqHz <= startFreqHz || systemZ0 <= 0) {
      return SweepResult(
        samples: const [],
        startFreqHz: startFreqHz,
        endFreqHz: endFreqHz,
        isLogScale: isLogScale,
        physicalLengthMode: physicalLengthMode,
        passbands: const [],
        thresholdVswr: thresholdVswr,
        bestMatch: null,
      );
    }

    final samples = <SweepSample>[];
    final logStart = math.log(startFreqHz);
    final logEnd = math.log(endFreqHz);

    for (int i = 0; i < points; i++) {
      final frac = i / (points - 1);
      final f = isLogScale
          ? math.exp(logStart + frac * (logEnd - logStart))
          : startFreqHz + frac * (endFreqHz - startFreqHz);

      final eval = NetworkSolver.evaluate(
        elements: elements,
        frequencyHz: f,
        systemZ0: systemZ0,
        physicalSweepMode: physicalLengthMode,
        designFrequencyHz: designFrequencyHz,
        incidentPowerW: incidentPowerW,
      );

      samples.add(SweepSample(
        frequencyHz: f,
        inputImpedance: eval.inputImpedance,
        gamma: eval.reflection.gamma,
        vswr: eval.reflection.vswr,
        returnLossDb: eval.reflection.returnLossDb,
        s11Db: eval.reflection.s11Db,
        phaseDeg: eval.reflection.phaseDeg,
        power: eval.power,
      ));
    }

    final passbands = _detectPassbands(samples, thresholdVswr);

    SweepSample? best;
    double bestMag = double.infinity;
    for (final s in samples) {
      final m = s.gamma?.abs();
      if (m != null && m.isFinite && m < bestMag) {
        bestMag = m;
        best = s;
      }
    }

    return SweepResult(
      samples: samples,
      startFreqHz: startFreqHz,
      endFreqHz: endFreqHz,
      isLogScale: isLogScale,
      physicalLengthMode: physicalLengthMode,
      passbands: passbands,
      thresholdVswr: thresholdVswr,
      bestMatch: best,
    );
  }

  /// Detects separate contiguous passband intervals where `|Γ| <= (thresholdVswr - 1) / (thresholdVswr + 1)`.
  /// Linearly interpolates crossing frequencies between adjacent samples.
  static List<BandwidthInterval> _detectPassbands(List<SweepSample> samples, double thresholdVswr) {
    if (samples.length < 2 || thresholdVswr <= 1.0) return const [];
    final gammaThr = (thresholdVswr - 1.0) / (thresholdVswr + 1.0);

    final intervals = <BandwidthInterval>[];
    bool inBand = false;
    double? currentStart;
    bool clippedStart = false;

    double? gMagAt(int idx) => samples[idx].gamma?.abs();

    double interpolateCrossing(int i1, int i2) {
      final g1 = gMagAt(i1)!;
      final g2 = gMagAt(i2)!;
      final f1 = samples[i1].frequencyHz;
      final f2 = samples[i2].frequencyHz;
      final dg = g2 - g1;
      if (dg.abs() <= RfConstants.epsilon) return 0.5 * (f1 + f2);
      final t = ((gammaThr - g1) / dg).clamp(0.0, 1.0);
      return f1 + t * (f2 - f1);
    }

    for (int i = 0; i < samples.length; i++) {
      final g = gMagAt(i);
      final passes = g != null && g.isFinite && g <= gammaThr;

      if (i == 0) {
        if (passes) {
          inBand = true;
          currentStart = samples[0].frequencyHz;
          clippedStart = true;
        }
        continue;
      }

      final prevG = gMagAt(i - 1);
      final prevValid = prevG != null && prevG.isFinite;

      if (!inBand && passes) {
        inBand = true;
        clippedStart = false;
        currentStart = prevValid ? interpolateCrossing(i - 1, i) : samples[i].frequencyHz;
      } else if (inBand && !passes) {
        final endF = (g != null && g.isFinite && prevValid)
            ? interpolateCrossing(i - 1, i)
            : samples[i - 1].frequencyHz;
        intervals.add(BandwidthInterval(
          startFreqHz: currentStart!,
          endFreqHz: endF,
          clippedAtStart: clippedStart,
          clippedAtEnd: false,
        ));
        inBand = false;
        currentStart = null;
      }
    }

    if (inBand && currentStart != null) {
      intervals.add(BandwidthInterval(
        startFreqHz: currentStart,
        endFreqHz: samples.last.frequencyHz,
        clippedAtStart: clippedStart,
        clippedAtEnd: true,
      ));
    }

    return intervals;
  }
}
