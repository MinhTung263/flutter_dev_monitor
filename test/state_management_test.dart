// Kiểm tra chia Init / Ready / Action với các thư viện quản lý state thật
// (flutter_bloc, Riverpod, Provider — chỉ là dev_dependencies cho test).
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' as rp;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart' as pv;

class _Adapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 80));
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

final dio = Dio()
  ..httpClientAdapter = _Adapter()
  ..interceptors.addAll([
    InterceptorsWrapper(),
    InterceptorsWrapper(),
    InterceptorsWrapper(),
    DevMonitor.interceptor,
  ]);

Future<void> fakeStorage() =>
    const MethodChannel('fake/storage').invokeMethod('read');

// ---- Bloc
sealed class Ev {}

class Load extends Ev {}

class OrdersBloc extends Bloc<Ev, int> {
  OrdersBloc() : super(0) {
    on<Load>((e, emit) async {
      await dio.get('/bloc/event-load');
      emit(1);
    });
  }
}

class OrdersCubit extends Cubit<int> {
  OrdersCubit() : super(0);
  Future<void> load() async {
    await dio.get('/cubit/load');
    emit(1);
  }

  Future<void> loadAfterStorage() async {
    await fakeStorage();
    await dio.get('/cubit/after-storage');
  }
}

// ---- Riverpod
final futureP = rp.FutureProvider<int>((ref) async {
  await dio.get('/riverpod/future');
  return 1;
});

class Orders extends rp.AsyncNotifier<int> {
  @override
  Future<int> build() async {
    await fakeStorage();
    await dio.get('/riverpod/notifier-after-storage');
    return 1;
  }
}

final notifierP = rp.AsyncNotifierProvider<Orders, int>(Orders.new);

// ---- Provider
class Model extends ChangeNotifier {
  Future<void> load() async {
    await dio.get('/provider/load');
    notifyListeners();
  }
}

Widget page(String title, Widget body) => Scaffold(
  appBar: AppBar(title: Text(title)),
  body: body,
);

void main() {
  testWidgets('state management', (t) async {
    t.view.physicalSize = const Size(1200, 2400);
    t.view.devicePixelRatio = 3;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_dev_monitor/system_monitor'),
      (call) async =>
          call.method == 'getOverlayConfig' ? <String, dynamic>{} : null,
    );
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('fake/storage'),
      (call) async {
        return 'token';
      },
    );
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      rp.ProviderScope(
        child: MaterialApp(
          navigatorKey: nav,
          navigatorObservers: [MonitorNavigatorObserver()],
          routes: {
            '/bloc': (_) => BlocProvider(
              create: (_) => OrdersBloc()..add(Load()),
              child: page(
                'Bloc',
                BlocBuilder<OrdersBloc, int>(builder: (_, s) => Text('$s')),
              ),
            ),
            '/cubit': (_) => BlocProvider(
              create: (_) => OrdersCubit()
                ..load()
                ..loadAfterStorage(),
              child: page(
                'Cubit',
                BlocBuilder<OrdersCubit, int>(builder: (_, s) => Text('$s')),
              ),
            ),
            '/riverpod': (_) => page(
              'Riverpod',
              rp.Consumer(
                builder: (_, ref, _) {
                  ref.watch(futureP);
                  ref.watch(notifierP);
                  return const SizedBox();
                },
              ),
            ),
            '/provider': (_) => pv.ChangeNotifierProvider(
              create: (_) => Model()..load(),
              child: page(
                'Provider',
                pv.Consumer<Model>(builder: (_, m, _) => const SizedBox()),
              ),
            ),
          },
          home: const Scaffold(body: SizedBox()),
          builder: (context, child) => FpsOverlay(child: child!),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
    for (final r in ['/bloc', '/cubit', '/riverpod', '/provider']) {
      nav.currentState!.pushNamed(r);
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }
    final logs = MonitorController.instance.globalApiLogs;
    ApiLogItem byPath(String p) => logs.firstWhere((l) => l.url.endsWith(p));

    // Gọi thẳng lúc tạo (create / FutureProvider): chắc chắn Init.
    for (final p in ['/cubit/load', '/provider/load', '/riverpod/future']) {
      expect(byPath(p).trigger, ApiTrigger.init, reason: p);
      expect(byPath(p).triggerInferred, isFalse, reason: p);
    }
    expect(
      byPath('/cubit/load').origin.chainLabel,
      endsWith('OrdersCubit.load'),
    );
    expect(byPath('/provider/load').origin.chainLabel, endsWith('Model.load'));

    // Bloc: event thêm trong create, xử lý ngay sau khung hình đầu → Init
    // (đoán theo lúc gọi vì stack của event bị đứt).
    expect(byPath('/bloc/event-load').trigger, ApiTrigger.init);
    expect(byPath('/bloc/event-load').triggerInferred, isTrue);
    expect(
      byPath('/bloc/event-load').origin.chain.join(),
      isNot(contains('Bloc.on')),
    );

    // Chờ storage rồi mới gọi API: luôn được đánh dấu ≈.
    expect(byPath('/cubit/after-storage').triggerInferred, isTrue);
    expect(byPath('/riverpod/notifier-after-storage').triggerInferred, isTrue);

    await t.pumpWidget(const SizedBox());
    MonitorController.instance
      ..updateHardwareMonitoring(visible: false)
      ..updatePingMonitoring(visible: false);
    await t.pump(const Duration(seconds: 30));
  });
}
