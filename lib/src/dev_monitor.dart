import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'core/constants/monitor_constants.dart';
import 'integration/monitor_interceptor.dart';
import 'presentation/controllers/monitor_controller.dart';
import 'integration/monitor_navigator_observer.dart';
import 'presentation/pages/dashboard/monitor_dashboard_page.dart';
import 'presentation/widgets/overlay/fps_overlay.dart';
import 'presentation/widgets/common/responsive_dialog_wrapper.dart';

/// The main interface for configuring and managing the in-app developer monitor.
abstract final class DevMonitor {
  /// The navigator observer to track route transitions.
  static final MonitorNavigatorObserver observer = MonitorNavigatorObserver();

  /// The HTTP interceptor for capturing Dio requests.
  static final MonitorInterceptor interceptor = MonitorInterceptor();

  static final ValueNotifier<bool> _overlayEnabled = ValueNotifier(false)
    ..addListener(_onOverlayChanged);
  static bool? _configuredShowOverlay;

  static void _onOverlayChanged() {
    MonitorController.instance.updatePingMonitoring(
      visible: _overlayEnabled.value,
    );
    MonitorController.instance.updateHardwareMonitoring(
      visible: _overlayEnabled.value,
    );
    if (_overlayEnabled.value) {
      MonitorNavigatorObserver.updateActiveRouteTitle();
    }
  }

  /// Show the FpsOverlay.
  static void showOverlay() => _overlayEnabled.value = true;

  /// Hide the FpsOverlay.
  static void hideOverlay() => _overlayEnabled.value = false;

  /// Toggle the FpsOverlay on/off.
  static void toggleOverlay() => _overlayEnabled.value = !_overlayEnabled.value;

  /// Whether the overlay is currently visible.
  static bool get isOverlayVisible => _overlayEnabled.value;

  /// Notifies when the overlay is shown or hidden (including the HUD's own
  /// hide button) — e.g. to remember the choice across app restarts.
  static ValueListenable<bool> get overlayListenable => _overlayEnabled;

  /// Opens the DevMonitor dashboard page directly.
  static void openDashboard([BuildContext? context]) {
    final nav = context != null
        ? Navigator.of(context)
        : MonitorNavigatorObserver.navigatorState;
    if (nav == null) return;
    if (MonitorController.instance.isDashboardOpen) return;
    MonitorController.instance.selfActivity.mark();
    final route = MonitorNavigatorObserver.currentRoute;
    nav.push(
      MonitorResponsiveRoute(
        builder: (_) => MonitorDashboardPage(
          initialScreen: route.isEmpty ? MonitorConstants.unknownRoute : route,
        ),
        settings: const RouteSettings(name: MonitorConstants.dashboardRoute),
      ),
    );
  }

  /// Sets or tracks the current active screen directly (useful for PageView / TabBar).
  static void setCurrentScreen(String screenName) {
    MonitorNavigatorObserver.setCurrentScreen(screenName);
  }

  /// Alias for [setCurrentScreen].
  static void trackScreen(String screenName) => setCurrentScreen(screenName);

  /// Returns a [TransitionBuilder] for [MaterialApp.builder].
  ///
  /// [showOverlay] sets the initial visibility (default: `true`).
  /// The overlay can still be toggled at runtime via [showOverlay]/[hideOverlay].
  ///
  /// ```dart
  /// // Always visible (default):
  /// builder: DevMonitor.builder(),
  ///
  /// // Hidden until manually shown (e.g. production build):
  /// builder: DevMonitor.builder(showOverlay: false),
  /// ```
  static TransitionBuilder builder({
    bool showOverlay = true,
    bool expandedByDefault = true,
    bool enableSnapToEdge = true,
    bool tuckedByDefault = false,
    bool alwaysHideToEdge = false,
  }) {
    if (_configuredShowOverlay != showOverlay) {
      _configuredShowOverlay = showOverlay;
      _overlayEnabled.value = showOverlay;
    }
    return (context, child) => ValueListenableBuilder<bool>(
      valueListenable: _overlayEnabled,
      child: child ?? const SizedBox.shrink(),
      builder: (_, enabled, hostChild) => FpsOverlay(
        isShowing: enabled,
        expandedByDefault: expandedByDefault,
        enableSnapToEdge: enableSnapToEdge,
        tuckedByDefault: tuckedByDefault,
        alwaysHideToEdge: alwaysHideToEdge,
        onHide: hideOverlay,
        child: hostChild!,
      ),
    );
  }

  /// Pass to [MaterialApp.builder]. Wraps the app with [FpsOverlay].
  /// Use [builder()] instead if you need to configure initial visibility.
  static Widget appBuilder(BuildContext context, Widget? child) {
    if (_configuredShowOverlay == null) {
      _configuredShowOverlay = true;
      _overlayEnabled.value = true;
    }
    return ValueListenableBuilder<bool>(
      valueListenable: _overlayEnabled,
      child: child ?? const SizedBox.shrink(),
      builder: (_, enabled, hostChild) => FpsOverlay(
        isShowing: enabled,
        onHide: hideOverlay,
        child: hostChild!,
      ),
    );
  }

  /// Wraps [child] with an invisible [tapCount]-tap trigger that toggles
  /// the overlay. Place on any widget (app logo, version label, etc.).
  ///
  /// Consecutive taps must occur within 1.5 s of each other; the counter
  /// resets on timeout so accidental taps don't accumulate.
  /// [clipboardKey]: nếu truyền vào, sẽ copy chuỗi này vào clipboard
  /// mỗi lần trigger — dùng làm passphrase xác nhận cho tester.
  static Widget tapToToggle({
    required Widget child,
    int tapCount = 7,
    String? clipboardKey,
  }) => _SecretTapTrigger(
    tapCount: tapCount,
    clipboardKey: clipboardKey,
    child: child,
  );
}

class _SecretTapTrigger extends StatefulWidget {
  final Widget child;
  final int tapCount;
  final String? clipboardKey;

  const _SecretTapTrigger({
    required this.child,
    required this.tapCount,
    this.clipboardKey,
  });

  @override
  State<_SecretTapTrigger> createState() => _SecretTapTriggerState();
}

class _SecretTapTriggerState extends State<_SecretTapTrigger> {
  int _count = 0;
  Timer? _resetTimer;

  void _onTap() {
    _count++;
    _resetTimer?.cancel();
    if (_count >= widget.tapCount) {
      _count = 0;
      DevMonitor.toggleOverlay();
      if (widget.clipboardKey != null) {
        Clipboard.setData(ClipboardData(text: widget.clipboardKey!));
      }
    } else {
      _resetTimer = Timer(const Duration(milliseconds: 1500), () => _count = 0);
    }
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: _onTap,
    behavior: HitTestBehavior.translucent,
    child: widget.child,
  );
}
