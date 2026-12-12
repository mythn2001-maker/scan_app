import 'package:flutter/material.dart';
import '../state/doc_view_model.dart';

/// Chọn trang để tách. Trả về tập id trang.
class SplitPage extends StatefulWidget {
  const SplitPage({super.key, required this.vm});
  final DocViewModel vm;

  @override
  State<SplitPage> createState() => _SplitPageState();
}

class _SplitPageState extends State<SplitPage> {
  final Set<int> _sel = {};

  @override
  Widget build(BuildContext context) {
    final pages = widget.vm.pages;
    return Scaffold(
      appBar: AppBar(title: const Text('Chọn trang cần tách'), actions: [
        TextButton(
          onPressed: _sel.isEmpty ? null : () => Navigator.pop(context, _sel),
          child: const Text('Tách'),
        ),
      ]),
      body: ListView.builder(
        itemCount: pages.length,
        itemBuilder: (_, i) => CheckboxListTile(
          value: _sel.contains(pages[i].id),
          onChanged: (v) => setState(() =>
              v == true ? _sel.add(pages[i].id) : _sel.remove(pages[i].id)),
          secondary: Image.file(pages[i].viewFile,
              width: 48, height: 64, fit: BoxFit.cover, cacheWidth: 150),
          title: Text('Trang ${i + 1}'),
        ),
      ),
    );
  }
}
