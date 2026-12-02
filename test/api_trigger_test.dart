import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/integration/frame_phase_probe.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay.dart';
import 'package:flutter_test/flutter_test.dart';

/// Adapter giả: `/init` chạy lâu (3 s) để kiểm tra API Init chạy lâu vẫn giữ
/// đúng giai đoạn.
class _Adapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    await Future<void>.delayed(
      Duration(milliseconds: o.path.contains('init') ? 3000 : 50),
    );
    return ResponseBody.fromString(
      '{}',
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Như easy_pos: 3 interceptor khác đứng TRƯỚC monitor (mỗi cái làm
/// onRequest của monitor chạy muộn thêm một lượt event loop).
final _dio = Dio()
  ..httpClientAdapter = _Adapter()
  ..interceptors.addAll([
    InterceptorsWrapper(),
    InterceptorsWrapper(),
    InterceptorsWrapper(),
    DevMonitor.interceptor,
  ]);

/// Màn kiểu thường gặp: gọi API ở initState, sau khung hình đầu, và khi bấm.
class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key});
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  @override
  void initState() {
    super.initState();
    loadOrders();
    loadAfterAwait();
    WidgetsBinding.instance.addPostFrameCallback((_) => loadSummary());
  }

  /// Gọi API sau một `await` khác: chuỗi stack bị đứt → đoán theo lúc gọi
  /// (ngay sau khung hình đầu → ≈ Init).
  Future<void> loadAfterAwait() async {
    await Future<void>.delayed(Duration.zero);
    await _dio.get('/orders/after-await');
  }

  Future<void> loadOrders() async {
    await _dio.get('/orders/init');
  }

  void loadSummary() => _dio.get('/orders/ready');

  Future<void> onRefreshPressed() async {
    await _dio.get('/orders/action');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Orders')),
    body: Center(
      child: ElevatedButton(
        onPressed: onRefreshPressed,
        child: const Text('Refresh'),
      ),
    ),
  );
}

String _frame(int i, String fn, String loc) => '#$i      $fn ($loc:1:1)';

/// Stack chụp trong initState / sau khung hình / trong Timer — để giả lập
/// bản build obfuscate.
final _traces = <String, String>{};

class _TracePage extends StatefulWidget {
  const _TracePage();
  @override
  State<_TracePage> createState() => _TracePageState();
}

class _TracePageState extends State<_TracePage> {
  @override
  void initState() {
    super.initState();
    _traces['init'] = StackTrace.current.toString();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _traces['ready'] = StackTrace.current.toString(),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 10),
      () => _traces['timer'] = StackTrace.current.toString(),
    );
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

/// Bản build `--obfuscate --split-debug-info`: mỗi khung chỉ còn địa chỉ.
String _obfuscateLine(String line) {
  final token = ApiOrigin.frameToken(line);
  if (token == null) return line;
  final h = token.hashCode.toRadixString(16).padLeft(8, '0');
  return '#00 abs 0000007a$h virt 00000000$h _kDartIsolateSnapshotInstructions+0x$h';
}

String _obfuscate(String trace) =>
    trace.split('\n').map(_obfuscateLine).join('\n');

