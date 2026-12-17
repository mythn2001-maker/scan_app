import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';
import 'ui.dart';
import 'quote_screen.dart';
import 'manage_screen.dart';
import 'settings_screen.dart';
import 'backup.dart';
import 'workers_screen.dart';
import 'config.dart';
import 'config_screen.dart';
import 'store.dart';
import 'notifier.dart';
import 'reminders.dart';
import 'version.dart';

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Khái toán XD',
        debugShowCheckedModeBanner: false,
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: ThemeData(
            colorSchemeSeed: const Color(0xFF1E3A8A), useMaterial3: true),
        // chừa chỗ cho thanh điều hướng của Android ở mọi màn hình
        builder: (c, child) => ColoredBox(
            color: Theme.of(c).scaffoldBackgroundColor,
            child: SafeArea(top: false, child: child!)),
        home: const ListScreen(),
      );
}

class ListScreen extends StatefulWidget {
  const ListScreen({super.key});
  @override
  State<ListScreen> createState() => _ListState();
}

class _ListState extends State<ListScreen> with WidgetsBindingObserver {
  List<Project> projects = [];
  Company company = Company();
  SharedPreferences? prefs;
  bool loaded = false;
  String? _rawCorrupt; // bản sao dữ liệu thô khi từng đọc lỗi
  Store? store;
  Saver? saver;
  Timer? _remTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _remTimer?.cancel();
    saver?.flush();
    super.dispose();
  }

  // Rời app là ghi ngay phần đang chờ, kẻo bị hệ thống tắt giữa chừng
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) saver?.flush();
  }

  Future<void> _load() async {
    prefs = await SharedPreferences.getInstance();
    final root = await getApplicationDocumentsDirectory();
    final st = Store(Directory('${root.path}/data'));
    store = st;
    saver = Saver(st, onError: (e) => _msg('Không ghi được dữ liệu: $e'));

    // Dữ liệu từ v1.7 trở xuống nằm trong SharedPreferences: chuyển sang file một lần.
    // Khóa cũ được giữ nguyên làm bản dự phòng.
    try {
      final loi = prefs!
          .getKeys()
          .where((k) => k.startsWith('projects_v2_loi_'))
          .toList()
        ..sort();
      await migrateLegacy(st,
          projects: prefs!.getString('projects_v2'),
          company: prefs!.getString('company'),
          corrupt: [
            for (final k in loi)
              if (prefs!.getString(k) != null) prefs!.getString(k)!
          ]);
    } catch (e) {
      _msg('Không chuyển được dữ liệu cũ: $e');
    }

    // Chạy trước mọi thao tác ghi của phiên bản mới. Lỗi thì lần mở sau thử lại.
    try {
      if (await snapshotOnUpdate(st, prefs!.getString('app_version'),
          appVersion, DateTime.now())) {
        await prefs!.setString('app_version', appVersion);
      }
    } catch (e) {
      _msg('Không lưu được bản trước cập nhật: $e');
    }

    var skipped = 0;
    var fromBackup = false;
    final r = await loadProjects(st);
    if (r != null) {
      projects = r.projects;
      skipped = r.skipped;
      fromBackup = r.fromBackup;
      projects.sort((a, b) => b.updated.compareTo(a.updated));
      try {
        if (r.corruptRaw != null) {
          await st.saveCorrupt(r.corruptRaw!, DateTime.now());
        }
        // mỗi ngày tự lưu một bản, giữ 7 bản gần nhất
        if (skipped == 0 && !fromBackup && await st.snapshotDue(DateTime.now())) {
          await st.snapshot('tu-dong', DateTime.now());
        }
      } catch (_) {}
    }
    try {
      _rawCorrupt = await st.latestCorrupt();
    } catch (_) {}
    try {
      final k = prefs!.getString('config');
      if (k != null) cfg.load(jsonDecode(k));
    } catch (_) {}
    try {
      final c = await st.read('company.json');
      if (c != null) company = Company.fromJson(jsonDecode(c));
    } catch (_) {}
    // Dữ liệu đã nằm an toàn trong file (đọc sạch và đã có bản tự lưu) thì
    // xoá bản cũ trong SharedPreferences, tránh giữ hai bản dữ liệu khách hàng
    try {
      final safe = r != null &&
          skipped == 0 &&
          !fromBackup &&
          (await st.listSnapshots()).isNotEmpty;
      final del = legacyKeysToRemove(prefs!.getKeys(),
          projectsSafe: safe, companySafe: await st.exists('company.json'));
      for (final k in del) {
        await prefs!.remove(k);
      }
    } catch (_) {}
    setState(() => loaded = true);
    if (skipped != 0 || fromBackup) _save(); // ghi lại bản sạch
    _syncReminders();
    if (skipped != 0) {
      _msg(skipped < 0
          ? 'Không đọc được danh sách công trình. Bản dữ liệu gốc vẫn được giữ, '
              'hãy chọn Sao lưu > Xuất dữ liệu lỗi.'
          : 'Có $skipped công trình đọc lỗi nên bị bỏ qua. Bản dữ liệu gốc vẫn '
              'được giữ, hãy chọn Sao lưu > Xuất dữ liệu lỗi.');
    } else if (fromBackup) {
      _msg('File dữ liệu chính bị lỗi, đã khôi phục từ bản dự phòng gần nhất.');
    }
  }

  // Ghi có trì hoãn: gõ liên tục chỉ ghi một lần, rời app là ghi ngay
  void _save() {
    saver?.schedule('projects.json',
        () => jsonEncode(projects.map((e) => e.toJson()).toList()));
    _syncReminders();
  }

  // Đặt lại lịch nhắc việc sau mỗi thay đổi (gom lại, chờ vài giây cho đỡ tốn)
  void _syncReminders() {
    _remTimer?.cancel();
    if (!(prefs?.getBool('rem_on') ?? false)) return;
    _remTimer = Timer(const Duration(seconds: 3), _syncNow);
  }

  Future<void> _syncNow() async {
    try {
      await Notifier.sync(planReminders(projects, DateTime.now(),
          hour: prefs?.getInt('rem_hour') ?? 8));
    } catch (_) {}
  }

  // Bật tắt nhắc việc, chọn giờ nhắc, gửi thông báo thử
  Future<void> _reminders() async {
    var on = prefs?.getBool('rem_on') ?? false;
    var hour = prefs?.getInt('rem_hour') ?? 8;
    await showDialog<void>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setS) => AlertDialog(
          title: const Text('Nhắc việc'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Bật nhắc việc'),
                value: on,
                onChanged: (v) async {
                  if (v && !await Notifier.requestPermission()) {
                    _msg('Chưa được cấp quyền thông báo. Hãy bật trong Cài đặt của máy.');
                    return;
                  }
                  on = v;
                  await prefs?.setBool('rem_on', v);
                  if (v) {
                    await _syncNow();
                  } else {
                    _remTimer?.cancel();
                    await Notifier.clear();
                  }
                  setS(() {});
                },
              ),
              Row(children: [
                const Expanded(child: Text('Giờ nhắc')),
                DropdownButton<int>(
                  value: hour,
                  items: [
                    for (var h = 6; h <= 20; h++)
                      DropdownMenuItem(value: h, child: Text('${two(h)}:00')),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    hour = v;
                    await prefs?.setInt('rem_hour', v);
                    if (on) await _syncNow();
                    setS(() {});
                  },
                ),
              ]),
              const SizedBox(height: 8),
              const Text(
                  'App nhắc trước 1 ngày và đúng ngày cho: giai đoạn đến hạn, '
                  'ngày khởi công, ngày hoàn thành dự kiến. Giai đoạn trễ hạn được '
                  'nhắc một lần mỗi khi bạn mở app. Giờ nhắc có thể lệch vài phút.',
                  style: TextStyle(fontSize: 13)),
              TextButton(
                onPressed: () async {
                  try {
                    if (await Notifier.requestPermission()) {
                      await Notifier.showTest();
                    } else {
                      _msg('Chưa được cấp quyền thông báo.');
                    }
                  } catch (e) {
                    _msg('Không gửi được thông báo thử: $e');
                  }
                },
                child: const Text('Gửi thông báo thử'),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Đóng')),
          ],
        ),
      ),
    );
  }

  void _saveCompany() =>
      saver?.schedule('company.json', () => jsonEncode(company.toJson()));

  void _saveConfig() => prefs?.setString('config', jsonEncode(cfg.toJson()));

  // Xem các bản tự lưu trong máy và khôi phục
  Future<void> _snapshots() async {
    final st = store;
    if (st == null) return;
    final list = await st.listSnapshots();
    if (!mounted) return;
    if (list.isEmpty) {
      _msg('Chưa có bản tự lưu nào. App tự lưu mỗi ngày khi bạn mở.');
      return;
    }
    final pick = await showDialog<SnapshotInfo>(
      context: context,
      builder: (d) => SimpleDialog(
        title: const Text('Bản tự lưu trong máy'),
        children: [
          for (final x in list)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(d, x),
              child: Text('${dmyDate(x.time)} ${two(x.time.hour)}:${two(x.time.minute)}'
                  ' · ${x.kind} · ${(x.size / 1024).ceil()} KB'),
            ),
        ],
      ),
    );
    if (pick == null) return;
    final raw = await st.read(pick.path);
    final r = raw == null ? null : parseProjects(raw);
    if (r == null || r.projects.isEmpty) {
      _msg('Bản này không đọc được hoặc không có công trình.');
      return;
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Khôi phục bản tự lưu?'),
        content: Text('Thay ${projects.length} công trình hiện có bằng '
            '${r.projects.length} công trình trong bản này. Dữ liệu hiện tại '
            'được lưu thành một bản "Trước khi khôi phục" nên vẫn lấy lại được. '
            'Ảnh nhật ký không bị ảnh hưởng.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false), child: const Text('Huỷ')),
          FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Khôi phục')),
        ],
      ),
    );
    if (ok != true) return;
    await saver!.flush();
    await st.snapshot('truoc-khoi-phuc', DateTime.now(), keep: 3);
    projects = r.projects;
    projects.sort((a, b) => b.updated.compareTo(a.updated));
    _save();
    await saver!.flush();
    setState(() {});
    _msg('Đã khôi phục ${r.projects.length} công trình');
  }

  Future<void> _backup(String v) async {
    try {
      if (v == 'out') {
        await exportBackup(projects, company);
        return;
      }
      if (v == 'snap') {
        await _snapshots();
        return;
      }
      if (v == 'raw') {
        if (_rawCorrupt != null) await exportRawText(_rawCorrupt!);
        return;
      }
      // pickBackup chỉ đọc và kiểm tra; hợp lệ mới ghi ảnh, danh bạ và gộp công trình
      final r = await pickBackup();
      if (r == null) return;
      await saver!.flush();
      await store!.snapshot('truoc-khoi-phuc', DateTime.now(), keep: 3);
      await applyBackupFiles(r);
      final n = mergeBackup(r, projects, company);
      projects.sort((a, b) => b.updated.compareTo(a.updated));
      _save();
      _saveCompany();
      if (r.config != null && prefs?.getString('config') == null) {
        cfg.load(r.config!);
        _saveConfig();
      }
      setState(() {});
      _msg('Đã khôi phục $n công trình');
    } catch (e) {
      _msg('Không thực hiện được: $e');
    }
  }

  void _msg(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _go(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    projects.sort((a, b) => b.updated.compareTo(a.updated));
    setState(() {});
  }

  Future<void> _new() async {
    final n = await askText(context, 'Công trình mới', 'Tên công trình / khách hàng');
    if (n == null) return;
    final last = projects.isEmpty ? null : projects.first;
    projects.insert(
      0,
      Project(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: n,
        designPrice: last?.designPrice ?? 150000,
        buildPrice: last?.buildPrice ?? 6500000,
      ),
    );
    _save();
    setState(() {});
  }

  Future<void> _rename(Project pr) async {
    final n = await askText(context, 'Đổi tên', 'Tên công trình / khách hàng', pr.name);
    if (n == null) return;
    pr.name = n;
    pr.updated = DateTime.now().millisecondsSinceEpoch;
    _save();
    setState(() {});
  }

  void _duplicate(Project src) {
    final c = Project.fromJson(jsonDecode(jsonEncode(src.toJson())));
    c.id = DateTime.now().microsecondsSinceEpoch.toString();
    c.name = '${src.title} (bản sao)';
    c.updated = DateTime.now().millisecondsSinceEpoch;
    c.receipts.clear();
    c.expenses.clear();
    c.logs.clear();
    // bản sao là công trình mới: đặt lại tiến độ và ngày
    c.start = '';
    c.end = '';
    for (final st in c.stages) {
      st.pct = 0;
      st.start = 0;
      st.end = 0;
    }
    projects.insert(0, c);
    _save();
    setState(() {});
  }

  Future<void> _delete(Project pr) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Xoá "${pr.title}"?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false), child: const Text('Huỷ')),
          FilledButton(
              onPressed: () => Navigator.pop(d, true), child: const Text('Xoá')),
        ],
      ),
    );
    if (ok == true) {
      projects.remove(pr);
      _save();
      setState(() {});
    }
  }

  Widget _btn(IconData icon, String label, VoidCallback onTap) =>
      Expanded(
        child: FilledButton.tonalIcon(
          onPressed: onTap,
          icon: Icon(icon, size: 18),
          label: Text(label),
          style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4)),
        ),
      );

  Widget _card(Project pr) => Card(
        margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Column(children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(pr.title,
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                      '${pr.totalArea.toStringAsFixed(1)} m² · Tiến độ ${pr.progress.round()}%'),
                  Text('Thiết kế: ${money(pr.designPayable)}'),
                  Text('Thi công: ${money(pr.buildPayable)}'),
                  if (pr.overBudget.isNotEmpty)
                    Text('Chi vượt dự toán: ${pr.overBudget.keys.join(', ')}',
                        style: TextStyle(
                            color: Colors.red.shade700,
                            fontWeight: FontWeight.bold,
                            fontSize: 13)),
                ]),
              ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'ren') _rename(pr);
                  if (v == 'dup') _duplicate(pr);
                  if (v == 'del') _delete(pr);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'ren', child: Text('Đổi tên')),
                  PopupMenuItem(value: 'dup', child: Text('Nhân bản')),
                  PopupMenuItem(value: 'del', child: Text('Xoá')),
                ],
              ),
            ]),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(children: [
                _btn(Icons.design_services, 'Thiết kế', () => _go(QuoteScreen(
                    project: pr, design: true, company: company, onSave: _save))),
                const SizedBox(width: 8),
                _btn(Icons.construction, 'Thi công', () => _go(QuoteScreen(
                    project: pr, design: false, company: company, onSave: _save))),
                const SizedBox(width: 8),
                _btn(Icons.assignment, 'Quản lý',
                    () => _go(ManageScreen(project: pr, onSave: _save))),
              ]),
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Khái toán XD'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.backup),
            tooltip: 'Sao lưu',
            enabled: loaded,
            onSelected: _backup,
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'out', child: Text('Xuất file sao lưu')),
              const PopupMenuItem(value: 'in', child: Text('Khôi phục từ file')),
              const PopupMenuItem(
                  value: 'snap', child: Text('Bản tự lưu trong máy')),
              if (_rawCorrupt != null)
                const PopupMenuItem(
                    value: 'raw', child: Text('Xuất dữ liệu lỗi')),
              const PopupMenuItem(
                  enabled: false, child: Text('Phiên bản $appVersion')),
            ],
          ),
          IconButton(
            tooltip: 'Nhắc việc',
            icon: const Icon(Icons.notifications_outlined),
            onPressed: loaded ? _reminders : null,
          ),
          IconButton(
            tooltip: 'Hệ số và đơn giá',
            icon: const Icon(Icons.tune),
            onPressed: loaded
                ? () => _go(ConfigScreen(onSave: _saveConfig))
                : null,
          ),
          IconButton(
            tooltip: 'Danh bạ thợ',
            icon: const Icon(Icons.contacts),
            onPressed: () => _go(const WorkersScreen()),
          ),
          IconButton(
            tooltip: 'Thông tin công ty',
            icon: const Icon(Icons.business),
            onPressed: () =>
                _go(SettingsScreen(company: company, onSave: _saveCompany)),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _new,
        icon: const Icon(Icons.add),
        label: const Text('Công trình mới'),
      ),
      body: !loaded
          ? const Center(child: CircularProgressIndicator())
          : projects.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Chưa có công trình. Bấm "Công trình mới".',
                          textAlign: TextAlign.center),
                      const SizedBox(height: 24),
                      const Text(
                          'Đang dùng bản cũ? Mở bản cũ, chọn Sao lưu > Xuất file '
                          'sao lưu, rồi quay lại đây và chọn file đó.',
                          textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.restore),
                        label: const Text('Chuyển dữ liệu từ bản cũ'),
                        onPressed: () => _backup('in'),
                      ),
                    ]),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.only(top: 6, bottom: 88),
                  children: [for (final pr in projects) _card(pr)],
                ),
    );
  }
}
