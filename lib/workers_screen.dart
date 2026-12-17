import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'files.dart';
import 'ui.dart';

class WorkersScreen extends StatefulWidget {
  const WorkersScreen({super.key});
  @override
  State<WorkersScreen> createState() => _WorkersState();
}

class _WorkersState extends State<WorkersScreen> {
  List list = [];
  SharedPreferences? prefs;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => setState(() {
          prefs = p;
          list = jsonDecode(p.getString('workers') ?? '[]');
        }));
  }

  void _changed() {
    prefs?.setString('workers', jsonEncode(list));
    if (mounted) setState(() {});
  }

  Future<void> _edit([int? i]) async {
    final old = i == null ? {} : list[i];
    final n = TextEditingController(text: old['n'] ?? '');
    final j = TextEditingController(text: old['j'] ?? '');
    final t = TextEditingController(text: old['t'] ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Thầu / thợ'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextButton.icon(
                icon: const Icon(Icons.contacts),
                label: const Text('Chọn từ danh bạ điện thoại'),
                onPressed: () async {
                  final r = await native.invokeMapMethod<String, String>('contact');
                  if (r == null) return;
                  n.text = r['n'] ?? '';
                  t.text = r['t'] ?? '';
                }),
            field(n, 'Tên'),
            field(j, 'Nghề (xây, điện, nước...)'),
            field(t, 'Số điện thoại'),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Huỷ')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true), child: const Text('Lưu')),
        ],
      ),
    );
    if (ok != true) return;
    final w = {'n': n.text.trim(), 'j': j.text.trim(), 't': t.text.trim()};
    if (i == null) {
      list.add(w);
    } else {
      list[i] = w;
    }
    _changed();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Danh bạ thợ')),
        floatingActionButton: FloatingActionButton(
            onPressed: prefs == null ? null : _edit,
            child: const Icon(Icons.person_add)),
        body: ListView(children: [
          for (var i = 0; i < list.length; i++)
            ListTile(
              title: Text(list[i]['n']),
              subtitle: Text('${list[i]['j']} · ${list[i]['t']}'),
              onTap: () => _edit(i),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                    tooltip: 'Sao chép số',
                    icon: const Icon(Icons.copy),
                    onPressed: () => Clipboard.setData(
                        ClipboardData(text: list[i]['t']))),
                IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () =>
                        removeWithUndo(context, list, i, _changed)),
              ]),
            ),
        ]),
      );
}
