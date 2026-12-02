import 'package:flutter_dev_monitor/src/domain/services/frame_rate_meter.dart';
import 'package:flutter_test/flutter_test.dart';

void feed(
  FrameRateMeter m, {
  required int start,
  required int count,
  required int intervalUs,
}) {
  for (var i = 0; i < count; i++) {
    m.addFrame(start + i * intervalUs);
  }
}

void main() {
  test('màn 120Hz nhưng app chạy 60Hz → mục tiêu 60, không báo jank oan', () {
    final m = FrameRateMeter()..displayHz = 120;
    feed(m, start: 0, count: 60, intervalUs: 16667);
    expect(m.targetHz, 60);
    expect(m.targetBudgetUs, closeTo(16667, 1));
    expect(m.fps(effectiveFps: 60), closeTo(60, 0.5));
  });

  test('app thật sự chạy 120Hz → mục tiêu 120', () {
    final m = FrameRateMeter()..displayHz = 120;
    feed(m, start: 0, count: 120, intervalUs: 8333);
    expect(m.targetHz, 120);
    expect(m.fps(effectiveFps: 120), closeTo(120, 1));
  });

  test('animation rớt còn 30 khung/giây → FPS 30 (cách cũ vẫn báo ~60)', () {
    final m = FrameRateMeter()..displayHz = 60;
    feed(m, start: 0, count: 30, intervalUs: 16667); // đo được nhịp 60Hz trước
    feed(m, start: 2000000, count: 40, intervalUs: 33333);
    expect(m.targetHz, 60, reason: 'không bị kéo xuống 30');
    expect(m.fps(effectiveFps: 60), closeTo(30, 0.5));
  });

  test('frame thưa (UI tĩnh, cập nhật mỗi 100ms) → dùng FPS hiệu dụng', () {
    final m = FrameRateMeter()..displayHz = 60;
    feed(m, start: 0, count: 15, intervalUs: 100000);
    expect(m.fps(effectiveFps: 60), 60);
  });

  test('chưa có dữ liệu trên màn 120Hz → mặc định 60', () {
    final m = FrameRateMeter()..displayHz = 120;
    expect(m.targetHz, 60);
  });

  test('reset xoá tần số đã nhận', () {
    final m = FrameRateMeter()..displayHz = 120;
    feed(m, start: 0, count: 60, intervalUs: 8333);
    m.reset();
    expect(m.targetHz, 60);
  });
}
