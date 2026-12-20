import 'package:complex/complex.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';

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
  double value; // Primary value (nH, pF, Ω, m, or λ)
  String unit; // nH, pF, Ω, m, λ

  CircuitElement({
    required this.id,
    required this.type,
    required this.value,
    required this.unit,
  });

  /// Converts this UI/domain model into the pure Dart [RfElementSpec].
  RfElementSpec toSpec({double? fallbackDesignFreqHz});

  /// Calculates the impedance *after* this component is applied to [zPrev].
  /// Delegates to the single authoritative [NetworkSolver].
  Complex calculateImpedance(Complex zPrev, double freq, double zo, {bool physicalSweepMode = false, double? designFrequencyHz}) {
    final res = NetworkSolver.applyElement(
      el: toSpec(fallbackDesignFreqHz: designFrequencyHz),
      zPrev: ImpedanceValue.fromComplex(zPrev),
      frequencyHz: freq,
      systemZ0: zo,
      physicalSweepMode: physicalSweepMode,
      fallbackDesignFreqHz: designFrequencyHz,
    );
    if (res.isOpen) return const Complex(double.infinity, 0.0);
    if (res.isShort) return ComplexMath.zero;
    if (res.isInvalid) return const Complex(double.nan, double.nan);
    return res.value!;
  }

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
        S1PDataset? ds;
        Map<double, Complex>? legacyData;
        if (json['s1pDataset'] is Map<String, dynamic>) {
          ds = S1PDataset.fromJson(json['s1pDataset'] as Map<String, dynamic>);
          legacyData = {
            for (final p in ds.points)
              if (p.impedance.isFinite) p.frequencyHz: p.impedance.value!,
          };
        }
        return LoadElement(
          value: (json['value'] as num).toDouble(),
          imaginaryValue: (json['imaginaryValue'] as num?)?.toDouble() ?? 0.0,
          s1pData: legacyData,
          s1pDataset: ds,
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
          designFrequencyHz: (json['designFrequencyHz'] as num?)?.toDouble(),
          characteristicImpedance: (json['characteristicImpedance'] as num?)?.toDouble(),
          attenuationDbPerMeter: (json['attenuationDbPerMeter'] as num?)?.toDouble() ?? 0.0,
        );
      case ElementType.shortStub:
        return ShortStub(
          id: json['id'],
          length: (json['value'] as num).toDouble(),
          velocityFactor: (json['velocityFactor'] as num?)?.toDouble() ?? 1.0,
          isElectricalLength: json['isElectricalLength'] ?? false,
          designFrequencyHz: (json['designFrequencyHz'] as num?)?.toDouble(),
          characteristicImpedance: (json['characteristicImpedance'] as num?)?.toDouble(),
          attenuationDbPerMeter: (json['attenuationDbPerMeter'] as num?)?.toDouble() ?? 0.0,
        );
      case ElementType.openStub:
        return OpenStub(
          id: json['id'],
          length: (json['value'] as num).toDouble(),
          velocityFactor: (json['velocityFactor'] as num?)?.toDouble() ?? 1.0,
          isElectricalLength: json['isElectricalLength'] ?? false,
          designFrequencyHz: (json['designFrequencyHz'] as num?)?.toDouble(),
          characteristicImpedance: (json['characteristicImpedance'] as num?)?.toDouble(),
          attenuationDbPerMeter: (json['attenuationDbPerMeter'] as num?)?.toDouble() ?? 0.0,
        );
    }
  }
}

/// The initial Load or measured S1P one-port termination.
class LoadElement extends CircuitElement {
  double imaginaryValue; // X (Ohms)
  Map<double, Complex>? s1pData; // Legacy Frequency (Hz) -> Impedance
  S1PDataset? s1pDataset; // Full validated Touchstone dataset (persisted)

  LoadElement({
    required super.value, // Real part R (Ohms)
    this.imaginaryValue = 0.0,
    this.s1pData,
    this.s1pDataset,
  }) : super(id: 'load', type: ElementType.load, unit: 'Ω');

