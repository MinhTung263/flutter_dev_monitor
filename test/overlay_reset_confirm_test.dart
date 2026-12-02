import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/core/l10n/monitor_strings.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay_pill_badge.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/common/monitor_confirm_dialog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Nút Reset trên panel HUD phải hỏi lại trước khi xoá dữ liệu đo.
  testWidgets('Reset trên panel HUD có hộp xác nhận', (t) async {
    t.view.physicalSize = const Size(1200, 2400);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_dev_monitor/system_monitor'),
      (call) async =>
          call.method == 'getOverlayConfig' ? <String, dynamic>{} : null,
    );
    final ctrl = MonitorController.instance;
    await t.pumpWidget(
      MaterialApp(
        navigatorObservers: [MonitorNavigatorObserver()],
        home: const Scaffold(body: SizedBox()),
        builder: (context, child) => FpsOverlay(child: child!),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
    ctrl.addLog(
      ApiLogItem(
        url: 'https://x/a',
        method: 'GET',
        statusCode: 500,
        duration: 10,
        screen: 'Home',
        timestamp: DateTime(2026),
      ),
    );
    expect(ctrl.globalApiErrorCount, 1);

    await t.longPress(find.byType(FpsOverlayPillBadge));
    await t.pump(const Duration(milliseconds: 400));

    Future<void> tapReset() async {
      await t.tap(find.byIcon(Icons.restart_alt_rounded));
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    // Huỷ → dữ liệu còn nguyên.
    await tapReset();
    expect(find.byType(MonitorConfirmDialog), findsOneWidget);
    await t.tap(find.text(LocaleKeys.cancel.tr));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(MonitorConfirmDialog), findsNothing);
    expect(ctrl.globalApiErrorCount, 1);

    // Xác nhận → xoá.
    await tapReset();
    expect(find.byType(MonitorConfirmDialog), findsOneWidget);
    await t.tap(find.text(LocaleKeys.confirm.tr));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(ctrl.globalApiErrorCount, 0);
    expect(t.takeException(), isNull);

    await t.pumpWidget(const SizedBox());
    ctrl
      ..updateHardwareMonitoring(visible: false)
      ..updatePingMonitoring(visible: false);
    await t.pump(const Duration(seconds: 30));
  });
}
