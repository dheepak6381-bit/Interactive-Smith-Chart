import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:smith_chart/state/circuit_state.dart';

/// Immutable snapshot of the actual simulator state captured at observation time.
///
/// Preserves exact `RfValueState` (`finite`, `infinite`, `undefined`, `invalid`)
/// so undefined/invalid metrics are NEVER silently replaced with zero.
class LabObservationSnapshot {
  final String observationId;
  final int experimentId;
  final DateTime timestamp;
  final String engineVersion;
  final double frequencyHz;
  final double z0Ohm;
  final bool physicalSweepMode;
  final List<Map<String, dynamic>> circuitElementsJson;
  final String loadImpedanceText;
  final String inputImpedanceText;
  final double? gammaMag;
  final String gammaMagState;
  final double? gammaPhaseDeg;
  final String gammaPhaseState;
  final double? vswr;
  final String vswrState;
  final double? returnLossDb;
  final String returnLossState;
  final double? mismatchLossDb;
  final String mismatchLossState;
  final double? acceptedPowerPct;
  final String acceptedPowerState;
  final double? dMaxLambda;
  final double? dMinLambda;
  final double? studentGammaMag;
  final double? studentVswr;
  final Map<String, String> experimentMetrics; // Experiment-specific measurements

  const LabObservationSnapshot({
    required this.observationId,
    required this.experimentId,
    required this.timestamp,
    required this.engineVersion,
    required this.frequencyHz,
    required this.z0Ohm,
    required this.physicalSweepMode,
    required this.circuitElementsJson,
    required this.loadImpedanceText,
    required this.inputImpedanceText,
    required this.gammaMag,
    required this.gammaMagState,
    required this.gammaPhaseDeg,
    required this.gammaPhaseState,
    required this.vswr,
    required this.vswrState,
    required this.returnLossDb,
    required this.returnLossState,
    required this.mismatchLossDb,
    required this.mismatchLossState,
    required this.acceptedPowerPct,
    required this.acceptedPowerState,
    this.dMaxLambda,
    this.dMinLambda,
    this.studentGammaMag,
    this.studentVswr,
    this.experimentMetrics = const {},
  });

  /// Captures a genuine immutable snapshot directly from the student's active [state].
  /// NEVER substitutes fixed textbook experiment parameters.
  factory LabObservationSnapshot.fromCircuitState({
    required int experimentId,
    required CircuitState state,
    double? studentGammaMag,
    double? studentVswr,
  }) {
    final eval = state.evaluation;
    final ref = eval.reflection;
    final pwr = eval.power;
    final loadZ = eval.impedanceSteps.isNotEmpty
        ? eval.impedanceSteps.first
        : const ImpedanceValue.invalid('No load');

    final extraMetrics = <String, String>{};
    if (state.elements.any((e) => e is TransmissionLine)) {
      final tlCount = state.elements.whereType<TransmissionLine>().length;
      extraMetrics['Transmission Lines'] = '$tlCount';
      final firstTl = state.elements.whereType<TransmissionLine>().first;
      extraMetrics['Line VF'] = firstTl.velocityFactor.toStringAsFixed(3);
      if (firstTl.characteristicImpedance != null) {
        extraMetrics['Line Z0 (Ω)'] = firstTl.characteristicImpedance!.toStringAsFixed(2);
      }
      extraMetrics['Line Length'] = firstTl.isElectricalLength
          ? '${firstTl.value.toStringAsFixed(4)} λ'
          : '${firstTl.value.toStringAsFixed(4)} m';
    }
    if (state.elements.any((e) => e is ShortStub || e is OpenStub)) {
      final stubCount = state.elements.where((e) => e is ShortStub || e is OpenStub).length;
      extraMetrics['Stubs'] = '$stubCount';
      extraMetrics['Residual |Γ|'] = ref.magnitude.format(decimals: 5);
    }
    if (state.isSweepEnabled) {
      final pbs = state.passbandsVswr2;
      extraMetrics['VSWR ≤ ${state.sweepVswrThreshold} Passbands'] = '${pbs.length}';
      if (pbs.isNotEmpty) {
        extraMetrics['First Passband'] =
            '${UnitConverter.formatFrequency(pbs.first.startFreqHz)} – ${UnitConverter.formatFrequency(pbs.first.endFreqHz)}';
      }
    }
    if (state.importedS1P != null && !state.importedS1P!.isEmpty) {
      extraMetrics['S1P Dataset'] = '${state.importedS1P!.name} (${state.importedS1P!.points.length} pts)';
    }

    final now = DateTime.now();
    return LabObservationSnapshot(
      observationId: 'obs_${experimentId}_${now.microsecondsSinceEpoch}',
      experimentId: experimentId,
      timestamp: now,
      engineVersion: RfConstants.engineVersion,
      frequencyHz: state.frequency,
      z0Ohm: state.zo,
      physicalSweepMode: state.physicalSweepMode,
      circuitElementsJson: state.elements.map((e) => e.toJson()).toList(),
      loadImpedanceText: loadZ.format(decimals: 3, unit: 'Ω'),
      inputImpedanceText: eval.inputImpedance.format(decimals: 3, unit: 'Ω'),
      gammaMag: ref.magnitude.isFinite ? ref.magnitude.value : null,
      gammaMagState: ref.magnitude.state.name,
      gammaPhaseDeg: ref.phaseDeg.isFinite ? ref.phaseDeg.value : null,
      gammaPhaseState: ref.phaseDeg.state.name,
      vswr: ref.vswr.isFinite ? ref.vswr.value : null,
      vswrState: ref.vswr.state.name,
      returnLossDb: ref.returnLossDb.isFinite ? ref.returnLossDb.value : null,
      returnLossState: ref.returnLossDb.state.name,
      mismatchLossDb: pwr.mismatchLossDb.isFinite ? pwr.mismatchLossDb.value : null,
      mismatchLossState: pwr.mismatchLossDb.state.name,
      acceptedPowerPct: pwr.acceptedPowerPercent.isFinite ? pwr.acceptedPowerPercent.value : null,
      acceptedPowerState: pwr.acceptedPowerPercent.state.name,
      dMaxLambda: ref.distanceToVmaxLambda.isFinite ? ref.distanceToVmaxLambda.value : null,
      dMinLambda: ref.distanceToVminLambda.isFinite ? ref.distanceToVminLambda.value : null,
      studentGammaMag: studentGammaMag,
      studentVswr: studentVswr,
      experimentMetrics: extraMetrics,
    );
  }

