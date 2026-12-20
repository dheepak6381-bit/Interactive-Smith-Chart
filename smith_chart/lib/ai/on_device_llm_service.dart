import 'package:smith_chart/ai/on_device_llm_types.dart';
import 'on_device_llm_stub.dart'
    if (dart.library.io) 'on_device_llm_io.dart';

export 'package:smith_chart/ai/on_device_llm_types.dart';

/// Singleton service managing optional Android on-device `.gguf` inference.
class OnDeviceLlmService {
  OnDeviceLlmService._();
  static final OnDeviceLlmService instance = OnDeviceLlmService._();

  final LocalLlmBackend _backend = PlatformLocalLlmBackend();
  LocalLlmBackend? _overrideBackend;

  LocalLlmBackend get activeBackend => _overrideBackend ?? _backend;

  void setTestBackend(LocalLlmBackend? mock) {
    _overrideBackend = mock;
  }

  Future<LocalLlmDeviceStatus> inspectCapabilities() =>
      activeBackend.inspectCapabilities();

  Future<bool> loadModelFromPath(String path) =>
      activeBackend.loadModelFromPath(path);

  Future<void> unloadModel() => activeBackend.unloadModel();

  Future<String?> generateGroundedResponse({
    required String systemPrompt,
    required String userPrompt,
    int maxTokens = 260,
  }) =>
      activeBackend.generateGroundedResponse(
        systemPrompt: systemPrompt,
        userPrompt: userPrompt,
        maxTokens: maxTokens,
      );
}