void main() {
  group('ApiOrigin.parse', () {
    test('initState gọi thẳng → init, giữ chuỗi gọi', () {
      final o = ApiOrigin.parse(
        [
          _frame(0, 'DioMixin.get', 'package:dio/src/dio_mixin.dart'),
          _frame(1, '_OrdersState.loadOrders', 'package:app/orders.dart'),
          _frame(2, '_OrdersState.initState', 'package:app/orders.dart'),
          _frame(
            3,
            'StatefulElement._firstBuild',
            'package:flutter/src/widgets/framework.dart',
          ),
        ].join('\n'),
      );
      expect(o.lifecycle, ApiTrigger.init);
      expect(o.caller, '_OrdersState.loadOrders');
      expect(o.chainLabel, '_OrdersState.initState → loadOrders');
    });

    test('GetX onReady → ready', () {
      final o = ApiOrigin.parse(
        [
          _frame(0, 'DioMixin.post', 'package:dio/src/dio_mixin.dart'),
          _frame(1, 'HomeController.onReady', 'package:app/home.dart'),
          _frame(
            2,
            'GetLifeCycleMixin.onInit.<anonymous closure>',
            'package:get/get_instance/src/lifecycle.dart',
          ),
          _frame(
            3,
            'SchedulerBinding._invokeFrameCallback',
            'package:flutter/src/scheduler/binding.dart',
          ),
        ].join('\n'),
      );
      expect(o.lifecycle, ApiTrigger.ready);
    });

    test(
      'addPostFrameCallback trong initState → ready (closure không tính)',
      () {
        final o = ApiOrigin.parse(
          [
            _frame(0, 'DioMixin.get', 'package:dio/src/dio_mixin.dart'),
            _frame(
              1,
              '_HomeState.initState.<anonymous closure>',
              'package:app/home.dart',
            ),
            _frame(
              2,
              'SchedulerBinding._invokeFrameCallback',
              'package:flutter/src/scheduler/binding.dart',
            ),
          ].join('\n'),
        );
        expect(o.lifecycle, ApiTrigger.ready);
      },
    );

    test('gọi trong lúc dựng widget → init', () {
      final o = ApiOrigin.parse(
        [
          _frame(0, 'Repo.fetch', 'package:app/repo.dart'),
          _frame(1, 'HomePage.build', 'package:app/home.dart'),
          _frame(
            2,
            'BuildOwner.buildScope',
            'package:flutter/src/widgets/framework.dart',
          ),
          _frame(
            3,
            'SchedulerBinding._invokeFrameCallback',
            'package:flutter/src/scheduler/binding.dart',
          ),
        ].join('\n'),
      );
      expect(o.lifecycle, ApiTrigger.init);
    });

    test('stack đứt (Timer / then) → không đoán', () {
      final o = ApiOrigin.parse(
        [
          _frame(0, 'Repo.fetch', 'package:app/repo.dart'),
          _frame(
            1,
            'HomeController.search.<anonymous closure>',
            'package:app/home.dart',
          ),
          _frame(2, '_Timer._runTimers', 'dart:isolate-patch/timer_impl.dart'),
        ].join('\n'),
      );
      expect(o.lifecycle, isNull);
      expect(o.caller, 'Repo.fetch');
    });

    test('không có khung nào của app → unknown', () {
      expect(ApiOrigin.parse('').caller, 'unknown');
    });
  });

  testWidgets('học khung dựng / sau khung hình; nhận ra cả khi obfuscate', (
    t,
  ) async {
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    FramePhaseProbe.ensureStarted();
    await t.pump();
    await t.pump();
    expect(FramePhaseProbe.learned, isTrue);
    expect(ApiOrigin.buildFrameSites.single, contains('handleDrawFrame'));
    expect(ApiOrigin.postFrameSites.single, contains('handleDrawFrame'));
    expect(
      ApiOrigin.buildFrameSites.single,
      isNot(ApiOrigin.postFrameSites.single),
    );

    await t.pumpWidget(const MaterialApp(home: _TracePage()));
    await t.pump(const Duration(milliseconds: 50));

    final build = ApiOrigin.buildFrameSites;
    final post = ApiOrigin.postFrameSites;
    try {
      ApiOrigin.buildFrameSites = {
        _obfuscateLine('#0 ${build.single}'),
      }.map((l) => ApiOrigin.frameToken(l)!).toSet();
      ApiOrigin.postFrameSites = {
        _obfuscateLine('#0 ${post.single}'),
      }.map((l) => ApiOrigin.frameToken(l)!).toSet();
      final init = ApiOrigin.parse(_obfuscate(_traces['init']!));
      final ready = ApiOrigin.parse(_obfuscate(_traces['ready']!));
      final timer = ApiOrigin.parse(_obfuscate(_traces['timer']!));
      expect(init.lifecycle, ApiTrigger.init);
      expect(init.caller, 'unknown'); // không còn tên hàm
      expect(ready.lifecycle, ApiTrigger.ready);
      expect(timer.lifecycle, isNull);
    } finally {
      ApiOrigin.buildFrameSites = build;
      ApiOrigin.postFrameSites = post;
    }
  });

  testWidgets('API Init chạy lâu vẫn là Init; Ready và Thao tác tách riêng', (
    t,
  ) async {
    t.view.physicalSize = const Size(1200, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_dev_monitor/system_monitor'),
      (call) async =>
          call.method == 'getOverlayConfig' ? <String, dynamic>{} : null,
    );
    await t.pumpWidget(
      MaterialApp(
        navigatorObservers: [MonitorNavigatorObserver()],
        routes: {'/orders': (_) => const OrdersPage()},
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pushNamed('/orders'),
                child: const Text('Open orders'),
              ),
            ),
          ),
        ),
        builder: (context, child) => FpsOverlay(child: child!),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));

    await t.tap(find.text('Open orders'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    // /orders/init vẫn đang chạy (3 s) khi người dùng bấm Refresh.
    expect(
      MonitorController.instance.globalApiLogs.where(
        (l) => l.url.endsWith('/orders/init'),
      ),
      isEmpty,
      reason: '/orders/init phải còn đang chạy khi bấm Refresh',
    );
    // Monitor bỏ qua cú chạm trong 300 ms (đồng hồ thật) đầu tiên của màn —
    // đó là cú chạm mở màn. Chờ thật để cú bấm Refresh được tính.
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 350)),
    );
    await t.tap(find.text('Refresh'));
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }

    final logs = MonitorController.instance.globalApiLogs;
    ApiLogItem byPath(String p) => logs.firstWhere((l) => l.url.endsWith(p));

    expect(byPath('/orders/init').trigger, ApiTrigger.init);
    expect(
      byPath('/orders/init').origin.chainLabel,
      contains('initState → loadOrders'),
    );
    expect(byPath('/orders/init').triggerInferred, isFalse);
    expect(byPath('/orders/ready').trigger, ApiTrigger.ready);
    expect(byPath('/orders/ready').triggerInferred, isFalse);
    // Tiếp nối initState ngay sau khung hình đầu → ≈ Init.
    expect(byPath('/orders/after-await').trigger, ApiTrigger.init);
    expect(byPath('/orders/after-await').triggerInferred, isTrue);
    expect(byPath('/orders/action').trigger, ApiTrigger.action);
    expect(
      byPath('/orders/action').callerName,
      '_OrdersPageState.onRefreshPressed',
    );

    final stats = MonitorController.instance.screenStats(
      byPath('/orders/init').screen,
    );
    expect(stats.initCount, 2); // /init + /after-await (≈)
    expect(stats.readyCount, 1);
    expect(stats.inferredCount, 1);
    expect(stats.actionCount, 1);

    await t.pumpWidget(const SizedBox());
    MonitorController.instance
      ..updateHardwareMonitoring(visible: false)
      ..updatePingMonitoring(visible: false);
    await t.pump(const Duration(seconds: 30));
  });
}
