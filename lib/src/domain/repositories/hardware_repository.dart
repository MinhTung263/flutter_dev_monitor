import '../entities/hardware_snapshot.dart';

/// Nguồn số đo phần cứng / thiết bị. Domain chỉ biết interface này; bản
/// thật (MethodChannel) nằm ở tầng data.
abstract class HardwareRepository {
  /// RAM / lưu trữ hiện tại; null nếu không đọc được.
  Future<HardwareSnapshot?> fetchSnapshot();

  /// Số ms từ lúc tiến trình khởi động (đo thời gian khởi động app).
  Future<int?> fetchProcessUptimeMs();

  /// Độ trễ mạng (ms); null nếu không có mạng.
  Future<int?> measurePing();

  /// "Tên máy • OS". [allowNetwork]: cho phép tra tên máy iOS online.
  Future<String> fetchDeviceModel({bool allowNetwork = false});
}
