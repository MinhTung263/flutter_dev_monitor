import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_dev_monitor/src/domain/entities/api_log_item.dart';
import 'package:flutter_dev_monitor/src/domain/services/app_health.dart';
import 'package:flutter_dev_monitor/src/presentation/controllers/self_activity.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MonitorSelfActivity', () {
    test('không đánh dấu → không chồng lên', () {
      final s = MonitorSelfActivity(isDashboardOpen: () => false);
      expect(s.isBusy, isFalse);
      expect(s.overlaps(s.nowMs - 1000, s.nowMs), isFalse);
    });

    test('mark → bận và chồng lên khoảng vừa qua', () {
      final s = MonitorSelfActivity(isDashboardOpen: () => false);
      s.mark();
      expect(s.isBusy, isTrue);
      expect(s.overlaps(s.nowMs - 1000, s.nowMs), isTrue);
    });

    test('dashboard mở → luôn bận', () {
      var open = true;
      final s = MonitorSelfActivity(isDashboardOpen: () => open);
      expect(s.isBusy, isTrue);
      open = false;
      // vẫn trong khoảng đệm ngay sau khi đóng
      expect(s.overlaps(s.nowMs - 100, s.nowMs), isTrue);
    });

    test('đang chạm HUD → bận tới khi nhấc tay', () {
      final s = MonitorSelfActivity(isDashboardOpen: () => false);
      s.pointerDown();
      expect(s.isBusy, isTrue);
      s.pointerUp();
      expect(s.isBusy, isTrue); // còn khoảng đệm hiệu ứng
    });
  });

  test('UiStallDetector bỏ qua lần chặn do monitor gây ra', () {
    final d = UiStallDetector()..isOwnWork = (_) => true;
    d.onTick(100, foreground: true);
    d.onTick(2000, foreground: true);
    expect(d.total, 0);
    d.isOwnWork = (_) => false;
    d.onTick(3000, foreground: true);
    expect(d.total, 1);
  });

  test('ước lượng RAM monitor giữ cho body log', () {
    ApiLogItem.bodyRetentionLimit = 0;
    final before = ApiLogItem.estimateRetainedBytes();
    ApiLogItem(
      url: 'https://x/a',
      method: 'GET',
      statusCode: 200,
      duration: 10,
      screen: 's',
      timestamp: DateTime(2026),
      responseBytes: 1000,
      responseBodyBuilder: () => '{}',
    );
    ApiLogItem(
      url: 'https://x/b',
      method: 'POST',
      statusCode: 200,
      duration: 10,
      screen: 's',
      timestamp: DateTime(2026),
      requestBody: 'abcd',
    );
    // 1000B response gốc ×3 + chuỗi 4 ký tự ×2
    expect(ApiLogItem.estimateRetainedBytes() - before, 3000 + 8);
  });
}
