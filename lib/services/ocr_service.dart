import 'dart:io';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class OcrService {
  /// OCR chạy trên máy (không gửi ảnh ra mạng). Bộ Latin gồm chữ có dấu tiếng Việt.
  static Future<String> recognize(List<File> pages) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final buf = StringBuffer();
    try {
      for (var i = 0; i < pages.length; i++) {
        final res =
            await recognizer.processImage(InputImage.fromFilePath(pages[i].path));
        if (pages.length > 1) buf.writeln('--- Trang ${i + 1} ---');
        buf.writeln(res.text);
        buf.writeln();
      }
    } finally {
      await recognizer.close();
    }
    return buf.toString().trim();
  }
}
