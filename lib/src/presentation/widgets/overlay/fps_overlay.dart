// ignore_for_file: unnecessary_getters_setters

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FramePhase;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/constants/monitor_constants.dart';
import '../../../core/l10n/monitor_strings.dart';
import '../../controllers/monitor_controller.dart';
import '../../controllers/overlay_controller.dart';
import '../../../domain/entities/overlay_state_entity.dart';
import '../../../integration/monitor_navigator_observer.dart';
import '../../pages/dashboard/monitor_dashboard_page.dart';
import '../../theme/monitor_theme.dart';

import 'fps_overlay_grid_painter.dart';
import 'fps_overlay_tucked_handle.dart';
import 'fps_overlay_pill_badge.dart';
import 'fps_overlay_details_panel.dart';
import '../common/monitor_confirm_dialog.dart';
import '../common/monitor_theme_scope.dart';
import '../common/responsive_dialog_wrapper.dart';

class FpsOverlay extends StatefulWidget {
  final Widget child;
  final bool isShowing;
  final bool expandedByDefault;
  final bool enableSnapToEdge;
  final bool tuckedByDefault;
  final bool alwaysHideToEdge;
  final VoidCallback? onHide;

  const FpsOverlay({
    super.key,
    required this.child,
    this.isShowing = true,
    this.expandedByDefault = false,
    this.enableSnapToEdge = true,
    this.tuckedByDefault = false,
    this.alwaysHideToEdge = false,
    this.onHide,
  });

  @override
  State<FpsOverlay> createState() => _FpsOverlayState();
}

class _FpsOverlayState extends State<FpsOverlay> {
  // ── Frame timing ──────────────────────────────────────────────────────
  bool _isListening = false;
  bool _isDragging = false;

