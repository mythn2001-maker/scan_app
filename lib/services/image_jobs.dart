import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import '../models/scan_doc.dart';

// Mọi hàm trong file này là hàm cấp cao nhất (top-level) để chạy trong
// isolate qua compute(), không làm đơ giao diện.

class IngestJob {
  final String src;
  final String dst;
  final int maxEdge;
  const IngestJob(this.src, this.dst, {this.maxEdge = 2400});
}

/// Nhập ảnh vào kho: sửa hướng EXIF, thu nhỏ nếu quá lớn, nén JPEG.
void ingestJob(IngestJob j) {
  final bytes = File(j.src).readAsBytesSync();
  var im = img.decodeImage(bytes);
  if (im == null) {
    File(j.dst).writeAsBytesSync(bytes);
    return;
  }
  im = img.bakeOrientation(im);
  im = _fit(im, j.maxEdge);
  File(j.dst).writeAsBytesSync(img.encodeJpg(im, quality: 88));
}

class RenderJob {
  final String src;
  final String dst;
  final int rotation;
  final int filter; // DocFilter.index
  const RenderJob(this.src, this.dst, this.rotation, this.filter);
}

/// Tạo bản xem từ ảnh gốc: xoay + bộ lọc.
void renderJob(RenderJob j) {
  var im = img.decodeImage(File(j.src).readAsBytesSync());
  if (im == null) throw Exception('Không đọc được ảnh');
  if (j.rotation % 360 != 0) {
    im = img.copyRotate(im, angle: j.rotation);
  }
  switch (DocFilterX.fromIndex(j.filter)) {
    case DocFilter.original:
      break;
    case DocFilter.gray:
      im = img.grayscale(im);
    case DocFilter.bright:
      im = img.adjustColor(im, contrast: 1.3, brightness: 1.08, saturation: 1.1);
    case DocFilter.bw:
      im = _adaptiveBw(im);
  }
  File(j.dst).writeAsBytesSync(img.encodeJpg(im, quality: 88));
}

class PrepJob {
  final String path;
  final int maxEdge;
  final int quality;
  const PrepJob(this.path, this.maxEdge, this.quality);
}

/// Chuẩn bị ảnh cho PDF: thu nhỏ + nén. Trả {'b': bytes, 'w': rộng, 'h': cao}.
Map<String, Object> prepJob(PrepJob j) {
  final im = img.decodeImage(File(j.path).readAsBytesSync());
  if (im == null) throw Exception('Không đọc được ảnh');
  final out = _fit(im, j.maxEdge);
  return {
    'b': Uint8List.fromList(img.encodeJpg(out, quality: j.quality)),
    'w': out.width,
    'h': out.height,
  };
}

class ComposeIdJob {
  final String front;
  final String back;
  final String dst;
  const ComposeIdJob(this.front, this.back, this.dst);
}

/// Ghép 2 mặt thẻ lên 1 tờ A4 (150 dpi), giữ đúng tỷ lệ.
void composeIdJob(ComposeIdJob j) {
  const w = 1240, h = 1754;
  final canvas = img.Image(width: w, height: h);
  img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
  var y = 200;
  for (final path in [j.front, j.back]) {
    var c = img.decodeImage(File(path).readAsBytesSync());
    if (c == null) continue;
    c = img.bakeOrientation(c);
    final scale = math.min(880 / c.width, 640 / c.height);
    final nw = (c.width * scale).round();
    final nh = (c.height * scale).round();
    final r = img.copyResize(c,
        width: nw, height: nh, interpolation: img.Interpolation.average);
    img.compositeImage(canvas, r, dstX: (w - nw) ~/ 2, dstY: y);
    y += nh + 120;
  }
  File(j.dst).writeAsBytesSync(img.encodeJpg(canvas, quality: 90));
}

img.Image _fit(img.Image im, int maxEdge) {
  if (im.width <= maxEdge && im.height <= maxEdge) return im;
  return im.width >= im.height
      ? img.copyResize(im,
          width: maxEdge, interpolation: img.Interpolation.average)
      : img.copyResize(im,
          height: maxEdge, interpolation: img.Interpolation.average);
}

