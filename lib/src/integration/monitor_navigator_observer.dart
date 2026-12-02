import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../core/constants/monitor_constants.dart';
import 'frame_phase_probe.dart';
import '../presentation/controllers/monitor_controller.dart';

part 'observer/tap_label_probe.dart';
part 'observer/element_tree_scanner.dart';

/// A navigator observer that tracks screen transitions and routes to DevMonitor.
class MonitorNavigatorObserver extends NavigatorObserver {
  static MonitorNavigatorObserver? _instance;

  static bool isMonitorRoute(Route<dynamic>? route) {
    if (route == null) return false;

    final typeName = route.runtimeType.toString().toLowerCase();
    final name = route.settings.name;
    final nameLower = name?.toLowerCase() ?? '';

    final shouldIgnore =
        typeName.contains('flush') ||
        typeName.contains('flash') ||
        typeName.contains('notification') ||
        typeName.contains('message') ||
        typeName.contains('snackbar') ||
        typeName.contains('toast') ||
        typeName.contains('tooltip') ||
        nameLower.contains('monitor') ||
        nameLower.contains('flush') ||
        nameLower.contains('flash') ||
        nameLower.contains('notification') ||
        nameLower.contains('message') ||
        nameLower.contains('snackbar') ||
        nameLower.contains('toast') ||
        nameLower.contains('tooltip');

    return shouldIgnore;
  }

  /// Creates a new [MonitorNavigatorObserver] instance.
  MonitorNavigatorObserver() {
    _instance = this;
  }

  /// The NavigatorState of the host app — available after the first route push.
  static NavigatorState? get navigatorState => _instance?.navigator;

  /// The history stack of visited page route names.
  static final List<String> pageStack = [];

  /// Optional custom title mapper based on route name and route settings.
  static String? Function(String route, RouteSettings settings)?
  routeTitleMapper;

  /// Optional callback to translate localization keys (e.g. key -> key.tr).
  static String Function(String key)? stringTranslator;

  /// Tracks generated names for PopupRoutes that have no settings.name.
  final Map<Route<dynamic>, String> _popupNameCache = {};

  /// Generates a fallback route name from a popup route's runtime type.
  static String _popupFallbackName(Route<dynamic> route) {
    final typeName = route.runtimeType.toString();
    if (typeName.toLowerCase().contains('bottomsheet')) return 'bottomSheet';
    if (typeName.toLowerCase().contains('dialog')) return 'dialog';
    return typeName;
  }

  static String _getRouteType(Route<dynamic> route) {
    if (route is PageRoute) return 'page';
    final typeName = route.runtimeType.toString().toLowerCase();
    if (typeName.contains('bottomsheet')) return 'bottomSheet';
    if (typeName.contains('dialog')) return 'dialog';
    return 'popup';
  }

