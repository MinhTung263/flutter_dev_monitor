import 'dart:async';
import 'dart:collection';

import 'thermal_tracker.dart';

/// Các chỉ số "sức khỏe" mà app nào cũng cần đo (rút từ những lần tối ưu
/// EasyPOS): gọi API trùng, UI đứng hình (ANR), thời gian khởi động, nghi rò
/// rỉ RAM theo lượt vào màn. Thuần Dart (không phụ thuộc Flutter) → test được, chi phí gần như 0.
class AppHealth {
  final DuplicateApiDetector duplicates = DuplicateApiDetector();
  final UiStallDetector stalls = UiStallDetector();
  final RamLeakTracker ramLeaks = RamLeakTracker();
  final ThermalTracker thermal = ThermalTracker();

  /// Từ lúc tiến trình khởi động tới frame đầu tiên (ms); null = chưa đo được.
  int? coldStartMs;

  void clear() {
    duplicates.clear();
    stalls.clear();
    ramLeaks.clear();
    thermal.clear();
  }
}

// ── 1. Gọi API trùng ────────────────────────────────────────────────────────

class DuplicateApiHit {
  final String endpoint;
  final String screen;
  final DateTime at;
  final int gapMs;
  const DuplicateApiHit({
    required this.endpoint,
    required this.screen,
    required this.at,
    required this.gapMs,
  });
}

/// Cùng method + URL (kể cả query) + body, bắt đầu cách nhau ≤ [window] ⇒
/// gọi trùng (vd. vào màn bán hàng gọi cùng API 3 lần trong 2 giây).
class DuplicateApiDetector {
  static const Duration window = Duration(seconds: 2);
  static const int _maxHits = 50;
  static const int _maxKeys = 300;

  final LinkedHashMap<String, DateTime> _lastStart = LinkedHashMap();
  final ListQueue<DuplicateApiHit> _hits = ListQueue();
  final Map<String, int> _countByEndpoint = {};
  int total = 0;

  List<DuplicateApiHit> get hits => List.unmodifiable(_hits);

  /// Endpoint bị gọi trùng nhiều nhất (giảm dần).
  List<MapEntry<String, int>> get topEndpoints {
    final list = _countByEndpoint.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return list;
  }

  /// Trả về true nếu lần gọi này trùng một lần gọi trước đó.
  bool record({
    required String method,
    required String url,
    required String? body,
    required DateTime start,
    required String screen,
    required String endpoint,
  }) {
    final key = '$method $url ${body ?? ''}';
    final prev = _lastStart[key];
    _lastStart.remove(key);
    _lastStart[key] = start;
    if (_lastStart.length > _maxKeys) _lastStart.remove(_lastStart.keys.first);
    if (prev == null) return false;
    final gap = start.difference(prev).inMilliseconds.abs();
    if (gap > window.inMilliseconds) return false;
    total++;
    _countByEndpoint[endpoint] = (_countByEndpoint[endpoint] ?? 0) + 1;
    _hits.addLast(
      DuplicateApiHit(
        endpoint: endpoint,
        screen: screen,
        at: start,
        gapMs: gap,
      ),
    );
    if (_hits.length > _maxHits) _hits.removeFirst();
    return true;
  }

  void clear() {
    _lastStart.clear();
    _hits.clear();
    _countByEndpoint.clear();
    total = 0;
  }
}

// ── 2. UI đứng hình (luồng chính bị chặn) ───────────────────────────────────

class UiStall {
  final int durationMs;
  final String screen;
  final DateTime at;
  const UiStall({
    required this.durationMs,
    required this.screen,
    required this.at,
  });
}

/// Nhịp tim 100ms trên luồng chính: nếu một nhịp tới trễ hơn [threshold] thì
/// luồng chính đã bị chặn (tác vụ Dart nặng, I/O đồng bộ…) — đây là thứ gây
/// ANR, và KHÁC jank: khi luồng bị chặn thì không có frame nào để đo jank.
/// Bỏ qua khi app không ở foreground (timer bị hệ điều hành tạm dừng).
class UiStallDetector {
  static const Duration tick = Duration(milliseconds: 100);
  static const int thresholdMs = 700;
  static const int _maxStalls = 50;

