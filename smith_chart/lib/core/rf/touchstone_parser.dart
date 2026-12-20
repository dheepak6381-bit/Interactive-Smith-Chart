import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'complex_math.dart';
import 'impedance.dart';
import 'reflection.dart';

/// A single validated frequency point from a Touchstone `.s1p` file.
class S1PPoint {
  final double frequencyHz;
  final Complex s11; // Always stored as complex linear RI
  final ImpedanceValue impedance; // Converted using dataset referenceZ0

  const S1PPoint({
    required this.frequencyHz,
    required this.s11,
    required this.impedance,
  });
}

/// Complete immutable Touchstone S1P dataset with metadata and validation notes.
class S1PDataset {
  final String name;
  final String originalFormat; // RI, MA, or DB
  final String originalFreqUnit; // HZ, KHZ, MHZ, GHZ
  final double referenceZ0;
  final List<S1PPoint> points; // Sorted ascending by frequencyHz
  final List<String> warnings;
  final int skippedLines;
  final int duplicateFrequencies;

  const S1PDataset({
    required this.name,
    required this.originalFormat,
    required this.originalFreqUnit,
    required this.referenceZ0,
    required this.points,
    this.warnings = const [],
    this.skippedLines = 0,
    this.duplicateFrequencies = 0,
  });

  bool get isEmpty => points.isEmpty;
  double get minFrequencyHz => points.first.frequencyHz;
  double get maxFrequencyHz => points.last.frequencyHz;

  /// Evaluates S11 at [freqHz] using linear interpolation in the RI domain.
  ///
  /// Does **not** silently extrapolate: returns `isOutOfRange = true` if
  /// [freqHz] lies outside `[minFrequencyHz, maxFrequencyHz]`.
  ({Complex? s11, ImpedanceValue impedance, bool isOutOfRange, String? warning}) evaluateAt(double freqHz) {
    if (points.isEmpty || !freqHz.isFinite) {
      return (
        s11: null,
        impedance: const ImpedanceValue.invalid('Dataset is empty or frequency invalid.'),
        isOutOfRange: true,
        warning: 'No measurement data available.',
      );
    }

    if (freqHz < minFrequencyHz) {
      return (
        s11: null,
        impedance: const ImpedanceValue.invalid('Frequency below measured range.'),
        isOutOfRange: true,
        warning:
            'Requested frequency (${freqHz.toStringAsExponential(2)} Hz) is below measured range (${minFrequencyHz.toStringAsExponential(2)} Hz). Extrapolation is disabled.',
      );
    }
    if (freqHz > maxFrequencyHz) {
      return (
        s11: null,
        impedance: const ImpedanceValue.invalid('Frequency above measured range.'),
        isOutOfRange: true,
        warning:
            'Requested frequency (${freqHz.toStringAsExponential(2)} Hz) is above measured range (${maxFrequencyHz.toStringAsExponential(2)} Hz). Extrapolation is disabled.',
      );
    }

    // Exact match or linear RI interpolation
    for (int i = 0; i < points.length; i++) {
      if ((points[i].frequencyHz - freqHz).abs() <= 1e-6) {
        return (s11: points[i].s11, impedance: points[i].impedance, isOutOfRange: false, warning: null);
      }
      if (i < points.length - 1 && freqHz > points[i].frequencyHz && freqHz < points[i + 1].frequencyHz) {
        final p1 = points[i];
        final p2 = points[i + 1];
        final t = (freqHz - p1.frequencyHz) / (p2.frequencyHz - p1.frequencyHz);
        final sInterp = Complex(
          p1.s11.real + (p2.s11.real - p1.s11.real) * t,
          p1.s11.imaginary + (p2.s11.imaginary - p1.s11.imaginary) * t,
        );
        final zInterp = ReflectionCalculator.gammaToImpedance(sInterp, referenceZ0);
        return (s11: sInterp, impedance: zInterp, isOutOfRange: false, warning: null);
      }
    }

    return (
      s11: points.last.s11,
      impedance: points.last.impedance,
      isOutOfRange: false,
      warning: null,
    );
  }

