import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Mở cơ sở dữ liệu SQLite + thư mục chứa ảnh.
/// Đường dẫn trong DB luôn là đường dẫn TƯƠNG ĐỐI so với [root]
/// (iOS có thể đổi thư mục gốc của app giữa các lần cập nhật).
class AppDatabase {
  AppDatabase._(this.db, this.root);

  final Database db;
  final Directory root;

  static Future<AppDatabase> open() async {
    final base = await getApplicationDocumentsDirectory();
    final root = Directory(p.join(base.path, 'scan_v2'));
    await root.create(recursive: true);

    final db = await openDatabase(
      p.join(base.path, 'scan_v2.db'),
      version: 3,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE docs(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            filter INTEGER NOT NULL DEFAULT 0,
            deleted_at INTEGER,
            folder TEXT
          )''');
        await db.execute('''
          CREATE TABLE pages(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            doc_id INTEGER NOT NULL REFERENCES docs(id) ON DELETE CASCADE,
            position INTEGER NOT NULL,
            orig_path TEXT NOT NULL,
            view_path TEXT NOT NULL,
            rotation INTEGER NOT NULL DEFAULT 0,
            sig_x REAL,
            sig_y REAL,
            sig_w REAL
          )''');
        await db.execute('CREATE INDEX idx_pages_doc ON pages(doc_id, position)');
        await _createOverlays(db);
      },
      onUpgrade: (db, oldV, newV) async {
        if (oldV < 2) {
          await db.execute('ALTER TABLE docs ADD COLUMN folder TEXT');
          await db.execute('ALTER TABLE pages ADD COLUMN sig_x REAL');
          await db.execute('ALTER TABLE pages ADD COLUMN sig_y REAL');
          await db.execute('ALTER TABLE pages ADD COLUMN sig_w REAL');
        }
        if (oldV < 3) await _createOverlays(db);
      },
    );
    return AppDatabase._(db, root);
  }

  /// Hình chèn (logo, dấu mộc...) theo từng trang; xoá trang thì xoá luôn hình.
  static Future<void> _createOverlays(Database db) async {
    await db.execute('''
      CREATE TABLE overlays(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        page_id INTEGER NOT NULL REFERENCES pages(id) ON DELETE CASCADE,
        path TEXT NOT NULL,
        x REAL NOT NULL,
        y REAL NOT NULL,
        w REAL NOT NULL,
        aspect REAL NOT NULL
      )''');
    await db.execute('CREATE INDEX idx_overlays_page ON overlays(page_id)');
  }
}
