import 'dart:io' show Platform;

import 'package:flutter/material.dart';

import '../../../core/constants/monitor_constants.dart';
import '../../../core/l10n/monitor_strings.dart';
import '../../../domain/entities/overlay_state_entity.dart';
import '../../controllers/monitor_controller.dart';
import '../../../integration/monitor_navigator_observer.dart';
import '../../theme/monitor_theme.dart';
import '../common/glass.dart';
import '../dashboard/hardware_grid.dart' show fmtGb, fmtMb;
import '../common/monitor_text.dart';

/// Panel HUD nổi khi mở rộng — kiểu widget iOS 26: một khối kính mờ, số FPS
/// lớn, ba chỉ số chính và hàng nút tròn. Màu chỉ dùng khi có ý nghĩa:
/// FPS xanh lá / cam / đỏ theo mức, lỗi đỏ, còn lại là chữ trung tính.
class FpsOverlayDetailsPanel extends StatelessWidget {
  final VoidCallback onCollapse;
  final VoidCallback? onHide;
  final VoidCallback onOpenDashboard;
  final VoidCallback onClear;
  final GridMode gridMode;
  final VoidCallback onToggleGrid;

  const FpsOverlayDetailsPanel({
    super.key,
    required this.onCollapse,
    this.onHide,
    required this.onOpenDashboard,
    required this.onClear,
    required this.gridMode,
    required this.onToggleGrid,
  });