  /// Finds the frequency with the lowest |S11| (deepest return-loss resonance).
  S1PPoint? get bestMatchPoint {
    if (points.isEmpty) return null;
    S1PPoint best = points.first;
    for (final p in points.skip(1)) {
      if (p.s11.abs() < best.s11.abs()) best = p;
    }
    return best;
  }

  /// Serializes full dataset cleanly for JSON/cloud persistence & undo/redo.
  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'originalFormat': originalFormat,
      'originalFreqUnit': originalFreqUnit,
      'referenceZ0': referenceZ0,
      'points': points
          .map((p) => {
                'f': p.frequencyHz,
                're': p.s11.real,
                'im': p.s11.imaginary,
              })
          .toList(),
      'warnings': warnings,
      'skippedLines': skippedLines,
      'duplicateFrequencies': duplicateFrequencies,
    };
  }

  factory S1PDataset.fromJson(Map<String, dynamic> json) {
    final z0 = (json['referenceZ0'] as num?)?.toDouble() ?? 50.0;
    final rawPoints = (json['points'] as List?) ?? const [];
    final pts = <S1PPoint>[];
    for (final item in rawPoints) {
      if (item is Map) {
        final f = (item['f'] as num?)?.toDouble();
        final re = (item['re'] as num?)?.toDouble();
        final im = (item['im'] as num?)?.toDouble();
        if (f != null && re != null && im != null && f.isFinite && re.isFinite && im.isFinite) {
          final s11 = Complex(re, im);
          pts.add(S1PPoint(
            frequencyHz: f,
            s11: s11,
            impedance: ReflectionCalculator.gammaToImpedance(s11, z0),
          ));
        }
      }
    }
    pts.sort((a, b) => a.frequencyHz.compareTo(b.frequencyHz));
    return S1PDataset(
      name: (json['name'] as String?) ?? 'Imported S1P',
      originalFormat: (json['originalFormat'] as String?) ?? 'RI',
      originalFreqUnit: (json['originalFreqUnit'] as String?) ?? 'HZ',
      referenceZ0: z0,
      points: pts,
      warnings: ((json['warnings'] as List?) ?? const []).map((e) => e.toString()).toList(),
      skippedLines: (json['skippedLines'] as num?)?.toInt() ?? 0,
      duplicateFrequencies: (json['duplicateFrequencies'] as num?)?.toInt() ?? 0,
    );
  }

  /// Exports all frequency points and reflection metrics as CSV text.
  String toCsv() {
    final sb = StringBuffer();
    sb.writeln('Frequency_Hz,S11_Re,S11_Im,S11_Mag,Phase_Deg,RL_dB,VSWR,R_Ohm,X_Ohm');
    for (final p in points) {
      final m = ReflectionCalculator.fromGamma(p.s11);
      final r = p.impedance.isFinite ? p.impedance.value!.real.toStringAsFixed(6) : '';
      final x = p.impedance.isFinite ? p.impedance.value!.imaginary.toStringAsFixed(6) : '';
      sb.writeln(
        '${p.frequencyHz.toStringAsFixed(2)},${p.s11.real.toStringAsFixed(6)},'
        '${p.s11.imaginary.toStringAsFixed(6)},${m.magnitude.format(decimals: 6)},'
        '${m.phaseDeg.format(decimals: 4)},${m.returnLossDb.format(decimals: 4)},'
        '${m.vswr.format(decimals: 4)},$r,$x',
      );
    }
    return sb.toString();
  }
}

/// Robust Touchstone `.s1p` parser supporting RI, MA, DB formats,
/// Hz/kHz/MHz/GHz units, inline `!` comments, reference impedance `R`,
/// duplicate frequency detection, and malformed-line reporting.
class TouchstoneParser {
  TouchstoneParser._();

