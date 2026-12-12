import 'package:shared_preferences/shared_preferences.dart';
import '../models/scan_doc.dart';

/// Cài đặt nhỏ của người dùng (tương đương DataStore trên Android).
class SettingsStore {
  SettingsStore._(this._prefs);
  final SharedPreferences _prefs;

  static Future<SettingsStore> load() async =>
      SettingsStore._(await SharedPreferences.getInstance());

  static const _kQuality = 'pdf_quality';
  static const _kSearchable = 'pdf_searchable';

  PdfQuality get pdfQuality =>
      PdfQualityX.fromIndex(_prefs.getInt(_kQuality) ?? PdfQuality.balanced.index);

  bool get searchablePdf => _prefs.getBool(_kSearchable) ?? false;

  Future<void> saveExport(PdfQuality q, bool searchable) async {
    await _prefs.setInt(_kQuality, q.index);
    await _prefs.setBool(_kSearchable, searchable);
  }
}
