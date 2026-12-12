import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

class SignatureService {
  /// Vẽ các nét thành PNG nền trong suốt, tự cắt sát nét và rộng 600 px.
  static Future<Uint8List?> render(List<List<Offset>> strokes,
      {Color color = const Color(0xFF111111)}) async {
    final pts = [for (final s in strokes) ...s];
    if (pts.length < 2) return null;

    var minX = pts.first.dx, maxX = pts.first.dx;
    var minY = pts.first.dy, maxY = pts.first.dy;
    for (final p in pts) {
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }
    const pad = 8.0;
    final bw = (maxX - minX) + 2 * pad;
    final bh = (maxY - minY) + 2 * pad;
    final scale = 600 / bw;
    final outW = 600;
    final outH = (bh * scale).round().clamp(40, 1200);

    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.scale(scale);
    canvas.translate(-minX + pad, -minY + pad);

    final stroke = Paint()
      ..color = color
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final dot = Paint()..color = color;

    for (final s in strokes) {
      if (s.isEmpty) continue;
      if (s.length == 1) {
        canvas.drawCircle(s.first, 1.75, dot);
        continue;
      }
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (final p in s.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, stroke);
    }

    final image = await rec.endRecording().toImage(outW, outH);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }
}
