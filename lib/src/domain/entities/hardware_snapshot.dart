import '../services/thermal_tracker.dart';

/// Ảnh chụp phần cứng tại một thời điểm. Chú ý đơn vị khác nhau: RAM và
/// dung lượng của app tính bằng MB, ổ đĩa của máy tính bằng GB.
class HardwareSnapshot {
  /// RAM app đang dùng (MB).
  final double ramUsed;

  /// RAM tổng (MB) — xem [ramIsAppLimit].
  final double ramTotal;

  /// Dữ liệu của app trên ổ đĩa (MB).
  final double appDiskUsed;

  /// Dung lượng ổ đĩa của máy (GB).
  final double diskTotal;

  /// Dung lượng còn trống của máy (GB).
  final double diskFree;

  /// iOS máy thật: [ramTotal] là giới hạn RAM hệ điều hành cấp cho app
  /// (vượt là bị jetsam kill), không phải RAM cả máy.
  final bool ramIsAppLimit;
  final bool isSimulator;

  /// RAM vật lý của cả máy (MB); simulator: RAM của máy Mac. 0 = không rõ.
  final double deviceRam;

  /// RAM cả máy còn dùng được (MB); âm = không đọc được.
  final double deviceRamFree;

  /// Mức nóng của máy theo hệ điều hành.
  final ThermalLevel thermal;

  /// Nhiệt độ pin (°C) — chỉ Android; `null` khi không có.
  final double? batteryTempC;

  const HardwareSnapshot({
    required this.ramUsed,
    required this.ramTotal,
    required this.appDiskUsed,
    required this.diskTotal,
    this.diskFree = 0.0,
    this.ramIsAppLimit = false,
    this.isSimulator = false,
    this.deviceRam = 0.0,
    this.deviceRamFree = -1.0,
    this.thermal = ThermalLevel.unknown,
    this.batteryTempC,
  });
}
