import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:smith_chart/state/auth_state.dart';
import 'package:smith_chart/state/circuit_state.dart';
import 'package:smith_chart/ui/login_page.dart';
import 'package:smith_chart/ui/landing_page.dart';
import 'package:smith_chart/ui/faculty_dashboard.dart';
import 'package:smith_chart/ui/examples_page.dart';
import 'package:smith_chart/ui/history_page.dart';
import 'package:smith_chart/ui/assessment_page.dart';
import 'package:smith_chart/main.dart' show SmithChartHomeScreen; // For the actual lab
import 'package:smith_chart/ui/chat_page.dart';
import 'package:smith_chart/ui/schedule_page.dart';
import 'package:smith_chart/ui/malpractice_page.dart';
import 'package:smith_chart/ui/password_requests_page.dart';
import 'package:smith_chart/ui/profile_page.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>();

final GoRouter appRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: '/',
  redirect: (context, state) {
    final authState = Provider.of<AuthState>(context, listen: false);
    final bool loggedIn = authState.isAuthenticated;
    final bool isLoginRoute = state.matchedLocation == '/login' || state.matchedLocation == '/signup';

    if (!loggedIn) {
      return isLoginRoute ? null : '/login';
    }

    if (isLoginRoute) {
      return '/';
    }

    if (authState.role == UserRole.student && !authState.isAssessmentComplete) {
      return '/assessment';
    }

    if (state.matchedLocation == '/tutorials') {
      final circuitState = Provider.of<CircuitState>(context, listen: false);
      if (circuitState.isExamMode) {
        return '/lab'; // Redirect back to lab if trying to access tutorials during exam
      }
    }

    return null;
  },
  routes: [
    GoRoute(
      path: '/login',
      builder: (context, state) => const LoginPage(isLogin: true),
    ),
    GoRoute(
      path: '/signup',
      builder: (context, state) => const LoginPage(isLogin: false),
    ),
    GoRoute(
      path: '/assessment',
      builder: (context, state) => const AssessmentPage(),
    ),
    GoRoute(
      path: '/',
      builder: (context, state) {
        final authState = Provider.of<AuthState>(context, listen: false);
        if (authState.role == UserRole.faculty) {
          return FacultyDashboard(
            onEnterLab: () => context.push('/lab'),
          );
        }
        return LandingPage(
          onStartEngineering: () => context.push('/lab'),
          onStartExam: () => context.push('/assessment'),
          onStartTutorials: () => context.push('/tutorials'),
          onViewHistory: () => context.push('/history'),
        );
      },
    ),
    GoRoute(
      path: '/lab',
      builder: (context, state) {
        final circuitState = Provider.of<CircuitState>(context, listen: false);
        return SmithChartHomeScreen(
          circuitState: circuitState,
          onExit: () => context.go('/'),
        );
      },
    ),
    GoRoute(
      path: '/tutorials',
      builder: (context, state) {
        final circuitState = Provider.of<CircuitState>(context, listen: false);
        return ExamplesPage(
          state: circuitState,
          onBack: () => context.pop(),
          onApply: () => context.pushReplacement('/lab'),
        );
      },
    ),
    GoRoute(
      path: '/history',
      builder: (context, state) => HistoryPage(onBack: () => context.pop()),
    ),
    GoRoute(
      path: '/chat',
      builder: (context, state) => const ChatPage(),
    ),
    GoRoute(
      path: '/schedule',
      builder: (context, state) => const SchedulePage(),
    ),
    GoRoute(
      path: '/malpractice',
      builder: (context, state) => const MalpracticeLogsPage(),
    ),
    GoRoute(
      path: '/password-requests',
      builder: (context, state) => const PasswordRequestsPage(),
    ),
    GoRoute(
      path: '/profile',
      builder: (context, state) => const ProfilePage(),
    ),
  ],
);
