import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_dev_monitor/src/domain/services/web_trackers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WebTrackers', () {
    test('SDK TikTok / ByteDance trên trang đăng nhập TikTok Seller', () {
      for (final url in [
        'https://mon-va.byteoversea.com/monitor_browser/collect/batch/',
        'https://analytics-ipv6.tiktokw.us/api/v2/pixel',
        'https://mssdk-va.tiktokw.us/web/report?msToken=a',
        'https://mcs-va.tiktokv.com/v1/list',
        'https://mssdk-i18n.byteintlapi.com/web/common',
      ]) {
        expect(WebTrackers.nameOf(url), 'TikTok SDK', reason: url);
      }
    });

    test('tên miền con / đường dẫn thống kê chỉ xét với WebView', () {
      const urls = [
        'https://analytics.shop.vn/api/event',
        'https://stats2.example.com/hit',
        'https://log-sg.example.com/batch',
        'https://seller-vn.tiktok.com/web/report?msToken=a',
        'https://example.com/g/collect?v=2',
        'https://example.com/api/monitor_browser/collect',
      ];
      for (final url in urls) {
        expect(WebTrackers.nameOf(url, web: true), isNotNull, reason: url);
        expect(WebTrackers.nameOf(url), isNull, reason: url);
      }
    });

    test('API nghiệp vụ không bị coi là thống kê', () {
      for (final url in [
        'https://seller-vn.tiktok.com/api/v1/seller/info',
        'https://login.example.com/api/session',
        'https://monitor.example.com/api/orders',
        'https://logistics.example.com/api/shipments',
        'https://api.example.com/report/sales',
        'https://api.example.com/web/report/daily',
        'https://mcsa.example.com/api',
      ]) {
        expect(WebTrackers.nameOf(url, web: true), isNull, reason: url);
      }
    });
  });

  test('request thống kê gửi lặp không tính là "gọi trùng"', () {
    final c = MonitorController.instance
      ..clearAll()
      ..isDashboardOpen = true;
    addTearDown(() => c.isDashboardOpen = false);
    final before = c.health.duplicates.total;
    for (var i = 0; i < 3; i++) {
      c.addLog(
        ApiLogItem(
          url: 'https://mon-va.byteoversea.com/monitor_browser/collect/batch/',
          method: 'POST',
          statusCode: 200,
          duration: 20,
          screen: 'Home',
          timestamp: DateTime(2026, 1, 1, 0, 0, 0, i * 100),
          requestBody: '{"a":1}',
          isWeb: true,
        ),
      );
    }
    expect(c.health.duplicates.total, before);
    // API thật gọi trùng trong 2 giây vẫn được tính.
    for (var i = 0; i < 2; i++) {
      c.addLog(
        ApiLogItem(
          url: 'https://shop.vn/api/orders',
          method: 'GET',
          statusCode: 200,
          duration: 20,
          screen: 'Home',
          timestamp: DateTime(2026, 1, 1, 0, 0, 1, i * 100),
        ),
      );
    }
    expect(c.health.duplicates.total, before + 1);
  });
}
