import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smith_chart/ai/ai_assistant_panel.dart';
import 'package:smith_chart/ai/circuit_context_snapshot.dart';
import 'package:smith_chart/ai/offline_rf_tutor.dart';
import 'package:smith_chart/ai/on_device_llm_service.dart';
import 'package:smith_chart/ai/rf_knowledge_loader.dart';
import 'package:smith_chart/data/local/local_database_service.dart';
import 'package:smith_chart/data/repositories/classroom_repository.dart';
import 'package:smith_chart/data/repositories/local_classroom_repository.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/theme/app_colors.dart';
import 'package:smith_chart/ui/landing_page.dart';
import 'package:smith_chart/utils/file_manager.dart';

class _MockWorkingLlmBackend implements LocalLlmBackend {
  final bool failOnGenerate;
  _MockWorkingLlmBackend({this.failOnGenerate = false});

  @override
  Future<LocalLlmDeviceStatus> inspectCapabilities() async =>
      const LocalLlmDeviceStatus(
        platformSupported: true,
        gpuVulkanSupported: true,
        hardwareName: 'Mock Adreno 740',
        freeRamMb: 4096,
        recommendedGpuLayers: 99,
        modelLoaded: true,
        loadedModelName: 'qwen2.5-0.5b-instruct-q4_k_m.gguf',
      );

  @override
  Future<bool> loadModelFromPath(String path) async => true;

  @override
  Future<void> unloadModel() async {}

  @override
  Future<String?> generateGroundedResponse({
    required String systemPrompt,
    required String userPrompt,
    int maxTokens = 260,
  }) async {
    if (failOnGenerate) return null;
    return 'On-device LLM explanation grounded in verified RF Engine values.';
  }
}

