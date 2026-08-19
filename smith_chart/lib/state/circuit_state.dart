import 'package:complex/complex.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'package:smith_chart/models/circuit_element.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

enum MatchingMode { none, singleStub, doubleStub }

class CircuitSnapshot {
  final String elementsJson;
  final double zo;
  final double frequency;

  CircuitSnapshot({
    required this.elementsJson,
    required this.zo,
    required this.frequency,
  });
}

class CircuitState extends ChangeNotifier {
  CircuitState() {
    loadTheme();
  }

  double frequency = 1.0 * 1e9; // 1 GHz in Hz
  double zo = 50.0; // System impedance
  bool isAdmittanceView = false; // Toggle for Admittance View
  bool isTowardsGenerator = true; // Toggle for WTG/WTL view
  ThemeMode themeMode = ThemeMode.light;
  bool isColorblindMode = false;
  Complex targetZin = const Complex(50.0, 0.0); // Target input impedance
  
  bool _isExamMode = false;
  bool get isExamMode => _isExamMode;
  
  bool _playFeedbackSound = false;
  bool get playFeedbackSound => _playFeedbackSound;

  void setExamMode(bool val) {
    _isExamMode = val;
    notifyListeners();
  }
  
  void setPlayFeedbackSound(bool val) async {
    _playFeedbackSound = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('playFeedbackSound', val);
    notifyListeners();
  }

  MatchingMode matchingMode = MatchingMode.none;
  double doubleStubSpacing = 0.125; // Textbook standard λ/8

  bool isSweepEnabled = false;
  double sweepStartFreq = 0.5 * 1e9;
  double sweepEndFreq = 1.5 * 1e9;
  int sweepPoints = 50;

  void toggleSweep() {
    isSweepEnabled = !isSweepEnabled;
    notifyListeners();
  }

  void updateSweepRange(double start, double end) {
    sweepStartFreq = start;
    sweepEndFreq = end;
    notifyListeners();
  }

  List<Complex> get sweepTrace {
    if (!isSweepEnabled || elements.isEmpty) return [];
    List<Complex> trace = [];
    double step = (sweepEndFreq - sweepStartFreq) / (sweepPoints - 1);
    for (int i = 0; i < sweepPoints; i++) {
      double f = sweepStartFreq + i * step;
      Complex z = Complex.zero;
      for (var e in elements) {
        z = e.calculateImpedance(z, f, zo);
      }
      Complex zNorm = z / Complex(zo, 0);
      trace.add(zNorm);
    }
    return trace;
  }

  double get bandwidthVswr2 {
    if (!isSweepEnabled || elements.isEmpty) return 0.0;
    double start = -1;
    double end = -1;
    double step = (sweepEndFreq - sweepStartFreq) / (sweepPoints - 1);
    for (int i = 0; i < sweepPoints; i++) {
      double f = sweepStartFreq + i * step;
      Complex z = Complex.zero;
      for (var e in elements) {
        z = e.calculateImpedance(z, f, zo);
      }
      Complex zNorm = z / Complex(zo, 0);
      Complex gamma = (zNorm - Complex.one) / (zNorm + Complex.one);
      double mag = gamma.abs();
      double vswr = mag >= 0.999 ? 999.0 : (1 + mag) / (1 - mag);
      if (vswr <= 2.0) {
        if (start == -1) start = f;
        end = f;
      }
    }
    if (start != -1 && end != -1) return end - start;
    return 0.0;
  }

