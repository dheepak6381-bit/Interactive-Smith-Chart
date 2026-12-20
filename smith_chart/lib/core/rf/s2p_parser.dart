import 'dart:math' as math;
import 'package:complex/complex.dart';
import 'complex_math.dart';

/// 2×2 complex matrix for two-port S, Z, Y, and ABCD parameters.
class ComplexMatrix2x2 {
  final Complex m11, m12, m21, m22;

  const ComplexMatrix2x2(this.m11, this.m12, this.m21, this.m22);

  Complex get determinant => m11 * m22 - m12 * m21;
}

/// A single validated frequency point from a Touchstone `.s2p` file.
/// Standard Touchstone ordering: `freq  S11  S21  S12  S22`.
class S2PPoint {
  final double frequencyHz;
  final ComplexMatrix2x2 s;
  final double referenceZ0;

  const S2PPoint({
    required this.frequencyHz,
    required this.s,
    required this.referenceZ0,
  });

  double get s11Mag => s.m11.abs();
  double get s21Mag => s.m21.abs();
  double get s12Mag => s.m12.abs();
  double get s22Mag => s.m22.abs();

  RfScalar get returnLossDb {
    if (s11Mag <= RfConstants.matchTolerance) return const RfScalar.infinite('Perfect input match');
    return RfScalar.finite(-20.0 * ComplexMath.log10(s11Mag));
  }

  RfScalar get insertionLossDb {
    if (s21Mag <= RfConstants.epsilon) return const RfScalar.infinite('Zero transmission');
    return RfScalar.finite(-20.0 * ComplexMath.log10(s21Mag));
  }

  /// Checks passive power condition at Port 1: `|S11|^2 + |S21|^2 <= 1 + tol`.
  bool get isPassivePort1 => (s11Mag * s11Mag + s21Mag * s21Mag) <= 1.0 + 1e-6;

  /// Converts S-parameters to Z-parameters (Ω). Returns `null` if singular.
  ComplexMatrix2x2? toZParameters() {
    final z0 = Complex(referenceZ0, 0.0);
    final one = ComplexMath.one;
    final den = (one - s.m11) * (one - s.m22) - s.m12 * s.m21;
    if (den.abs() <= RfConstants.epsilon) return null;

    final z11 = z0 * (((one + s.m11) * (one - s.m22) + s.m12 * s.m21) / den);
    final z12 = z0 * ((Complex(2.0, 0.0) * s.m12) / den);
    final z21 = z0 * ((Complex(2.0, 0.0) * s.m21) / den);
    final z22 = z0 * (((one - s.m11) * (one + s.m22) + s.m12 * s.m21) / den);
    return ComplexMatrix2x2(
      ComplexMath.clean(z11),
      ComplexMath.clean(z12),
      ComplexMath.clean(z21),
      ComplexMath.clean(z22),
    );
  }

  /// Converts S-parameters to Y-parameters (Siemens). Returns `null` if singular.
  ComplexMatrix2x2? toYParameters() {
    final y0 = Complex(1.0 / referenceZ0, 0.0);
    final one = ComplexMath.one;
    final den = (one + s.m11) * (one + s.m22) - s.m12 * s.m21;
    if (den.abs() <= RfConstants.epsilon) return null;

    final y11 = y0 * (((one - s.m11) * (one + s.m22) + s.m12 * s.m21) / den);
    final y12 = y0 * ((Complex(-2.0, 0.0) * s.m12) / den);
    final y21 = y0 * ((Complex(-2.0, 0.0) * s.m21) / den);
    final y22 = y0 * (((one + s.m11) * (one - s.m22) + s.m12 * s.m21) / den);
    return ComplexMatrix2x2(
      ComplexMath.clean(y11),
      ComplexMath.clean(y12),
      ComplexMath.clean(y21),
      ComplexMath.clean(y22),
    );
  }

  /// Converts S-parameters to ABCD (chain) parameters. Returns `null` if `S21 == 0`.
  ComplexMatrix2x2? toAbcdParameters() {
    if (s.m21.abs() <= RfConstants.epsilon) return null;
    final twoS21 = Complex(2.0, 0.0) * s.m21;
    final one = ComplexMath.one;
    final z0 = Complex(referenceZ0, 0.0);

    final a = ((one + s.m11) * (one - s.m22) + s.m12 * s.m21) / twoS21;
    final b = z0 * (((one + s.m11) * (one + s.m22) - s.m12 * s.m21) / twoS21);
    final c = (Complex(1.0 / referenceZ0, 0.0)) * (((one - s.m11) * (one - s.m22) - s.m12 * s.m21) / twoS21);
    final d = ((one - s.m11) * (one + s.m22) + s.m12 * s.m21) / twoS21;
    return ComplexMatrix2x2(
      ComplexMath.clean(a),
      ComplexMath.clean(b),
      ComplexMath.clean(c),
      ComplexMath.clean(d),
    );
  }
}

