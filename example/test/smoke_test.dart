import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor_example/main.dart';
import 'package:flutter_dev_monitor_example/screens/post_detail_screen.dart';
import 'package:flutter_dev_monitor_example/screens/ram_growth_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> openRow(WidgetTester tester, String text) async {
    final finder = find.text(text);
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(finder);
    await settle(tester);
    expect(tester.takeException(), isNull);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.pageBack();
    await settle(tester);
  }

  testWidgets('every demo screen opens without exceptions', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MyApp());
    expect(tester.takeException(), isNull); // first frame includes the HUD
    // The package arms its ping timer 3 s after each start; several starts at
    // launch would leave orphan periodic timers, so hide the HUD before that.
    DevMonitor.hideOverlay();
    await settle(tester);
    expect(find.text('DevMonitor Lab'), findsWidgets);
    expect(tester.takeException(), isNull);

    await openRow(tester, 'Posts');
    expect(find.text('Try again'), findsOneWidget); // no network in tests
    await back(tester);

    await openRow(tester, 'API Lab');
    await openRow(tester, 'GET single resource');
    await tester.drag(find.byType(Scrollable).last, const Offset(0, 3000));
    await settle(tester);
    expect(
      find.textContaining(': GET single resource'),
      findsOneWidget,
    ); // Running or Failed
    await back(tester);

    await openRow(tester, 'App health lab');
    await openRow(tester, 'Duplicate API');
    await openRow(tester, 'RAM growth on revisit');
    expect(RamGrowthScreen.visits, 1);
    await tester.tap(find.text('Clear retained memory'));
    await settle(tester);
    expect(RamGrowthScreen.leaked, isEmpty);
    await back(tester);
    await back(tester);

    await openRow(tester, 'Grid Lab');
    await back(tester);

    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    openPostDetail(nav.context, const {
      'id': 1,
      'userId': 1,
      'title': 'Hello',
      'body': 'World',
    });
    await settle(tester);
    expect(find.text('Post #1'), findsWidgets);
    expect(tester.takeException(), isNull);
    await back(tester);

    await openRow(tester, 'Open dashboard');
    expect(MonitorController.instance.isDashboardOpen, isTrue);
    // Let the monitor's delayed ping start (3 s) fire before closing again.
    await tester.pump(const Duration(seconds: 4));
    nav.pop();
    await settle(tester);

    // Stop the monitor's periodic timers so the test can end cleanly.
    void stopMonitor() {
      DevMonitor.hideOverlay();
      MonitorController.instance
        ..updateHardwareMonitoring(visible: false)
        ..updatePingMonitoring(visible: false);
    }

    await tester.pumpWidget(const SizedBox());
    stopMonitor();
    await tester.pump(const Duration(seconds: 30));
    stopMonitor(); // cancels a ping timer armed by a delayed start, if any
    await tester.pump(const Duration(seconds: 30));
  });
}
