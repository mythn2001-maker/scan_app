import 'package:flutter/material.dart';
import '../data/doc_repository.dart';
import '../data/library.dart';

class TrashPage extends StatefulWidget {
  const TrashPage({super.key, required this.repo});
  final DocRepository repo;

  @override
  State<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends State<TrashPage> {
  List<Map<String, Object?>>? _docs;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final d = await widget.repo.trashed();
    if (mounted) setState(() => _docs = d);
  }

  Future<void> _delete(List<int> ids) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xoá vĩnh viễn ${ids.length} tài liệu?'),
        content: const Text('Không thể lấy lại được.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Huỷ')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Xoá')),
        ],
      ),
    );
    if (ok != true) return;
    for (final id in ids) {
      await widget.repo.purge(id);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final docs = _docs;
    return Scaffold(
      appBar: AppBar(title: const Text('Thùng rác'), actions: [
        if (docs != null && docs.isNotEmpty)
          IconButton(
            tooltip: 'Dọn sạch',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () => _delete([for (final d in docs) d['id'] as int]),
          ),
      ]),
      body: docs == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(children: [
              const ListTile(title: Text('Tự xoá hẳn sau 7 ngày.')),
              for (final d in docs)
                ListTile(
                  title: Text(d['title'] as String),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: 'Khôi phục',
                      icon: const Icon(Icons.restore),
                      onPressed: () async {
                        await widget.repo.restore(d['id'] as int);
                        await _load();
                      },
                    ),
                    IconButton(
                      tooltip: 'Xoá vĩnh viễn',
                      icon: const Icon(Icons.delete_forever),
                      onPressed: () => _delete([d['id'] as int]),
                    ),
                  ]),
                ),
            ]),
    );
  }
}
