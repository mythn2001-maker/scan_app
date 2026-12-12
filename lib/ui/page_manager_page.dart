import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import '../state/doc_view_model.dart';
import 'common.dart';

/// Quản lý trang: kéo thả sắp xếp, xoay, xoá, thêm trang.
class PageManagerPage extends StatelessWidget {
  const PageManagerPage({super.key, required this.vm});
  final DocViewModel vm;

  Future<void> _addPages(BuildContext context) async {
    try {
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
          appBar: AppBar(title: const Text('Quản lý trang')),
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
