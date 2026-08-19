import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

enum UserRole { student, faculty, none }

class AuthState extends ChangeNotifier {
  UserRole _role = UserRole.none;
  String? _userName;
  int _avatarId = 0;
  int _assessmentScore = 0;
  bool _isAssessmentComplete = false;
  bool _hasFailedAssessment = false;

  UserRole get role => _role;
  String? get userName => _userName;
  int get avatarId => _avatarId;
  int get assessmentScore => _assessmentScore;
  bool get isAssessmentComplete => _isAssessmentComplete;
  bool get hasFailedAssessment => _hasFailedAssessment;
  bool get isAuthenticated => _role != UserRole.none;

  AuthState() {
    FirebaseAuth.instance.authStateChanges().listen((User? user) async {
      if (user == null) {
        _role = UserRole.none;
        _userName = null;
      } else {
        _userName = user.displayName ?? user.email?.split('@')[0] ?? 'User';
        
        // Fetch role from Firestore safely
        try {
          final doc = await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get()
              .timeout(const Duration(seconds: 3));
          if (doc.exists) {
            final roleStr = doc.data()?['role'] as String?;
            final nameStr = doc.data()?['name'] as String?;
            
            if (nameStr != null && nameStr.trim().isNotEmpty) {
              _userName = nameStr;
            }
            final avatarInt = doc.data()?['avatarId'] as int?;
            if (avatarInt != null) {
              _avatarId = avatarInt;
            }
            
            if (roleStr == 'faculty') {
              _role = UserRole.faculty;
            } else {
              _role = UserRole.student;
            }
          } else {
            // Default to student if not found in db
            _role = UserRole.student;
            unawaited(
              FirebaseFirestore.instance
                  .collection('users')
                  .doc(user.uid)
                  .set({
                    'role': 'student',
                    'name': _userName,
                    'createdAt': FieldValue.serverTimestamp(),
                  })
                  .catchError((_) {}),
            );
          }
        } catch (e) {
          _role = UserRole.student; // Fallback to student safely
        }
      }
      notifyListeners();
    });
  }

  Future<void> loginFaculty(String email, String password) async {
    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      
      if (cred.user != null) {
        try {
          final doc = await FirebaseFirestore.instance
              .collection('users')
              .doc(cred.user!.uid)
              .get()
              .timeout(const Duration(seconds: 3));
          if (doc.exists && doc.data()?['role'] == 'student') {
            await FirebaseAuth.instance.signOut();
            throw Exception("This email belongs to a Student. Please use the Student Login.");
          }
          
          if (!doc.exists) {
            unawaited(
              FirebaseFirestore.instance.collection('users').doc(cred.user!.uid).set({
                'role': 'faculty',
                'name': cred.user!.displayName ?? email.split('@')[0],
              }).catchError((_) {}),
            );
          }
        } catch (e) {
          if (e.toString().contains("Student")) rethrow;
          debugPrint("Faculty firestore check skipped: $e");
        }
        _role = UserRole.faculty;
        _userName = cred.user!.displayName ?? email.split('@')[0];
      }
      _isAssessmentComplete = false;
      _hasFailedAssessment = false;
      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> loginStudent(String email, String password, String name, {bool isSignUp = false}) async {
    try {
      UserCredential cred;
      if (isSignUp) {
        cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(email: email, password: password);
        unawaited(cred.user?.updateDisplayName(name).catchError((_) {}));
        unawaited(
          FirebaseFirestore.instance.collection('users').doc(cred.user!.uid).set({
            'role': 'student',
            'name': name,
          }).catchError((e) => debugPrint("Firestore user save skipped: $e")),
        );
      } else {
        cred = await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: password);
        try {
          final doc = await FirebaseFirestore.instance
              .collection('users')
              .doc(cred.user!.uid)
              .get()
              .timeout(const Duration(seconds: 3));
          if (doc.exists && doc.data()?['role'] == 'faculty') {
            await FirebaseAuth.instance.signOut();
            throw Exception("This email belongs to a Faculty member. Please use the Faculty Login.");
          }
          
          if (!doc.exists) {
            unawaited(
              FirebaseFirestore.instance.collection('users').doc(cred.user!.uid).set({
                'role': 'student',
                'name': name.isNotEmpty ? name : (cred.user?.displayName ?? email.split('@')[0]),
              }).catchError((_) {}),
            );
          }
        } catch (e) {
          if (e.toString().contains("Faculty member")) rethrow;
          debugPrint("Student firestore check skipped: $e");
        }
      }
      
      _role = UserRole.student;
      _userName = name.isNotEmpty ? name : (cred.user?.displayName ?? email.split('@')[0]);
      _isAssessmentComplete = false;
      _hasFailedAssessment = false;
      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> loginGuest() async {
    try {
      await FirebaseAuth.instance.signInAnonymously();
      _role = UserRole.student;
      _userName = "Guest User";
      _isAssessmentComplete = true; // Bypass assessment
      _hasFailedAssessment = false;
      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> logAssessmentActivity(String question, String selectedOption, String correctOption, bool isCorrect) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('activity')
            .add({
              'question': question,
              'selectedOption': selectedOption,
              'correctOption': correctOption,
              'isCorrect': isCorrect,
              'timestamp': FieldValue.serverTimestamp(),
            })
            .timeout(const Duration(seconds: 2));
      }
    } catch (e) {
      debugPrint("Activity log skipped/failed: $e");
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
    if (user != null) {
      unawaited(
        FirebaseFirestore.instance.collection('users').doc(user.uid).update({
          'name': newName,
          'avatarId': newAvatarId,
        }).catchError((_) {}),
      );
      unawaited(user.updateDisplayName(newName).catchError((_) {}));
      _userName = newName;
      _avatarId = newAvatarId;
      notifyListeners();
    }
  }

  Future<void> changePassword(String newPassword) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await user.updatePassword(newPassword);
    }
  }

  Future<void> sendPasswordResetRequest(String email) async {
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      unawaited(
        FirebaseFirestore.instance.collection('password_requests').add({
          'email': email,
          'timestamp': FieldValue.serverTimestamp(),
          'status': 'pending',
        }).catchError((_) {}),
      );
    } catch (e) {
      rethrow;
    }
  }

  Future<void> logout() async {
    _role = UserRole.none;
    _userName = null;
    _assessmentScore = 0;
    _hasFailedAssessment = false;
    notifyListeners();
    await FirebaseAuth.instance.signOut();
  }
}
