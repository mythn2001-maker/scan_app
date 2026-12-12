import 'dart:io';
import 'package:flutter/foundation.dart';

/// Bộ lọc áp dụng cho cả tài liệu.
enum DocFilter { original, bright, bw, gray }

extension DocFilterX on DocFilter {
  String get label => switch (this) {
        DocFilter.original => 'Gốc',
        DocFilter.bright => 'Sáng rõ',
        DocFilter.bw => 'Đen trắng',
        DocFilter.gray => 'Xám',
      };

  static DocFilter fromIndex(int i) =>
      (i >= 0 && i < DocFilter.values.length)
          ? DocFilter.values[i]
          : DocFilter.original;
}

/// Chất lượng khi xuất PDF.
enum PdfQuality { small, balanced, high }

extension PdfQualityX on PdfQuality {
  String get label => switch (this) {
        PdfQuality.small => 'Nhỏ',
        PdfQuality.balanced => 'Cân bằng',
        PdfQuality.high => 'Cao',
      };

  /// Cạnh dài tối đa (px) của ảnh trong PDF.
  int get maxEdge => switch (this) {
        PdfQuality.small => 1280,
        PdfQuality.balanced => 1754,
        PdfQuality.high => 2480,
      };

  int get jpgQuality => switch (this) {
        PdfQuality.small => 70,
        PdfQuality.balanced => 80,
        PdfQuality.high => 90,
      };

  static PdfQuality fromIndex(int i) =>
      (i >= 0 && i < PdfQuality.values.length)
          ? PdfQuality.values[i]
          : PdfQuality.balanced;
}

/// Tuỳ chọn khi xuất PDF.
@immutable
class ExportOptions {
  final PdfQuality quality;
  final bool searchable; // chèn lớp chữ OCR vô hình để tìm kiếm/sao chép
  final String watermark; // rỗng = không đóng dấu chữ mờ
  const ExportOptions({
    required this.quality,
    required this.searchable,
    required this.watermark,
  });
}

/// Chữ ký đã lưu (PNG nền trong suốt).
@immutable
class Signature {
  final File file;
  final double aspect; // rộng / cao
  const Signature(this.file, this.aspect);
}

/// Vị trí chữ ký trên trang, tính theo tỷ lệ (0..1) so với kích thước trang.
@immutable
class SigPlacement {
  final double x; // mép trái
  final double y; // mép trên
  final double w; // chiều rộng
  const SigPlacement(this.x, this.y, this.w);
}

/// Hình chèn thêm (logo, dấu mộc...) đặt trên một trang, tính theo tỷ lệ (0..1).
@immutable
class OverlayItem {
  final int id;
  final int pageId;
  final String rel; // đường dẫn tương đối của file PNG
  final File file;
  final double aspect; // rộng / cao
  final double x; // mép trái
  final double y; // mép trên
  final double w; // chiều rộng
  const OverlayItem({
    required this.id,
    required this.pageId,
    required this.rel,
    required this.file,
    required this.aspect,
    required this.x,
    required this.y,
    required this.w,
  });
}

/// Một hình sắp lưu: [id] null = hình mới; [newFile] null = giữ file cũ.
@immutable
class OverlayDraft {
  final int? id;
  final String? newFile;
  final double aspect;
  final double x, y, w;
  const OverlayDraft({
    this.id,
    this.newFile,
    required this.aspect,
    required this.x,
    required this.y,
    required this.w,
  });
}

@immutable
class ScanDoc {
  final int id;
  final String title;
  final DateTime createdAt;
  final DocFilter filter;
  final int pageCount;
  final File? cover;
  final String? folder;

  const ScanDoc({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.filter,
    required this.pageCount,
    this.cover,
    this.folder,
  });
}

@immutable
class PageItem {
  final int id;
  final int docId;
  final int position;
  final int rotation; // 0, 90, 180, 270
  final String origRel; // đường dẫn tương đối (không bao giờ bị ghi đè)
  final String viewRel; // bản đã lọc/xoay (có thể trùng origRel)
  final File origFile;
  final File viewFile;
  final SigPlacement? sig;
  final List<OverlayItem> overlays;

  const PageItem({
    required this.id,
    required this.docId,
    required this.position,
    required this.rotation,
    required this.origRel,
    required this.viewRel,
    required this.origFile,
    required this.viewFile,
    this.sig,
    this.overlays = const [],
  });
}