  /// Runs [callback] immediately if the scheduler is idle with no scheduled frame,
  /// or at the end of the current frame if a frame is active/scheduled.
  static void _runAfterFrameOrNow(VoidCallback callback) {
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.idle &&
        !scheduler.hasScheduledFrame) {
      callback();
    } else {
      scheduler.addPostFrameCallback((_) => callback());
    }
  }

  static final RegExp _rawKeyPattern = RegExp(
    r'^[a-zA-Z0-9]+([_.:][a-zA-Z0-9]+)+$',
  );

  /// Detects if [text] looks like an untranslated localization key
  /// (e.g. `bills_billTitle`, `home_labelEasyInvoice`, `auth.login.title`).
  static bool _looksLikeRawLocalizationKey(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || trimmed.contains(' ')) return false;
    return _rawKeyPattern.hasMatch(trimmed);
  }

  static String _translateIfNeeded(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return trimmed;
    if (stringTranslator != null) {
      try {
        final translated = stringTranslator!(trimmed).trim();
        if (translated.isNotEmpty) return translated;
      } catch (_) {}
    }
    return trimmed;
  }

  /// The most recently pushed page route name (excludes popups and dashboard).
  static String _currentContentRoute = MonitorConstants.unknownRoute;
  static String _cachedCurrentContentRoute = MonitorConstants.unknownRoute;

  /// The topmost active route (including popups).
  static String _currentRoute = MonitorConstants.unknownRoute;
  static String _cachedCurrentRoute = MonitorConstants.unknownRoute;
  static String _actualTopRoute = MonitorConstants.unknownRoute;

  static String get actualTopRoute => _actualTopRoute;

  static String _lastResolvedRoute = MonitorConstants.unknownRoute;
  static String? _lastResolvedTabName;
  static String? _lastTabTitle;
  static bool _tabResolutionScheduled = false;
  static DateTime _lastResolveTime = DateTime.fromMillisecondsSinceEpoch(0);
  static int? _lastKnownTabIndex;
  static bool _searchedBottomBarForCurrentRoute = false;

  static Element? _cachedBottomBarElement;
  static Element? _cachedPageViewElement;

  /// Cache of authoritative titles extracted from a screen's own AppBar/Header
  /// (keyed by clean base route, e.g. `/~ACCOUNT/PAGEBUILDER/order_view` -> `'Lịch sử đơn hàng'`).
  /// Ensures a screen's confirmed AppBar title is never overwritten by a shorter
  /// BottomNavigationBar item label (`'Đơn hàng'`) or stolen across tabs.
  static final Map<String, String> _confirmedAppBarTitles = {};

  /// Kiểu widget -> có thể là thanh tab/điều hướng hay không (nhớ theo kiểu).
  static final Map<Type, bool> _tabBarTypeCache = <Type, bool>{};

  /// Lọc nhanh TRƯỚC khi thử đọc động `currentIndex`/`selectedIndex`/...: đọc
  /// thuộc tính không tồn tại ném `NoSuchMethodError` — trước đây mỗi widget
  /// trong cây ném tới 4 ngoại lệ mỗi lần chuyển màn (đo trên máy POS yếu: cả
  /// cây ~4s, UI đứng). Chỉ widget điều hướng chuẩn hoặc có tên kiểu gợi ý thanh
  /// tab mới đáng thử; kết quả nhớ theo `runtimeType` nên mỗi kiểu xét 1 lần.
  static bool _mayBeTabBar(Widget widget) {
    if (widget is BottomNavigationBar ||
        widget is NavigationBar ||
        widget is NavigationRail ||
        widget is TabBar ||
        widget is CupertinoTabBar) {
      return true;
    }
    return _tabBarTypeCache.putIfAbsent(widget.runtimeType, () {
      final name = widget.runtimeType.toString().toLowerCase();
      return name.contains('tab') ||
          name.contains('nav') ||
          name.contains('bottombar') ||
          name.contains('menubar');
    });
  }

  static int? _extractTabIndex(dynamic w) {
    try {
      final dynamic idx = w.currentIndex;
      if (idx is int) return idx;
    } catch (_) {}
    try {
      final dynamic idx = w.selectedIndex;
      if (idx is int) return idx;
    } catch (_) {}
    try {
      final dynamic idx = w.activeIndex;
      if (idx is int) return idx;
    } catch (_) {}
    try {
      final dynamic ctrl = w.controller;
      final dynamic idx = ctrl?.index;
      if (idx is int) return idx;
    } catch (_) {}
    return null;
  }

  static Iterable<dynamic>? _extractTabItems(dynamic w) {
    try {
      final dynamic items = w.items;
      if (items is Iterable) return items;
    } catch (_) {}
    try {
      final dynamic itemsData = w.itemsData;
      if (itemsData is Iterable) return itemsData;
    } catch (_) {}
    try {
      final dynamic destinations = w.destinations;
      if (destinations is Iterable) return destinations;
    } catch (_) {}
    try {
      final dynamic tabs = w.tabs;
      if (tabs is Iterable) return tabs;
    } catch (_) {}
    return null;
  }

  static int? _extractPageViewIndex() {
    if (_cachedPageViewElement != null && _cachedPageViewElement!.mounted) {
      try {
        final w = _cachedPageViewElement!.widget;
        if (w is PageView && w.controller != null && w.controller!.hasClients) {
          final page = w.controller!.page;
          if (page != null) return page.round();
        }
      } catch (_) {}
    }
    return null;
  }

  static void _syncResolveTabFast() {
    final nav = navigatorState;
    if (nav == null) return;
    if (_cachedBottomBarElement != null && _cachedBottomBarElement!.mounted) {
      try {
        final dynamic w = _cachedBottomBarElement!.widget;
        int? index = _extractTabIndex(w);
        final int? pageIdx = _extractPageViewIndex();
        // PageController.page updates synchronously on jumpToPage(), whereas
        // the bottom bar Widget's currentIndex only updates on the next frame rebuild.
        // Always prefer pageIdx when available so multiple calls within the same
        // pre-build frame never flip-flop back to the old tab index.
        if (pageIdx != null) {
          index = pageIdx;
        }
        if (index != null) {
          final bool tabIndexChanged =
              _lastKnownTabIndex != null && index != _lastKnownTabIndex;
          _lastKnownTabIndex = index;
          if (tabIndexChanged) {
            _lastResolveTime = DateTime.fromMillisecondsSinceEpoch(0);
          }
          final resolvedContent = _ElementTreeScanner._resolveNestedTabRoute(
            _currentContentRoute,
            overrideIndex: index,
          );
          final resolvedCurrent = _ElementTreeScanner._resolveNestedTabRoute(
            _currentRoute,
            overrideIndex: index,
          );
          if (resolvedContent != MonitorConstants.unknownRoute) {
            _cachedCurrentContentRoute = resolvedContent;
          }
          if (resolvedCurrent != MonitorConstants.unknownRoute) {
            _cachedCurrentRoute = resolvedCurrent;
          }
          final resolved = _cachedCurrentContentRoute;
          if (resolved != MonitorConstants.unknownRoute &&
              resolved != _lastResolvedRoute) {
            _applyResolvedTabTransition(_lastResolvedRoute, resolved);
          }
          if (tabIndexChanged) {
            _scheduleTabRouteResolution();
          }
        }
      } catch (_) {}
    } else if (!_searchedBottomBarForCurrentRoute &&
        MonitorController.instance.isMonitoringActive) {
      _scheduleTabRouteResolution();
    }
  }

  static void _applyResolvedTabTransition(String oldRoute, String resolved) {
    _lastResolvedRoute = resolved;
    final ctrl = MonitorController.instance;
    final String oldBase = oldRoute.contains('#')
        ? oldRoute.split('#').first
        : oldRoute;
    final String resolvedBase = resolved.contains('#')
        ? resolved.split('#').first
        : resolved;

    // If resolving from parent container route (e.g. '/page_builder') to its
    // initial tab ('/page_builder/home'), upgrade/rename the existing session
    // instead of leaving an orphaned parent session.
    final bool isInitialContainerTab =
        oldBase.isNotEmpty &&
        oldBase != MonitorConstants.unknownRoute &&
        resolvedBase.startsWith('$oldBase/');

    if (isInitialContainerTab || oldBase == resolvedBase) {
      ctrl.renameActiveSession(oldRoute, resolved);
      _updatePageStackEntry(oldRoute, resolved);
      _currentContentRoute = resolved;
      if (_currentRoute == oldRoute ||
          (_currentRoute.contains('#')
                  ? _currentRoute.split('#').first
                  : _currentRoute) ==
              oldBase) {
        _currentRoute = resolved;
      }
    } else {
      _currentContentRoute = resolved;
      _currentRoute = resolved;
      ctrl.startSession(resolved);
      if (oldRoute != MonitorConstants.unknownRoute &&
          oldBase != resolvedBase) {
        ctrl.logRouteReplace(oldRoute, resolved);
        _updatePageStackEntry(oldRoute, resolved);
      }
    }

    final confirmedAppBarTitle = _confirmedAppBarTitles[resolvedBase];
    if (confirmedAppBarTitle != null && confirmedAppBarTitle.isNotEmpty) {
      _renameActiveRouteSession(
        resolved,
        confirmedAppBarTitle,
        isFromAppBar: true,
      );
    } else if (_lastResolvedTabName != null && _lastTabTitle != null) {
      _renameActiveRouteSession(resolved, _lastTabTitle!, isFromAppBar: false);
    } else {
      final knownTitle = MonitorController.customRouteNames[resolvedBase];
      if (knownTitle != null && knownTitle.isNotEmpty) {
        _renameActiveRouteSession(resolved, knownTitle, isFromAppBar: false);
      }
    }

    // When switching to a new tab, schedule multi-frame AppBar title discovery
    // so that if the tab's inner AppBar (e.g. OrderPageAppBar -> "Lịch sử đơn hàng")
    // mounts asynchronously 1-2 frames after the BottomNavigationBar tap, it
    // upgrades the provisional tab label ("Đơn hàng").
    if (oldBase != resolvedBase && ctrl.isMonitoringActive) {
      _instance?._tryFindTitle(resolvedBase, attempt: 0, withRetry: true);
    }
  }

  static void _updatePageStackEntry(String oldRoute, String newRoute) {
    final String oldBase = oldRoute.contains('#')
        ? oldRoute.split('#').first
        : oldRoute;
    for (int i = pageStack.length - 1; i >= 0; i--) {
      final entry = pageStack[i];
      final entryBase = entry.contains('#') ? entry.split('#').first : entry;
      if (entry == oldRoute ||
          entryBase == oldBase ||
          newRoute.startsWith('$entryBase/')) {
        pageStack[i] = newRoute;
        return;
      }
    }
  }

  static String get currentContentRoute {
    _syncResolveTabFast();
    return _cachedCurrentContentRoute;
  }

  static set currentContentRoute(String value) {
    _currentContentRoute = value;
    _cachedCurrentContentRoute = _resolveTabRouteFor(value);
  }

  /// Manually sets the current active screen/route. Useful for PageView / Tab navigation.
  static void setCurrentScreen(String screenName) {
    if (screenName.isEmpty) return;
    _currentContentRoute = screenName;
    _cachedCurrentContentRoute = screenName;
    _currentRoute = screenName;
    _cachedCurrentRoute = screenName;
    _lastResolvedRoute = screenName;
    _lastResolveTime = DateTime.fromMillisecondsSinceEpoch(0);
    MonitorController.instance.startSession(screenName);
  }

  /// `false` từ lúc một màn mới được mở tới khi màn đó vẽ xong khung hình
  /// đầu VÀ xong các việc bất đồng bộ nảy ra ngay từ lúc dựng màn. API mà
  /// stack không cho biết giai đoạn, bắt đầu trong khoảng này → **Init**,
  /// sau đó → **Ready**.
  static bool get routeFirstFrameShown => _routeFirstFrameShown;
  static bool _routeFirstFrameShown = true;
  static int _routeBuildToken = 0;

  /// Số lượt event loop (timer 0 ms) sau khung hình đầu vẫn tính là Init.
  ///
  /// Việc bất đồng bộ nảy ra lúc dựng màn — event Bloc thêm trong `create`,
  /// stream, `Future.microtask`… — chạy ngay sau khung hình đầu, rồi lời gọi
  /// Dio đi qua mỗi interceptor đứng trước monitor thêm một lượt timer 0 ms.
  /// Timer 0 ms chạy đúng thứ tự tạo, nên chuỗi đánh dấu tạo cuối khung hình
  /// đầu luôn đi SAU các lượt đó (đủ cho tới ~8 interceptor đứng trước).
  /// API chờ I/O thật (đọc storage, mạng…) trả về muộn hơn → Ready.
  static const int initWindowHops = 10;

  static void _markRouteBuilding() {
    FramePhaseProbe.ensureStarted();
    _routeFirstFrameShown = false;
    final token = ++_routeBuildToken;
    void hop(int left) {
      if (token != _routeBuildToken) return;
      if (left == 0) {
        _routeFirstFrameShown = true;
        return;
      }
      Timer.run(() => hop(left - 1));
    }

    // Callback sau khung hình đăng ký NGAY khi mở màn → chạy ở cuối khung
    // hình đầu dựng màn mới.
    SchedulerBinding.instance.addPostFrameCallback((_) => hop(initWindowHops));
  }

  static String get currentRoute {
    _syncResolveTabFast();
    return _cachedCurrentRoute;
  }

  static set currentRoute(String value) {
    _currentRoute = value;
    _cachedCurrentRoute = _resolveTabRouteFor(value);
  }

  /// Synchronously resolves the active tab route and title. Call only from user interaction handlers.
  static void resolveTabRouteContent() {
    final nav = navigatorState;
    if (nav == null) return;
    try {
      final resolved = _ElementTreeScanner._resolveNestedTabRoute(
        _currentContentRoute,
      );
      if (resolved != MonitorConstants.unknownRoute) {
        final oldRoute = _lastResolvedRoute;
        if (resolved != oldRoute) {
          _applyResolvedTabTransition(oldRoute, resolved);
        }
        final activeTitle = _ElementTreeScanner._findActiveAppBarTitle();
        final displayTitle = activeTitle ?? _lastTabTitle;
        if (displayTitle != null && displayTitle.isNotEmpty) {
          _renameActiveRouteSession(_lastResolvedRoute, displayTitle);
        }
      }
    } catch (_) {}
  }

  static Timer? _tapResolveDebounce;

  /// Gọi sau MỖI lần chạm lên app. Dò tab/tiêu đề phải duyệt cây Element
  /// (tốn vài ms trên màn lớn như bán hàng) nên KHÔNG chạy theo từng chạm:
  /// chờ người dùng ngừng chạm 350ms rồi mới dò một lần — bấm liên tục (thêm
  /// món vào giỏ…) không còn bị khựng vì dev_monitor.
  static void scheduleTabRouteResolutionForce() {
    if (!MonitorController.instance.isMonitoringActive) return;
    _tapResolveDebounce?.cancel();
    _tapResolveDebounce = Timer(const Duration(milliseconds: 350), () {
      _tapResolveDebounce = null;
      if (!MonitorController.instance.isMonitoringActive) return;
      _lastResolveTime = DateTime.fromMillisecondsSinceEpoch(0);
      _scheduleTabRouteResolution();
    });
  }

  static void _scheduleTabRouteResolution() {
    if (_tabResolutionScheduled) return;
    if (!MonitorController.instance.isMonitoringActive) return;
    final nav = navigatorState;
    if (nav == null) return;

    final now = DateTime.now();
    if (now.difference(_lastResolveTime).inMilliseconds < 250) return;

    _tabResolutionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tabResolutionScheduled = false;
      _lastResolveTime = DateTime.now();
      _performTabAndTitleResolution(scheduleFollowUp: true);
    });
  }

  static void _performTabAndTitleResolution({required bool scheduleFollowUp}) {
    final nav = navigatorState;
    if (nav == null) return;

    final resolvedContent = _ElementTreeScanner._resolveNestedTabRoute(
      _currentContentRoute,
    );
    final resolvedCurrent = _ElementTreeScanner._resolveNestedTabRoute(
      _currentRoute,
    );

    if (resolvedContent != MonitorConstants.unknownRoute) {
      _cachedCurrentContentRoute = resolvedContent;
    } else {
      _cachedCurrentContentRoute = _resolveTabRouteFor(_currentContentRoute);
    }

    if (resolvedCurrent != MonitorConstants.unknownRoute) {
      _cachedCurrentRoute = resolvedCurrent;
    } else {
      _cachedCurrentRoute = _resolveTabRouteFor(_currentRoute);
    }

    final resolved = _cachedCurrentContentRoute;
    if (resolved != MonitorConstants.unknownRoute) {
      final oldRoute = _lastResolvedRoute;
      final String oldBase = oldRoute.contains('#')
          ? oldRoute.split('#').first
          : oldRoute;
      final String resolvedBase = resolved.contains('#')
          ? resolved.split('#').first
          : resolved;
      final isNewRoute = resolvedBase != oldBase;

      if (isNewRoute) {
        _applyResolvedTabTransition(oldRoute, resolved);
        if (scheduleFollowUp) {
          Future.delayed(const Duration(milliseconds: 120), () {
            _runAfterFrameOrNow(() {
              _performTabAndTitleResolution(scheduleFollowUp: false);
            });
          });
        }
      }

      final activeTitle = _ElementTreeScanner._findActiveAppBarTitle();
      if (activeTitle != null &&
          activeTitle.isNotEmpty &&
          !_looksLikeRawLocalizationKey(activeTitle)) {
        _renameActiveRouteSession(
          _lastResolvedRoute,
          activeTitle,
          isFromAppBar: true,
        );
      } else if (_lastResolvedTabName != null &&
          _lastTabTitle != null &&
          _lastTabTitle!.isNotEmpty) {
        _renameActiveRouteSession(
          _lastResolvedRoute,
          _lastTabTitle!,
          isFromAppBar: false,
        );
      }
    }
  }

  static String _resolveTabRouteFor(String route) {
    if (route == MonitorConstants.dashboardRoute) return route;

    if (_lastResolvedRoute != MonitorConstants.unknownRoute &&
        _lastResolvedTabName != null) {
      final String lastBase = _lastResolvedRoute.contains('#')
          ? _lastResolvedRoute.split('#').first
          : _lastResolvedRoute;
      final suffix = '/$_lastResolvedTabName';
      if (lastBase.endsWith(suffix)) {
        final cleanBase = lastBase.substring(
          0,
          lastBase.length - suffix.length,
        );
        final String routeBase = route.contains('#')
            ? route.split('#').first
            : route;
        if (routeBase == cleanBase) {
          return _lastResolvedRoute;
        }
      }
    }
    return route;
  }

  static String? _extractTitleFromSettings(RouteSettings settings) {
    final name = settings.name;
    if (name != null && name.isNotEmpty && routeTitleMapper != null) {
      try {
        final title = routeTitleMapper!(name, settings);
        if (title != null && title.isNotEmpty) {
          return _translateIfNeeded(title);
        }
      } catch (_) {}
    }

    final args = settings.arguments;
    if (args == null) return null;
    if (args is String && args.isNotEmpty) {
      final translated = _translateIfNeeded(args);
      if (!_looksLikeRawLocalizationKey(translated)) return translated;
    }
    if (args is Map) {
      final title =
          args['title'] ?? args['headerTitle'] ?? args['name'] ?? args['label'];
      if (title is String && title.isNotEmpty) {
        final translated = _translateIfNeeded(title);
        if (!_looksLikeRawLocalizationKey(translated)) return translated;
      }
    }
    try {
      final dynamic dArgs = args;
      final t = dArgs.title ?? dArgs.headerTitle ?? dArgs.name;
      if (t is String && t.isNotEmpty) {
        final translated = _translateIfNeeded(t);
        if (!_looksLikeRawLocalizationKey(translated)) return translated;
      }
    } catch (_) {}
    return null;
  }

  static void _renameActiveRouteSession(
    String oldRoute,
    String displayTitle, {
    bool isFromAppBar = false,
  }) {
    if (displayTitle.isEmpty) return;
    final cleanTitle = _translateIfNeeded(
      displayTitle,
    ).replaceAll('#', ' ').trim();
    if (cleanTitle.isEmpty) return;

    final String baseRoute = oldRoute.contains('#')
        ? oldRoute.split('#').first
        : oldRoute;
    final String currentTitle = oldRoute.contains('#')
        ? oldRoute.split('#').last
        : '';

    // Do not overwrite an already-translated human title with a raw key
    if (currentTitle.isNotEmpty &&
        !_looksLikeRawLocalizationKey(currentTitle) &&
        _looksLikeRawLocalizationKey(cleanTitle)) {
      return;
    }

    if (isFromAppBar && !_looksLikeRawLocalizationKey(cleanTitle)) {
      _confirmedAppBarTitles[baseRoute] = cleanTitle;
    } else if (!isFromAppBar && _confirmedAppBarTitles.containsKey(baseRoute)) {
      // Never allow a shortened BottomNavigationBar label (e.g. "Đơn hàng")
      // to overwrite an already-confirmed AppBar title (e.g. "Lịch sử đơn hàng").
      final confirmed = _confirmedAppBarTitles[baseRoute]!;
      if (currentTitle == confirmed) return;
      return _renameActiveRouteSession(oldRoute, confirmed, isFromAppBar: true);
    }

    if (currentTitle == cleanTitle) return;

    final newRoute = '$baseRoute#$cleanTitle';

    MonitorController.instance.updateCustomRouteName(newRoute, cleanTitle);
    MonitorController.instance.renameActiveSession(oldRoute, newRoute);

    final String currentContentBase = _currentContentRoute.contains('#')
        ? _currentContentRoute.split('#').first
        : _currentContentRoute;
    if (_currentContentRoute == oldRoute || currentContentBase == baseRoute) {
      _currentContentRoute = newRoute;
    }

    final String currentRouteBase = _currentRoute.contains('#')
        ? _currentRoute.split('#').first
        : _currentRoute;
    if (_currentRoute == oldRoute || currentRouteBase == baseRoute) {
      _currentRoute = newRoute;
    }

    final String cachedContentBase = _cachedCurrentContentRoute.contains('#')
        ? _cachedCurrentContentRoute.split('#').first
        : _cachedCurrentContentRoute;
    if (_cachedCurrentContentRoute == oldRoute ||
        cachedContentBase == baseRoute) {
      _cachedCurrentContentRoute = newRoute;
    }

    final String cachedRouteBase = _cachedCurrentRoute.contains('#')
        ? _cachedCurrentRoute.split('#').first
        : _cachedCurrentRoute;
    if (_cachedCurrentRoute == oldRoute || cachedRouteBase == baseRoute) {
      _cachedCurrentRoute = newRoute;
    }

    final String lastResolvedBase = _lastResolvedRoute.contains('#')
        ? _lastResolvedRoute.split('#').first
        : _lastResolvedRoute;
    if (_lastResolvedRoute == oldRoute || lastResolvedBase == baseRoute) {
      _lastResolvedRoute = newRoute;
    }

    _updatePageStackEntry(oldRoute, newRoute);
  }

  static void _resetTabCache() {
    _lastResolveTime = DateTime.fromMillisecondsSinceEpoch(0);
    _cachedBottomBarElement = null;
    _cachedPageViewElement = null;
    _lastKnownTabIndex = null;
    _searchedBottomBarForCurrentRoute = false;
  }

  /// Gọi khi người dùng chạm (chỉ khi DevMonitor đang hoạt động).
  static void recordTap(PointerEvent event) => _TapLabelProbe.record(event);

  /// Clears cached AppBar titles and tab resolution state (called on Reset All).
  static void clearResolvedTitles() {
    _confirmedAppBarTitles.clear();
    _resetTabCache();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _resetTabCache();
    super.didPush(route, previousRoute);
    _actualTopRoute = route.settings.name ?? _popupFallbackName(route);
    if (isMonitorRoute(route)) return;
    _markRouteBuilding();

    // Handle PopupRoute (BottomSheet, Dialog) before the name guard
    if (route is PopupRoute) {
      final rawName = route.settings.name;
      final baseName = (rawName != null && rawName.isNotEmpty)
          ? rawName
          : _popupFallbackName(route);
      final argTitle = _extractTitleFromSettings(route.settings);
      final name = (argTitle != null && argTitle.isNotEmpty)
          ? '$baseName#$argTitle'
          : baseName;

      _popupNameCache[route] = name;
      MonitorController.instance.setActivePopup(name);
      MonitorController.instance.logRoutePush(
        name,
        previousRoute?.settings.name,
        routeType: _getRouteType(route),
      );
      if (MonitorController.instance.isMonitoringActive) {
        _tryFindPopupTitle(route, baseName, attempt: 0);
      }
      return;
    }

    final name = route.settings.name;
    if (name == null || name.isEmpty) return;
    if (name == MonitorConstants.dashboardRoute) return;

    final argTitle =
        _extractTitleFromSettings(route.settings) ??
        MonitorController.customRouteNames[name] ??
        (route is PageRoute ? _TapLabelProbe._recentTapLabel() : null);
    final initialRouteName = (argTitle != null && argTitle.isNotEmpty)
        ? '$name#$argTitle'
        : name;

    currentRoute = initialRouteName;

    if (route is PageRoute) {
      _currentContentRoute = initialRouteName;
      _cachedCurrentContentRoute = initialRouteName;
      _lastResolvedRoute = initialRouteName;
      _lastResolvedTabName = null;
      _lastTabTitle = null;
      pageStack.add(initialRouteName);
      final ctrl = MonitorController.instance;
      ctrl.startSession(initialRouteName);
      ctrl.logRoutePush(
        initialRouteName,
        previousRoute?.settings.name,
        routeType: 'page',
      );
      if (ctrl.isMonitoringActive) {
        _updateActiveRouteTitle(withRetry: true);
      }
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _resetTabCache();
    super.didPop(route, previousRoute);
    if (previousRoute != null) {
      _actualTopRoute =
          previousRoute.settings.name ?? _popupFallbackName(previousRoute);
    } else {
      _actualTopRoute = MonitorConstants.unknownRoute;
    }
    if (isMonitorRoute(route)) return;

    if (route is PopupRoute) {
      final name = _popupNameCache.remove(route) ?? _popupFallbackName(route);
      final prevName = previousRoute?.settings.name;
      MonitorController.instance
        ..clearActivePopup(name)
        ..logRoutePop(name, prevName, routeType: _getRouteType(route));
      MonitorController.instance.updateDashboardView(currentContentRoute);
      if (MonitorController.instance.isMonitoringActive) {
        _updateActiveRouteTitle();
      }
      return;
    }

    final name = route.settings.name;
    final prevName = previousRoute?.settings.name;

    if (prevName != null &&
        prevName.isNotEmpty &&
        prevName != MonitorConstants.dashboardRoute) {
      currentRoute = prevName;
    } else {
      final tempStack = List<String>.from(pageStack);
      if (name != null) {
        tempStack.removeWhere(
          (r) => r == name || r.startsWith('$name#') || r.startsWith('$name/'),
        );
      }
      currentRoute = tempStack.isNotEmpty
          ? tempStack.last
          : MonitorConstants.unknownRoute;
    }

    if (name == null ||
        name.isEmpty ||
        name == MonitorConstants.dashboardRoute) {
      return;
    }

    if (route is PageRoute) {
      final stackName = pageStack.lastWhere(
        (r) => r == name || r.startsWith('$name#') || r.startsWith('$name/'),
        orElse: () => name,
      );
      pageStack.remove(stackName);
      final prevContentName = pageStack.isNotEmpty
          ? pageStack.last
          : MonitorConstants.unknownRoute;
      _currentContentRoute = prevContentName;
      _cachedCurrentContentRoute = prevContentName;
      _currentRoute = prevContentName;
      _cachedCurrentRoute = prevContentName;
      _lastResolvedRoute = prevContentName;
      _lastResolvedTabName = null;
      _lastTabTitle = null;

      if (stackName.isNotEmpty && !pageStack.contains(stackName)) {
        MonitorController.instance.logRoutePop(
          stackName,
          prevName,
          routeType: 'page',
        );
      }
      if (prevContentName.isNotEmpty &&
          prevContentName != MonitorConstants.dashboardRoute &&
          prevContentName != MonitorConstants.unknownRoute) {
        MonitorController.instance.updateDashboardView(prevContentName);
      }
      if (MonitorController.instance.isMonitoringActive) {
        _updateActiveRouteTitle();
      }
    }
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _resetTabCache();
    super.didRemove(route, previousRoute);
    if (previousRoute != null) {
      _actualTopRoute =
          previousRoute.settings.name ?? _popupFallbackName(previousRoute);
    } else {
      _actualTopRoute = MonitorConstants.unknownRoute;
    }
    if (isMonitorRoute(route)) return;
    if (route is! PageRoute) return;
    final name = route.settings.name;
    if (name == null ||
        name.isEmpty ||
        name == MonitorConstants.dashboardRoute) {
      return;
    }

    final prevName = previousRoute?.settings.name;
    final stackName = pageStack.lastWhere(
      (r) => r == name || r.startsWith('$name#') || r.startsWith('$name/'),
      orElse: () => name,
    );
    pageStack.remove(stackName);
    if (stackName.isNotEmpty) {
      MonitorController.instance.logRoutePop(stackName, prevName);
    }
    if (prevName != null &&
        prevName.isNotEmpty &&
        prevName != MonitorConstants.dashboardRoute) {
      MonitorController.instance.updateDashboardView(prevName);
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _resetTabCache();
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (newRoute != null) {
      _actualTopRoute = newRoute.settings.name ?? _popupFallbackName(newRoute);
    }
    if (isMonitorRoute(newRoute)) return;
    _markRouteBuilding();
    final oldName = oldRoute is PageRoute ? oldRoute.settings.name : null;
    final newName = newRoute is PageRoute ? newRoute.settings.name : null;

    String? stackOldName;
    if (oldName != null) {
      stackOldName = pageStack.lastWhere(
        (r) =>
            r == oldName ||
            r.startsWith('$oldName#') ||
            r.startsWith('$oldName/'),
        orElse: () => oldName,
      );
      pageStack.remove(stackOldName);
    }

    final argTitle = newRoute != null
        ? (_extractTitleFromSettings(newRoute.settings) ??
              (newName != null
                  ? MonitorController.customRouteNames[newName]
                  : null))
        : null;
    final initialNewName =
        (newName != null && argTitle != null && argTitle.isNotEmpty)
        ? '$newName#$argTitle'
        : newName;

    if (initialNewName != null &&
        initialNewName.isNotEmpty &&
        initialNewName != MonitorConstants.dashboardRoute) {
      currentRoute = initialNewName;
      _currentContentRoute = initialNewName;
      _cachedCurrentContentRoute = initialNewName;
      _lastResolvedRoute = initialNewName;
      pageStack.add(initialNewName);
      MonitorController.instance.startSession(initialNewName);
      if (MonitorController.instance.isMonitoringActive) {
        _updateActiveRouteTitle(withRetry: true);
      }
    }

    if (stackOldName != null &&
        initialNewName != null &&
        initialNewName != MonitorConstants.dashboardRoute) {
      MonitorController.instance.logRouteReplace(stackOldName, initialNewName);
    }
  }

  /// Public static method to trigger a dynamic route title update.
  static void updateActiveRouteTitle() {
    _lastResolveTime = DateTime.fromMillisecondsSinceEpoch(0);
    _searchedBottomBarForCurrentRoute = false;
    _instance?._updateActiveRouteTitle(withRetry: true);
  }

  /// Delays between retries when title is not yet available (ms).
  static const _titleRetryDelays = [0, 60, 180, 450, 900];

  void _updateActiveRouteTitle({bool withRetry = false}) {
    if (!MonitorController.instance.isMonitoringActive) return;
    final capturedBase = _stripRouteTitle(_currentContentRoute);
    _tryFindTitle(capturedBase, attempt: 0, withRetry: withRetry);
  }

  static String _stripRouteTitle(String route) {
    return route.contains('#') ? route.split('#').first : route;
  }

  void _tryFindTitle(
    String capturedBase, {
    required int attempt,
    required bool withRetry,
  }) {
    _runAfterFrameOrNow(() {
      if (!MonitorController.instance.isMonitoringActive) return;
      final currentBase = _stripRouteTitle(_currentContentRoute);
      if (currentBase != capturedBase &&
          !currentBase.startsWith('$capturedBase/')) {
        return;
      }

      try {
        // First resolve any nested BottomNavigationBar / PageView tab
        _performTabAndTitleResolution(scheduleFollowUp: false);

        final appBarTitle = _ElementTreeScanner._findActiveAppBarTitle();
        if (appBarTitle != null &&
            appBarTitle.isNotEmpty &&
            !_looksLikeRawLocalizationKey(appBarTitle)) {
          _renameActiveRouteSession(
            _currentContentRoute,
            appBarTitle,
            isFromAppBar: true,
          );
          return;
        }

        // Apply provisional BottomNavBar tab label while waiting for AppBar
        if (_lastTabTitle != null &&
            _lastTabTitle!.isNotEmpty &&
            !_looksLikeRawLocalizationKey(_lastTabTitle!)) {
          _renameActiveRouteSession(
            _currentContentRoute,
            _lastTabTitle!,
            isFromAppBar: false,
          );
        }

        if (withRetry && attempt + 1 < _titleRetryDelays.length) {
          final nextDelay = _titleRetryDelays[attempt + 1];
          Future.delayed(Duration(milliseconds: nextDelay), () {
            _tryFindTitle(capturedBase, attempt: attempt + 1, withRetry: true);
          });
        }
      } catch (_) {}
    });
  }

  void _tryFindPopupTitle(
    PopupRoute<dynamic> popupRoute,
    String baseName, {
    required int attempt,
  }) {
    _runAfterFrameOrNow(() {
      if (!popupRoute.isActive) return;
      try {
        final title = _ElementTreeScanner._findScreenTitle(
          targetRoute: popupRoute,
        );
        if (title != null &&
            title.isNotEmpty &&
            !_looksLikeRawLocalizationKey(title)) {
          final oldName = _popupNameCache[popupRoute] ?? baseName;
          final cleanTitle = title.replaceAll('#', ' ').trim();
          final newName = '$baseName#$cleanTitle';
          if (oldName != newName) {
            _popupNameCache[popupRoute] = newName;
            MonitorController.instance.setActivePopup(newName);
            MonitorController.instance.renameActiveSession(oldName, newName);
          }
        } else if (attempt + 1 < _titleRetryDelays.length) {
          final nextDelay = _titleRetryDelays[attempt + 1];
          Future.delayed(Duration(milliseconds: nextDelay), () {
            _tryFindPopupTitle(popupRoute, baseName, attempt: attempt + 1);
          });
        }
      } catch (_) {}
    });
  }
}
