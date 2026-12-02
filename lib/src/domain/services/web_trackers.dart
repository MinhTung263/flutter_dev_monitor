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
    ('mixpanel.com', '', 'Mixpanel'),
    ('api.segment.io', '', 'Segment'),
    ('amplitude.com', '', 'Amplitude'),
    ('sentry.io', '', 'Sentry'),
    ('mc.yandex.ru', '', 'Yandex Metrica'),
  ];

  /// Tên dịch vụ thống kê nếu [url] là yêu cầu thống kê, ngược lại `null`.
  static String? nameOf(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return null;
    final host = uri.host.toLowerCase();
    for (final (domain, path, name) in _rules) {
      final hostMatch = host == domain || host.endsWith('.$domain');
      if (hostMatch && (path.isEmpty || uri.path.startsWith(path))) {
        return name;
      }
    }
    return null;
  }
}
