import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:smith_chart/ai/nlp_engine.dart';
import 'firebase_options.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smith_chart/smith_chart_widget.dart';
import 'package:smith_chart/results_panel.dart';
import 'package:smith_chart/ui/onboarding_tour.dart';
import 'package:smith_chart/components_panel.dart';
import 'package:smith_chart/ai/ai_assistant_panel.dart';
import 'package:smith_chart/ui/schematic_widget.dart';
import 'package:smith_chart/ui/landing_page.dart';
import 'package:smith_chart/ui/examples_page.dart';
import 'package:smith_chart/ui/history_page.dart';
import 'package:smith_chart/ui/login_page.dart';
import 'package:smith_chart/ui/assessment_page.dart';
import 'package:smith_chart/ui/faculty_dashboard.dart';
import 'package:smith_chart/utils/file_manager.dart';
import 'package:smith_chart/models/circuit_element.dart';
import 'package:complex/complex.dart';
import 'dart:ui' as dart_ui;
import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/rendering.dart';
import 'package:pdf/widgets.dart' as pw;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint("Firebase init failed (Did you run flutterfire configure?): $e");
  }
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => CircuitState()),
        ChangeNotifierProvider(create: (_) => AuthState()),
      ],
      child: const SmithChartIO(),
    ),
  );
}

class SmithChartIO extends StatelessWidget {
  const SmithChartIO({super.key});

  @override
  Widget build(BuildContext context) {
    final circuitState = Provider.of<CircuitState>(context);
    return MaterialApp(
      title: 'Smith Chart.io',
      theme: ThemeData(
        useMaterial3: true,
        primaryColor: const Color(0xFF0055FF),
        scaffoldBackgroundColor: const Color(0xFFF5F5FA),
        colorScheme: const ColorScheme.light(
          primary: Color(0xFF0055FF),
          secondary: Color(0xFFD50055),
          surface: Color(0xFFFFFFFF),
        ),
      ),
      darkTheme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F0F1A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00D2FF),
          secondary: Color(0xFFFF007F),
          surface: Color(0xFF1E1E2F),
        ),
      ),
      themeMode: circuitState.themeMode,
      home: Consumer<AuthState>(
        builder: (context, auth, _) {
          if (auth.role == UserRole.none) {
            return const LoginPage();
          }
          if (auth.role == UserRole.faculty) {
            return FacultyDashboard(
              onEnterLab: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => SmithChartHomeScreen(
                      circuitState: circuitState,
                      onExit: () {
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        } else {
                          Navigator.of(context).pushAndRemoveUntil(
                            MaterialPageRoute(builder: (_) => const SmithChartIO()),
                            (route) => false,
                          );
                        }
                      },
                    ),
                  ),
                );
              },
            );
          }
          if (auth.role == UserRole.student && !auth.isAssessmentComplete) {
            return const AssessmentPage();
          }
          if (auth.hasFailedAssessment) {
            return ExamplesPage(
              state: circuitState,
              onBack: () {},
              onApply: () {},
            );
          }
          return LandingPage(
            onStartEngineering: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SmithChartHomeScreen(
                    circuitState: circuitState,
                    onExit: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      } else {
                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(builder: (_) => const SmithChartIO()),
                          (route) => false,
                        );
                      }
                    },
                  ),
                ),
              );
            },
            onStartExam: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AssessmentPage()),
              );
            },
            onStartTutorials: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ExamplesPage(
                    state: circuitState,
                    onBack: () => Navigator.of(context).pop(),
                    onApply: () {
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (_) => SmithChartHomeScreen(
                            circuitState: circuitState,
                            onExit: () {
                              if (Navigator.of(context).canPop()) {
                                Navigator.of(context).pop();
                              } else {
                                Navigator.of(context).pushAndRemoveUntil(
                                  MaterialPageRoute(builder: (_) => const SmithChartIO()),
                                  (route) => false,
                                );
                              }
                            },
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            },
            onViewHistory: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => HistoryPage(onBack: () => Navigator.of(context).pop())),
              );
            },
          );
        },
      ),
      debugShowCheckedModeBanner: false,
    );
  }
}