  void toggleDirection() {
    isTowardsGenerator = !isTowardsGenerator;
    notifyListeners();
  }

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
    ));
    // Cap stack size if needed
    if (_undoStack.length > 50) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  void undo() {
    if (!canUndo) return;
    
    final currentElementsJson = jsonEncode(elements.map((e) => e.toJson()).toList());
    _redoStack.add(CircuitSnapshot(
      elementsJson: currentElementsJson,
      zo: zo,
      frequency: frequency,
    ));

    final snapshot = _undoStack.removeLast();
    _restoreSnapshot(snapshot);
    _logHistory("Undo");
    notifyListeners();
  }

  void redo() {
    if (!canRedo) return;

    final currentElementsJson = jsonEncode(elements.map((e) => e.toJson()).toList());
    _undoStack.add(CircuitSnapshot(
      elementsJson: currentElementsJson,
      zo: zo,
      frequency: frequency,
    ));

    final snapshot = _redoStack.removeLast();
    _restoreSnapshot(snapshot);
    _logHistory("Redo");
    notifyListeners();
  }

  void _restoreSnapshot(CircuitSnapshot snapshot) {
    zo = snapshot.zo;
    frequency = snapshot.frequency;
    final List<dynamic> parsedList = jsonDecode(snapshot.elementsJson);
    elements = parsedList.map((e) => CircuitElement.fromJson(e)).toList();
  }

  Future<void> _logHistory(String message) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final history = prefs.getStringList('chat_history') ?? [];
      history.add(jsonEncode({'text': '⚙️ **DESIGN:** $message', 'isUser': false}));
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
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('theme_mode', themeMode.index);
  }

  Future<void> toggleColorblindMode() async {
    isColorblindMode = !isColorblindMode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('colorblind_mode', isColorblindMode);
  }

  Future<void> loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final modeIndex = prefs.getInt('theme_mode');
    if (modeIndex != null && modeIndex >= 0 && modeIndex < ThemeMode.values.length) {
      themeMode = ThemeMode.values[modeIndex];
    }
    isColorblindMode = prefs.getBool('colorblind_mode') ?? false;
    _playFeedbackSound = prefs.getBool('playFeedbackSound') ?? false;
    notifyListeners();
  }

  // The simplified model assumes components are added sequentially from the Load towards the Source.
  // The first element is ALWAYS the Load.
  List<CircuitElement> elements = [
    LoadElement(value: 50.0, imaginaryValue: 0.0), // Start with 50 Ohm load
  ];

  void toggleAdmittanceView() {
    isAdmittanceView = !isAdmittanceView;
    notifyListeners();
  }

  // The path of normalized impedances [z1, z2, z3...] to draw on the chart
  List<Complex> get trajectory {
    List<Complex> points = [];
    Complex currentZ = Complex.zero;

    // 1. Calculate base impedances at each step
    for (int i = 0; i < elements.length; i++) {
      // For the first element (Load), there is no 'prev', it defines itself inside calculateImpedance
      if (i == 0) {
        currentZ = elements[i].calculateImpedance(Complex.zero, frequency, zo);
      } else {
        currentZ = elements[i].calculateImpedance(currentZ, frequency, zo);
      }

      // Normalize for Smith Chart
      Complex zNorm = currentZ / Complex(zo, 0);
      points.add(zNorm);
    }
    return points;
  }

  // Get the final input impedance (denormalized)
  Complex get inputImpedance {
    Complex z = Complex.zero;
    for (var e in elements) {
      z = e.calculateImpedance(z, frequency, zo);
    }
    return z;
  }

  // Calculated Admittance Y = 1/Z
  Complex get admittance {
    if (inputImpedance.abs() < 1e-9) { return Complex(double.infinity, 0); }
    return Complex.one / inputImpedance;
  }

  Complex get reflectionCoefficient {
    if (elements.isEmpty) return Complex.zero;
    Complex zIn = inputImpedance;
    Complex zNorm = zIn / Complex(zo, 0);
    return (zNorm - Complex.one) / (zNorm + Complex.one);
  }

  double get distanceToVoltageMax {
    Complex gamma = reflectionCoefficient;
    double phaseRad = math.atan2(gamma.imaginary, gamma.real);
    return (phaseRad / (4 * math.pi)) + (phaseRad < 0 ? 0.5 : 0.0);
  }

  double get distanceToVoltageMin {
    double dMin = distanceToVoltageMax - 0.25;
    if (dMin < 0) dMin += 0.5;
    return dMin;
  }

  double get vswr {
    double mag = reflectionCoefficient.abs();
    if (mag >= 0.9999) { return 999.0; } // Cap at practical infinity
    return (1 + mag) / (1 - mag);
  }

  double get returnLoss {
    double mag = reflectionCoefficient.abs();
    if (mag < 1e-9) { return 999.0; } // Perfect match
    if (mag >= 1.0) { return 0.0; } // Total reflection
    return -20 * math.log(mag) / math.ln10;
  }

  /// Power delivered to load divided by incident power.
  double get transmissionEfficiency {
    double mag = reflectionCoefficient.abs();
    double efficiency = 1.0 - (mag * mag);
    return (efficiency * 100.0).clamp(0.0, 100.0);
  }

  /// Power lost due to reflection (dB).
  double get mismatchLoss {
    double mag = reflectionCoefficient.abs();
    if (mag >= 0.9999) { return 99.0; } // Signal mostly reflected
    return -10 * math.log(1.0 - (mag * mag)) / math.ln10;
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
          ),
          ShortStub(
            id: 'ex_ss_stub',
            length: 0.1213,
            isElectricalLength: true,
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
          ),
          TransmissionLine(
            id: 'ex_ds_line',
            length: 0.125,
            isElectricalLength: true,
          ),
          ShortStub(
            id: 'ex_ds_stub2',
            length: 0.0260,
            isElectricalLength: true,
          ),
        ]);
        break;
      default:
        elements.add(LoadElement(value: 50.0, imaginaryValue: 0.0));
    }
    notifyListeners();
    _logHistory("Loaded example: $type");
  }

  void loadLabQuestion(double newZo, List<CircuitElement> newElements) {
    pushUndoSnapshot();
    zo = newZo;
    elements.clear();
    elements.addAll(newElements);
    notifyListeners();
    _logHistory("Loaded lab question components.");
  }

  void addElement(CircuitElement element) {
    pushUndoSnapshot();
    elements.add(element);
    notifyListeners();
    _logHistory("Added ${element.displayName}");
  }

  void clearAll() {
    pushUndoSnapshot();
    elements.clear();
    elements.add(LoadElement(value: zo, imaginaryValue: 0.0));
    notifyListeners();
    _logHistory("Cleared the chart.");
  }

  void removeLast() {
    if (elements.length > 1) {
      pushUndoSnapshot();
      final removed = elements.removeLast();
      notifyListeners();
      _logHistory("Removed ${removed.displayName}");
    }
  }

  void removeElementAt(int index) {
    if (index > 0 && index < elements.length) { // Prevent removing Load at index 0
      pushUndoSnapshot();
      final removed = elements.removeAt(index);
      notifyListeners();
      _logHistory("Removed ${removed.displayName}");
    }
  }

  void updateTargetZin(double r, double x) {
    targetZin = Complex(r, x);
    notifyListeners();
    _logHistory("Set target input impedance to $r + j$x Ω");
  }

  void updateLoad(double r, double x) {
    if (elements.isNotEmpty && elements.first is LoadElement) {
      elements[0] = LoadElement(value: r, imaginaryValue: x);
      notifyListeners();
      _logHistory("Set Load Impedance (Z_L) to $r + j$x Ω");
    }
  }

  void updateLastElementLength(double deltaWavelengths) {
    for (int i = elements.length - 1; i >= 0; i--) {
      var el = elements[i];
      if (el is TransmissionLine || el is ShortStub || el is OpenStub) {
        
        bool isElectrical = false;
        double currentLength = 0.0;
        
        if (el is TransmissionLine) {
          isElectrical = el.isElectricalLength;
          currentLength = el.value;
        } else if (el is ShortStub) {
          isElectrical = el.isElectricalLength;
          currentLength = el.value;
        } else if (el is OpenStub) {
          isElectrical = el.isElectricalLength;
          currentLength = el.value;
        }

        double actualDelta = deltaWavelengths;
        if (!isElectrical) {
           double c = 299792458.0;
           double lambdaMeters = c / frequency;
           actualDelta = deltaWavelengths * lambdaMeters;
        }
        
        if (el is TransmissionLine) {
          elements[i] = TransmissionLine(
            id: el.id,
            length: math.max(0.0, currentLength + actualDelta),
            isElectricalLength: isElectrical,
          );
        } else if (el is ShortStub) {
          elements[i] = ShortStub(
            id: el.id,
            length: math.max(0.0, currentLength + actualDelta),
            isElectricalLength: isElectrical,
          );
        } else if (el is OpenStub) {
          elements[i] = OpenStub(
            id: el.id,
            length: math.max(0.0, currentLength + actualDelta),
            isElectricalLength: isElectrical,
          );
        }
        notifyListeners();
        break;
      }
    }
  }

  void updateFrequency(double freqHz) {
    frequency = freqHz;
    notifyListeners();
  }

  void updateZo(double newZo) {
    zo = newZo;
    notifyListeners();
  }

  void setMatchingMode(MatchingMode mode) {
    matchingMode = mode;
    
    // Clear elements except load for a fresh start
    double r = elements.isNotEmpty ? (elements.first as LoadElement).value : zo;
    double x = elements.isNotEmpty ? (elements.first as LoadElement).imaginaryValue : 0.0;
    
    elements.clear();
    elements.add(LoadElement(value: r, imaginaryValue: x));
    
    if (mode == MatchingMode.singleStub) {
      // Setup placeholders for single stub: Line + Shunt Stub
      elements.add(TransmissionLine(
        id: 'manual_ss_line_${DateTime.now().millisecondsSinceEpoch}',
        length: 0.0,
        isElectricalLength: true,
      ));
      elements.add(ShortStub(
        id: 'manual_ss_stub_${DateTime.now().millisecondsSinceEpoch}',
        length: 0.0,
        isElectricalLength: true,
      ));
    } else if (mode == MatchingMode.doubleStub) {
      // Setup placeholders for double stub: Stub1 + Line (d) + Stub2
      elements.add(ShortStub(
        id: 'manual_ds_stub1_${DateTime.now().millisecondsSinceEpoch}',
        length: 0.10,
        isElectricalLength: true,
      ));
      elements.add(TransmissionLine(
        id: 'manual_ds_line',
        length: doubleStubSpacing,
        isElectricalLength: true,
      ));
      elements.add(ShortStub(
        id: 'manual_ds_stub2_${DateTime.now().millisecondsSinceEpoch}',
        length: 0.0,
        isElectricalLength: true,
      ));
    }
    
    notifyListeners();
    _logHistory("Manual Matching Mode set to: ${mode.name}");
  }

  void updateDoubleStubSpacing(double value) {
    doubleStubSpacing = value;
    for (int i = 0; i < elements.length; i++) {
      if (elements[i] is TransmissionLine && elements[i].id == 'manual_ds_line') {
        elements[i] = TransmissionLine(
          id: 'manual_ds_line',
          length: value,
          isElectricalLength: true,
        );
      }
    }
    notifyListeners();
  }

  // ---- CLOUD SAVES ----
  
  Future<void> saveCircuitToCloud(String name) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) { throw Exception("User not logged in"); }

    final data = {
      'uid': user.uid,
      'name': name,
      'frequency': frequency,
      'zo': zo,
      'targetZin_r': targetZin.real,
      'targetZin_x': targetZin.imaginary,
      'elements': elements.map((e) => e.toJson()).toList(),
      'createdAt': FieldValue.serverTimestamp(),
    };

    await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('designs')
        .add(data);
    _logHistory("Saved circuit '$name' to cloud.");
  }

  Future<void> loadCircuitFromCloud(Map<String, dynamic> data) async {
    frequency = data['frequency'] as double;
    zo = data['zo'] as double;
    targetZin = Complex(data['targetZin_r'] as double, data['targetZin_x'] as double);
    
    final elemsData = data['elements'] as List;
    elements.clear();
    elements.addAll(elemsData.map((e) => CircuitElement.fromJson(e as Map<String, dynamic>)));
    
    notifyListeners();
    _logHistory("Loaded circuit '${data['name']}' from cloud.");
  }

  // ---- LOCAL OFFLINE JSON EXPORT / IMPORT ----
  String exportCircuitToJson() {
    final data = {
      'frequency': frequency,
      'zo': zo,
      'targetZin_r': targetZin.real,
      'targetZin_x': targetZin.imaginary,
      'elements': elements.map((e) => e.toJson()).toList(),
    };
    return jsonEncode(data);
  }

  void importCircuitFromJson(String jsonString) {
    try {
      final data = jsonDecode(jsonString) as Map<String, dynamic>;
      frequency = data['frequency'] as double;
      zo = data['zo'] as double;
      targetZin = Complex(data['targetZin_r'] as double, data['targetZin_x'] as double);
      
      final elemsData = data['elements'] as List;
      elements.clear();
      elements.addAll(elemsData.map((e) => CircuitElement.fromJson(e as Map<String, dynamic>)));
      
      notifyListeners();
      _logHistory("Imported circuit from local JSON file.");
    } catch (e) {
      throw Exception('Failed to load circuit from cloud: $e');
    }
  }

  void importS1P(String content) {
    try {
      final lines = content.split('\n');
      Map<double, Complex> parsedData = {};
      double freqMultiplier = 1e9; // default GHz
      String format = 'MA'; // default Magnitude/Angle
      double referenceZ = 50.0;

      for (var line in lines) {
        line = line.trim();
        if (line.isEmpty || line.startsWith('!')) continue;
        
        if (line.startsWith('#')) {
          final parts = line.split(RegExp(r'\s+'));
          for (int i = 1; i < parts.length; i++) {
            final p = parts[i].toUpperCase();
            if (p == 'HZ') { freqMultiplier = 1.0; }
            else if (p == 'KHZ') { freqMultiplier = 1e3; }
            else if (p == 'MHZ') { freqMultiplier = 1e6; }
            else if (p == 'GHZ') { freqMultiplier = 1e9; }
            else if (p == 'MA') { format = 'MA'; }
            else if (p == 'RI') { format = 'RI'; }
            else if (p == 'DB') { format = 'DB'; }
            else if (p == 'R' && i + 1 < parts.length) {
              referenceZ = double.tryParse(parts[i+1]) ?? 50.0;
            }
          }
          continue;
        }

        // Parse data row (freq, val1, val2)
        final data = line.split(RegExp(r'\s+'));
        if (data.length >= 3) {
          final f = double.tryParse(data[0]);
          final v1 = double.tryParse(data[1]);
          final v2 = double.tryParse(data[2]);
          if (f != null && v1 != null && v2 != null) {
            double freqHz = f * freqMultiplier;
            Complex gamma;
            if (format == 'MA') {
              // v1 = mag, v2 = angle(deg)
              double angleRad = v2 * math.pi / 180.0;
              gamma = Complex(v1 * math.cos(angleRad), v1 * math.sin(angleRad));
            } else if (format == 'RI') {
              gamma = Complex(v1, v2);
            } else { // DB
              double mag = math.pow(10, v1 / 20.0).toDouble();
              double angleRad = v2 * math.pi / 180.0;
              gamma = Complex(mag * math.cos(angleRad), mag * math.sin(angleRad));
            }
            
            // Convert Gamma to Z
            // Z = Zo * (1 + Gamma) / (1 - Gamma)
            Complex numerator = Complex.one + gamma;
            Complex denominator = Complex.one - gamma;
            Complex zNorm = numerator / denominator;
            Complex z = zNorm * Complex(referenceZ, 0);
            
            parsedData[freqHz] = z;
          }
        }
      }

      if (parsedData.isNotEmpty) {
        pushUndoSnapshot();
        if (elements.isEmpty || elements.first is! LoadElement) {
          elements.insert(0, LoadElement(value: 50));
        }
        final load = elements.first as LoadElement;
        
        // Find the average resistance and reactance to use as the base value
        double avgR = 0;
        double avgX = 0;
        for (var z in parsedData.values) {
          avgR += z.real;
          avgX += z.imaginary;
        }
        avgR /= parsedData.length;
        avgX /= parsedData.length;
        
        load.value = avgR;
        load.imaginaryValue = avgX;
        load.s1pData = parsedData;
        
        // Automatically enable sweep mode and set range
        final freqs = parsedData.keys.toList()..sort();
        isSweepEnabled = true;
        sweepStartFreq = freqs.first;
        sweepEndFreq = freqs.last;
        sweepPoints = freqs.length > 500 ? 500 : freqs.length;
        frequency = (sweepStartFreq + sweepEndFreq) / 2.0;
        
        notifyListeners();
      }
    } catch (e) {
      throw Exception('Failed to parse .s1p file: $e');
    }
  }

  // ---- REAL WORLD PROBLEM SETS ----
  void setupProblem(dynamic problem) {
    clearAll();
    frequency = problem.frequency;
    targetZin = Complex(problem.targetZ, 0);
    elements.add(LoadElement(value: problem.loadR, imaginaryValue: problem.loadX));
    _logHistory("Loaded Problem: ${problem.title}");
    notifyListeners();
  }

  void autoSolveCurrentLoad() {
    if (elements.isEmpty || elements.first is! LoadElement) { return; }
    
    final load = elements.first as LoadElement;
    final zL = Complex(load.value, load.imaginaryValue) / Complex(zo, 0);
    final yL = Complex(1, 0) / zL;
    
    final g = yL.real;
    final b = yL.imaginary;
    
    double t1;
    if ((g - 1).abs() < 1e-5) {
      t1 = 0;
    } else {
      double discriminant = g * (math.pow(1 - g, 2) + b * b) / g;
      if (discriminant < 0) { return; }
      double root = math.sqrt(discriminant);
      t1 = (b + root) / (g - 1);
    }
    
    double d1 = math.atan(t1) / (2 * math.pi);
    if (d1 < 0) { d1 += 0.5; }
    
    // Y at distance d1
    final z1 = (zL + Complex(0, math.tan(2 * math.pi * d1))) / (Complex(1, 0) + zL * Complex(0, math.tan(2 * math.pi * d1)));
    final y1 = Complex(1, 0) / z1;
    
    final bStub = -y1.imaginary;
    double l1 = 0;
    if (bStub != 0) {
      l1 = math.atan(-1 / bStub) / (2 * math.pi);
      if (l1 < 0) { l1 += 0.5; }
    }
    
    elements.clear();
    elements.add(load);
    if (d1 > 0.001) {
      elements.add(TransmissionLine(id: 'ai_line', length: d1, isElectricalLength: true));
    }
    if (l1 > 0.001) {
      elements.add(ShortStub(id: 'ai_stub', length: l1, isElectricalLength: true));
    }
    
    matchingMode = MatchingMode.singleStub;
    _logHistory("AI Solved Load match using Single Stub.");
    notifyListeners();
  }

  void nudgeLoad(double dR, double dX) {
    if (elements.isEmpty) return;
    pushUndoSnapshot();
    
    final load = elements.first;
    if (load is LoadElement) {
      double newR = math.max(0, load.value + dR);
      double newX = load.imaginaryValue + dX;
      updateLoad(newR, newX);
    }
  }
}
