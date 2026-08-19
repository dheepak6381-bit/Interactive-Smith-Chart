import 'package:firebase_auth/firebase_auth.dart';

class AuthErrorHelper {
  static String getMessage(dynamic exception) {
    if (exception is FirebaseAuthException) {
      switch (exception.code) {
        case 'user-not-found':
          return 'No user found with this email.';
        case 'wrong-password':
          return 'Incorrect password. Please try again.';
        case 'invalid-email':
          return 'The email address is badly formatted.';
        case 'user-disabled':
          return 'This user account has been disabled.';
        case 'email-already-in-use':
          return 'An account already exists for this email.';
        case 'operation-not-allowed':
          return 'This sign-in method is disabled.';
        case 'weak-password':
          return 'The password provided is too weak.';
        case 'invalid-credential':
          return 'Invalid login credentials.';
        default:
          return exception.message ?? 'An unknown authentication error occurred.';
      }
    }
    
    // For non-Firebase exceptions, do a simple cleanup if it's a string
    final str = exception.toString();
    if (str.contains(']')) {
      return str.split(']').last.trim();
    }
    return str;
  }
}
