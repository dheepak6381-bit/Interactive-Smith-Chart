/// Shared hardware capability and model-pack metadata for optional on-device
/// Android GGUF inference (llama.cpp). Never required for offline RF operation.
class LocalLlmDeviceStatus {
  final bool platformSupported;
  final bool gpuVulkanSupported;
  final String hardwareName;
  final int freeRamMb;
  final int recommendedGpuLayers;
  final bool modelLoaded;
  final String? loadedModelName;
  final String? loadedModelPath;
  final String? lastError;

  const LocalLlmDeviceStatus({
    required this.platformSupported,
    required this.gpuVulkanSupported,
    required this.hardwareName,
    required this.freeRamMb,
    required this.recommendedGpuLayers,
    required this.modelLoaded,
    this.loadedModelName,
    this.loadedModelPath,
    this.lastError,
  });

  bool get hasMinimumRam => freeRamMb == 0 || freeRamMb >= 1024;
}

class RecommendedGgufModel {
  final String name;
  final String license;
  final String approxSize;
  final String minFreeRam;
  final String strengths;

  const RecommendedGgufModel({
    required this.name,
    required this.license,
    required this.approxSize,
    required this.minFreeRam,
    required this.strengths,
  });
}

const List<RecommendedGgufModel> recommendedOfflineModels = [
  RecommendedGgufModel(
    name: 'Qwen2.5-0.5B-Instruct (Q4_K_M .gguf)',
    license: 'Apache 2.0',
    approxSize: '~398 MB',
    minFreeRam: '≥ 1.2 GB free RAM',
    strengths: 'Multilingual instruction following, low RAM footprint, fast ARM64 CPU/Vulkan.',
  ),
  RecommendedGgufModel(
    name: 'SmolLM2-360M-Instruct (Q4_K_M .gguf)',
    license: 'Apache 2.0',
    approxSize: '~271 MB',
    minFreeRam: '≥ 1.0 GB free RAM',
    strengths: 'Ultra-lightweight English explanations suitable for entry-level Android phones.',
  ),
];

abstract class LocalLlmBackend {
  Future<LocalLlmDeviceStatus> inspectCapabilities();
  Future<bool> loadModelFromPath(String path);
  Future<void> unloadModel();
  Future<String?> generateGroundedResponse({
    required String systemPrompt,
    required String userPrompt,
    int maxTokens = 260,
  });
}
