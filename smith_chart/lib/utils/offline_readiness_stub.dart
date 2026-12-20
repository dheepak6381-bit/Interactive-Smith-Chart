import 'package:smith_chart/utils/offline_readiness_types.dart';

/// Native Android / desktop / VM runtime probe. All RF calculations, SQLite DB,
/// knowledge base JSON, and PDF/CSV exports live inside the installed bundle.
class PlatformOfflineReadiness {
  static Future<OfflineReadinessStatus> inspect() async {
    return const OfflineReadinessStatus(
      isReadyOffline: true,
      label: 'Offline Ready (Device)',
    );
  }
}
