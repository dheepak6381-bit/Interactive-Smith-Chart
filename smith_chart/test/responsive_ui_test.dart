import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smith_chart/data/repositories/classroom_repository.dart';
import 'package:smith_chart/data/repositories/local_classroom_repository.dart';
import 'package:smith_chart/features/ai_tutor/bilingual_tutor_page.dart';
import 'package:smith_chart/features/classroom/classroom_presenter_page.dart';
import 'package:smith_chart/features/learning/formula_explorer_page.dart';
import 'package:smith_chart/features/learning/learning_center_page.dart';
import 'package:smith_chart/features/matching_studio/matching_studio_page.dart';
import 'package:smith_chart/features/student/student_dashboard_page.dart';
import 'package:smith_chart/features/vna/vna_analyzer_page.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/theme/app_colors.dart';
import 'package:smith_chart/ui/faculty_dashboard.dart';
import 'package:smith_chart/ui/landing_page.dart';

class _TestAuthState extends AuthState {
  final UserRole testRole;
  final String? testUid;
  final String? testName;

  _TestAuthState({
    required this.testRole,
    this.testUid,
    this.testName,
  });

  @override
  UserRole get role => testRole;

  @override
  String? get uid => testUid;

  @override
  String? get userName => testName;

  @override
  String? get institutionId => 'klu_demo';

  @override
  bool get isAuthenticated => testRole != UserRole.none;

  @override
  bool get isGuest => testRole == UserRole.guest;

  @override
  bool get isFacultyOrAdmin =>
      testRole == UserRole.faculty || testRole == UserRole.admin;
}

Future<void> _pumpAtViewport(
  WidgetTester tester,
  Size size,
  Widget child,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final errors = <FlutterErrorDetails>[];
  final prevOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    errors.add(details);
  };
  try {
    await tester.pumpWidget(child);
    await tester.pumpAndSettle();
  } finally {
    FlutterError.onError = prevOnError;
  }

  expect(
    errors,
    isEmpty,
    reason: 'Unexpected layout/overflow errors at $size: ${errors.map((e) => e.exceptionAsString()).join("; ")}',
  );
}

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  const viewports = <Size>[
    Size(360, 800), // Mobile
    Size(768, 1024), // Tablet
    Size(1440, 900), // Desktop
  ];

  testWidgets('LandingPage renders cleanly across mobile, tablet, desktop and updates live preview',
      (tester) async {
    final circuit = CircuitState()..updateLoad(100, 50);
    final auth = _TestAuthState(testRole: UserRole.guest, testName: 'Guest');
    final repo = LocalClassroomRepository();

    for (final vp in viewports) {
      await _pumpAtViewport(
        tester,
        vp,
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
              onSignIn: () {},
            ),
          ),
        ),
      );
      expect(find.textContaining('SMITH CHART.IO'), findsWidgets);
      expect(find.text('Open Engineering Studio'), findsOneWidget);
    }

    // Tap preset inside interactive preview and verify live update to 50 Ω match
    await tester.ensureVisible(find.text('50 Ω Match'));
    await tester.tap(find.text('50 Ω Match'));
    await tester.pumpAndSettle();
    expect(find.text('50.0 + j0.0 Ω'), findsOneWidget);
  });

  testWidgets('MatchingStudioPage solves Pi/T/Stub/L and steps playback cleanly across viewports',
      (tester) async {
    final circuit = CircuitState()..updateLoad(100, 50);
    for (final vp in viewports) {
      await _pumpAtViewport(
        tester,
        vp,
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: MatchingStudioPage(state: circuit),
        ),
      );
      expect(find.textContaining('Pi-Network'), findsWidgets);
      expect(find.textContaining('T-Network'), findsWidgets);
    }

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Step 1 /'), findsOneWidget);
  });

  testWidgets('VnaAnalyzerPage S1P/S2P tabs & sample two-port Z/Y/ABCD work without overflow',
      (tester) async {
    final circuit = CircuitState()..updateLoad(75, 25);
    for (final vp in viewports) {
      await _pumpAtViewport(
        tester,
        vp,
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: VnaAnalyzerPage(state: circuit),
        ),
      );
    }

    // Switch to S2P Two-Port tab and load synthetic benchmark
    await tester.tap(find.text('S2P Two-Port'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load Synthetic Benchmark'));
    await tester.pumpAndSettle();
    expect(find.text('Z-Parameters (Ω)'), findsOneWidget);
    expect(find.text('Y-Parameters (S)'), findsOneWidget);
    expect(find.text('ABCD Chain Matrix'), findsOneWidget);
  });

  testWidgets('LearningCenterPage renders 10 curriculum modules & interactive challenges across viewports',
      (tester) async {
    final circuit = CircuitState();
    for (final vp in viewports) {
      await _pumpAtViewport(
        tester,
        vp,
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: LearningCenterPage(state: circuit, onOpenStudio: () {}),
        ),
      );
    }

    await tester.ensureVisible(find.text('0.10 m'));
    await tester.tap(find.text('0.10 m'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Verify Answer'));
    await tester.tap(find.text('Verify Answer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Correct!'), findsOneWidget);

    await tester.tap(find.text('Interactive Challenges'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Plot the Load'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Check Match Tolerance'));
    await tester.tap(find.text('Check Match Tolerance'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Keep tuning!'), findsOneWidget);
  });

  testWidgets('FormulaExplorerPage, BilingualTutorPage, ClassroomPresenterPage render cleanly across viewports',
      (tester) async {
    final circuit = CircuitState()..updateLoad(75, 25);
    for (final vp in viewports) {
      await _pumpAtViewport(
        tester,
        vp,
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: const FormulaExplorerPage(),
        ),
      );
      await _pumpAtViewport(
        tester,
        vp,
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: BilingualTutorPage(state: circuit),
        ),
      );
      await _pumpAtViewport(
        tester,
        vp,
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: ClassroomPresenterPage(state: circuit),
        ),
      );
    }
  });

  testWidgets('FacultyDashboard and StudentDashboardPage render without mobile/tablet/desktop overflow',
      (tester) async {
    final circuit = CircuitState()..updateLoad(60, -80);
    final repo = LocalClassroomRepository();
    await repo.createCourse(
      institutionId: 'klu_demo',
      facultyUid: 'fac_1',
      isFacultyRole: true,
      name: 'Transmission Line Theory',
      code: 'EC301',
      department: 'ECE',
      semester: 'S5',
      academicYear: '2026-27',
    );

    final facultyAuth = _TestAuthState(
      testRole: UserRole.faculty,
      testUid: 'fac_1',
      testName: 'Dr. Faculty',
    );
    final studentAuth = _TestAuthState(
      testRole: UserRole.student,
      testUid: 'stu_1',
      testName: 'Student One',
    );

    for (final vp in viewports) {
      await _pumpAtViewport(
        tester,
        vp,
        MultiProvider(
          providers: [
            ChangeNotifierProvider<CircuitState>.value(value: circuit),
            ChangeNotifierProvider<AuthState>.value(value: facultyAuth),
            ChangeNotifierProvider<ClassroomRepository>.value(value: repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            home: FacultyDashboard(onEnterLab: () {}),
          ),
        ),
      );

      await _pumpAtViewport(
        tester,
        vp,
        MultiProvider(
          providers: [
            ChangeNotifierProvider<CircuitState>.value(value: circuit),
            ChangeNotifierProvider<AuthState>.value(value: studentAuth),
            ChangeNotifierProvider<ClassroomRepository>.value(value: repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            home: StudentDashboardPage(circuitState: circuit, onOpenStudio: () {}),
          ),
        ),
      );
    }
  });
}
