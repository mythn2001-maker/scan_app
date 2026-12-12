import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'image_jobs.dart';

/// Hình chèn đã xử lý, sẵn sàng đặt lên trang.
class PreparedOverlay {
  final File file; // PNG có kênh trong suốt (file tạm)
  final double aspect; // rộng / cao
  const PreparedOverlay(this.file, this.aspect);
}

class OverlayService {
  /// Đọc ảnh [src], thu nhỏ và lưu PNG tạm. [removeWhite] đổi nền trắng
  /// thành trong suốt. Mỗi lần gọi tạo file tên mới để Flutter không giữ ảnh cũ.
  static Future<PreparedOverlay> prepare(String src,
      {bool removeWhite = false}) async {
    final tmp = await getTemporaryDirectory();
    final dst =
        '${tmp.path}/overlay_${DateTime.now().microsecondsSinceEpoch}.png';
    final aspect =
        await compute(overlayJob, OverlayJob(src, dst, removeWhite: removeWhite));
    return PreparedOverlay(File(dst), aspect);
  }
}
