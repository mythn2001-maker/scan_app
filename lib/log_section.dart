import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'files.dart';
import 'models.dart';
import 'ui.dart';

Future<File> photoFile(String name) async => File(
    '${(await getApplicationDocumentsDirectory()).path}/${name.split('/').last}');

class LogSection extends StatelessWidget {
  final Project pr;
  final VoidCallback changed;
  const LogSection({super.key, required this.pr, required this.changed});

  Future<void> _add(BuildContext context, ImageSource? src) async {
    var photo = '';
    if (src != null) {
      final x = await ImagePicker()
          .pickImage(source: src, maxWidth: 1280, imageQuality: 70);
      if (x == null) return;
      photo = 'log_${DateTime.now().microsecondsSinceEpoch}.jpg';
      await File(x.path).copy((await photoFile(photo)).path);
    }
    if (!context.mounted) return;
    final note = await askText(context, 'Nhật ký công trường', 'Ghi chú');
    if (note == null && photo.isEmpty) return;
    pr.logs.insert(
        0, Log(DateTime.now().millisecondsSinceEpoch, note ?? '', photo));
    changed();
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        sectionTitle(context, 'Nhật ký công trường'),
        Wrap(spacing: 6, children: [
          ActionChip(
              label: const Text('Chụp ảnh'),
              onPressed: () => _add(context, ImageSource.camera)),
          ActionChip(
              label: const Text('Chọn ảnh'),
              onPressed: () => _add(context, ImageSource.gallery)),
          ActionChip(
              avatar: const Icon(Icons.mic),
              label: const Text('Giọng nói'),
              onPressed: () async {
                try {
                  final s = await native.invokeMethod<String>('speak');
                  if (s == null || s.isEmpty) return;
                  pr.logs.insert(
                      0, Log(DateTime.now().millisecondsSinceEpoch, s, ''));
                  changed();
                } on PlatformException catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('${e.message}')));
                  }
                }
              }),
          ActionChip(
              label: const Text('Ghi chú'),
              onPressed: () => _add(context, null)),
        ]),
        for (var i = 0; i < pr.logs.length; i++)
          Card(
            key: ObjectKey(pr.logs[i]),
            child: Column(children: [
              if (pr.logs[i].photo.isNotEmpty)
                FutureBuilder<File>(
                  future: photoFile(pr.logs[i].photo),
                  builder: (_, s) => s.data == null
                      ? const SizedBox()
                      : Image.file(s.data!,
                          height: 200,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              const Text('Không tìm thấy ảnh')),
                ),
              ListTile(
                title: Text(pr.logs[i].note),
                subtitle: Text(() {
                  final d = DateTime.fromMillisecondsSinceEpoch(pr.logs[i].date);
                  return '${dmyDate(d)} ${two(d.hour)}:${two(d.minute)}';
                }()),
                trailing: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () =>
                        removeWithUndo(context, pr.logs, i, changed)),
              ),
            ]),
          ),
      ]);
}
