import 'package:flutter/foundation.dart';
import '../data/doc_repository.dart';
import '../models/scan_doc.dart';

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
