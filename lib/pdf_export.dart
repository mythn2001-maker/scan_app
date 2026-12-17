import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'config.dart';
import 'models.dart';

pw.MemoryImage? _loadLogo(String b64) {
  if (b64.isEmpty) return null;
  try {
    return pw.MemoryImage(base64Decode(b64));
  } catch (_) {
    return null;
  }
}

Future<Uint8List> buildPdf(Project pr, Company co, {required bool design}) async {
  final list = design ? pr.designItems : pr.items;
  final sumArea = design ? pr.designArea : pr.totalArea;
  final reg =
      pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
  final bold =
      pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: reg, bold: bold));

  final head = pw.TextStyle(fontWeight: pw.FontWeight.bold);
  final headBg = const pw.BoxDecoration(color: PdfColors.grey300);

  final logo = _loadLogo(co.logo);

  pw.Widget header() {
    if (logo == null &&
        co.name.isEmpty &&
        co.address.isEmpty &&
        co.phone.isEmpty) {
      return pw.SizedBox();
    }
    return pw.Column(children: [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
        if (logo != null)
          pw.Container(
              width: 64,
              height: 64,
              child: pw.Image(logo, fit: pw.BoxFit.contain)),
        if (logo != null) pw.SizedBox(width: 12),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            if (co.name.isNotEmpty)
              pw.Text(co.name.toUpperCase(),
                  style: pw.TextStyle(
                      fontSize: 14, fontWeight: pw.FontWeight.bold)),
            if (co.address.isNotEmpty)
              pw.Text('Địa chỉ: ${co.address}',
                  style: pw.TextStyle(fontSize: 10)),
            if (co.phone.isNotEmpty)
              pw.Text('Điện thoại: ${co.phone}',
                  style: pw.TextStyle(fontSize: 10)),
          ]),
        ),
      ]),
      pw.SizedBox(height: 6),
      pw.Divider(thickness: 1),
      pw.SizedBox(height: 10),
    ]);
  }

  pw.Widget heading(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 18, bottom: 6),
        child: pw.Text(t,
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      );

  final areaRows = [
    for (var i = 0; i < list.length; i++)
      [
        '${i + 1}',
        list[i].name,
        list[i].dims,
        fmt(list[i].k),
        list[i].area.toStringAsFixed(2),
      ],
    ['', 'Tổng diện tích', '', '', sumArea.toStringAsFixed(2)],
  ];

  final List<List<String>> costRows;
  final double subtotal;
  if (design) {
    costRows = [
      ['Thiết kế', '${money(pr.designPrice)}/m²', money(pr.designCost)],
    ];
    subtotal = pr.designCost;
  } else {
    costRows = [
      [
        'Thi công ${pr.pack}${pr.pack == 'Trọn gói' ? ' (${pr.level})' : ''}'
            '${pr.surPct > 0 ? ', phụ phí ${fmt(pr.surPct)}%' : ''}',
        '${money(pr.buildPrice)}/m²',
        money(pr.buildCost)
      ],
      for (final e in pr.extras) [e.name, '', money(e.amount)],
    ];
    subtotal = pr.buildTotal;
  }
  final opt = design ? pr.dopt : pr.bopt;
  final t = calcTotals(subtotal, opt);
  final total = t.total; // sau chiết khấu, đã gồm VAT
  final days = int.tryParse((cfg.text['Hiệu lực báo giá (ngày)'] ?? '').trim());

  // Đánh số mục theo thực tế: bảng so sánh gói chỉ hiện khi đã chọn gói,
  // vì khi chưa chọn thì giá trong bảng có thể khác đơn giá đang dùng ở mục 2
  final showCmp = !design && pr.pack.isNotEmpty;
  var sec = 2;
  final tCmp = showCmp ? '${++sec}. So sánh các gói (chưa gồm phát sinh)' : '';
  final tScope = '${++sec}. Phạm vi công việc';
  final tPay = '${++sec}. Đợt thanh toán';
  final pays = cfg.payments;
  final amts = splitPayments(total, [for (final e in pays) e.value]);

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(36),
    footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Trang ${c.pageNumber}/${c.pagesCount}',
            style: pw.TextStyle(fontSize: 9))),
    build: (c) => [
      header(),
      pw.Text(design ? 'BÁO GIÁ THIẾT KẾ' : 'BÁO GIÁ THI CÔNG',
          style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 6),
      pw.Text('Công trình: ${pr.title}'),
      pw.Text('Tên khách hàng: ${pr.customer}'),
      pw.Text('Địa chỉ: ${pr.address}'),
      pw.Text('Số điện thoại: ${pr.phone}'),
      pw.Text('Ngày lập: ${dmyDate(DateTime.now())}'),
      heading('1. Diện tích'),
      pw.TableHelper.fromTextArray(
        headers: ['STT', 'Hạng mục', 'Cách tính', 'Hệ số', 'Diện tích (m²)'],
        data: areaRows,
        headerStyle: head,
        headerDecoration: headBg,
        cellStyle: pw.TextStyle(fontSize: 10),
        cellAlignments: {
          0: pw.Alignment.center,
          1: pw.Alignment.centerLeft,
          2: pw.Alignment.centerLeft,
          3: pw.Alignment.centerRight,
          4: pw.Alignment.centerRight,
        },
        columnWidths: {
          0: const pw.FixedColumnWidth(32),
          1: const pw.FlexColumnWidth(2.5),
          2: const pw.FlexColumnWidth(3),
          3: const pw.FlexColumnWidth(1),
          4: const pw.FlexColumnWidth(1.6),
        },
      ),
      heading('2. Chi phí'),
      pw.TableHelper.fromTextArray(
        headers: ['Hạng mục', 'Đơn giá', 'Thành tiền'],
        data: costRows,
        headerStyle: head,
        headerDecoration: headBg,
        cellAlignments: {
          0: pw.Alignment.centerLeft,
          1: pw.Alignment.centerRight,
          2: pw.Alignment.centerRight,
        },
      ),
      pw.SizedBox(height: 12),
      if (t.discount > 0 || t.vat > 0)
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text('Cộng: ${money(t.subtotal)}'),
            if (t.discount > 0)
              pw.Text(
                  'Chiết khấu${opt.byPct ? ' (${fmt(opt.disc)}%)' : ''}: -${money(t.discount)}'),
            if (t.vat > 0) pw.Text('VAT ${fmt(opt.vat)}%: ${money(t.vat)}'),
            pw.SizedBox(height: 4),
          ]),
        ),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('TỔNG CỘNG: ${money(total)}',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
      ),
      pw.SizedBox(height: 2),
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Bằng chữ: ${moneyWords(total)}.',
            style: pw.TextStyle(fontSize: 10)),
      ),
      if (showCmp) ...[
        heading(tCmp),
        pw.TableHelper.fromTextArray(
          headers: ['Gói', 'Đơn giá/m²', 'Thành tiền'],
          headerStyle: head,
          headerDecoration: headBg,
          data: [
            for (final k in cfg.packs.keys)
              () {
                final price = k == pr.pack
                    ? pr.buildPrice
                    : (pr.packs[k] ?? cfg.packs[k]!);
                return [
                  k,
                  money(price),
                  money(price * pr.totalArea * (1 + pr.surPct / 100))
                ];
              }()
          ],
        ),
      ],
      if (!design) ...[
        heading(tScope),
        if (pr.pack.isNotEmpty) pw.Text('Bao gồm: ${cfg.text[pr.pack]}'),
        pw.Text('Không bao gồm: ${cfg.text['Không bao gồm']}'),
        heading(tPay),
        pw.TableHelper.fromTextArray(
          headers: ['Đợt', 'Tỷ lệ', 'Số tiền'],
          headerStyle: head,
          headerDecoration: headBg,
          data: [
            for (var i = 0; i < pays.length; i++)
              [pays[i].key, '${fmt(pays[i].value)}%', money(amts[i])]
          ],
        ),
      ],
      if (pr.note.isNotEmpty) pw.Text('Ghi chú: ${pr.note}'),
      pw.SizedBox(height: 16),
      pw.Text(
          'Báo giá có hiệu lực ${cfg.text['Hiệu lực báo giá (ngày)']} ngày kể từ ngày lập'
          '${days == null ? '' : ' (đến ${dmyDate(DateTime.now().add(Duration(days: days)))})'}.'),
      pw.SizedBox(height: 24),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceAround, children: [
        pw.Text('KHÁCH HÀNG', style: head),
        pw.Text('ĐẠI DIỆN CÔNG TY', style: head),
      ]),
      pw.SizedBox(height: 60),
    ],
  ));

  return doc.save();
}