/// Đen trắng thích ứng (ngưỡng theo vùng cục bộ) – hợp văn bản có bóng đổ.
img.Image _adaptiveBw(img.Image src) {
  final im = _fit(src, 2000);
  final g = img.grayscale(im);
  final w = g.width, h = g.height;

  final lum = Uint8List(w * h);
  var i = 0;
  for (final px in g) {
    lum[i++] = px.r.toInt();
  }

  // Ảnh tích phân để tính trung bình cục bộ nhanh.
  final iw = w + 1;
  final integral = Int32List(iw * (h + 1));
  for (var y = 0; y < h; y++) {
    var row = 0;
    for (var x = 0; x < w; x++) {
      row += lum[y * w + x];
      integral[(y + 1) * iw + (x + 1)] = integral[y * iw + (x + 1)] + row;
    }
  }

  final s = (math.max(w, h) / 32).round().clamp(8, 200);
  final out = img.Image(width: w, height: h);
  for (var y = 0; y < h; y++) {
    final y0 = math.max(0, y - s), y1 = math.min(h, y + s + 1);
    for (var x = 0; x < w; x++) {
      final x0 = math.max(0, x - s), x1 = math.min(w, x + s + 1);
      final sum = integral[y1 * iw + x1] -
          integral[y0 * iw + x1] -
          integral[y1 * iw + x0] +
          integral[y0 * iw + x0];
      final mean = sum / ((x1 - x0) * (y1 - y0));
      final v = lum[y * w + x] < mean * 0.9 ? 0 : 255;
      out.setPixelRgb(x, y, v, v, v);
    }
  }
  return out;
}

class BakeOverlay {
  final String path;
  final double x, y, w; // tỷ lệ so với trang
  const BakeOverlay(this.path, this.x, this.y, this.w);
}

class BakeJob {
  final String src;
  final String dst;
  final String? sigPath;
  final double? sx, sy, sw; // vị trí chữ ký (tỷ lệ so với trang)
  final List<BakeOverlay> overlays;
  const BakeJob(this.src, this.dst,
      {this.sigPath, this.sx, this.sy, this.sw, this.overlays = const []});
}

/// Dán chữ ký và các hình chèn (PNG trong suốt) lên ảnh trang để xuất JPG.
void bakeJob(BakeJob j) {
  final page = img.decodeImage(File(j.src).readAsBytesSync());
  if (page == null) throw Exception('Không đọc được ảnh');

  void paste(String path, double x, double y, double w) {
    final im = img.decodeImage(File(path).readAsBytesSync());
    if (im == null) return;
    final pw = math.max(8, (page.width * w).round());
    final ph = math.max(4, (pw * im.height / im.width).round());
    final r = img.copyResize(im,
        width: pw, height: ph, interpolation: img.Interpolation.average);
    img.compositeImage(page, r,
        dstX: (page.width * x).round(),
        dstY: (page.height * y).round(),
        dstW: r.width,
        dstH: r.height);
  }

  if (j.sigPath != null && j.sx != null && j.sy != null && j.sw != null) {
    paste(j.sigPath!, j.sx!, j.sy!, j.sw!);
  }
  for (final o in j.overlays) {
    paste(o.path, o.x, o.y, o.w);
  }
  File(j.dst).writeAsBytesSync(img.encodeJpg(page, quality: 90));
}

class OverlayJob {
  final String src;
  final String dst;
  final bool removeWhite;
  final int maxEdge;
  const OverlayJob(this.src, this.dst,
      {this.removeWhite = false, this.maxEdge = 900});
}

/// Chuẩn bị hình chèn: sửa hướng EXIF, thu nhỏ, lưu PNG có kênh trong suốt.
/// [removeWhite]: đổi nền trắng thành trong suốt (hợp dấu mộc/logo chụp trên giấy).
/// Trả về tỷ lệ rộng/cao của hình.
double overlayJob(OverlayJob j) {
  var im = img.decodeImage(File(j.src).readAsBytesSync());
  if (im == null) throw Exception('Không đọc được ảnh');
  im = img.bakeOrientation(im);
  im = _fit(im, j.maxEdge);
  im = im.convert(format: img.Format.uint8, numChannels: 4);
  if (j.removeWhite) _whiteToAlpha(im);
  File(j.dst).writeAsBytesSync(img.encodePng(im));
  return im.width / im.height;
}

/// Pixel càng gần trắng càng trong suốt; màu mực được tách khỏi nền
/// để viền dấu không bị loang trắng.
void _whiteToAlpha(img.Image im) {
  const lo = 205; // dưới ngưỡng này: giữ nguyên
  const hi = 248; // từ ngưỡng này: trong suốt hoàn toàn
  for (var y = 0; y < im.height; y++) {
    for (var x = 0; x < im.width; x++) {
      final px = im.getPixel(x, y);
      final r = px.r.toInt(), g = px.g.toInt(), b = px.b.toInt();
      final a = px.a.toInt();
      final m = math.min(r, math.min(g, b));
      if (m <= lo) continue;
      if (m >= hi) {
        im.setPixelRgba(x, y, r, g, b, 0);
        continue;
      }
      final k = (hi - m) / (hi - lo); // 0..1, độ đậm của mực
      num un(int c) => ((c - 255 * (1 - k)) / k).clamp(0, 255);
      im.setPixelRgba(x, y, un(r), un(g), un(b), (a * k).round());
    }
  }
}
