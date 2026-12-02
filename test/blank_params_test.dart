import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Request body rỗng ({}), param null / rỗng không hiện ở dòng API.
  testWidgets('body rỗng {} không hiện "={}" ở danh sách', (t) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    MonitorController.instance
      ..clearAll()
      ..addLog(
        ApiLogItem(
          url: 'https://x.vn/api/instruction/get-all',
          method: 'POST',
          statusCode: 200,
          duration: 50,
          screen: 'Home',
          timestamp: DateTime(2026),
          requestBody: '{}',
        ),
      )
      ..addLog(
        ApiLogItem(
          url: 'https://x.vn/api/customer/get-all',
          method: 'GET',
          statusCode: 200,
          duration: 50,
          screen: 'Home',
          timestamp: DateTime(2026, 1, 1, 0, 0, 1),
          queryParams: {
            'page': '0',
            'sort': '',
            'keyword': 'null',
            'ids': '[]',
          },
        ),
      );
    await t.pumpWidget(
      const MaterialApp(home: MonitorDashboardPage(initialScreen: 'Home')),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('{}'), findsNothing);
    expect(find.textContaining('@body'), findsNothing);
    // Chỉ còn page=0, không còn sort= / keyword=null / ids=[]
    final rich = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains('page=0'),
    );
    expect(rich, findsWidgets);
    final text = (rich.evaluate().first.widget as RichText).text.toPlainText();
    expect(text.contains('sort='), isFalse);
    expect(text.contains('keyword='), isFalse);
    expect(text.contains('ids='), isFalse);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
