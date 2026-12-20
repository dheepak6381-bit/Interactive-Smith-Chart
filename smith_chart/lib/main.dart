import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:smith_chart/ai/nlp_engine.dart';
import 'firebase_options.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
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
import 'package:smith_chart/features/matching_studio/matching_studio_page.dart';
import 'package:smith_chart/features/vna/vna_analyzer_page.dart';
import 'package:smith_chart/features/tolerance/tolerance_analysis_page.dart';
import 'package:smith_chart/features/virtual_lab/virtual_lab_page.dart';
import 'package:smith_chart/features/classroom/classroom_presenter_page.dart';
import 'package:smith_chart/features/calculators/microstrip_calculator_page.dart';
import 'package:smith_chart/config/app_environment.dart';
import 'package:smith_chart/config/emulator_web_bootstrap.dart';
import 'package:smith_chart/theme/app_colors.dart';
import 'package:smith_chart/features/student/student_dashboard_page.dart';
import 'package:smith_chart/features/learning/formula_explorer_page.dart';
import 'package:smith_chart/features/learning/learning_center_page.dart';
import 'package:smith_chart/features/ai_tutor/bilingual_tutor_page.dart';
import 'package:smith_chart/ai/rf_knowledge_loader.dart';
import 'package:smith_chart/data/local/local_database_service.dart';
import 'package:smith_chart/data/repositories/classroom_repository.dart';
import 'package:smith_chart/data/repositories/local_classroom_repository.dart';
import 'package:smith_chart/data/repositories/firestore_classroom_repository.dart';
import 'package:complex/complex.dart';
import 'dart:ui' as dart_ui;
import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/rendering.dart';
import 'package:smith_chart/core/reporting/pdf_report_builder.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Warm SQLite and the offline RF knowledge base in the background so the
  // very first frame renders immediately without waiting for wasm/JSON init.
  unawaited(LocalDatabaseService.instance.ensureInitialized());
  unawaited(RfKnowledgeRepository.loadBundled().then((_) {}, onError: (_) {}));
  String? envInitError;

  if (AppEnvConfig.isEmulator) {
    try {
      await preconfigureWebAuthEmulator(
        AppEnvConfig.emulatorHost,
        AppEnvConfig.authEmulatorPort,
      );
      await Firebase.initializeApp(
        options: AppEnvConfig.emulatorOptions,
      );
      try {
        await FirebaseAuth.instance.useAuthEmulator(
          AppEnvConfig.emulatorHost,
          AppEnvConfig.authEmulatorPort,
        );
      } catch (e) {
        debugPrint('Auth emulator already preconfigured: $e');
      }
      FirebaseFirestore.instance.useFirestoreEmulator(
        AppEnvConfig.emulatorHost,
        AppEnvConfig.firestoreEmulatorPort,
      );
      FirebaseFunctions.instance.useFunctionsEmulator(
        AppEnvConfig.emulatorHost,
        AppEnvConfig.functionsEmulatorPort,
      );
      debugPrint('Connected to Firebase Auth/Firestore/Functions Emulators (${AppEnvConfig.emulatorProjectId}).');
    } catch (e) {
      // NEVER silently fall back to production when emulator mode is requested.
      envInitError = 'Firebase Emulator initialization failed: $e';
      debugPrint(envInitError);
    }
  } else if (AppEnvConfig.current == AppEnvironment.staging) {
    final stagingOpts = AppEnvConfig.stagingOptions;
    if (stagingOpts == null) {
      // Fail closed: never silently connect staging builds to production Firebase options.
      envInitError =
          'Staging FirebaseOptions are missing or point to production (${AppEnvConfig.productionProjectId}). '
          'Pass isolated --dart-define=STAGING_PROJECT_ID=... / STAGING_API_KEY=... / STAGING_APP_ID=... / '
          'STAGING_MESSAGING_SENDER_ID=... before building for staging.';
      debugPrint(envInitError);
    } else {
      try {
        await Firebase.initializeApp(options: stagingOpts);
        debugPrint('Initialized isolated Firebase Staging project (${stagingOpts.projectId}).');
      } catch (e) {
        envInitError = 'Staging Firebase initialization failed: $e';
        debugPrint(envInitError);
      }
    }
  } else if (AppEnvConfig.requiresFirebase) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      ).timeout(const Duration(seconds: 4));
    } catch (e) {
      envInitError = 'Firebase offline/unavailable: $e';
      debugPrint(envInitError);
    }
  } else {
    debugPrint('Running in LOCAL DEMO mode (no remote Firebase connection).');
  }

  if (envInitError != null && (AppEnvConfig.isEmulator || AppEnvConfig.current == AppEnvironment.staging)) {
    runApp(MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              '$envInitError\n\nStart local emulators with:\n'
              'firebase.cmd emulators:start --project demo-smith-chart',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    ));
    return;
  }

  final ClassroomRepository classroomRepo =
      (AppEnvConfig.isLocal || (AppEnvConfig.isProduction && Firebase.apps.isEmpty))
          ? (LocalClassroomRepository()..load())
          : (FirestoreClassroomRepository(
              environment: AppEnvConfig.isEmulator
                  ? BackendEnvironment.emulator
                  : (AppEnvConfig.isProduction ? BackendEnvironment.production : BackendEnvironment.staging),
            )..load());

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => CircuitState()),
        ChangeNotifierProvider(create: (_) => AuthState()),
        ChangeNotifierProvider<ClassroomRepository>.value(value: classroomRepo),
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
      title: 'SMITH CHART.IO 3.0',
      theme: AppTheme.lightTheme(),
      darkTheme: AppTheme.darkTheme(),
      themeMode: circuitState.themeMode,
      home: Consumer<AuthState>(
        builder: (context, auth, _) {
          Widget openStudio() => SmithChartHomeScreen(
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
              );

          if (auth.role == UserRole.faculty || auth.role == UserRole.admin) {
            return FacultyDashboard(
              onEnterLab: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => openStudio()),
                );
              },
            );
          }

          return LandingPage(
            onStartEngineering: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => openStudio()),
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
                        MaterialPageRoute(builder: (_) => openStudio()),
                      );
                    },
                  ),
                ),
              );
            },
            onViewHistory: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => HistoryPage(
                    onBack: () => Navigator.of(context).pop(),
                  ),
                ),
              );
            },
            onStartMatchingStudio: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => MatchingStudioPage(state: circuitState),
                ),
              );
            },
            onStartVirtualLab: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => VirtualLabPage(
                    state: circuitState,
                    onOpenStudio: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => openStudio()),
                    ),
                  ),
                ),
              );
            },
            onStartVnaAnalyzer: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => VnaAnalyzerPage(state: circuitState),
                ),
              );
            },
            onStartLearningCenter: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => LearningCenterPage(
                    state: circuitState,
                    onOpenStudio: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => openStudio()),
                    ),
                  ),
                ),
              );
            },
            onStartFormulaExplorer: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const FormulaExplorerPage()),
              );
            },
            onStartTutor: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => BilingualTutorPage(state: circuitState),
                ),
              );
            },
            onStartMicrostrip: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const MicrostripCalculatorPage(),
                ),
              );
            },
            onStartTolerance: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ToleranceAnalysisPage(state: circuitState),
                ),
              );
            },
            onStartPresenter: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ClassroomPresenterPage(state: circuitState),
                ),
              );
            },
            onOpenStudentWorkspace: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => _AuthWorkspaceGate(
                    openStudentWorkspace: true,
                    circuitState: circuitState,
                    studioBuilder: openStudio,
                  ),
                ),
              );
            },
            onOpenFacultyWorkspace: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => _AuthWorkspaceGate(
                    openFacultyWorkspace: true,
                    circuitState: circuitState,
                    studioBuilder: openStudio,
                  ),
                ),
              );
            },
            onSignIn: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => _AuthWorkspaceGate(
                    circuitState: circuitState,
                    studioBuilder: openStudio,
                  ),
                ),
              );
            },
          );
        },
      ),
      debugShowCheckedModeBanner: false,
    );
  }
}

