import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Explicit build-time environment selected via `--dart-define=APP_ENV=...`.
///
/// Supported values:
/// - `local`: Offline demo mode (no Firebase required; uses LocalClassroomRepository).
/// - `emulator`: Isolated local Firebase Emulator Suite (`demo-smith-chart`,
///   Auth: 9099, Firestore: 8080, Functions: 5001). Never falls back to production.
/// - `staging`: Isolated remote staging Firebase project configured exclusively via
///   `STAGING_*` `--dart-define` values. Fails closed if missing or pointing to production.
/// - `production`: Live production Firebase project (`smith-chart-90050`).
enum AppEnvironment {
  local,
  emulator,
  staging,
  production,
}

class AppEnvConfig {
  AppEnvConfig._();

  static const String _rawEnv = String.fromEnvironment('APP_ENV', defaultValue: 'local');
  static const String emulatorProjectId = 'demo-smith-chart';
  static const String productionProjectId = 'smith-chart-90050';
  static const String emulatorHost = '127.0.0.1';
  static const int authEmulatorPort = 9099;
  static const int firestoreEmulatorPort = 8080;
  static const int functionsEmulatorPort = 5001;

  // Build-time staging defines (NEVER default to production smith-chart-90050 values)
  static const String _stagingProjectId = String.fromEnvironment('STAGING_PROJECT_ID');
  static const String _stagingApiKey = String.fromEnvironment('STAGING_API_KEY');
  static const String _stagingAppId = String.fromEnvironment('STAGING_APP_ID');
  static const String _stagingMessagingSenderId = String.fromEnvironment('STAGING_MESSAGING_SENDER_ID');
  static const String _stagingAuthDomain = String.fromEnvironment('STAGING_AUTH_DOMAIN');
  static const String _stagingStorageBucket = String.fromEnvironment('STAGING_STORAGE_BUCKET');

  static AppEnvironment get current => parseEnvironment(_rawEnv);

  static AppEnvironment parseEnvironment(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'emulator':
        return AppEnvironment.emulator;
      case 'staging':
        return AppEnvironment.staging;
      case 'production':
      case 'prod':
        return AppEnvironment.production;
      case 'local':
      default:
        return AppEnvironment.local;
    }
  }

  static bool get isEmulator => current == AppEnvironment.emulator;
  static bool get isLocal => current == AppEnvironment.local;
  static bool get isStaging => current == AppEnvironment.staging;
  static bool get isProduction => current == AppEnvironment.production;
  static bool get requiresFirebase => current != AppEnvironment.local;

  static FirebaseOptions? get emulatorOptions => const FirebaseOptions(
        apiKey: 'demo-api-key',
        appId: '1:000000000000:web:demo-smith-chart',
        messagingSenderId: '000000000000',
        projectId: emulatorProjectId,
      );

  /// Returns isolated staging [FirebaseOptions] only when all required build-time
  /// parameters are provided and strictly isolated from production (`smith-chart-90050`).
  static FirebaseOptions? resolveStagingOptions({
    String? projectId,
    String? apiKey,
    String? appId,
    String? messagingSenderId,
    String? authDomain,
    String? storageBucket,
  }) {
    final pId = (projectId ?? _stagingProjectId).trim();
    final key = (apiKey ?? _stagingApiKey).trim();
    final aId = (appId ?? _stagingAppId).trim();
    final sender = (messagingSenderId ?? _stagingMessagingSenderId).trim();
    final domain = (authDomain ?? _stagingAuthDomain).trim();
    final bucket = (storageBucket ?? _stagingStorageBucket).trim();

    if (pId.isEmpty || key.isEmpty || aId.isEmpty || sender.isEmpty) {
      return null;
    }
    if (pId == productionProjectId || pId == emulatorProjectId) {
      return null;
    }
    return FirebaseOptions(
      apiKey: key,
      appId: aId,
      messagingSenderId: sender,
      projectId: pId,
      authDomain: domain.isEmpty ? '$pId.firebaseapp.com' : domain,
      storageBucket: bucket.isEmpty ? '$pId.firebasestorage.app' : bucket,
    );
  }

  static FirebaseOptions? get stagingOptions => resolveStagingOptions();

  static String get badgeLabel {
    switch (current) {
      case AppEnvironment.local:
        return 'LOCAL DEMO';
      case AppEnvironment.emulator:
        return 'EMULATOR ($emulatorProjectId)';
      case AppEnvironment.staging:
        return _stagingProjectId.isEmpty ? 'STAGING (UNCONFIGURED)' : 'STAGING ($_stagingProjectId)';
      case AppEnvironment.production:
        return 'PROD';
    }
  }

  static bool get showBanner => !isProduction || kDebugMode;
}
