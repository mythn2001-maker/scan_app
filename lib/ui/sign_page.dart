import 'package:flutter/material.dart';
import '../models/scan_doc.dart';
import '../state/doc_view_model.dart';
import 'signature_pad_page.dart';

/// Kéo chữ ký đến vị trí mong muốn trên trang, chỉnh cỡ bằng thanh trượt.
class SignPage extends StatefulWidget {
  const SignPage({super.key, required this.vm, required this.page});
  final DocViewModel vm;
  final PageItem page;

  @override
  State<SignPage> createState() => _SignPageState();
}

class _SignPageState extends State<SignPage> {
  late double _x, _y, _w;

  @override
  void initState() {
    super.initState();
    final s = widget.page.sig;
    _x = s?.x ?? 0.5;
    _y = s?.y ?? 0.78;
    _w = s?.w ?? 0.3;
  }

  Future<void> _redraw() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => SignaturePadPage(onSave: widget.vm.saveSignature),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _done() async {
    await widget.vm.placeSignature(
      widget.page,
      SigPlacement(_x.clamp(0.0, 1 - _w), _y.clamp(0.0, 0.95), _w),
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _remove() async {
    await widget.vm.removeSignature(widget.page);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final sig = widget.vm.signature;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Đặt chữ ký'),
        actions: [
          TextButton(onPressed: _redraw, child: const Text('Vẽ lại')),
          TextButton(onPressed: _done, child: const Text('Xong')),
        ],
      ),
      body: sig == null
          ? const Center(child: Text('Chưa có chữ ký.'))
          : Column(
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
                                final w = _w * W;
                                final h = w / sig.aspect;
                                final maxY = (1 - h / H).clamp(0.0, 1.0);
                                final x = _x.clamp(0.0, 1 - _w);
                                final y = _y.clamp(0.0, maxY);
                                return Stack(
                                  children: [
                                    Positioned(
                                      left: x * W,
                                      top: y * H,
                                      width: w,
                                      height: h,
                                      child: GestureDetector(
                                        onPanUpdate: (d) => setState(() {
                                          _x = (x + d.delta.dx / W).clamp(0.0, 1 - _w);
                                          _y = (y + d.delta.dy / H).clamp(0.0, maxY);
                                        }),
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            border: Border.all(
                                                color: Colors.teal, width: 1.5),
                                          ),
                                          child: Image.file(sig.file,
                                              fit: BoxFit.fill),
                                        ),
                                      ),
                                    ),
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
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const Icon(Icons.format_size, size: 20),
                      Expanded(
                        child: Slider(
                          value: _w,
                          min: 0.1,
                          max: 0.6,
                          onChanged: (v) => setState(() => _w = v),
                        ),
                      ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _remove,
                            child: const Text('Gỡ chữ ký khỏi trang'),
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
}
