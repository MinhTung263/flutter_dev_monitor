import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay_details_panel.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay_pill_badge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Chạm 1 lần vào viên nhỏ → mở màn thống kê (dashboard).
  testWidgets('chạm viên nhỏ mở dashboard', (t) async {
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
        home: const Scaffold(body: SizedBox()),
        builder: (context, child) => FpsOverlay(child: child!),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(FpsOverlayPillBadge), findsOneWidget);

    await t.tap(find.byType(FpsOverlayPillBadge));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    final err = t.takeException();
    expect(err, isNull);
    expect(find.byType(MonitorDashboardPage), findsOneWidget);
    // Màn thống kê phải còn mở sau khi các tác vụ trễ (dò tab 350ms…) chạy.
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(MonitorDashboardPage), findsOneWidget);
    expect(t.takeException(), isNull);

    await t.pumpWidget(const SizedBox());
    MonitorController.instance
      ..updateHardwareMonitoring(visible: false)
      ..updatePingMonitoring(visible: false);
    await t.pump(const Duration(seconds: 30));
  });

  // Chạm 1 lần vào panel lớn (ngoài các nút) cũng mở màn thống kê.
  testWidgets('chạm panel lớn mở dashboard', (t) async {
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
        home: const Scaffold(body: SizedBox()),
        builder: (context, child) => FpsOverlay(child: child!),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
    await t.longPress(find.byType(FpsOverlayPillBadge));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(FpsOverlayDetailsPanel), findsOneWidget);

    // Chạm vào vùng số FPS (không phải nút).
    await t.tap(find.text('FPS').first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(MonitorDashboardPage), findsOneWidget);
    expect(t.takeException(), isNull);

    await t.pumpWidget(const SizedBox());
    MonitorController.instance
      ..updateHardwareMonitoring(visible: false)
      ..updatePingMonitoring(visible: false);
    await t.pump(const Duration(seconds: 30));
  });
}
