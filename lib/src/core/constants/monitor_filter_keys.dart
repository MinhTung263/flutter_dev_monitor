/// Programmatic keys representing api filter options.
abstract class MonitorFilterKeys {
  static const String all = 'ALL';
  static const String slow = 'SLOW';
  static const String error = 'ERR';
  static const String load = 'LOAD';
  static const String interaction = 'INTERACTION';
  static const String init = 'INIT';
  static const String ready = 'READY';
  static const String get = 'GET';
  static const String post = 'POST';
  static const String put = 'PUT';
  static const String delete = 'DELETE';

  /// Chỉ API nghiệp vụ / chỉ thứ khác (thống kê, tệp tĩnh, kết nối…).
  static const String apiOnly = 'API_ONLY';
  static const String nonApi = 'NON_API';

  /// Bộ lọc mặc định của danh sách API: chỉ API nghiệp vụ (ẩn thống kê, tệp
  /// tĩnh, WebSocket… của WebView). Không có gì khác API thì giống "Tất cả".
  static const String defaultFilter = apiOnly;

  /// Tiền tố lọc theo một màn web: `WEB:<khoá màn web>`.
  static const String webPagePrefix = 'WEB:';
}
