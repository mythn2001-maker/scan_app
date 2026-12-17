import 'package:flutter/material.dart';
import 'config.dart';
import 'models.dart';
import 'ui.dart';
import 'item_dialog.dart';
import 'quick_dialog.dart';
import 'preview_screen.dart';

class QuoteScreen extends StatefulWidget {
  final Project project;
  final bool design; // true: báo giá thiết kế, false: báo giá thi công
  final Company company;
  final VoidCallback onSave;
  const QuoteScreen({
    super.key,
    required this.project,
    required this.design,
    required this.company,
    required this.onSave,
  });
  @override
  State<QuoteScreen> createState() => _QuoteState();
}

class _QuoteState extends State<QuoteScreen> {
  Project get pr => widget.project;
  List<Item> get items => widget.design ? pr.designItems : pr.items;
  bool get design => widget.design;
  late final priceCtl =
      TextEditingController(text: group(design ? pr.designPrice : pr.buildPrice));

  QuoteOpt get opt => design ? pr.dopt : pr.bopt;
  String _discText() =>
      opt.disc == 0 ? '' : (opt.byPct ? fmt(opt.disc) : group(opt.disc));
  late final discCtl = TextEditingController(text: _discText());
  late final vatCtl =
      TextEditingController(text: opt.vat == 0 ? '' : fmt(opt.vat));

  // Đọc lại ô chiết khấu và VAT rồi tính lại
  void _opt() {
    opt.disc = opt.byPct ? p(discCtl.text) : pm(discCtl.text);
    opt.vat = p(vatCtl.text);
    _changed();
  }

  void _discMode(bool byPct) {
    opt.byPct = byPct;
    opt.disc = 0;
    discCtl.text = '';
    _changed();
  }

  void _changed() {
    if (design) {
      pr.designPrice = pm(priceCtl.text);
    } else {
      pr.buildPrice = pm(priceCtl.text);
    }
    pr.updated = DateTime.now().millisecondsSinceEpoch;
    widget.onSave();
    if (mounted) setState(() {});
  }

  void _pick(String pack, String level) {
    pr.pack = pack;
    pr.level = level;
    pr.packs = Map.of(cfg.packs);
    if (pack == 'Trọn gói') {
      pr.packs[pack] = cfg.packs[pack]! + cfg.levels[level]!;
    }
    priceCtl.text = group(pr.packs[pack]!);
    _changed();
  }

