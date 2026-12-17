import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

const native = MethodChannel('app/native');

// Giữ nguyên dấu tiếng Việt, chỉ bỏ ký tự không được dùng trong tên file
String fileName(String base, String ext) {
  var s = base.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ').trim();
  if (s.runes.length > 70) s = String.fromCharCodes(s.runes.take(70));
  return '$s.$ext';
}

// Hỏi người dùng: lưu vào máy hay chia sẻ
Future<void> saveOrShare(
    BuildContext context, List<int> bytes, String name, String mime) async {
  final save = await showModalBottomSheet<bool>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
            leading: const Icon(Icons.save_alt),
            title: const Text('Lưu file vào máy'),
            onTap: () => Navigator.pop(c, true)),
        ListTile(
            leading: const Icon(Icons.share),
            title: const Text('Chia sẻ'),
            onTap: () => Navigator.pop(c, false)),
      ]),
    ),
  );
  if (save == null) return;
  try {
    // Ghi file thật đúng tên để app nhận (Zalo...) không đổi thành mã ngẫu nhiên
    final dir = Directory('${(await getTemporaryDirectory()).path}/out');
    await dir.create(recursive: true);
    final f = await File('${dir.path}/$name').writeAsBytes(bytes);
    if (!save) {
      await SharePlus.instance
          .share(ShareParams(files: [XFile(f.path, mimeType: mime)]));
      return;
    }
    final ok = await native.invokeMethod<bool>(
        'save', {'path': f.path, 'name': name, 'mime': mime});
    if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Đã lưu $name')));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Không thực hiện được: $e')));
    }
  }
}
