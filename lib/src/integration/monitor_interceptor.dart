import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../domain/entities/api_log_item.dart';
import '../presentation/controllers/monitor_controller.dart';
import 'frame_phase_probe.dart';
import 'monitor_navigator_observer.dart';

/// An interceptor for Dio HTTP client that automatically captures
/// request, response, and error logs for DevMonitor.
class MonitorInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    try {
      final isActive = MonitorController.instance.isMonitoringActive;
      // Màn mới mở chưa vẽ xong khung hình đầu → dùng khi stack không cho
      // biết API gọi ở Init hay Ready.
      FramePhaseProbe.ensureStarted();
      options.extra['before_first_frame'] =
          !MonitorNavigatorObserver.routeFirstFrameShown;
      options.extra['req_headers'] = _flattenHeaders(options.headers);
      final mergedQuery = <String, dynamic>{
        ...options.uri.queryParameters,
        ...options.queryParameters,
      };
      options.extra['query_params'] = _flattenMap(mergedQuery);
      if (isActive) {
        final sw = Stopwatch()..start();
        options.extra['req_body'] = _encodeBody(options.data);
        // Body lớn: mã hoá tốn luồng UI — là việc của monitor, không tính
        // vào "đứng hình" của app.
        if (sw.elapsedMilliseconds > 16) {
          MonitorController.instance.selfActivity.mark(Duration.zero);
        }
      } else {
        // DevMonitor đang ẩn (bản prod/staging): KHÔNG jsonEncode body ngay trên
        // luồng UI cho mọi request (request lớn như đồng bộ đơn tốn hàng chục
        // ms) — chỉ mã hoá khi có người mở xem log.
        final data = options.data;
        options.extra['req_body_builder'] = data == null
            ? null
            : () => _encodeBody(data);
      }

      final explicitScreen =
          options.extra['_dev_screen_origin'] ?? options.extra['screen'];
      final requestScreen =
          (explicitScreen ?? MonitorNavigatorObserver.currentRoute).toString();
      options.extra['request_screen'] = requestScreen;

