import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_test/flutter_test.dart';

ApiLogItem _web(int i, String page) => ApiLogItem(
  url: 'https://seller.vn/api/item-$i',
  method: 'GET',
  statusCode: 200,
  duration: 50,
  screen: 'Home',
  timestamp: DateTime(2026, 1, 1, 0, 0, i),
  isWeb: true,
  webSource: 'fetch',
  webPage: page,
);

void main() {
  // Tên trang web hiện một lần làm tiêu đề nhóm mỗi khi đổi trang, không
  // lặp lại ở từng dòng API.
  testWidgets('API WebView nhóm theo trang, dòng chỉ còn "Web"', (t) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    MonitorController.instance
      ..clearAll()
      ..addLog(_web(1, 'seller.vn/login'))
      ..addLog(_web(2, 'seller.vn/login'))
      ..addLog(_web(3, 'seller.vn/home'));
    await t.pumpWidget(
      const MaterialApp(home: MonitorDashboardPage(initialScreen: 'Home')),
    );
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    // Mới nhất trước: /home (1 dòng) rồi /login (2 dòng) → 2 tiêu đề.
    expect(find.text('/home'), findsOneWidget);
    expect(find.text('/login'), findsOneWidget);
    final metas = find.byWidgetPredicate(
      (w) =>
          w is RichText &&
          w.text.toPlainText().contains('200') &&
          w.text.toPlainText().contains('Web'),
    );
    expect(metas, findsNWidgets(3));
    for (final e in metas.evaluate()) {
      final s = (e.widget as RichText).text.toPlainText();
      expect(s.contains('/login') || s.contains('/home'), isFalse);
    }
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
