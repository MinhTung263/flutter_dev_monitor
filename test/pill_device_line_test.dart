import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_dev_monitor/src/presentation/widgets/overlay/fps_overlay_pill_badge.dart';

void main() {
  test('rút gọn tên máy cho viên HUD', () {
    expect(
      compactDeviceLine('iPad Pro 13-inch (M5) (Simulator) • iOS 26.1'),
      'iPad Pro 13″ M5 · Sim 26.1',
    );
    expect(
      compactDeviceLine('Galaxy S24 Ultra (SM-S928B) • Android 15'),
      'Galaxy S24 Ultra · 15',
    );
    expect(
      compactDeviceLine('iPhone 17 Pro • iOS 26.0'),
      'iPhone 17 Pro · 26.0',
    );
    expect(
      compactDeviceLine('iPhone (iPhone19,1) • iOS 27.0'),
      'iPhone · 27.0',
    );
    expect(
      compactDeviceLine('iPad (10th generation) • iOS 18.0'),
      'iPad · 18.0',
    );
    expect(compactDeviceLine('Android'), 'Android');
  });
}