class UndoIntent extends Intent {}
class RedoIntent extends Intent {}
class NudgeUpIntent extends Intent {}
class NudgeDownIntent extends Intent {}
class NudgeLeftIntent extends Intent {}
class NudgeRightIntent extends Intent {}
class DeselectIntent extends Intent {}

class SmithChartHomeScreen extends StatefulWidget {
  final CircuitState circuitState;
  final VoidCallback onExit;
  final bool isExamMode;
  final String? examId;
  final int? timeLimit; // in minutes
  const SmithChartHomeScreen({
    required this.circuitState,
    required this.onExit,
    this.isExamMode = false,
    this.examId,
    this.timeLimit,
    super.key,
  });

  @override
  State<SmithChartHomeScreen> createState() => _SmithChartHomeScreenState();
}

class _SmithChartHomeScreenState extends State<SmithChartHomeScreen> with WidgetsBindingObserver {
  bool _showAiPanel = false;
  bool _showOnboarding = false;
  bool _hasWarnedMalpractice = false;

  Timer? _examTimer;
  int _secondsRemaining = 0;
  
  double _lastVswr = 999.0;

  final GlobalKey _chartKey = GlobalKey();
  final GlobalKey _componentsKey = GlobalKey();
  final GlobalKey _resultsKey = GlobalKey();
  final GlobalKey _aiKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.circuitState.setExamMode(widget.isExamMode);
    });
    
    widget.circuitState.addListener(_checkVswr);
    
    if (widget.isExamMode) {
      WidgetsBinding.instance.addObserver(this);
      if (widget.timeLimit != null && widget.timeLimit! > 0) {
        _secondsRemaining = widget.timeLimit! * 60;
        _examTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (_secondsRemaining > 0) {
            setState(() => _secondsRemaining--);
          } else {
            _examTimer?.cancel();
            _forceSubmitExam();
          }
        });
      }
    }
    _checkOnboarding();
  }

  @override
  void dispose() {
    widget.circuitState.removeListener(_checkVswr);
    widget.circuitState.setExamMode(false);
    _examTimer?.cancel();
    if (widget.isExamMode) {
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }

  void _forceSubmitExam() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Time's up! Exam auto-submitted."),
        backgroundColor: Colors.redAccent,
        duration: Duration(seconds: 3),
      )
    );
    widget.onExit(); // or Navigator.pop(context);
  }

  void _checkVswr() {
    double current = widget.circuitState.vswr;
    if (_lastVswr >= 1.5 && current < 1.5) {
      _triggerMatchSuccess();
    }
    _lastVswr = current;
  }
  
  void _triggerMatchSuccess() {
    if (widget.isExamMode) return; // Optional: don't distract during exams
    final z = widget.circuitState.trajectory.isNotEmpty ? widget.circuitState.trajectory.last : Complex.one;
    final gamma = (z - Complex.one) / (z + Complex.one);
    final msg = NLPEngine.generateMatchFeedback(widget.circuitState.vswr, gamma.abs());
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: Colors.green.withValues(alpha: 0.9),
        duration: const Duration(seconds: 3),
      ));
      
      if (widget.circuitState.playFeedbackSound) {
        HapticFeedback.mediumImpact();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (!widget.isExamMode) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive || state == AppLifecycleState.hidden) {
      _logMalpractice("app_backgrounded ($state)");
    }
  }

  void _logMalpractice(String action) {
    final auth = Provider.of<AuthState>(context, listen: false);
    final user = FirebaseAuth.instance.currentUser;
    final userName = auth.userName;
    if (user != null) {
      FirebaseFirestore.instance.collection('malpractice_logs').add({
        'studentId': user.uid,
        'studentName': userName ?? 'Unknown',
        'examId': widget.examId ?? 'unknown',
        'timestamp': FieldValue.serverTimestamp(),
        'action': action,
      });
    }

    if (!_hasWarnedMalpractice) {
      _hasWarnedMalpractice = true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Warning: Please stay on this tab during the exam!",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            backgroundColor: Colors.redAccent,
            duration: Duration(seconds: 5),
          ),
        );
      }
    }
  }

  Future<void> _checkOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('hasSeenOnboarding') != true) {
      if (mounted) setState(() => _showOnboarding = true);
    }
  }

  Future<void> _exportChartImage() async {
    try {
      final boundary = _chartKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: dart_ui.ImageByteFormat.png);
      final pngBytes = byteData!.buffer.asUint8List();
      
      FileManager.downloadBytes(pngBytes, 'smith_chart_export.png');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Exported Chart Image successfully!")));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed to export image: $e")));
    }
  }

  Future<void> _exportPdfReport() async {
    try {
      final boundary = _chartKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: dart_ui.ImageByteFormat.png);
      final pngBytes = byteData!.buffer.asUint8List();

      final pdf = pw.Document();
      final imageWidget = pw.MemoryImage(pngBytes);
      final state = widget.circuitState;
      final gamma = state.reflectionCoefficient;
      final zNorm = state.inputImpedance / Complex(state.zo, 0);
      final vswr = state.vswr;
      final ml = state.mismatchLoss;

      pdf.addPage(
        pw.Page(
          build: (pw.Context context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text("Smith Chart Lab Report", style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 20),
                pw.Center(
                  child: pw.Image(imageWidget, height: 400),
                ),
                pw.SizedBox(height: 40),
                pw.Text("Current Circuit Metrics:", style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 10),
                pw.TableHelper.fromTextArray(
                  context: context,
                  data: <List<String>>[
                    ['Metric', 'Value'],
                    ['Input Impedance (Normalized)', '${zNorm.real.toStringAsFixed(3)} ${zNorm.imaginary >= 0 ? '+' : ''} j${zNorm.imaginary.toStringAsFixed(3)}'],
                    ['Reflection Coefficient (Γ)', '${gamma.abs().toStringAsFixed(3)} ∠ ${(gamma.argument() * 180 / 3.14159).toStringAsFixed(1)}°'],
                    ['VSWR', vswr > 998 ? '∞' : vswr.toStringAsFixed(2)],
                    ['Mismatch Loss', '${ml.toStringAsFixed(2)} dB'],
                  ],
                ),
              ],
            );
          },
        ),
      );

      final pdfBytes = await pdf.save();
      FileManager.downloadBytes(pdfBytes, 'smith_chart_report.pdf', mimeType: 'application/pdf');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Exported PDF Report successfully!")));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed to export PDF: $e")));
    }
  }

  void _showSaveDialog(BuildContext context, CircuitState state) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Save Circuit"),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: "Circuit Name"),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () async {
              if (controller.text.trim().isNotEmpty) {
                try {
                  await state.saveCircuitToCloud(controller.text.trim());
                  if (context.mounted) Navigator.pop(ctx);
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Saved!")));
                } catch (e) {
                  if (context.mounted) {
                    Navigator.pop(ctx); // Close dialog even on error
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text("Save Failed: Database might not be initialized. Error: $e"),
                        backgroundColor: Colors.redAccent,
                        duration: const Duration(seconds: 4),
                      ),
                    );
                  }
                }
              }
            },
            child: const Text("Save"),
          ),
        ],
      ),
    );
  }

  void _showReverseSolveDialog(BuildContext context, CircuitState state) {
    final swrController = TextEditingController(text: "2.0");
    final dMinController = TextEditingController(text: "0.1");
    final zoController = TextEditingController(text: state.zo.toString());

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Reverse Solve (Find Load ZL)"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: zoController,
              decoration: const InputDecoration(labelText: "Z0 (Ω)"),
              keyboardType: TextInputType.number,
            ),
            TextField(
              controller: swrController,
              decoration: const InputDecoration(labelText: "Measured SWR"),
              keyboardType: TextInputType.number,
            ),
            TextField(
              controller: dMinController,
              decoration: const InputDecoration(labelText: "Distance to V_min (d_min in λ)"),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () {
              double swr = double.tryParse(swrController.text) ?? 1.0;
              double dMin = double.tryParse(dMinController.text) ?? 0.0;
              double zo = double.tryParse(zoController.text) ?? 50.0;
              
              if (swr < 1.0) swr = 1.0;
              
              double magGamma = (swr - 1) / (swr + 1);
              double phaseRad = math.pi + 4 * math.pi * dMin;
              
              while (phaseRad > math.pi) { phaseRad -= 2 * math.pi; }
              while (phaseRad < -math.pi) { phaseRad += 2 * math.pi; }

              Complex gammaL = Complex(magGamma * math.cos(phaseRad), magGamma * math.sin(phaseRad));
              Complex zLNorm = (Complex.one + gammaL) / (Complex.one - gammaL);
              Complex zL = zLNorm * Complex(zo, 0);

              state.loadLabQuestion(zo, [LoadElement(value: zL.real, imaginaryValue: zL.imaginary)]);
              
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text("Plotted Load: ${zL.real.toStringAsFixed(2)} ${zL.imaginary >= 0 ? '+' : ''} j${zL.imaginary.toStringAsFixed(2)} Ω")),
              );
            },
            child: const Text("Solve & Plot"),
          ),
        ],
      ),
    );
  }

  void _showLoadDialog(BuildContext context, CircuitState state) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("My Saved Circuits"),
        content: SizedBox(
          width: 300,
          height: 400,
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('users').doc(user.uid).collection('designs').orderBy('createdAt', descending: true).snapshots(),
            builder: (ctx, snapshot) {
              if (snapshot.hasError) return Text("Error: ${snapshot.error}");
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              
              final docs = snapshot.data!.docs;
              if (docs.isEmpty) return const Center(child: Text("No saved circuits."));
              
              return ListView.builder(
                itemCount: docs.length,
                itemBuilder: (ctx, i) {
                  final data = docs[i].data() as Map<String, dynamic>;
                  return ListTile(
                    leading: const Icon(Icons.cloud_done),
                    title: Text(data['name'] ?? 'Unnamed'),
                    onTap: () {
                      state.loadCircuitFromCloud(data);
                      Navigator.pop(ctx);
                    },
                    trailing: IconButton(
                      icon: const Icon(Icons.delete, color: Colors.red),
                      onPressed: () => docs[i].reference.delete(),
                    ),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Close")),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final circuitState = widget.circuitState;
    return ListenableBuilder(
      listenable: circuitState,
      builder: (context, child) {
        final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
        bool isMobile = MediaQuery.of(context).size.width <= 900 && !isLandscape;

        return Shortcuts(
          shortcuts: <ShortcutActivator, Intent>{
            LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyZ): UndoIntent(),
            LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.shift, LogicalKeyboardKey.keyZ): RedoIntent(),
            LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyY): RedoIntent(),
            LogicalKeySet(LogicalKeyboardKey.escape): DeselectIntent(),
            LogicalKeySet(LogicalKeyboardKey.arrowUp): NudgeUpIntent(),
            LogicalKeySet(LogicalKeyboardKey.arrowDown): NudgeDownIntent(),
            LogicalKeySet(LogicalKeyboardKey.arrowLeft): NudgeLeftIntent(),
            LogicalKeySet(LogicalKeyboardKey.arrowRight): NudgeRightIntent(),
          },
          child: Actions(
            actions: <Type, Action<Intent>>{
              UndoIntent: CallbackAction<UndoIntent>(onInvoke: (_) => circuitState.undo()),
              RedoIntent: CallbackAction<RedoIntent>(onInvoke: (_) => circuitState.redo()),
              DeselectIntent: CallbackAction<DeselectIntent>(onInvoke: (_) => FocusScope.of(context).unfocus()),
              NudgeUpIntent: CallbackAction<NudgeUpIntent>(onInvoke: (_) => circuitState.nudgeLoad(0, 0.1)),
              NudgeDownIntent: CallbackAction<NudgeDownIntent>(onInvoke: (_) => circuitState.nudgeLoad(0, -0.1)),
              NudgeRightIntent: CallbackAction<NudgeRightIntent>(onInvoke: (_) => circuitState.nudgeLoad(0.1, 0)),
              NudgeLeftIntent: CallbackAction<NudgeLeftIntent>(onInvoke: (_) => circuitState.nudgeLoad(-0.1, 0)),
            },
            child: Focus(
              autofocus: true,
              child: DefaultTabController(
                length: isMobile ? 3 : 1,
                child: Scaffold(
                  resizeToAvoidBottomInset: false,
                  body: SafeArea(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                  bool showTabs = constraints.maxWidth <= 900 && MediaQuery.of(context).orientation != Orientation.landscape;
                  final isDark =
                      Theme.of(context).brightness == Brightness.dark;
                  return Stack(
                    children: [
                      // MAIN CONTENT
                      Container(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: Alignment.center,
                            radius: 1.5,
                            colors: isDark
                                ? [
                                    const Color(0xFF1A1A2E),
                                    const Color(0xFF0F0F1A),
                                  ]
                                : [
                                    const Color(0xFFFFFFFF),
                                    const Color(0xFFE0E0E5),
                                  ],
                          ),
                        ),
                        child: Column(
                          children: [
                            // AppBar
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                              color: Colors.black.withValues(
                                alpha: 0.8,
                              ), // Darker for contrast
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.radar,
                                    color: Color(0xFF00F0FF),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    'SMITH CHART.IO',
                                    style: TextStyle(
                                      fontSize: constraints.maxWidth < 600 ? 14 : 20,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: constraints.maxWidth < 600 ? 1 : 2,
                                      color: Colors.white,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.home,
                                      color: Colors.white,
                                    ),
                                    onPressed: widget.onExit,
                                    tooltip: 'Exit to Home',
                                  ),
                                  const Spacer(),
                                  if (widget.isExamMode && widget.timeLimit != null)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                                      child: Text(
                                        "Time Remaining: ${_secondsRemaining ~/ 60}:${(_secondsRemaining % 60).toString().padLeft(2, '0')}",
                                        style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 16),
                                      ),
                                    ),
                                  const Spacer(),
                                  if (!widget.isExamMode) ...[
                                    if (constraints.maxWidth < 600)
                                      PopupMenuButton<String>(
                                        icon: const Icon(Icons.more_vert, color: Colors.white),
                                        tooltip: 'More Actions',
                                        onSelected: (value) async {
                                          if (value == 'save') {
                                            _showSaveDialog(context, circuitState);
                                          } else if (value == 'load') {
                                            _showLoadDialog(context, circuitState);
                                          } else if (value == 'export_json') {
                                            final jsonString = circuitState.exportCircuitToJson();
                                            FileManager.downloadJson(jsonString, 'smith_chart_design.json');
                                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Exported JSON successfully!")));
                                          } else if (value == 'export_png') {
                                            _exportChartImage();
                                          } else if (value == 'export_pdf') {
                                            _exportPdfReport();
                                          } else if (value == 'reverse_solve') {
                                            _showReverseSolveDialog(context, circuitState);
                                          } else if (value == 'import_s1p') {
                                            try {
                                              final content = await FileManager.uploadS1P();
                                              if (content != null) {
                                                circuitState.importS1P(content);
                                                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Imported .s1p successfully!")));
                                              }
                                            } catch (e) {
                                              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed to import .s1p: $e")));
                                            }
                                          }
                                          else if (value == 'import_json') {
                                            FileManager.uploadJson((jsonString) {
                                              circuitState.importCircuitFromJson(jsonString);
                                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Imported JSON successfully!")));
                                            });
                                          }
                                        },
                                        itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                                          const PopupMenuItem<String>(value: 'save', child: ListTile(leading: Icon(Icons.cloud_upload, color: Color(0xFF00FF88)), title: Text('Save Circuit'))),
                                          const PopupMenuItem<String>(value: 'load', child: ListTile(leading: Icon(Icons.cloud_download, color: Color(0xFF00D2FF)), title: Text('Load Circuit'))),
                                          const PopupMenuItem<String>(value: 'export_json', child: ListTile(leading: Icon(Icons.download, color: Colors.orangeAccent), title: Text('Export JSON'))),
                                          const PopupMenuItem<String>(value: 'export_png', child: ListTile(leading: Icon(Icons.image, color: Colors.pinkAccent), title: Text('Export PNG'))),
                                          const PopupMenuItem<String>(value: 'export_pdf', child: ListTile(leading: Icon(Icons.picture_as_pdf, color: Colors.redAccent), title: Text('Export PDF'))),
                                          const PopupMenuItem<String>(value: 'import_s1p', child: ListTile(leading: Icon(Icons.file_open, color: Colors.purpleAccent), title: Text('Import .s1p'))),
                                          const PopupMenuItem<String>(value: 'import_json', child: ListTile(leading: Icon(Icons.upload, color: Colors.yellowAccent), title: Text('Import JSON'))),
                                          const PopupMenuItem<String>(value: 'reverse_solve', child: ListTile(leading: Icon(Icons.calculate, color: Colors.cyanAccent), title: Text('Reverse Solve'))),
                                        ],
                                      )
                                    else ...[
                                      IconButton(
                                        icon: const Icon(Icons.cloud_upload, color: Color(0xFF00FF88)),
                                        onPressed: () => _showSaveDialog(context, circuitState),
                                        tooltip: 'Save Circuit to Cloud',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.cloud_download, color: Color(0xFF00D2FF)),
                                        onPressed: () => _showLoadDialog(context, circuitState),
                                        tooltip: 'Load Circuit from Cloud',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.download, color: Colors.orangeAccent),
                                        onPressed: () {
                                          final jsonString = circuitState.exportCircuitToJson();
                                          FileManager.downloadJson(jsonString, 'smith_chart_design.json');
                                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Exported JSON successfully!")));
                                        },
                                        tooltip: 'Export JSON (Local Download)',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.image, color: Colors.pinkAccent),
                                        onPressed: _exportChartImage,
                                        tooltip: 'Export Chart as PNG',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.picture_as_pdf, color: Colors.redAccent),
                                        onPressed: _exportPdfReport,
                                        tooltip: 'Export PDF Report',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.calculate, color: Colors.cyanAccent),
                                        onPressed: () => _showReverseSolveDialog(context, circuitState),
                                        tooltip: 'Reverse Solve',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.file_open, color: Colors.purpleAccent),
                                        onPressed: () async {
                                          try {
                                            final content = await FileManager.uploadS1P();
                                            if (content != null) {
                                              circuitState.importS1P(content);
                                              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Imported .s1p successfully!")));
                                            }
                                          } catch (e) {
                                            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed to import .s1p: $e")));
                                          }
                                        },
                                        tooltip: 'Import .s1p Touchstone',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.upload, color: Colors.yellowAccent),
                                        onPressed: () {
                                          FileManager.uploadJson((jsonString) {
                                            circuitState.importCircuitFromJson(jsonString);
                                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Imported JSON successfully!")));
                                          });
                                        },
                                        tooltip: 'Import JSON (Local Upload)',
                                      ),
                                    ],
                                  ], // End of !widget.isExamMode
                                  if (widget.isExamMode) ...[
                                    IconButton(
                                      icon: const Icon(Icons.refresh, color: Colors.white),
                                      onPressed: circuitState.clearAll,
                                      tooltip: 'Clear Chart',
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        Icons.undo,
                                        color: circuitState.canUndo ? Colors.white : Colors.grey,
                                      ),
                                      onPressed: circuitState.canUndo
                                          ? circuitState.undo
                                          : null,
                                      tooltip: 'Undo',
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        Icons.redo,
                                        color: circuitState.canRedo ? Colors.white : Colors.grey,
                                      ),
                                      onPressed: circuitState.canRedo
                                          ? circuitState.redo
                                          : null,
                                      tooltip: 'Redo',
                                    ),
                                  ],
                                  // Theme Toggle
                                  IconButton(
                                    icon: Icon(
                                      circuitState.themeMode == ThemeMode.system
                                          ? Icons.brightness_auto
                                          : circuitState.themeMode == ThemeMode.light
                                              ? Icons.light_mode
                                              : Icons.dark_mode,
                                      color: Colors.white,
                                    ),
                                    onPressed: circuitState.toggleTheme,
                                    tooltip: 'Theme',
                                  ),
                                  // Colorblind Toggle
                                  IconButton(
                                    icon: Icon(
                                      circuitState.isColorblindMode ? Icons.visibility : Icons.visibility_off,
                                      color: circuitState.isColorblindMode ? Colors.orangeAccent : Colors.white,
                                    ),
                                    onPressed: circuitState.toggleColorblindMode,
                                    tooltip: 'Colorblind Mode',
                                  ),
                                  // AI Toggle
                                  if (!widget.isExamMode)
                                    IconButton(
                                      key: _aiKey,
                                      icon: Icon(
                                        Icons.psychology,
                                        color: _showAiPanel
                                            ? const Color(0xFF6200EE)
                                            : Colors.white,
                                      ),
                                      onPressed: () {
                                        setState(
                                          () => _showAiPanel = !_showAiPanel,
                                        );
                                      },
                                    ),
                                  // Logout
                                  IconButton(
                                    icon: const Icon(
                                      Icons.logout,
                                      color: Colors.redAccent,
                                    ),
                                    onPressed: () => Provider.of<AuthState>(
                                      context,
                                      listen: false,
                                    ).logout(),
                                    tooltip: 'Logout',
                                  ),
                                ],
                              ),
                            ),
                            // Team Badge
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    const Color(
                                      0xFF00D2FF,
                                    ).withValues(alpha: 0.0),
                                    const Color(
                                      0xFF00D2FF,
                                    ).withValues(alpha: 0.2),
                                    const Color(
                                      0xFF00D2FF,
                                    ).withValues(alpha: 0.0),
                                  ],
                                ),
                              ),
                              child: const Center(
                                child: Text(
                                  "PUBLISHED BY AKATSUKI | RF EXCELLENCE",
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 2.5,
                                    color: Color(0xFF00D2FF),
                                  ),
                                ),
                              ),
                            ),
                            if (showTabs)
                              Container(
                                color: Colors.black.withValues(alpha: 0.8),
                                child: const TabBar(
                                  tabs: [
                                    Tab(
                                      icon: Icon(Icons.show_chart),
                                      text: "Chart",
                                    ),
                                    Tab(
                                      icon: Icon(
                                        Icons.settings_input_component,
                                      ),
                                      text: "Parts",
                                    ),
                                    Tab(
                                      icon: Icon(Icons.bar_chart),
                                      text: "Results",
                                    ),
                                  ],
                                  indicatorColor: Color(0xFF00F0FF),
                                  labelColor: Color(0xFF00F0FF),
                                  unselectedLabelColor: Colors.white60,
                                ),
                              ),
                            Expanded(
                              child: constraints.maxWidth > 900
                                  ? Row(
                                      children: [
                                        SizedBox(
                                          width: 280,
                                          child: Padding(
                                            padding: const EdgeInsets.all(12),
                                            child: ComponentsPanel(
                                              key: _componentsKey,
                                              state: circuitState,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.all(24.0),
                                            child: Column(
                                              children: [
                                                Expanded(
                                                  child: SmithChartWidget(
                                                    trajectory: circuitState
                                                        .trajectory,
                                                    elements:
                                                        circuitState.elements,
                                                    isAdmittanceView:
                                                        circuitState
                                                            .isAdmittanceView,
                                                    frequency:
                                                        circuitState.frequency,
                                                    isTowardsGenerator:
                                                        circuitState.isTowardsGenerator,
                                                    matchingMode:
                                                        circuitState.matchingMode,
                                                    doubleStubSpacing:
                                                        circuitState.doubleStubSpacing,
                                                    onUpdateLoad: circuitState.updateLoad,
                                                    onUpdateLineLength: circuitState.updateLastElementLength,
                                                    onDragStart: circuitState.pushUndoSnapshot,
                                                    chartKey: _chartKey,
                                                    sweepTrace: circuitState.sweepTrace,
                                                    isColorblindMode: circuitState.isColorblindMode,
                                                  ),
                                                ),
                                                const SizedBox(height: 10),
                                                // Schematic View
                                                SizedBox(
                                                  height: 140,
                                                  child: SchematicWidget(
                                                    elements:
                                                        circuitState.elements,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: 300,
                                          child: Padding(
                                            padding: const EdgeInsets.all(12),
                                            child: ResultsPanel(
                                              key: _resultsKey,
                                              state: circuitState,
                                            ),
                                          ),
                                        ),
                                      ],
                                    )
                                  : TabBarView(
                                      children: [
                                        // TAB 1: CHART
                                        Padding(
                                          padding: const EdgeInsets.all(12),
                                          child: Column(
                                            children: [
                                              Expanded(
                                                child: SmithChartWidget(
                                                  trajectory:
                                                      circuitState.trajectory,
                                                  elements:
                                                      circuitState.elements,
                                                  isAdmittanceView:
                                                      circuitState
                                                          .isAdmittanceView,
                                                  frequency:
                                                      circuitState.frequency,
                                                  isTowardsGenerator:
                                                      circuitState.isTowardsGenerator,
                                                  matchingMode:
                                                      circuitState.matchingMode,
                                                  doubleStubSpacing:
                                                      circuitState.doubleStubSpacing,
                                                  onUpdateLoad: circuitState.updateLoad,
                                                  onUpdateLineLength: circuitState.updateLastElementLength,
                                                  onDragStart: circuitState.pushUndoSnapshot,
                                                  chartKey: _chartKey,
                                                  sweepTrace: circuitState.sweepTrace,
                                                  isColorblindMode: circuitState.isColorblindMode,
                                                ),
                                              ),
                                              const SizedBox(height: 10),
                                              SizedBox(
                                                height: 100,
                                                child: SchematicWidget(
                                                  elements:
                                                      circuitState.elements,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        // TAB 2: COMPONENTS
                                        Padding(
                                          padding: const EdgeInsets.all(12),
                                          child: ComponentsPanel(
                                            state: circuitState,
                                          ),
                                        ),
                                        // TAB 3: RESULTS
                                        Padding(
                                          padding: const EdgeInsets.all(12),
                                          child: ResultsPanel(
                                            state: circuitState,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ],
                        ),
                      ),

                      // AI OVERLAY
                      if (_showAiPanel)
                        Positioned(
                          right: constraints.maxWidth > 600 ? 20 : 10,
                          top: 80,
                          bottom: 20,
                          width: constraints.maxWidth > 600
                              ? 350
                              : constraints.maxWidth - 20,
                          child: Material(
                            elevation: 8,
                            borderRadius: BorderRadius.circular(16),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: AiAssistantPanel(
                                state: circuitState,
                                onClose: () =>
                                    setState(() => _showAiPanel = false),
                              ),
                            ),
                          ),
                        ),
                      // ONBOARDING TOUR
                      if (_showOnboarding)
                        Positioned.fill(
                          child: OnboardingTour(
                            steps: [
                              OnboardingStep(
                                key: _chartKey,
                                title: "Smith Chart",
                                description: "Interact directly with the chart to add components, adjust lengths, and view impedances.",
                              ),
                              OnboardingStep(
                                key: _componentsKey,
                                title: "Components",
                                description: "Select RF components from this panel to add them to your circuit. You can combine series/shunt components and transmission lines.",
                              ),
                              OnboardingStep(
                                key: _resultsKey,
                                title: "Tuning & Results",
                                description: "Use the tuning knobs here to fine-tune values without dragging. You can also view SWR, mismatch loss, and bandwidth.",
                              ),
                              OnboardingStep(
                                key: _aiKey,
                                title: "AI Assistant",
                                description: "Stuck? Tap the AI Assistant for intelligent matching suggestions, homework help, and guidance.",
                              ),
                            ],
                            onComplete: () {
                              setState(() => _showOnboarding = false);
                            },
                          ),
                        ),
                    ],
                  );
                },
              ), // LayoutBuilder
            ), // SafeArea
          ), // Scaffold
        ), // DefaultTabController
      ), // Focus
    ), // Actions
  ); // Shortcuts
}, // ListenableBuilder builder
); // ListenableBuilder
  }
}
