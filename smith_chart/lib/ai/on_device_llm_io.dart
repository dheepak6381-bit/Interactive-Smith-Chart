import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:llama_flutter_android/llama_flutter_android.dart' as llama;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smith_chart/ai/on_device_llm_types.dart';

/// Android native `llama.cpp` GGUF model manager via `llama_flutter_android`.
///
/// Only activates when:
/// 1. Running on Android (`Platform.isAndroid`).
/// 2. User has explicitly imported or configured a valid `.gguf` file on device.
/// 3. Free RAM meets safety threshold to avoid OOM crashes.
///
/// Any failure falls back cleanly to Tier 2 (Local RF Knowledge Retrieval).
class PlatformLocalLlmBackend implements LocalLlmBackend {
  static const String _prefModelPathKey = 'offline_gguf_model_path_v1';
  static const int _minSafeFreeRamMb = 1024;

  llama.LlamaController? _controller;
  String? _loadedPath;
  String? _lastError;
  bool _generating = false;

  llama.LlamaController _ensureController() {
    _controller ??= llama.LlamaController();
    return _controller!;
  }

  @override
  Future<LocalLlmDeviceStatus> inspectCapabilities() async {
    if (!Platform.isAndroid) {
      return LocalLlmDeviceStatus(
        platformSupported: false,
        gpuVulkanSupported: false,
        hardwareName: 'Desktop (${Platform.operatingSystem})',
        freeRamMb: 0,
        recommendedGpuLayers: 0,
        modelLoaded: false,
        lastError: _lastError,
      );
    }

    try {
      final ctrl = _ensureController();
      final gpu = await ctrl.detectGpu();
      final loaded = await ctrl.isModelLoaded();
      final prefs = await SharedPreferences.getInstance();
      final savedPath = _loadedPath ?? prefs.getString(_prefModelPathKey);
      final freeMb = (gpu.freeRamBytes / (1024 * 1024)).round();

      return LocalLlmDeviceStatus(
        platformSupported: true,
        gpuVulkanSupported: gpu.vulkanSupported,
        hardwareName: gpu.gpuName.isNotEmpty ? gpu.gpuName : 'Android ARM64 CPU',
        freeRamMb: freeMb,
        recommendedGpuLayers: gpu.recommendedGpuLayers,
        modelLoaded: loaded && _loadedPath != null,
        loadedModelPath: loaded ? _loadedPath : savedPath,
        loadedModelName: savedPath != null ? File(savedPath).uri.pathSegments.last : null,
        lastError: _lastError,
      );
    } catch (e) {
      _lastError = e.toString();
      return LocalLlmDeviceStatus(
        platformSupported: Platform.isAndroid,
        gpuVulkanSupported: false,
        hardwareName: 'Android (llama.cpp ABI unavailable on this CPU)',
        freeRamMb: 0,
        recommendedGpuLayers: 0,
        modelLoaded: false,
        lastError: _lastError,
      );
    }
  }

  /// Validates the GGUF file header ('GGUF') and device RAM before loading.
  @override
  Future<bool> loadModelFromPath(String path) async {
    if (!Platform.isAndroid) {
      _lastError = 'On-device GGUF inference requires an Android ARM64 device.';
      return false;
    }

    final file = File(path);
    if (!await file.exists()) {
      _lastError = 'Model file not found at $path.';
      return false;
    }

    final bytesLength = await file.length();
    if (bytesLength < 64) {
      _lastError = 'Selected file is too small to be a valid .gguf model.';
      return false;
    }

    try {
      final raf = await file.open();
      final header = await raf.read(4);
      await raf.close();
      if (header.length < 4 ||
          header[0] != 0x47 ||
          header[1] != 0x47 ||
          header[2] != 0x55 ||
          header[3] != 0x46) {
        _lastError = 'Invalid file header: expected GGUF quantized weights.';
        return false;
      }
    } catch (e) {
      _lastError = 'Unable to inspect GGUF file header: $e';
      return false;
    }

    try {
      final ctrl = _ensureController();
      final gpu = await ctrl.detectGpu();
      final freeMb = (gpu.freeRamBytes / (1024 * 1024)).round();
      if (freeMb > 0 && freeMb < _minSafeFreeRamMb) {
        _lastError =
            'Insufficient free RAM ($freeMb MB free; ≥ $_minSafeFreeRamMb MB needed). Using structured RF tutor safely.';
        return false;
      }

      if (await ctrl.isModelLoaded()) {
        await ctrl.dispose();
        _controller = llama.LlamaController();
      }

      await _controller!
          .loadModel(
            modelPath: path,
            threads: 4,
            contextSize: 1536,
            gpuLayers: gpu.recommendedGpuLayers,
          )
          .timeout(const Duration(seconds: 45));

      _loadedPath = path;
      _lastError = null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefModelPathKey, path);
      return true;
    } catch (e) {
      _loadedPath = null;
      _lastError = 'Local LLM load skipped ($e). Falling back to deterministic RF tutor.';
      debugPrint(_lastError);
      return false;
    }
  }

  @override
  Future<void> unloadModel() async {
    try {
      await _controller?.dispose();
    } catch (_) {}
    _controller = null;
    _loadedPath = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefModelPathKey);
  }

  @override
  Future<String?> generateGroundedResponse({
    required String systemPrompt,
    required String userPrompt,
    int maxTokens = 260,
  }) async {
    if (!Platform.isAndroid || _controller == null || _loadedPath == null) {
      return null;
    }
    if (_generating) return null;

    _generating = true;
    final buffer = StringBuffer();
    try {
      final loaded = await _controller!.isModelLoaded();
      if (!loaded) return null;

      final stream = _controller!.generateChat(
        messages: [
          llama.ChatMessage(role: 'system', content: systemPrompt),
          llama.ChatMessage(role: 'user', content: userPrompt),
        ],
        maxTokens: maxTokens,
        temperature: 0.2,
      );

      await for (final token in stream.timeout(const Duration(seconds: 25))) {
        buffer.write(token);
      }

      final text = buffer.toString().trim();
      return text.isEmpty ? null : text;
    } catch (e) {
      _lastError = 'On-device inference interrupted ($e); using deterministic RF fallback.';
      try {
        await _controller?.stop();
      } catch (_) {}
      return null;
    } finally {
      _generating = false;
    }
  }
}
