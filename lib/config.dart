class Config {
  // hệ số diện tích
  Map<String, double> coef = {
    'Móng đơn': 0.2, 'Móng cọc': 0.3, 'Móng băng': 0.4, 'Móng bè': 0.6,
    'Tầng hầm': 1.5, 'Tầng trệt': 1, 'Lầu': 1, 'Sân thượng': 0.5,
    'Mái tôn': 0.3, 'Mái BTCT': 0.5, 'Mái ngói': 0.7, 'Sân': 0.5, 'Ban công': 0.7,
  };
  // phụ phí (% đơn giá thi công)
  Map<String, double> sur = {
    'Hai mặt tiền': 2, 'Ba mặt tiền': 4, 'Hẻm 5-6m': 1, 'Hẻm 3-4m': 3,
    'Hẻm dưới 2m': 5, 'Diện tích 30-40 m²': 5, 'Diện tích 50-60 m²': 2.5,
    'Thi công khó khăn': 4, 'Nhà lệch tầng': 2,
  };
  Map<String, double> packs = {
    'Nhân công': 1950000, 'Phần thô': 4700000, 'Trọn gói': 8000000,
  };
  // cộng thêm vào giá trọn gói (đ/m²)
  Map<String, double> levels = {
    'Trung bình': 0, 'Khá': 500000, 'Tốt': 1000000, 'Tinh': 1500000,
  };
  Map<String, String> text = {
    'Nhân công': 'Nhân công xây dựng phần thô và hoàn thiện. Không gồm vật tư.',
    'Phần thô': 'Vật tư phần thô, nhân công phần thô và nhân công hoàn thiện.',
    'Trọn gói': 'Nhân công, vật tư phần thô và vật tư hoàn thiện.',
    'Không bao gồm': 'Ép cọc, thang máy, hồ bơi, nội thất rời, xin phép xây dựng.',
    'Đợt thanh toán':
        'Ký hợp đồng;20\nXong móng;20\nXong phần thô;30\nXong hoàn thiện;25\nBàn giao;5',
    'Hiệu lực báo giá (ngày)': '30',
  };

  // Mỗi dòng "Nội dung;phần trăm"
  List<MapEntry<String, double>> get payments => [
        for (final l in text['Đợt thanh toán']!.split('\n'))
          if (l.contains(';'))
            MapEntry(l.split(';')[0].trim(),
                double.tryParse(l.split(';')[1].trim().replaceAll(',', '.')) ?? 0)
      ];

  // Tổng tỷ lệ các đợt thanh toán (nên bằng 100)
  double get paymentSum => payments.fold(0.0, (a, e) => a + e.value);

  Map<String, Map> get _all => {
        'coef': coef, 'sur': sur, 'packs': packs, 'levels': levels, 'text': text
      };
  Map<String, dynamic> toJson() => _all;
  void load(Map j) {
    _all.forEach((key, map) {
      final s = j[key];
      if (s is! Map) return;
      for (final k in map.keys.toList()) {
        final v = s[k];
        if (v != null) map[k] = v is num ? v.toDouble() : v;
      }
    });
  }
}

final cfg = Config();
