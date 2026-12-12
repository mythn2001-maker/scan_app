import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import '../data/doc_repository.dart';
import '../data/library.dart';
import '../models/scan_doc.dart';
import '../services/pdf_import.dart';

/// Đuôi file nhận được khi "Khôi phục từ file" / nhập từ máy.
const kImageExts = ['jpg', 'jpeg', 'png', 'webp', 'bmp'];
const kRestoreExts = ['zip', 'pdf', ...kImageExts];

/// Trạng thái màn hình chính. Luồng một chiều: UI gọi hàm -> Repository ->
/// cập nhật state -> UI vẽ lại.
class HomeViewModel extends ChangeNotifier {
  HomeViewModel(this._repo);
  final DocRepository _repo;

  List<ScanDoc> docs = const [];
  List<String> folders = const [];
  String? folder; // null = tất cả
  bool loading = true;
  String query = '';
  String? error;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void consumeError() => error = null;

  Future<void> load() async {
    try {
      folders = await _repo.folders();
      if (folder != null && !folders.contains(folder)) folder = null;
      docs = await _repo.listDocs(query: query, folder: folder);
    } catch (e) {
      error = 'Không tải được danh sách: $e';
    }
    loading = false;
    _notify();
  }

  Future<void> setQuery(String q) async {
    query = q;
    await load();
  }

  Future<void> selectFolder(String? name) async {
    folder = name;
    await load();
  }

  Future<void> moveToFolder(ScanDoc d, String? name) async {
    await _repo.setFolder(d.id, name);
    await load();
  }

  Future<int?> createFromScan(List<String> paths) async {
    try {
      final id = await _repo.createDoc(paths, folder: folder);
      await load();
      return id;
    } catch (e) {
      error = 'Không lưu được tài liệu: $e';
      _notify();
      return null;
    }
  }

  /// Nhập ảnh có sẵn trong máy thành một tài liệu mới.
  Future<int?> importImages(List<String> paths) => createFromScan(paths);

  /// Nhập một file PDF có sẵn: mỗi trang PDF thành một trang ảnh.
  Future<int?> importPdf(String path) async {
    try {
      final id = await _pdfToDoc(path);
      await load();
      return id;
    } catch (e) {
      error = 'Không nhập được PDF: $e';
      _notify();
      return null;
    }
  }

  Future<int> _pdfToDoc(String path) async {
    final pages = await pdfToImages(path);
    try {
      if (pages.isEmpty) throw Exception('file PDF không có trang nào');
      return await _repo.createDoc(pages,
          title: p.basenameWithoutExtension(path), folder: folder);
    } finally {
      for (final f in pages) {
        try {
          await File(f).delete();
        } catch (_) {}
      }
    }
  }

  /// Khôi phục từ các file đã chọn: bản sao lưu (.zip), PDF hoặc ảnh.
  /// - mỗi .zip: thêm các tài liệu bên trong
  /// - mỗi .pdf: thành một tài liệu
  /// - các ảnh: gộp thành một tài liệu
  /// Trả về câu thông báo kết quả để hiển thị.
  Future<String> restoreFiles(List<String> paths) async {
    String ext(String f) => p.extension(f).replaceFirst('.', '').toLowerCase();
    var docs = 0;
    final failed = <String>[];

    for (final f in paths.where((f) => ext(f) == 'zip')) {
      try {
        docs += await _repo.importBackup(f);
      } catch (_) {
        failed.add(p.basename(f));
      }
    }
    for (final f in paths.where((f) => ext(f) == 'pdf')) {
      try {
        await _pdfToDoc(f);
        docs++;
      } catch (_) {
        failed.add(p.basename(f));
      }
    }
    final images = paths.where((f) => kImageExts.contains(ext(f))).toList();
    if (images.isNotEmpty) {
      try {
        await _repo.createDoc(images, folder: folder);
        docs++;
      } catch (_) {
        failed.add('${images.length} ảnh');
      }
    }
    await load();

    if (docs == 0 && failed.isEmpty) return 'Không có file nào phù hợp';
    final ok = docs == 0 ? '' : 'Đã khôi phục $docs tài liệu';
    final bad = failed.isEmpty ? '' : 'Không đọc được: ${failed.join(', ')}';
    return [ok, bad].where((s) => s.isNotEmpty).join('. ');
  }

  Future<int?> createIdCard(String front, String back) async {
    try {
      final id = await _repo.createIdCardDoc(front, back, folder: folder);
      await load();
      return id;
    } catch (e) {
      error = 'Không tạo được thẻ ID: $e';
      _notify();
      return null;
    }
  }

  Future<void> rename(ScanDoc d, String title) async {
    await _repo.rename(d.id, title);
    await load();
  }

  Future<void> trash(ScanDoc d) async {
    await _repo.trash(d.id);
    await load();
  }

  Future<void> undoTrash(int id) async {
    await _repo.restore(id);
    await load();
  }
}
