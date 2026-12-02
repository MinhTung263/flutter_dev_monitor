import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_test/flutter_test.dart';

/// Máy chủ giả: chờ [wait] rồi trả phản hồi thành [chunks] phần, mỗi phần
/// cách nhau [gap].
class _SlowAdapter implements HttpClientAdapter {
  _SlowAdapter(this.wait, this.chunks, this.gap);
  final Duration wait;
  final int chunks;
  final Duration gap;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await Future<void>.delayed(wait);
    final body = utf8.encode(jsonEncode({'items': List.filled(300, 'x')}));
    final size = (body.length / chunks).ceil();
    final ctrl = StreamController<Uint8List>();
    () async {
      for (var i = 0; i < body.length; i += size) {
        ctrl.add(
          Uint8List.fromList(body.sublist(i, (i + size).clamp(0, body.length))),
        );
        await Future<void>.delayed(gap);
      }
      await ctrl.close();
    }();
    return ResponseBody(
      ctrl.stream,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Interceptor của app đứng TRƯỚC monitor, ghi log nặng ở onResponse.
class _HeavyLogInterceptor extends Interceptor {
  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final sw = Stopwatch()..start();
    while (sw.elapsedMilliseconds < 150) {}
    handler.next(response);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('thời gian API = thời gian mạng; phần app xử lý tách riêng', () async {
    final c = MonitorController.instance..clearAll();
    var progressCalls = 0;
    final dio = Dio()
      ..httpClientAdapter = _SlowAdapter(
        const Duration(milliseconds: 120),
        3,
        const Duration(milliseconds: 40),
      )
      ..interceptors.add(_HeavyLogInterceptor())
      ..interceptors.add(DevMonitor.interceptor);
    await dio.get<dynamic>(
      'https://api.vd.vn/danh-sach',
      onReceiveProgress: (received, total) => progressCalls++,
    );

    final l = c.globalApiLogs.single;
    // ignore: avoid_print
    print(
      'duration=${l.duration} wait=${l.waitMs} download=${l.downloadMs} '
      'app=${l.appMs}',
    );
    expect(progressCalls, greaterThan(0), reason: 'callback của app vẫn chạy');
    expect(l.waitMs, inInclusiveRange(110, 200));
    expect(l.downloadMs, inInclusiveRange(60, 200));
    expect(l.duration, l.waitMs! + l.downloadMs!);
    expect(l.duration, lessThan(330), reason: 'không cộng 150 ms ghi log');
    expect(l.appMs, greaterThanOrEqualTo(140));
    c.clearAll();
  });

  test('phản hồi rỗng (204): vẫn đo như cũ, không chia nhỏ', () async {
    final c = MonitorController.instance..clearAll();
    final dio = Dio()
      ..httpClientAdapter = _EmptyAdapter()
      ..interceptors.add(DevMonitor.interceptor);
    await dio.delete<dynamic>('https://api.vd.vn/x');
    final l = c.globalApiLogs.single;
    expect(l.statusCode, 204);
    expect(l.waitMs, isNull);
    expect(l.appMs, isNull);
    c.clearAll();
  });
}

class _EmptyAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 30));
    return ResponseBody(const Stream.empty(), 204);
  }

  @override
  void close({bool force = false}) {}
}
