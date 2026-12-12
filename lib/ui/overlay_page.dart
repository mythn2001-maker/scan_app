import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../models/scan_doc.dart';
import '../services/overlay_service.dart';
import '../state/doc_view_model.dart';
import 'common.dart';

/// Một hình đang chỉnh trên màn hình (chưa lưu vào DB).
class _Item {
  _Item({
    this.id,
    required this.base,
    required this.file,
    required this.aspect,
    required this.x,
    required this.y,
    required this.w,
  });

  final int? id; // null = hình mới
  final File base; // file gốc của hình (chưa xoá nền)
  File file; // file đang hiển thị (base hoặc bản đã xoá nền)
  final double aspect;
  double x, y, w;

  bool get whiteRemoved => file.path != base.path;
}

/// Chèn logo, dấu mộc... lên một trang: chọn ảnh từ máy, kéo đến vị trí,
/// chỉnh cỡ. Hình là lớp phủ (không sửa ảnh gốc), được in vào PDF và JPG khi xuất.
class OverlayPage extends StatefulWidget {
  const OverlayPage({super.key, required this.vm, required this.page});
  final DocViewModel vm;
  final PageItem page;

  @override
  State<OverlayPage> createState() => _OverlayPageState();
}

class _OverlayPageState extends State<OverlayPage> {
  final List<_Item> _items = [];
  int? _sel;
  bool _applyAll = false;
  double _ratio = 0.7; // rộng/cao của khung trang đang hiển thị

  _Item? get _cur =>
      (_sel != null && _sel! >= 0 && _sel! < _items.length) ? _items[_sel!] : null;

  @override
  void initState() {
    super.initState();
    for (final o in widget.page.overlays) {
      _items.add(_Item(
        id: o.id,
        base: o.file,
        file: o.file,
        aspect: o.aspect,
        x: o.x,
        y: o.y,
        w: o.w,
      ));
    }
    if (_items.isNotEmpty) _sel = 0;
  }

  double _maxY(_Item it) =>
      (1 - it.w / it.aspect * _ratio).clamp(0.0, 1.0).toDouble();

  void _fitInside(_Item it) {
    it.x = it.x.clamp(0.0, 1 - it.w).toDouble();
    it.y = it.y.clamp(0.0, _maxY(it)).toDouble();
  }

  Future<void> _add() async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.image);
      final path = r?.files.single.path;
      if (path == null || !mounted) return;
      final prep = await withProgress(context, () => OverlayService.prepare(path));
      if (!mounted) return;
      const w = 0.25;
      final it = _Item(
        base: prep.file,
        file: prep.file,
        aspect: prep.aspect,
        x: 0.5 - w / 2,
        y: 0.4,
        w: w,
      );
      _fitInside(it);
      setState(() {
        _items.add(it);
        _sel = _items.length - 1;
      });
    } catch (e) {
      if (mounted) toast(context, 'Không thêm được hình: $e');
    }
  }

  Future<void> _toggleWhite(bool on) async {
    final it = _cur;
    if (it == null) return;
    if (!on) {
      setState(() => it.file = it.base);
      return;
    }
    try {
      final prep = await withProgress(
          context, () => OverlayService.prepare(it.base.path, removeWhite: true));
      if (mounted) setState(() => it.file = prep.file);
    } catch (e) {
      if (mounted) toast(context, 'Không xoá được nền: $e');
    }
  }

  void _removeCurrent() {
    final i = _sel;
    if (i == null) return;
    setState(() {
      _items.removeAt(i);
      _sel = _items.isEmpty ? null : (i - 1).clamp(0, _items.length - 1).toInt();
    });
  }

  Future<void> _done() async {
    final drafts = <OverlayDraft>[];
    for (final it in _items) {
      _fitInside(it);
      drafts.add(OverlayDraft(
        id: it.id,
        // Hình mới, hoặc hình cũ đã đổi (xoá nền) thì ghi file mới.
        newFile: (it.id == null || it.whiteRemoved) ? it.file.path : null,
        aspect: it.aspect,
        x: it.x,
        y: it.y,
        w: it.w,
      ));
    }
    await widget.vm.saveOverlays(widget.page, drafts, applyToAll: _applyAll);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cur = _cur;
    final multiPage = widget.vm.pages.length > 1;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chèn logo / dấu mộc'),
        actions: [
          TextButton(onPressed: _done, child: const Text('Xong')),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: Stack(
                  children: [
                    Image.file(widget.page.viewFile,
                        fit: BoxFit.contain,
                        cacheWidth: 1600,
                        gaplessPlayback: true),
                    Positioned.fill(
                      child: LayoutBuilder(
                        builder: (_, c) {
                          final W = c.maxWidth, H = c.maxHeight;
                          if (H > 0) _ratio = W / H;
                          return Stack(
                            children: [
                              for (var i = 0; i < _items.length; i++)
                                _overlayWidget(i, W, H),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_items.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'Bấm "Thêm hình" để chọn logo hoặc dấu mộc từ máy. '
                'Sau đó kéo để đặt vị trí và chỉnh cỡ.',
                textAlign: TextAlign.center,
              ),
            ),
          if (cur != null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Icon(Icons.format_size, size: 20),
                  Expanded(
                    child: Slider(
                      value: cur.w.clamp(0.05, 0.9).toDouble(),
                      min: 0.05,
                      max: 0.9,
                      onChanged: (v) => setState(() {
                        cur.w = v;
                        _fitInside(cur);
                      }),
                    ),
                  ),
                ],
              ),
            ),
            SwitchListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              title: const Text('Xoá nền trắng'),
              subtitle:
                  const Text('Dùng cho dấu mộc, logo chụp trên giấy trắng'),
              value: cur.whiteRemoved,
              onChanged: _toggleWhite,
            ),
          ],
          if (multiPage)
            CheckboxListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Áp dụng cho tất cả trang'),
              subtitle: const Text('Thay thế hình đã chèn ở các trang khác'),
              value: _applyAll,
              onChanged: (v) => setState(() => _applyAll = v ?? false),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  if (cur != null) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _removeCurrent,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Gỡ hình này'),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: _add,
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: const Text('Thêm hình'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _overlayWidget(int i, double W, double H) {
    final it = _items[i];
    final w = it.w * W;
    final h = w / it.aspect;
    final x = it.x.clamp(0.0, 1 - it.w).toDouble();
    final y = it.y.clamp(0.0, _maxY(it)).toDouble();
    final selected = i == _sel;
    return Positioned(
      left: x * W,
      top: y * H,
      width: w,
      height: h,
      child: GestureDetector(
        onTap: () => setState(() => _sel = i),
        onPanStart: (_) => setState(() => _sel = i),
        onPanUpdate: (d) => setState(() {
          it.x = (x + d.delta.dx / W).clamp(0.0, 1 - it.w).toDouble();
          it.y = (y + d.delta.dy / H).clamp(0.0, _maxY(it)).toDouble();
        }),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: selected ? Colors.teal : Colors.black26,
              width: selected ? 1.5 : 0.5,
            ),
          ),
          child: Image.file(it.file,
              key: ValueKey(it.file.path), fit: BoxFit.fill),
        ),
      ),
    );
  }
}