  static String _range(List<double> h) {
    if (h.isEmpty) return '—';
    var lo = h.first, hi = h.first;
    for (final v in h) {
      if (v < lo) lo = v;
      if (v > hi) hi = v;
    }
    return '${lo.toStringAsFixed(0)}–${hi.toStringAsFixed(0)}';
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MonitorController.instance;
    final mq = MediaQuery.of(context);
    final dpr = mq.devicePixelRatio;
    final physW = (mq.size.width * dpr).round();
    final physH = (mq.size.height * dpr).round();

    return Material(
      type: MaterialType.transparency,
      child: ListenableBuilder(
        listenable: Listenable.merge([ctrl, MonitorColors.isDarkNotifier]),
        builder: (context, _) {
          final rawModel = ctrl.deviceModel.isNotEmpty
              ? ctrl.deviceModel
              : (Platform.isIOS ? 'iPhone' : 'Android');
          final parts = rawModel.split(' • ');
          final deviceName = parts.first;
          final osVersion = parts.length > 1 ? parts.last : '';
          final target = ctrl.frameRateMeter.targetHz;
          final budgetMs = 1000 / target;
          final route = MonitorNavigatorObserver.currentRoute;
          final title = MonitorController.formatRouteName(route);
          final rawPath = route.contains('#')
              ? route.split('#').first.trim()
              : route;

          final fps = ctrl.currentFps;
          final fpsHist = List<double>.from(ctrl.overlayFpsHistory);
          final fpsColor = ctrl.isIdle
              ? MonitorColors.secondaryText
              : fps >= target * 0.9
              ? MonitorColors.statusSuccess
              : fps >= target * 0.6
              ? MonitorColors.statusSlow
              : MonitorColors.statusError;

          // Giật / khựng của MÀN ĐANG MỞ (tiêu đề panel) — cùng phạm vi với
          // số API.
          final screenJank = ctrl.currentScreenJank;
          final jank = screenJank.jank;
          final bigJank = screenJank.bigJank;
          final stutter = screenJank.stutterRate;
          final apiErr = ctrl.globalApiErrorCount;
          final flutterErr = ctrl.flutterErrorCount;
          final slowApi = ctrl.globalSlowApiCount;
          final ping = ctrl.currentPingMs;
          final ramTotal = ctrl.totalRam;
          final health = ctrl.health;
          final muted = MonitorColors.secondaryText;

          return SizedBox(
            width: OverlayLayout.expandedW,
            child: GlassSurface(
              blur: false,
              borderRadius: BorderRadius.circular(26),
              padding: const EdgeInsets.fromLTRB(13, 12, 13, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Màn hình + thiết bị ──────────────────────────────
                  BodyText(
                    title,
                    14,
                    color: MonitorColors.primaryText,
                    weight: FontWeight.w600,
                  ),
                  // '/unknown' chỉ là mã nội bộ — tiêu đề đã ghi "không xác định".
                  if (rawPath.isNotEmpty &&
                      rawPath != title &&
                      rawPath != MonitorConstants.unknownRoute)
                    BodyText(rawPath, 10, color: MonitorColors.tertiaryText),
                  const SizedBox(height: 2),
                  BodyText(
                    [
                      deviceName,
                      if (osVersion.isNotEmpty) osVersion,
                    ].join(' · '),
                    11,
                    color: muted,
                  ),
                  BodyText(
                    '$physW×$physH · ${dpr.toStringAsFixed(1)}x · ${target.toStringAsFixed(0)} Hz',
                    10.5,
                    color: muted,
                    maxLines: 1,
                  ),
                  const SizedBox(height: 6),

                  // ── FPS ──────────────────────────────────────────────
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      BodyText(
                        ctrl.isIdle ? '—' : fps.toStringAsFixed(0),
                        32,
                        color: fpsColor,
                        weight: FontWeight.w700,
                      ),
                      const SizedBox(width: 4),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: BodyText(
                          ctrl.isIdle ? LocaleKeys.overlayFpsIdle.tr : 'FPS',
                          12,
                          color: muted,
                          weight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.bottomRight,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                _Timing(
                                  LocaleKeys.overlayBuild.tr,
                                  ctrl.currentBuildMs,
                                  budgetMs,
                                ),
                                const SizedBox(height: 1),
                                _Timing('GPU', ctrl.currentGpuMs, budgetMs),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  BodyText(
                    '${LocaleKeys.overlayFpsRange.trWith({'range': _range(fpsHist)})} · '
                    '${LocaleKeys.chartTargetHz.trWith({'hz': target.toStringAsFixed(0)})}',
                    10.5,
                    color: muted,
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 28,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: _SparklinePainter(
                        data: fpsHist,
                        maxValue: target,
                        line: MonitorColors.statusSuccess,
                        grid: MonitorColors.divider,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // ── Danh sách chỉ số (kiểu bảng iOS) ─────────────────
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: MonitorColors.dropdownBg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        _InfoRow(
                          label: LocaleKeys.overlayJankLabel.tr,
                          value: bigJank > 0
                              ? '$jank · ${LocaleKeys.overlayBigJankLabel.tr.toLowerCase()} $bigJank'
                              : '$jank',
                          color: bigJank > 0
                              ? MonitorColors.statusError
                              : jank > 0
                              ? MonitorColors.statusSlow
                              : null,
                        ),
                        _InfoRow(
                          label: LocaleKeys.overlayStutterLabel.tr,
                          value: LocaleKeys.overlayStutterValue.trWith({
                            'percent': stutter.toStringAsFixed(1),
                            'count': screenJank.dropped,
                          }),
                          color: stutter > 5
                              ? MonitorColors.statusError
                              : stutter > 1
                              ? MonitorColors.statusSlow
                              : null,
                        ),
                        _InfoRow(
                          label: 'API',
                          valueSpans: [
                            TextSpan(
                              text: LocaleKeys.overlayApiValue.trWith({
                                'load': ctrl.initApiCount,
                                'action': ctrl.refreshApiCount,
                              }),
                            ),
                            if (apiErr + flutterErr > 0)
                              TextSpan(
                                text:
                                    ' · ${LocaleKeys.apiCountErrors.trWith({'count': apiErr + flutterErr})}',
                                style: TextStyle(
                                  color: MonitorColors.statusError,
                                ),
                              ),
                            if (slowApi > 0)
                              TextSpan(
                                text:
                                    ' · ${LocaleKeys.apiCountSlow.trWith({'count': slowApi})}',
                                style: TextStyle(
                                  color: MonitorColors.statusSlow,
                                ),
                              ),
                          ],
                        ),
                        _InfoRow(
                          label: LocaleKeys.overlayStalls.tr,
                          value: health.stalls.total == 0
                              ? LocaleKeys.healthNone.tr
                              : LocaleKeys.overlayStallsValue.trWith({
                                  'count': health.stalls.total,
                                  'duration': fmtDuration(health.stalls.maxMs),
                                }),
                          color: health.stalls.total > 0
                              ? MonitorColors.statusError
                              : null,
                        ),
                        _InfoRow(
                          label: LocaleKeys.overlayDuplicates.tr,
                          value: health.duplicates.total == 0
                              ? LocaleKeys.healthNone.tr
                              : LocaleKeys.healthTimes.trWith({
                                  'count': health.duplicates.total,
                                }),
                          color: health.duplicates.total > 0
                              ? MonitorColors.statusSlow
                              : null,
                        ),
                        if (health.coldStartMs != null)
                          _InfoRow(
                            label: LocaleKeys.overlayStartup.tr,
                            value: fmtDuration(health.coldStartMs!),
                          ),
                        _InfoRow(
                          label: LocaleKeys.overlayNetwork.tr,
                          value: ping == null ? '—' : '$ping ms',
                          color: ping == null
                              ? null
                              : ping < 50
                              ? MonitorColors.statusSuccess
                              : ping < 150
                              ? MonitorColors.statusSlow
                              : MonitorColors.statusError,
                        ),
                        _InfoRow(
                          label: 'RAM',
                          value:
                              (ramTotal > 0
                                  ? '${fmtMb(ctrl.currentRam)} / ${fmtMb(ramTotal)}'
                                  : fmtMb(ctrl.currentRam)) +
                              (health.ramLeaks.suspects.isNotEmpty
                                  ? ' · ${LocaleKeys.overlaySuspectedLeak.tr}'
                                  : ''),
                          color: health.ramLeaks.suspects.isNotEmpty
                              ? MonitorColors.statusError
                              : null,
                        ),
                        _InfoRow(
                          label: LocaleKeys.overlayImages.tr,
                          value: LocaleKeys.overlayImagesValue.trWith({
                            'size': fmtMb(ctrl.imageCacheMb),
                            'cached': ctrl.imageCacheCount,
                            'live': ctrl.liveImageCount,
                          }),
                        ),
                        _InfoRow(
                          label: LocaleKeys.overlayStorage.tr,
                          value: ctrl.totalDisk > 0
                              ? '${fmtMb(ctrl.appDiskUsed)} · '
                                    '${LocaleKeys.storageFree.trWith({'value': fmtGb(ctrl.freeDisk)})}'
                              : fmtMb(ctrl.appDiskUsed),
                          last: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // ── Hàng nút (đủ 5 nút như bản cũ) ───────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _RoundAction(
                        icon: Icons.close_fullscreen_rounded,
                        label: LocaleKeys.overlayCollapse.tr,
                        onTap: onCollapse,
                      ),
                      _RoundAction(
                        icon: switch (gridMode) {
                          GridMode.off => Icons.grid_off_rounded,
                          GridMode.grid8 => Icons.grid_on_rounded,
                          GridMode.grid16 => Icons.grid_4x4_rounded,
                          GridMode.crosshair =>
                            Icons.center_focus_strong_rounded,
                          GridMode.margins => Icons.filter_frames_rounded,
                        },
                        label: switch (gridMode) {
                          GridMode.off => LocaleKeys.overlayGrid.tr,
                          GridMode.margins => LocaleKeys.overlayGridMargins.tr,
                          GridMode.grid8 => LocaleKeys.overlayGridUnit.trWith({
                            'unit': 4,
                          }),
                          GridMode.grid16 => LocaleKeys.overlayGridUnit.trWith({
                            'unit': 8,
                          }),
                          GridMode.crosshair => LocaleKeys.gridLegendCenter.tr,
                        },
                        active: gridMode != GridMode.off,
                        onTap: onToggleGrid,
                      ),
                      _RoundAction(
                        icon: Icons.space_dashboard_rounded,
                        label: LocaleKeys.overlayDash.tr,
                        filled: true,
                        onTap: route == MonitorConstants.dashboardRoute
                            ? null
                            : onOpenDashboard,
                      ),
                      _RoundAction(
                        icon: Icons.restart_alt_rounded,
                        label: LocaleKeys.overlayReset.tr,
                        onTap: onClear,
                      ),
                      _RoundAction(
                        icon: Icons.visibility_off_rounded,
                        label: LocaleKeys.overlayHide.tr,
                        color: MonitorColors.statusError,
                        onTap: onHide,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Một dòng "nhãn ……… giá trị" kiểu bảng iOS, có đường kẻ mảnh ở dưới.
class _InfoRow extends StatelessWidget {
  final String label;
  final String? value;
  final List<InlineSpan>? valueSpans;
  final Color? color;
  final bool last;

  const _InfoRow({
    required this.label,
    this.value,
    this.valueSpans,
    this.color,
    this.last = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(color: MonitorColors.divider, width: 0.5),
              ),
      ),
      child: Row(
        children: [
          BodyText(label, 11.5, color: MonitorColors.secondaryText),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: MonitorTextStyle.body(
                  11.5,
                  color: color ?? MonitorColors.primaryText,
                  weight: FontWeight.w600,
                ),
                children: valueSpans ?? [TextSpan(text: value)],
              ),
              textAlign: TextAlign.right,
              textScaler: TextScaler.noScaling,
            ),
          ),
        ],
      ),
    );
  }
}

class _Timing extends StatelessWidget {
  final String label;
  final double ms;
  final double budgetMs;
  const _Timing(this.label, this.ms, this.budgetMs);

  @override
  Widget build(BuildContext context) {
    final over = ms > budgetMs;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label ',
            style: MonitorTextStyle.body(
              11,
              color: MonitorColors.secondaryText,
            ),
          ),
          TextSpan(
            text: '${ms.toStringAsFixed(1)} ms',
            style: MonitorTextStyle.body(
              12,
              color: over
                  ? MonitorColors.statusSlow
                  : MonitorColors.primaryText,
              weight: FontWeight.w600,
            ),
          ),
        ],
      ),
      textScaler: TextScaler.noScaling,
    );
  }
}

/// Nút tròn + nhãn nhỏ phía dưới (giống nút trong Control Center).
class _RoundAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final bool filled;
  final Color? color;

  const _RoundAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.filled = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final accent = MonitorColors.accent;
    final bg = filled || active ? accent : MonitorColors.dropdownBg;
    final fg = filled || active
        ? Colors.white
        : (color ?? MonitorColors.primaryText);
    return Opacity(
      opacity: enabled ? 1 : 0.35,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 44,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                child: Icon(icon, size: 18, color: fg),
              ),
              const SizedBox(height: 3),
              BodyText(label, 10, color: MonitorColors.secondaryText),
            ],
          ),
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> data;
  final double maxValue;
  final Color line;
  final Color grid;

  const _SparklinePainter({
    required this.data,
    required this.maxValue,
    required this.line,
    required this.grid,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(0, size.height - 0.5),
      Offset(size.width, size.height - 0.5),
      Paint()
        ..color = grid
        ..strokeWidth = 0.5,
    );
    if (data.length < 2 || maxValue <= 0) return;
    final dx = size.width / (data.length - 1);
    final path = Path();
    for (var i = 0; i < data.length; i++) {
      final y =
          size.height -
          (data[i] / maxValue).clamp(0.0, 1.0) * (size.height - 2);
      if (i == 0) {
        path.moveTo(0, y);
      } else {
        path.lineTo(i * dx, y);
      }
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [line.withValues(alpha: 0.25), line.withValues(alpha: 0.0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter old) =>
      old.data.length != data.length ||
      (data.isNotEmpty && old.data.last != data.last) ||
      old.line != line ||
      old.grid != grid;
}
