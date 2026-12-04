/// Nhận ra tham số "đổi mỗi lần gọi" — chữ ký chống giả mạo (`msToken`,
/// `X-Bogus`, `_signature`…), nonce, mốc thời gian. Chúng khác nhau ở MỌI
/// lần gọi nên so sánh giữa các lần gọi không có ý nghĩa; danh sách gom
/// chúng thành một dòng ngắn thay vì in hết giá trị.
abstract final class ParamVolatility {
  /// Tên tham số chữ ký / chống bot quen thuộc (so không phân biệt hoa thường).
  static const Set<String> _knownKeys = {
    'mstoken',
    'x-bogus',
    'x-gnarly',
    'a_bogus',
    'x-gorgon',
    'x-khronos',
    'x-ss-stub',
    'verifyfp',
    '_signature',
    'signature',
    'sign',
    'sig',
    'nonce',
    '_t',
    '_',
    'ts',
    'timestamp',
    'cb',
    'rnd',
    'rand',
    'random',
  };

  /// Tên chữ ký / chống bot quen thuộc (msToken, X-Bogus…): giá trị là mã
  /// dài vô nghĩa với người đọc, danh sách chỉ cần vài ký tự đầu.
  static bool isSignatureKey(String key) =>
      _knownKeys.contains(key.toLowerCase()) && key.length > 2;

  /// Chuỗi kiểu mã hoá (base64 / hex / url-safe), không khoảng trắng.
  static final RegExp _tokenChars = RegExp(r'^[A-Za-z0-9+/=_\-.%~]+$');
  static final RegExp _letter = RegExp('[A-Za-z]');
  static final RegExp _digit = RegExp(r'\d');

  /// Mốc thời gian dạng giây (10 số) hoặc mili giây (13 số).
  static final RegExp _epoch = RegExp(r'^\d{10}(\d{3})?$');

  static bool _isToken(String v) =>
      v.length >= 16 &&
      _tokenChars.hasMatch(v) &&
      _letter.hasMatch(v) &&
      _digit.hasMatch(v);

  /// [values]: giá trị của tham số [key] ở từng lần gọi (`null` = lần đó
  /// không gửi — vd lần đầu SDK chưa kịp tạo chữ ký). Đổi mỗi lần gọi khi
  /// có ít nhất 2 lần gửi, các giá trị đã gửi đôi một khác nhau và trông như
  /// chữ ký / mốc thời gian.
  ///
  /// Tên chữ ký quen thuộc ([_knownKeys], vd. `msToken`): token được làm mới
  /// theo chu kỳ — vài lần gọi liền dùng chung một giá trị — nên chỉ cần
  /// giá trị có thay đổi giữa các lần gọi, không bắt buộc khác ở mọi lần.
  static bool isVolatile(String key, List<String?> values) {
    final known = _knownKeys.contains(key.toLowerCase());
    final seen = <String>{};
    for (final v in values) {
      if (v == null) continue;
      if (v.isEmpty) return false;
      if (!seen.add(v) && !known) return false;
    }
    if (seen.length < 2) return false;
    for (final v in seen) {
      if (!(_isToken(v) || _epoch.hasMatch(v) || (known && !v.contains(' ')))) {
        return false;
      }
    }
    return true;
  }
}
