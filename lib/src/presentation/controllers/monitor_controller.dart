import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;

import '../../core/constants/monitor_constants.dart';
import '../../core/l10n/monitor_strings.dart';
import '../theme/monitor_theme.dart';
import '../../di/monitor_dependencies.dart';
import '../../domain/entities/hardware_snapshot.dart';
import '../../domain/repositories/hardware_repository.dart';
import '../../domain/entities/api_log_item.dart';
import '../../domain/entities/error_log_item.dart';
import '../../domain/entities/route_log_item.dart';
import '../../integration/monitor_navigator_observer.dart';
import '../../integration/webview_monitor.dart';
import 'api_log_controller.dart';
import 'error_log_controller.dart';
import '../../domain/services/app_health.dart';
import 'fps_controller.dart';
import 'self_activity.dart';
import '../../domain/services/frame_rate_meter.dart';
import 'hardware_controller.dart';
import 'route_log_controller.dart';

/// The main controller that holds the state of the dev monitor (logs, metrics, etc.).
class MonitorController extends ChangeNotifier {
  MonitorController._() {
    _init();
    _applyRetentionPolicy();
  }

  /// Số request gần nhất còn giữ nội dung body khi DevMonitor đang ẩn.
  static const int hiddenBodyRetention = 20;

  /// DevMonitor ẩn (bản prod/staging) thì vẫn ghi log nhưng gọn: chỉ giữ body
  /// của [hiddenBodyRetention] request gần nhất và ít màn/log hơn — giữ body
  /// của mọi request là giữ nguyên dữ liệu response đã parse trong RAM. Mở
  /// overlay/dashboard thì ghi đầy đủ như cũ.
  void _applyRetentionPolicy() {
    final active = isMonitoringActive;
    ApiLogItem.bodyRetentionLimit = active ? 0 : hiddenBodyRetention;
    _apiLog.compact = !active;
  }

  static MonitorController? _instance;

  /// The singleton instance of [MonitorController].
  static MonitorController get instance => _instance ??= MonitorController._();

  final _apiLog = ApiLogController();

  final _fps = FpsController();
  final _hardware = HardwareController();
  final _errorLog = ErrorLogController();
  final _routeLog = RouteLogController();
  final HardwareRepository _hardwareRepo =
      MonitorDependencies.hardwareRepository;

  /// Chỉ số sức khỏe chung (gọi API trùng, đứng hình, khởi động, rò rỉ RAM).
  final AppHealth health = AppHealth();

  /// Lúc DevMonitor tự làm việc (HUD, dashboard…) — để loại khỏi số đo app.
  late final MonitorSelfActivity selfActivity = MonitorSelfActivity(
    isDashboardOpen: () => _isDashboardOpen,
  );

  /// RAM ước lượng của riêng DevMonitor (MB) — đã trừ khỏi [currentRam].
  double get monitorRam => _hardware.monitorRam;

  /// Ước lượng RAM monitor đang giữ: body log + ~1KB/log (header, query,
  /// tham số…). Chỉ tính khi đọc RAM (3–15 giây một lần) nên gần như không tốn.
  double _estimateSelfRamMb() {
    var logs = 0;
    for (final l in _apiLog.initLogsMap.values) {
      logs += l.length;
    }
    for (final l in _apiLog.refreshLogsMap.values) {
      logs += l.length;
    }
    final bytes = ApiLogItem.estimateRetainedBytes() + logs * 1024;
    return bytes / (1024 * 1024);
  }

  // All screen names seen this session — ordered by last visit (most recent last).
  // A screen that is re-visited is moved to the end so .reversed gives newest-first.
  final List<String> _visitedScreens = [];

  Timer? _hardwareTimer;
  Timer? _pingTimer;

  /// Hẹn giờ bắt đầu ping (trễ 3 giây) — giữ lại để huỷ được: gọi bắt đầu
  /// nhiều lần liên tiếp không được sinh thêm timer lặp.
  Timer? _pingStartTimer;
  int? _currentPingMs;
  bool _disposed = false;
  bool _isReportingError = false;
  bool _isOverlayVisible = false;

  /// Maps a base container route (e.g. '/page_builder') to its latest resolved
  /// initial tab route so in-flight APIs during route initialization are reconciled.
  final Map<String, String> _containerToTabRoute = {};

