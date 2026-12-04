import 'dart:convert';

import '../../core/l10n/monitor_strings.dart';

/// Diễn giải lỗi của một API cho người không đọc mã HTTP (tester): ý nghĩa
/// mã trạng thái và câu báo lỗi máy chủ trả về.
abstract final class StatusMeaning {
  /// Ý nghĩa ngắn của mã lỗi (`null` khi thành công / không rõ).
  /// [code] ≤ 0: không nhận được phản hồi (mất mạng, hết giờ, bị huỷ).
  static String? of(int code) {
    if (code == -1 || (code >= 100 && code < 300)) return null;
    final MonitorLocaleKey key = switch (code) {
      <= 0 => LocaleKeys.statusNoResponse,
      400 => LocaleKeys.statusBadRequest,
      401 => LocaleKeys.statusUnauthorized,
      403 => LocaleKeys.statusForbidden,
      404 => LocaleKeys.statusNotFound,
      408 || 504 => LocaleKeys.statusTimeout,
      409 => LocaleKeys.statusConflict,
      413 => LocaleKeys.statusTooLarge,
      422 => LocaleKeys.statusInvalidData,
      429 => LocaleKeys.statusTooMany,
      502 || 503 => LocaleKeys.statusUnavailable,
      >= 500 => LocaleKeys.statusServerError,
      >= 400 => LocaleKeys.statusClientError,
      _ => LocaleKeys.statusRedirect,
    };
    return key.tr;
  }

  /// Bỏ qua phản hồi quá lớn (không phải thông báo lỗi) để không tốn thời
  /// gian giải mã trên luồng giao diện.
  static const int _maxBody = 16 * 1024;

  /// Tối đa số ký tự của câu báo lỗi hiển thị trong danh sách.
  static const int maxMessage = 160;

  static const List<String> _messageKeys = [
    'message',
    'msg',
    'error_description',
    'errorMessage',
    'error_message',
    'detail',
    'title',
    'error',
    'errors',
  ];

  /// Câu báo lỗi máy chủ trả về trong [body] (JSON `message` / `error`…,
  /// kể cả lồng trong `error: {message}` hoặc `errors: [..]`), hoặc văn bản
  /// thuần ngắn. `null` nếu không tìm thấy.
  static String? serverMessage(String? body) {
    if (body == null) return null;
    final text = body.trim();
    if (text.isEmpty || text.length > _maxBody) return null;
    if (text.startsWith('{') || text.startsWith('[')) {
      try {
        return _find(jsonDecode(text), 0);
      } on FormatException {
        return null;
      }
    }
    // HTML (trang lỗi của máy chủ / proxy) không phải câu báo lỗi.
    if (text.startsWith('<')) return null;
    return text.length <= maxMessage && !text.contains('\n') ? text : null;
  }

  static String? _find(Object? node, int depth) {
    if (depth > 3 || node == null) return null;
    if (node is String) {
      final s = node.trim();
      return s.isEmpty ? null : s;
    }
    if (node is List) {
      for (final e in node) {
        final m = _find(e, depth + 1);
        if (m != null) return m;
      }
      return null;
    }
    if (node is Map) {
      for (final k in _messageKeys) {
        final m = _find(node[k], depth + 1);
        if (m != null) return m;
      }
      final data = node['data'];
      if (data is Map) return _find(data, depth + 1);
    }
    return null;
  }
}
