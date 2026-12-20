import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Native Android / Desktop IO implementation for [FileManager].
/// Supports JSON, Touchstone (.s1p/.s2p), PDF, CSV, PNG, and GGUF file paths.
class FileManager {
  static String? lastDownloadedFilename;
  static String? lastDownloadedText;
  static String? lastDownloadedPath;
  static bool disableNativeShareForTest = false;

  static Future<Directory> _resolveExportDir() async {
    try {
      final base = await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(base.path, 'smith_chart_exports'));
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir;
    } catch (_) {
      final dir = Directory(p.join(Directory.systemTemp.path, 'smith_chart_exports'));
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir;
    }
  }

  static void downloadJson(String jsonString, String filename) {
    lastDownloadedFilename = filename;
    lastDownloadedText = jsonString;
    final bytes = utf8.encode(jsonString);
    downloadBytes(bytes, filename, mimeType: filename.endsWith('.csv') ? 'text/csv' : 'application/json');
  }

  static Future<String?> saveBytesNative(
    List<int> bytes,
    String filename, {
    String mimeType = 'application/octet-stream',
    bool openShareSheet = true,
  }) async {
    lastDownloadedFilename = filename;
    final dir = await _resolveExportDir();
    final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final outFile = File(p.join(dir.path, safeName));
    await outFile.writeAsBytes(bytes, flush: true);
    lastDownloadedPath = outFile.path;

    if (openShareSheet &&
        !disableNativeShareForTest &&
        (Platform.isAndroid || Platform.isIOS)) {
      try {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(outFile.path, mimeType: mimeType)],
            subject: safeName,
          ),
        );
      } catch (e) {
        debugPrint('Native share sheet skipped: $e');
      }
    }
    return outFile.path;
  }

  static void downloadBytes(
    List<int> bytes,
    String filename, {
    String mimeType = 'image/png',
  }) {
    lastDownloadedFilename = filename;
    // Kick off durable native save + Android share sheet asynchronously while
    // updating synchronous metadata immediately.
    saveBytesNative(bytes, filename, mimeType: mimeType);
  }

  static void uploadJson(Function(String) onFileRead) {
    uploadTextFile(extensions: const ['json']).then((res) {
      if (res != null) onFileRead(res.content);
    });
  }

  static Future<String?> uploadS1P() async {
    final picked = await uploadTouchstone(extensions: const ['s1p']);
    return picked?.content;
  }

  static Future<String?> uploadS2P() async {
    final picked = await uploadTouchstone(extensions: const ['s2p']);
    return picked?.content;
  }

  static Future<({String name, String content})?> uploadTouchstone({
    List<String> extensions = const ['s1p', 's2p'],
  }) {
    return uploadTextFile(extensions: extensions);
  }

  static Future<({String name, String content})?> uploadTextFile({
    required List<String> extensions,
  }) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: extensions,
        withData: true,
      );
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if (file.bytes != null) {
          return (name: file.name, content: utf8.decode(file.bytes!));
        }
        if (file.path != null) {
          final text = await File(file.path!).readAsString();
          return (name: file.name, content: text);
        }
      }
    } catch (e) {
      debugPrint('Native file import error: $e');
    }
    return null;
  }

  static Future<String?> pickLocalGgufModelPath() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: false,
      );
      return result?.files.firstOrNull?.path;
    } catch (_) {
      return null;
    }
  }
}
