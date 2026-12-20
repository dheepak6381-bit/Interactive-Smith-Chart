import 'dart:convert';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:complex/complex.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smith_chart/core/rf/rf_engine.dart';
import 'package:smith_chart/data/local/local_database_service.dart';
import 'package:smith_chart/models/circuit_element.dart';

enum MatchingMode { none, singleStub, doubleStub, quarterWave, lSection }

enum ChartViewMode { impedance, admittance, combined }

class CircuitSnapshot {
  final String elementsJson;
  final double zo;
  final double frequency;
  final bool physicalSweepMode;
  final double targetZinReal;
  final double targetZinImag;

  CircuitSnapshot({
    required this.elementsJson,
    required this.zo,
    required this.frequency,
    this.physicalSweepMode = true,
    this.targetZinReal = 50.0,
    this.targetZinImag = 0.0,
  });
}

class CircuitState extends ChangeNotifier {
  CircuitState() {
    loadTheme();
  }

  static const int projectSchemaVersion = 3;

  double frequency = 1.0e9; // 1 GHz in Hz
  double zo = 50.0; // System reference impedance (real, positive Ω)
  double incidentPowerW = 1.0; // Reference incident power in Watts
  ChartViewMode chartViewMode = ChartViewMode.impedance;
  bool get isAdmittanceView => chartViewMode == ChartViewMode.admittance;
  bool isTowardsGenerator = true; // Toggle for WTG/WTL view
  ThemeMode themeMode = ThemeMode.light;
  bool isColorblindMode = false;
  Complex targetZin = const Complex(50.0, 0.0); // Target input impedance
  bool physicalSweepMode = true; // True = preserve physical line lengths across frequency

  bool _isExamMode = false;
  bool get isExamMode => _isExamMode;

  bool _playFeedbackSound = false;
  bool get playFeedbackSound => _playFeedbackSound;

  String? lastWarning;
  MatchingResult? lastMatchingResult;
  S1PDataset? importedS1P;

  void setExamMode(bool val) {
    _isExamMode = val;
    notifyListeners();
  }

