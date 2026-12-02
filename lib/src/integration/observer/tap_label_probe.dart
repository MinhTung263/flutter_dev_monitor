part of '../monitor_navigator_observer.dart';

/// Suy tên màn từ chữ của nút vừa bấm (màn không có tiêu đề hiển thị).
abstract final class _TapLabelProbe {
  // ── Tên màn suy từ nút vừa bấm ─────────────────────────────────────────
  //
  // Có màn không hiển thị tiêu đề (vd. Bán hàng bản tablet không có AppBar) nên
  // không dò được từ giao diện. Người dùng vào màn đó bằng cách bấm một nút /
  // ô menu có chữ ("Bán hàng") → ghi lại chữ của nút vừa bấm; nếu ngay sau đó
  // mở màn mới mà màn đó không có tiêu đề, dùng chữ này làm tên màn. Tiêu đề
  // AppBar (nếu có) vẫn được ưu tiên và sẽ ghi đè.
  static String? _lastTapLabel;
  static DateTime _lastTapTime = DateTime.fromMillisecondsSinceEpoch(0);
  static const Duration _tapLabelWindow = Duration(milliseconds: 1500);

  /// Gọi khi người dùng nhấc ngón tay (chỉ khi DevMonitor đang hoạt động).
  /// Rẻ: một lần hit-test + duyệt cây render nhỏ của nút được bấm.
  static void record(PointerEvent event) {
    if (!MonitorController.instance.isMonitoringActive) return;
    try {
      final label = _labelAt(event.position, event.viewId);
      _lastTapLabel = label;
      _lastTapTime = DateTime.now();
    } catch (_) {
      _lastTapLabel = null;
    }
  }

  /// Chữ của nút vừa bấm, nếu vừa bấm trong [_tapLabelWindow].
  static String? _recentTapLabel() {
    final label = _lastTapLabel;
    if (label == null) return null;
    if (DateTime.now().difference(_lastTapTime) > _tapLabelWindow) return null;
    _lastTapLabel = null; // chỉ dùng cho MỘT lần chuyển màn
    return label;
  }

  static String? _labelAt(Offset position, int viewId) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, position, viewId);
    final view = WidgetsBinding.instance.platformDispatcher.view(id: viewId);
    final screen = view == null
        ? null
        : view.physicalSize / view.devicePixelRatio;
    final maxArea = screen == null
        ? double.infinity
        : screen.width * screen.height * 0.25;

    // Đích bấm sâu nhất có xử lý chạm (GestureDetector / InkWell / nút…) và
    // không quá lớn (bỏ qua vùng nhận chạm phủ cả màn).
    for (final entry in result.path) {
      final target = entry.target;
      if (target is! RenderBox || !target.hasSize || !target.attached) {
        continue;
      }
      final isTappable =
          target is RenderPointerListener ||
          target is RenderSemanticsGestureHandler ||
          target.runtimeType.toString().contains('MouseRegion');
      if (!isTappable) continue;
      final area = target.size.width * target.size.height;
      if (area > maxArea) return null;
      final text = _firstTextIn(target);
      if (text != null) return text;

      // Nút chỉ có icon (vd. nút tròn "Bán hàng" ở thanh dưới bản tablet):
      // nhãn thường nằm ngay dưới / trên nút ở nhánh widget khác → dò chữ
      // tại vài điểm sát mép dưới rồi mép trên của nút.
      return _labelNear(target, viewId);
    }
    return null;
  }

  static String? _labelNear(RenderBox target, int viewId) {
    final topLeft = target.localToGlobal(Offset.zero);
    final rect = topLeft & target.size;
    final cx = rect.center.dx;
    final probes = <Offset>[
      for (final d in const [6.0, 14.0, 24.0, 34.0, 46.0, 60.0])
        Offset(cx, rect.bottom + d),
      for (final d in const [6.0, 14.0, 24.0]) Offset(cx, rect.top - d),
    ];
    for (final p in probes) {
      final r = HitTestResult();
      WidgetsBinding.instance.hitTestInView(r, p, viewId);
      for (final e in r.path) {
        final t = e.target;
        if (t is RenderParagraph) {
          final text = t.text.toPlainText().replaceAll('\n', ' ').trim();
          if (_isLabelLike(text)) return text;
        } else if (t is RenderBox &&
            t.hasSize &&
            t.size.width * t.size.height < 40000) {
          // Chữ có thể không tự nhận hit-test (vd. nằm trong FittedBox):
          // đọc chữ trong khối nhỏ chứa điểm dò.
          final text = _firstTextIn(t);
          if (text != null) return text;
        }
      }
    }
    return null;
  }

  static String? _firstTextIn(RenderObject root) {
    String? found;
    var visited = 0;
    void visit(RenderObject node) {
      if (found != null || visited > 200) return;
      visited++;
      if (node is RenderParagraph) {
        final t = node.text.toPlainText().replaceAll('\n', ' ').trim();
        if (_isLabelLike(t)) {
          found = t;
          return;
        }
      }
      node.visitChildren(visit);
    }

    visit(root);
    return found;
  }

  /// Chữ trông như tên màn: có chữ cái, 2–40 ký tự, không phải số / giá tiền.
  static bool _isLabelLike(String t) {
    if (t.length < 2 || t.length > 40) return false;
    if (!RegExp(r'[A-Za-zÀ-ỹ]').hasMatch(t)) return false;
    if (RegExp(r'^[\d\s.,:%₫đ+-]+$').hasMatch(t)) return false;
    return !MonitorNavigatorObserver._looksLikeRawLocalizationKey(t);
  }
}