  /// Whether either the floating overlay or the dashboard is currently active.
  bool get isMonitoringActive => _isOverlayVisible || _isDashboardOpen;
  bool get isOverlayVisible => _isOverlayVisible;

  bool _isDashboardOpen = false;
  bool get isDashboardOpen => _isDashboardOpen;
  set isDashboardOpen(bool value) {
    if (_isDashboardOpen != value) {
      _isDashboardOpen = value;
      // Hiệu ứng đóng dashboard vẫn là frame của monitor.
      selfActivity.mark();
      _apiLog.isDashboardOpen = value;
      _apiLog.updateView(_apiLog.currentViewedScreen);
      updatePingMonitoring();
      updateHardwareMonitoring();
      notifyListeners();
    }
  }

  bool _alertsDismissed = false;
  bool get alertsDismissed => _alertsDismissed;

  void dismissAlerts() {
    if (!_alertsDismissed) {
      _alertsDismissed = true;
      notifyListeners();
    }
  }

  /// Custom route name mappings (e.g., {'/home': 'Home Screen'})
  static Map<String, String> customRouteNames = {};

  void updateCustomRouteName(String route, String title) {
    final baseRoute = route.contains('#') ? route.split('#').first : route;
    bool changed = false;
    if (customRouteNames[route] != title) {
      customRouteNames[route] = title;
      changed = true;
    }
    if (baseRoute.isNotEmpty && customRouteNames[baseRoute] != title) {
      customRouteNames[baseRoute] = title;
      changed = true;
    }
    if (changed && isMonitoringActive) {
      notifyListeners();
    }
  }

  static String formatRouteName(String route) {
    // If route has a #title suffix (e.g. "/~PRODUCT/PRODDETAIL#Tạo sản phẩm mới"),
    // extract the title part as the display name.
    if (route.contains('#')) {
      final title = route.split('#').last;
      if (title.isNotEmpty) return title;
    }
    if (customRouteNames.containsKey(route)) {
      return customRouteNames[route]!;
    }
    if (route == MonitorConstants.allScreensKey) {
      return LocaleKeys.allScreens.tr;
    }
    if (route == MonitorConstants.unknownRoute) {
      return LocaleKeys.unknownScreen.tr;
    }
    if (route.isEmpty) return '';

    String path = route;
    if (path.contains('/')) {
      path = path.split('/').last;
    }
    return path;
  }

  // ── Expose API log state ──────────────────────────────────────────────

  List<ApiLogItem> get apiLogs => _apiLog.apiLogs;
  List<ApiLogItem> get globalApiLogs => _apiLog.globalApiLogs;
  Map<String, List<ApiLogItem>> get initLogsMap => _apiLog.initLogsMap;
  Map<String, List<ApiLogItem>> get refreshLogsMap => _apiLog.refreshLogsMap;
  int get initApiCount => _apiLog.initApiCount;

  /// Phiên bản danh sách log API (tăng khi thêm / xoá) — khoá cache cho UI.
  int get apiLogsVersion => _apiLog.version;
  int get refreshApiCount => _apiLog.refreshApiCount;
  int get initTotalDuration => _apiLog.initTotalDuration;
  int get refreshTotalDuration => _apiLog.refreshTotalDuration;
  int get totalRefreshApiCount => _apiLog.totalRefreshApiCount;
  int get totalRefreshDuration => _apiLog.totalRefreshDuration;
  int get errorCount => _apiLog.errorCount;
  int get globalApiErrorCount => _apiLog.globalApiErrorCount;
  int get globalSlowApiCount => _apiLog.globalSlowApiCount;

  DateTime? sessionStartTime(String screen) => _apiLog.sessionStartTime(screen);

  ScreenApiStats screenStats(String screen) => _apiLog.statsForScreen(screen);

  bool get isCurrentScreenInRefresh {
    final contentRoute = MonitorNavigatorObserver.currentContentRoute;
    if (_apiLog.isInRefresh(contentRoute)) return true;
    return _apiLog.isInRefresh(MonitorNavigatorObserver.currentRoute);
  }

