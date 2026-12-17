import 'package:flutter/material.dart';
import 'config.dart';
import 'models.dart';
import 'ui.dart';

class ConfigScreen extends StatefulWidget {
  final VoidCallback onSave;
  const ConfigScreen({super.key, required this.onSave});
  @override
  State<ConfigScreen> createState() => _ConfigState();
}

class _ConfigState extends State<ConfigScreen> {
  VoidCallback get onSave => widget.onSave;

  // Cảnh báo khi tổng tỷ lệ các đợt thanh toán khác 100%
  Widget _paySum() {
    final s = cfg.paymentSum;
    final ok = (s - 100).abs() < 0.001;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        'Tổng tỷ lệ: ${fmt(double.parse(s.toStringAsFixed(2)))}%'
        '${ok ? '' : ' (nên bằng 100%)'}',
        style: TextStyle(fontSize: 12, color: ok ? null : Colors.red),
      ),
    );
  }

  Widget _num(Map<String, double> m, String k, {bool money = false}) =>
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextFormField(
          initialValue: money ? group(m[k]!) : fmt(m[k]!),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: money ? [MoneyFormatter()] : null,
          decoration: InputDecoration(
              labelText: k, border: const OutlineInputBorder()),
          onChanged: (s) {
            m[k] = money ? pm(s) : p(s);
            onSave();
          },
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Hệ số và đơn giá')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            sectionTitle(context, 'Đơn giá 3 gói (đ/m²)'),
            for (final k in cfg.packs.keys) _num(cfg.packs, k, money: true),
            sectionTitle(context, 'Mức hoàn thiện, cộng vào trọn gói (đ/m²)'),
            for (final k in cfg.levels.keys) _num(cfg.levels, k, money: true),
            sectionTitle(context, 'Hệ số diện tích (0.5 = 50%)'),
            for (final k in cfg.coef.keys) _num(cfg.coef, k),
            sectionTitle(context, 'Phụ phí (%)'),
            for (final k in cfg.sur.keys) _num(cfg.sur, k),
            sectionTitle(context, 'Nội dung PDF'),
            for (final k in cfg.text.keys) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextFormField(
                  initialValue: cfg.text[k],
                  minLines: 1,
                  maxLines: 6,
                  decoration: InputDecoration(
                      labelText: k, border: const OutlineInputBorder()),
                  onChanged: (s) {
                    cfg.text[k] = s;
                    onSave();
                    if (k == 'Đợt thanh toán') setState(() {});
                  },
                ),
              ),
              if (k == 'Đợt thanh toán') _paySum(),
            ],
          ]),
        ),
      );
}