  /// Kéo bị huỷ. Có thể được gọi khi GestureDetector bị gỡ khỏi cây lúc
  /// đang vẽ khung (chạm mở dashboard / chuyển màn khi còn giữ tay) — lúc
  /// đó cây widget đang khoá, `setState` sẽ báo lỗi → hẹn sang sau khung.
  void _onPanCancel() {
    if (!_isDragging) return;
    _isDragging = false;
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
      return;
    }
    if (mounted) setState(() {});
  }

  bool _hiddenForDialog = false;

  DateTime _lastPublishTime = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastFrameTime = DateTime.now();
  Timer? _idleTimer;

  OverlayController get _overlayCtrl => OverlayController.instance;
  MonitorController get _ctrl => MonitorController.instance;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_onMonitorControllerChanged);
    _ctrl.updateHardwareMonitoring(visible: widget.isShowing);
    _ctrl.updatePingMonitoring(visible: widget.isShowing);
    _manageListening();
  }

  @override
  void didUpdateWidget(FpsOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isShowing != widget.isShowing) {
      _ctrl.updateHardwareMonitoring(visible: widget.isShowing);
      _ctrl.updatePingMonitoring(visible: widget.isShowing);
      _manageListening();
    }
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _idleTimer = null;
    _ctrl.removeListener(_onMonitorControllerChanged);
    if (_isListening) {
      SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    }
    super.dispose();
  }

  void _onMonitorControllerChanged() {
    _manageListening();
  }

  void _manageListening() {
    final bool shouldListen = widget.isShowing && !_ctrl.isDashboardOpen;
    if (shouldListen && !_isListening) {
      _isListening = true;
      _lastFrameTime = DateTime.now();
      SchedulerBinding.instance.addTimingsCallback(_onTimings);
      _idleTimer?.cancel();
      _idleTimer = Timer.periodic(
        const Duration(milliseconds: 500),
        _checkIdleState,
      );
    } else if (!shouldListen && _isListening) {
      _isListening = false;
      _idleTimer?.cancel();
      _idleTimer = null;
      if (!widget.isShowing) {
        _overlayCtrl.collapse(
          MediaQuery.of(context).size.width,
          OverlayLayout.pillW,
          OverlayLayout.edgeMargin,
        );
      }
      SchedulerBinding.instance.removeTimingsCallback(_onTimings);
      _lastPublishTime = DateTime.fromMillisecondsSinceEpoch(0);
    }
  }

  void _checkIdleState(Timer timer) {
    if (!_isListening || !mounted) return;
    final now = DateTime.now();
    if (now.difference(_lastFrameTime).inMilliseconds >= 1200) {
      if (!_ctrl.isIdle) {
        final targetFps = _ctrl.frameRateMeter.targetHz;
        _ctrl.notifyFpsUpdate(targetFps, 0.0, 0.0, isIdle: true);
      }
    }
  }

  void _onTimings(List<FrameTiming> timings) {
    if (!mounted || timings.isEmpty) return;

    // Bỏ các frame do chính DevMonitor vẽ (kéo / bấm HUD, panel co giãn,
    // dashboard đóng…) — số đo chỉ phản ánh app.
    final self = _ctrl.selfActivity;
    if (timings.any((t) => self.isSelfFrame(t.frameNumber))) {
      timings = [
        for (final t in timings)
          if (!self.isSelfFrame(t.frameNumber)) t,
      ];
      if (timings.isEmpty) return;
    }

    if (_ctrl.skipTimingFrames > 0) {
      _ctrl.skipTimingFrames -= timings.length;
      if (_ctrl.skipTimingFrames < 0) _ctrl.skipTimingFrames = 0;
      return;
    }

    try {
      _lastFrameTime = DateTime.now();

      // 1. Cập nhật bộ đo FPS bằng dấu thời gian vsync thật của từng frame.
      //    Tần số mục tiêu (60/90/120Hz) được suy ra từ nhịp vsync thực tế,
      //    refreshRate màn hình chỉ là trần trên.
      final meter = _ctrl.frameRateMeter;
      try {
        final view =
            WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
        if (view != null && view.display.refreshRate > 0) {
          meter.displayHz = view.display.refreshRate;
        }
      } catch (_) {}
      for (final t in timings) {
        meter.addFrame(t.timestampInMicroseconds(FramePhase.vsyncStart));
      }
      final targetFps = meter.targetHz;
      final targetBudgetUs = meter.targetBudgetUs;

      final screen = MonitorNavigatorObserver.currentRoute;
      double totalBuildMs = 0.0;
      double totalRasterMs = 0.0;
      double totalEffectiveFps = 0.0;
      int count = 0;

      for (final t in timings) {
        final buildUs = t.buildDuration.inMicroseconds;
        final rasterUs = t.rasterDuration.inMicroseconds;

        // Build (UI thread) và Raster chạy song song (pipeline): frame chỉ lỡ
        // vsync khi một trong hai vượt ngân sách — chuẩn DevTools.
        final longestUs = math.max(buildUs, rasterUs);
        _ctrl.recordFrameTiming(
          longestUs: longestUs,
          targetBudgetUs: targetBudgetUs,
          screen: screen,
        );

        totalBuildMs += buildUs / 1000.0;
        totalRasterMs += rasterUs / 1000.0;
        totalEffectiveFps += longestUs > targetBudgetUs
            ? (1000000.0 / longestUs).clamp(1.0, targetFps)
            : targetFps;
        count++;
      }

      if (count == 0) return;

      final avgBuildMs = totalBuildMs / count;
      final avgRasterMs = totalRasterMs / count;
      final calculatedFps = meter.fps(effectiveFps: totalEffectiveFps / count);

      final now = DateTime.now();
      if (now.difference(_lastPublishTime).inMilliseconds >= 300) {
        _lastPublishTime = now;
        final route = MonitorNavigatorObserver.currentRoute;
        _ctrl.addFpsSample(route.isEmpty ? '/init' : route, calculatedFps);
        _ctrl.notifyFpsUpdate(
          calculatedFps,
          avgBuildMs,
          avgRasterMs,
          isIdle: false,
        );
        _ctrl.addOverlaySamples(calculatedFps, avgRasterMs, avgBuildMs);
      }
    } catch (_) {}
  }

  void _onExpandPanel() {
    _ctrl.selfActivity.mark();
    _overlayCtrl.expand();
  }

  void _onCollapse() {
    _ctrl.selfActivity.mark();
    _overlayCtrl.collapse(
      MediaQuery.of(context).size.width,
      OverlayLayout.pillW,
      OverlayLayout.edgeMargin,
    );
  }

  void _onOpenDashboard() {
    final nav = MonitorNavigatorObserver.navigatorState;
    if (nav == null) return;
    if (_ctrl.isDashboardOpen) {
      return;
    }
    _ctrl.selfActivity.mark();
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

  /// Reset trên panel HUD: hỏi lại trước khi xoá (như nút xoá trong
  /// dashboard). HUD nằm NGOÀI Navigator của app nên mở hộp thoại qua overlay
  /// của navigator app (context bên dưới Navigator).
  Future<void> _onClearData() async {
    final nav = MonitorNavigatorObserver.navigatorState;
    final dialogContext = nav?.overlay?.context;
    if (dialogContext == null) {
      _ctrl.clearAll();
      return;
    }
    // HUD vẽ đè lên mọi thứ (kể cả hộp thoại) → tạm ẩn để không che / chặn
    // chạm vào hộp xác nhận.
    setState(() => _hiddenForDialog = true);
    _ctrl.selfActivity.mark(const Duration(seconds: 1));
    final confirmed = await showDialog<bool>(
      context: dialogContext,
      routeSettings: const RouteSettings(
        name: MonitorConstants.resetConfirmDialog,
      ),
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (_) => MonitorConfirmDialog(
        title: LocaleKeys.resetConfirmTitle.tr,
        message: LocaleKeys.resetConfirmMessage.tr,
        confirmLabel: LocaleKeys.confirm.tr,
        cancelLabel: LocaleKeys.cancel.tr,
      ),
    );
    _ctrl.selfActivity.mark();
    if (mounted) setState(() => _hiddenForDialog = false);
    if (confirmed == true) _ctrl.clearAll();
  }

  void _onToggleGrid() {
    _ctrl.selfActivity.mark();
    _overlayCtrl.toggleGrid();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Listener(
          // Ghi chữ của nút ngay khi CHẠM XUỐNG: lúc nhấc tay, nút xử lý onTap
          // (mở màn mới) trước khi Listener ngoài cùng này nhận sự kiện.
          onPointerDown: widget.isShowing
              ? (e) {
                  _ctrl.onUserPointerDown();
                  MonitorNavigatorObserver.recordTap(e);
                }
              : null,
          onPointerUp: widget.isShowing
              ? (_) =>
                    MonitorNavigatorObserver.scheduleTabRouteResolutionForce()
              : null,
          behavior: HitTestBehavior.translucent,
          child: RepaintBoundary(child: widget.child),
        ),
        if (widget.isShowing)
          ListenableBuilder(
            listenable: _overlayCtrl,
            builder: (context, _) {
              if (!_overlayCtrl.isInitialized) {
                return const SizedBox.shrink();
              }

              final state = _overlayCtrl.state;
              final mq = MediaQuery.of(context);
              final sw = mq.size.width;
              final sh = mq.size.height;
              final pad = mq.padding;

              // Initializing position if not set
              if (!state.positionInit) {
                final top = pad.top + OverlayLayout.edgeMargin;
                final left =
                    sw - OverlayLayout.pillW - OverlayLayout.edgeMargin;

                // Let initialization defer so it doesn't trigger build locks
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _overlayCtrl.initializePosition(top, left);
                  if (widget.tuckedByDefault || widget.alwaysHideToEdge) {
                    _overlayCtrl.tuck(false, sw, 18.0);
                  }
                });
              }

              final isExpanded = state.isExpanded;
              final isTucked = state.isTucked;
              final tuckedLeft = state.tuckedLeft;
              final gridMode = state.gridMode;

              final w = isExpanded
                  ? OverlayLayout.expandedW
                  : OverlayLayout.pillW;
              final h = isExpanded
                  ? OverlayLayout.expandedH
                  : OverlayLayout.pillH;
              final minLeft = OverlayLayout.edgeMargin;
              final maxLeft = sw - w - OverlayLayout.edgeMargin;
              final minTop = pad.top + OverlayLayout.edgeMargin;
              final maxTop = sh - pad.bottom - h - OverlayLayout.edgeMargin;

              double currentLeft = state.left ?? minLeft;
              double currentTop = state.top ?? minTop;

              if (!isTucked) {
                final double safeMaxTop = maxTop < minTop ? minTop : maxTop;

                if (_isDragging) {
                  // Allow the overlay (both pill and expanded) to go slightly offscreen to trigger tucking.
                  final minLeftDrag = -w * 0.5;
                  final maxLeftDragDrag = sw - w * 0.5;
                  final double safeMaxLeftDrag = maxLeftDragDrag < minLeftDrag
                      ? minLeftDrag
                      : maxLeftDragDrag;

                  currentLeft = currentLeft.clamp(minLeftDrag, safeMaxLeftDrag);
                  currentTop = currentTop.clamp(minTop, safeMaxTop);
                } else {
                  // Clamp strictly within screen boundaries if not dragging (e.g. when expanded)
                  final double safeMaxLeft = maxLeft < minLeft
                      ? minLeft
                      : maxLeft;
                  currentLeft = currentLeft.clamp(minLeft, safeMaxLeft);
                  currentTop = currentTop.clamp(minTop, safeMaxTop);
                }
              }

              return ListenableBuilder(
                listenable: _ctrl,
                builder: (context, _) {
                  if (_ctrl.isDashboardOpen || _hiddenForDialog) {
                    return const SizedBox.shrink();
                  }

                  return MonitorThemeScope(
                    child: Stack(
                      children: [
                        if (gridMode != GridMode.off)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: ListenableBuilder(
                                listenable: MonitorColors.isDarkNotifier,
                                builder: (context, _) {
                                  return CustomPaint(
                                    painter: FpsOverlayGridPainter(
                                      mode: gridMode,
                                      isDark: MonitorColors.isDark,
                                      padding: pad,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        Positioned(
                          top: currentTop,
                          left: currentLeft,
                          child: RepaintBoundary(
                            child: Listener(
                              // Chạm vào HUD = monitor tự làm việc → frame /
                              // chặn luồng lúc này không tính cho app.
                              onPointerDown: (_) =>
                                  _ctrl.selfActivity.pointerDown(),
                              onPointerUp: (_) =>
                                  _ctrl.selfActivity.pointerUp(),
                              onPointerCancel: (_) =>
                                  _ctrl.selfActivity.pointerUp(),
                              child: RepaintBoundary(
                                child: GestureDetector(
                                  onPanStart: (_) {
                                    setState(() {
                                      _isDragging = true;
                                    });
                                  },
                                  onPanUpdate: (d) {
                                    if (isTucked) {
                                      final double currentX =
                                          d.globalPosition.dx;
                                      const double pullThreshold = 45.0;

                                      bool shouldUntuck = false;
                                      if (tuckedLeft) {
                                        if (currentX > pullThreshold) {
                                          shouldUntuck = true;
                                        }
                                      } else {
                                        if (currentX < sw - pullThreshold) {
                                          shouldUntuck = true;
                                        }
                                      }

                                      if (shouldUntuck) {
                                        _overlayCtrl.untuck(
                                          sw,
                                          OverlayLayout.pillW,
                                          OverlayLayout.expandedW,
                                          OverlayLayout.edgeMargin,
                                          dragX: currentX,
                                        );
                                      } else {
                                        final double nextTop =
                                            (currentTop + d.delta.dy).clamp(
                                              pad.top +
                                                  OverlayLayout.edgeMargin,
                                              sh -
                                                  pad.bottom -
                                                  48.0 -
                                                  OverlayLayout.edgeMargin,
                                            );
                                        _overlayCtrl.updatePosition(
                                          nextTop,
                                          currentLeft,
                                        );
                                      }
                                      return;
                                    }

                                    final double nextTop =
                                        (currentTop + d.delta.dy).clamp(
                                          pad.top + OverlayLayout.edgeMargin,
                                          sh -
                                              pad.bottom -
                                              h -
                                              OverlayLayout.edgeMargin,
                                        );
                                    final minLeftDrag = -w * 0.5;
                                    final maxLeftDrag = sw - w * 0.5;
                                    final double nextLeft =
                                        (currentLeft + d.delta.dx).clamp(
                                          minLeftDrag,
                                          maxLeftDrag,
                                        );

                                    _overlayCtrl.updatePosition(
                                      nextTop,
                                      nextLeft,
                                    );
                                  },
                                  onPanEnd: (details) {
                                    setState(() {
                                      _isDragging = false;
                                    });
                                    if (isTucked) {
                                      _overlayCtrl.finalizePosition(
                                        currentTop,
                                        currentLeft,
                                      );
                                      return;
                                    }

                                    if (widget.alwaysHideToEdge) {
                                      final isLeft =
                                          (currentLeft + w / 2) < sw / 2;
                                      _overlayCtrl.tuck(isLeft, sw, 18.0);
                                    } else if (currentLeft < -w * 0.25) {
                                      _overlayCtrl.tuck(true, sw, 18.0);
                                    } else if (currentLeft + w >
                                        sw + w * 0.25) {
                                      _overlayCtrl.tuck(false, sw, 18.0);
                                    } else if (widget.enableSnapToEdge) {
                                      final center = currentLeft + w / 2;
                                      final double snapLeft = center < sw / 2
                                          ? OverlayLayout.edgeMargin
                                          : sw - w - OverlayLayout.edgeMargin;
                                      _overlayCtrl.finalizePosition(
                                        currentTop,
                                        snapLeft,
                                      );
                                    } else {
                                      _overlayCtrl.finalizePosition(
                                        currentTop,
                                        currentLeft,
                                      );
                                    }
                                  },
                                  onPanCancel: _onPanCancel,
                                  onTap: () {
                                    if (isTucked) {
                                      _overlayCtrl.untuck(
                                        sw,
                                        OverlayLayout.pillW,
                                        OverlayLayout.expandedW,
                                        OverlayLayout.edgeMargin,
                                      );
                                    } else {
                                      // Chạm 1 lần (viên nhỏ hoặc panel lớn) → mở
                                      // màn thống kê, như bản cũ. Các nút trong
                                      // panel tự nhận chạm của chúng.
                                      _onOpenDashboard();
                                    }
                                  },
                                  // Bấm giữ: nhỏ ↔ lớn (như bản cũ).
                                  onLongPress: isTucked
                                      ? null
                                      : (isExpanded
                                            ? _onCollapse
                                            : _onExpandPanel),
                                  child: isExpanded
                                      ? FpsOverlayDetailsPanel(
                                          onCollapse: _onCollapse,
                                          onHide: widget.onHide,
                                          onOpenDashboard: _onOpenDashboard,
                                          onClear: _onClearData,
                                          gridMode: gridMode,
                                          onToggleGrid: _onToggleGrid,
                                        )
                                      : isTucked
                                      ? FpsOverlayTuckedHandle(
                                          tuckedLeft: tuckedLeft,
                                        )
                                      : const FpsOverlayPillBadge(),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
      ],
    );
  }
}
