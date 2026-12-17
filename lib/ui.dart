import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models.dart';

class MoneyFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue a, TextEditingValue b) {
    final t = b.text.replaceAll(RegExp(r'[^0-9]'), '');
    final s = t.isEmpty ? '' : group(double.parse(t));
    return TextEditingValue(
        text: s, selection: TextSelection.collapsed(offset: s.length));
  }
}

// Xoá một dòng, cho phép hoàn tác
void removeWithUndo<T>(
    BuildContext context, List<T> list, int i, VoidCallback changed) {
  final x = list.removeAt(i);
  changed();
  final m = ScaffoldMessenger.of(context);
  m.clearSnackBars();
  m.showSnackBar(SnackBar(
    content: const Text('Đã xoá'),
    persist: false,
    duration: const Duration(seconds: 4),
    action: SnackBarAction(
        label: 'Hoàn tác',
        onPressed: () {
          list.insert(i > list.length ? list.length : i, x);
          changed();
        }),
  ));
}

Widget field(TextEditingController c, String label,
        {bool number = false,
        bool money = false, ValueChanged<String>? onChanged}) =>
    Padding(
      padding: const EdgeInsets.only(top: 8),
      child: TextField(
        controller: c,
        onChanged: onChanged,
        inputFormatters: money ? [MoneyFormatter()] : null,
        keyboardType: money
            ? TextInputType.number
            : number
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(
            labelText: label, border: const OutlineInputBorder()),
      ),
    );

Widget sectionTitle(BuildContext context, String t, {Widget? action}) =>
    Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Row(children: [
        Expanded(
            child: Text(t, style: Theme.of(context).textTheme.titleMedium)),
        if (action != null) action,
      ]),
    );

Widget moneyRow(String a, String b, {bool bold = false, Color? color}) {
  final st = TextStyle(
      fontSize: bold ? 18 : 15,
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      color: color);
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(a, style: st),
      Text(b, style: st),
    ]),
  );
}

Future<String?> askText(BuildContext context, String title, String label,
    [String init = '']) {
  final c = TextEditingController(text: init);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: field(c, label),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Huỷ')),
        FilledButton(
            onPressed: () => Navigator.pop(d, c.text.trim()),
            child: const Text('OK')),
      ],
    ),
  );
}

Future<Extra?> askNameAmount(BuildContext context, String title,
    String nameLabel, {List<String> chips = const []}) {
  final n = TextEditingController();
  final a = TextEditingController();
  return showDialog<Extra>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (chips.isNotEmpty)
            Wrap(spacing: 6, children: [
              for (final s in chips)
                ActionChip(label: Text(s), onPressed: () => n.text = s),
            ]),
          field(n, nameLabel),
          field(a, 'Số tiền (đ)', money: true),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Huỷ')),
        FilledButton(
            onPressed: () => Navigator.pop(
                c, Extra(n.text.trim().isEmpty ? 'Khoản mục' : n.text.trim(), pm(a.text))),
            child: const Text('Lưu')),
      ],
    ),
  );
}
