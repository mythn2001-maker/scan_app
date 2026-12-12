import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/scan_doc.dart';
import 'image_jobs.dart';

class _Line {
  final String text;
  final Rect box;
  const _Line(this.text, this.box);
}

class PdfExporter {
  static const _fontAsset = 'assets/fonts/BeVietnamPro-Regular.ttf';

  /// Gộp các trang thành 1 PDF.
  /// - Ảnh được thu nhỏ + nén trong isolate theo chất lượng.
  /// - Tuỳ chọn "tìm kiếm được": OCR trên máy rồi chèn chữ vô hình đúng vị trí.
  /// - Chữ ký và watermark được vẽ lên từng trang.
  static Future<File> build({
    required String title,
    required List<PageItem> pages,
    required Signature? signature,
    required ExportOptions options,
  }) async {
    final font = pw.Font.ttf(await rootBundle.load(_fontAsset));
    final sigImage =
        signature == null ? null : pw.MemoryImage(await signature.file.readAsBytes());
    final tmp = await getTemporaryDirectory();
    final recognizer = options.searchable
        ? TextRecognizer(script: TextRecognitionScript.latin)
        : null;
    final wm = options.watermark.trim();
    // Hình chèn dùng chung giữa nhiều trang chỉ đọc một lần.
    final overlayImages = <String, pw.MemoryImage>{};
    final pdf = pw.Document(title: title, creator: 'Scan tài liệu');

    try {
      for (final pg in pages) {
        final r = await compute(
          prepJob,
          PrepJob(pg.viewFile.path, options.quality.maxEdge,
              options.quality.jpgQuality),
        );
        final bytes = r['b'] as Uint8List;
        final w = (r['w'] as int).toDouble();
        final h = (r['h'] as int).toDouble();

        // OCR trên chính ảnh đã thu nhỏ => toạ độ khớp với trang PDF.
        var lines = <_Line>[];
        if (recognizer != null) {
          final t = File(p.join(tmp.path, 'ocr_${pg.id}.jpg'));
          await t.writeAsBytes(bytes);
          try {
            final res = await recognizer.processImage(InputImage.fromFilePath(t.path));
            lines = [
              for (final b in res.blocks)
                for (final l in b.lines)
                  if (l.text.trim().isNotEmpty) _Line(l.text, l.boundingBox),
            ];
          } finally {
            try {
              await t.delete();
            } catch (_) {}
          }
        }

        // Trang có cùng tỷ lệ với ảnh, cạnh dài = 842 pt (như A4).
        final s = 842.0 / math.max(w, h);
        final pageW = w * s, pageH = h * s;
        final image = pw.MemoryImage(bytes);
        final sp = pg.sig;
        for (final o in pg.overlays) {
          overlayImages[o.rel] ??= pw.MemoryImage(await o.file.readAsBytes());
        }

        pdf.addPage(pw.Page(
          pageFormat: PdfPageFormat(pageW, pageH),
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Stack(
            fit: pw.StackFit.expand,
            children: [
              pw.Positioned.fill(child: pw.Image(image, fit: pw.BoxFit.fill)),
              if (sigImage != null && sp != null && signature != null)
                pw.Positioned(
                  left: sp.x * pageW,
                  top: sp.y * pageH,
                  child: pw.SizedBox(
                    width: sp.w * pageW,
                    height: sp.w * pageW / signature.aspect,
                    child: pw.Image(sigImage, fit: pw.BoxFit.fill),
                  ),
                ),
              for (final o in pg.overlays)
                pw.Positioned(
                  left: o.x * pageW,
                  top: o.y * pageH,
                  child: pw.SizedBox(
                    width: o.w * pageW,
                    height: o.w * pageW / o.aspect,
                    child: pw.Image(overlayImages[o.rel]!, fit: pw.BoxFit.fill),
                  ),
                ),
              if (wm.isNotEmpty)
                pw.Positioned.fill(
                  child: pw.Center(
                    child: pw.Transform.rotate(
                      angle: 0.6,
                      child: pw.Opacity(
                        opacity: 0.18,
                        child: pw.Text(
                          wm,
                          style: pw.TextStyle(
                            font: font,
                            fontSize: math.min(
                                pageW * 0.1, pageW * 0.8 / (0.55 * wm.length)),
                            color: PdfColors.grey700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              for (final l in lines)
                pw.Positioned(
                  left: l.box.left * s,
                  top: l.box.top * s,
                  child: pw.SizedBox(
                    width: math.max(l.box.width * s, 1),
                    height: math.max(l.box.height * s, 1),
                    child: pw.Opacity(
                      opacity: 0,
                      child: pw.FittedBox(
                        fit: pw.BoxFit.fill,
                        child: pw.Text(l.text,
                            style: pw.TextStyle(font: font, fontSize: 10)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ));
      }
    } finally {
      await recognizer?.close();
    }

    final safe = title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    final file = File(p.join(tmp.path, '${safe.isEmpty ? 'scan' : safe}.pdf'));
    await file.writeAsBytes(await pdf.save());
    return file;
  }
}