  Timer? _timer;
  final Stopwatch _sw = Stopwatch();
  int _lastTickMs = 0;
  final ListQueue<UiStall> _stalls = ListQueue();
  int total = 0;
  int maxMs = 0;

  /// Màn hiện tại (để ghi kèm); gán từ ngoài.
  String Function() currentScreen = () => '';

  /// Gọi khi có lần đứng hình mới.
  void Function()? onStall;

  /// App đang ở foreground? (khi chạy nền, timer bị hệ điều hành tạm dừng →
  /// khoảng trễ không phải do luồng chính bị chặn). Tầng presentation gán
  /// theo vòng đời app; mặc định luôn foreground.
  bool Function() isForeground = () => true;

  /// Trả true nếu khoảng bị chặn (dài [gapMs], vừa kết thúc) là do chính
  /// DevMonitor (mở dashboard, kéo HUD…) → không tính cho app.
  bool Function(int gapMs)? isOwnWork;

  bool get isRunning => _timer != null;
  List<UiStall> get stalls => List.unmodifiable(_stalls);

  void start() {
    if (_timer != null) return;
    _sw
      ..reset()
      ..start();
    _lastTickMs = 0;
    _timer = Timer.periodic(tick, (_) => onTick(_sw.elapsedMilliseconds));
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _sw.stop();
  }

  /// Tách riêng để test được (truyền thời điểm giả, [foreground] giả).
  void onTick(int nowMs, {bool? foreground}) {
    final gap = nowMs - _lastTickMs;
    _lastTickMs = nowMs;
    if (!(foreground ?? isForeground())) return;
    final blocked = gap - tick.inMilliseconds;
    if (blocked < thresholdMs) return;
    if (isOwnWork?.call(gap) ?? false) return;
    total++;
    if (blocked > maxMs) maxMs = blocked;
    _stalls.addLast(
      UiStall(durationMs: blocked, screen: currentScreen(), at: DateTime.now()),
    );
    if (_stalls.length > _maxStalls) _stalls.removeFirst();
    onStall?.call();
  }

  void clear() {
    _stalls.clear();
    total = 0;
    maxMs = 0;
  }
}

// ── 3. Nghi rò rỉ RAM theo lượt vào màn ─────────────────────────────────────

class RamLeakSuspect {
  final String screen;
  final int visits;
  final double growthMb;
  const RamLeakSuspect({
    required this.screen,
    required this.visits,
    required this.growthMb,
  });
}

/// Ghi RAM mỗi lần VÀO một màn. Nếu ≥ [minVisits] lần vào liên tiếp RAM đều
/// cao hơn lần trước và tổng tăng ≥ [minGrowthMb] ⇒ nghi màn đó (hoặc lần
/// trước đó) giữ lại bộ nhớ không giải phóng (controller, stream, ảnh…).
class RamLeakTracker {
  static const int minVisits = 3;
  static const double minGrowthMb = 15;
  static const int _keep = 8;

  final Map<String, List<double>> _visits = {};

  void recordVisit(String screen, double ramMb) {
    if (screen.isEmpty || ramMb <= 0) return;
    final list = _visits.putIfAbsent(screen, () => []);
    list.add(ramMb);
    if (list.length > _keep) list.removeAt(0);
  }

  RamLeakSuspect? suspectFor(String screen) {
    final list = _visits[screen];
    if (list == null || list.length < minVisits) return null;
    // Chuỗi tăng liên tục dài nhất tính tới lần vào gần nhất.
    var start = list.length - 1;
    while (start > 0 && list[start] > list[start - 1]) {
      start--;
    }
    final visits = list.length - start;
    final growth = list.last - list[start];
    if (visits < minVisits || growth < minGrowthMb) return null;
    return RamLeakSuspect(screen: screen, visits: visits, growthMb: growth);
  }

  List<RamLeakSuspect> get suspects => [
    for (final s in _visits.keys)
      if (suspectFor(s) case final RamLeakSuspect r) r,
  ]..sort((a, b) => b.growthMb.compareTo(a.growthMb));

  void clear() => _visits.clear();
}
