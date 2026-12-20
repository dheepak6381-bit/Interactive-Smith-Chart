import 'dart:math' as math;
import 'complex_math.dart';

/// SI unit conversion helpers for RF engineering quantities.
class UnitConverter {
  UnitConverter._();

  // Frequency
  static double freqToHz(double value, String unit) {
    switch (unit.trim().toLowerCase()) {
      case 'hz':
        return value;
      case 'khz':
        return value * 1e3;
      case 'mhz':
        return value * 1e6;
      case 'ghz':
        return value * 1e9;
      default:
        throw ArgumentError('Unsupported frequency unit: $unit');
    }
  }

  static String formatFrequency(double freqHz, {int decimals = 3}) {
    if (!freqHz.isFinite || freqHz < 0) return 'Invalid';
    if (freqHz >= 1e9) return '${(freqHz / 1e9).toStringAsFixed(decimals)} GHz';
    if (freqHz >= 1e6) return '${(freqHz / 1e6).toStringAsFixed(decimals)} MHz';
    if (freqHz >= 1e3) return '${(freqHz / 1e3).toStringAsFixed(decimals)} kHz';
    return '${freqHz.toStringAsFixed(decimals)} Hz';
  }

  // Inductance (SI: Henry)
  static double nHToH(double nH) => nH * 1e-9;
  static double hToNH(double h) => h * 1e9;
  static double uHToH(double uH) => uH * 1e-6;
  static double hToUH(double h) => h * 1e6;

  // Capacitance (SI: Farad)
  static double pFToF(double pF) => pF * 1e-12;
  static double fToPF(double f) => f * 1e12;
  static double nFToF(double nF) => nF * 1e-9;
  static double fToNF(double f) => f * 1e9;

  // Length (SI: Meter)
  static double mmToM(double mm) => mm * 1e-3;
  static double mToMm(double m) => m * 1e3;
  static double cmToM(double cm) => cm * 1e-2;
  static double mToCm(double m) => m * 1e2;

  // Power / dB
  static double wattsToDbm(double watts) {
    if (!watts.isFinite || watts <= 0) return double.negativeInfinity;
    return 10.0 * ComplexMath.log10(watts * 1000.0);
  }

  static double dbmToWatts(double dbm) {
    if (!dbm.isFinite) return 0.0;
    return 1e-3 * math.pow(10.0, dbm / 10.0).toDouble();
  }

  static double dbToLinearMag(double db) => math.pow(10.0, db / 20.0).toDouble();

  static double linearMagToDb(double mag) {
    if (!mag.isFinite || mag <= 0) return double.negativeInfinity;
    return 20.0 * ComplexMath.log10(mag);
  }
}