  int get currentPhaseApiCount {
    if (isDashboardOpen) {
      return _apiLog.apiLogs.length;
    } else {
      return isCurrentScreenInRefresh ? refreshApiCount : initApiCount;
    }
  }

  // ── Expose FPS state ──────────────────────────────────────────────────

  double get currentFps => _fps.currentFps;
  FrameRateMeter get frameRateMeter => _fps.meter;
  double get currentBuildMs => _fps.currentBuildMs;
  double get currentGpuMs => _fps.currentGpuMs;
  int get jankFrameCount => _fps.jankFrameCount;
  int get bigJankFrameCount => _fps.bigJankFrameCount;
  int get dropFrameCount => _fps.dropFrameCount;
  double get stutterRate => _fps.stutterRate;

  /// Giật của một màn; [MonitorConstants.allScreensKey] = cả phiên.
  JankStats jankFor(String screen) {
    if (screen == MonitorConstants.allScreensKey) {
      return JankStats()
        ..frames = _fps.totalFrameCount
        ..renderUs = _fps.totalRenderDurationUs
        ..jank = _fps.jankFrameCount
        ..bigJank = _fps.bigJankFrameCount
        ..dropped = _fps.dropFrameCount
        ..jankUs = _fps.totalJankDurationUs;
    }
    return _fps.jankFor(screen);
  }

  /// Giật của màn đang mở (HUD) — cùng phạm vi với số API trên HUD.
  JankStats get currentScreenJank =>
      _fps.jankFor(MonitorNavigatorObserver.currentRoute);
  int get totalFrameCount => _fps.totalFrameCount;
  bool get isIdle => _fps.isIdle;
  Map<String, List<double>> get fpsHistoryMap => _fps.fpsHistoryMap;
  List<double> get overlayFpsHistory => _fps.overlayFpsHistory;
  List<double> get overlayGpuHistory => _fps.overlayGpuHistory;
  List<double> get overlayBuildHistory => _fps.overlayBuildHistory;

  /// Number of upcoming frame timings to ignore (e.g. immediately after reset/clearAll)
  /// so that the heavy reset-button tap and widget-rebuild frame does not immediately
  /// register as Jank/100% Stutter Rate.
  int skipTimingFrames = 0;

  // ── Visited screens (never cleared on pop, ordered by last visit) ────

  /// Returns screen names in last-visited-first order (newest at index 0).
  List<String> get visitedScreens =>
      List.unmodifiable(_visitedScreens.reversed.toList());

  // ── Expose error log state ────────────────────────────────────────────

  List<ErrorLogItem> get errorLogs => _errorLog.errors;
  int get flutterErrorCount => _errorLog.count;

  // ── Expose route log state ────────────────────────────────────────────

  List<RouteLogItem> get routeLogs => _routeLog.logs;
  int get routeLogCount => _routeLog.count;

  // ── Expose daily stats ────────────────────────────────────────────────

  /// Fetches daily statistics from the rolling persistent storage.

  void logRoutePush(String route, String? from, {String routeType = 'page'}) {
    _routeLog.logPush(route, from, routeType: routeType);
    if (isMonitoringActive) notifyListeners();
  }

  void logRoutePop(String route, String? to, {String routeType = 'page'}) {
    _routeLog.logPop(route, to, routeType: routeType);
    if (isMonitoringActive) notifyListeners();
  }

  void logRouteReplace(
    String oldRoute,
    String newRoute, {
    String routeType = 'page',
  }) {
    _routeLog.logReplace(oldRoute, newRoute, routeType: routeType);
    if (isMonitoringActive) notifyListeners();
  }

  // ── Expose ping state ────────────────────────────────────────────────

  int? get currentPingMs => _currentPingMs;

  // ── Expose hardware & image cache state ───────────────────────────────

  double get currentRam => _hardware.currentRam;
  double get totalRam => _hardware.totalRam;
  double get appDiskUsed => _hardware.appDiskUsed;
  double get totalDisk => _hardware.totalDisk;
  double get freeDisk => _hardware.freeDisk;
  bool get ramIsAppLimit => _hardware.ramIsAppLimit;
  bool get isSimulator => _hardware.isSimulator;