      final startInfo = MonitorController.instance.onApiRequestStart(
        requestScreen,
      );
      options.extra['request_phase'] = startInfo.phase;
      options.extra['request_cycle'] = startInfo.cycle;
    } catch (_) {}
    // Mốc nhận byte đầu / byte cuối của phản hồi: Dio gọi onReceiveProgress
    // cho từng phần dữ liệu ngay khi đọc từ mạng — TRƯỚC khi giải mã JSON và
    // trước các interceptor đứng trước monitor (Dio chạy onResponse theo thứ
    // tự thêm). Nhờ vậy thời gian API là thời gian mạng thật, không phụ thuộc
    // monitor đứng thứ mấy. Vẫn gọi tiếp callback của app (nếu có).
    try {
      final net = _NetTiming();
      options.extra[_NetTiming.key] = net;
      final appCallback = options.onReceiveProgress;
      options.onReceiveProgress = (received, total) {
        final now = DateTime.now().millisecondsSinceEpoch;
        net.first ??= now;
        net.last = now;
        appCallback?.call(received, total);
      };
    } catch (_) {}
    // Bấm giờ SAU phần việc của monitor ở trên → thời gian API không bị cộng
    // chi phí của chính monitor.
    options.extra['request_time'] = DateTime.now().millisecondsSinceEpoch;
    super.onRequest(options, handler);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    // Chốt giờ kết thúc TRƯỚC mọi việc của monitor (ước lượng size, header…).
    final endMs = DateTime.now().millisecondsSinceEpoch;
    try {
      final rawData = response.data;
      _sendToMonitor(
        response.requestOptions,
        response.statusCode ?? 200,
        endMs: endMs,
        responseBytes: _estimateBytes(response),
        responseHeaders: _flattenListHeaders(response.headers.map),
        responseBodyBuilder: rawData == null
            ? null
            : () => _encodeBody(rawData),
      );
    } catch (_) {}
    super.onResponse(response, handler);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final endMs = DateTime.now().millisecondsSinceEpoch;
    try {
      final rawData = err.response?.data;
      _sendToMonitor(
        err.requestOptions,
        err.response?.statusCode ?? 500,
        endMs: endMs,
        responseHeaders: err.response != null
            ? _flattenListHeaders(err.response!.headers.map)
            : const {},
        responseBodyBuilder: rawData == null
            ? null
            : () => _encodeBody(rawData),
      );
    } catch (_) {}
    super.onError(err, handler);
  }

  void _sendToMonitor(
    RequestOptions options,
    int statusCode, {
    required int endMs,
    int responseBytes = 0,
    Map<String, String> responseHeaders = const {},
    String? responseBody,
    String? Function()? responseBodyBuilder,
  }) {
    final startTime =
        options.extra['request_time'] as int? ??
        DateTime.now().millisecondsSinceEpoch;
    final requestScreen =
        options.extra['request_screen'] as String? ??
        MonitorNavigatorObserver.currentRoute;
    final preassignedPhase = options.extra['request_phase'] as String?;
    final preassignedCycle = options.extra['request_cycle'] as int?;

    // Có mốc tải xong (phản hồi có nội dung): thời gian API = thời gian mạng;
    // phần sau đó là app xử lý. Không có (204, lỗi kết nối…): như cũ.
    final net = options.extra[_NetTiming.key];
    var netEnd = endMs;
    int? waitMs, downloadMs, appMs;
    if (net is _NetTiming && net.first != null && net.last != null) {
      final first = net.first!.clamp(startTime, endMs);
      netEnd = net.last!.clamp(first, endMs);
      waitMs = first - startTime;
      downloadMs = netEnd - first;
      appMs = endMs - netEnd;
    }

    MonitorController.instance.addLog(
      ApiLogItem(
        url: options.uri.toString(),
        method: options.method.toUpperCase(),
        statusCode: statusCode,
        duration: netEnd - startTime < 0 ? 0 : netEnd - startTime,
        waitMs: waitMs,
        downloadMs: downloadMs,
        appMs: appMs,
        responseBytes: responseBytes,
        screen: requestScreen,
        timestamp: DateTime.fromMillisecondsSinceEpoch(startTime),
        callerName: options.extra['caller_name'] as String? ?? 'unknown',
        // Stack Dio chụp NGAY tại chỗ app gọi dio.get/post — còn đủ chuỗi
        // hàm async (onInit → loadData…). Chỉ giữ tham chiếu; phân tích khi
        // có người xem. Dio đánh dấu @internal nhưng đã ổn định suốt Dio 5
        // (DioException dùng chính nó); thiếu thì chia theo thời điểm gọi.
        // ignore: invalid_use_of_internal_member
        sourceStackTrace: options.sourceStackTrace,
        startedBeforeFirstFrame:
            options.extra['before_first_frame'] as bool? ?? false,
        queryParams:
            options.extra['query_params'] as Map<String, String>? ?? {},
        requestHeaders:
            options.extra['req_headers'] as Map<String, String>? ?? {},
        requestBody: options.extra['req_body'] as String?,
        requestBodyBuilder:
            options.extra['req_body_builder'] as String? Function()?,
        responseHeaders: responseHeaders,
        responseBody: responseBody,
        responseBodyBuilder: responseBodyBuilder,
      ),
      preassignedPhase: preassignedPhase,
      preassignedCycle: preassignedCycle,
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  int _estimateBytes(Response response) {
    final cl =
        int.tryParse(response.headers.value('content-length') ?? '') ?? 0;
    if (cl > 0) return cl;
    final data = response.data;
    if (data is String) return data.length;
    if (data is Uint8List) return data.length;
    return 0;
  }

  Map<String, String> _flattenHeaders(Map<String, dynamic> map) {
    final result = <String, String>{};
    for (final e in map.entries) {
      final v = e.value;
      result[e.key] = v is List ? v.join(', ') : v.toString();
    }
    return result;
  }

  Map<String, String> _flattenListHeaders(Map<String, List<String>> map) {
    return map.map((k, v) => MapEntry(k, v.join(', ')));
  }

  Map<String, String> _flattenMap(Map<String, dynamic> map) {
    return map.map((k, v) => MapEntry(k, v.toString()));
  }

  String? _encodeBody(dynamic data) {
    if (data == null) return null;
    try {
      if (data is FormData) {
        final map = <String, dynamic>{};
        // Danh sách ĐẦY ĐỦ theo thứ tự gửi: FormData cho phép trùng khoá (gửi
        // nhiều file cùng tên `files`, mảng `ids[]`...) mà `@fields` (Map) chỉ
        // giữ được 1 — cURL cần đủ từng phần.
        final entries = <Map<String, dynamic>>[];
        for (final entry in data.fields) {
          map[entry.key] = entry.value;
          entries.add({'key': entry.key, 'value': entry.value});
        }
        for (final entry in data.files) {
          final file = entry.value;
          final meta = <String, dynamic>{
            'filename': file.filename,
            'length': file.length,
            if (file.contentType != null)
              'contentType': file.contentType.toString(),
          };
          map[entry.key] = meta;
          entries.add({'key': entry.key, 'file': meta});
        }
        return jsonEncode({
          '@type': 'FormData',
          '@fields': map,
          '@entries': entries,
        });
      }
      if (data is Uint8List) {
        return '[Binary Data] ${data.length} bytes';
      }
      if (data is Stream) {
        return '[Stream Data]';
      }
      if (data is String) {
        if (data.isEmpty) return null;
        return data;
      }
      if (data is List || data is Map) {
        return jsonEncode(data);
      }
      return data.toString();
    } catch (_) {
      return null;
    }
  }
}

/// Mốc nhận phản hồi của một request. Để trong `extra` dưới dạng đối tượng:
/// interceptor phía sau có tạo bản sao RequestOptions (thử lại sau khi làm
/// mới token…) thì bản sao vẫn trỏ cùng đối tượng.
class _NetTiming {
  static const key = '_dev_monitor_net';
  int? first;
  int? last;
}
