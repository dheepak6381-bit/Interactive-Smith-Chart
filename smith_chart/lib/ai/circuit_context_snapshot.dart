import 'package:complex/complex.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/circuit_state.dart';

/// Immutable, read-only snapshot of [CircuitState] exposed to the offline AI
/// tutor so generative or retrieval explanations can cite verified parameters
/// without mutating active simulation state.
class CircuitContextSnapshot {
  final double frequencyHz;
  final double z0Ohm;
  final Complex? loadImpedance;
  final Complex? inputImpedance;
  final Complex? normalizedInputZ;
  final Complex? gamma;
  final RfScalar vswr;
  final RfScalar returnLossDb;
  final RfScalar s11Db;
  final RfScalar mismatchLossDb;
  final RfScalar reflectedPowerPercent;
  final RfScalar acceptedPowerPercent;
  final List<String> elementDescriptions;
  final bool isSweepEnabled;
  final bool isExamMode;
  final bool hasS1P;
  final String? s1pName;
  final int s1pPointCount;
  final String? warning;

  const CircuitContextSnapshot({
    required this.frequencyHz,
    required this.z0Ohm,
    required this.loadImpedance,
    required this.inputImpedance,
    required this.normalizedInputZ,
    required this.gamma,
    required this.vswr,
    required this.returnLossDb,
    required this.s11Db,
    required this.mismatchLossDb,
    required this.reflectedPowerPercent,
    required this.acceptedPowerPercent,
    required this.elementDescriptions,
    required this.isSweepEnabled,
    required this.isExamMode,
    required this.hasS1P,
    required this.s1pName,
    required this.s1pPointCount,
    required this.warning,
  });

  factory CircuitContextSnapshot.fromState(CircuitState state) {
    final eval = state.evaluation;
    final refl = eval.reflection;
    final pwr = eval.power;
    final load = state.elements.isNotEmpty && state.elements.first is LoadElement
        ? (state.elements.first as LoadElement)
        : null;
    final loadEval = load?.evaluateLoad(state.frequency);

    final descriptions = <String>[];
    for (final el in state.elements) {
      if (el is LoadElement) {
        descriptions.add(
          'Load: ${el.value.toStringAsFixed(2)} ${el.imaginaryValue >= 0 ? '+' : '-'} '
          'j${el.imaginaryValue.abs().toStringAsFixed(2)} Ω',
        );
      } else if (el is TransmissionLine) {
        descriptions.add(
          'T-Line: ${el.value.toStringAsFixed(4)} ${el.isElectricalLength ? 'λ' : 'm'} '
          '(Z₀=${el.characteristicImpedance ?? state.zo} Ω, VF=${el.velocityFactor})',
        );
      } else if (el is ShortStub) {
        descriptions.add(
          'Short Stub: ${el.value.toStringAsFixed(4)} ${el.isElectricalLength ? 'λ' : 'm'}',
        );
      } else if (el is OpenStub) {
        descriptions.add(
          'Open Stub: ${el.value.toStringAsFixed(4)} ${el.isElectricalLength ? 'λ' : 'm'}',
        );
      } else {
        descriptions.add('${el.displayName}: ${el.value.toStringAsFixed(3)} ${el.unit}');
      }
    }

    return CircuitContextSnapshot(
      frequencyHz: state.frequency,
      z0Ohm: state.zo,
      loadImpedance: loadEval?.impedance.isFinite == true ? loadEval!.impedance.value : null,
      inputImpedance: eval.inputImpedance.isFinite ? eval.inputImpedance.value : null,
      normalizedInputZ: eval.normalizedInputImpedance.isFinite ? eval.normalizedInputImpedance.value : null,
      gamma: refl.gamma,
      vswr: refl.vswr,
      returnLossDb: refl.returnLossDb,
      s11Db: refl.s11Db,
      mismatchLossDb: pwr.mismatchLossDb,
      reflectedPowerPercent: pwr.reflectedPowerPercent,
      acceptedPowerPercent: pwr.acceptedPowerPercent,
      elementDescriptions: List.unmodifiable(descriptions),
      isSweepEnabled: state.isSweepEnabled,
      isExamMode: state.isExamMode,
      hasS1P: state.importedS1P != null,
      s1pName: state.importedS1P?.name,
      s1pPointCount: state.importedS1P?.points.length ?? 0,
      warning: state.lastWarning,
    );
  }

  /// Concise prompt context injected verbatim into optional local LLM prompts.
  String toPromptSummary() {
    final zInText = inputImpedance == null
        ? 'Open/Infinite'
        : ComplexMath.formatRect(inputImpedance!, decimals: 2, unit: 'Ω');
    final zLoadText = loadImpedance == null
        ? 'Open/Undefined'
        : ComplexMath.formatRect(loadImpedance!, decimals: 2, unit: 'Ω');
    final gammaText = gamma == null
        ? 'N/A'
        : ComplexMath.formatPolar(gamma!, magDecimals: 4, angleDecimals: 1);
    return 'Freq=${UnitConverter.formatFrequency(frequencyHz)}, Z0=${z0Ohm.toStringAsFixed(2)} Ω, '
        'Z_L=$zLoadText, Z_in=$zInText, Gamma=$gammaText, VSWR=${vswr.format(decimals: 3)}, '
        'RL=${returnLossDb.format(decimals: 2, unit: 'dB')}, AcceptedPower=${acceptedPowerPercent.format(decimals: 2, unit: '%')}, '
        'Topology=[${elementDescriptions.join(' -> ')}]';
  }
}