class S2PDataset {
  final String name;
  final String originalFormat; // RI, MA, DB
  final String originalFreqUnit; // HZ, KHZ, MHZ, GHZ
  final double referenceZ0;
  final List<S2PPoint> points;
  final List<String> warnings;

  const S2PDataset({
    required this.name,
    required this.originalFormat,
    required this.originalFreqUnit,
    required this.referenceZ0,
    required this.points,
    this.warnings = const [],
  });

  bool get isEmpty => points.isEmpty;

  String toCsv() {
    final sb = StringBuffer();
    sb.writeln('Frequency_Hz,S11_Mag,S21_Mag,S12_Mag,S22_Mag,RL_dB,IL_dB,PassivePort1');
    for (final p in points) {
      sb.writeln(
        '${p.frequencyHz.toStringAsFixed(2)},${p.s11Mag.toStringAsFixed(6)},${p.s21Mag.toStringAsFixed(6)},'
        '${p.s12Mag.toStringAsFixed(6)},${p.s22Mag.toStringAsFixed(6)},'
        '${p.returnLossDb.format(decimals: 4)},${p.insertionLossDb.format(decimals: 4)},${p.isPassivePort1}',
      );
    }
    return sb.toString();
  }
}

class S2PParser {
  S2PParser._();

  static Complex _parsePair(double v1, double v2, String format) {
    if (format == 'RI') return Complex(v1, v2);
    if (format == 'MA') return ComplexMath.fromPolar(v1, ComplexMath.degToRad(v2));
    // DB
    final mag = math.pow(10.0, v1 / 20.0).toDouble();
    return ComplexMath.fromPolar(mag, ComplexMath.degToRad(v2));
  }

  /// Parses standard single-line Touchstone `.s2p` (`freq S11 S21 S12 S22`).
  static S2PDataset parse(String content, {String name = 'Imported S2P'}) {
    final lines = content.split(RegExp(r'\r?\n'));
    double freqMult = 1e9;
    String freqUnit = 'GHZ';
    String format = 'MA';
    double refZ0 = 50.0;
    final warnings = <String>[];
    final byFreq = <double, S2PPoint>{};
    int skipped = 0;

    for (final raw in lines) {
      final idx = raw.indexOf('!');
      final line = (idx >= 0 ? raw.substring(0, idx) : raw).trim();
      if (line.isEmpty) continue;

      if (line.startsWith('#')) {
        final parts = line.substring(1).trim().split(RegExp(r'\s+'));
        for (int i = 0; i < parts.length; i++) {
          final p = parts[i].toUpperCase();
          if (p == 'HZ') {
            freqMult = 1.0;
            freqUnit = 'HZ';
          } else if (p == 'KHZ') {
            freqMult = 1e3;
            freqUnit = 'KHZ';
          } else if (p == 'MHZ') {
            freqMult = 1e6;
            freqUnit = 'MHZ';
          } else if (p == 'GHZ') {
            freqMult = 1e9;
            freqUnit = 'GHZ';
          } else if (p == 'RI' || p == 'MA' || p == 'DB') {
            format = p;
          } else if (p == 'R' && i + 1 < parts.length) {
            final parsedR = double.tryParse(parts[i + 1]);
            if (parsedR != null && parsedR.isFinite && parsedR > 0) {
              refZ0 = parsedR;
              i++;
            }
          }
        }
        continue;
      }

      final t = line.split(RegExp(r'\s+'));
      if (t.length < 9) {
        skipped++;
        continue;
      }
      final nums = t.take(9).map(double.tryParse).toList();
      if (nums.any((n) => n == null || !n.isFinite) || nums[0]! < 0) {
        skipped++;
        continue;
      }

      final freqHz = nums[0]! * freqMult;
      final s11 = _parsePair(nums[1]!, nums[2]!, format);
      final s21 = _parsePair(nums[3]!, nums[4]!, format);
      final s12 = _parsePair(nums[5]!, nums[6]!, format);
      final s22 = _parsePair(nums[7]!, nums[8]!, format);

      byFreq[freqHz] = S2PPoint(
        frequencyHz: freqHz,
        s: ComplexMatrix2x2(s11, s21, s12, s22),
        referenceZ0: refZ0,
      );
    }

    if (skipped > 0) warnings.add('Skipped $skipped malformed or incomplete S2P line(s).');
    final pts = byFreq.values.toList()..sort((a, b) => a.frequencyHz.compareTo(b.frequencyHz));
    if (pts.isEmpty) throw const FormatException('No valid S2P frequency points found.');

    return S2PDataset(
      name: name,
      originalFormat: format,
      originalFreqUnit: freqUnit,
      referenceZ0: refZ0,
      points: pts,
      warnings: warnings,
    );
  }
}
