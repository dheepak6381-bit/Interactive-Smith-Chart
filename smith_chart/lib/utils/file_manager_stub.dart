import 'dart:convert';
import 'package:file_picker/file_picker.dart';

/// Fallback stub when neither `dart.library.html` nor `dart.library.io` is active.
class FileManager {
  static String? lastDownloadedFilename;
  static String? lastDownloadedText;
  static String? lastDownloadedPath;
  static bool disableNativeShareForTest = false;

  static void downloadJson(String jsonString, String filename) {
    lastDownloadedFilename = filename;
    lastDownloadedText = jsonString;
  }

  static void downloadBytes(
    List<int> bytes,
    String filename, {
    String mimeType = 'image/png',
  }) {
    lastDownloadedFilename = filename;
  }

  static Future<String?> saveBytesNative(
    List<int> bytes,
    String filename, {
    String mimeType = 'application/octet-stream',
    bool openShareSheet = true,
  }) async {
    lastDownloadedFilename = filename;
    return null;
  }

  static void uploadJson(Function(String) onFileRead) {}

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
  }) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: extensions,
        withData: true,
      );
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        final bytes = file.bytes;
        if (bytes != null) {
          return (name: file.name, content: utf8.decode(bytes));
        }
      }
    } catch (_) {}
    return null;
  }
}
