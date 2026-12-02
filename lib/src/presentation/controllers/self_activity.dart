import 'dart:collection';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/scheduler.dart';

/// Ghi nhận lúc DevMonitor TỰ làm việc trên luồng UI (kéo / bấm HUD, panel
/// co giãn, mở / đóng dashboard, hộp xác nhận…) để các số đo của app chính
/// (FPS, jank, đứng hình) không bị cộng phần của monitor vào.
///
/// * Frame: mỗi frame vẽ trong lúc monitor "bận" được ghi số thứ tự
///   ([PlatformDispatcher.frameData]) — trùng với `FrameTiming.frameNumber`,
///   nên bộ đo FPS bỏ đúng các frame đó.
/// * Đứng hình: một lần luồng chính bị chặn mà chồng lên khoảng monitor bận
///   thì không tính cho app.
class MonitorSelfActivity {
  MonitorSelfActivity({this.isDashboardOpen});

  /// Dashboard mở = monitor chiếm màn hình → mọi frame / chặn luồng là của
  /// monitor.
  bool Function()? isDashboardOpen;

  /// Thời gian đệm sau mỗi lần monitor làm việc (hiệu ứng co giãn, chuyển
  /// trang của monitor ~300ms).
  static const Duration tail = Duration(milliseconds: 700);
  static const int _maxFrames = 512;

  final Stopwatch _clock = Stopwatch()..start();
  static const int _never = -1 << 40;
  int _busyUntilMs = _never;
  int _lastBusyMs = _never;
  int _pointers = 0;
  int _lastPointerMs = -1;
  final Queue<int> _frameOrder = Queue<int>();
  final Set<int> _frames = <int>{};
  bool _frameHookInstalled = false;

  int get nowMs => _clock.elapsedMilliseconds;

  /// Monitor đang làm việc (hoặc vừa xong trong [tail]).
  bool get isBusy {
    final dash = isDashboardOpen?.call() ?? false;
    // Lỡ mất sự kiện nhấc tay (HUD bị ẩn giữa chừng) → không kẹt "bận".
    if (_pointers > 0 && nowMs - _lastPointerMs > 10000) _pointers = 0;
    final busy = dash || _pointers > 0 || nowMs <= _busyUntilMs;
    if (busy) _lastBusyMs = nowMs;
    return busy;
  }

  /// Đánh dấu monitor vừa làm việc; [span] = thời gian dự kiến còn bận.
  void mark([Duration span = tail]) {
    final until = nowMs + span.inMilliseconds;
    if (until > _busyUntilMs) _busyUntilMs = until;
    _lastBusyMs = nowMs;
    _installFrameHook();
  }

  /// Ngón tay đang đặt trên HUD (kéo, giữ…) — bận suốt thời gian chạm.
  void pointerDown() {
    _pointers++;
    _lastPointerMs = nowMs;
    mark();
  }

  void pointerUp() {
    if (_pointers > 0) _pointers--;
    mark();
  }

  /// Khoảng [fromMs, toMs] (theo [nowMs]) có chồng lên lúc monitor bận không.
  bool overlaps(int fromMs, int toMs) {
    if (isBusy) return true;
    return _lastBusyMs >= fromMs - tail.inMilliseconds && _lastBusyMs <= toMs;
  }

  /// Frame [frameNumber] được vẽ trong lúc monitor bận.
  bool isSelfFrame(int frameNumber) => _frames.contains(frameNumber);

  void _installFrameHook() {
    if (_frameHookInstalled) return;
    _frameHookInstalled = true;
    // Chi phí mỗi frame: một phép so sánh khi monitor không bận.
    SchedulerBinding.instance.addPersistentFrameCallback(_recordFrame);
  }

  void _recordFrame(Duration _) {
    if (!isBusy) return;
    final n = PlatformDispatcher.instance.frameData.frameNumber;
    if (n < 0 || !_frames.add(n)) return;
    _frameOrder.addLast(n);
    if (_frameOrder.length > _maxFrames) {
      _frames.remove(_frameOrder.removeFirst());
    }
  }

  void clear() {
    _frames.clear();
    _frameOrder.clear();
  }
}