  /// RAM vật lý cả máy (MB); bản plugin cũ không gửi → dùng [totalRam] khi
  /// đó không phải giới hạn của app.
  double get deviceRam => _hardware.deviceRam > 0
      ? _hardware.deviceRam
      : (_hardware.ramIsAppLimit ? 0 : _hardware.totalRam);
  double get deviceRamFree => _hardware.deviceRamFree;
  Map<String, List<double>> get ramHistoryMap => _hardware.ramHistoryMap;
  List<double> get globalRamHistory => _hardware.globalRamHistory;
  String get deviceModel => _hardware.deviceModel;

  /// API do trang web trong WebView tự gọi (chỉ chạy khi HUD / dashboard
  /// đang hiển thị).
  final WebViewMonitor webViews = WebViewMonitor();

  @visibleForTesting
  void debugSetHardware(HardwareSnapshot snapshot) {
    _hardware.update(snapshot, MonitorNavigatorObserver.currentRoute);
    _recordThermal(snapshot);
    notifyListeners();
  }

  /// Ghi mức nóng vào [health] — gán cho màn đang mở (không gán cho
  /// dashboard của monitor).
  void _recordThermal(HardwareSnapshot snapshot) {
    final route = MonitorNavigatorObserver.currentRoute;
    final onAppScreen =
        route != MonitorConstants.dashboardRoute &&
        route != MonitorConstants.unknownRoute &&
        route.isNotEmpty;
    health.thermal.record(
      level: snapshot.thermal,
      batteryTempC: snapshot.batteryTempC,
      isSimulator: snapshot.isSimulator,
      screen: onAppScreen ? formatRouteName(route) : null,
    );
  }

  @visibleForTesting
  void debugSetDeviceModel(String model) {
    _hardware.deviceModel = model;
    notifyListeners();
  }

  /// Current number of cached images in Flutter's [ImageCache].
  int get imageCacheCount {
    try {
      return PaintingBinding.instance.imageCache.currentSize;
    } catch (_) {
      return 0;
    }
  }

  /// Maximum allowed images in Flutter's [ImageCache].
  int get imageCacheMaxCount {
    try {
      return PaintingBinding.instance.imageCache.maximumSize;
    } catch (_) {
      return 0;
    }
  }

  /// Current memory used by Flutter's [ImageCache] in MB.
  double get imageCacheMb {
    try {
      return PaintingBinding.instance.imageCache.currentSizeBytes /
          (1024.0 * 1024.0);
    } catch (_) {
      return 0.0;
    }
  }

  /// Maximum memory budget for Flutter's [ImageCache] in MB.
  double get imageCacheMaxMb {
    try {
      return PaintingBinding.instance.imageCache.maximumSizeBytes /
          (1024.0 * 1024.0);
    } catch (_) {
      return 0.0;
    }
  }

  /// Number of live image objects currently tracked by [ImageCache].
  int get liveImageCount {
    try {
      return PaintingBinding.instance.imageCache.liveImageCount;
    } catch (_) {
      return 0;
    }
  }

  // ── Lifecycle ─────────────────────────────────────────────────────────

  void _init() {
    _loadDeviceModel();
    health.stalls
      ..currentScreen = (() => MonitorNavigatorObserver.currentRoute)
      ..onStall = _onUiStall
      ..isForeground = (() =>
          (WidgetsBinding.instance.lifecycleState ??
              AppLifecycleState.resumed) ==
          AppLifecycleState.resumed)
      ..isOwnWork = ((gapMs) {
        final now = selfActivity.nowMs;
        return selfActivity.overlaps(now - gapMs, now);
      });
    _measureColdStart();
    updateHardwareMonitoring();
    updatePingMonitoring();
    _hookFlutterErrors();
    MonitorColors.load(); // fire-and-forget: restores persisted theme
  }

  void _onUiStall() {
    _alertsDismissed = false;
    if (isMonitoringActive) notifyListeners();
  }