  /// Evaluates load impedance at [freq] without silent averaging or extrapolation.
  ({ImpedanceValue impedance, bool isOutOfRange, String? warning}) evaluateLoad(double freq) {
    if (s1pDataset != null && !s1pDataset!.isEmpty) {
      final res = s1pDataset!.evaluateAt(freq);
      return (impedance: res.impedance, isOutOfRange: res.isOutOfRange, warning: res.warning);
    }
    if (s1pData != null && s1pData!.isNotEmpty) {
      final freqs = s1pData!.keys.toList()..sort();
      if (freq < freqs.first || freq > freqs.last) {
        return (
          impedance: const ImpedanceValue.invalid('Frequency outside measured S1P range.'),
          isOutOfRange: true,
          warning: 'Selected frequency is outside imported S1P range. Extrapolation disabled.',
        );
      }
      for (int i = 0; i < freqs.length; i++) {
        if ((freqs[i] - freq).abs() <= 1e-6) {
          return (impedance: ImpedanceValue.fromComplex(s1pData![freqs[i]]!), isOutOfRange: false, warning: null);
        }
        if (i < freqs.length - 1 && freq > freqs[i] && freq < freqs[i + 1]) {
          final f1 = freqs[i];
          final f2 = freqs[i + 1];
          final t = (freq - f1) / (f2 - f1);
          final z1 = s1pData![f1]!;
          final z2 = s1pData![f2]!;
          return (
            impedance: ImpedanceValue.fromComplex(Complex(
              z1.real + (z2.real - z1.real) * t,
              z1.imaginary + (z2.imaginary - z1.imaginary) * t,
            )),
            isOutOfRange: false,
            warning: null,
          );
        }
      }
    }
    return (impedance: ImpedanceValue.fromComplex(Complex(value, imaginaryValue)), isOutOfRange: false, warning: null);
  }

  @override
  RfElementSpec toSpec({double? fallbackDesignFreqHz}) {
    final freq = fallbackDesignFreqHz;
    if (freq != null && (s1pDataset != null || (s1pData != null && s1pData!.isNotEmpty))) {
      final evaluated = evaluateLoad(freq);
      if (evaluated.impedance.isFinite) {
        return RfElementSpec(
          id: id,
          kind: RfElementKind.load,
          value: evaluated.impedance.value!.real,
          imaginaryValue: evaluated.impedance.value!.imaginary,
        );
      }
    }
    return RfElementSpec(
      id: id,
      kind: RfElementKind.load,
      value: value,
      imaginaryValue: imaginaryValue,
    );
  }

  @override
  Complex calculateImpedance(Complex zPrev, double freq, double zo, {bool physicalSweepMode = false, double? designFrequencyHz}) {
    final eval = evaluateLoad(freq);
    if (eval.impedance.isOpen) return const Complex(double.infinity, 0.0);
    if (eval.impedance.isShort) return ComplexMath.zero;
    if (eval.impedance.isInvalid) return const Complex(double.nan, double.nan);
    return eval.impedance.value!;
  }

  @override
  String get displayName => (s1pDataset != null || (s1pData != null && s1pData!.isNotEmpty)) ? 'S1P Load' : 'Load';

  @override
  Map<String, dynamic> toJson() {
    final map = super.toJson();
    map['imaginaryValue'] = imaginaryValue;
    if (s1pDataset != null) {
      map['s1pDataset'] = s1pDataset!.toJson();
    }
    return map;
  }
}

class SeriesInductor extends CircuitElement {
  SeriesInductor({required super.id, required double inductance})
      : super(type: ElementType.seriesInductor, value: inductance, unit: 'nH');

  @override
  RfElementSpec toSpec({double? fallbackDesignFreqHz}) =>
      RfElementSpec(id: id, kind: RfElementKind.seriesInductor, value: value);

  @override
  String get displayName => 'Series Inductor';
}

class SeriesCapacitor extends CircuitElement {
  SeriesCapacitor({required super.id, required double capacitance})
      : super(type: ElementType.seriesCapacitor, value: capacitance, unit: 'pF');

  @override
  RfElementSpec toSpec({double? fallbackDesignFreqHz}) =>
      RfElementSpec(id: id, kind: RfElementKind.seriesCapacitor, value: value);

  @override
  String get displayName => 'Series Capacitor';
}

class ShuntInductor extends CircuitElement {
  ShuntInductor({required super.id, required double inductance})
      : super(type: ElementType.shuntInductor, value: inductance, unit: 'nH');

  @override
  RfElementSpec toSpec({double? fallbackDesignFreqHz}) =>
      RfElementSpec(id: id, kind: RfElementKind.shuntInductor, value: value);

