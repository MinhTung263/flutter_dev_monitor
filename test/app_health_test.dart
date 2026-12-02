import 'package:flutter_dev_monitor/src/domain/services/app_health.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Gọi API trùng', () {
    final t0 = DateTime(2026, 1, 1, 10);
    bool rec(
      DuplicateApiDetector d,
      int ms, {
      String url = 'https://x/api/a?page=0',
      String? body,
    }) => d.record(
      method: 'GET',
      url: url,
      body: body,
      start: t0.add(Duration(milliseconds: ms)),
      screen: 'Sell',
      endpoint: 'api/a',
    );

    test('cùng request trong 2 giây → trùng', () {
      final d = DuplicateApiDetector();
      expect(rec(d, 0), isFalse);
      expect(rec(d, 300), isTrue);
      expect(rec(d, 900), isTrue);
      expect(d.total, 2);
      expect(d.topEndpoints.first.value, 2);
    });

    test('cách nhau > 2 giây / khác params / khác body → không trùng', () {
      final d = DuplicateApiDetector();
      rec(d, 0);
      expect(rec(d, 2500), isFalse);
      expect(rec(d, 2600, url: 'https://x/api/a?page=1'), isFalse);
      expect(rec(d, 2700, body: '{"a":1}'), isFalse);
      expect(d.total, 0);
    });
  });

  group('UI đứng hình', () {
    test('nhịp trễ ≥ 700ms khi app đang mở → ghi nhận', () {
      final s = UiStallDetector()..currentScreen = () => 'Sell';
      s.onTick(100, foreground: true);
      s.onTick(200, foreground: true);
      s.onTick(1400, foreground: true); // bị chặn 1.1s
      expect(s.total, 1);
      expect(s.maxMs, 1100);
      expect(s.stalls.first.screen, 'Sell');
    });

    test('trễ nhỏ hoặc app ở nền → bỏ qua', () {
      final s = UiStallDetector();
      s.onTick(100, foreground: true);
      s.onTick(500, foreground: true); // trễ 300ms
      s.onTick(9000, foreground: false); // app ở nền
      expect(s.total, 0);
    });
  });

  group('Nghi rò rỉ RAM', () {
    test('RAM tăng liên tục qua ≥ 3 lần vào, tổng ≥ 15MB → nghi', () {
      final r = RamLeakTracker();
      for (final v in <double>[300, 310, 322, 335]) {
        r.recordVisit('/sell', v);
      }
      final s = r.suspectFor('/sell')!;
      expect(s.visits, 4);
      expect(s.growthMb, 35);
    });

    test('RAM lên xuống bình thường → không nghi', () {
      final r = RamLeakTracker();
      for (final v in <double>[300, 330, 305, 320]) {
        r.recordVisit('/sell', v);
      }
      expect(r.suspectFor('/sell'), isNull);
    });

    test('tăng ít (< 15MB) → không nghi', () {
      final r = RamLeakTracker();
      for (final v in <double>[300, 303, 306, 309]) {
        r.recordVisit('/sell', v);
      }
      expect(r.suspectFor('/sell'), isNull);
    });
  });
}
