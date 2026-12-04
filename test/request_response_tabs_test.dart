import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Số chỗ hiện tham số [text] (dòng danh sách luôn có 1).
int _paramCount(String text) => find
    .byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().startsWith(text),
    )
    .evaluate()
    .length;

bool _anyRichText(String text) => find
    .byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains(text),
    )
    .evaluate()
    .isNotEmpty;

void main() {
  // Luôn mở sẵn tab Response — chỉ phản hồi, không lặp lại tham số của
  // request. Tab Request: dữ liệu gửi lên.
  testWidgets('Request có tham số, Response chỉ có phản hồi', (t) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    MonitorController.instance
      ..clearAll()
      ..addLog(
        ApiLogItem(
          url: 'https://shop.vn/api/order/search?keyword=ao',
          method: 'GET',
          statusCode: 200,
          duration: 50,
          screen: 'Home',
          timestamp: DateTime(2026),
          queryParams: {'keyword': 'ao'},
          responseBody: '{"total":3}',
        ),
      );
    await t.pumpWidget(
      const MaterialApp(home: MonitorDashboardPage(initialScreen: 'Home')),
    );
    await _settle(t);
    await t.tap(find.textContaining('order/search').first);
    await _settle(t);
    // Mặc định mở Response: chỉ phản hồi, tham số chỉ ở dòng danh sách.
    const inList = 1;
    expect(_anyRichText('"total"'), isTrue);
    expect(_paramCount('keyword=ao'), inList);

    await t.tap(find.text('Request 1').first);
    await _settle(t);
    // Tab Request: tham số gửi lên dạng chip (ngoài dòng danh sách).
    expect(_paramCount('keyword=ao'), greaterThan(inList));
    expect(_anyRichText('"total"'), isFalse);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
