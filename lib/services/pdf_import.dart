import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';

/// Đổi từng trang PDF thành ảnh JPG nền trắng trong thư mục tạm.
Future<List<String>> pdfToImages(String pdfPath) async {
  final bytes = await File(pdfPath).readAsBytes();
  final dir = await getTemporaryDirectory();
  final stamp = DateTime.now().microsecondsSinceEpoch;
  final out = <String>[];
  await for (final page in Printing.raster(bytes, dpi: 200)) {
    final path = '${dir.path}/pdf_${stamp}_${out.length}.jpg';
    await File(path).writeAsBytes(await compute(_onWhite, await page.toPng()));
    out.add(path);
  }
  return out;
}

Uint8List _onWhite(Uint8List png) {
  final src = img.decodePng(png)!;
  final bg = img.Image(width: src.width, height: src.height);
  img.fill(bg, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(bg, src);
  return img.encodeJpg(bg, quality: 90);
}
