import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay_details_panel.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay_pill_badge.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Bấm giữ HUD: nhỏ → lớn, rồi bấm giữ lần nữa: lớn → nhỏ (như bản cũ).
  testWidgets('bấm giữ chuyển qua lại viên nhỏ và panel lớn', (t) async {
    t.view.physicalSize = const Size(1200, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    // Không có native trong test: giả lập channel (cấu hình HUD rỗng).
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
    expect(find.byType(FpsOverlayPillBadge), findsOneWidget);

    await t.longPress(find.byType(FpsOverlayPillBadge));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(FpsOverlayDetailsPanel), findsOneWidget);

    await t.longPress(find.byType(FpsOverlayDetailsPanel), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(FpsOverlayPillBadge), findsOneWidget);
    expect(t.takeException(), isNull);

    await t.pumpWidget(const SizedBox());
    MonitorController.instance
      ..updateHardwareMonitoring(visible: false)
      ..updatePingMonitoring(visible: false);
    await t.pump(const Duration(seconds: 30));
  });
}
