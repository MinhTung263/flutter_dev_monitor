import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/core/l10n/monitor_strings.dart';
import 'package:flutter_dev_monitor/src/domain/services/web_request_parser.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/api_log/api_trigger_label.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(WebPages.clear);
  setUpAll(() => MonitorStrings.debugOverrideLanguage('vi'));
  tearDownAll(() => MonitorStrings.debugOverrideLanguage(null));

  group('khoá màn web', () {
    test('bỏ tham số, thay mã bằng :id', () {
      expect(
        WebPages.keyOf('https://vay.vd.vn/ho-so/12345?token=abc'),
        'vay.vd.vn/ho-so/:id',
      );
      expect(
        WebPages.keyOf(
          'https://vay.vd.vn/ho-so/3f2504e0-4f89-11d3-9a0c-0305e82c3301/',
        ),
        'vay.vd.vn/ho-so/:id',
      );
      expect(WebPages.keyOf('https://vay.vd.vn/'), 'vay.vd.vn/');
      expect(WebPages.keyOf('https://vay.vd.vn/buoc-2'), 'vay.vd.vn/buoc-2');
    });

    test('route của trang một-trang sau dấu #', () {
      expect(
        WebPages.keyOf('https://vay.vd.vn/#/ho-so/9?x=1'),
        'vay.vd.vn#/ho-so/:id',
      );
      expect(
        WebPages.keyOf('https://vay.vd.vn/app#!/buoc-2'),
        'vay.vd.vn/app#/buoc-2',
      );
      // # thường (neo trong trang) không phải màn khác.
      expect(
        WebPages.keyOf('https://vay.vd.vn/gioi-thieu#muc-3'),
        'vay.vd.vn/gioi-thieu',
      );
    });
  });

  group('tên màn web', () {
    test('không có tiêu đề → đường dẫn; trang chủ → tên miền', () {
      expect(WebPages.labelOf('vay.vd.vn/ho-so/:id'), '/ho-so/:id');
      expect(WebPages.labelOf('vay.vd.vn/'), 'vay.vd.vn');
    });

    test('tiêu đề trùng giữa nhiều màn → kèm đường dẫn', () {
      WebPages.rememberTitles({
        'https://vay.vd.vn/': 'Vay vốn',
        'https://vay.vd.vn/buoc-2?id=1': 'Vay vốn',
        'https://vay.vd.vn/ket-qua': 'Kết quả',
      });
      expect(WebPages.labelOf('vay.vd.vn/'), 'Vay vốn · vay.vd.vn');
      expect(WebPages.labelOf('vay.vd.vn/buoc-2'), 'Vay vốn · /buoc-2');
      expect(WebPages.labelOf('vay.vd.vn/ket-qua'), 'Kết quả');
    });
  });

  test('API chia theo trang lúc gọi, kể cả trang một-trang đổi màn', () {
    final items = WebRequestParser.parse({
      'page': 'https://vay.vd.vn/#/buoc-2',
      'titles': {
        'https://vay.vd.vn/#/buoc-1': 'Thông tin khoản vay',
        'https://vay.vd.vn/#/buoc-2': 'Xác nhận',
      },
      'a': [
        {
          'k': 'fetch',
          'm': 'GET',
          'u': 'https://api.vd.vn/goi-vay',
          'pg': 'https://vay.vd.vn/#/buoc-1',
          't0': 1,
          't1': 5,
          's': 200,
        },
        {
          'k': 'xhr',
          'm': 'POST',
          'u': 'https://api.vd.vn/ho-so',
          'pg': 'https://vay.vd.vn/#/buoc-2',
          't0': 10,
          't1': 20,
          's': 201,
        },
        // Bản ghi cũ không có `pg` → trang hiện tại.
        {'k': 'fetch', 'm': 'GET', 'u': 'https://api.vd.vn/x', 't0': 30},
      ],
    }, '/loan');
    expect(items.map((e) => e.webPage), [
      'vay.vd.vn#/buoc-1',
      'vay.vd.vn#/buoc-2',
      'vay.vd.vn#/buoc-2',
    ]);
    expect(items.every((e) => e.screen == '/loan'), isTrue);
    expect(apiTriggerLabel(items[0]), 'Web · Thông tin khoản vay');
    expect(apiTriggerLabel(items[1]), 'Web · Xác nhận');
    // Bản sao (gộp log, đổi giai đoạn) giữ màn web.
    expect(items[1].copyWith(callCount: 2).webPage, 'vay.vd.vn#/buoc-2');
    // Tìm theo tên màn web.
    expect(items[0].matchesQuery('khoản vay'), isTrue);
    expect(items[1].matchesQuery('khoản vay'), isFalse);
  });

  group('yêu cầu thống kê', () {
    test('nhận ra theo tên miền + đường dẫn', () {
      String? n(String u) => ApiLogItem(
        url: u,
        method: 'POST',
        statusCode: 204,
        duration: 1,
        screen: '/',
        timestamp: DateTime(2026),
      ).trackerName;
      expect(
        n('https://region1.google-analytics.com/g/collect?v=2'),
        'Google Analytics',
      );
      expect(
        n('https://www.googletagmanager.com/gtag/js?id=G-1'),
        'Google Tag Manager',
      );
      expect(n('https://www.facebook.com/tr?id=1'), 'Facebook Pixel');
      expect(n('https://www.facebook.com/login'), isNull);
      expect(n('https://api.easypos.vn/orders'), isNull);
      // Tên miền chỉ "giống" — không nhầm.
      expect(n('https://notgoogle-analytics.com/x'), isNull);
    });

    test('không mở chu kỳ thao tác, không cộng vào thời gian tải', () {
      final c = MonitorController.instance..clearAll();
      c.logRoutePush('/web', null);
      final t0 = DateTime.now();
      c.addLog(
        ApiLogItem(
          url: 'https://api.vd.vn/a',
          method: 'GET',
          statusCode: 200,
          duration: 100,
          screen: '/web',
          timestamp: t0,
          isWeb: true,
        ),
      );
      // Analytics gửi lặp lại 30 s sau, kéo dài 5 s.
      c.addLog(
        ApiLogItem(
          url:
              'https://region1.google-analytics.com/g/collect?en=user_engagement',
          method: 'POST',
          statusCode: 204,
          duration: 5000,
          screen: '/web',
          timestamp: t0.add(const Duration(seconds: 30)),
          isWeb: true,
        ),
      );
      final s = c.screenStats('/web');
      expect(s.actionCycles, 0);
      expect(s.openCount, 1);
      expect(s.openMs, 100);
      final logs = c.globalApiLogs.where((l) => l.isTracker).toList();
      expect(logs, hasLength(1));
      expect(apiTriggerLabel(logs.single), 'Web · Thống kê · Google Analytics');
      c.clearAll();
    });
  });
}
