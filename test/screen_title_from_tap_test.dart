import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay.dart';
import 'package:flutter_test/flutter_test.dart';

/// Màn KHÔNG có AppBar (như Bán hàng bản tablet).
class _NoTitlePage extends StatelessWidget {
  const _NoTitlePage();
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Icon(Icons.home)));
}

/// Màn CÓ AppBar — tiêu đề AppBar phải thắng chữ trên nút.
class _TitledPage extends StatelessWidget {
  const _TitledPage();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Danh sách khách hàng')),
    body: const SizedBox(),
  );
}

Future<void> _pumpApp(WidgetTester t) async {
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
      routes: {
        '/~APP_ORDER/CREATEORDER': (_) => const _NoTitlePage(),
        '/~CUSTOMER/LIST': (_) => const _TitledPage(),
      },
      home: Builder(
        builder: (context) => Scaffold(
          body: Column(
            children: [
              const SizedBox(height: 300), // tránh vùng HUD ở trên cùng
              InkWell(
                onTap: () =>
                    Navigator.of(context).pushNamed('/~APP_ORDER/CREATEORDER'),
                child: const SizedBox(
                  width: 120,
                  height: 90,
                  child: Column(
                    children: [Icon(Icons.shopping_cart), Text('Bán hàng')],
                  ),
                ),
              ),
              InkWell(
                onTap: () => Navigator.of(context).pushNamed('/~CUSTOMER/LIST'),
                child: const SizedBox(
                  width: 120,
                  height: 90,
                  child: Text('Khách hàng'),
                ),
              ),
            ],
          ),
        ),
      ),
      builder: (context, child) => FpsOverlay(child: child!),
    ),
  );
  await t.pump(const Duration(milliseconds: 500));
}

Future<void> _dispose(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  MonitorController.instance
    ..updateHardwareMonitoring(visible: false)
    ..updatePingMonitoring(visible: false);
  await t.pump(const Duration(seconds: 30));
}

void main() {
  testWidgets('màn không có tiêu đề lấy tên từ nút vừa bấm', (t) async {
    await _pumpApp(t);
    await t.tap(find.byIcon(Icons.shopping_cart));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(_NoTitlePage), findsOneWidget);
    expect(
      MonitorController.formatRouteName(MonitorNavigatorObserver.currentRoute),
      'Bán hàng',
    );
    await _dispose(t);
  });

  testWidgets('màn có AppBar: tiêu đề AppBar thắng chữ trên nút', (t) async {
    await _pumpApp(t);
    await t.tap(find.text('Khách hàng'));
    await t.pump();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(_TitledPage), findsOneWidget);
    expect(
      MonitorController.formatRouteName(MonitorNavigatorObserver.currentRoute),
      'Danh sách khách hàng',
    );
    await _dispose(t);
  });

  // Bố cục như tablet easypos: nút tròn CHỈ có icon (floatingActionButton),
  // chữ "Bán hàng" nằm ở thanh tab bên dưới (nhánh widget khác).
  testWidgets('nút chỉ có icon: lấy nhãn nằm ngay dưới nút', (t) async {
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
        routes: {'/~APP_ORDER/CREATEORDER': (_) => const _NoTitlePage()},
        home: Builder(
          builder: (context) => Scaffold(
            body: const SizedBox(),
            floatingActionButtonLocation:
                FloatingActionButtonLocation.centerDocked,
            floatingActionButton: GestureDetector(
              onTap: () =>
                  Navigator.of(context).pushNamed('/~APP_ORDER/CREATEORDER'),
              child: Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.blue,
                ),
                child: const Icon(Icons.add_shopping_cart),
              ),
            ),
            bottomNavigationBar: const SizedBox(
              height: 70,
              child: Row(
                children: [
                  Expanded(child: Center(child: Text('Trang chủ'))),
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text('Bán hàng'),
                      ),
                    ),
                  ),
                  Expanded(child: Center(child: Text('Tài khoản'))),
                ],
              ),
            ),
          ),
        ),
        builder: (context, child) => FpsOverlay(child: child!),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.byIcon(Icons.add_shopping_cart));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(_NoTitlePage), findsOneWidget);
    expect(
      MonitorController.formatRouteName(MonitorNavigatorObserver.currentRoute),
      'Bán hàng',
    );
    await _dispose(t);
  });
}