  void setPlayFeedbackSound(bool val) async {
    _playFeedbackSound = val;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('playFeedbackSound', val);
    } catch (_) {}
    notifyListeners();
  }

  MatchingMode matchingMode = MatchingMode.none;
  double doubleStubSpacing = 0.125; // Textbook standard λ/8

  // Frequency sweep settings
  bool isSweepEnabled = false;
  bool isLogSweep = false;
  double sweepStartFreq = 0.5e9;
  double sweepEndFreq = 1.5e9;
  int sweepPoints = 201;
  double sweepVswrThreshold = 2.0;

  void toggleSweep() {
    isSweepEnabled = !isSweepEnabled;
    notifyListeners();
  }

  void toggleLogSweep() {
    isLogSweep = !isLogSweep;
    notifyListeners();
  }

  void setPhysicalSweepMode(bool value) {
    physicalSweepMode = value;
    notifyListeners();
  }

  void updateSweepConfig({double? start, double? end, int? points, double? vswrThreshold, bool? logScale}) {
    if (start != null && start > 0) sweepStartFreq = start;
    if (end != null && end > sweepStartFreq) sweepEndFreq = end;
    if (points != null && points >= 2) sweepPoints = points.clamp(2, 5001);
    if (vswrThreshold != null && vswrThreshold > 1.0) sweepVswrThreshold = vswrThreshold;
    if (logScale != null) isLogSweep = logScale;
    notifyListeners();
  }

  void updateSweepRange(double start, double end) {
    if (start > 0 && end > start) {
      sweepStartFreq = start;
      sweepEndFreq = end;
      notifyListeners();
    }
  }

  /// Full structured frequency sweep result using the unified [FrequencySweepEngine].
  SweepResult get sweepResult {
    if (!isSweepEnabled || elements.isEmpty) {
      return SweepResult(
        samples: const [],
        startFreqHz: sweepStartFreq,
        endFreqHz: sweepEndFreq,
        isLogScale: isLogSweep,
        physicalLengthMode: physicalSweepMode,
        passbands: const [],
        thresholdVswr: sweepVswrThreshold,
        bestMatch: null,
      );
    }
    return FrequencySweepEngine.run(
      elements: _toSpecs(evalFreqHz: frequency),
      systemZ0: zo,
      startFreqHz: sweepStartFreq,
      endFreqHz: sweepEndFreq,
      points: sweepPoints,
      isLogScale: isLogSweep,
      physicalLengthMode: physicalSweepMode,
      designFrequencyHz: frequency,
      thresholdVswr: sweepVswrThreshold,
      incidentPowerW: incidentPowerW,
    );
  }

  /// Normalized impedance trace for Smith Chart sweep overlay.
  List<Complex> get sweepTrace {
    final res = sweepResult;
    if (res.samples.isEmpty) return const [];
    final trace = <Complex>[];
    for (final s in res.samples) {
      final zNorm = s.inputImpedance.normalize(zo);
      if (zNorm.isFinite) {
        trace.add(zNorm.value!);
      }
    }
    return trace;
  }

  /// Returns separate contiguous bandwidth intervals where `VSWR <= threshold`.
  List<BandwidthInterval> get passbandsVswr2 => sweepResult.passbands;

  /// Total bandwidth across passing intervals (use [passbandsVswr2] for disconnected bands).
  double get bandwidthVswr2 => sweepResult.totalPassbandBandwidthHz;

  void toggleDirection() {
    isTowardsGenerator = !isTowardsGenerator;
    notifyListeners();
  }

  void setChartViewMode(ChartViewMode mode) {
    chartViewMode = mode;
    notifyListeners();
  }

  void toggleAdmittanceView() {
    chartViewMode = chartViewMode == ChartViewMode.admittance
        ? ChartViewMode.impedance
        : ChartViewMode.admittance;
    notifyListeners();
  }

  // ---- UNDO / REDO ----
  final List<CircuitSnapshot> _undoStack = [];
  final List<CircuitSnapshot> _redoStack = [];

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  void pushUndoSnapshot() {
    final elementsJson = jsonEncode(elements.map((e) => e.toJson()).toList());
    _undoStack.add(CircuitSnapshot(
      elementsJson: elementsJson,
      zo: zo,
      frequency: frequency,
      physicalSweepMode: physicalSweepMode,
      targetZinReal: targetZin.real,
      targetZinImag: targetZin.imaginary,
    ));
    if (_undoStack.length > 50) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  void undo() {
    if (!canUndo) return;
    _redoStack.add(CircuitSnapshot(
      elementsJson: jsonEncode(elements.map((e) => e.toJson()).toList()),
      zo: zo,
      frequency: frequency,
      physicalSweepMode: physicalSweepMode,
      targetZinReal: targetZin.real,
      targetZinImag: targetZin.imaginary,
    ));
    _restoreSnapshot(_undoStack.removeLast());
    _logHistory('Undo');
    notifyListeners();
  }

  void redo() {
    if (!canRedo) return;
    _undoStack.add(CircuitSnapshot(
      elementsJson: jsonEncode(elements.map((e) => e.toJson()).toList()),
      zo: zo,
      frequency: frequency,
      physicalSweepMode: physicalSweepMode,
      targetZinReal: targetZin.real,
      targetZinImag: targetZin.imaginary,
    ));
    _restoreSnapshot(_redoStack.removeLast());
    _logHistory('Redo');
    notifyListeners();
  }

  void _restoreSnapshot(CircuitSnapshot snapshot) {
    zo = snapshot.zo;
    frequency = snapshot.frequency;
    physicalSweepMode = snapshot.physicalSweepMode;
    targetZin = Complex(snapshot.targetZinReal, snapshot.targetZinImag);
    final List<dynamic> parsedList = jsonDecode(snapshot.elementsJson);
    elements = parsedList.map((e) => CircuitElement.fromJson(e as Map<String, dynamic>)).toList();
    if (elements.isNotEmpty && elements.first is LoadElement) {
      importedS1P = (elements.first as LoadElement).s1pDataset;
    } else {
      importedS1P = null;
    }
  }

  Future<void> _logHistory(String message) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final history = prefs.getStringList('chat_history') ?? [];
      history.add(jsonEncode({'text': 'DESIGN: $message', 'isUser': false}));
      await prefs.setStringList('chat_history', history);
    } catch (_) {}
  }

  void toggleTheme() async {
    if (themeMode == ThemeMode.light) {
      themeMode = ThemeMode.dark;
    } else if (themeMode == ThemeMode.dark) {
      themeMode = ThemeMode.system;
    } else {
      themeMode = ThemeMode.light;
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('theme_mode', themeMode.index);
    } catch (_) {}
  }

  Future<void> toggleColorblindMode() async {
    isColorblindMode = !isColorblindMode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('colorblind_mode', isColorblindMode);
    } catch (_) {}
  }

  Future<void> loadTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final modeIndex = prefs.getInt('theme_mode');
      if (modeIndex != null && modeIndex >= 0 && modeIndex < ThemeMode.values.length) {
        themeMode = ThemeMode.values[modeIndex];
      }
      isColorblindMode = prefs.getBool('colorblind_mode') ?? false;
      _playFeedbackSound = prefs.getBool('playFeedbackSound') ?? false;
      notifyListeners();
    } catch (_) {}
  }

  // Ordered from Load (index 0) toward Source (last index).
  List<CircuitElement> elements = [
    LoadElement(value: 50.0, imaginaryValue: 0.0),
  ];

  List<RfElementSpec> _toSpecs({double? evalFreqHz}) {
    return elements.map((e) => e.toSpec(fallbackDesignFreqHz: evalFreqHz ?? frequency)).toList();
  }

  /// Exposes the normalized pure-Dart [RfElementSpec] list for sweeps and reports.
  List<RfElementSpec> get elementSpecs => _toSpecs(evalFreqHz: frequency);

  /// Single authoritative network evaluation at the current operating frequency.
  NetworkEvaluation get evaluation => NetworkSolver.evaluate(
        elements: _toSpecs(evalFreqHz: frequency),
        frequencyHz: frequency,
        systemZ0: zo,
        physicalSweepMode: physicalSweepMode,
        designFrequencyHz: frequency,
        incidentPowerW: incidentPowerW,
      );

  /// Trust & Verification report for the active circuit.
  VerificationReport get verificationReport {
    final eval = evaluation;
    final hasLossy = elements.any((e) =>
        (e is TransmissionLine && e.attenuationDbPerMeter > 0) ||
        (e is ShortStub && e.attenuationDbPerMeter > 0) ||
        (e is OpenStub && e.attenuationDbPerMeter > 0));
    final hasS1p = elements.isNotEmpty &&
        elements.first is LoadElement &&
        ((elements.first as LoadElement).s1pDataset != null);
    return NumericalValidator.buildReport(
      inputImpedance: eval.inputImpedance,
      systemZ0: zo,
      hasLossyLines: hasLossy,
      hasS1PData: hasS1p,
      physicalSweepMode: physicalSweepMode,
      warnings: eval.warnings,
    );
  }

  /// Path of normalized impedances `[z0, z1, ...]` along the cascaded circuit.
  List<Complex> get trajectory {
    final eval = evaluation;
    final pts = <Complex>[];
    for (final step in eval.impedanceSteps) {
      final zNorm = step.normalize(zo);
      if (zNorm.isOpen) {
        pts.add(const Complex(double.infinity, 0.0));
      } else if (zNorm.isShort) {
        pts.add(ComplexMath.zero);
      } else if (zNorm.isFinite) {
        pts.add(zNorm.value!);
      } else {
        pts.add(const Complex(double.nan, double.nan));
      }
    }
    return pts;
  }

  Complex get inputImpedance {
    final z = evaluation.inputImpedance;
    if (z.isOpen) return const Complex(double.infinity, 0.0);
    if (z.isShort) return ComplexMath.zero;
    if (z.isInvalid) return const Complex(double.nan, double.nan);
    return z.value!;
  }

  /// Physical input admittance `Y = 1 / Z` in **Siemens** (S).
  Complex get admittance {
    final y = evaluation.inputAdmittance;
    if (y.isOpen) return const Complex(double.infinity, 0.0);
    if (y.isShort) return ComplexMath.zero;
    if (y.isInvalid) return const Complex(double.nan, double.nan);
    return y.value!;
  }

  /// Normalized input admittance `y = Z0 / Z` (dimensionless).
  Complex get normalizedAdmittance {
    final y = evaluation.normalizedInputAdmittance;
    if (y.isOpen) return const Complex(double.infinity, 0.0);
    if (y.isShort) return ComplexMath.zero;
    if (y.isInvalid) return const Complex(double.nan, double.nan);
    return y.value!;
  }

  Complex get reflectionCoefficient => evaluation.reflection.gamma ?? ComplexMath.zero;

  ReflectionMetrics get reflectionMetrics => evaluation.reflection;
  PowerMetrics get powerMetrics => evaluation.power;

  /// Distance to voltage maximum (in wavelengths). Returns `double.nan` if undefined
  /// (check [reflectionMetrics.distanceToVmaxLambda] for explicit state).
  double get distanceToVoltageMax => reflectionMetrics.distanceToVmaxLambda.numericValue ?? double.nan;

  /// Distance to voltage minimum (in wavelengths). Returns `double.nan` if undefined.
  double get distanceToVoltageMin => reflectionMetrics.distanceToVminLambda.numericValue ?? double.nan;

  /// Exact VSWR for passive loads: `double.infinity` for total reflection (no `999` clamp).
  double get vswr => reflectionMetrics.vswr.numericValue ?? double.infinity;

  /// Exact Return Loss (dB): `double.infinity` for perfect match, `0.0` for total reflection.
  double get returnLoss => reflectionMetrics.returnLossDb.numericValue ?? double.infinity;

  /// Accepted power percentage `(1 - |Γ|²) × 100`.
  /// NOTE: Distinct from antenna radiation efficiency.
  double get acceptedPowerPercent => powerMetrics.acceptedPowerPercent.numericValue ?? 0.0;

  /// Backwards-compatible alias for [acceptedPowerPercent].
  double get transmissionEfficiency => acceptedPowerPercent;

  /// Reflected power percentage `|Γ|² × 100`.
  double get reflectedPowerPercent => powerMetrics.reflectedPowerPercent.numericValue ?? 0.0;

  /// Exact mismatch loss (dB): `0.0` for perfect match, `double.infinity` for total reflection.
  double get mismatchLoss => powerMetrics.mismatchLossDb.numericValue ?? double.infinity;

  /// Safely notifies listeners after a live tuning update without external lint ignores.
  void notifyValueChanged() {
    notifyListeners();
  }

  void loadExample(String type) {
    pushUndoSnapshot();
    elements.clear();
    switch (type.toLowerCase()) {
      case 'transmission_line':
        elements.addAll([
          LoadElement(value: 100.0, imaginaryValue: 0.0),
          TransmissionLine(
            id: 'ex_tline',
            length: 0.25,
            isElectricalLength: true,
            designFrequencyHz: frequency,
          ),
        ]);
        break;
      case 'single_stub':
        elements.addAll([
          LoadElement(value: 60.0, imaginaryValue: -80.0),
          TransmissionLine(
            id: 'ex_ss_line',
            length: 0.0778,
            isElectricalLength: true,
            designFrequencyHz: frequency,
          ),
          ShortStub(
            id: 'ex_ss_stub',
            length: 0.1213,
            isElectricalLength: true,
            designFrequencyHz: frequency,
          ),
        ]);
        break;
      case 'double_stub':
        elements.addAll([
          LoadElement(value: 100.0, imaginaryValue: 100.0),
          ShortStub(
            id: 'ex_ds_stub1',
            length: 0.1003,
            isElectricalLength: true,
            designFrequencyHz: frequency,
          ),
          TransmissionLine(
            id: 'ex_ds_line',
            length: 0.125,
            isElectricalLength: true,
            designFrequencyHz: frequency,
          ),
          ShortStub(
            id: 'ex_ds_stub2',
            length: 0.0260,
            isElectricalLength: true,
            designFrequencyHz: frequency,
          ),
        ]);
        break;
      default:
        elements.add(LoadElement(value: zo, imaginaryValue: 0.0));
    }
    notifyListeners();
    _logHistory('Loaded example: $type');
  }

  void loadLabQuestion(double newZo, List<CircuitElement> newElements) {
    pushUndoSnapshot();
    zo = newZo;
    elements.clear();
    elements.addAll(newElements);
    notifyListeners();
    _logHistory('Loaded lab question components.');
  }

  void addElement(CircuitElement element) {
    pushUndoSnapshot();
    elements.add(element);
    notifyListeners();
    _logHistory('Added ${element.displayName}');
  }

  void clearAll() {
    pushUndoSnapshot();
    importedS1P = null;
    lastWarning = null;
    lastMatchingResult = null;
    elements.clear();
    elements.add(LoadElement(value: zo, imaginaryValue: 0.0));
    notifyListeners();
    _logHistory('Cleared the chart.');
  }

  void removeLast() {
    if (elements.length > 1) {
      pushUndoSnapshot();
      final removed = elements.removeLast();
      notifyListeners();
      _logHistory('Removed ${removed.displayName}');
    }
  }

  void removeElementAt(int index) {
    if (index > 0 && index < elements.length) {
      pushUndoSnapshot();
      final removed = elements.removeAt(index);
      notifyListeners();
      _logHistory('Removed ${removed.displayName}');
    }
  }

  void reorderElement(int oldIndex, int newIndex) {
    // Index 0 is always the Load and cannot move.
    if (oldIndex <= 0 || newIndex <= 0 || oldIndex >= elements.length || newIndex > elements.length) return;
    pushUndoSnapshot();
    if (newIndex > oldIndex) newIndex--;
    final item = elements.removeAt(oldIndex);
    elements.insert(newIndex, item);
    notifyListeners();
  }

  void replaceMatchingNetwork(List<CircuitElement> matchingElements) {
    if (elements.isEmpty || elements.first is! LoadElement) return;
    pushUndoSnapshot();
    final load = elements.first;
    elements
      ..clear()
      ..add(load)
      ..addAll(matchingElements);
    notifyListeners();
  }

  void updateTargetZin(double r, double x) {
    targetZin = Complex(r, x);
    notifyListeners();
    _logHistory('Set target input impedance to $r + j$x Ω');
  }

  void updateLoad(double r, double x) {
    if (elements.isNotEmpty && elements.first is LoadElement) {
      final existing = elements.first as LoadElement;
      elements[0] = LoadElement(
        value: r,
        imaginaryValue: x,
        s1pData: existing.s1pData,
        s1pDataset: existing.s1pDataset,
      );
      notifyListeners();
      _logHistory('Set Load Impedance (Z_L) to $r + j$x Ω');
    }
  }

  /// Preserves velocity factor, characteristic impedance, design frequency, and loss parameters
  /// when adjusting the last distributed element's length.
  void updateLastElementLength(double deltaWavelengths) {
    for (int i = elements.length - 1; i >= 0; i--) {
      final el = elements[i];
      if (el is TransmissionLine) {
        final lambda = TransmissionLineMath.guidedWavelengthMeters(frequency, velocityFactor: el.velocityFactor) ??
            (RfConstants.speedOfLight / frequency);
        final actualDelta = el.isElectricalLength ? deltaWavelengths : deltaWavelengths * lambda;
        elements[i] = TransmissionLine(
          id: el.id,
          length: math.max(0.0, el.value + actualDelta),
          velocityFactor: el.velocityFactor,
          isElectricalLength: el.isElectricalLength,
          designFrequencyHz: el.designFrequencyHz,
          characteristicImpedance: el.characteristicImpedance,
          attenuationDbPerMeter: el.attenuationDbPerMeter,
        );
        notifyListeners();
        break;
      } else if (el is ShortStub) {
        final lambda = TransmissionLineMath.guidedWavelengthMeters(frequency, velocityFactor: el.velocityFactor) ??
            (RfConstants.speedOfLight / frequency);
        final actualDelta = el.isElectricalLength ? deltaWavelengths : deltaWavelengths * lambda;
        elements[i] = ShortStub(
          id: el.id,
          length: math.max(0.0, el.value + actualDelta),
          velocityFactor: el.velocityFactor,
          isElectricalLength: el.isElectricalLength,
          designFrequencyHz: el.designFrequencyHz,
          characteristicImpedance: el.characteristicImpedance,
          attenuationDbPerMeter: el.attenuationDbPerMeter,
        );
        notifyListeners();
        break;
      } else if (el is OpenStub) {
        final lambda = TransmissionLineMath.guidedWavelengthMeters(frequency, velocityFactor: el.velocityFactor) ??
            (RfConstants.speedOfLight / frequency);
        final actualDelta = el.isElectricalLength ? deltaWavelengths : deltaWavelengths * lambda;
        elements[i] = OpenStub(
          id: el.id,
          length: math.max(0.0, el.value + actualDelta),
          velocityFactor: el.velocityFactor,
          isElectricalLength: el.isElectricalLength,
          designFrequencyHz: el.designFrequencyHz,
          characteristicImpedance: el.characteristicImpedance,
          attenuationDbPerMeter: el.attenuationDbPerMeter,
        );
        notifyListeners();
        break;
      }
    }
  }

  void updateFrequency(double freqHz) {
    if (!freqHz.isFinite || freqHz <= 0) return;
    frequency = freqHz;
    // Update load base impedance if backed by S1P dataset and within range.
    if (elements.isNotEmpty && elements.first is LoadElement) {
      final load = elements.first as LoadElement;
      if (load.s1pDataset != null && !load.s1pDataset!.isEmpty) {
        final ev = load.s1pDataset!.evaluateAt(freqHz);
        if (ev.isOutOfRange) {
          lastWarning = ev.warning;
        } else if (ev.impedance.isFinite) {
          load.value = ev.impedance.value!.real;
          load.imaginaryValue = ev.impedance.value!.imaginary;
          lastWarning = null;
        }
      }
    }
    notifyListeners();
  }

  void updateZo(double newZo) {
    if (!newZo.isFinite || newZo <= 0) return;
    zo = newZo;
    notifyListeners();
  }

  void setMatchingMode(MatchingMode mode) {
    matchingMode = mode;
    final r = elements.isNotEmpty && elements.first is LoadElement ? elements.first.value : zo;
    final x = elements.isNotEmpty && elements.first is LoadElement ? (elements.first as LoadElement).imaginaryValue : 0.0;

    pushUndoSnapshot();
    elements.clear();
    elements.add(LoadElement(value: r, imaginaryValue: x));

    final ts = DateTime.now().millisecondsSinceEpoch;
    if (mode == MatchingMode.singleStub) {
      elements.add(TransmissionLine(id: 'manual_ss_line_$ts', length: 0.0, isElectricalLength: true, designFrequencyHz: frequency));
      elements.add(ShortStub(id: 'manual_ss_stub_$ts', length: 0.0, isElectricalLength: true, designFrequencyHz: frequency));
    } else if (mode == MatchingMode.doubleStub) {
      elements.add(ShortStub(id: 'manual_ds_stub1_$ts', length: 0.10, isElectricalLength: true, designFrequencyHz: frequency));
      elements.add(TransmissionLine(id: 'manual_ds_line', length: doubleStubSpacing, isElectricalLength: true, designFrequencyHz: frequency));
      elements.add(ShortStub(id: 'manual_ds_stub2_$ts', length: 0.0, isElectricalLength: true, designFrequencyHz: frequency));
    }
    notifyListeners();
    _logHistory('Manual Matching Mode set to: ${mode.name}');
  }

  void updateDoubleStubSpacing(double value) {
    doubleStubSpacing = value;
    for (int i = 0; i < elements.length; i++) {
      final el = elements[i];
      if (el is TransmissionLine && el.id == 'manual_ds_line') {
        elements[i] = TransmissionLine(
          id: 'manual_ds_line',
          length: value,
          velocityFactor: el.velocityFactor,
          isElectricalLength: true,
          designFrequencyHz: el.designFrequencyHz ?? frequency,
          characteristicImpedance: el.characteristicImpedance,
          attenuationDbPerMeter: el.attenuationDbPerMeter,
        );
      }
    }
    notifyListeners();
  }

  // ---- CLOUD SAVES ----
  Future<void> saveCircuitToCloud(String name) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception('User not logged in');
    }

    final data = {
      'schemaVersion': projectSchemaVersion,
      'uid': user.uid,
      'name': name,
      'frequency': frequency,
      'zo': zo,
      'physicalSweepMode': physicalSweepMode,
      'targetZin_r': targetZin.real,
      'targetZin_x': targetZin.imaginary,
      'elements': elements.map((e) => e.toJson()).toList(),
      'createdAt': FieldValue.serverTimestamp(),
    };

    await FirebaseFirestore.instance.collection('users').doc(user.uid).collection('designs').add(data);
    _logHistory("Saved circuit '$name' to cloud.");
  }

  Future<void> loadCircuitFromCloud(Map<String, dynamic> data) async {
    pushUndoSnapshot();
    frequency = (data['frequency'] as num).toDouble();
    zo = (data['zo'] as num).toDouble();
    physicalSweepMode = (data['physicalSweepMode'] as bool?) ?? true;
    targetZin = Complex(
      (data['targetZin_r'] as num?)?.toDouble() ?? zo,
      (data['targetZin_x'] as num?)?.toDouble() ?? 0.0,
    );

    final elemsData = data['elements'] as List;
    elements.clear();
    elements.addAll(elemsData.map((e) => CircuitElement.fromJson(e as Map<String, dynamic>)));
    if (elements.isNotEmpty && elements.first is LoadElement) {
      importedS1P = (elements.first as LoadElement).s1pDataset;
    }

    notifyListeners();
    _logHistory("Loaded circuit '${data['name']}' from cloud.");
  }

  // ---- LOCAL DURABLE STORAGE (SQLite / IndexedDB, ALWAYS OFFLINE CAPABLE) ----
  Future<LocalSavedProject> saveCircuitLocally(
    String name, {
    LocalSyncStatus syncStatus = LocalSyncStatus.savedLocally,
  }) async {
    final trimmed = name.trim().isEmpty ? 'Untitled Design' : name.trim();
    final id = 'proj_${DateTime.now().millisecondsSinceEpoch}';
    final project = LocalSavedProject(
      id: id,
      name: trimmed,
      schemaVersion: projectSchemaVersion,
      solverVersion: RfConstants.engineVersion,
      jsonPayload: exportCircuitToJson(),
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      syncStatus: syncStatus,
    );
    await LocalDatabaseService.instance.saveProject(project);
    _logHistory("Saved circuit '$trimmed' locally (${syncStatus.label}).");
    return project;
  }

  Future<List<LocalSavedProject>> listLocalSavedCircuits() {
    return LocalDatabaseService.instance.listProjects();
  }

  Future<void> deleteLocalSavedCircuit(String id) {
    return LocalDatabaseService.instance.deleteProject(id);
  }

  void loadLocalSavedProject(LocalSavedProject project) {
    importCircuitFromJson(project.jsonPayload);
    _logHistory("Loaded local project '${project.name}'.");
  }

  // ---- LOCAL OFFLINE JSON EXPORT / IMPORT (VERSIONED) ----
  String exportCircuitToJson() {
    final data = {
      'schemaVersion': projectSchemaVersion,
      'solverVersion': RfConstants.engineVersion,
      'frequency': frequency,
      'zo': zo,
      'physicalSweepMode': physicalSweepMode,
      'targetZin_r': targetZin.real,
      'targetZin_x': targetZin.imaginary,
      'elements': elements.map((e) => e.toJson()).toList(),
    };
    return jsonEncode(data);
  }

  void importCircuitFromJson(String jsonString) {
    final data = jsonDecode(jsonString) as Map<String, dynamic>;
    final newFreq = (data['frequency'] as num).toDouble();
    final newZo = (data['zo'] as num).toDouble();
    if (!newFreq.isFinite || newFreq <= 0 || !newZo.isFinite || newZo <= 0) {
      throw const FormatException('Invalid frequency or Z0 in project JSON.');
    }
    final elemsData = data['elements'] as List;
    final parsedElements = elemsData.map((e) => CircuitElement.fromJson(e as Map<String, dynamic>)).toList();
    if (parsedElements.isEmpty) {
      throw const FormatException('Imported project contains no circuit elements.');
    }

    pushUndoSnapshot();
    frequency = newFreq;
    zo = newZo;
    physicalSweepMode = (data['physicalSweepMode'] as bool?) ?? true;
    targetZin = Complex(
      (data['targetZin_r'] as num?)?.toDouble() ?? newZo,
      (data['targetZin_x'] as num?)?.toDouble() ?? 0.0,
    );
    elements
      ..clear()
      ..addAll(parsedElements);
    importedS1P = elements.first is LoadElement ? (elements.first as LoadElement).s1pDataset : null;

    notifyListeners();
    _logHistory('Imported circuit from local JSON file.');
  }

  /// Parses and attaches a full Touchstone `.s1p` dataset without averaging impedance.
  void importS1P(String content, {String name = 'Imported S1P'}) {
    final dataset = TouchstoneParser.parseS1P(content, name: name);
    pushUndoSnapshot();

    importedS1P = dataset;
    if (elements.isEmpty || elements.first is! LoadElement) {
      elements.insert(0, LoadElement(value: dataset.referenceZ0));
    }

    // Set operating frequency to best-match point or midpoint (always inside measured range).
    final best = dataset.bestMatchPoint;
    final designFreq = best?.frequencyHz ?? dataset.points[dataset.points.length ~/ 2].frequencyHz;
    final evaluated = dataset.evaluateAt(designFreq);

    final load = elements.first as LoadElement;
    load.s1pDataset = dataset;
    load.s1pData = {
      for (final p in dataset.points)
        if (p.impedance.isFinite) p.frequencyHz: p.impedance.value!,
    };
    if (evaluated.impedance.isFinite) {
      load.value = evaluated.impedance.value!.real;
      load.imaginaryValue = evaluated.impedance.value!.imaginary;
    }

    zo = dataset.referenceZ0;
    isSweepEnabled = true;
    sweepStartFreq = dataset.minFrequencyHz;
    sweepEndFreq = dataset.maxFrequencyHz;
    sweepPoints = dataset.points.length.clamp(2, 5001);
    frequency = designFreq;
    lastWarning = dataset.warnings.isNotEmpty ? dataset.warnings.join(' ') : null;
    LocalDatabaseService.instance.saveTouchstoneDataset(
      LocalTouchstoneRecord(
        id: 's1p_${DateTime.now().millisecondsSinceEpoch}',
        name: name,
        format: 's1p',
        content: content,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );

    notifyListeners();
  }

  // ---- REAL WORLD PROBLEM SETS ----
  void setupProblem(dynamic problem) {
    clearAll();
    frequency = (problem.frequency as num).toDouble();
    zo = (problem.zo as num?)?.toDouble() ?? zo;
    targetZin = Complex((problem.targetZ as num?)?.toDouble() ?? zo, 0.0);
    elements
      ..clear()
      ..add(LoadElement(
        value: (problem.loadR as num).toDouble(),
        imaginaryValue: (problem.loadX as num).toDouble(),
      ));
    _logHistory('Loaded Problem: ${problem.title}');
    notifyListeners();
  }

  /// Consolidates matching to the unified, verified [MatchingSolver].
  MatchingResult autoSolveCurrentLoad({bool openStub = false, double velocityFactor = 1.0}) {
    if (elements.isEmpty || elements.first is! LoadElement) {
      const res = MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'No LoadElement defined at index 0.',
      );
      lastMatchingResult = res;
      return res;
    }

    final load = elements.first as LoadElement;
    final eval = load.evaluateLoad(frequency);
    if (!eval.impedance.isFinite) {
      const res = MatchingResult(
        status: MatchingStatus.unsupportedInput,
        solutions: [],
        message: 'Load impedance is infinite, short, or outside the S1P measured range.',
      );
      lastMatchingResult = res;
      lastWarning = res.message;
      notifyListeners();
      return res;
    }

    final result = MatchingSolver.solveSingleStub(
      zLoad: eval.impedance.value!,
      z0: zo,
      frequencyHz: frequency,
      openStub: openStub,
      velocityFactor: velocityFactor,
      returnElectricalLength: true,
    );
    lastMatchingResult = result;

    if (result.hasSolutions) {
      pushUndoSnapshot();
      final chosen = result.solutions.first;
      elements
        ..clear()
        ..add(load)
        ..addAll(chosen.elements.map(circuitElementFromSpec));
      matchingMode = MatchingMode.singleStub;
      lastWarning = null;
      _logHistory('Solved single-stub match (residual |Γ| = ${chosen.residualGammaMag.toStringAsExponential(2)}).');
    } else {
      lastWarning = result.message;
    }

    notifyListeners();
    return result;
  }

  void nudgeLoad(double dR, double dX) {
    if (elements.isEmpty || elements.first is! LoadElement) return;
    pushUndoSnapshot();
    final load = elements.first as LoadElement;
    final newR = math.max(0.0, load.value + dR);
    final newX = load.imaginaryValue + dX;
    updateLoad(newR, newX);
  }
}
