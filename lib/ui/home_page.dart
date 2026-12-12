import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../data/library.dart';
import '../models/scan_doc.dart';
import '../state/app_scope.dart';
import '../state/home_view_model.dart';
import 'common.dart';
import 'doc_page.dart';
import 'trash_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final HomeViewModel vm;
  bool _inited = false;
  bool _searching = false;
  final Set<int> _sel = {};

  void _toggle(int id) =>
      setState(() => _sel.contains(id) ? _sel.remove(id) : _sel.add(id));

  Future<void> _merge() async {
    final ids = _sel.toList();
    final name = await promptText(context,
        title: 'Tên tài liệu gộp', initial: 'Tài liệu gộp');
    if (name == null || name.isEmpty || !mounted) return;
    final repo = AppScope.of(context).repo;
    try {
      await withProgress(context, () => repo.merge(ids, name));
      if (!mounted) return;
      setState(_sel.clear);
      await vm.load();
      if (mounted) toast(context, 'Đã gộp. Mở tài liệu mới để Xuất PDF.');
    } catch (e) {
      if (mounted) toast(context, 'Không gộp được: $e');
    }
  }

  Future<void> _menu(String v) async {
    final repo = AppScope.of(context).repo;
    try {
      if (v == 'trash') {
        await Navigator.push(context,
            MaterialPageRoute(builder: (_) => TrashPage(repo: repo)));
      } else if (v == 'backup') {
        final file = await withProgress(context, repo.backup);
        await Share.shareXFiles([XFile(file.path)]);
        return;
      } else {
        // Chọn được cả bản sao lưu (.zip), file PDF và ảnh đã lưu trong máy.
        final r = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: kRestoreExts,
          allowMultiple: true,
        );
        final paths = r?.files.map((f) => f.path).whereType<String>().toList();
        if (paths == null || paths.isEmpty || !mounted) return;
        final msg = await withProgress(context, () => vm.restoreFiles(paths));
        if (mounted) toast(context, msg);
      }
      await vm.load();
    } catch (e) {
      if (mounted) toast(context, 'Lỗi: $e');
    }
  }

  Future<void> _trashSelected() async {
    final docs = vm.docs.where((d) => _sel.contains(d.id)).toList();
    setState(_sel.clear);
    for (final d in docs) {
      await vm.trash(d);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text('Đã xoá ${docs.length} tài liệu'),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: 'Hoàn tác',
          onPressed: () async {
            for (final d in docs) {
              await vm.undoTrash(d.id);
            }
          },
        ),
      ));
  }
  final _search = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_inited) return;
    _inited = true;
    vm = HomeViewModel(AppScope.of(context).repo)..addListener(_onVm);
    vm.load();
  }

  @override
  void dispose() {
    vm.removeListener(_onVm);
    vm.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onVm() {
    final e = vm.error;
    if (e != null && mounted) {
      vm.consumeError();
      toast(context, e);
    }
  }

  Future<void> _open(int docId) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DocPage(docId: docId)),
    );
    vm.load();
  }

  Future<List<String>?> _pick(int pages) async {
    try {
      final r = await CunningDocumentScanner.getPictures(
        noOfPages: pages,
        isGalleryImportAllowed: true,
      );
      return (r == null || r.isEmpty) ? null : r;
    } catch (e) {
      if (mounted) toast(context, 'Không mở được máy quét: $e');
      return null;
    }
  }

  Future<void> _scan() async {
    final paths = await _pick(20);
    if (paths == null || !mounted) return;
    final id = await withProgress(context, () => vm.createFromScan(paths));
    if (id != null && mounted) _open(id);
  }

  /// Nhập một hoặc nhiều ảnh có sẵn trong thư mục/thư viện của điện thoại.
  Future<void> _importImages() async {
    try {
      final r = await FilePicker.platform
          .pickFiles(type: FileType.image, allowMultiple: true);
      final paths = r?.files.map((f) => f.path).whereType<String>().toList();
      if (paths == null || paths.isEmpty || !mounted) return;
      final id = await withProgress(context, () => vm.importImages(paths));
      if (id != null && mounted) _open(id);
    } catch (e) {
      if (mounted) toast(context, 'Không nhập được ảnh: $e');
    }
  }

  /// Nhập một file PDF có sẵn trong máy.
  Future<void> _importPdf() async {
    try {
      final r = await FilePicker.platform
          .pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
      final path = r?.files.single.path;
      if (path == null || !mounted) return;
      final id = await withProgress(context, () => vm.importPdf(path));
      if (id != null && mounted) _open(id);
    } catch (e) {
      if (mounted) toast(context, 'Không nhập được PDF: $e');
    }
  }

  Future<String?> _scanSide(String side) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Quét $side của thẻ'),
        content: const Text('Đặt thẻ trên nền tối, đủ sáng, không bị loá.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Huỷ')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Quét')),
        ],
      ),
    );
    if (ok != true) return null;
    final r = await _pick(1);
    return r?.first;
  }

  Future<void> _scanId() async {
    final front = await _scanSide('mặt trước');
    if (front == null || !mounted) return;
    final back = await _scanSide('mặt sau');
    if (back == null || !mounted) return;
    final id = await withProgress(context, () => vm.createIdCard(front, back));
    if (id != null && mounted) _open(id);
  }

  Future<void> _rename(ScanDoc d) async {
    final name = await promptText(context, title: 'Đổi tên', initial: d.title);
    if (name == null || name.isEmpty) return;
    await vm.rename(d, name);
  }

  Future<void> _moveFolder(ScanDoc d) async {
    const newKey = '\u0001new';
    const noneKey = '\u0001none';
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Chuyển vào thư mục')),
            for (final n in vm.folders)
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(n),
                trailing: n == d.folder ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(ctx, n),
              ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('Thư mục mới...'),
              onTap: () => Navigator.pop(ctx, newKey),
            ),
            if (d.folder != null)
              ListTile(
                leading: const Icon(Icons.folder_off_outlined),
                title: const Text('Bỏ khỏi thư mục'),
                onTap: () => Navigator.pop(ctx, noneKey),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == noneKey) {
      await vm.moveToFolder(d, null);
    } else if (choice == newKey) {
      final name =
          await promptText(context, title: 'Tên thư mục mới', initial: '');
      if (name == null || name.isEmpty) return;
      await vm.moveToFolder(d, name);
    } else {
      await vm.moveToFolder(d, choice);
    }
  }

  Future<void> _trash(ScanDoc d) async {
    await vm.trash(d);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text('Đã xoá "${d.title}"'),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(label: 'Hoàn tác', onPressed: () => vm.undoTrash(d.id)),
      ));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _sel.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_sel.clear);
      },
      child: Scaffold(
      appBar: _sel.isNotEmpty
          ? AppBar(
              leading: IconButton(
                tooltip: 'Bỏ chọn',
                icon: const Icon(Icons.close),
                onPressed: () => setState(_sel.clear),
              ),
              title: Text('Đã chọn ${_sel.length}'),
              actions: [
                IconButton(
                  tooltip: 'Chọn tất cả',
                  icon: const Icon(Icons.select_all),
                  onPressed: () =>
                      setState(() => _sel.addAll(vm.docs.map((d) => d.id))),
                ),
                if (_sel.length > 1)
                  IconButton(
                    tooltip: 'Gộp',
                    icon: const Icon(Icons.merge),
                    onPressed: _merge,
                  ),
                IconButton(
                  tooltip: 'Xoá',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _trashSelected,
                ),
              ],
            )
          : AppBar(
        title: _searching
            ? TextField(
                controller: _search,
                autofocus: true,
                decoration: const InputDecoration(
                    hintText: 'Tìm tài liệu...', border: InputBorder.none),
                onChanged: (q) {
                  setState(_sel.clear);
                  vm.setQuery(q);
                },
              )
            : const Text('Scan tài liệu'),
        actions: [
          IconButton(
            tooltip: _searching ? 'Đóng tìm kiếm' : 'Tìm kiếm',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                _sel.clear();
                _searching = !_searching;
              });
              if (!_searching) {
                _search.clear();
                vm.setQuery('');
              }
            },
          ),
          PopupMenuButton<String>(
            onSelected: _menu,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'trash', child: Text('Thùng rác')),
              PopupMenuItem(value: 'backup', child: Text('Sao lưu')),
              PopupMenuItem(value: 'restore', child: Text('Khôi phục từ file')),
            ],
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: vm,
        builder: (context, _) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.add_photo_alternate_outlined,
                      label: 'Nhập ảnh',
                      onTap: _importImages,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.picture_as_pdf_outlined,
                      label: 'Nhập PDF',
                      onTap: _importPdf,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _QuickAction(
                      icon: Icons.badge_outlined,
                      label: 'Thẻ ID / CCCD',
                      onTap: _scanId,
                    ),
                  ),
                ],
              ),
            ),
            if (vm.folders.isNotEmpty)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: const Text('Tất cả'),
                        selected: vm.folder == null,
                        onSelected: (_) {
                          setState(_sel.clear);
                          vm.selectFolder(null);
                        },
                      ),
                    ),
                    for (final n in vm.folders)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(n),
                          selected: vm.folder == n,
                          onSelected: (_) {
                            setState(_sel.clear);
                            vm.selectFolder(n);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(child: _body()),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _scan,
        icon: const Icon(Icons.document_scanner),
        label: const Text('Quét'),
      ),
    ));
  }

  Widget _body() {
    if (vm.loading) return const Center(child: CircularProgressIndicator());
    if (vm.docs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.document_scanner_outlined, size: 72),
              const SizedBox(height: 12),
              Text(
                vm.query.isEmpty
                    ? 'Chưa có tài liệu nào.\nBấm "Quét" hoặc nhập ảnh/PDF để bắt đầu.'
                    : 'Không tìm thấy tài liệu phù hợp.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.72,
      ),
      itemCount: vm.docs.length,
      itemBuilder: (_, i) => _tile(vm.docs[i]),
    );
  }

  Widget _tile(ScanDoc d) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _sel.isEmpty ? _open(d.id) : _toggle(d.id),
        onLongPress: () => _toggle(d.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: d.cover == null
                  ? const Icon(Icons.description_outlined, size: 48)
                  : Image.file(d.cover!,
                      fit: BoxFit.cover,
                      cacheWidth: 400,
                      gaplessPlayback: true,
                      errorBuilder: (_, __, ___) =>
                          const Icon(Icons.broken_image_outlined, size: 48)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 0, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(d.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                            '${d.pageCount} trang · ${fmtDate(d.createdAt)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (_sel.isNotEmpty)
                    Checkbox(
                      value: _sel.contains(d.id),
                      onChanged: (_) => _toggle(d.id),
                    )
                  else
                    PopupMenuButton<String>(
                    onSelected: (v) {
                      switch (v) {
                        case 'rename':
                          _rename(d);
                        case 'folder':
                          _moveFolder(d);
                        default:
                          _trash(d);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'rename', child: Text('Đổi tên')),
                      PopupMenuItem(value: 'folder', child: Text('Thư mục')),
                      PopupMenuItem(value: 'delete', child: Text('Xoá')),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nút lối tắt ở đầu trang chủ: biểu tượng trên, chữ dưới, 3 nút đều nhau.
class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.secondaryContainer,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 24, color: cs.onSecondaryContainer),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: cs.onSecondaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
