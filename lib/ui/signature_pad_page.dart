import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../services/signature_service.dart';
import 'common.dart';

/// Vẽ chữ ký bằng ngón tay. Trả về true nếu đã lưu.
class SignaturePadPage extends StatefulWidget {
  const SignaturePadPage({super.key, required this.onSave});
  final Future<void> Function(Uint8List png) onSave;

  @override
  State<SignaturePadPage> createState() => _SignaturePadPageState();
}

class _SignaturePadPageState extends State<SignaturePadPage> {
  final List<List<Offset>> _strokes = [];
  bool _saving = false;
  static const _colors = [Color(0xFF111111), Color(0xFF1A3FB0), Color(0xFFC62828)];
  Color _color = _colors.first;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final png = await SignatureService.render(_strokes, color: _color);
      if (png == null) {
        if (mounted) toast(context, 'Hãy ký vào khung trước.');
        return;
      }
      await widget.onSave(png);
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chữ ký của bạn')),
      body: SafeArea(
        child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text('Ký vào khung bên dưới bằng ngón tay.'),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final c in _colors)
                  IconButton(
                    onPressed: () => setState(() => _color = c),
                    icon: CircleAvatar(
                      radius: 16,
                      backgroundColor: c,
                      child: c == _color
                          ? const Icon(Icons.check, color: Colors.white, size: 18)
                          : null,
                    ),
                  ),
              ],
            ),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Theme.of(context).dividerColor),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: GestureDetector(
                    onPanStart: (d) =>
                        setState(() => _strokes.add([d.localPosition])),
                    onPanUpdate: (d) =>
                        setState(() => _strokes.last.add(d.localPosition)),
                    child: CustomPaint(
                      painter: _PadPainter(_strokes, _color),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => setState(_strokes.clear),
                    child: const Text('Xoá'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: const Text('Lưu chữ ký'),
                  ),
                ),
              ],
            ),
          ],
        ),
      )),
    );
  }
}

class _PadPainter extends CustomPainter {
  _PadPainter(this.strokes, this.color);
  final Color color;
  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final s in strokes) {
      if (s.length < 2) continue;
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (final p in s.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_PadPainter old) => true;
}
