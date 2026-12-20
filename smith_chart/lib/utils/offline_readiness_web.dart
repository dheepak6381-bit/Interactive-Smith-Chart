// ignore_for_file: avoid_web_libraries_in_flutter
// ignore: deprecated_member_use
import 'dart:html' as html;
import 'package:smith_chart/utils/offline_readiness_types.dart';

/// Web PWA readiness probe.
/// Never reports "Offline Ready" unless the Service Worker controls the page
/// AND the static precache ('smith-chart-offline:...') actually exists in Cache Storage.
class PlatformOfflineReadiness {
  static Future<OfflineReadinessStatus> inspect() async {
    try {
      final sw = html.window.navigator.serviceWorker;
      if (sw == null) {
        return const OfflineReadinessStatus(
          isReadyOffline: false,
          label: 'Web Online (No SW)',
        );
      }
      final hasController = sw.controller != null;
      final cacheStorage = html.window.caches;
      if (cacheStorage == null) {
        return OfflineReadinessStatus(
          isReadyOffline: hasController,
          label: hasController ? 'Offline Ready (PWA)' : 'Caching Offline Assets...',
        );
      }
      final keys = await cacheStorage.keys();
      final hasPrecache = keys.any((k) => k.startsWith('smith-chart-offline:'));
      if (hasController && hasPrecache) {
        return const OfflineReadinessStatus(
          isReadyOffline: true,
          label: 'Offline Ready (PWA Cached)',
        );
      }
      if (hasPrecache) {
        return const OfflineReadinessStatus(
          isReadyOffline: false,
          label: 'Cached (Reload Once for Offline)',
        );
      }
      return const OfflineReadinessStatus(
        isReadyOffline: false,
        label: 'Online Only (Uncached)',
      );
    } catch (_) {
      return const OfflineReadinessStatus(
        isReadyOffline: false,
        label: 'Web Session',
      );
    }
  }
}
