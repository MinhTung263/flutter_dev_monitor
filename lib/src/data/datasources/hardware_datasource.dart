import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';

import '../../core/constants/monitor_constants.dart';
import '../../domain/entities/hardware_snapshot.dart';
import '../../domain/services/thermal_tracker.dart';
import 'ios_device_name_resolver.dart';

/// Đọc phần cứng qua MethodChannel của plugin (RAM, lưu trữ, tên máy,
/// thời gian chạy tiến trình) + đo ping bằng socket.
class HardwareDatasource {
  static const _channel = MethodChannel(MonitorConstants.hardwareChannel);

  Future<HardwareSnapshot?> fetch() async {
    try {
      final data = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getSystemHardware',
      );
      if (data == null) return null;
      final temp = (data['batteryTemp'] as num?)?.toDouble();
      return HardwareSnapshot(
        ramUsed: (data['ramUsed'] as num?)?.toDouble() ?? 0.0,
        ramTotal: (data['ramTotal'] as num?)?.toDouble() ?? 0.0,
        appDiskUsed: (data['appDiskUsed'] as num?)?.toDouble() ?? 0.0,
        diskTotal: (data['diskTotal'] as num?)?.toDouble() ?? 0.0,
        diskFree: (data['diskFree'] as num?)?.toDouble() ?? 0.0,
        ramIsAppLimit: data['ramIsAppLimit'] == true,
        isSimulator: data['isSimulator'] == true,
        deviceRam: (data['deviceRam'] as num?)?.toDouble() ?? 0.0,
        deviceRamFree: (data['deviceRamFree'] as num?)?.toDouble() ?? -1.0,
        thermal: data.containsKey('thermalState')
            ? ThermalTracker.fromIos(data['thermalState'] as int?)
            : ThermalTracker.fromAndroid(data['thermalStatus'] as int?),
        // Cảm biến không có / lỗi trả về giá trị dưới độ không tuyệt đối.
        batteryTempC: temp != null && temp > -273 ? temp : null,
      );
    } catch (_) {
      return null;
    }
  }

  /// Số ms từ lúc tiến trình khởi động tới bây giờ (null nếu không đọc được).
  Future<int?> fetchProcessUptimeMs() async {
    try {
      final v = await _channel.invokeMethod<int>('getProcessUptimeMs');
      return v;
    } catch (_) {
      return null;
    }
  }

  /// Độ trễ mạng (ms): thời gian bắt tay TCP tới `1.1.1.1:80`.
  ///
  /// * Chạy trong isolate riêng: luồng chính của app đang bận (build, parse
  ///   JSON…) không làm số đo bị đội lên, và việc đo không chiếm luồng UI.
  /// * Đo [samples] lần liên tiếp, lấy giá trị NHỎ NHẤT — lần đầu thường dính
  ///   thời gian Wi-Fi / 4G thức dậy từ chế độ tiết kiệm pin.
  Future<int?> measurePing({int samples = 3}) async {
    try {
      return await Isolate.run(() => _pingInIsolate(samples));
    } catch (_) {
      return null;
    }
  }

  static Future<int?> _pingInIsolate(int samples) async {
    int? best;
    for (var i = 0; i < samples; i++) {
      try {
        final sw = Stopwatch()..start();
        final socket = await Socket.connect(
          '1.1.1.1',
          80,
          timeout: const Duration(seconds: 2),
        );
        final ms = sw.elapsedMilliseconds;
        socket.destroy();
        if (best == null || ms < best) best = ms;
      } catch (_) {}
    }
    return best;
  }

  /// [allowNetwork]: cho phép tra tên máy online (chỉ bật khi HUD /
  /// dashboard đang dùng — bản production ẩn HUD sẽ không gọi mạng).
  Future<String> fetchDeviceModel({bool allowNetwork = false}) async {
    try {
      if (Platform.isIOS) {
        final data = await _channel.invokeMethod<Map<dynamic, dynamic>>(
          'getDeviceModel',
        );
        if (data != null) {
          final systemVersion = data['systemVersion'] as String? ?? '';
          final model = await IosDeviceNameResolver.resolve(
            machine: data['machine'] as String? ?? '',
            simulatorName: data['simulatorName'] as String? ?? '',
            simulatorModel: data['simulatorModel'] as String? ?? '',
            allowNetwork: allowNetwork,
          );
          return '$model • iOS $systemVersion';
        }
      } else if (Platform.isAndroid) {
        final model = await _channel.invokeMethod<String>('getDeviceModel');
        if (model != null) return model;
      }
    } catch (_) {}
    return Platform.isIOS ? 'iPhone' : 'Android';
  }
}