  @override
  String get displayName => 'Shunt Inductor';
}

class ShuntCapacitor extends CircuitElement {
  ShuntCapacitor({required super.id, required double capacitance})
      : super(type: ElementType.shuntCapacitor, value: capacitance, unit: 'pF');

  @override
  RfElementSpec toSpec({double? fallbackDesignFreqHz}) =>
      RfElementSpec(id: id, kind: RfElementKind.shuntCapacitor, value: value);

  @override
  String get displayName => 'Shunt Capacitor';
}

class SeriesResistor extends CircuitElement {
  SeriesResistor({required super.id, required double resistance})
      : super(type: ElementType.seriesResistor, value: resistance, unit: 'Ω');

  @override
  RfElementSpec toSpec({double? fallbackDesignFreqHz}) =>
      RfElementSpec(id: id, kind: RfElementKind.seriesResistor, value: value);

  @override
  String get displayName => 'Series Resistor';
}

class ShuntResistor extends CircuitElement {
  ShuntResistor({required super.id, required double resistance})
      : super(type: ElementType.shuntResistor, value: resistance, unit: 'Ω');

  @override
  RfElementSpec toSpec({double? fallbackDesignFreqHz}) =>
      RfElementSpec(id: id, kind: RfElementKind.shuntResistor, value: value);

  @override
  String get displayName => 'Shunt Resistor';
}

class TransmissionLine extends CircuitElement {
  final double velocityFactor;
  final bool isElectricalLength;
  final double? designFrequencyHz;
  final double? characteristicImpedance;
  final double attenuationDbPerMeter;

  TransmissionLine({
    required super.id,
    required double length,
    this.velocityFactor = 1.0,
    this.isElectricalLength = false,
    this.designFrequencyHz,
    this.characteristicImpedance,
    this.attenuationDbPerMeter = 0.0,
  }) : super(
          type: ElementType.transmissionLine,
          value: length,
          unit: isElectricalLength ? 'λ' : 'm',
        );

  @override
  RfElementSpec toSpec({double? fallbackDesignFreqHz}) => RfElementSpec(
        id: id,
        kind: RfElementKind.transmissionLine,
        value: value,
        velocityFactor: velocityFactor,
        isElectricalLength: isElectricalLength,
        designFrequencyHz: designFrequencyHz ?? fallbackDesignFreqHz,
        characteristicImpedance: characteristicImpedance,
        attenuationDbPerMeter: attenuationDbPerMeter,
      );

  @override
  String get displayName => characteristicImpedance != null
      ? 'TL (Z₀=${characteristicImpedance!.toStringAsFixed(1)}Ω)'
      : 'Transmission Line';

  @override
  Map<String, dynamic> toJson() {
    final map = super.toJson();
    map['velocityFactor'] = velocityFactor;
    map['isElectricalLength'] = isElectricalLength;
    if (designFrequencyHz != null) map['designFrequencyHz'] = designFrequencyHz;
    if (characteristicImpedance != null) map['characteristicImpedance'] = characteristicImpedance;
    if (attenuationDbPerMeter != 0.0) map['attenuationDbPerMeter'] = attenuationDbPerMeter;
    return map;
  }
}

class ShortStub extends CircuitElement {
  final double velocityFactor;
  final bool isElectricalLength;
  final double? designFrequencyHz;
  final double? characteristicImpedance;
  final double attenuationDbPerMeter;

  ShortStub({
    required super.id,
    required double length,
    this.velocityFactor = 1.0,
    this.isElectricalLength = false,
    this.designFrequencyHz,
    this.characteristicImpedance,
    this.attenuationDbPerMeter = 0.0,
  }) : super(
          type: ElementType.shortStub,
          value: length,
          unit: isElectricalLength ? 'λ' : 'm',
        );

  @override
  RfElementSpec toSpec({double? fallbackDesignFreqHz}) => RfElementSpec(
        id: id,
        kind: RfElementKind.shortStub,
        value: value,
        velocityFactor: velocityFactor,
        isElectricalLength: isElectricalLength,
        designFrequencyHz: designFrequencyHz ?? fallbackDesignFreqHz,
        characteristicImpedance: characteristicImpedance,
        attenuationDbPerMeter: attenuationDbPerMeter,
      );

  @override
  String get displayName => 'Shunt Short Stub';

