import 'dart:convert';

import '../entities/api_log_item.dart';

/// Chuyển bản ghi yêu cầu do script trong WebView thu được thành
/// [ApiLogItem]. Thuần Dart → test được độc lập.
///
/// Khoá ngắn trong bản ghi: `k` loại (fetch / xhr / early / doc), `m` phương
/// thức, `u` URL, `s` mã trạng thái (-1 = không biết), `t0` / `t1` mốc bắt
/// đầu / kết thúc (ms epoch), `rq` / `rs` tiêu đề yêu cầu / phản hồi, `rb` /
/// `res` nội dung yêu cầu / phản hồi, `sz` kích thước, `err` lỗi mạng, `pg`
/// địa chỉ trang lúc gọi (để chia theo màn web).
abstract final class WebRequestParser {
  static List<ApiLogItem> parse(Map<String, dynamic> page, String screen) {
    final titles = page['titles'];
    if (titles is Map) {
      WebPages.rememberTitles({
        for (final e in titles.entries) '${e.key}': '${e.value}',
      });
    }
    final pageHref = page['page'] as String?;
    final out = <ApiLogItem>[];
    for (final key in const ['r', 'a']) {
      final list = page[key];
      if (list is! List) continue;
      for (final e in list) {
        if (e is! Map) continue;
        final item = _item(e, screen, pageHref);
        if (item != null) out.add(item);
      }
    }
    out.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return out;
  }

  static ApiLogItem? _item(Map e, String screen, String? pageHref) {
    final url = e['u'];
    if (url is! String || url.isEmpty) return null;
    // Bỏ data: / blob: — không phải yêu cầu mạng.
    if (url.startsWith('data:') || url.startsWith('blob:')) return null;
    final t0 = (e['t0'] as num?)?.toDouble();
    if (t0 == null) return null;
    final t1 = (e['t1'] as num?)?.toDouble() ?? t0;
    // Mốc nhận tiêu đề phản hồi (fetch / XHR): chia thành chờ + tải về.
    final th = (e['th'] as num?)?.toDouble();
    final hasSplit = th != null && th >= t0 && th <= t1;
    final method = (e['m'] as String?) ?? '';
    final status = (e['s'] as num?)?.toInt() ?? ApiLogItem.statusUnknown;
    final uri = Uri.tryParse(url);
    return ApiLogItem(
      url: url,
      // Yêu cầu gọi trước khi kịp bọc fetch / XHR: trình duyệt không cho biết
      // phương thức.
      method: method.isEmpty ? '—' : method,
      statusCode: status,
      duration: (t1 - t0).round().clamp(0, 1 << 31),
      responseBytes: (e['sz'] as num?)?.toInt() ?? 0,
      screen: screen,
      timestamp: DateTime.fromMillisecondsSinceEpoch(t0.round()),
      isWeb: true,
      webSource: e['k'] as String?,
      webInteraction: (e['ic'] as num?)?.toInt() ?? 0,
      waitMs: hasSplit ? (th - t0).round() : null,
      downloadMs: hasSplit ? (t1 - th).round() : null,
      webPage: WebPages.keyOf((e['pg'] as String?) ?? pageHref),
      queryParams: uri?.queryParameters ?? const {},
      requestHeaders: _strings(e['rq']),
      requestBody: e['rb'] as String?,
      responseHeaders: _strings(e['rs']),
      responseBody: (e['res'] as String?) ?? _error(e['err']),
    );
  }

  static Map<String, String> _strings(Object? v) => v is Map
      ? {for (final en in v.entries) '${en.key}': '${en.value}'}
      : const {};

  static String? _error(Object? err) =>
      err == null ? null : jsonEncode({'error': '$err'});
}
