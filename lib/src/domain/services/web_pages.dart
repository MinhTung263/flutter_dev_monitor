/// Chia API của WebView theo "màn web" (trang trong WebView), kể cả khi trang
/// không có tiêu đề.
///
/// Khoá của màn web là địa chỉ trang đã chuẩn hoá: tên miền + đường dẫn
/// (+ route trong `#/…` của trang một-trang), bỏ tham số `?…` và thay các
/// đoạn là mã (số, UUID, chuỗi băm) bằng `:id` — cùng một màn mở với tham
/// số / mã khác nhau vẫn là một màn.
///
/// Tên hiển thị: tên màn trang web tự khai (tiêu đề / og:title / `<h1>`),
/// không có thì dùng đường dẫn. Nhiều màn trùng tên (trang đặt một tiêu đề
/// chung cho mọi màn) → thêm đường dẫn để vẫn phân biệt được.
abstract final class WebPages {
  static final Map<String, String> _titles = {};

  static final RegExp _digits = RegExp(r'^\d+$');
  static final RegExp _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _hex = RegExp(r'^[0-9a-fA-F]{16,}$');
  static final RegExp _token = RegExp(r'^[A-Za-z0-9_\-]{24,}$');

  /// Khoá màn web của một địa chỉ trang; `null` nếu không đọc được.
  static String? keyOf(String? href) {
    if (href == null || href.isEmpty) return null;
    final uri = Uri.tryParse(href);
    if (uri == null) return null;
    final host = uri.host;
    var path = _normalizePath(uri.path);
    // Route của trang một-trang nằm sau dấu #: "#/ho-so/2", "#!/ho-so".
    final frag = uri.fragment;
    if (frag.startsWith('/') || frag.startsWith('!/')) {
      final route = frag.startsWith('!') ? frag.substring(1) : frag;
      final q = route.indexOf('?');
      final hashPath = _normalizePath(q < 0 ? route : route.substring(0, q));
      path = '${path == '/' ? '' : path}#$hashPath';
    }
    if (host.isEmpty) return path;
    return '$host$path';
  }

  static String _normalizePath(String path) {
    final segs = [
      for (final s in path.split('/'))
        if (s.isNotEmpty) _isId(s) ? ':id' : s,
    ];
    return '/${segs.join('/')}';
  }

  static bool _isId(String s) =>
      _digits.hasMatch(s) ||
      _uuid.hasMatch(s) ||
      _hex.hasMatch(s) ||
      (_token.hasMatch(s) && s.contains(RegExp(r'\d')));

  /// Ghi tên màn web do trang tự khai (theo địa chỉ trang).
  static void rememberTitles(Map<String, String> titlesByHref) {
    for (final e in titlesByHref.entries) {
      final key = keyOf(e.key);
      final title = e.value.trim();
      if (key != null && title.isNotEmpty) _titles[key] = title;
    }
  }

  static String? titleOf(String key) => _titles[key];

  /// Phần đường dẫn của khoá (bỏ tên miền); trang chủ → tên miền.
  static String pathOf(String key) {
    final i = key.indexOf('/');
    if (i <= 0) return key;
    final path = key.substring(i);
    return path == '/' ? key.substring(0, i) : path;
  }

  /// Tên hiển thị của màn web.
  static String labelOf(String key) {
    final title = _titles[key];
    if (title == null) return pathOf(key);
    var shared = false;
    for (final e in _titles.entries) {
      if (e.key != key && e.value == title) {
        shared = true;
        break;
      }
    }
    return shared ? '$title · ${pathOf(key)}' : title;
  }

  static void clear() => _titles.clear();
}
