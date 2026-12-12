import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'doc_repository.dart';

/// Thùng rác, gộp/tách và sao lưu.
extension Library on DocRepository {
  String _abs(String rel) => p.join(adb.root.path, rel);

  Future<List<Map<String, Object?>>> trashed() => adb.db.query('docs',
      where: 'deleted_at IS NOT NULL', orderBy: 'deleted_at DESC');

  /// Các dòng trang của tài liệu, mỗi dòng kèm khoá 'overlays' (hình chèn).
  Future<List<Map<String, Object?>>> _rows(int docId) async {
    final pages = await adb.db.query('pages',
        where: 'doc_id = ?', whereArgs: [docId], orderBy: 'position, id');
    final out = <Map<String, Object?>>[];
    for (final r in pages) {
      final ovs = await adb.db.query('overlays',
          where: 'page_id = ?', whereArgs: [r['id']], orderBy: 'id');
      out.add({...r, 'overlays': ovs});
    }
    return out;
  }

  /// Tạo tài liệu mới từ các dòng trang; [bytes] đọc nội dung ảnh theo đường dẫn.
  Future<void> _insert(Map<String, Object?> doc, List<Map<String, Object?>> pages,
      Future<List<int>> Function(String rel) bytes) async {
    final id = await adb.db.insert('docs', {...doc}..remove('id'));
    final copied = <String, String>{}; // hình chèn dùng chung chỉ chép một lần
    try {
      await Directory(_abs('d$id')).create(recursive: true);
      for (var i = 0; i < pages.length; i++) {
        final row = {...pages[i]}..remove('id');
        final ovs = (row.remove('overlays') as List?) ?? const [];
        final orig = row['orig_path'] as String;
        final view = row['view_path'] as String;
        final o = p.join('d$id', 'o_$i.jpg');
        await File(_abs(o)).writeAsBytes(await bytes(orig));
        var v = o;
        if (view != orig) {
          v = p.join('d$id', 'v_$i.jpg');
          await File(_abs(v)).writeAsBytes(await bytes(view));
        }
        row.addAll(
            {'doc_id': id, 'position': i, 'orig_path': o, 'view_path': v});
        final pageId = await adb.db.insert('pages', row);
        for (final raw in ovs) {
          final ov = Map<String, Object?>.from(raw as Map);
          final src = ov['path'] as String;
          var dst = copied[src];
          if (dst == null) {
            dst = p.join('d$id', 'ov_${copied.length}.png');
            await File(_abs(dst)).writeAsBytes(await bytes(src));
            copied[src] = dst;
          }
          await adb.db.insert('overlays', {
            'page_id': pageId,
            'path': dst,
            'x': ov['x'],
            'y': ov['y'],
            'w': ov['w'],
            'aspect': ov['aspect'],
          });
        }
      }
    } catch (_) {
      await purge(id);
      rethrow;
    }
  }

  Future<List<int>> _read(String rel) => File(_abs(rel)).readAsBytes();

  Map<String, Object?> _newDoc(String title, Object? filter, Object? folder) => {
        'title': title,
        'created_at': DateTime.now().millisecondsSinceEpoch,
        'filter': filter,
        'folder': folder,
      };

  /// Gộp theo thứ tự đã chọn. Tài liệu gốc được giữ nguyên.
  Future<void> merge(List<int> ids, String title) async {
    final docs =
        await adb.db.query('docs', where: 'id = ?', whereArgs: [ids.first]);
    final pages = [for (final id in ids) ...await _rows(id)];
    await _insert(
        _newDoc(title, docs.first['filter'], docs.first['folder']), pages, _read);
  }

  /// Chép các trang đã chọn thành tài liệu mới.
  Future<void> split(int docId, Set<int> pageIds, String title) async {
    final docs =
        await adb.db.query('docs', where: 'id = ?', whereArgs: [docId]);
    final pages =
        (await _rows(docId)).where((r) => pageIds.contains(r['id'])).toList();
    await _insert(
        _newDoc(title, docs.first['filter'], docs.first['folder']), pages, _read);
  }

  /// Gói mọi tài liệu (trừ thùng rác) và chữ ký vào một file zip.
  Future<File> backup() async {
    final tmp = await getTemporaryDirectory();
    final day = DateTime.now().toIso8601String().substring(0, 10);
    final out = p.join(tmp.path, 'ScanBackup_$day.zip');
    final docs = await adb.db.query('docs', where: 'deleted_at IS NULL');
    final list = [];
    final files = <String>{};
    for (final d in docs) {
      final pages = await _rows(d['id'] as int);
      for (final r in pages) {
        files.add(r['orig_path'] as String);
        files.add(r['view_path'] as String);
        for (final o in r['overlays'] as List) {
          files.add((o as Map)['path'] as String);
        }
      }
      list.add({'doc': d, 'pages': pages});
    }
    final sig = (await signature())?.file;
    final manifest = File(p.join(tmp.path, 'manifest.json'));
    await manifest.writeAsString(jsonEncode({'version': 1, 'docs': list}));

    final zip = ZipFileEncoder()..create(out);
    await zip.addFile(manifest, 'manifest.json');
    for (final f in files) {
      await zip.addFile(File(_abs(f)), f);
    }
    if (sig != null) await zip.addFile(sig, 'signature.png');
    await zip.close();
    return File(out);
  }

  /// Thêm tài liệu trong bản sao lưu vào app, không ghi đè dữ liệu đang có.
  Future<int> importBackup(String path) async {
    final zip = ZipDecoder().decodeBytes(await File(path).readAsBytes());
    List<int> get(String name) {
      final f = zip.findFile(name);
      if (f == null) throw Exception('File sao lưu thiếu $name');
      return f.content as List<int>;
    }

    final data = jsonDecode(utf8.decode(get('manifest.json')));
    for (final item in data['docs'] as List) {
      await _insert(
        Map<String, Object?>.from(item['doc'] as Map),
        [
          for (final r in item['pages'] as List) Map<String, Object?>.from(r as Map)
        ],
        (rel) async => get(rel),
      );
    }
    if (await signature() == null && zip.findFile('signature.png') != null) {
      await saveSignature(Uint8List.fromList(get('signature.png')));
    }
    return (data['docs'] as List).length;
  }
}
