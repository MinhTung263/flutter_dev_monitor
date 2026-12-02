import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'ios_device_map.dart';

/// Đổi mã máy iOS (vd. `iPhone18,1`) thành tên thương mại (vd. `iPhone 17 Pro`)
/// mà KHÔNG phải tự duy trì danh sách máy.
///
/// iOS không có API công khai trả tên thương mại (`UIDevice.name` từ iOS 16
/// chỉ còn "iPhone"; MobileGestalt là API riêng, dễ bị App Store từ chối) nên:
/// 1. Simulator → tên Xcode đặt sẵn (`SIMULATOR_DEVICE_NAME`), luôn đúng.
/// 2. Máy thật, khi được phép dùng mạng → tra ipsw.me (danh mục công khai mọi
///    thiết bị Apple, có máy mới ngay khi Apple phát hành firmware). Chỉ gửi
///    mã máy, mỗi mã tra một lần, timeout ngắn, chỉ đọc phần đầu phản hồi.
/// 3. Không có mạng → bảng dự phòng [kIosDeviceMap].
/// 4. Vẫn không có → "iPhone (iPhone19,1)" (họ máy + mã).
class IosDeviceNameResolver {
  IosDeviceNameResolver._();

  static const String _endpoint = 'https://api.ipsw.me/v4/device/';
  static final Map<String, String?> _onlineCache = {};
  static final RegExp _nameField = RegExp(r'"name"\s*:\s*"([^"]+)"');

  static Future<String> resolve({
    required String machine,
    String simulatorName = '',
    String simulatorModel = '',
    bool allowNetwork = false,
    Future<String?> Function(String code)? onlineLookup,
  }) async {
    if (simulatorName.trim().isNotEmpty) {
      return '${simulatorName.trim()} (Simulator)';
    }
    final code = simulatorModel.trim().isNotEmpty
        ? simulatorModel.trim()
        : machine;

    if (allowNetwork && _looksLikeAppleModelCode(code)) {
      final online = await _lookupOnline(code, onlineLookup);
      if (online != null && online.isNotEmpty) return online;
    }

    final local = kIosDeviceMap[code];
    if (local != null) return local;
    if (_looksLikeAppleModelCode(code)) return fallbackName(code);
    return code;
  }

  /// Đã có tên tra online cho [code] trong phiên này chưa (kể cả tra thất bại).
  static bool hasOnlineResult(String code) => _onlineCache.containsKey(code);

  /// "iPhone19,1" → "iPhone (iPhone19,1)"; "iPad18,3" → "iPad (iPad18,3)".
  static String fallbackName(String code) {
    final family = RegExp(r'^[A-Za-z]+').firstMatch(code)?.group(0);
    if (family == null || family.isEmpty) return code;
    return '$family ($code)';
  }

  static bool _looksLikeAppleModelCode(String code) => RegExp(
    r'^(iPhone|iPad|iPod|Watch|AppleTV|RealityDevice)\d+,\d+$',
  ).hasMatch(code);

  static Future<String?> _lookupOnline(
    String code,
    Future<String?> Function(String code)? lookup,
  ) async {
    if (_onlineCache.containsKey(code)) return _onlineCache[code];
    String? name;
    try {
      name = await (lookup ?? _fetchName)(code);
    } catch (_) {
      name = null;
    }
    _onlineCache[code] = name;
    return name;
  }

  /// Chỉ đọc tới khi gặp trường "name" (nằm đầu JSON) rồi ngắt — không tải
  /// cả danh sách firmware phía sau.
  static Future<String?> _fetchName(String code) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final req = await client
          .getUrl(Uri.parse('$_endpoint${Uri.encodeComponent(code)}?type=ipsw'))
          .timeout(const Duration(seconds: 3));
      final res = await req.close().timeout(const Duration(seconds: 3));
      if (res.statusCode != 200) return null;
      final buf = StringBuffer();
      await for (final chunk
          in res.transform(utf8.decoder).timeout(const Duration(seconds: 3))) {
        buf.write(chunk);
        final m = _nameField.firstMatch(buf.toString());
        if (m != null) return m.group(1);
        if (buf.length > 4096) break;
      }
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Chỉ dùng trong test.
  static void resetForTest() => _onlineCache.clear();
}
