import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/core/l10n/monitor_strings.dart';
import 'package:flutter_test/flutter_test.dart';

ApiLogItem _log(int i) => ApiLogItem(
  url: 'https://x.vn/api/client/page/bill/get-with-paging?page=$i',
  method: 'GET',
  statusCode: 200,
  duration: 80,
  screen: 'CreateOrder',
  timestamp: DateTime(2026, 1, 1, 10, 0, i),
  queryParams: {'page': '$i', 'size': '20'},
  responseBody: '{"data":[${List.generate(30, (k) => '{"id":$k}').join(',')}]}',
);

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  // Hồi quy: mở rộng dòng API (có khối JSON dài) không được ném lỗi layout
  // (từng vỡ vì LayoutBuilder nằm trong IntrinsicHeight).
  testWidgets('mở rộng dòng API ở dashboard không lỗi layout', (t) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    MonitorController.instance
      ..clearAll()
      ..addLog(_log(0))
      ..addLog(_log(1));
    await t.pumpWidget(
      const MaterialApp(
        home: MonitorDashboardPage(initialScreen: 'CreateOrder'),
      ),
    );
    await _settle(t);
    await t.tap(find.textContaining('get-with-paging').first);
    await _settle(t);
    await t.tap(find.text('Response').first);
    await _settle(t);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });

  testWidgets(
    'trang bản đồ: chỉ còn bản đồ (không tab Luồng / Lỗi), không lỗi',
    (t) async {
      t.view.physicalSize = const Size(430 * 3, 932 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      MonitorController.instance
        ..clearAll()
        ..logRoutePush('CreateOrder', null, routeType: 'page')
        ..addLog(_log(0))
        ..addLog(_log(1));
      await t.pumpWidget(const MaterialApp(home: MonitorLogsPage()));
      await _settle(t);
      expect(find.text('Luồng'), findsNothing);
      expect(find.text(LocaleKeys.segmentErrors.tr), findsNothing);
      expect(find.text(LocaleKeys.mapScreenMapTitle.tr), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    },
  );
}
