import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/domain/services/status_meaning.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/dashboard/app_health_card.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

String _allText(WidgetTester t) => [
  for (final e in find.byType(RichText).evaluate())
    (e.widget as RichText).text.toPlainText(),
].join('\n');

void main() {
  group('StatusMeaning', () {
    test('ý nghĩa mã lỗi', () {
      expect(StatusMeaning.of(200), isNull);
      expect(StatusMeaning.of(101), isNull);
      expect(StatusMeaning.of(-1), isNull);
      for (final c in [0, 400, 401, 403, 404, 408, 409, 422, 429, 500, 503]) {
        expect(StatusMeaning.of(c), isNotEmpty, reason: '$c');
      }
      expect(StatusMeaning.of(418), StatusMeaning.of(499));
      expect(StatusMeaning.of(500), StatusMeaning.of(599));
    });

    test('câu báo lỗi máy chủ', () {
      expect(
        StatusMeaning.serverMessage('{"code":1,"message":"Hết phiên"}'),
        'Hết phiên',
      );
      expect(
        StatusMeaning.serverMessage('{"error":{"msg":"Sai mật khẩu"}}'),
        'Sai mật khẩu',
      );
      expect(
        StatusMeaning.serverMessage('{"errors":[{"detail":"Thiếu tên"}]}'),
        'Thiếu tên',
      );
      expect(
        StatusMeaning.serverMessage('{"data":{"message":"Không đủ tồn"}}'),
        'Không đủ tồn',
      );
      expect(StatusMeaning.serverMessage('Bad Gateway'), 'Bad Gateway');
      expect(StatusMeaning.serverMessage('<html>502</html>'), isNull);
      expect(StatusMeaning.serverMessage('{"id":1}'), isNull);
      expect(StatusMeaning.serverMessage('{bad json'), isNull);
      expect(StatusMeaning.serverMessage(null), isNull);
    });
  });

  testWidgets('dòng API lỗi: ý nghĩa mã + câu báo lỗi; chậm có nhãn', (
    t,
  ) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    MonitorController.instance
      ..clearAll()
      ..addLog(
        ApiLogItem(
          url: 'https://shop.vn/api/order/create',
          method: 'POST',
          statusCode: 401,
          duration: 80,
          screen: 'Home',
          timestamp: DateTime(2026, 1, 1, 0, 0, 1),
          responseBody: '{"message":"Token expired"}',
        ),
      )
      ..addLog(
        ApiLogItem(
          url: 'https://shop.vn/api/order/list',
          method: 'GET',
          statusCode: 200,
          duration: 2400,
          screen: 'Home',
          timestamp: DateTime(2026, 1, 1, 0, 0, 2),
        ),
      );
    await t.pumpWidget(
      const MaterialApp(home: MonitorDashboardPage(initialScreen: 'Home')),
    );
    await _settle(t);
    final text = _allText(t);
    expect(text, contains('401 ${StatusMeaning.of(401)}'));
    expect(find.text('Token expired'), findsOneWidget);
    expect(text, contains('Slow'));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });

  testWidgets('hiệu năng thu gọn mặc định, bấm để mở', (t) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    MonitorController.instance.clearAll();
    await t.pumpWidget(
      const MaterialApp(home: MonitorDashboardPage(initialScreen: 'Home')),
    );
    await _settle(t);
    expect(find.byType(AppHealthCard), findsNothing);
    await t.tap(find.text('Performance'));
    await _settle(t);
    expect(find.byType(AppHealthCard), findsOneWidget);
    // Thu lại để không ảnh hưởng test khác (trạng thái nhớ trong phiên).
    await t.tap(find.text('Performance'));
    await _settle(t);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });

  testWidgets('bàn phím hiện: danh sách API cuộn lên trên bàn phím', (t) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final c = MonitorController.instance..clearAll();
    for (var i = 0; i < 3; i++) {
      c.addLog(
        ApiLogItem(
          url: 'https://shop.vn/api/customer/get-$i',
          method: 'GET',
          statusCode: 200,
          duration: 50,
          screen: 'Home',
          timestamp: DateTime(2026, 1, 1, 0, 0, i),
        ),
      );
    }
    await t.pumpWidget(
      const MaterialApp(home: MonitorDashboardPage(initialScreen: 'Home')),
    );
    await _settle(t);
    // Mở phần hiệu năng → danh sách API bị đẩy xuống nửa dưới màn.
    await t.tap(find.text('Performance'));
    await _settle(t);
    // Bàn phím ảo cao 340 điểm (đơn vị vật lý = điểm × 3).
    t.view.viewInsets = const FakeViewPadding(bottom: 340 * 3);
    addTearDown(t.view.resetViewInsets);
    await _settle(t);
    const keyboardTop = 932 - 340;
    final row = t.getRect(find.textContaining('get-').first);
    expect(row.bottom, lessThan(keyboardTop));
    expect(row.top, greaterThan(0));
    t.view.resetViewInsets();
    await _settle(t);
    await t.tap(find.text('Performance'));
    await _settle(t);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