  /// Thời gian khởi động: tiến trình bắt đầu → frame đầu tiên. Chỉ đo được
  /// khi DevMonitor có mặt từ trước frame đầu (DevMonitor.builder trong
  /// MaterialApp) — nếu frame đầu đã vẽ rồi thì bỏ qua (số đo sẽ sai).
  void _measureColdStart() {
    try {
      final binding = WidgetsBinding.instance;
      if (binding.firstFrameRasterized) return;
      binding.waitUntilFirstFrameRasterized.then((_) async {
        final ms = await _hardwareRepo.fetchProcessUptimeMs();
        if (_disposed || ms == null || ms <= 0) return;
        health.coldStartMs = ms;
        if (isMonitoringActive) notifyListeners();
      });
    } catch (_) {}
  }

  bool _shouldIgnoreError(String exception, String stack, [String? info]) {
    final excLower = exception.toLowerCase();
    final stackLower = stack.toLowerCase();
    final infoLower = info?.toLowerCase() ?? '';

    if (stackLower.contains('flutter_dev_monitor') ||
        excLower.contains('flutter_dev_monitor') ||
        infoLower.contains('flutter_dev_monitor')) {
      return true;
    }

    final activeRoute = MonitorNavigatorObserver.actualTopRoute.toLowerCase();
    if (activeRoute.contains('monitor')) {
      return true;
    }

    return false;
  }