class _OfflineGuestAuth extends AuthState {
  @override
  UserRole get role => UserRole.guest;
  @override
  bool get isAuthenticated => true;
  @override
  bool get isGuest => true;
  @override
  String? get userName => 'Offline Student';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    RfKnowledgeRepository.clearCacheForTest();
    OnDeviceLlmService.instance.setTestBackend(null);
    await LocalDatabaseService.instance.resetForTest();
  });

  test('Bundled local RF knowledge base loads cleanly and searches topics', () async {
    final kb = await RfKnowledgeRepository.loadBundled();
    expect(kb.topics.length, greaterThanOrEqualTo(12));

    final hits = kb.search('Compare Pi and T matching');
    expect(hits, isNotEmpty);
    expect(hits.first.entry.id, 'l_pi_t_matching_networks');
  });

  test('OfflineRfTutor answers all benchmark student questions deterministically without internet', () async {
    final circuit = CircuitState()..updateLoad(100, 0); // VSWR = 2.0, RL = 9.54 dB, |Gamma| = 1/3
    final snapshot = CircuitContextSnapshot.fromState(circuit);
    final tutor = OfflineRfTutor();

    // 1. Smith chart & normalization
    final q1 = await tutor.ask(query: 'What is a Smith Chart?', snapshot: snapshot);
    expect(q1.markdown.toLowerCase(), contains('smith chart'));
    expect(q1.tierUsed, TutorExecutionTier.knowledgeRetrieval);

    final q2 = await tutor.ask(query: 'Why do we normalize impedance?', snapshot: snapshot);
    expect(q2.markdown, contains('Z₀'));

    // 2. Reflection coefficient & VSWR/RL deterministic calculations
    final q3 = await tutor.ask(query: 'Calculate reflection coefficient', snapshot: snapshot);
    expect(q3.markdown, contains('0.3333'));
    expect(q3.tierUsed, TutorExecutionTier.deterministicSolver);

    final q4 = await tutor.ask(query: 'Calculate VSWR and return loss', snapshot: snapshot);
    expect(q4.markdown, contains('2.0000'));
    expect(q4.markdown, contains('9.54'));

    // 3. Open & short circuits, single-stub, Pi vs T, WTG, S2P
    final q5 = await tutor.ask(query: 'Explain open and short circuits', snapshot: snapshot);
    expect(q5.markdown, contains('-1'));

    final q6 = await tutor.ask(query: 'Solve single-stub matching', snapshot: snapshot);
    expect(q6.requiresUserConfirmationForCircuitEdit, isTrue);
    expect(q6.suggestedElementsToAdd, isNotEmpty);
    // Read-only invariant: active circuit must NOT be mutated until user confirms
    expect(circuit.elements.length, 1);

    final q7 = await tutor.ask(query: 'Compare Pi and T matching', snapshot: snapshot);
    expect(q7.markdown, contains('Pi'));

    final q8 = await tutor.ask(query: 'Explain wavelength toward generator', snapshot: snapshot);
    expect(q8.markdown.toLowerCase(), contains('clockwise'));

    final q9 = await tutor.ask(query: 'Analyze my current circuit', snapshot: snapshot);
    expect(q9.markdown, contains('2.0000'));

    final q10 = await tutor.ask(query: 'Explain my S2P measurement', snapshot: snapshot);
    expect(q10.markdown, contains('S11'));

    final q11 = await tutor.ask(
      query: 'Generate viva questions for single stub',
      snapshot: snapshot,
      mode: TutorPedagogyMode.viva,
    );
    expect(q11.markdown, contains('Q:'));

    // 4. Tamil output verification
    final q12 = await tutor.ask(
      query: 'Explain Smith Chart in Tamil',
      snapshot: snapshot,
      language: TutorLanguage.tamil,
    );
    expect(q12.markdown, contains('ஸ்மித்'));

    // 5. Verify answer & common S11/RL mistake detection
    final q13 = await tutor.ask(query: 'Verify my answer VSWR = 2.0', snapshot: snapshot);
    expect(q13.markdown, contains('Verified Correct'));

    final q14 = await tutor.ask(query: 'Explain my mistake RL = -9.54 dB', snapshot: snapshot);
    expect(q14.markdown, contains('S11'));

    // 6. Experiment recommendation & unknown topic honesty
    final q15 = await tutor.ask(query: 'Suggest a suitable RF experiment', snapshot: snapshot);
    expect(q15.recommendedExperimentId, isNotNull);

    final offDomain = await tutor.ask(
      query: 'What is the weather on Mars next Tuesday?',
      snapshot: snapshot,
    );
    expect(offDomain.markdown.toLowerCase(), contains('outside my bundled offline'));
  });

  test('3-tier automatic fallback runs Mode A when GGUF loaded and degrades cleanly to Mode B on failure', () async {
    final circuit = CircuitState()..updateLoad(100, 50);
    final snapshot = CircuitContextSnapshot.fromState(circuit);
    final tutor = OfflineRfTutor();

    // Tier 1 active
    OnDeviceLlmService.instance.setTestBackend(_MockWorkingLlmBackend(failOnGenerate: false));
    final modeA = await tutor.ask(
      query: 'What is a Smith Chart?',
      snapshot: snapshot,
      tryLocalLlm: true,
    );
    expect(modeA.tierUsed, TutorExecutionTier.localLlm);

    // Tier 1 failure cleanly degrades to Tier 2
    OnDeviceLlmService.instance.setTestBackend(_MockWorkingLlmBackend(failOnGenerate: true));
    final modeB = await tutor.ask(
      query: 'What is a Smith Chart?',
      snapshot: snapshot,
      tryLocalLlm: true,
    );
    expect(modeB.tierUsed, TutorExecutionTier.knowledgeRetrieval);
  });

  test('Exam mode blocks AI solver and practice hints', () async {
    final circuit = CircuitState()
      ..updateLoad(100, 50)
      ..setExamMode(true);
    final snapshot = CircuitContextSnapshot.fromState(circuit);
    final tutor = OfflineRfTutor();

    final blocked = await tutor.ask(query: 'Solve single-stub matching', snapshot: snapshot);
    expect(blocked.markdown, contains('Security Alert'));
  });

  test('LocalDatabaseService persists projects and restores JSON backups offline', () async {
    final circuit = CircuitState()
      ..updateZo(50)
      ..updateLoad(75, -25);
    final saved = await circuit.saveCircuitLocally('Antenna Match Draft');
    expect(saved.syncStatus, LocalSyncStatus.savedLocally);

    final list = await circuit.listLocalSavedCircuits();
    expect(list.length, 1);
    expect(list.first.name, 'Antenna Match Draft');

    final backupJson = await LocalDatabaseService.instance.exportPersonalBackupJson();
    expect(jsonDecode(backupJson)['projects'], hasLength(1));

    await circuit.deleteLocalSavedCircuit(saved.id);
    expect(await circuit.listLocalSavedCircuits(), isEmpty);

    final restoredCount = await LocalDatabaseService.instance.importPersonalBackupJson(backupJson);
    expect(restoredCount, 1);
    final restoredList = await circuit.listLocalSavedCircuits();
    expect(restoredList.first.name, 'Antenna Match Draft');
  });

  test('FileManager native IO saves export bytes locally without browser globals', () async {
    FileManager.disableNativeShareForTest = true;
    final path = await FileManager.saveBytesNative(
      utf8.encode('! test s1p\n# GHz S RI R 50\n2.4 0.1 -0.2\n'),
      'offline_test_capture.s1p',
      mimeType: 'text/plain',
      openShareSheet: false,
    );
    expect(path, isNotNull);
    final outFile = File(path!);
    expect(await outFile.exists(), isTrue);
    expect(await outFile.readAsString(), contains('2.4 0.1 -0.2'));
    await outFile.delete();
  });

  testWidgets('LandingPage and AiAssistantPanel render without overflow at 320px phone width', (tester) async {
    final circuit = CircuitState()..updateLoad(80, 40);
    final auth = _OfflineGuestAuth();
    final repo = LocalClassroomRepository();

    for (final vp in const [Size(320, 640), Size(640, 320)]) {
      tester.view.physicalSize = vp;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final errors = <FlutterErrorDetails>[];
      final prev = FlutterError.onError;
      FlutterError.onError = errors.add;
      try {
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<CircuitState>.value(value: circuit),
              ChangeNotifierProvider<AuthState>.value(value: auth),
              ChangeNotifierProvider<ClassroomRepository>.value(value: repo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme(),
              home: LandingPage(
                onStartEngineering: () {},
                onStartExam: () {},
                onStartTutorials: () {},
                onViewHistory: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme(),
            home: Scaffold(
              body: AiAssistantPanel(
                state: circuit,
                onClose: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      } finally {
        FlutterError.onError = prev;
      }
      expect(errors, isEmpty, reason: 'Overflow/layout errors at $vp');
    }
  });

  test('AuthState local demo sign-in works cleanly in APP_ENV=local for student and faculty', () async {
    final auth = AuthState();
    await auth.loginLocalDemoStudent('9923005276@klu.ac.in', 'Dheepak');
    expect(auth.role, UserRole.student);
    expect(auth.uid, 'local_stu_9923005276@klu.ac.in');
    expect(auth.institutionId, 'local_demo');

    await auth.loginLocalDemoFaculty('v.muneeswaran@klu.ac.in');
    expect(auth.role, UserRole.faculty);
    expect(auth.uid, 'local_fac_v.muneeswaran@klu.ac.in');
    expect(auth.isFacultyOrAdmin, isTrue);
  });
}
