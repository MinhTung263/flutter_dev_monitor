/// Nhận ra yêu cầu gửi thống kê / quảng cáo / theo dõi lỗi (Google
/// Analytics, Tag Manager, Facebook Pixel…) theo tên miền + đường dẫn.
///
/// Những yêu cầu này do thư viện của trang tự gửi (không phải API nghiệp vụ),
/// thường không có nội dung phản hồi (204) và gửi lặp lại — monitor vẫn liệt
/// kê nhưng không tính vào thời gian tải / chu kỳ thao tác của màn.
abstract final class WebTrackers {
  /// (đuôi tên miền, đầu đường dẫn hoặc '' = mọi đường dẫn, tên hiển thị)
  static const List<(String, String, String)> _rules = [
    ('google-analytics.com', '', 'Google Analytics'),
    ('analytics.google.com', '', 'Google Analytics'),
    ('googletagmanager.com', '', 'Google Tag Manager'),
    ('doubleclick.net', '', 'Google Ads'),
    ('googleadservices.com', '', 'Google Ads'),
    ('googlesyndication.com', '', 'Google Ads'),
    ('firebaselogging-pa.googleapis.com', '', 'Firebase'),
    ('facebook.com', '/tr', 'Facebook Pixel'),
    ('connect.facebook.net', '', 'Facebook Pixel'),
    ('clarity.ms', '', 'Microsoft Clarity'),
    ('hotjar.com', '', 'Hotjar'),
    ('hotjar.io', '', 'Hotjar'),
    ('analytics.tiktok.com', '', 'TikTok Pixel'),
    // SDK của TikTok / ByteDance: bảo mật (mssdk, /web/report), giám sát
    // lỗi + ghi lại phiên (Slardar, mon*), thống kê (Tea, mcs*).
    ('byteoversea.com', '', 'TikTok SDK'),
    ('byteintlapi.com', '', 'TikTok SDK'),
    ('tiktokw.us', '', 'TikTok SDK'),
    ('tiktokv.com', '', 'TikTok SDK'),
    ('tiktokv.us', '', 'TikTok SDK'),
    ('mixpanel.com', '', 'Mixpanel'),
    ('api.segment.io', '', 'Segment'),
    ('amplitude.com', '', 'Amplitude'),
    ('sentry.io', '', 'Sentry'),
    ('mc.yandex.ru', '', 'Yandex Metrica'),
    ('browser-intake-datadoghq.com', '', 'Datadog'),
    ('newrelic.com', '', 'New Relic'),
    ('nr-data.net', '', 'New Relic'),
  ];

  /// Tên miền con dành riêng cho thống kê / giám sát (`analytics-ipv6.…`,
  /// `mon-va.…`, `mssdk-sg.…`, `stats.…`). Chỉ áp dụng cho yêu cầu của
  /// WebView để không lọc nhầm API của app.
  static final RegExp _trackerLabel = RegExp(
    r'^(analytics|stats|metrics|telemetry|tracking|tracker|collect|collector|'
    r'rum|beacon|beacons|mon|mcs|mssdk|slardar|sentry|log|logs|logging)'
    r'(-[a-z0-9-]*|\d*)$',
  );

  /// Đường dẫn thống kê / giám sát quen thuộc (chỉ áp dụng cho WebView).
  static final RegExp _trackerPath = RegExp(
    r'(^/(g|j)/collect$|/monitor_browser/|/monitor_web/|/slardar/|'
    r'^/web/report$|^/webid$|/session_replay/)',
  );

  /// Tên dịch vụ thống kê nếu [url] là yêu cầu thống kê, ngược lại `null`.
  /// [web]: yêu cầu do trang trong WebView gọi — xét thêm tên miền con và
  /// đường dẫn thống kê quen thuộc.
  static String? nameOf(String url, {bool web = false}) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return null;
    final host = uri.host.toLowerCase();
    for (final (domain, path, name) in _rules) {
      final hostMatch = host == domain || host.endsWith('.$domain');
      if (hostMatch && (path.isEmpty || uri.path.startsWith(path))) {
        return name;
      }
    }
    if (!web) return null;
    if (_trackerLabel.hasMatch(host.split('.').first) ||
        _trackerPath.hasMatch(uri.path)) {
      return host;
    }
    return null;
  }
}