  @override
  Map<String, dynamic> toJson() {
    final map = super.toJson();
    map['velocityFactor'] = velocityFactor;
    map['isElectricalLength'] = isElectricalLength;
    if (designFrequencyHz != null) map['designFrequencyHz'] = designFrequencyHz;
    if (characteristicImpedance != null) map['characteristicImpedance'] = characteristicImpedance;
    if (attenuationDbPerMeter != 0.0) map['attenuationDbPerMeter'] = attenuationDbPerMeter;
    return map;
  }
}

class OpenStub extends CircuitElement {
  final double velocityFactor;
  final bool isElectricalLength;
  final double? designFrequencyHz;
  final double? characteristicImpedance;
  final double attenuationDbPerMeter;

  OpenStub({
    required super.id,
    required double length,
    this.velocityFactor = 1.0,
    this.isElectricalLength = false,
    this.designFrequencyHz,
    this.characteristicImpedance,
    this.attenuationDbPerMeter = 0.0,
  }) : super(
          type: ElementType.openStub,
          value: length,
          unit: isElectricalLength ? 'λ' : 'm',
        );

  @override
  RfElementSpec toSpec({double? fallbackDesignFreqHz}) => RfElementSpec(
        id: id,
        kind: RfElementKind.openStub,
        value: value,
        velocityFactor: velocityFactor,
        isElectricalLength: isElectricalLength,
        designFrequencyHz: designFrequencyHz ?? fallbackDesignFreqHz,
        characteristicImpedance: characteristicImpedance,
        attenuationDbPerMeter: attenuationDbPerMeter,
      );

  @override
  String get displayName => 'Shunt Open Stub';

  @override
  Map<String, dynamic> toJson() {
    final map = super.toJson();
    map['velocityFactor'] = velocityFactor;
    map['isElectricalLength'] = isElectricalLength;
    if (designFrequencyHz != null) map['designFrequencyHz'] = designFrequencyHz;
    if (characteristicImpedance != null) map['characteristicImpedance'] = characteristicImpedance;
    if (attenuationDbPerMeter != 0.0) map['attenuationDbPerMeter'] = attenuationDbPerMeter;
    return map;
  }
}

/// Converts a pure Dart [RfElementSpec] back into a [CircuitElement].
CircuitElement circuitElementFromSpec(RfElementSpec spec) {
  switch (spec.kind) {
    case RfElementKind.load:
      return LoadElement(value: spec.value, imaginaryValue: spec.imaginaryValue);
    case RfElementKind.seriesResistor:
      return SeriesResistor(id: spec.id, resistance: spec.value);
    case RfElementKind.shuntResistor:
      return ShuntResistor(id: spec.id, resistance: spec.value);
    case RfElementKind.seriesInductor:
      return SeriesInductor(id: spec.id, inductance: spec.value);
    case RfElementKind.seriesCapacitor:
      return SeriesCapacitor(id: spec.id, capacitance: spec.value);
    case RfElementKind.shuntInductor:
      return ShuntInductor(id: spec.id, inductance: spec.value);
    case RfElementKind.shuntCapacitor:
      return ShuntCapacitor(id: spec.id, capacitance: spec.value);
    case RfElementKind.transmissionLine:
      return TransmissionLine(
        id: spec.id,
        length: spec.value,
        velocityFactor: spec.velocityFactor,
        isElectricalLength: spec.isElectricalLength,
        designFrequencyHz: spec.designFrequencyHz,
        characteristicImpedance: spec.characteristicImpedance,
        attenuationDbPerMeter: spec.attenuationDbPerMeter,
      );
    case RfElementKind.shortStub:
      return ShortStub(
        id: spec.id,
        length: spec.value,
        velocityFactor: spec.velocityFactor,
        isElectricalLength: spec.isElectricalLength,
        designFrequencyHz: spec.designFrequencyHz,
        characteristicImpedance: spec.characteristicImpedance,
        attenuationDbPerMeter: spec.attenuationDbPerMeter,
      );
    case RfElementKind.openStub:
      return OpenStub(
        id: spec.id,
        length: spec.value,
        velocityFactor: spec.velocityFactor,
        isElectricalLength: spec.isElectricalLength,
        designFrequencyHz: spec.designFrequencyHz,
        characteristicImpedance: spec.characteristicImpedance,
        attenuationDbPerMeter: spec.attenuationDbPerMeter,
      );
  }
}
