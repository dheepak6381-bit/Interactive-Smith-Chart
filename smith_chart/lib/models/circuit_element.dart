import 'dart:math' as math;
import 'package:complex/complex.dart';

enum ElementType {
  load,
  seriesResistor,
  shuntResistor,
  seriesInductor,
  seriesCapacitor,
  shuntInductor,
  shuntCapacitor,
  transmissionLine,
  shortStub,
  openStub,
}

abstract class CircuitElement {
  String id;
  ElementType type;
  double value; // Primary value (H, F, Ohm, Length)
  String unit; // nH, pF, m, etc.

  CircuitElement({
    required this.id,
    required this.type,
    required this.value,
    required this.unit,
  });

  /// Calculates the impedance *after* this component is applied to [zPrev].
  /// [zPrev] is the impedance of the circuit *before* this component.
  /// [freq] is the frequency in Hz.
  /// [zo] is the system characteristic impedance (usually 50).
  Complex calculateImpedance(Complex zPrev, double freq, double zo);

  String get displayName;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type.name,
      'value': value,
      'unit': unit,
    };
  }

  factory CircuitElement.fromJson(Map<String, dynamic> json) {
    final typeStr = json['type'] as String;
    final type = ElementType.values.firstWhere((e) => e.name == typeStr);
    
    switch (type) {
      case ElementType.load:
        return LoadElement(
          value: (json['value'] as num).toDouble(),
          imaginaryValue: (json['imaginaryValue'] as num?)?.toDouble() ?? 0.0,
        );
      case ElementType.seriesInductor:
        return SeriesInductor(id: json['id'], inductance: (json['value'] as num).toDouble());
      case ElementType.seriesCapacitor:
        return SeriesCapacitor(id: json['id'], capacitance: (json['value'] as num).toDouble());
      case ElementType.shuntInductor:
        return ShuntInductor(id: json['id'], inductance: (json['value'] as num).toDouble());
      case ElementType.shuntCapacitor:
        return ShuntCapacitor(id: json['id'], capacitance: (json['value'] as num).toDouble());
      case ElementType.seriesResistor:
        return SeriesResistor(id: json['id'], resistance: (json['value'] as num).toDouble());
      case ElementType.shuntResistor:
        return ShuntResistor(id: json['id'], resistance: (json['value'] as num).toDouble());
      case ElementType.transmissionLine:
        return TransmissionLine(
          id: json['id'],
          length: (json['value'] as num).toDouble(),
          velocityFactor: (json['velocityFactor'] as num?)?.toDouble() ?? 1.0,
          isElectricalLength: json['isElectricalLength'] ?? false,
        );
      case ElementType.shortStub:
        return ShortStub(
          id: json['id'],
          length: (json['value'] as num).toDouble(),
          velocityFactor: (json['velocityFactor'] as num?)?.toDouble() ?? 1.0,
          isElectricalLength: json['isElectricalLength'] ?? false,
        );
      case ElementType.openStub:
        return OpenStub(
          id: json['id'],
          length: (json['value'] as num).toDouble(),
          velocityFactor: (json['velocityFactor'] as num?)?.toDouble() ?? 1.0,
          isElectricalLength: json['isElectricalLength'] ?? false,
        );
    }
  }
}

/// The initial Load or "Black Box"
class LoadElement extends CircuitElement {
  double imaginaryValue; // X or imaginary part (Ohms)
  Map<double, Complex>? s1pData; // Frequency (Hz) -> Impedance

  LoadElement({
    required super.value, // Real part (R)
    this.imaginaryValue = 0.0,
    this.s1pData,
  }) : super(id: 'load', type: ElementType.load, unit: 'Ohms');