class _AuthWorkspaceGate extends StatelessWidget {
  final bool openStudentWorkspace;
  final bool openFacultyWorkspace;
  final CircuitState circuitState;
  final Widget Function() studioBuilder;

  const _AuthWorkspaceGate({
    required this.circuitState,
    required this.studioBuilder,
    this.openStudentWorkspace = false,
    this.openFacultyWorkspace = false,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthState>(
      builder: (context, auth, _) {
        if (openFacultyWorkspace &&
            (auth.role == UserRole.faculty || auth.role == UserRole.admin)) {
          return FacultyDashboard(
            onEnterLab: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => studioBuilder()),
            ),
          );
        }
        if (openStudentWorkspace &&
            auth.isAuthenticated &&
            !auth.isGuest &&
            auth.role == UserRole.student) {
          return StudentDashboardPage(
            circuitState: circuitState,
            onOpenStudio: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => studioBuilder()),
            ),
          );
        }
        if (!openStudentWorkspace &&
            !openFacultyWorkspace &&
            auth.isAuthenticated) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          });
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(
              openFacultyWorkspace
                  ? 'Faculty Sign In Required'
                  : (openStudentWorkspace
                      ? 'Student Workspace Sign In'
                      : 'Sign In to SMITH CHART.IO 3.0'),
            ),
          ),
          body: const LoginPage(),
        );
      },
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
  bool _showLeftPanel = true;
  bool _showRightPanel = true;
  bool _showBottomPanel = true;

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
    // Removed automatic browser-focus malpractice accusations to protect student privacy
    // and prevent unreliable focus-change penalties. Only informational reminder shown.
    if (!_hasWarnedMalpractice) {
      _hasWarnedMalpractice = true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Note: Please stay on this tab during a timed assessment.",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            duration: Duration(seconds: 4),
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
      AuthState? auth;
      try {
        auth = Provider.of<AuthState>(context, listen: false);
      } catch (_) {}

      final boundary = _chartKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: dart_ui.ImageByteFormat.png);
      final pngBytes = byteData!.buffer.asUint8List();

      final pdfBytes = await RfReportPdfBuilder.buildCircuitReport(
        state: widget.circuitState,
        chartPngBytes: pngBytes,
        studentName: auth != null && auth.isAuthenticated && auth.role == UserRole.student ? auth.userName : null,
        facultyName: auth != null && auth.isFacultyOrAdmin ? auth.userName : null,
        courseLabel: auth?.institutionId,
      );
      FileManager.downloadBytes(pdfBytes, 'smith_chart_report.pdf', mimeType: 'application/pdf');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Exported PDF Report successfully!")));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed to export PDF: $e")));
    }
  }

  void _showSaveDialog(BuildContext context, CircuitState state) {
    final controller = TextEditingController();
    final canSyncCloud = AppEnvConfig.requiresFirebase &&
        Firebase.apps.isNotEmpty &&
        FirebaseAuth.instance.currentUser != null;
    bool alsoUploadCloud = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Save Circuit Project'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: controller,
                decoration: const InputDecoration(hintText: 'Project / Circuit Name'),
              ),
              const SizedBox(height: 10),
              Text(
                'Stored locally in offline database (${LocalSyncStatus.savedLocally.label}).',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              if (canSyncCloud)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: alsoUploadCloud,
                  onChanged: (v) => setModalState(() => alsoUploadCloud = v ?? false),
                  title: const Text('Also upload copy to Firebase Cloud', style: TextStyle(fontSize: 13)),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final name = controller.text.trim();
                if (name.isEmpty) return;
                try {
                  await state.saveCircuitLocally(name);
                  String statusMsg = "Saved '$name' locally.";
                  if (alsoUploadCloud && canSyncCloud) {
                    await state.saveCircuitToCloud(name);
                    statusMsg = "Saved '$name' locally & uploaded to cloud.";
                  }
                  if (context.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(statusMsg)));
                  }
                } catch (e) {
                  if (context.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Save Failed: $e'),
                        backgroundColor: Colors.redAccent,
                        duration: const Duration(seconds: 4),
                      ),
                    );
                  }
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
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
    final connectedUser = (AppEnvConfig.requiresFirebase && Firebase.apps.isNotEmpty)
        ? FirebaseAuth.instance.currentUser
        : null;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('My Saved Projects'),
          content: SizedBox(
            width: 360,
            height: 400,
            child: DefaultTabController(
              length: connectedUser != null ? 2 : 1,
              child: Column(
                children: [
                  TabBar(
                    tabs: [
                      const Tab(text: 'Local Offline DB'),
                      if (connectedUser != null) const Tab(text: 'Cloud Workspace'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: TabBarView(
                      children: [
                        FutureBuilder<List<LocalSavedProject>>(
                          future: state.listLocalSavedCircuits(),
                          builder: (c, snap) {
                            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                            final items = snap.data!;
                            if (items.isEmpty) {
                              return const Center(
                                child: Text(
                                  'No local projects saved yet.\nUse Save Circuit or Export Backup.',
                                  textAlign: TextAlign.center,
                                ),
                              );
                            }
                            return ListView.builder(
                              itemCount: items.length,
                              itemBuilder: (_, i) {
                                final proj = items[i];
                                return ListTile(
                                  leading: const Icon(Icons.storage_outlined),
                                  title: Text(proj.name),
                                  subtitle: Text('${proj.syncStatus.label} • RF v${proj.solverVersion}'),
                                  onTap: () {
                                    state.loadLocalSavedProject(proj);
                                    Navigator.pop(ctx);
                                  },
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                                    onPressed: () async {
                                      await state.deleteLocalSavedCircuit(proj.id);
                                      setModalState(() {});
                                    },
                                  ),
                                );
                              },
                            );
                          },
                        ),
                        if (connectedUser != null)
                          StreamBuilder<QuerySnapshot>(
                            stream: FirebaseFirestore.instance
                                .collection('users')
                                .doc(connectedUser.uid)
                                .collection('designs')
                                .orderBy('createdAt', descending: true)
                                .snapshots(),
                            builder: (ctx, snapshot) {
                              if (snapshot.hasError) return Text('Error: ${snapshot.error}');
                              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                              final docs = snapshot.data!.docs;
                              if (docs.isEmpty) return const Center(child: Text('No cloud circuits.'));
                              return ListView.builder(
                                itemCount: docs.length,
                                itemBuilder: (ctx, i) {
                                  final data = docs[i].data() as Map<String, dynamic>;
                                  return ListTile(
                                    leading: const Icon(Icons.cloud_done),
                                    title: Text((data['name'] as String?) ?? 'Unnamed'),
                                    onTap: () {
                                      state.loadCircuitFromCloud(data);
                                      Navigator.pop(ctx);
                                    },
                                    trailing: IconButton(
                                      icon: const Icon(Icons.delete, color: Colors.redAccent),
                                      onPressed: () => docs[i].reference.delete(),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final backup = await LocalDatabaseService.instance.exportPersonalBackupJson();
                FileManager.downloadJson(backup, 'smith_chart_local_backup.json');
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Exported full local SQLite backup JSON.')),
                  );
                }
              },
              child: const Text('Export Backup'),
            ),
            TextButton(
              onPressed: () {
                FileManager.uploadJson((raw) async {
                  final count = await LocalDatabaseService.instance.importPersonalBackupJson(raw);
                  setModalState(() {});
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Restored $count local item(s) from backup.')),
                    );
                  }
                });
              },
              child: const Text('Restore'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final circuitState = widget.circuitState;
    return ListenableBuilder(
      listenable: circuitState,
      builder: (context, child) {
        bool isMobile = MediaQuery.of(context).size.width <= 960;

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
                  bool showTabs = constraints.maxWidth <= 960;
                  return Stack(
                    children: [
                      // MAIN CONTENT
                      Container(
                        color: AppTheme.background(context),
                        child: Column(
                          children: [
                            // AppBar
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: constraints.maxWidth < 600 ? 12 : 20,
                                vertical: 10,
                              ),
                              color: AppTheme.navyDeep,
                              child: Row(
                                children: [
                                  IconButton(
                                    icon: const Icon(
                                      Icons.home_outlined,
                                      color: Colors.white,
                                    ),
                                    onPressed: widget.onExit,
                                    tooltip: 'Exit to Home',
                                  ),
                                  if (constraints.maxWidth >= 420) ...[
                                    const Icon(
                                      Icons.radar,
                                      color: AppTheme.tealPrimaryDark,
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Expanded(
                                    child: Text(
                                      constraints.maxWidth < 420 ? 'SMITH CHART.IO' : 'SMITH CHART.IO 3.0',
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: constraints.maxWidth < 600 ? 14 : 18,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: constraints.maxWidth < 600 ? 0.4 : 1.2,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  if (AppEnvConfig.showBanner && constraints.maxWidth >= 520)
                                    Container(
                                      margin: const EdgeInsets.only(left: 8),
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppEnvConfig.isEmulator ? AppTheme.amberWarningDark : AppTheme.tealPrimaryDark,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        AppEnvConfig.badgeLabel,
                                        style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.black),
                                      ),
                                    ),
                                  if (widget.isExamMode && widget.timeLimit != null)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                                      child: Text(
                                        "Time: ${_secondsRemaining ~/ 60}:${(_secondsRemaining % 60).toString().padLeft(2, '0')}",
                                        style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 14),
                                      ),
                                    ),
                                  if (!widget.isExamMode) ...[
                                    if (constraints.maxWidth >= 1220) ...[
                                      IconButton(
                                        icon: const Icon(Icons.auto_fix_high, color: Colors.amberAccent),
                                        onPressed: () => Navigator.of(context).push(
                                          MaterialPageRoute(builder: (_) => MatchingStudioPage(state: circuitState)),
                                        ),
                                        tooltip: 'Matching Network Studio',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.show_chart, color: Colors.lightBlueAccent),
                                        onPressed: () => Navigator.of(context).push(
                                          MaterialPageRoute(builder: (_) => VnaAnalyzerPage(state: circuitState)),
                                        ),
                                        tooltip: 'VNA / S1P & S2P Analyzer',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.tune, color: Colors.tealAccent),
                                        onPressed: () => Navigator.of(context).push(
                                          MaterialPageRoute(builder: (_) => ToleranceAnalysisPage(state: circuitState)),
                                        ),
                                        tooltip: 'Tolerance Analysis (Monte Carlo)',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.science, color: Colors.lightGreenAccent),
                                        onPressed: () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => VirtualLabPage(
                                              state: circuitState,
                                              onOpenStudio: () => Navigator.of(context).pop(),
                                            ),
                                          ),
                                        ),
                                        tooltip: 'Virtual RF Lab (15 Experiments)',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.functions, color: Colors.white70),
                                        onPressed: () => Navigator.of(context).push(
                                          MaterialPageRoute(builder: (_) => const FormulaExplorerPage()),
                                        ),
                                        tooltip: 'RF Formula Explorer',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.translate, color: Colors.greenAccent),
                                        onPressed: () => Navigator.of(context).push(
                                          MaterialPageRoute(builder: (_) => BilingualTutorPage(state: circuitState)),
                                        ),
                                        tooltip: 'Bilingual Tutor (EN / தமிழ் / Tanglish)',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.school, color: Colors.cyanAccent),
                                        onPressed: () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => StudentDashboardPage(
                                              circuitState: circuitState,
                                              onOpenStudio: () => Navigator.of(context).pop(),
                                            ),
                                          ),
                                        ),
                                        tooltip: 'Student Portal & Classrooms',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.present_to_all, color: Colors.white),
                                        onPressed: () => Navigator.of(context).push(
                                          MaterialPageRoute(builder: (_) => ClassroomPresenterPage(state: circuitState)),
                                        ),
                                        tooltip: 'Classroom Presentation Mode',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.straighten, color: Colors.limeAccent),
                                        onPressed: () => Navigator.of(context).push(
                                          MaterialPageRoute(builder: (_) => const MicrostripCalculatorPage()),
                                        ),
                                        tooltip: 'Microstrip Calculator',
                                      ),
                                    ] else
                                      PopupMenuButton<String>(
                                        icon: const Icon(Icons.apps, color: AppTheme.tealPrimaryDark),
                                        tooltip: 'RF Tools & Workspaces',
                                        onSelected: (tool) {
                                          if (tool == 'matching') {
                                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => MatchingStudioPage(state: circuitState)));
                                          } else if (tool == 'vna') {
                                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => VnaAnalyzerPage(state: circuitState)));
                                          } else if (tool == 'tolerance') {
                                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => ToleranceAnalysisPage(state: circuitState)));
                                          } else if (tool == 'lab') {
                                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => VirtualLabPage(state: circuitState, onOpenStudio: () => Navigator.of(context).pop())));
                                          } else if (tool == 'learning') {
                                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => LearningCenterPage(state: circuitState, onOpenStudio: () => Navigator.of(context).pop())));
                                          } else if (tool == 'formulas') {
                                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FormulaExplorerPage()));
                                          } else if (tool == 'tutor') {
                                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => BilingualTutorPage(state: circuitState)));
                                          } else if (tool == 'student') {
                                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentDashboardPage(circuitState: circuitState, onOpenStudio: () => Navigator.of(context).pop())));
                                          } else if (tool == 'presenter') {
                                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => ClassroomPresenterPage(state: circuitState)));
                                          } else if (tool == 'microstrip') {
                                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MicrostripCalculatorPage()));
                                          }
                                        },
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(value: 'matching', child: ListTile(leading: Icon(Icons.auto_fix_high), title: Text('Matching Studio'))),
                                          PopupMenuItem(value: 'vna', child: ListTile(leading: Icon(Icons.show_chart), title: Text('VNA / S1P & S2P Analyzer'))),
                                          PopupMenuItem(value: 'lab', child: ListTile(leading: Icon(Icons.science), title: Text('Virtual RF Lab (15)'))),
                                          PopupMenuItem(value: 'learning', child: ListTile(leading: Icon(Icons.school_outlined), title: Text('Learning Center'))),
                                          PopupMenuItem(value: 'tolerance', child: ListTile(leading: Icon(Icons.tune), title: Text('Tolerance Analysis'))),
                                          PopupMenuItem(value: 'formulas', child: ListTile(leading: Icon(Icons.functions), title: Text('RF Formula Explorer'))),
                                          PopupMenuItem(value: 'tutor', child: ListTile(leading: Icon(Icons.translate), title: Text('Bilingual Tutor'))),
                                          PopupMenuItem(value: 'microstrip', child: ListTile(leading: Icon(Icons.straighten), title: Text('Microstrip Calculator'))),
                                          PopupMenuItem(value: 'presenter', child: ListTile(leading: Icon(Icons.present_to_all), title: Text('Projector Mode'))),
                                          PopupMenuItem(value: 'student', child: ListTile(leading: Icon(Icons.school), title: Text('Student Portal'))),
                                        ],
                                      ),
                                    if (constraints.maxWidth >= 1400) ...[
                                      IconButton(
                                        icon: const Icon(Icons.cloud_upload, color: Color(0xFF10B981)),
                                        onPressed: () => _showSaveDialog(context, circuitState),
                                        tooltip: 'Save Circuit to Cloud',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.cloud_download, color: Color(0xFF38BDF8)),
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
                                    ] else
                                      PopupMenuButton<String>(
                                        icon: const Icon(Icons.more_vert, color: Colors.white),
                                        tooltip: 'File, Export & Solve Actions',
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
                                          } else if (value == 'import_json') {
                                            FileManager.uploadJson((jsonString) {
                                              circuitState.importCircuitFromJson(jsonString);
                                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Imported JSON successfully!")));
                                            });
                                          }
                                        },
                                        itemBuilder: (BuildContext context) => const <PopupMenuEntry<String>>[
                                          PopupMenuItem<String>(value: 'save', child: ListTile(leading: Icon(Icons.cloud_upload), title: Text('Save Circuit'))),
                                          PopupMenuItem<String>(value: 'load', child: ListTile(leading: Icon(Icons.cloud_download), title: Text('Load Circuit'))),
                                          PopupMenuItem<String>(value: 'export_json', child: ListTile(leading: Icon(Icons.download), title: Text('Export JSON'))),
                                          PopupMenuItem<String>(value: 'export_png', child: ListTile(leading: Icon(Icons.image), title: Text('Export PNG'))),
                                          PopupMenuItem<String>(value: 'export_pdf', child: ListTile(leading: Icon(Icons.picture_as_pdf), title: Text('Export PDF'))),
                                          PopupMenuItem<String>(value: 'import_s1p', child: ListTile(leading: Icon(Icons.file_open), title: Text('Import .s1p'))),
                                          PopupMenuItem<String>(value: 'import_json', child: ListTile(leading: Icon(Icons.upload), title: Text('Import JSON'))),
                                          PopupMenuItem<String>(value: 'reverse_solve', child: ListTile(leading: Icon(Icons.calculate), title: Text('Reverse Solve'))),
                                        ],
                                      ),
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
                                  if (constraints.maxWidth >= 480)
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
                                            ? AppTheme.tealPrimaryDark
                                            : Colors.white,
                                      ),
                                      onPressed: () {
                                        setState(
                                          () => _showAiPanel = !_showAiPanel,
                                        );
                                      },
                                      tooltip: 'Analytical RF Assistant',
                                    ),
                                  // Sign Out
                                  IconButton(
                                    icon: const Icon(
                                      Icons.logout,
                                      color: Colors.redAccent,
                                    ),
                                    onPressed: () {
                                      Provider.of<AuthState>(
                                        context,
                                        listen: false,
                                      ).logout();
                                      widget.onExit();
                                    },
                                    tooltip: 'Sign Out & Return Home',
                                  ),
                                ],
                              ),
                            ),
                            // Brand Bar
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              color: AppTheme.navySurface,
                              child: const Center(
                                child: Text(
                                  "AKATSUKI | RF EXCELLENCE  •  LEARN. SIMULATE. DESIGN. VALIDATE. TEACH.",
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 1.4,
                                    color: AppTheme.tealPrimaryDark,
                                  ),
                                ),
                              ),
                            ),
                            if (showTabs)
                              Container(
                                color: AppTheme.navyDeep,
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
                                  indicatorColor: AppTheme.tealPrimaryDark,
                                  labelColor: AppTheme.tealPrimaryDark,
                                  unselectedLabelColor: Colors.white60,
                                ),
                              ),
                            Expanded(
                              child: !showTabs
                                  ? Row(
                                      children: [
                                        if (_showLeftPanel)
                                          SizedBox(
                                            width: constraints.maxWidth < 1180 ? 250 : 280,
                                            child: Padding(
                                              padding: const EdgeInsets.all(10),
                                              child: ComponentsPanel(
                                                key: _componentsKey,
                                                state: circuitState,
                                              ),
                                            ),
                                          ),
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                                            child: Column(
                                              children: [
                                                Row(
                                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                  children: [
                                                    IconButton(
                                                      visualDensity: VisualDensity.compact,
                                                      tooltip: _showLeftPanel ? 'Collapse Components Panel' : 'Expand Components Panel',
                                                      icon: Icon(_showLeftPanel ? Icons.chevron_left : Icons.chevron_right),
                                                      onPressed: () => setState(() => _showLeftPanel = !_showLeftPanel),
                                                    ),
                                                    TextButton.icon(
                                                      onPressed: () => setState(() => _showBottomPanel = !_showBottomPanel),
                                                      icon: Icon(_showBottomPanel ? Icons.expand_more : Icons.expand_less, size: 18),
                                                      label: Text(_showBottomPanel ? 'Hide Schematic' : 'Show Schematic', style: const TextStyle(fontSize: 12)),
                                                    ),
                                                    IconButton(
                                                      visualDensity: VisualDensity.compact,
                                                      tooltip: _showRightPanel ? 'Collapse Results Panel' : 'Expand Results Panel',
                                                      icon: Icon(_showRightPanel ? Icons.chevron_right : Icons.chevron_left),
                                                      onPressed: () => setState(() => _showRightPanel = !_showRightPanel),
                                                    ),
                                                  ],
                                                ),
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
                                                if (_showBottomPanel) ...[
                                                  const SizedBox(height: 8),
                                                  SizedBox(
                                                    height: 132,
                                                    child: SchematicWidget(
                                                      elements:
                                                          circuitState.elements,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (_showRightPanel)
                                          SizedBox(
                                            width: constraints.maxWidth < 1180 ? 270 : 300,
                                            child: Padding(
                                              padding: const EdgeInsets.all(10),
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
