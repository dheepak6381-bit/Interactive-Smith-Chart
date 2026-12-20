import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:smith_chart/config/app_environment.dart';

/// Four supported access modes (Guest, Student, Faculty, Institution Admin).
enum UserRole { guest, student, faculty, admin, none }

class AuthState extends ChangeNotifier {
  UserRole _role = UserRole.none;
  String? _uid;
  String? _userName;
  String? _institutionId;
  int _avatarId = 0;
  int _assessmentScore = 0;
  bool _isAssessmentComplete = false;
  bool _hasFailedAssessment = false;

  UserRole get role => _role;
  /// Trusted Firebase Authentication UID (never derived from displayName or email).
  String? get uid => _uid;
  String? get userName => _userName;
  String? get institutionId => _institutionId;
  int get avatarId => _avatarId;
  int get assessmentScore => _assessmentScore;
  bool get isAssessmentComplete => _isAssessmentComplete;
  bool get hasFailedAssessment => _hasFailedAssessment;
  bool get isAuthenticated => _role != UserRole.none;
  bool get isGuest => _role == UserRole.guest;
  bool get isFacultyOrAdmin => _role == UserRole.faculty || _role == UserRole.admin;

  AuthState() {
    _listenAuthChanges();
  }

  void _listenAuthChanges() {
    if (!AppEnvConfig.requiresFirebase || Firebase.apps.isEmpty) {
      return;
    }
    try {
      FirebaseAuth.instance.authStateChanges().listen((User? user) async {
        if (user == null) {
          _role = UserRole.none;
          _uid = null;
          _userName = null;
          _institutionId = null;
          notifyListeners();
          return;
        }

        _uid = user.uid;

        if (user.isAnonymous) {
          _role = UserRole.guest;
          _userName = 'Guest User';
          _isAssessmentComplete = true;
          _hasFailedAssessment = false;
          notifyListeners();
          return;
        }

        _userName = user.displayName ?? user.email?.split('@')[0] ?? 'User';

        // Security rule: FAIL CLOSED. Only grant faculty/admin roles when
        // verified from server-controlled custom claims or authorized Firestore record.
        try {
          final idToken = await user.getIdTokenResult();
          final claimRole = idToken.claims?['role'] as String?;
          final claimInst = idToken.claims?['institutionId'] as String?;

          final doc = await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get()
              .timeout(const Duration(seconds: 4));

          final data = doc.exists ? doc.data() : null;
          final roleStr = claimRole ?? (data?['role'] as String?);
          final nameStr = data?['name'] as String?;
          _institutionId = claimInst ?? (data?['institutionId'] as String?);

          if (nameStr != null && nameStr.trim().isNotEmpty) {
            _userName = nameStr;
          }
          final avatarInt = data?['avatarId'] as int?;
          if (avatarInt != null) {
            _avatarId = avatarInt;
          }

          if (roleStr == 'admin') {
            _role = UserRole.admin;
          } else if (roleStr == 'faculty') {
            _role = UserRole.faculty;
          } else {
            _role = UserRole.student;
          }
        } catch (e) {
          debugPrint('Role verification failed; defaulting to least privilege (student): $e');
          _role = UserRole.student;
        }
        notifyListeners();
      });
    } catch (e) {
      debugPrint('FirebaseAuth unavailable in this environment: $e');
    }
  }

  /// Faculty login MUST verify role securely on the server/database.
  /// If Firestore or claims check fails or the user is not authorized, access is DENIED.
  Future<void> loginFaculty(String email, String password) async {
    if (!AppEnvConfig.requiresFirebase || Firebase.apps.isEmpty) {
      throw Exception(
        'Connected Firebase backend is disabled in this Local/Spark build (Cloud Functions require Blaze). '
        'Use Guest Mode to access all RF simulation, matching, virtual lab, and export tools.',
      );
    }
    final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email,
      password: password,
    );

    final user = cred.user;
    if (user == null) {
      throw Exception('Authentication failed: no user returned.');
    }

