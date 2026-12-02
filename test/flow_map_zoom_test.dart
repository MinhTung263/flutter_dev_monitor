import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_test/flutter_test.dart';

Offset _worldAt(Matrix4 m, Offset screen) =>
    MatrixUtils.transformPoint(Matrix4.inverted(m), screen);

void main() {
  testWidgets('bản đồ: bấm + phóng quanh vùng đang xem, ô zoom báo đúng %', (
    t,
  ) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final c = MonitorController.instance..clearAll();
    Future<void> tick() =>
        t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
    c.logRoutePush('/A', null);
    for (final r in ['/B', '/C', '/D', '/E']) {
      await tick();
      c.logRoutePush(r, '/A');
      await tick();
      c.logRoutePop(r, '/A');
    }
    await t.pumpWidget(const MaterialApp(home: MonitorLogsPage()));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }

    final viewer = t.widget<InteractiveViewer>(find.byType(InteractiveViewer));
    final ctrl = viewer.transformationController!;
    final box = t.renderObject<RenderBox>(find.byType(InteractiveViewer));
    final center = box.size.center(Offset.zero);

    // Ô zoom hiển thị đúng tỉ lệ đang dùng (trước đây luôn "100%").
    final pct = (ctrl.value.getMaxScaleOnAxis() * 100).round();
    expect(find.text('$pct%'), findsOneWidget);

    // Kéo lệch khỏi giữa cây rồi bấm + : điểm ở tâm màn hình giữ nguyên.
    ctrl.value = Matrix4.translationValues(-150, -60, 0)..multiply(ctrl.value);
    await t.pump();
    final before = _worldAt(ctrl.value, center);
    final scaleBefore = ctrl.value.getMaxScaleOnAxis();
    await t.tap(find.byIcon(Icons.add_rounded).last);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final after = _worldAt(ctrl.value, center);
    expect(ctrl.value.getMaxScaleOnAxis(), greaterThan(scaleBefore));
    expect((after - before).distance, lessThan(1.0));

    expect(find.byIcon(Icons.grid_on_rounded), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
