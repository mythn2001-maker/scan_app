import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../models/scan_doc.dart';
import '../services/image_jobs.dart';
import 'app_database.dart';

/// Nguồn dữ liệu duy nhất (SSOT): chỉ lớp này được đọc/ghi DB và file ảnh.
/// Giao diện chỉ gọi qua ViewModel -> Repository.
class DocRepository {
  DocRepository(this._adb);

  final AppDatabase _adb;
  Database get _db => _adb.db;
  AppDatabase get adb => _adb;
  Future<void> purge(int docId) => _purge(docId);

  File _file(String rel) => File(p.join(_adb.root.path, rel));
  Directory _docDir(int id) => Directory(p.join(_adb.root.path, 'd$id'));

  static String _stamp() => DateTime.now().microsecondsSinceEpoch.toString();

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String defaultTitle(DateTime t) =>
      'Tài liệu ${t.year}-${_two(t.month)}-${_two(t.day)} '
      '${_two(t.hour)}:${_two(t.minute)}';

  // ---------------------------------------------------------------- đọc

  Future<List<ScanDoc>> listDocs({String query = '', String? folder}) async {
    final rows = await _db.rawQuery('''
      SELECT d.*,
        (SELECT COUNT(*) FROM pages p WHERE p.doc_id = d.id) AS page_count,
        (SELECT view_path FROM pages p WHERE p.doc_id = d.id
           ORDER BY position LIMIT 1) AS cover
      FROM docs d
      WHERE d.deleted_at IS NULL AND d.title LIKE ?
        ${folder == null ? '' : 'AND d.folder = ?'}
      ORDER BY d.created_at DESC, d.id DESC
    ''', ['%${query.trim()}%', if (folder != null) folder]);
    return rows.map(_docFrom).toList();
  }

  Future<ScanDoc?> getDoc(int id) async {
    final rows = await _db.rawQuery('''
      SELECT d.*,
        (SELECT COUNT(*) FROM pages p WHERE p.doc_id = d.id) AS page_count,
        (SELECT view_path FROM pages p WHERE p.doc_id = d.id
           ORDER BY position LIMIT 1) AS cover
      FROM docs d WHERE d.id = ?
    ''', [id]);
    return rows.isEmpty ? null : _docFrom(rows.first);
  }

  Future<List<PageItem>> pagesOf(int docId) async {
    final rows = await _db.query('pages',
        where: 'doc_id = ?', whereArgs: [docId], orderBy: 'position, id');
    final ovRows = await _db.rawQuery(
        'SELECT * FROM overlays WHERE page_id IN '
        '(SELECT id FROM pages WHERE doc_id = ?) ORDER BY id',
        [docId]);
    final byPage = <int, List<OverlayItem>>{};
    for (final r in ovRows) {
      final o = _overlayFrom(r);
      (byPage[o.pageId] ??= []).add(o);
    }
    return rows.map((r) => _pageFrom(r, byPage[r['id'] as int] ?? const [])).toList();
  }

  OverlayItem _overlayFrom(Map<String, Object?> m) {
    final rel = m['path'] as String;
    return OverlayItem(
      id: m['id'] as int,
      pageId: m['page_id'] as int,
      rel: rel,
      file: _file(rel),
      aspect: (m['aspect'] as num).toDouble(),
      x: (m['x'] as num).toDouble(),
      y: (m['y'] as num).toDouble(),
      w: (m['w'] as num).toDouble(),
    );
  }

  ScanDoc _docFrom(Map<String, Object?> m) {
    final cover = m['cover'] as String?;
    return ScanDoc(
      id: m['id'] as int,
      title: m['title'] as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      filter: DocFilterX.fromIndex(m['filter'] as int),
      pageCount: (m['page_count'] as int?) ?? 0,
      cover: cover == null ? null : _file(cover),
      folder: m['folder'] as String?,
    );
  }

  PageItem _pageFrom(Map<String, Object?> m, List<OverlayItem> overlays) {
    final o = m['orig_path'] as String;
    final v = m['view_path'] as String;
    final sx = m['sig_x'] as num?;
    final sy = m['sig_y'] as num?;
    final sw = m['sig_w'] as num?;
    return PageItem(
      id: m['id'] as int,
      docId: m['doc_id'] as int,
      position: m['position'] as int,
      rotation: m['rotation'] as int,
      origRel: o,
      viewRel: v,
      origFile: _file(o),
      viewFile: _file(v),
      sig: (sx == null || sy == null || sw == null)
          ? null
          : SigPlacement(sx.toDouble(), sy.toDouble(), sw.toDouble()),
      overlays: overlays,
    );
  }