  @override
  Complex calculateImpedance(Complex zPrev, double freq, double zo) {
    if (s1pData != null && s1pData!.isNotEmpty) {
      // Find the closest frequency (or exact match)
      final freqs = s1pData!.keys.toList()..sort();
      if (freq <= freqs.first) return s1pData![freqs.first]!;
      if (freq >= freqs.last) return s1pData![freqs.last]!;
      
      // Interpolate
      for (int i = 0; i < freqs.length - 1; i++) {
        if (freq >= freqs[i] && freq <= freqs[i+1]) {
          double f1 = freqs[i];
          double f2 = freqs[i+1];
          double t = (freq - f1) / (f2 - f1);
          Complex z1 = s1pData![f1]!;
          Complex z2 = s1pData![f2]!;
          return Complex(
            z1.real + (z2.real - z1.real) * t,
            z1.imaginary + (z2.imaginary - z1.imaginary) * t,
          );
        }
      }
    }
    // The load ignores zPrev, it IS the starting point.
    return Complex(value, imaginaryValue);
  }

  @override
  String get displayName => s1pData != null ? 'S1P Load' : 'Load';

  @override
  Map<String, dynamic> toJson() {
    final map = super.toJson();
    map['imaginaryValue'] = imaginaryValue;
    // Note: We're not serializing s1pData for cloud saves to keep JSON small,
    // or we could serialize it if we want. For now, skipping.
    return map;
  }
}

class SeriesInductor extends CircuitElement {
  SeriesInductor({required super.id, required double inductance})
    : super(
        type: ElementType.seriesInductor,
        value: inductance,
        unit: 'nH',
      );

  @override
  Complex calculateImpedance(Complex zPrev, double freq, double zo) {
    double lHenries = value * 1e-9;
    double reactance = 2 * math.pi * freq * lHenries;
    return zPrev + Complex(0, reactance);
  }

  @override
  String get displayName => 'Series Inductor';
}

class SeriesCapacitor extends CircuitElement {
  SeriesCapacitor({required super.id, required double capacitance})
    : super(
        type: ElementType.seriesCapacitor,
        value: capacitance,
        unit: 'pF',
      );

  @override
  Complex calculateImpedance(Complex zPrev, double freq, double zo) {
    double cFarads = value * 1e-12;
    double reactance = -1.0 / (2 * math.pi * freq * cFarads);
    return zPrev + Complex(0, reactance);
  }

  @override
  String get displayName => 'Series Capacitor';
}

class ShuntInductor extends CircuitElement {
  ShuntInductor({required super.id, required double inductance})
    : super(
        type: ElementType.shuntInductor,
        value: inductance,
        unit: 'nH',
      );

  @override
  Complex calculateImpedance(Complex zPrev, double freq, double zo) {
    Complex yPrev = Complex.one / zPrev;
    double lHenries = value * 1e-9;
    double susceptance = -1.0 / (2 * math.pi * freq * lHenries);
    Complex yNew = yPrev + Complex(0, susceptance);
    return Complex.one / yNew;
  }

  @override
  String get displayName => 'Shunt Inductor';
}

class ShuntCapacitor extends CircuitElement {
  ShuntCapacitor({required super.id, required double capacitance})
    : super(
        type: ElementType.shuntCapacitor,
        value: capacitance,
        unit: 'pF',
      );

  @override
  Complex calculateImpedance(Complex zPrev, double freq, double zo) {
    Complex yPrev = Complex.one / zPrev;
    double cFarads = value * 1e-12;
    double susceptance = 2 * math.pi * freq * cFarads;
    Complex yNew = yPrev + Complex(0, susceptance);
    return Complex.one / yNew;
  }

  @override
  String get displayName => 'Shunt Capacitor';
}

class SeriesResistor extends CircuitElement {
  SeriesResistor({required super.id, required double resistance})
    : super(
        type: ElementType.seriesResistor,
        value: resistance,
        unit: 'Ohm',
      );

  @override
  Complex calculateImpedance(Complex zPrev, double freq, double zo) {
    return zPrev + Complex(value, 0);
  }

  @override
  String get displayName => 'Series Resistor';
}

class ShuntResistor extends CircuitElement {
  ShuntResistor({required super.id, required double resistance})
    : super(
        type: ElementType.shuntResistor,
        value: resistance,
        unit: 'Ohm',
      );

  @override
  Complex calculateImpedance(Complex zPrev, double freq, double zo) {
    Complex yPrev = Complex.one / zPrev;
    if (value == 0) return Complex.zero; 
    Complex yNew = yPrev + Complex(1.0 / value, 0);
    return Complex.one / yNew;
  }

