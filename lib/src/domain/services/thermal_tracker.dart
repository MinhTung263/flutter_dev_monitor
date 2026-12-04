/// Mức nóng của máy theo hệ điều hành — chính mức mà iOS / Android dùng để
/// tự hạ xung CPU / GPU (FPS tụt dù code không đổi).
enum ThermalLevel {
  /// Không đọc được (máy cũ, simulator…).
  unknown,
  normal,

  /// Ấm: hệ điều hành bắt đầu hạn chế việc nền.
  fair,

  /// Nóng: bắt đầu hạ xung — app có thể giật.
  serious,

  /// Rất nóng: hạ xung mạnh, có thể tắt tính năng / tắt máy.
  critical;

  bool get isHot => index >= serious.index;
}

/// Theo dõi nhiệt của máy trong phiên: mức hiện tại, nhiệt độ pin (Android),
/// mức nóng nhất theo từng màn và lần đầu máy bị nóng. Thuần Dart, chỉ cập
/// nhật theo lượt đọc phần cứng có sẵn (không thêm vòng lặp).
class ThermalTracker {
  ThermalLevel level = ThermalLevel.unknown;

  /// Nhiệt độ pin (°C) — chỉ Android; `null` khi không có.
  double? batteryTempC;

  /// Simulator / emulator: số liệu nhiệt là giả, không hiển thị như thật.
  bool isSimulator = false;

  /// Mức nóng nhất trong phiên.
  ThermalLevel peak = ThermalLevel.unknown;

  /// Nhiệt độ pin cao nhất trong phiên (°C).
  double? peakBatteryTempC;

  /// Lần đầu máy chuyển sang Nóng / Rất nóng (và ở màn nào).
  DateTime? firstHotAt;
  String? firstHotScreen;

  final Map<String, ThermalLevel> _peakByScreen = {};

  /// Màn có mức nóng cao nhất (bỏ qua mức bình thường); `null` nếu chưa có.
  MapEntry<String, ThermalLevel>? get hottestScreen {
    MapEntry<String, ThermalLevel>? best;
    for (final e in _peakByScreen.entries) {
      if (e.value.index <= ThermalLevel.normal.index) continue;
      if (best == null || e.value.index > best.value.index) best = e;
    }
    return best;
  }

  /// iOS `ProcessInfo.thermalState`: 0 nominal … 3 critical.
  static ThermalLevel fromIos(int? state) => switch (state) {
    0 => ThermalLevel.normal,
    1 => ThermalLevel.fair,
    2 => ThermalLevel.serious,
    3 => ThermalLevel.critical,
    _ => ThermalLevel.unknown,
  };

  /// Android `PowerManager.currentThermalStatus`: 0 none, 1 light,
  /// 2 moderate, 3 severe, 4 critical, 5 emergency, 6 shutdown.
  static ThermalLevel fromAndroid(int? status) => switch (status) {
    0 => ThermalLevel.normal,
    1 || 2 => ThermalLevel.fair,
    3 => ThermalLevel.serious,
    final int s when s >= 4 => ThermalLevel.critical,
    _ => ThermalLevel.unknown,
  };

  /// Ghi một lượt đọc. [screen]: màn đang mở (`null` = không gán cho màn
  /// nào, vd. đang ở dashboard).
  void record({
    required ThermalLevel level,
    double? batteryTempC,
    required bool isSimulator,
    String? screen,
    DateTime? at,
  }) {
    this.isSimulator = isSimulator;
    this.level = level;
    this.batteryTempC = batteryTempC;
    if (isSimulator) return;
    if (batteryTempC != null &&
        (peakBatteryTempC == null || batteryTempC > peakBatteryTempC!)) {
      peakBatteryTempC = batteryTempC;
    }
    if (level.index > peak.index) peak = level;
    if (level.isHot && firstHotAt == null) {
      firstHotAt = at ?? DateTime.now();
      firstHotScreen = screen;
    }
    if (screen != null && level != ThermalLevel.unknown) {
      final prev = _peakByScreen[screen];
      if (prev == null || level.index > prev.index) {
        _peakByScreen[screen] = level;
      }
    }
  }

  void clear() {
    peak = level;
    peakBatteryTempC = batteryTempC;
    firstHotAt = null;
    firstHotScreen = null;
    _peakByScreen.clear();
  }
}
