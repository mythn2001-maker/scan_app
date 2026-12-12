import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import '../data/doc_repository.dart';
import '../data/library.dart';
import '../data/settings_store.dart';
import '../models/scan_doc.dart';
import '../services/ocr_service.dart';
import '../services/pdf_exporter.dart';

/// Trạng thái màn hình chi tiết tài liệu.
class DocViewModel extends ChangeNotifier {
  DocViewModel(this._repo, this._settings, this.docId);

  final DocRepository _repo;
  final SettingsStore _settings;
  final int docId;

  ScanDoc? doc;
  List<PageItem> pages = const [];
  Signature? signature;
  bool busy = false;
  String? error;
  bool _disposed = false;

  PdfQuality get pdfQuality => _settings.pdfQuality;
  bool get searchablePdf => _settings.searchablePdf;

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
    doc = await _repo.getDoc(docId);
    pages = await _repo.pagesOf(docId);
    signature = await _repo.signature();
    _notify();
  }

  /// Chạy một tác vụ nặng: bật cờ busy, bắt lỗi, nạp lại dữ liệu.
  Future<R?> _guard<R>(Future<R> Function() job, {bool reload = true}) async {
    busy = true;
    error = null;
    _notify();
    try {
      return await job();
    } catch (e) {
      error = 'Lỗi: $e';
      return null;
    } finally {
      busy = false;
      if (reload && !_disposed) {
        try {
          await load();
        } catch (_) {}
      }
      _notify();
    }
  }

  Future<void> rename(String title) => _guard(() => _repo.rename(docId, title));

  Future<void> setFilter(DocFilter f) => _guard(() => _repo.setFilter(docId, f));

  Future<void> rotate(PageItem pg) =>
      _guard(() => _repo.rotatePage(pg, doc?.filter ?? DocFilter.original));

  Future<void> deletePage(PageItem pg) async {
    if (pages.length <= 1) {
      error = 'Tài liệu cần ít nhất 1 trang. Hãy xoá cả tài liệu ở màn hình chính.';
      _notify();
      return;
    }
    await _guard(() => _repo.deletePage(pg));
  }

  /// Cập nhật ngay trên giao diện rồi mới ghi DB để kéo thả mượt.
  Future<void> reorder(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex -= 1;
    final list = [...pages];
    list.insert(newIndex, list.removeAt(oldIndex));
    pages = list;
    _notify();
    await _repo.reorder(docId, list.map((e) => e.id).toList());
  }

  Future<void> addPages(List<String> paths) =>
      _guard(() => _repo.addPages(docId, paths));

  Future<bool> split(Set<int> pageIds) async {
    await _guard(() => _repo.split(docId, pageIds, '${doc?.title} (tách)'));
    return error == null;
  }

  // ----------------------------------------------------------- chữ ký

  Future<void> saveSignature(Uint8List png) =>
      _guard(() => _repo.saveSignature(png));

  Future<void> deleteSignature() => _guard(() async {
        await _repo.deleteSignature();
        for (final pg in pages) {
          await _repo.clearSignature(pg.id);
        }
      });

  Future<void> placeSignature(PageItem pg, SigPlacement s) =>
      _guard(() => _repo.setSignature(pg.id, s));

  Future<void> removeSignature(PageItem pg) =>
      _guard(() => _repo.clearSignature(pg.id));

  // ------------------------------------------- hình chèn (logo, dấu mộc)

  /// Lưu danh sách hình của trang; [applyToAll] chép sang mọi trang khác.
  Future<void> saveOverlays(PageItem pg, List<OverlayDraft> drafts,
          {bool applyToAll = false}) =>
      _guard(() async {
        await _repo.saveOverlays(pg, drafts);
        if (applyToAll) {
          await _repo.copyOverlaysToOthers(pg.id, [for (final e in pages) e.id]);
        }
      });

  // ------------------------------------------------------------ xuất

  Future<File?> exportPdf(ExportOptions o) => _guard(() async {
        await _settings.saveExport(o.quality, o.searchable);
        return PdfExporter.build(
          title: doc?.title ?? 'scan',
          pages: pages,
          signature: signature,
          options: o,
        );
      }, reload: false);

  /// Ảnh JPG từng trang (đã dán chữ ký nếu có).
  Future<List<File>?> exportImages() => _guard(() async {
        final out = <File>[];
        for (final pg in pages) {
          out.add(await _repo.bakedImage(pg, signature));
        }
        return out;
      }, reload: false);

  Future<String?> ocr() => _guard(
      () => OcrService.recognize(pages.map((e) => e.viewFile).toList()),
      reload: false);
}
