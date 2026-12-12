import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../models/scan_doc.dart';
import '../state/app_scope.dart';
import '../state/doc_view_model.dart';
import 'common.dart';
import 'export_dialog.dart';
import 'page_canvas.dart';
import 'overlay_page.dart';
import 'page_manager_page.dart';
import 'sign_page.dart';
import 'signature_pad_page.dart';

class DocPage extends StatefulWidget {
  final int docId;
  const DocPage({super.key, required this.docId});

  @override
  State<DocPage> createState() => _DocPageState();
}

class _DocPageState extends State<DocPage> {
  late final DocViewModel vm;
  bool _inited = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_inited) return;
    _inited = true;
    final deps = AppScope.of(context);
    vm = DocViewModel(deps.repo, deps.settings, widget.docId)..addListener(_onVm);
    vm.load();
  }

  @override
  void dispose() {
    vm.removeListener(_onVm);
    vm.dispose();
    super.dispose();
  }

  void _onVm() {
    final e = vm.error;
    if (e != null && mounted) {
      vm.consumeError();
      toast(context, e);
    }
  }

  String get _title => vm.doc?.title ?? '';

  Future<void> _rename() async {
    final name = await promptText(context, title: 'Đổi tên', initial: _title);
    if (name == null || name.isEmpty) return;
    await vm.rename(name);
  }

  Future<void> _filterSheet() async {
    final current = vm.doc?.filter ?? DocFilter.original;
    final f = await showModalBottomSheet<DocFilter>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Bộ lọc', style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 4),
              const Text('Áp dụng cho tất cả trang. Ảnh gốc luôn được giữ lại.'),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final f in DocFilter.values)
                    ChoiceChip(
                      label: Text(f.label),
                      selected: f == current,
                      onSelected: (_) => Navigator.pop(ctx, f),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (f != null && f != current) await vm.setFilter(f);
  }

  Future<void> _exportSheet() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.picture_as_pdf),
              title: const Text('Xuất PDF...'),
              subtitle: const Text('Chất lượng, tìm kiếm được, chữ mờ đóng dấu'),
              onTap: () => Navigator.pop(ctx, 'pdf'),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('Chia sẻ ảnh (JPG)'),
              onTap: () => Navigator.pop(ctx, 'images'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    if (choice == 'images') {
      final files = await vm.exportImages();
      if (files == null || !mounted) return;
      await Share.shareXFiles(files.map((f) => XFile(f.path)).toList(),
          subject: _title);
      return;
    }

    final opt = await showExportDialog(
      context,
      quality: vm.pdfQuality,
      searchable: vm.searchablePdf,
    );
    if (opt == null || !mounted) return;
    final file = await vm.exportPdf(opt);
    if (file == null || !mounted) return;

    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: const Text('Lưu vào máy'),
              onTap: () => Navigator.pop(ctx, 'save'),
            ),
            ListTile(
              leading: const Icon(Icons.share),
              title: const Text('Chia sẻ'),
              onTap: () => Navigator.pop(ctx, 'share'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'save') {
      try {
        final path = await FilePicker.platform.saveFile(
          fileName: file.uri.pathSegments.last,
          type: FileType.custom,
          allowedExtensions: ['pdf'],
          bytes: await file.readAsBytes(),
        );
        if (path != null && mounted) toast(context, 'Đã lưu file PDF');
      } catch (e) {
        if (mounted) toast(context, 'Không lưu được: $e');
      }
      return;
    }
    await Share.shareXFiles([XFile(file.path)], subject: _title);
  }

  Future<void> _sign(PageItem pg) async {
    if (vm.signature == null) {
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => SignaturePadPage(onSave: vm.saveSignature),
        ),
      );
      if (saved != true || !mounted) return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SignPage(vm: vm, page: pg)),
    );
  }

  Future<void> _overlay(PageItem pg) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => OverlayPage(vm: vm, page: pg)),
      );

  Future<void> _ocr() async {
    final text = await vm.ocr();
    if (text == null || !mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (_, scroll) => Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                controller: scroll,
                padding: const EdgeInsets.all(16),
                child: SelectableText(text.isEmpty ? '(Không tìm thấy chữ)' : text),
              ),
            ),
            SafeArea(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: text));
                      Navigator.pop(ctx);
                      toast(context, 'Đã sao chép');
                    },
                    child: const Text('Sao chép'),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Share.share(text);
                    },
                    child: const Text('Chia sẻ'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Đóng'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pages() => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PageManagerPage(vm: vm)),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        final pages = vm.pages;
        final busy = vm.busy;
        return Scaffold(
          appBar: AppBar(
            title: GestureDetector(
              onTap: _rename,
              child: Text(_title, overflow: TextOverflow.ellipsis),
            ),
            actions: [
              IconButton(
                tooltip: 'Đổi tên',
                onPressed: busy ? null : _rename,
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
          body: Stack(
            children: [
              ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: pages.length,
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InteractiveViewer(
                          child: PageCanvas(
                            file: pages[i].viewFile,
                            signature: vm.signature,
                            placement: pages[i].sig,
                            overlays: pages[i].overlays,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text('Trang ${i + 1}/${pages.length}'),
                              ),
                              TextButton.icon(
                                onPressed: busy ? null : () => _sign(pages[i]),
                                icon: const Icon(Icons.draw_outlined, size: 18),
                                label: Text(pages[i].sig == null
                                    ? 'Ký tên'
                                    : 'Sửa chữ ký'),
                              ),
                              TextButton.icon(
                                onPressed: busy ? null : () => _overlay(pages[i]),
                                icon: const Icon(
                                    Icons.add_photo_alternate_outlined,
                                    size: 18),
                                label: Text(pages[i].overlays.isEmpty
                                    ? 'Chèn hình'
                                    : 'Sửa hình (${pages[i].overlays.length})'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (busy)
                const Positioned.fill(
                  child: ColoredBox(
                    color: Color(0x66000000),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          ),
          bottomNavigationBar: BottomAppBar(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _Action(Icons.auto_fix_high, 'Bộ lọc', busy ? null : _filterSheet),
                _Action(Icons.view_carousel_outlined, 'Trang', busy ? null : _pages),
                _Action(Icons.text_snippet_outlined, 'OCR', busy ? null : _ocr),
                _Action(Icons.ios_share, 'Xuất', busy ? null : _exportSheet),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Action extends StatelessWidget {
  const _Action(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: onTap == null ? Theme.of(context).disabledColor : null),
            Text(label, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}
