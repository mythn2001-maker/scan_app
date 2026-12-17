import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:file_selector/file_selector.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'config.dart';
import 'log_section.dart';
import 'models.dart';

List _workersOf(SharedPreferences prefs) {
  try {
    final w = jsonDecode(prefs.getString('workers') ?? '[]');
    return w is List ? w : [];
  } catch (_) {
    return [];
  }
}

// Sao lưu dạng .zip: data.json + thư mục photos/ (ảnh lưu nguyên dạng nhị phân)
Future<void> exportBackup(List<Project> projects, Company co) async {
  final prefs = await SharedPreferences.getInstance();
  final zip = Archive();
  final seen = <String>{};
  for (final pr in projects) {
    for (final l in pr.logs) {
      if (l.photo.isEmpty || !seen.add(l.photo)) continue;
      final f = await photoFile(l.photo);
      if (await f.exists()) {
        final b = await f.readAsBytes();
        zip.addFile(ArchiveFile('photos/${l.photo}', b.length, b));
      }
    }
  }
  final data = Uint8List.fromList(utf8.encode(jsonEncode({
    'app': 'khaitoanxd',
    'format': 2,
    'workers': _workersOf(prefs),
    'company': co.toJson(),
    'config': cfg.toJson(),
    'projects': projects.map((e) => e.toJson()).toList(),
  })));
  zip.addFile(ArchiveFile('data.json', data.length, data));
  final out = ZipEncoder().encode(zip);
  if (out == null) throw 'không tạo được file sao lưu';
  final d = DateTime.now();
  final name = 'khaitoan-${d.year}${two(d.month)}${two(d.day)}.zip';
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(Uint8List.fromList(out), mimeType: 'application/zip')],
    fileNameOverrides: [name],
  ));
}

// Xuất bản sao dữ liệu thô khi app từng đọc lỗi, để cứu dữ liệu
Future<void> exportRawText(String text) async {
  final bytes = Uint8List.fromList(utf8.encode(text));
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, mimeType: 'application/json')],
    fileNameOverrides: ['khaitoan-du-lieu-loi.json'],
  ));
}

class Backup {
  final List<Project> projects;
  final Company company;
  final Map? config;
  final List workers;
  final Map<String, List<int>> photos;
  Backup(this.projects, this.company, this.config,
      [this.workers = const [], this.photos = const {}]);
}

final _photoName = RegExp(r'^[A-Za-z0-9_.\-]+$');

// Phân tích dữ liệu sao lưu (thuần bộ nhớ, chưa ghi gì ra máy)
Backup parseBackupMap(Map j, [Map<String, List<int>> photos = const {}]) {
  if (j['app'] != 'khaitoanxd') {
    throw 'đây không phải file sao lưu Khái toán XD';
  }
  final list = j['projects'];
  if (list is! List) throw 'file sao lưu thiếu danh sách công trình';
  return Backup(
    [
      for (final e in list)
        if (e is Map) Project.fromJson(e)
    ],
    Company.fromJson(j['company'] is Map ? j['company'] : null),
    j['config'] is Map ? j['config'] : null,
    j['workers'] is List ? j['workers'] : const [],
    photos,
  );
}

// Đọc và kiểm tra toàn bộ file. Bước này KHÔNG ghi gì lên máy.
Future<Backup?> pickBackup() async {
  final f = await openFile();
  if (f == null) return null;
  final bytes = await f.readAsBytes();
  try {
    if (bytes.length > 2 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
      // file .zip (từ v1.7)
      final zip = ZipDecoder().decodeBytes(bytes);
      List<int>? data;
      final photos = <String, List<int>>{};
      for (final e in zip.files) {
        if (!e.isFile) continue;
        final content = e.content as List<int>;
        if (e.name == 'data.json') {
          data = content;
        } else if (e.name.startsWith('photos/')) {
          final n = e.name.substring(7);
          if (_photoName.hasMatch(n)) photos[n] = content;
        }
      }
      if (data == null) throw 'thiếu data.json';
      return parseBackupMap(jsonDecode(utf8.decode(data)) as Map, photos);
    }
    // file .json (bản cũ, ảnh nằm trong JSON dạng base64)
    final j = jsonDecode(utf8.decode(bytes));
    if (j is! Map) throw 'sai định dạng';
    final photos = <String, List<int>>{};
    final raw = j['photos'];
    if (raw is Map) {
      for (final e in raw.entries) {
        final n = '${e.key}'.split('/').last;
        if (e.value is String && _photoName.hasMatch(n)) {
          photos[n] = base64Decode(e.value as String);
        }
      }
    }
    return parseBackupMap(j, photos);
  } on String {
    rethrow;
  } catch (_) {
    throw 'file sao lưu bị hỏng hoặc sai định dạng';
  }
}

// Chỉ gọi sau khi pickBackup thành công: ghi ảnh và gộp danh bạ thợ
Future<void> applyBackupFiles(Backup b) async {
  for (final e in b.photos.entries) {
    await (await photoFile(e.key)).writeAsBytes(e.value);
  }
  if (b.workers.isEmpty) return;
  final prefs = await SharedPreferences.getInstance();
  final workers = <String>{
    for (final w in _workersOf(prefs)) jsonEncode(w),
    for (final w in b.workers) jsonEncode(w),
  };
  await prefs.setString('workers', '[${workers.join(',')}]');
}

// Trùng công trình thì giữ bản mới hơn; trả về số công trình được cập nhật
int mergeBackup(Backup b, List<Project> cur, Company co) {
  var n = 0;
  for (final pr in b.projects) {
    final i = cur.indexWhere((e) => e.id == pr.id);
    if (i < 0) {
      cur.add(pr);
    } else if (pr.updated > cur[i].updated) {
      cur[i] = pr;
    } else {
      continue;
    }
    n++;
  }
  if (co.name.isEmpty && co.logo.isEmpty) {
    co.name = b.company.name;
    co.address = b.company.address;
    co.phone = b.company.phone;
    co.logo = b.company.logo;
  }
  return n;
}
