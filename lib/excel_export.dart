import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'files.dart';
import 'materials_screen.dart';
import 'models.dart';

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _sheet(List<List<Object>> rows) {
  final b = StringBuffer(
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<cols><col min="1" max="1" width="42" customWidth="1"/>'
      '<col min="2" max="4" width="18" customWidth="1"/></cols><sheetData>');
  for (final r in rows) {
    b.write('<row>');
    for (final v in r) {
      b.write(v is num
          ? '<c><v>$v</v></c>'
          : '<c t="inlineStr"><is><t>${_esc('$v')}</t></is></c>');
    }
    b.write('</row>');
  }
  b.write('</sheetData></worksheet>');
  return b.toString();
}

Map<String, List<List<Object>>> excelSheets(Project pr) {
  String day(int ms) => dmyDate(DateTime.fromMillisecondsSinceEpoch(ms));
  return {
    'Tong hop': [
      ['Công trình', pr.title],
      ['Diện tích quy đổi (m²)', pr.totalArea],
      ['Đơn giá thi công (đ/m²)', pr.buildPrice],
      ['Phụ phí (%)', pr.surPct],
      ['Giá trị thi công (đ)', pr.buildTotal],
      ['Chiết khấu (đ)', pr.buildTotals.discount],
      ['VAT (đ)', pr.buildTotals.vat],
      ['Tổng thanh toán (đ)', pr.buildPayable],
      ['Đã chi (đ)', pr.spent],
    ],
    'Vat tu': [
      ['Vật tư', 'Khối lượng'],
      for (final e in materialsOf(pr).entries)
        if (e.value > 0) [e.key, double.parse(e.value.toStringAsFixed(2))],
    ],
    'Thu chi': [
      ['Nội dung', 'Ngày', 'Thu (đ)', 'Chi (đ)'],
      for (final e in pr.receipts) [e.name, day(e.date), e.amount, ''],
      for (final e in pr.expenses) [e.name, day(e.date), '', e.amount],
    ],
  };

}

Future<void> exportExcel(BuildContext context, Project pr) async {
  final sheets = excelSheets(pr);
  const ns = 'http://schemas.openxmlformats.org';
  const rel = '$ns/officeDocument/2006/relationships';
  const ct = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  final names = sheets.keys.toList();
  final ids = [for (var i = 1; i <= names.length; i++) i];
  final files = <String, String>{
    '[Content_Types].xml': '<Types xmlns="$ns/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="$ct.sheet.main+xml"/>'
        '${ids.map((i) => '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="$ct.worksheet+xml"/>').join()}'
        '</Types>',
    '_rels/.rels': '<Relationships xmlns="$ns/package/2006/relationships">'
        '<Relationship Id="rId1" Type="$rel/officeDocument" Target="xl/workbook.xml"/></Relationships>',
    'xl/workbook.xml':
        '<workbook xmlns="$ns/spreadsheetml/2006/main" xmlns:r="$rel"><sheets>'
            '${ids.map((i) => '<sheet name="${names[i - 1]}" sheetId="$i" r:id="rId$i"/>').join()}'
            '</sheets></workbook>',
    'xl/_rels/workbook.xml.rels':
        '<Relationships xmlns="$ns/package/2006/relationships">'
            '${ids.map((i) => '<Relationship Id="rId$i" Type="$rel/worksheet" Target="worksheets/sheet$i.xml"/>').join()}'
            '</Relationships>',
    for (final i in ids) 'xl/worksheets/sheet$i.xml': _sheet(sheets[names[i - 1]]!),
  };
  final zip = Archive();
  files.forEach((name, text) {
    final bytes = utf8.encode(text);
    zip.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  final d = DateTime.now();
  await saveOrShare(
      context,
      Uint8List.fromList(ZipEncoder().encode(zip)!),
      fileName('Quản lý - ${pr.title} - ${d.day}-${d.month}-${d.year}', 'xlsx'),
      '$ct.sheet');
}