  /// Formats a numeric value preserving explicit infinite/undefined/invalid state.
  static String formatStored(double? value, String stateName, {int decimals = 4, String unit = ''}) {
    final suffix = unit.isEmpty ? '' : ' $unit';
    if (stateName == RfValueState.infinite.name) return '∞';
    if (stateName == RfValueState.undefined.name) return 'Undefined';
    if (stateName == RfValueState.invalid.name) return 'Invalid';
    if (value == null || value.isNaN) return 'Undefined';
    return '${value.toStringAsFixed(decimals)}$suffix';
  }

  /// Percentage error for |Γ| only when mathematically well-defined (`|Γ_sim| > 1e-6`, avoiding blow-up near perfect match).
  double? get gammaErrorPct {
    if (studentGammaMag == null || gammaMag == null || gammaMag! <= 1e-6) return null;
    return ((studentGammaMag! - gammaMag!).abs() / gammaMag!) * 100.0;
  }

  /// Percentage error for VSWR only when mathematically well-defined (`sim` finite and `> 0`).
  double? get vswrErrorPct {
    if (studentVswr == null || vswr == null || !vswr!.isFinite || vswr! <= 1e-9) return null;
    return ((studentVswr! - vswr!).abs() / vswr!) * 100.0;
  }

  Map<String, dynamic> toJson() => {
        'observationId': observationId,
        'experimentId': experimentId,
        'timestamp': timestamp.toIso8601String(),
        'engineVersion': engineVersion,
        'frequencyHz': frequencyHz,
        'z0Ohm': z0Ohm,
        'physicalSweepMode': physicalSweepMode,
        'circuitElementsJson': circuitElementsJson,
        'loadImpedanceText': loadImpedanceText,
        'inputImpedanceText': inputImpedanceText,
        'gammaMag': gammaMag,
        'gammaMagState': gammaMagState,
        'gammaPhaseDeg': gammaPhaseDeg,
        'gammaPhaseState': gammaPhaseState,
        'vswr': vswr,
        'vswrState': vswrState,
        'returnLossDb': returnLossDb,
        'returnLossState': returnLossState,
        'mismatchLossDb': mismatchLossDb,
        'mismatchLossState': mismatchLossState,
        'acceptedPowerPct': acceptedPowerPct,
        'acceptedPowerState': acceptedPowerState,
        'dMaxLambda': dMaxLambda,
        'dMinLambda': dMinLambda,
        'studentGammaMag': studentGammaMag,
        'studentVswr': studentVswr,
        'experimentMetrics': experimentMetrics,
      };