  static S1PDataset parseS1P(String content, {String name = 'Imported S1P'}) {
    final lines = content.split(RegExp(r'\r?\n'));
    double freqMultiplier = 1e9; // Touchstone default GHz
    String freqUnit = 'GHZ';
    String format = 'MA'; // Touchstone default MA
    double referenceZ0 = 50.0;
    bool seenOptionLine = false;

    final byFreq = <double, S1PPoint>{};
    final warnings = <String>[];
    int skippedLines = 0;
    int duplicateCount = 0;

    for (final rawLine in lines) {
      // Strip inline Touchstone comments starting with '!'
      final commentIdx = rawLine.indexOf('!');
      final line = (commentIdx >= 0 ? rawLine.substring(0, commentIdx) : rawLine).trim();
      if (line.isEmpty) continue;

      if (line.startsWith('#')) {
        if (seenOptionLine) {
          warnings.add('Multiple option (#) lines found; using latest option line.');
        }
        seenOptionLine = true;
        final parts = line.substring(1).trim().split(RegExp(r'\s+'));
        for (int i = 0; i < parts.length; i++) {
          final p = parts[i].toUpperCase();
          if (p == 'HZ') {
            freqMultiplier = 1.0;
            freqUnit = 'HZ';
          } else if (p == 'KHZ') {
            freqMultiplier = 1e3;
            freqUnit = 'KHZ';
          } else if (p == 'MHZ') {
            freqMultiplier = 1e6;
            freqUnit = 'MHZ';
          } else if (p == 'GHZ') {
            freqMultiplier = 1e9;
            freqUnit = 'GHZ';
          } else if (p == 'MA' || p == 'RI' || p == 'DB') {
            format = p;
          } else if (p == 'S') {
            // Expected S-parameter type
          } else if (p == 'R' && i + 1 < parts.length) {
            final parsedR = double.tryParse(parts[i + 1]);
            if (parsedR != null && parsedR.isFinite && parsedR > 0) {
              referenceZ0 = parsedR;
              i++;
            } else {
              warnings.add('Invalid reference impedance R "${parts[i + 1]}"; keeping $referenceZ0 Ω.');
            }
          }
        }
        continue;
      }

      final tokens = line.split(RegExp(r'\s+'));
      if (tokens.length < 3) {
        skippedLines++;
        continue;
      }
      final f = double.tryParse(tokens[0]);
      final v1 = double.tryParse(tokens[1]);
      final v2 = double.tryParse(tokens[2]);
      if (f == null || v1 == null || v2 == null || !f.isFinite || !v1.isFinite || !v2.isFinite || f < 0) {
        skippedLines++;
        continue;
      }

      final freqHz = f * freqMultiplier;
      Complex s11;
      if (format == 'RI') {
        s11 = Complex(v1, v2);
      } else if (format == 'MA') {
        s11 = ComplexMath.fromPolar(v1, ComplexMath.degToRad(v2));
      } else {
        // DB: 20 log10(|S11|), angle in degrees
        final mag = math.pow(10.0, v1 / 20.0).toDouble();
        s11 = ComplexMath.fromPolar(mag, ComplexMath.degToRad(v2));
      }

      if (byFreq.containsKey(freqHz)) {
        duplicateCount++;
      }

      byFreq[freqHz] = S1PPoint(
        frequencyHz: freqHz,
        s11: ComplexMath.clean(s11),
        impedance: ReflectionCalculator.gammaToImpedance(s11, referenceZ0),
      );
    }

    if (!seenOptionLine) {
      warnings.add('No Touchstone option (#) line found; assumed # GHZ S MA R 50.');
    }
    if (skippedLines > 0) {
      warnings.add('Skipped $skippedLines malformed or incomplete data line(s).');
    }
    if (duplicateCount > 0) {
      warnings.add('Found $duplicateCount duplicate frequency entry(ies); kept last value per frequency.');
    }

    final points = byFreq.values.toList()..sort((a, b) => a.frequencyHz.compareTo(b.frequencyHz));
    if (points.isEmpty) {
      throw const FormatException('No valid S1P frequency points found in file.');
    }

    return S1PDataset(
      name: name,
      originalFormat: format,
      originalFreqUnit: freqUnit,
      referenceZ0: referenceZ0,
      points: points,
      warnings: warnings,
      skippedLines: skippedLines,
      duplicateFrequencies: duplicateCount,
    );
  }
}