  Future<void> _preview() async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => PreviewScreen(
                project: pr,
                company: widget.company,
                design: design,
                onSave: widget.onSave)));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final totals = design ? pr.designTotals : pr.buildTotals;
    return Scaffold(
      appBar: AppBar(
        title: Text(
            '${design ? "Báo giá thiết kế" : "Báo giá thi công"} · ${pr.title}',
            overflow: TextOverflow.ellipsis),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        sectionTitle(context, 'Diện tích',
            action: Row(mainAxisSize: MainAxisSize.min, children: [
              TextButton.icon(
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Tạo nhanh'),
                  onPressed: () async {
                    final r = await showQuickDialog(context);
                    if (r != null && r.isNotEmpty) {
                      items.addAll(r);
                      _changed();
                    }
                  }),
              TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm'),
                  onPressed: () async {
                    final r = await showItemDialog(context);
                    if (r != null) {
                      items.add(r);
                      _changed();
                    }
                  }),
            ])),
        if (items.isEmpty)
          const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Chưa có hạng mục. Bấm "Thêm" để nhập.')),
        for (var i = 0; i < items.length; i++)
          Dismissible(
            key: ObjectKey(items[i]),
            background: Container(color: Colors.red.shade200),
            onDismissed: (_) {
              removeWithUndo(context, items, i, _changed);
            },
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(items[i].name),
              subtitle:
                  Text('${items[i].dims} × hệ số ${fmt(items[i].k)}'),
              trailing: Text('${items[i].area.toStringAsFixed(2)} m²',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              onTap: () async {
                final r = await showItemDialog(context, items[i]);
                if (r != null) {
                  items[i] = r;
                  _changed();
                }
              },
            ),
          ),
        if (!design) ...[
          sectionTitle(context, 'Gói thi công'),
          Wrap(spacing: 6, children: [
            for (final k in cfg.packs.keys)
              ChoiceChip(
                  label: Text(k),
                  selected: pr.pack == k,
                  onSelected: (_) => _pick(k, pr.level)),
          ]),
          if (pr.pack == 'Trọn gói')
            Wrap(spacing: 6, children: [
              for (final k in cfg.levels.keys)
                ChoiceChip(
                    label: Text(k),
                    selected: pr.level == k,
                    onSelected: (_) => _pick(pr.pack, k)),
            ]),
        ],
        sectionTitle(context,
            design ? 'Đơn giá thiết kế (đ/m²)' : 'Đơn giá thi công (đ/m²)'),
        field(priceCtl, 'Đơn giá', money: true, onChanged: (_) => _changed()),
        if (!design) ...[
          sectionTitle(context, 'Phụ phí'),
          Wrap(spacing: 6, children: [
            for (final e in {...cfg.sur, ...pr.sur}.entries)
              FilterChip(
                  label: Text('${e.key} +${fmt(e.value)}%'),
                  selected: pr.sur.containsKey(e.key),
                  onSelected: (on) {
                    on ? pr.sur[e.key] = e.value : pr.sur.remove(e.key);
                    _changed();
                  }),
          ]),
          sectionTitle(context, 'Chi phí phát sinh',
              action: TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm'),
                  onPressed: () async {
                    final r = await askNameAmount(context,
                        'Thêm khoản phát sinh', 'Tên khoản (ép cọc, hồ bơi...)');
                    if (r != null) {
                      pr.extras.add(r);
                      _changed();
                    }
                  })),
          for (var i = 0; i < pr.extras.length; i++)
            Dismissible(
              key: ObjectKey(pr.extras[i]),
              background: Container(color: Colors.red.shade200),
              onDismissed: (_) {
                removeWithUndo(context, pr.extras, i, _changed);
              },
              child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(pr.extras[i].name),
                  trailing: Text(money(pr.extras[i].amount))),
            ),
        ],
        sectionTitle(context, 'Chiết khấu và VAT'),
        Wrap(spacing: 6, children: [
          ChoiceChip(
              label: const Text('Chiết khấu %'),
              selected: opt.byPct,
              onSelected: (_) => _discMode(true)),
          ChoiceChip(
              label: const Text('Chiết khấu số tiền'),
              selected: !opt.byPct,
              onSelected: (_) => _discMode(false)),
        ]),
        field(discCtl, opt.byPct ? 'Chiết khấu (%)' : 'Chiết khấu (đ)',
            number: opt.byPct, money: !opt.byPct, onChanged: (_) => _opt()),
        const SizedBox(height: 8),
        Wrap(spacing: 6, children: [
          for (final v in const [0.0, 8.0, 10.0])
            ChoiceChip(
                label: Text(v == 0 ? 'Không VAT' : 'VAT ${fmt(v)}%'),
                selected: opt.vat == v,
                onSelected: (_) {
                  vatCtl.text = v == 0 ? '' : fmt(v);
                  _opt();
                }),
        ]),
        field(vatCtl, 'VAT (%)', number: true, onChanged: (_) => _opt()),
        const SizedBox(height: 16),
        Card(
          color: cs.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              moneyRow('Tổng diện tích', '${(design ? pr.designArea : pr.totalArea).toStringAsFixed(2)} m²'),
              if (design)
                moneyRow('Thiết kế', money(pr.designCost))
              else ...[
                moneyRow('Thi công', money(pr.buildCost)),
                moneyRow('Phát sinh', money(pr.extraCost)),
              ],
              if (totals.discount > 0 || totals.vat > 0) ...[
                const Divider(),
                moneyRow('Cộng', money(totals.subtotal)),
                if (totals.discount > 0)
                  moneyRow(
                      'Chiết khấu${opt.byPct ? ' (${fmt(opt.disc)}%)' : ''}',
                      money(-totals.discount)),
                if (totals.vat > 0)
                  moneyRow('VAT ${fmt(opt.vat)}%', money(totals.vat)),
              ],
              const Divider(),
              moneyRow('TỔNG CỘNG', money(totals.total), bold: true),
              Text('Bằng chữ: ${moneyWords(totals.total)}.',
                  style: const TextStyle(fontSize: 13)),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.edit_document),
              label: const Text('Xem / Sửa'),
              onPressed: _preview,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.icon(
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('Xuất PDF'),
              onPressed: _preview,
            ),
          ),
        ]),
      ]),
    );
  }
}
