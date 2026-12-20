import 'dart:convert';
// ignore_for_file: avoid_web_libraries_in_flutter
// ignore: deprecated_member_use
import 'dart:html' as html;
import 'package:file_picker/file_picker.dart';

class FileManager {
  static String? lastDownloadedFilename;
  static String? lastDownloadedText;
  static String? lastDownloadedPath;
  static bool disableNativeShareForTest = false;

  /// Triggers a browser download of the provided JSON/CSV/text string.
  static void downloadJson(String jsonString, String filename) {
    lastDownloadedFilename = filename;
    lastDownloadedText = jsonString;
    final bytes = utf8.encode(jsonString);
    final blob = html.Blob([bytes]);
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.AnchorElement(href: url)
      ..setAttribute('download', filename)
      ..click();
    html.Url.revokeObjectUrl(url);
  }

  /// Triggers a browser download of raw bytes (e.g. PNG or PDF).
  static void downloadBytes(
    List<int> bytes,
    String filename, {
    String mimeType = 'image/png',
  }) {
    lastDownloadedFilename = filename;
    final blob = html.Blob([bytes], mimeType);
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.AnchorElement(href: url)
      ..setAttribute('download', filename)
      ..click();
    html.Url.revokeObjectUrl(url);
  }

  static Future<String?> saveBytesNative(
    List<int> bytes,
    String filename, {
    String mimeType = 'application/octet-stream',
    bool openShareSheet = true,
  }) async {
    downloadBytes(bytes, filename, mimeType: mimeType);
    return filename;
  }

  /// Opens a browser file picker and returns the JSON string.
  static void uploadJson(Function(String) onFileRead) {
    final input = html.FileUploadInputElement()..accept = '.json';
    input.onChange.listen((e) {
      if (input.files != null && input.files!.isNotEmpty) {
        final file = input.files!.first;
        final reader = html.FileReader();
        reader.readAsText(file);
        reader.onLoadEnd.listen((e) {
          if (reader.result != null) {
            onFileRead(reader.result as String);
          }
        });
      }
    });
    input.click();
  }

  /// Opens a browser file picker for `.s1p` files.
  static Future<String?> uploadS1P() async {
    final picked = await uploadTouchstone(extensions: const ['s1p']);
    return picked?.content;
  }

  /// Opens a browser file picker for `.s2p` files.
  static Future<String?> uploadS2P() async {
    final picked = await uploadTouchstone(extensions: const ['s2p']);
    return picked?.content;
  }

  /// Opens a browser file picker for Touchstone files (`.s1p` / `.s2p`).
  static Future<({String name, String content})?> uploadTouchstone({
    List<String> extensions = const ['s1p', 's2p'],
  }) async {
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
    return null;
  }
}
