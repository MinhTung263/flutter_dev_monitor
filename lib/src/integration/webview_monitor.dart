import 'dart:async';

import '../data/datasources/webview_datasource.dart';
import '../domain/services/web_request_parser.dart';
import '../presentation/controllers/monitor_controller.dart';
import 'monitor_navigator_observer.dart';

/// Đưa API do các trang trong WebView tự gọi vào danh sách API của màn đang
/// mở (nhãn "Web").
///
/// Hai đường, chỉ chạy khi HUD hoặc dashboard đang hiển thị (bản production
/// ẩn HUD không chèn gì, không đọc gì):
/// * **Đẩy**: native chèn mã ghi lại lúc trang bắt đầu tải (mọi khung, kể cả
///   `iframe`); trang gom bản ghi 250 ms rồi đẩy một lần. Bắt được cả yêu
///   cầu đầu trang và ngay trước khi chuyển trang.
/// * **Đọc định kỳ**: tìm WebView mới, lấy tên màn, và với trang đã mở trước
///   khi monitor bật (hoặc máy Android không hỗ trợ chèn lúc tải) thì bọc
///   muộn + đọc hàng đợi. Trang nào cũng đã đẩy được → đọc thưa (2 s).
class WebViewMonitor {
  WebViewMonitor({WebViewDatasource? datasource})
    : _datasource = datasource ?? WebViewDatasource();

  final WebViewDatasource _datasource;
  Timer? _timer;
  bool _busy = false;
  bool _running = false;

  /// Có trang phải đọc hàng đợi (chưa đẩy được): đọc dày để bắt kịp.
  static const Duration activeInterval = Duration(milliseconds: 700);

  /// Không có WebView, hoặc mọi trang đã đẩy qua kênh.
  static const Duration idleInterval = Duration(seconds: 2);

  void start() {
    if (_running) return;
    _running = true;
    unawaited(_startCapture());
    _schedule(idleInterval);
  }

  Future<void> _startCapture() async {
    try {
      await _datasource.startCapture(_addPage);
    } catch (_) {
      // Nền tảng không hỗ trợ / chưa có plugin native: chỉ đọc định kỳ.
    }
  }

  void stop() {
    if (!_running) return;
    _running = false;
    _timer?.cancel();
    _timer = null;
    unawaited(_datasource.stopCapture().catchError((_) {}));
  }

  void _addPage(Map<String, dynamic> page) {
    if (!_running) return;
    final screen = MonitorNavigatorObserver.currentRoute;
    final ctrl = MonitorController.instance;
    for (final item in WebRequestParser.parse(page, screen)) {
      ctrl.addLog(item);
    }
  }

  void _schedule(Duration d) {
    _timer?.cancel();
    if (!_running) return;
    _timer = Timer(d, _poll);
  }

  Future<void> _poll() async {
    if (_busy || !_running) return;
    _busy = true;
    var next = idleInterval;
    try {
      final pages = await _datasource.poll();
      for (final page in pages) {
        _addPage(page);
      }
      if (pages.any((p) => p['b'] != true)) next = activeInterval;
    } catch (_) {
      // Nền tảng không hỗ trợ / chưa có plugin native: bỏ qua.
    } finally {
      _busy = false;
      _schedule(next);
    }
  }
}
