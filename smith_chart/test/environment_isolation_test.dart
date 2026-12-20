import 'package:flutter_test/flutter_test.dart';
import 'package:smith_chart/config/app_environment.dart';

void main() {
  group('AppEnvConfig Isolation & Staging Guardrails', () {
    test('parseEnvironment maps valid flags cleanly and defaults safely to local', () {
      expect(AppEnvConfig.parseEnvironment('emulator'), AppEnvironment.emulator);
      expect(AppEnvConfig.parseEnvironment('staging'), AppEnvironment.staging);
      expect(AppEnvConfig.parseEnvironment('production'), AppEnvironment.production);
      expect(AppEnvConfig.parseEnvironment('prod'), AppEnvironment.production);
      expect(AppEnvConfig.parseEnvironment(''), AppEnvironment.local);
      expect(AppEnvConfig.parseEnvironment('unknown'), AppEnvironment.local);
    });

    test('emulator options strictly target demo-smith-chart and never production', () {
      final opts = AppEnvConfig.emulatorOptions!;
      expect(opts.projectId, 'demo-smith-chart');
      expect(opts.projectId, isNot('smith-chart-90050'));
    });

    test('staging resolver fails closed when unconfigured or reusing production project ID', () {
      expect(AppEnvConfig.resolveStagingOptions(), isNull);
      expect(
        AppEnvConfig.resolveStagingOptions(
          projectId: 'smith-chart-90050',
          apiKey: 'AIzaTest',
          appId: '1:123:web:abc',
          messagingSenderId: '123',
        ),
        isNull,
      );
      expect(
        AppEnvConfig.resolveStagingOptions(
          projectId: 'demo-smith-chart',
          apiKey: 'AIzaTest',
          appId: '1:123:web:abc',
          messagingSenderId: '123',
        ),
        isNull,
      );

      final isolated = AppEnvConfig.resolveStagingOptions(
        projectId: 'smith-chart-staging-example',
        apiKey: 'AIzaStagingPlaceholder',
        appId: '1:999:web:staging',
        messagingSenderId: '999',
      );
      expect(isolated, isNotNull);
      expect(isolated!.projectId, 'smith-chart-staging-example');
      expect(isolated.authDomain, 'smith-chart-staging-example.firebaseapp.com');
    });
  });
}