  factory LabObservationSnapshot.fromJson(Map<String, dynamic> json) {
    return LabObservationSnapshot(
      observationId: json['observationId'] as String,
      experimentId: (json['experimentId'] as num).toInt(),
      timestamp: DateTime.parse(json['timestamp'] as String),
      engineVersion: (json['engineVersion'] as String?) ?? 'unknown',
      frequencyHz: (json['frequencyHz'] as num).toDouble(),
      z0Ohm: (json['z0Ohm'] as num).toDouble(),
      physicalSweepMode: (json['physicalSweepMode'] as bool?) ?? true,
      circuitElementsJson: ((json['circuitElementsJson'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
      loadImpedanceText: (json['loadImpedanceText'] as String?) ?? 'Unknown',
      inputImpedanceText: (json['inputImpedanceText'] as String?) ?? 'Unknown',
      gammaMag: (json['gammaMag'] as num?)?.toDouble(),
      gammaMagState: (json['gammaMagState'] as String?) ?? RfValueState.undefined.name,
      gammaPhaseDeg: (json['gammaPhaseDeg'] as num?)?.toDouble(),
      gammaPhaseState: (json['gammaPhaseState'] as String?) ?? RfValueState.undefined.name,
      vswr: (json['vswr'] as num?)?.toDouble(),
      vswrState: (json['vswrState'] as String?) ?? RfValueState.undefined.name,
      returnLossDb: (json['returnLossDb'] as num?)?.toDouble(),
      returnLossState: (json['returnLossState'] as String?) ?? RfValueState.undefined.name,
      mismatchLossDb: (json['mismatchLossDb'] as num?)?.toDouble(),
      mismatchLossState: (json['mismatchLossState'] as String?) ?? RfValueState.undefined.name,
      acceptedPowerPct: (json['acceptedPowerPct'] as num?)?.toDouble(),
      acceptedPowerState: (json['acceptedPowerState'] as String?) ?? RfValueState.undefined.name,
      dMaxLambda: (json['dMaxLambda'] as num?)?.toDouble(),
      dMinLambda: (json['dMinLambda'] as num?)?.toDouble(),
      studentGammaMag: (json['studentGammaMag'] as num?)?.toDouble(),
      studentVswr: (json['studentVswr'] as num?)?.toDouble(),
      experimentMetrics: ((json['experimentMetrics'] as Map?) ?? const {})
          .map((k, v) => MapEntry(k.toString(), v.toString())),
    );
  }
}

/// Persistent per-experiment laboratory session isolated by `experimentId`.
class LabSession {
  final String sessionId;
  final int experimentId;
  final String? studentId;
  final bool guidedMode;
  final String conclusionDraft;
  final List<LabObservationSnapshot> observations;
  final DateTime updatedAt;

  const LabSession({
    required this.sessionId,
    required this.experimentId,
    this.studentId,
    this.guidedMode = true,
    this.conclusionDraft = '',
    this.observations = const [],
    required this.updatedAt,
  });

  LabSession copyWith({
    bool? guidedMode,
    String? conclusionDraft,
    List<LabObservationSnapshot>? observations,
    DateTime? updatedAt,
  }) {
    return LabSession(
      sessionId: sessionId,
      experimentId: experimentId,
      studentId: studentId,
      guidedMode: guidedMode ?? this.guidedMode,
      conclusionDraft: conclusionDraft ?? this.conclusionDraft,
      observations: observations ?? this.observations,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'experimentId': experimentId,
        'studentId': studentId,
        'guidedMode': guidedMode,
        'conclusionDraft': conclusionDraft,
        'observations': observations.map((o) => o.toJson()).toList(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory LabSession.fromJson(Map<String, dynamic> json) => LabSession(
        sessionId: json['sessionId'] as String,
        experimentId: (json['experimentId'] as num).toInt(),
        studentId: json['studentId'] as String?,
        guidedMode: (json['guidedMode'] as bool?) ?? true,
        conclusionDraft: (json['conclusionDraft'] as String?) ?? '',
        observations: ((json['observations'] as List?) ?? const [])
            .map((e) => LabObservationSnapshot.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );
}

/// Local storage repository for isolated laboratory sessions (persists across refresh).
class LabSessionRepository {
  static const String _storageKey = 'smith_chart_lab_sessions_v3';

  static Future<Map<int, LabSession>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((key, value) => MapEntry(
            int.parse(key),
            LabSession.fromJson(Map<String, dynamic>.from(value as Map)),
          ));
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveAll(Map<int, LabSession> sessions) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      sessions.map((k, v) => MapEntry(k.toString(), v.toJson())),
    );
    await prefs.setString(_storageKey, encoded);
  }
}