  @override
  String get displayName => 'Shunt Resistor';
}

class TransmissionLine extends CircuitElement {
  final double velocityFactor;
  final bool isElectricalLength;

  TransmissionLine({
    required super.id,
    required double length,
    this.velocityFactor = 1.0, 
    this.isElectricalLength = false,
  }) : super(
         type: ElementType.transmissionLine,
         value: length,
         unit: isElectricalLength ? 'λ' : 'm',
       );

  @override
  Complex calculateImpedance(Complex zPrev, double freq, double zo) {
    double betaL;
    if (isElectricalLength) {
      betaL = 2 * math.pi * value;
    } else {
      final c = 299792458.0; 
      final lambda = (c * velocityFactor) / freq;
      final beta = 2 * math.pi / lambda;
      betaL = beta * value; 
    }

    final t = math.tan(betaL);
    final jZoTan = Complex(0, zo * t);
    final jZLTan = zPrev * Complex(0, t); 

    final numerator = zPrev + jZoTan;
    final denominator = Complex(zo, 0) + jZLTan;

    return Complex(zo, 0) * (numerator / denominator);
  }

  @override
  String get displayName => 'Transmission Line';

  @override
  Map<String, dynamic> toJson() {
    final map = super.toJson();
    map['velocityFactor'] = velocityFactor;
    map['isElectricalLength'] = isElectricalLength;
    return map;
  }
}

class ShortStub extends CircuitElement {
  final double velocityFactor;
  final bool isElectricalLength;

  ShortStub({
    required super.id,
    required double length,
    this.velocityFactor = 1.0,
    this.isElectricalLength = false,
  }) : super(
         type: ElementType.shortStub,
         value: length,
         unit: isElectricalLength ? 'λ' : 'm',
       );

  @override
  Complex calculateImpedance(Complex zPrev, double freq, double zo) {
    double betaL;
    if (isElectricalLength) {
      betaL = 2 * math.pi * value;
    } else {
      final c = 299792458.0;
      final lambda = (c * velocityFactor) / freq;
      final beta = 2 * math.pi / lambda;
      betaL = beta * value;
    }

    final zStub = Complex(0, zo * math.tan(betaL));
    final yPrev = Complex.one / zPrev;

    if (zStub.abs() < 1e-9) {
      return Complex.zero;
    }

    final yStub = Complex.one / zStub;
    final yNew = yPrev + yStub;

    return Complex.one / yNew;
  }

  @override
  String get displayName => 'Shunt Short Stub';

  @override
  Map<String, dynamic> toJson() {
    final map = super.toJson();
    map['velocityFactor'] = velocityFactor;
    map['isElectricalLength'] = isElectricalLength;
    return map;
  }
}

class OpenStub extends CircuitElement {
  final double velocityFactor;
  final bool isElectricalLength;

  OpenStub({
    required super.id,
    required double length,
    this.velocityFactor = 1.0,
    this.isElectricalLength = false,
  }) : super(
         type: ElementType.openStub,
         value: length,
         unit: isElectricalLength ? 'λ' : 'm',
       );

  @override
  Complex calculateImpedance(Complex zPrev, double freq, double zo) {
    double betaL;
    if (isElectricalLength) {
      betaL = 2 * math.pi * value;
    } else {
      final c = 299792458.0;
      final lambda = (c * velocityFactor) / freq;
      final beta = 2 * math.pi / lambda;
      betaL = beta * value;
    }

    double t = math.tan(betaL);
    if (t.abs() < 1e-9) {
      return zPrev;
    }

    final zStub = Complex(0, -zo / t);
    final yPrev = Complex.one / zPrev;
    final yStub = Complex.one / zStub;
    final yNew = yPrev + yStub;

    return Complex.one / yNew;
  }

  @override
  String get displayName => 'Shunt Open Stub';

  @override
  Map<String, dynamic> toJson() {
    final map = super.toJson();
    map['velocityFactor'] = velocityFactor;
    map['isElectricalLength'] = isElectricalLength;
    return map;
  }
}
