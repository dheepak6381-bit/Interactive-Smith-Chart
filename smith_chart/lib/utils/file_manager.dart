import 'dart:convert';
// ignore_for_file: avoid_web_libraries_in_flutter
// ignore: deprecated_member_use
import 'dart:html' as html;
import 'package:file_picker/file_picker.dart';

class FileManager {
  /// Triggers a browser download of the provided JSON string
  static void downloadJson(String jsonString, String filename) {
    final bytes = utf8.encode(jsonString);
    final blob = html.Blob([bytes]);
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.AnchorElement(href: url)
      ..setAttribute("download", filename)
      ..click();
    html.Url.revokeObjectUrl(url);
  }

  /// Triggers a browser download of raw bytes (e.g. PNG)
  static void downloadBytes(List<int> bytes, String filename, {String mimeType = 'image/png'}) {
    final blob = html.Blob([bytes], mimeType);
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.AnchorElement(href: url)
      ..setAttribute("download", filename)
      ..click();
    html.Url.revokeObjectUrl(url);
  }

  /// Opens a browser file picker and returns the JSON string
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

  /// Opens a browser file picker using file_picker package for .s1p files
  static Future<String?> uploadS1P() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['s1p'],
      withData: true,
    );

    if (result != null && result.files.isNotEmpty) {
      final bytes = result.files.first.bytes;
      if (bytes != null) {
        return utf8.decode(bytes);
      }
    }
    return null;
  }
}