  void _hookFlutterErrors() {
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      if (_isReportingError) {
        originalOnError?.call(details);
        return;
      }
      _isReportingError = true;
      try {
        final exceptionStr = details.exceptionAsString();
        final stackStr = details.stack?.toString() ?? '';
        final infoStr = details.toString();
        if (!_shouldIgnoreError(exceptionStr, stackStr, infoStr)) {
          _alertsDismissed = false;
          final errorRoute = MonitorNavigatorObserver.currentRoute.isEmpty
              ? MonitorConstants.unknownRoute
              : MonitorNavigatorObserver.currentRoute;
          _errorLog.addError(
            exceptionStr,
            stackStr,
            ErrorLogItem.typeFlutter,
            errorRoute,
          );

          if (!_disposed) {
            scheduleMicrotask(() {
              if (!_disposed) {
                notifyListeners();
              }
            });
          }
        }
      } catch (_) {
      } finally {
        _isReportingError = false;
      }
      originalOnError?.call(details);
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      if (_isReportingError) {
        return false;
      }
      _isReportingError = true;
      try {
        final exceptionStr = error.toString();
        final stackStr = stack.toString();
        if (!_shouldIgnoreError(exceptionStr, stackStr)) {
          _alertsDismissed = false;
          final errorRoute = MonitorNavigatorObserver.currentRoute.isEmpty
              ? MonitorConstants.unknownRoute
              : MonitorNavigatorObserver.currentRoute;
          _errorLog.addError(
            exceptionStr,
            stackStr,
            ErrorLogItem.typeDart,
            errorRoute,
          );

          if (!_disposed) {
            scheduleMicrotask(() {
              if (!_disposed) {
                notifyListeners();
              }
            });
          }
        }
      } catch (_) {
      } finally {
        _isReportingError = false;
      }
      return false;
    };
  }

  @override
  void dispose() {
    _disposed = true;
    _hardwareTimer?.cancel();
    _pingStartTimer?.cancel();
    _pingTimer?.cancel();
    health.stalls.stop();
    webViews.stop();
    super.dispose();
  }

  // ── Session management ────────────────────────────────────────────────

  void startSession(String screenName) {
    if (screenName.isNotEmpty &&
        screenName != MonitorConstants.dashboardRoute &&
        screenName != MonitorConstants.unknownRoute) {
      final String baseName = screenName.contains('#')
          ? screenName.split('#')[0]
          : screenName;

      // Remove any existing screen that matches the base route or is a sub/parent route.
      // E.g. we want to replace the raw parent route /home with the resolved nested tab /home/home.
      _visitedScreens.removeWhere((s) {
        final String sBase = s.contains('#') ? s.split('#')[0] : s;
        if (sBase == baseName) return true;
        if (baseName.startsWith('$sBase/')) return true;
        if (sBase.startsWith('$baseName/')) return true;
        return false;
      });
      _visitedScreens.add(screenName);
    }
    _apiLog.startSession(screenName);
    if (isMonitoringActive) {
      _recordRamVisit(screenName);
      notifyListeners();
    }
  }

  /// Ghi RAM khi vào màn (đọc mới, chạy nền) để phát hiện RAM tăng dần qua
  /// các lần vào lại cùng màn (nghi rò rỉ).
  void _recordRamVisit(String screenName) {
    if (screenName.isEmpty ||
        screenName == MonitorConstants.dashboardRoute ||
        screenName == MonitorConstants.unknownRoute) {
      return;
    }
    final base = screenName.contains('#')
        ? screenName.split('#').first
        : screenName;
    _hardwareRepo
        .fetchSnapshot()
        .then((snap) {
          if (_disposed || snap == null || snap.ramUsed <= 0) return;
          final appRam = snap.ramUsed - _estimateSelfRamMb();
          if (appRam > 0) health.ramLeaks.recordVisit(base, appRam);
        })
        .catchError((Object _) {});
  }

  void renameActiveSession(String oldScreen, String newScreen) {
    if (oldScreen == newScreen) return;

    final oldBase = oldScreen.contains('#')
        ? oldScreen.split('#').first
        : oldScreen;
    final newBase = newScreen.contains('#')
        ? newScreen.split('#').first
        : newScreen;
    if (oldBase.isNotEmpty && newBase.startsWith('$oldBase/')) {
      _containerToTabRoute[oldBase] = newScreen;
    } else if (oldBase == newBase && _containerToTabRoute.isNotEmpty) {
      for (final entry in _containerToTabRoute.entries.toList()) {
        final mappedBase = entry.value.contains('#')
            ? entry.value.split('#').first
            : entry.value;
        if (mappedBase == newBase) {
          _containerToTabRoute[entry.key] = newScreen;
        }
      }
    }

    final idx = _visitedScreens.indexOf(oldScreen);
    if (idx >= 0) {
      _visitedScreens[idx] = newScreen;
    } else if (newScreen.isNotEmpty &&
        newScreen != MonitorConstants.dashboardRoute &&
        newScreen != MonitorConstants.unknownRoute) {
      _visitedScreens.removeWhere((s) {
        final sBase = s.contains('#') ? s.split('#').first : s;
        return sBase == oldBase || sBase == newBase;
      });
      _visitedScreens.add(newScreen);
    }

    // Deduplicate the list to ensure all items are unique
    final seen = <String>{};
    _visitedScreens.removeWhere((s) => !seen.add(s));

    _apiLog.renameSession(oldScreen, newScreen);
    _routeLog.renameSession(oldScreen, newScreen);
    _errorLog.renameSession(oldScreen, newScreen);
    _fps.renameSession(oldScreen, newScreen);
    _hardware.renameSession(oldScreen, newScreen);
    if (isMonitoringActive) notifyListeners();
  }

  void setActivePopup(String popupName) => _apiLog.activePopup = popupName;

  void clearActivePopup(String popupName) {
    if (_apiLog.activePopup == popupName) _apiLog.activePopup = null;
  }

  /// Notifies the API tracker that the user touched the screen, so subsequent
  /// APIs on the current visit are classified under INTERACTION (`ACTION`).
  void onUserPointerDown() {
    final contentRoute = MonitorNavigatorObserver.currentContentRoute;
    final target = contentRoute.isNotEmpty
        ? contentRoute
        : MonitorNavigatorObserver.currentRoute;
    _apiLog.onUserPointerDown(target);
  }

  /// Classifies an outgoing API request at `onRequest` time so chained `LOAD`
  /// requests vs `INTERACTION` requests are tracked accurately.
  ({String phase, int cycle, String screen}) onApiRequestStart(
    String rawScreen,
  ) {
    final resolved = _resolveScreenAndPopup(rawScreen);
    return _apiLog.onRequestStart(
      resolved.screen,
      isPopupActive: resolved.isPopupActive,
    );
  }

  ({String screen, String popupSuffix, bool isPopupActive})
  _resolveScreenAndPopup(String rawScreen) {
    String screen = rawScreen;
    String popupSuffix = '';

    final currentRoute = MonitorNavigatorObserver.currentRoute;
    final currentContent = MonitorNavigatorObserver.currentContentRoute;

    final String screenBase = screen.contains('#')
        ? screen.split('#')[0]
        : screen;
    final String contentBase = currentContent.contains('#')
        ? currentContent.split('#')[0]
        : currentContent;

    if (contentBase == screenBase && currentContent.isNotEmpty) {
      screen = currentContent;
    } else if (_containerToTabRoute.containsKey(screenBase)) {
      screen = _containerToTabRoute[screenBase]!;
    }

    final isPopupActive =
        _apiLog.isPopupRoute(screen) ||
        (currentRoute != currentContent &&
            currentRoute != MonitorConstants.unknownRoute &&
            currentRoute != MonitorConstants.dashboardRoute);

    if (isPopupActive) {
      screen = currentContent;
      final activePopupName = _apiLog.isPopupRoute(rawScreen)
          ? rawScreen
          : currentRoute;
      final cleanPopup = activePopupName.contains('#')
          ? activePopupName.split('#')[1]
          : activePopupName;
      popupSuffix = ' -> $cleanPopup';
    }

    return (
      screen: screen,
      popupSuffix: popupSuffix,
      isPopupActive: isPopupActive,
    );
  }

  // ── Log management ────────────────────────────────────────────────────

  void addLog(
    ApiLogItem item, {
    String? preassignedPhase,
    int? preassignedCycle,
  }) {
    final resolved = _resolveScreenAndPopup(item.screen);

    if (!item.isSuccess || item.isSlow) {
      _alertsDismissed = false;
    }

    // Chỉ API nghiệp vụ mới tính "gọi trùng" (thống kê, tệp tĩnh của
    // WebView tự gửi lặp lại, không phải lỗi của app).
    if (isMonitoringActive && item.isApi) {
      final path = Uri.tryParse(item.url)?.path ?? item.url;
      final segs = path.split('/').where((e) => e.isNotEmpty).toList();
      final isDup = health.duplicates.record(
        method: item.method,
        url: item.url,
        body: item.requestBody,
        start: item.timestamp,
        screen: resolved.screen,
        endpoint: segs.length > 2
            ? segs.sublist(segs.length - 2).join('/')
            : path,
      );
      if (isDup) _alertsDismissed = false;
    }

    _apiLog.addLog(
      item,
      resolved.screen,
      resolved.popupSuffix,
      preassignedPhase: preassignedPhase,
      preassignedCycle: preassignedCycle,
    );

    if (isMonitoringActive) notifyListeners();
  }

  void updateDashboardView(String screen) {
    _apiLog.updateView(screen);
    notifyListeners();
  }

  void clearScreenData(String screenName) {
    _apiLog.clearScreen(screenName);
    notifyListeners();
  }

  void clearAll() {
    skipTimingFrames = 3;
    customRouteNames.clear();
    MonitorNavigatorObserver.clearResolvedTitles();
    WebPages.clear();
    _containerToTabRoute.clear();
    _apiLog.clearAll();
    _fps.clearAll();
    _hardware.clearAll();
    _errorLog.clearAll();
    _routeLog.clearAll();
    health.clear();
    selfActivity.clear();
    _visitedScreens.clear();
    _alertsDismissed = false;
    notifyListeners();
  }

  void removeVisitedScreen(String screenName) {
    _visitedScreens.remove(screenName);
  }

  void clearErrors() {
    _errorLog.clearAll();
    notifyListeners();
  }

  void clearFlow() {
    _apiLog.clearAll();
    _routeLog.clearAll();
    notifyListeners();
  }

  void clearOverlayHistory() => _fps.clearOverlayHistory();

  // ── FPS ───────────────────────────────────────────────────────────────

  void addOverlaySamples(double fps, double gpuMs, double buildMs) {
    _fps.addOverlaySamples(fps, gpuMs, buildMs);
  }

  void recordFrameTiming({
    required int longestUs,
    required int targetBudgetUs,
    String? screen,
  }) {
    _fps.recordTiming(
      longestUs: longestUs,
      targetBudgetUs: targetBudgetUs,
      screen: screen,
    );
  }

  void addFpsSample(String screenName, double fps) {
    if (screenName.isEmpty || screenName == MonitorConstants.unknownRoute) {
      return;
    }
    if (screenName != MonitorConstants.dashboardRoute) {
      MonitorNavigatorObserver.currentContentRoute = screenName;
    }
    _fps.addSample(screenName, fps);
  }

  void notifyFpsUpdate(
    double fps,
    double buildMs,
    double gpuMs, {
    bool isIdle = false,
  }) {
    // Chỉ báo vẽ lại khi số HIỂN THỊ đổi (FPS làm tròn; Build/GPU lệch
    // ≥ 0.5ms) — HUD không phải dựng lại vô ích mỗi 300ms.
    if (_fps.currentFps.round() == fps.round() &&
        (_fps.currentBuildMs - buildMs).abs() < 0.5 &&
        (_fps.currentGpuMs - gpuMs).abs() < 0.5 &&
        _fps.isIdle == isIdle) {
      return;
    }
    _fps.update(fps, buildMs, gpuMs, isIdle: isIdle);
    notifyListeners();
  }

  // ── Hardware ──────────────────────────────────────────────────────────

  bool _deviceModelOnline = false;

  /// Lần đầu (lúc khởi động): chỉ tra bảng có sẵn, KHÔNG gọi mạng. Khi HUD /
  /// dashboard được bật thì tra online một lần để có tên chính xác.
  Future<void> _loadDeviceModel({bool allowNetwork = false}) async {
    if (allowNetwork) {
      if (_deviceModelOnline || !Platform.isIOS) return;
      _deviceModelOnline = true;
    }
    final model = await _hardwareRepo.fetchDeviceModel(
      allowNetwork: allowNetwork,
    );
    if (model != _hardware.deviceModel) {
      _hardware.deviceModel = model;
      notifyListeners();
    }
  }

  void updateHardwareMonitoring({bool? visible}) {
    if (visible != null) {
      _isOverlayVisible = visible;
    }
    _applyRetentionPolicy();
    final shouldMonitor = _isDashboardOpen || _isOverlayVisible;
    if (shouldMonitor && !_deviceModelOnline) {
      _loadDeviceModel(allowNetwork: true);
    }
    if (shouldMonitor) {
      _startHardwareMonitoring();
      health.stalls.start();
      webViews.start();
    } else {
      _stopHardwareMonitoring();
      health.stalls.stop();
      webViews.stop();
    }
  }

  void _startHardwareMonitoring() {
    _hardwareTimer?.cancel();
    _fetchHardware();
    final interval = _isDashboardOpen
        ? const Duration(seconds: 3)
        : const Duration(seconds: 15);
    _hardwareTimer = Timer.periodic(interval, (_) => _fetchHardware());
  }

  void _stopHardwareMonitoring() {
    _hardwareTimer?.cancel();
    _hardwareTimer = null;
  }

  void updatePingMonitoring({bool? visible}) {
    if (visible != null) {
      _isOverlayVisible = visible;
    }
    final shouldPing = _isDashboardOpen || _isOverlayVisible;
    if (shouldPing) {
      _startPingMonitoring();
    } else {
      _stopPingMonitoring();
    }
  }

  void _startPingMonitoring() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _pingStartTimer?.cancel();
    _pingStartTimer = Timer(const Duration(seconds: 3), () {
      _pingStartTimer = null;
      if (_disposed) return;
      final shouldPing = _isDashboardOpen || _isOverlayVisible;
      if (!shouldPing) return;
      _fetchPing();
      final interval = _isDashboardOpen
          ? const Duration(seconds: 15)
          : const Duration(seconds: 30);
      _pingTimer = Timer.periodic(interval, (_) => _fetchPing());
    });
  }

  void _stopPingMonitoring() {
    _pingStartTimer?.cancel();
    _pingStartTimer = null;
    _pingTimer?.cancel();
    _pingTimer = null;
    _currentPingMs = null;
    notifyListeners();
  }

  Future<void> _fetchPing() async {
    try {
      final ms = await _hardwareRepo.measurePing();
      if (_disposed) return;
      _currentPingMs = ms;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _fetchHardware() async {
    try {
      final snapshot = await _hardwareRepo.fetchSnapshot();
      if (_disposed || snapshot == null) return;
      _hardware.update(
        snapshot,
        MonitorNavigatorObserver.currentRoute,
        selfRamMb: _estimateSelfRamMb(),
      );
      _recordThermal(snapshot);
      notifyListeners();
    } catch (_) {}
  }
}
