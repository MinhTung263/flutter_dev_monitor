import 'dart:collection';
import 'dart:math' as math;

/// Đo FPS thực tế từ dấu thời gian vsync của từng frame ([FrameTiming]).
///
/// Hai vấn đề của cách đo cũ mà lớp này xử lý:
///
/// 1. **Tần số mục tiêu sai.** `display.refreshRate` là tần số màn hình, không
///    phải tần số app đang chạy. iPhone ProMotion / máy Android 90–120Hz thường
///    vẫn chạy Flutter ở 60Hz (thiếu `CADisableMinimumFrameDurationOnPhone`, chế
///    độ tiết kiệm pin…), nên ngân sách 8.3ms làm gần như mọi frame bị tính là
///    jank. Ở đây tần số mục tiêu được suy ra từ khoảng cách vsync nhỏ nhất quan
///    sát được (phân vị 10%), làm tròn về mức chuẩn và không vượt màn hình.
///
/// 2. **FPS không phải số khung hình.** Cách cũ suy FPS từ thời gian build/raster
///    của từng frame, nên animation bị rớt nửa số frame vẫn có thể báo ~60.
///    Khi đang có chuỗi frame liên tục (scroll, animation), FPS = số frame thật
///    trong 1 giây gần nhất. Khi frame thưa (UI tĩnh, thỉnh thoảng cập nhật) thì
///    đếm frame không có nghĩa, dùng FPS hiệu dụng do caller cung cấp.
class FrameRateMeter {
  /// Hai frame cách nhau quá mức này coi như UI đã nghỉ → bắt đầu chuỗi mới.
  static const int _gapUs = 250000;
  static const int _windowUs = 1000000;
  static const int _maxIntervals = 120;
  static const List<double> _standardHz = [30, 48, 60, 72, 90, 120, 144];

  final ListQueue<int> _window = ListQueue<int>();
  final ListQueue<int> _intervals = ListQueue<int>();
  int? _lastVsyncUs;
  double _detectedHz = 0;

  /// Tần số màn hình do hệ điều hành báo (trần trên của [targetHz]).
  double displayHz = 60;

  /// Tần số app thực sự đang render. Chưa đủ dữ liệu thì lấy
  /// min(màn hình, 60) để không báo jank oan lúc đầu.
  double get targetHz {
    final display = displayHz.clamp(30.0, 144.0).toDouble();
    if (_detectedHz <= 0) return math.min(display, 60.0);
    return math.min(_detectedHz, display);
  }

  /// Ngân sách thời gian cho một frame (µs) theo [targetHz].
  int get targetBudgetUs => (1000000.0 / targetHz).round();

  void addFrame(int vsyncUs) {
    final last = _lastVsyncUs;
    if (last != null) {
      final d = vsyncUs - last;
      if (d <= 0) return; // trùng / sai thứ tự
      if (d > _gapUs) {
        _window.clear();
      } else if (d < 50000) {
        _intervals.addLast(d);
        if (_intervals.length > _maxIntervals) _intervals.removeFirst();
        _updateDetectedHz();
      }
    }
    _lastVsyncUs = vsyncUs;
    _window.addLast(vsyncUs);
    while (_window.isNotEmpty && vsyncUs - _window.first > _windowUs) {
      _window.removeFirst();
    }
  }

  void _updateDetectedHz() {
    if (_intervals.length < 10) return;
    final sorted = _intervals.toList()..sort();
    final p10 = sorted[(sorted.length * 0.1).floor()];
    final observed = 1000000.0 / p10;
    final display = displayHz.clamp(30.0, 144.0) + 2;
    double best = _standardHz.first;
    for (final hz in _standardHz) {
      if (hz > display) break;
      if ((hz - observed).abs() < (best - observed).abs()) best = hz;
    }
    // Chỉ tăng, không giảm: một đoạn bị rớt frame liên tục (30fps) không được
    // kéo mục tiêu xuống 30 rồi che mất jank.
    if (best > _detectedHz) _detectedHz = best;
  }

  /// FPS hiện tại. [effectiveFps] dùng khi không có chuỗi frame liên tục.
  double fps({required double effectiveFps}) {
    if (_window.length >= 4) {
      final span = _window.last - _window.first;
      if (span >= 100000) {
        // Chỉ coi là "đang chạy liên tục" khi khoảng cách trung vị giữa các
        // frame ≤ 2.5 lần chu kỳ mục tiêu; frame thưa (timer 100ms…) bỏ qua.
        final list = _window.toList();
        final gaps = <int>[
          for (var i = 1; i < list.length; i++) list[i] - list[i - 1],
        ]..sort();
        final median = gaps[gaps.length ~/ 2];
        if (median <= targetBudgetUs * 2.5) {
          final measured = (list.length - 1) * 1000000.0 / span;
          return measured.clamp(1.0, targetHz).toDouble();
        }
      }
    }
    return effectiveFps.clamp(1.0, targetHz).toDouble();
  }

  void reset() {
    _window.clear();
    _intervals.clear();
    _lastVsyncUs = null;
    _detectedHz = 0;
  }
}
