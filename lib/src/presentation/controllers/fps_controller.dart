import '../../core/constants/monitor_constants.dart';
import '../../domain/services/frame_rate_meter.dart';

/// Thống kê khung hình giật của một màn (hoặc cả phiên).
class JankStats {
  int frames = 0;
  int renderUs = 0;
  int jank = 0;
  int bigJank = 0;
  int dropped = 0;
  int jankUs = 0;

  /// Tỷ lệ khựng (PerfDog): thời gian các khung giật / tổng thời gian vẽ.
  double get stutterRate => (renderUs > 0 && jank > 0)
      ? (jankUs / renderUs * 100.0).clamp(0.0, 100.0)
      : 0.0;

  void record(int longestUs, int budgetUs) {
    frames++;
    renderUs += longestUs;
    if (longestUs <= budgetUs) return;
    jank++;
    jankUs += longestUs;
    final d = (longestUs ~/ budgetUs) - 1;
    if (d > 0) dropped += d;
    // Giật nặng: ≥ 100ms (≥ 6 khung ở 60Hz).
    if (longestUs >= 100000) bigJank++;
  }

  void addAll(JankStats o) {
    frames += o.frames;
    renderUs += o.renderUs;
    jank += o.jank;
    bigJank += o.bigJank;
    dropped += o.dropped;
    jankUs += o.jankUs;
  }

  static final JankStats empty = JankStats();
}

class FpsController {
  final FrameRateMeter meter = FrameRateMeter();
  double currentFps = 60.0;
  double currentBuildMs = 0.0;
  double currentGpuMs = 0.0;
  int jankFrameCount = 0;
  int bigJankFrameCount = 0;
  int dropFrameCount = 0;
  int totalFrameCount = 0;
  int totalRenderDurationUs = 0;
  int totalJankDurationUs = 0;
  bool isIdle = false;

  /// PerfDog Stutter Rate (%): Total duration of jank frames / Total frame duration * 100
  double get stutterRate => (totalRenderDurationUs > 0 && jankFrameCount > 0)
      ? (totalJankDurationUs / totalRenderDurationUs * 100.0).clamp(0.0, 100.0)
      : 0.0;

  Map<String, List<double>> fpsHistoryMap = {};
  final List<double> overlayFpsHistory = [];
  final List<double> overlayGpuHistory = [];
  final List<double> overlayBuildHistory = [];

  static const int _maxHistory = 150;
  static const int _maxOverlay = 60;

  void addSample(String screenName, double fps) {
    if (screenName.isEmpty || screenName == MonitorConstants.unknownRoute) {
      return;
    }
    fpsHistoryMap[screenName] ??= [];
    fpsHistoryMap[screenName]!.add(fps);
    if (fpsHistoryMap[screenName]!.length > _maxHistory) {
      fpsHistoryMap[screenName]!.removeAt(0);
    }
  }

  void addOverlaySamples(double fps, double gpuMs, double buildMs) {
    void addCapped(List<double> list, double value) {
      if (value > 0) {
        list.add(value);
        if (list.length > _maxOverlay) list.removeAt(0);
      }
    }

    addCapped(overlayFpsHistory, fps);
    addCapped(overlayGpuHistory, gpuMs);
    addCapped(overlayBuildHistory, buildMs);
  }

  void update(double fps, double buildMs, double gpuMs, {bool isIdle = false}) {
    currentFps = fps;
    currentBuildMs = buildMs;
    currentGpuMs = gpuMs;
    this.isIdle = isIdle;
  }

  /// Giật theo từng màn — HUD hiện số của màn đang mở (cùng phạm vi với số
  /// API), dashboard hiện số của màn được chọn.
  final Map<String, JankStats> jankByScreen = {};

  JankStats jankFor(String screen) => jankByScreen[screen] ?? JankStats.empty;

  /// Records timing of each frame according to PerfDog / DevTools specs
  void recordTiming({
    required int longestUs,
    required int targetBudgetUs,
    String? screen,
  }) {
    if (screen != null &&
        screen.isNotEmpty &&
        screen != MonitorConstants.unknownRoute) {
      jankByScreen
          .putIfAbsent(screen, JankStats.new)
          .record(longestUs, targetBudgetUs);
    }
    totalFrameCount++;
    totalRenderDurationUs += longestUs;
    if (longestUs > targetBudgetUs) {
      jankFrameCount++;
      totalJankDurationUs += longestUs;
      final dropped = (longestUs ~/ targetBudgetUs) - 1;
      if (dropped > 0) {
        dropFrameCount += dropped;
      }
      // BigJank: severe stutter >= 100ms (>= 6 frames dropped at 60Hz)
      if (longestUs >= 100000) {
        bigJankFrameCount++;
      }
    }
  }

  void clearOverlayHistory() {
    overlayFpsHistory.clear();
    overlayGpuHistory.clear();
    overlayBuildHistory.clear();
  }

  void clearScreen(String screen) {
    fpsHistoryMap.remove(screen);
    jankByScreen.remove(screen);
  }

  void renameSession(String oldScreen, String newScreen) {
    if (oldScreen == newScreen) return;
    final oldBase = oldScreen.contains('#')
        ? oldScreen.split('#').first
        : oldScreen;
    final newBase = newScreen.contains('#')
        ? newScreen.split('#').first
        : newScreen;

    final keysToMigrate = {...fpsHistoryMap.keys, ...jankByScreen.keys}.where((
      k,
    ) {
      if (k == newScreen) return false;
      if (k == oldScreen) return true;
      if (oldBase == newBase) {
        final kBase = k.contains('#') ? k.split('#').first : k;
        return kBase == newBase;
      }
      return false;
    }).toList();

    for (final k in keysToMigrate) {
      final jank = jankByScreen.remove(k);
      if (jank != null) {
        jankByScreen.putIfAbsent(newScreen, JankStats.new).addAll(jank);
      }
      final samples = fpsHistoryMap.remove(k);
      if (samples != null && samples.isNotEmpty) {
        final target = fpsHistoryMap.putIfAbsent(newScreen, () => <double>[]);
        target.addAll(samples);
        if (target.length > _maxHistory) {
          target.removeRange(0, target.length - _maxHistory);
        }
      }
    }
  }

  void clearAll() {
    meter.reset();
    fpsHistoryMap = {};
    jankByScreen.clear();
    jankFrameCount = 0;
    bigJankFrameCount = 0;
    dropFrameCount = 0;
    totalFrameCount = 0;
    totalRenderDurationUs = 0;
    totalJankDurationUs = 0;
    currentFps = 60.0;
    currentBuildMs = 0.0;
    currentGpuMs = 0.0;
    clearOverlayHistory();
  }
}
