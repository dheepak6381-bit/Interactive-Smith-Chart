import 'package:smith_chart/ai/on_device_llm_types.dart';

/// Web / desktop / test stub backend where Android native `llama.cpp` is unavailable.
/// Cleanly instructs [OfflineRfTutor] to stay on Tier 2/3 without errors.
class PlatformLocalLlmBackend implements LocalLlmBackend {
  @override
  Future<LocalLlmDeviceStatus> inspectCapabilities() async {
    return const LocalLlmDeviceStatus(
      platformSupported: false,
      gpuVulkanSupported: false,
      hardwareName: 'Web / Non-Android Runtime',
      freeRamMb: 0,
      recommendedGpuLayers: 0,
      modelLoaded: false,
      lastError: null,
    );
  }

  @override
  Future<bool> loadModelFromPath(String path) async => false;

  @override
  Future<void> unloadModel() async {}

  @override
  Future<String?> generateGroundedResponse({
    required String systemPrompt,
    required String userPrompt,
    int maxTokens = 260,
  }) async {
    return null;
  }
}
