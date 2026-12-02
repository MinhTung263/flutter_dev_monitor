import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('bật ping nhiều lần liên tiếp không rò timer lặp', (t) async {
    final c = MonitorController.instance;
    // Mô phỏng lúc khởi động: gọi bắt đầu 3 lần trong vòng 3 giây.
    c.updatePingMonitoring(visible: true);
    c.updatePingMonitoring(visible: true);
    c.updatePingMonitoring(visible: true);
    await t.pump(const Duration(seconds: 4));
    // Tắt: phải huỷ được mọi timer (nếu rò, test báo "Timer is still pending").
    c.updatePingMonitoring(visible: false);
    c.updateHardwareMonitoring(visible: false);
    await t.pump(const Duration(seconds: 60));
  });
}