    try {
      final token = await user.getIdTokenResult(true);
      final claimRole = token.claims?['role'] as String?;
      final claimInst = token.claims?['institutionId'] as String?;

      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get()
          .timeout(const Duration(seconds: 5));

      final dbRole = doc.exists ? (doc.data()?['role'] as String?) : null;
      final resolvedRole = claimRole ?? dbRole;

      if (resolvedRole != 'faculty' && resolvedRole != 'admin') {
        await FirebaseAuth.instance.signOut();
        _role = UserRole.none;
        notifyListeners();
        throw Exception(
          'Access denied: this account is not authorized as Faculty or Institution Administrator. '
          'Faculty roles must be provisioned by an administrator.',
        );
      }

      _role = resolvedRole == 'admin' ? UserRole.admin : UserRole.faculty;
      _uid = user.uid;
      _institutionId = claimInst ?? (doc.exists ? (doc.data()?['institutionId'] as String?) : null);
      _userName = (doc.exists ? (doc.data()?['name'] as String?) : null) ??
          user.displayName ??
          email.split('@')[0];
      _isAssessmentComplete = true;
      _hasFailedAssessment = false;
      notifyListeners();
    } catch (e) {
      // FAIL CLOSED: never allow faculty UI when verification fails.
      await FirebaseAuth.instance.signOut();
      _role = UserRole.none;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> loginStudent(
    String email,
    String password,
    String name, {
    bool isSignUp = false,
  }) async {
    if (!AppEnvConfig.requiresFirebase || Firebase.apps.isEmpty) {
      throw Exception(
        'Connected Firebase backend is disabled in this Local/Spark build (Cloud Functions require Blaze). '
        'Use Guest Mode to access all RF simulation, matching, virtual lab, and export tools.',
      );
    }
    UserCredential cred;
    if (isSignUp) {
      cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      unawaited(cred.user?.updateDisplayName(name).catchError((_) {}));
      // Client can only register with least-privilege role 'student'.
      unawaited(
        FirebaseFirestore.instance.collection('users').doc(cred.user!.uid).set({
          'role': 'student',
          'name': name,
          'createdAt': FieldValue.serverTimestamp(),
        }).catchError((e) => debugPrint('Firestore user save skipped: $e')),
      );
    } else {
      cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      try {
        final token = await cred.user!.getIdTokenResult(true);
        final claimInst = token.claims?['institutionId'] as String?;
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(cred.user!.uid)
            .get()
            .timeout(const Duration(seconds: 4));
        if (doc.exists) {
          final roleStr = doc.data()?['role'] as String?;
          if (roleStr == 'faculty' || roleStr == 'admin') {
            await FirebaseAuth.instance.signOut();
            throw Exception('This email belongs to a Faculty/Admin account. Please use Faculty Login.');
          }
        }
        _institutionId = claimInst ?? (doc.data()?['institutionId'] as String?);
      } catch (e) {
        if (e.toString().contains('Faculty/Admin')) rethrow;
        debugPrint('Student Firestore check warning: $e');
      }
    }

    _role = UserRole.student;
    _uid = cred.user?.uid;
    _userName = name.isNotEmpty ? name : (cred.user?.displayName ?? email.split('@')[0]);
    _isAssessmentComplete = true; // Do not block free learning behind mandatory assessment.
    _hasFailedAssessment = false;
    notifyListeners();
  }

  /// Instant local-only demo login when offline or running in `APP_ENV=local`.
  /// Strictly throws in `emulator` or `staging` builds to preserve test isolation.
  Future<void> loginLocalDemoStudent(String email, String name, {bool allowOfflineFallback = false}) async {
    if (!AppEnvConfig.isLocal && !allowOfflineFallback && Firebase.apps.isNotEmpty) {
      throw Exception('Local demo sign-in is disabled when online Firebase Auth is active.');
    }
    if (AppEnvConfig.isEmulator || AppEnvConfig.current == AppEnvironment.staging) {
      throw Exception('Local demo sign-in is disabled in emulator/staging test builds.');
    }
    final cleanEmail = email.trim().toLowerCase();
    _role = UserRole.student;
    _uid = 'local_stu_$cleanEmail';
    _institutionId = 'local_demo';
    _userName = name.trim().isNotEmpty ? name.trim() : cleanEmail.split('@').first;
    _isAssessmentComplete = true;
    _hasFailedAssessment = false;
    notifyListeners();
  }

  /// Instant local-only demo faculty login when offline or running in `APP_ENV=local`.
  /// Strictly throws in `emulator` or `staging` builds to preserve test isolation.
  Future<void> loginLocalDemoFaculty(String email, {String? name, bool allowOfflineFallback = false}) async {
    if (!AppEnvConfig.isLocal && !allowOfflineFallback && Firebase.apps.isNotEmpty) {
      throw Exception('Local demo sign-in is disabled when online Firebase Auth is active.');
    }
    if (AppEnvConfig.isEmulator || AppEnvConfig.current == AppEnvironment.staging) {
      throw Exception('Local demo sign-in is disabled in emulator/staging test builds.');
    }
    final cleanEmail = email.trim().toLowerCase();
    _role = UserRole.faculty;
    _uid = 'local_fac_$cleanEmail';
    _institutionId = 'local_demo';
    _userName = (name != null && name.trim().isNotEmpty)
        ? name.trim()
        : cleanEmail.split('@').first;
    _isAssessmentComplete = true;
    _hasFailedAssessment = false;
    notifyListeners();
  }

  /// Guest access for free learning and simulation (works offline even if anonymous auth fails).
  Future<void> loginGuest() async {
    if (AppEnvConfig.requiresFirebase && Firebase.apps.isNotEmpty) {
      try {
        await FirebaseAuth.instance.signInAnonymously();
      } catch (e) {
        debugPrint('Anonymous Firebase sign-in unavailable; continuing in local guest mode: $e');
      }
    }
    _role = UserRole.guest;
    _userName = 'Guest User';
    _isAssessmentComplete = true;
    _hasFailedAssessment = false;
    notifyListeners();
  }

  Future<void> logAssessmentActivity(
    String question,
    String selectedOption,
    String correctOption,
    bool isCorrect,
  ) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null && !user.isAnonymous) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('activity')
            .add({
              'question': question,
              'questionText': question,
              'selectedOption': selectedOption,
              'submittedAnswer': selectedOption,
              'correctOption': correctOption,
              'isCorrect': isCorrect,
              'timestamp': FieldValue.serverTimestamp(),
            })
            .timeout(const Duration(seconds: 3));
      }
    } catch (e) {
      debugPrint('Activity log skipped/failed: $e');
    }
  }

  void completeAssessment(int score, {bool passed = true}) {
    _assessmentScore = score;
    _isAssessmentComplete = true;
    _hasFailedAssessment = !passed;
    notifyListeners();
  }

  Future<void> updateProfile(String newName, int newAvatarId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null && !user.isAnonymous) {
      unawaited(
        FirebaseFirestore.instance.collection('users').doc(user.uid).update({
          'name': newName,
          'avatarId': newAvatarId,
        }).catchError((_) {}),
      );
      unawaited(user.updateDisplayName(newName).catchError((_) {}));
    }
    _userName = newName;
    _avatarId = newAvatarId;
    notifyListeners();
  }

  Future<void> changePassword(String newPassword) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null && !user.isAnonymous) {
      await user.updatePassword(newPassword);
    }
  }

  Future<void> sendPasswordResetRequest(String email) async {
    if (!AppEnvConfig.requiresFirebase || Firebase.apps.isEmpty) {
      throw Exception('Password reset requires connected Firebase Authentication.');
    }
    await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
  }

  Future<void> logout() async {
    _role = UserRole.none;
    _uid = null;
    _userName = null;
    _institutionId = null;
    _assessmentScore = 0;
    _hasFailedAssessment = false;
    notifyListeners();
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
  }
}