  // ---------------------------------------------------------------- tạo

  Future<int> createDoc(List<String> imagePaths,
      {String? title, String? folder}) async {
    final now = DateTime.now();
    final id = await _db.insert('docs', {
      'title': title ?? defaultTitle(now),
      'created_at': now.millisecondsSinceEpoch,
      'filter': 0,
      'folder': folder,
    });
    try {
      await addPages(id, imagePaths);
    } catch (e) {
      await _purge(id);
      rethrow;
    }
    return id;
  }

  /// Thêm trang vào cuối tài liệu (áp dụng bộ lọc hiện tại của tài liệu).
  Future<void> addPages(int docId, List<String> imagePaths) async {
    final doc = await getDoc(docId);
    if (doc == null) throw Exception('Tài liệu không tồn tại');
    await _docDir(docId).create(recursive: true);

    final maxPos = Sqflite.firstIntValue(await _db.rawQuery(
            'SELECT MAX(position) FROM pages WHERE doc_id = ?', [docId])) ??
        -1;

    for (var i = 0; i < imagePaths.length; i++) {
      final rel = p.join('d$docId', 'o_${_stamp()}_$i.jpg');
      await compute(ingestJob, IngestJob(imagePaths[i], _file(rel).path));
      final pageId = await _db.insert('pages', {
        'doc_id': docId,
        'position': maxPos + 1 + i,
        'orig_path': rel,
        'view_path': rel,
        'rotation': 0,
      });
      if (doc.filter != DocFilter.original) {
        final pg = (await pagesOf(docId)).firstWhere((e) => e.id == pageId);
        await _render(pg, doc.filter, 0);
      }
    }
  }

  // ------------------------------------------------------------ chỉnh sửa

  Future<void> rename(int docId, String title) =>
      _db.update('docs', {'title': title}, where: 'id = ?', whereArgs: [docId]);

  Future<void> setFilter(int docId, DocFilter f) async {
    await _db.update('docs', {'filter': f.index},
        where: 'id = ?', whereArgs: [docId]);
    for (final pg in await pagesOf(docId)) {
      await _render(pg, f, pg.rotation);
    }
  }

  Future<void> rotatePage(PageItem pg, DocFilter f) async {
    // Xoay xong thì vị trí chữ ký cũ không còn đúng -> gỡ chữ ký của trang.
    await clearSignature(pg.id);
    await clearOverlays(pg.id);
    await _render(pg, f, (pg.rotation + 90) % 360);
  }

  Future<void> deletePage(PageItem pg) async {
    await clearOverlays(pg.id);
    await _db.delete('pages', where: 'id = ?', whereArgs: [pg.id]);
    await _safeDelete(pg.origFile);
    if (pg.viewRel != pg.origRel) await _safeDelete(pg.viewFile);
    final left = await pagesOf(pg.docId);
    await reorder(pg.docId, left.map((e) => e.id).toList());
  }

  Future<void> reorder(int docId, List<int> orderedPageIds) async {
    final batch = _db.batch();
    for (var i = 0; i < orderedPageIds.length; i++) {
      batch.update('pages', {'position': i},
          where: 'id = ? AND doc_id = ?', whereArgs: [orderedPageIds[i], docId]);
    }
    await batch.commit(noResult: true);
  }

  /// Tạo bản xem mới (tên file mới => Flutter tự bỏ cache ảnh cũ).
  Future<void> _render(PageItem pg, DocFilter f, int rotation) async {
    String newView;
    if (f == DocFilter.original && rotation == 0) {
      newView = pg.origRel;
    } else {
      newView = p.join('d${pg.docId}', 'v_${pg.id}_${_stamp()}.jpg');
      await compute(renderJob,
          RenderJob(pg.origFile.path, _file(newView).path, rotation, f.index));
    }
    await _db.update('pages', {'view_path': newView, 'rotation': rotation},
        where: 'id = ?', whereArgs: [pg.id]);
    if (pg.viewRel != pg.origRel && pg.viewRel != newView) {
      await _safeDelete(pg.viewFile);
    }
  }

