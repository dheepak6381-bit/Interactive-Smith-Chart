import 'package:smith_chart/utils/offline_readiness_types.dart';
import 'offline_readiness_stub.dart'
    if (dart.library.html) 'offline_readiness_web.dart';

export 'package:smith_chart/utils/offline_readiness_types.dart';

class OfflineReadinessProbe {
  static Future<OfflineReadinessStatus> check() =>
      PlatformOfflineReadiness.inspect();
}
