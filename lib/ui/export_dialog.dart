import 'package:flutter/material.dart';
import '../models/scan_doc.dart';

/// Hộp thoại chọn tuỳ chọn xuất PDF.
Future<ExportOptions?> showExportDialog(
  BuildContext context, {
  required PdfQuality quality,
  required bool searchable,
}) {
  return showDialog<ExportOptions>(
    context: context,
    builder: (_) => _ExportDialog(quality: quality, searchable: searchable),
  );
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog({required this.quality, required this.searchable});
  final PdfQuality quality;
  final bool searchable;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  late PdfQuality _q = widget.quality;
  late bool _searchable = widget.searchable;
  final _wm = TextEditingController();

  @override
  void dispose() {
    _wm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Xuất PDF'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Chất lượng'),
            const SizedBox(height: 8),
            SegmentedButton<PdfQuality>(
              segments: [
                for (final q in PdfQuality.values)
                  ButtonSegment(value: q, label: Text(q.label)),
              ],
              selected: {_q},
              onSelectionChanged: (s) => setState(() => _q = s.first),
            ),
            const SizedBox(height: 4),
            Text(
              _q == PdfQuality.small
                  ? 'Nhẹ nhất, hợp để gửi Zalo/Email.'
                  : _q == PdfQuality.balanced
                      ? 'Cân bằng giữa độ nét và dung lượng.'
                      : 'Nét nhất, hợp để in. File lớn hơn.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('PDF tìm kiếm được'),
              subtitle: const Text(
                  'Nhận diện chữ trên máy để tìm và sao chép chữ trong PDF. Xuất chậm hơn.'),
              value: _searchable,
              onChanged: (v) => setState(() => _searchable = v),
            ),
            TextField(
              controller: _wm,
              maxLength: 30,
              decoration: const InputDecoration(
                labelText: 'Chữ mờ đóng dấu (tuỳ chọn)',
                hintText: 'Ví dụ: Chỉ dùng cho hồ sơ vay',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            ExportOptions(
                quality: _q, searchable: _searchable, watermark: _wm.text.trim()),
          ),
          child: const Text('Xuất'),
        ),
      ],
    );
  }
}
