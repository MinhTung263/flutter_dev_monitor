import 'package:flutter_dev_monitor/src/presentation/controllers/fps_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const budget = 16667; // 60 Hz

  test('giật được tính theo từng màn; tổng phiên vẫn giữ', () {
    final f = FpsController();
    for (var i = 0; i < 5; i++) {
      f.recordTiming(longestUs: 8000, targetBudgetUs: budget, screen: '/a');
    }
    f.recordTiming(longestUs: 40000, targetBudgetUs: budget, screen: '/a');
    f.recordTiming(longestUs: 150000, targetBudgetUs: budget, screen: '/a');
    f.recordTiming(longestUs: 30000, targetBudgetUs: budget, screen: '/b');

    expect(f.jankFor('/a').jank, 2);
    expect(f.jankFor('/a').bigJank, 1);
    expect(f.jankFor('/a').frames, 7);
    expect(f.jankFor('/b').jank, 1);
    expect(f.jankFor('/c').jank, 0);
    // Tổng phiên.
    expect(f.jankFrameCount, 3);
    expect(f.bigJankFrameCount, 1);
    // Khựng: thời gian khung giật / tổng thời gian vẽ.
    expect(
      f.jankFor('/a').stutterRate,
      closeTo((40000 + 150000) / (5 * 8000 + 40000 + 150000) * 100, 0.01),
    );
  });

  test('đổi tên màn (tìm được tiêu đề) gộp số giật sang tên mới', () {
    final f = FpsController();
    f.recordTiming(longestUs: 40000, targetBudgetUs: budget, screen: '/a');
    f.recordTiming(longestUs: 40000, targetBudgetUs: budget, screen: '/a#Đơn');
    f.renameSession('/a', '/a#Đơn');
    expect(f.jankFor('/a').jank, 0);
    expect(f.jankFor('/a#Đơn').jank, 2);
  });

  test('màn không xác định không có số riêng', () {
    final f = FpsController();
    f.recordTiming(
      longestUs: 40000,
      targetBudgetUs: budget,
      screen: '/unknown',
    );
    expect(f.jankByScreen, isEmpty);
    expect(f.jankFrameCount, 1);
  });
}
