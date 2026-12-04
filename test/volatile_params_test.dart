import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/domain/services/param_volatility.dart';
import 'package:flutter_test/flutter_test.dart';

const _tok1 = 'DQwwyXA5lrSBS2eBFAnM8aZzWhldAaFB5DA8llr-H7qI7q8_l0eF';
const _tok2 = 'ZuMnvLEM3D3s3SiKVyrpz8DPNP4dr9R3qJsqxK6yiFizD1n6UXck';

void main() {
  group('ParamVolatility', () {
    test('chữ ký / mốc thời gian đổi mỗi lần gọi', () {
      expect(ParamVolatility.isVolatile('msToken', [_tok1, _tok2]), isTrue);
      expect(
        ParamVolatility.isVolatile('X-Bogus', [
          'DFSzswVunvtM8sLPCQ1CzmP8Z0Yy',
          'DFSzswV0QDGBZ1KpCQ1CSmP8Z0Tu',
        ]),
        isTrue,
      );
      expect(
        ParamVolatility.isVolatile('t', ['1764662889123', '1764662890456']),
        isTrue,
      );
      expect(ParamVolatility.isVolatile('nonce', ['ab12', 'cd34']), isTrue);
      // msToken làm mới theo chu kỳ: #1, #2 chung giá trị, #3, #4 chung giá
      // trị khác (TikTok config_center_gw/get_config).
      expect(
        ParamVolatility.isVolatile('msToken', [_tok1, _tok1, _tok2, _tok2]),
        isTrue,
      );
      // Lần đầu chưa gửi (SDK chưa tạo chữ ký), các lần sau đều khác nhau.
      expect(
        ParamVolatility.isVolatile('msToken', [null, _tok1, _tok2]),
        isTrue,
      );
    });

    test('tham số nghiệp vụ không bị coi là đổi mỗi lần gọi', () {
      // Giá trị thường (trang, từ khoá) → so sánh có ý nghĩa.
      expect(ParamVolatility.isVolatile('page', ['1', '2']), isFalse);
      expect(ParamVolatility.isVolatile('keyword', ['ao', 'quan']), isFalse);
      // Mọi lần cùng một giá trị → không đổi, không phải "đổi mỗi lần".
      expect(ParamVolatility.isVolatile('msToken', [_tok1, _tok1]), isFalse);
      // Tên lạ, giá trị dạng mã lặp lại giữa các lần (vd. mã đơn hàng) →
      // khác biệt có ý nghĩa, không gom.
      expect(
        ParamVolatility.isVolatile('orderId', [_tok1, _tok1, _tok2]),
        isFalse,
      );
      // Chỉ 1 lần gửi → chưa đủ để kết luận.
      expect(ParamVolatility.isVolatile('msToken', [_tok1, null]), isFalse);
      // JSON có khoảng trắng / dấu ngoặc → không phải token.
      expect(
        ParamVolatility.isVolatile('events', ['[{"a": 1}]', '[{"a": 2}]']),
        isFalse,
      );
      expect(ParamVolatility.isVolatile('msToken', [_tok1]), isFalse);
    });
  });

  testWidgets('dòng API: chỉ tham số khác thật, bỏ chữ ký, giá trị dài gọn', (
    t,
  ) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final longNote = 'x' * 200;
    ApiLogItem call(int i, String token, String page) => ApiLogItem(
      url: 'https://shop.vn/web/list',
      method: 'GET',
      statusCode: 200,
      duration: 50,
      screen: 'Home',
      timestamp: DateTime(2026, 1, 1, 0, 0, i),
      queryParams: {'msToken': token, 'page': page, 'note': longNote},
    );
    MonitorController.instance
      ..clearAll()
      ..addLog(call(1, _tok1, '1'))
      ..addLog(call(2, _tok2, '2'));
    await t.pumpWidget(
      const MaterialApp(home: MonitorDashboardPage(initialScreen: 'Home')),
    );
    await t.pump(const Duration(milliseconds: 300));
    final rows = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains('page='),
    );
    expect(rows, findsWidgets);
    final text = (rows.evaluate().first.widget as RichText).text.toPlainText();
    // Chỉ khác biệt thật (page), không kèm giá trị các lần khác (#1: …).
    expect(text, contains('page=2'));
    expect(text.contains('#1'), isFalse);
    // Chữ ký và tham số không đổi (note) không chiếm chỗ trong danh sách.
    expect(text.contains('msToken'), isFalse);
    expect(text.contains('note='), isFalse);
    expect(text.contains('…'), isFalse);
    expect(find.text('≠1'), findsWidgets);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });

  testWidgets('chỉ khác chữ ký → nhãn "Giống #n" thay cho ≠', (t) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    ApiLogItem call(int i, String token) => ApiLogItem(
      url: 'https://shop.vn/web/report',
      method: 'POST',
      statusCode: 200,
      duration: 50,
      screen: 'Home',
      timestamp: DateTime(2026, 1, 1, 0, 0, i),
      queryParams: {'msToken': token, 'aid': '4068'},
    );
    MonitorController.instance
      ..clearAll()
      ..addLog(call(1, _tok1))
      ..addLog(call(2, _tok2));
    await t.pumpWidget(
      const MaterialApp(home: MonitorDashboardPage(initialScreen: 'Home')),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('≠'), findsNothing);
    expect(find.text('Same as #1'), findsWidgets);
    // Hiện tham số thật (aid), không hiện chữ ký.
    final row = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains('aid=4068'),
    );
    expect(row, findsWidgets);
    expect(
      (row.evaluate().first.widget as RichText).text.toPlainText(),
      isNot(contains('msToken')),
    );
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });

  testWidgets('chi tiết: chip giá trị dài thu gọn, chạm để xem đủ', (t) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final longTok = 'A1b2' * 20; // 80 ký tự
    ApiLogItem call(int i, String tok) => ApiLogItem(
      url: 'https://shop.vn/web/collect-config',
      method: 'GET',
      statusCode: 200,
      duration: 50,
      screen: 'Home',
      timestamp: DateTime(2026, 1, 1, 0, 0, i),
      queryParams: {'config_name': 'cfg$i', 'msToken': tok},
      responseBody: '{}',
    );
    MonitorController.instance
      ..clearAll()
      ..addLog(call(1, longTok))
      ..addLog(call(2, longTok.replaceFirst('A', 'Z')));
    await t.pumpWidget(
      const MaterialApp(home: MonitorDashboardPage(initialScreen: 'Home')),
    );
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.tap(find.textContaining('collect-config').first);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    // Mặc định mở Response — chuyển sang Request để xem tham số.
    await t.tap(find.textContaining('Request ').first);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    String? chipText() {
      for (final e in find.byType(RichText).evaluate()) {
        final s = (e.widget as RichText).text.toPlainText();
        if (s.startsWith('msToken=')) return s;
      }
      return null;
    }

    // Thu gọn: 32 ký tự đầu + "+48 ký tự", không có "…".
    expect(chipText(), contains('+48'));
    expect(chipText()!.contains('…'), isFalse);
    // Chỉ khác chữ ký → "1" tham số khác (config_name), không phải 2.
    expect(find.textContaining('2 params differ'), findsNothing);

    final chip = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().startsWith('msToken='),
    );
    // Đưa chip ra giữa màn (thanh tìm kiếm nổi che phần đáy).
    await Scrollable.ensureVisible(t.element(chip.first), alignment: 0.5);
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(chip.first);
    await t.pump();
    expect(chipText(), isNot(contains('+48')));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });

  testWidgets('dòng một lần gọi: tối đa 3 tham số, giá trị dài 40 ký tự', (
    t,
  ) async {
    t.view.physicalSize = const Size(430 * 3, 932 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    MonitorController.instance
      ..clearAll()
      ..addLog(
        ApiLogItem(
          url: 'https://shop.vn/api/one/call',
          method: 'GET',
          statusCode: 200,
          duration: 50,
          screen: 'Home',
          timestamp: DateTime(2026),
          queryParams: {
            'a': 'x' * 100,
            'b': '2',
            'c': '3',
            'd': '4',
            'msToken': _tok1,
          },
        ),
      );
    await t.pumpWidget(
      const MaterialApp(home: MonitorDashboardPage(initialScreen: 'Home')),
    );
    await t.pump(const Duration(milliseconds: 300));
    final row = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().startsWith('a='),
    );
    final text = (row.evaluate().first.widget as RichText).text.toPlainText();
    expect(text, contains('+60'));
    expect(text, contains('b=2'));
    expect(text, contains('c=3'));
    expect(text.contains('d=4'), isFalse);
    expect(text, contains('+1'));
    expect(text.contains('msToken'), isFalse);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
