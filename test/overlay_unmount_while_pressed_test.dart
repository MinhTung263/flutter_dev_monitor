import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay_pill_badge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Đang đặt tay trên HUD thì HUD bị gỡ khỏi cây (chuyển màn / mở trang
  // khác): Flutter huỷ cử chỉ kéo giữa lúc vẽ khung, khi cây widget đang
  // khoá — không được gọi setState lúc đó (từng báo lỗi "widget tree was
  // locked").
  testWidgets('gỡ HUD khi đang giữ tay không báo lỗi setState', (t) async {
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
        home: const Scaffold(body: SizedBox()),
        builder: (context, child) => FpsOverlay(child: child!),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));

    final gesture = await t.startGesture(
      t.getCenter(find.byType(FpsOverlayPillBadge)),
    );
    await t.pump();
    // Dashboard mở → HUD bị gỡ khỏi cây (FpsOverlay vẫn còn).
    MonitorController.instance.isDashboardOpen = true;
    await t.pump();
    expect(t.takeException(), isNull);
    await gesture.up();
    MonitorController.instance.isDashboardOpen = false;
    await t.pump();
    expect(find.byType(FpsOverlayPillBadge), findsOneWidget);
    await t.pumpWidget(const SizedBox());

    MonitorController.instance
      ..updateHardwareMonitoring(visible: false)
      ..updatePingMonitoring(visible: false);
    await t.pump(const Duration(seconds: 30));
  });
}
