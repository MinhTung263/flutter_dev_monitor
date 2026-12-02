/// Loại yêu cầu: API nghiệp vụ hay thứ khác (thống kê, tệp tĩnh, kết nối,
/// tải trang) — để lọc danh sách và không tính thứ khác vào thời gian tải.
enum RequestKind { api, tracker, staticFile, socket, page }

abstract final class RequestKinds {
  static final RegExp _staticExt = RegExp(
    r'\.(m?js|css|map|png|jpe?g|gif|webp|avif|svg|ico|bmp|woff2?|ttf|otf|eot|'
    r'html?|txt|wasm|mp4|webm|mp3|wav|ogg|pdf)$',
    caseSensitive: false,
  );

  /// Thư mục thường chứa tệp tĩnh (tệp dịch, cấu hình giao diện…).
  static final RegExp _staticDir = RegExp(
    r'/(i18n|l10n|locales?|lang|langs|languages|translations|assets|static|'
    r'public|_next/static|build|dist|fonts?|images?|img|icons?)/',
    caseSensitive: false,
  );

  static final RegExp _staticContentType = RegExp(
    r'^(text/(html|css|javascript)|application/(javascript|x-javascript|wasm)|'
    r'image/|font/|audio/|video/)',
    caseSensitive: false,
  );

  /// [source]: nguồn bản ghi của WebView (`fetch`, `xhr`, `doc`, `ws`…);
  /// `null` với API gọi qua Dio của app.
  static RequestKind classify({
    required String url,
    required String method,
    required bool isTracker,
    String? source,
    Map<String, String> responseHeaders = const {},
  }) {
    if (isTracker) return RequestKind.tracker;
    if (source == null) return RequestKind.api;
    if (source == 'doc') return RequestKind.page;
    if (source == 'ws' ||
        source == 'sse' ||
        method == 'WS' ||
        method == 'SSE') {
      return RequestKind.socket;
    }
    final path = Uri.tryParse(url)?.path ?? url;
    if (_staticExt.hasMatch(path)) return RequestKind.staticFile;
    if (path.toLowerCase().endsWith('.json') &&
        (_staticDir.hasMatch(path) || path.endsWith('manifest.json'))) {
      return RequestKind.staticFile;
    }
    for (final e in responseHeaders.entries) {
      if (e.key.toLowerCase() == 'content-type' &&
          _staticContentType.hasMatch(e.value.trim())) {
        return RequestKind.staticFile;
      }
    }
    return RequestKind.api;
  }
}