  // --------------------------------------------------------- thùng rác

  Future<void> trash(int docId) => _db.update(
      'docs', {'deleted_at': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?', whereArgs: [docId]);

  Future<void> restore(int docId) => _db.update('docs', {'deleted_at': null},
      where: 'id = ?', whereArgs: [docId]);

  /// Xoá hẳn các tài liệu nằm trong thùng rác quá 7 ngày.
  Future<void> purgeOldTrash() async {
    final limit = DateTime.now()
        .subtract(const Duration(days: 7))
        .millisecondsSinceEpoch;
    final rows = await _db.query('docs',
        columns: ['id'],
        where: 'deleted_at IS NOT NULL AND deleted_at < ?',
        whereArgs: [limit]);
    for (final r in rows) {
      await _purge(r['id'] as int);
    }
  }

  Future<void> _purge(int docId) async {
    await _db.delete('docs', where: 'id = ?', whereArgs: [docId]);
    final d = _docDir(docId);
    if (await d.exists()) await d.delete(recursive: true);
  }

  Future<void> _safeDelete(File f) async {
    try {
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  // ------------------------------------------------------- thẻ ID (A4)

  static String _idTitle(DateTime t) =>
      'Thẻ ID ${t.year}-${_two(t.month)}-${_two(t.day)} '
      '${_two(t.hour)}:${_two(t.minute)}';

  Future<int> createIdCardDoc(String frontPath, String backPath,
      {String? folder}) async {
    final tmp = await getTemporaryDirectory();
    final out = p.join(tmp.path, 'idcard_${_stamp()}.jpg');
    await compute(composeIdJob, ComposeIdJob(frontPath, backPath, out));
    final id = await createDoc([out],
        title: _idTitle(DateTime.now()), folder: folder);
    await _safeDelete(File(out));
    return id;
  }

  // ---------------------------------------------------------- thư mục

  Future<List<String>> folders() async {
    final rows = await _db.rawQuery('''
      SELECT DISTINCT folder FROM docs
      WHERE deleted_at IS NULL AND folder IS NOT NULL AND folder <> ''
      ORDER BY folder COLLATE NOCASE
    ''');
    return rows.map((r) => r['folder'] as String).toList();
  }

  Future<void> setFolder(int docId, String? folder) => _db.update(
      'docs',
      {'folder': (folder == null || folder.trim().isEmpty) ? null : folder.trim()},
      where: 'id = ?',
      whereArgs: [docId]);

  // ---------------------------------------------------------- chữ ký

  /// Mỗi lần vẽ lại chữ ký dùng tên file mới để Flutter không giữ ảnh cũ trong cache.
  Future<File?> _latestSigFile() async {
    final files = _adb.root
        .listSync()
        .whereType<File>()
        .where((f) {
          final n = p.basename(f.path);
          return n.startsWith('sig_') && n.endsWith('.png');
        })
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    return files.isEmpty ? null : files.last;
  }

  Future<Signature?> signature() async {
    final f = await _latestSigFile();
    if (f == null) return null;
    // Đọc kích thước từ phần đầu PNG (IHDR): byte 16..23.
    final head = await f.openRead(0, 24).expand((e) => e).toList();
    if (head.length < 24) return null;
    final b = ByteData.sublistView(Uint8List.fromList(head));
    final w = b.getUint32(16), h = b.getUint32(20);
    if (w == 0 || h == 0) return null;
    return Signature(f, w / h);
  }

  Future<void> saveSignature(Uint8List png) async {
    await deleteSignature();
    await File(p.join(_adb.root.path, 'sig_${_stamp()}.png')).writeAsBytes(png);
  }

  Future<void> deleteSignature() async {
    for (final f in _adb.root.listSync().whereType<File>()) {
      final n = p.basename(f.path);
      if (n.startsWith('sig_') && n.endsWith('.png')) await _safeDelete(f);
    }
  }

  Future<void> setSignature(int pageId, SigPlacement s) => _db.update(
      'pages', {'sig_x': s.x, 'sig_y': s.y, 'sig_w': s.w},
      where: 'id = ?', whereArgs: [pageId]);

  Future<void> clearSignature(int pageId) => _db.update(
      'pages', {'sig_x': null, 'sig_y': null, 'sig_w': null},
      where: 'id = ?', whereArgs: [pageId]);

  /// Tạo ảnh JPG đã dán chữ ký và hình chèn (nếu có) để chia sẻ. Trả về file tạm.
  Future<File> bakedImage(PageItem pg, Signature? sig) async {
    final s = sig == null ? null : pg.sig;
    if (s == null && pg.overlays.isEmpty) return pg.viewFile;
    final tmp = await getTemporaryDirectory();
    final out = p.join(tmp.path, 'share_${pg.id}_${_stamp()}.jpg');
    await compute(
        bakeJob,
        BakeJob(
          pg.viewFile.path,
          out,
          sigPath: s == null ? null : sig!.file.path,
          sx: s?.x,
          sy: s?.y,
          sw: s?.w,
          overlays: [
            for (final o in pg.overlays) BakeOverlay(o.file.path, o.x, o.y, o.w),
          ],
        ));
    return File(out);
  }

  // ------------------------------------------------- hình chèn (logo, dấu)

  /// Xoá file hình nếu không còn dòng nào dùng (hình có thể dùng chung nhiều trang).
  Future<void> _dropOverlayFileIfUnused(String rel) async {
    final n = Sqflite.firstIntValue(await _db
            .rawQuery('SELECT COUNT(*) FROM overlays WHERE path = ?', [rel])) ??
        0;
    if (n == 0) await _safeDelete(_file(rel));
  }

  Future<void> clearOverlays(int pageId) async {
    final rows = await _db
        .query('overlays', where: 'page_id = ?', whereArgs: [pageId]);
    await _db.delete('overlays', where: 'page_id = ?', whereArgs: [pageId]);
    for (final r in rows) {
      await _dropOverlayFileIfUnused(r['path'] as String);
    }
  }

  /// Lưu toàn bộ danh sách hình của một trang: hình không còn trong
  /// [drafts] bị xoá, hình có [OverlayDraft.id] được cập nhật, còn lại thêm mới.
  Future<void> saveOverlays(PageItem pg, List<OverlayDraft> drafts) async {
    final keep = drafts.map((d) => d.id).whereType<int>().toSet();
    for (final o in pg.overlays.where((o) => !keep.contains(o.id))) {
      await _db.delete('overlays', where: 'id = ?', whereArgs: [o.id]);
      await _dropOverlayFileIfUnused(o.rel);
    }
    await _docDir(pg.docId).create(recursive: true);
    for (var i = 0; i < drafts.length; i++) {
      final d = drafts[i];
      String? rel;
      if (d.newFile != null) {
        rel = p.join('d${pg.docId}', 'ov_${_stamp()}_$i.png');
        await File(d.newFile!).copy(_file(rel).path);
      }
      if (d.id == null) {
        await _db.insert('overlays', {
          'page_id': pg.id,
          'path': rel!,
          'x': d.x,
          'y': d.y,
          'w': d.w,
          'aspect': d.aspect,
        });
      } else {
        await _db.update(
            'overlays',
            {
              if (rel != null) 'path': rel,
              'x': d.x,
              'y': d.y,
              'w': d.w,
              'aspect': d.aspect,
            },
            where: 'id = ?',
            whereArgs: [d.id]);
        if (rel != null) {
          final old = pg.overlays.where((o) => o.id == d.id);
          if (old.isNotEmpty) await _dropOverlayFileIfUnused(old.first.rel);
        }
      }
    }
  }

  /// Chép các hình của trang [fromPageId] sang mọi trang còn lại trong tài liệu
  /// (thay thế hình đang có ở các trang đó). Các trang dùng chung một file hình.
  Future<void> copyOverlaysToOthers(int fromPageId, List<int> otherPageIds) async {
    final src = await _db
        .query('overlays', where: 'page_id = ?', whereArgs: [fromPageId]);
    for (final pid in otherPageIds) {
      if (pid == fromPageId) continue;
      await clearOverlays(pid);
      for (final r in src) {
        await _db.insert('overlays', {
          'page_id': pid,
          'path': r['path'],
          'x': r['x'],
          'y': r['y'],
          'w': r['w'],
          'aspect': r['aspect'],
        });
      }
    }
  }
}
