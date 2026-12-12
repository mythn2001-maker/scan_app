import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../services/pdf_import.dart';
import '../state/doc_view_model.dart';
import 'common.dart';
import 'split_page.dart';

/// Quản lý trang: kéo thả sắp xếp, xoay, xoá, thêm trang.
class PageManagerPage extends StatelessWidget {
  const PageManagerPage({super.key, required this.vm});
  final DocViewModel vm;

  Future<void> _addPages(BuildContext context) async {
    final source = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.document_scanner),
              title: const Text('Quét hoặc chọn ảnh'),
              onTap: () => Navigator.pop(ctx, 'scan'),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf),
              title: const Text('Thêm từ file PDF'),
              onTap: () => Navigator.pop(ctx, 'pdf'),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      if (source == 'pdf') {
        final r = await FilePicker.platform.pickFiles(
            type: FileType.custom, allowedExtensions: ['pdf']);
        final path = r?.files.single.path;
        if (path == null) return;
        if (context.mounted) toast(context, 'Đang đọc file PDF...');
        await vm.addPages(await pdfToImages(path));
        return;
      }
      final paths = await CunningDocumentScanner.getPictures(
        noOfPages: 20,
        isGalleryImportAllowed: true,
      );
      if (paths == null || paths.isEmpty) return;
      await vm.addPages(paths);
    } catch (e) {
      if (context.mounted) toast(context, 'Không thêm được trang: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        final pages = vm.pages;
        return Scaffold(
          appBar: AppBar(title: const Text('Quản lý trang'), actions: [
            IconButton(
              tooltip: 'Tách trang',
              icon: const Icon(Icons.call_split),
              onPressed: vm.busy
                  ? null
                  : () async {
                      final ids = await Navigator.push<Set<int>>(
                        context,
                        MaterialPageRoute(builder: (_) => SplitPage(vm: vm)),
                      );
                      if (ids == null) return;
                      final ok = await vm.split(ids);
                      if (ok && context.mounted) {
                        toast(context, 'Đã tạo tài liệu mới ở trang chủ');
                      }
                    },
            ),
          ]),
          body: Stack(
            children: [
              ReorderableListView.builder(
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: pages.length,
                onReorder: vm.reorder,
                itemBuilder: (_, i) {
                  final pg = pages[i];
                  return ListTile(
                    key: ValueKey(pg.id),
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Image.file(pg.viewFile,
                          width: 48,
                          height: 64,
                          fit: BoxFit.cover,
                          cacheWidth: 150,
                          gaplessPlayback: true),
                    ),
                    title: Text('Trang ${i + 1}'),
                    subtitle: const Text('Giữ và kéo để sắp xếp'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Xoay 90°',
                          icon: const Icon(Icons.rotate_right),
                          onPressed: vm.busy ? null : () => vm.rotate(pg),
                        ),
                        IconButton(
                          tooltip: 'Xoá trang',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: vm.busy ? null : () => vm.deletePage(pg),
                        ),
                      ],
                    ),
                  );
                },
              ),
              if (vm.busy)
                const Positioned.fill(
                  child: ColoredBox(
                    color: Color(0x33000000),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: vm.busy ? null : () => _addPages(context),
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Thêm trang'),
          ),
        );
      },
    );
  }
}
