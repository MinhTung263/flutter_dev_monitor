import 'package:flutter/scheduler.dart';

import '../domain/services/api_origin.dart';

/// Học khung stack của `SchedulerBinding.handleDrawFrame` tại hai chỗ:
/// chỗ gọi callback lúc dựng khung hình (persistent: build / layout / paint)
/// và chỗ gọi callback sau khung hình (`addPostFrameCallback`).
///
/// Cách học: trong CÙNG một khung hình, chụp stack trong một persistent
/// callback và một post-frame callback của monitor. Phần dưới của hai stack
/// (từ engine lên tới `handleDrawFrame`) trùng nhau; khung đầu tiên khác nhau
/// tính từ dưới lên chính là `handleDrawFrame` tại hai chỗ gọi đó.
///
/// Một API được gọi đồng bộ trong lúc dựng màn (initState, onInit trong
/// binding…) có khung "dựng" trong stack; gọi trong onReady /
/// addPostFrameCallback có khung "sau khung hình". So theo nội dung khung
/// (tên + dòng, hoặc địa chỉ khi bản build bị obfuscate) nên luôn khớp, và
/// không phụ thuộc interceptor của monitor đứng thứ mấy trong Dio.
abstract final class FramePhaseProbe {
  static bool _started = false;
  static bool _learned = false;
  static StackTrace? _persistent;

  static bool get learned => _learned;

  /// Gọi bất cứ lúc nào sau khi binding đã khởi tạo; chỉ chạy một lần.
  static void ensureStarted() {
    if (_started) return;
    _started = true;
    try {
      final binding = SchedulerBinding.instance;
      // Persistent callback không gỡ được: sau khi học xong chỉ còn một
      // phép so sánh bool mỗi khung hình.
      binding.addPersistentFrameCallback((_) {
        if (_learned || _persistent != null) return;
        _persistent = StackTrace.current;
        // Đăng ký trong lúc đang chạy persistent callback → chạy ở cuối
        // CHÍNH khung hình này.
        binding.addPostFrameCallback((_) {
          final persistent = _persistent;
          _persistent = null;
          if (persistent == null) return;
          _learn(persistent.toString(), StackTrace.current.toString());
        });
      });
    } catch (_) {
      _started = false;
    }
  }

  static void _learn(String persistent, String postFrame) {
    final sites = learnSites(persistent, postFrame);
    if (sites == null) return; // thử lại ở khung hình sau
    ApiOrigin.buildFrameSites = {sites.build};
    ApiOrigin.postFrameSites = {sites.post};
    _learned = true;
  }

  /// Tìm khung khác nhau đầu tiên tính từ dưới lên của hai stack. Trả về
  /// `null` nếu không tách được (stack lạ).
  static ({String build, String post})? learnSites(
    String persistent,
    String postFrame,
  ) {
    List<String> tokens(String t) => [
      for (final l in t.split('\n')) ?ApiOrigin.frameToken(l),
    ];
    final a = tokens(persistent);
    final b = tokens(postFrame);
    var i = a.length - 1;
    var j = b.length - 1;
    while (i >= 0 && j >= 0 && a[i] == b[j]) {
      i--;
      j--;
    }
    // Cần có phần chung bên dưới và còn ít nhất một khung riêng mỗi bên
    // (khung riêng trên cùng là callback của chính monitor).
    if (i < 1 || j < 1 || i == a.length - 1) return null;
    if (a[i] == b[j]) return null;
    return (build: a[i], post: b[j]);
  }
}
