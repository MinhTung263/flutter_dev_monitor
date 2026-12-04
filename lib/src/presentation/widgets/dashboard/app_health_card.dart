import 'package:flutter/material.dart';

import '../../../core/l10n/monitor_strings.dart';
import '../../../domain/services/app_health.dart';
import '../../controllers/monitor_controller.dart';
import '../../theme/monitor_theme.dart';
import '../common/glass.dart';
import '../common/monitor_text.dart';
import '../../../domain/services/thermal_tracker.dart';
import 'thermal_style.dart';

String _clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

String _sec(int ms) =>
    ms >= 1000 ? '${(ms / 1000).toStringAsFixed(1)}s' : '${ms}ms';

/// Thẻ "Sức khỏe app" (dashboard): khởi động, đứng hình, gọi API trùng, nghi
/// rò rỉ RAM — các chỉ số app nào cũng cần theo dõi. Mặc định thu gọn thành
/// một dòng tóm tắt để ưu tiên chỗ cho danh sách API; bấm để mở chi tiết.
class AppHealthCard extends StatefulWidget {
  const AppHealthCard({super.key});

  @override
  State<AppHealthCard> createState() => _AppHealthCardState();
}

class _AppHealthCardState extends State<AppHealthCard> {
  /// Nhớ trạng thái mở/đóng giữa các lần mở dashboard trong phiên.
  static bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final h = MonitorController.instance.health;
    return GlassCard(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          _header(h),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Column(
                    children: [
                      for (final row in [
                        _startupRow(h),
                        _stallRow(h.stalls),
                        _duplicateRow(h.duplicates),
                        _leakRow(h.ramLeaks),
                        _thermalRow(h.thermal),
                      ]) ...[_divider(), row],
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _divider() => Padding(
    padding: const EdgeInsets.only(left: 56),
    child: Container(height: 0.5, color: MonitorColors.divider),
  );

  /// Dòng tiêu đề + tóm tắt vấn đề (luôn hiện), bấm để mở/đóng.
  Widget _header(AppHealth h) {
    final issues = <String>[
      if (h.stalls.total > 0)
        LocaleKeys.healthIssueStalls.trWith({'count': h.stalls.total}),
      if (h.duplicates.total > 0)
        LocaleKeys.healthIssueDuplicates.trWith({'count': h.duplicates.total}),
      if (h.ramLeaks.suspects.isNotEmpty)
        LocaleKeys.healthIssueLeaks.trWith({
          'count': h.ramLeaks.suspects.length,
        }),
      if ((h.coldStartMs ?? 0) >= 4000) LocaleKeys.healthIssueSlowStartup.tr,
      if (h.thermal.peak.isHot) LocaleKeys.healthIssueHot.tr,
    ];
    final severe =
        h.stalls.total > 0 ||
        h.ramLeaks.suspects.isNotEmpty ||
        (h.coldStartMs ?? 0) >= 4000 ||
        h.thermal.peak == ThermalLevel.critical;
    final color = issues.isEmpty
        ? MonitorColors.statusSuccess
        : severe
        ? MonitorColors.statusError
        : MonitorColors.statusSlow;
    final summary = issues.isEmpty
        ? LocaleKeys.healthStable.tr
        : issues.join(' · ');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _expanded = !_expanded),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Icons.monitor_heart_rounded, size: 17, color: color),
            ),
            const SizedBox(width: 12),
            BodyText(
              LocaleKeys.healthTitle.tr,
              15,
              color: MonitorColors.primaryText,
              weight: FontWeight.w600,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: BodyText(
                summary,
                13.5,
                color: color,
                weight: FontWeight.w600,
                textAlign: TextAlign.end,
              ),
            ),
            const SizedBox(width: 6),
            AnimatedRotation(
              turns: _expanded ? 0.5 : 0,
              duration: const Duration(milliseconds: 220),
              child: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 22,
                color: MonitorColors.tertiaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _startupRow(AppHealth h) {
    final ms = h.coldStartMs;
    final color = ms == null
        ? null
        : ms < 2000
        ? MonitorColors.statusSuccess
        : ms < 4000
        ? MonitorColors.statusSlow
        : MonitorColors.statusError;
    return _HealthRow(
      icon: Icons.rocket_launch_rounded,
      title: LocaleKeys.healthStartupTitle.tr,
      value: ms == null ? '—' : _sec(ms),
      valueColor: color,
      detail: ms == null
          ? LocaleKeys.healthStartupNotMeasured.tr
          : LocaleKeys.healthStartupDetail.tr,
    );
  }

  Widget _stallRow(UiStallDetector s) {
    final last = s.stalls.isEmpty ? null : s.stalls.last;
    return _HealthRow(
      icon: Icons.hourglass_bottom_rounded,
      title: LocaleKeys.healthStallsTitle.tr,
      value: s.total == 0
          ? LocaleKeys.healthNone.tr
          : LocaleKeys.healthTimes.trWith({'count': s.total}),
      valueColor: s.total == 0
          ? MonitorColors.statusSuccess
          : MonitorColors.statusError,
      detail: last == null
          ? LocaleKeys.healthStallsDetail.trWith({
              'ms': UiStallDetector.thresholdMs,
            })
          : '${LocaleKeys.healthLongest.trWith({'value': _sec(s.maxMs)})} · '
                '${LocaleKeys.healthLatestAt.trWith({'value': _sec(last.durationMs), 'time': _clock(last.at)})} · '
                '${MonitorController.formatRouteName(last.screen)}',
    );
  }

  Widget _duplicateRow(DuplicateApiDetector d) {
    final top = d.topEndpoints.take(2).map((e) => '${e.key} ×${e.value}');
    return _HealthRow(
      icon: Icons.copy_all_rounded,
      title: LocaleKeys.healthDuplicatesTitle.tr,
      value: d.total == 0
          ? LocaleKeys.healthNone.tr
          : LocaleKeys.healthTimes.trWith({'count': d.total}),
      valueColor: d.total == 0
          ? MonitorColors.statusSuccess
          : MonitorColors.statusSlow,
      detail: d.total == 0
          ? LocaleKeys.healthDuplicatesDetail.trWith({
              'seconds': DuplicateApiDetector.window.inSeconds,
            })
          : top.join(' · '),
    );
  }

  /// Nhiệt máy: mức hiện tại; đã từng nóng thì ghi lúc nào, ở màn nào và
  /// nhắc FPS thấp có thể do hệ điều hành hạ xung.
  Widget _thermalRow(ThermalTracker t) {
    final firstHot = t.firstHotAt;
    final String detail;
    if (t.isSimulator) {
      detail = LocaleKeys.thermalSimulator.tr;
    } else if (firstHot != null) {
      detail =
          '${LocaleKeys.thermalFirstHot.trWith({'time': _clock(firstHot), 'screen': t.firstHotScreen ?? '—'})}'
          ' · ${LocaleKeys.thermalThrottleNote.tr}';
    } else {
      detail = LocaleKeys.thermalDetail.tr;
    }
    return _HealthRow(
      icon: Icons.thermostat_rounded,
      title: LocaleKeys.thermalTitle.tr,
      value: t.isSimulator ? '—' : thermalSummary(t),
      valueColor: t.isSimulator ? null : t.level.color,
      detail: detail,
    );
  }

  Widget _leakRow(RamLeakTracker r) {
    final suspects = r.suspects;
    final s = suspects.isEmpty ? null : suspects.first;
    return _HealthRow(
      icon: Icons.memory_rounded,
      title: LocaleKeys.healthLeaksTitle.tr,
      value: s == null
          ? LocaleKeys.healthNone.tr
          : LocaleKeys.healthScreens.trWith({'count': suspects.length}),
      valueColor: s == null
          ? MonitorColors.statusSuccess
          : MonitorColors.statusError,
      detail: s == null
          ? LocaleKeys.healthLeaksDetail.tr
          : '${MonitorController.formatRouteName(s.screen)}: '
                '${LocaleKeys.healthLeakGrowth.trWith({'mb': s.growthMb.toStringAsFixed(0), 'visits': s.visits})}',
    );
  }
}

class _HealthRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final Color? valueColor;
  final String detail;

  const _HealthRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.detail,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final tint = valueColor ?? MonitorColors.accent;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 17, color: tint),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BodyText(
                  title,
                  15,
                  color: MonitorColors.primaryText,
                  weight: FontWeight.w600,
                ),
                const SizedBox(height: 1),
                BodyText(detail, 12.5, color: MonitorColors.secondaryText),
              ],
            ),
          ),
          const SizedBox(width: 8),
          BodyText(
            value,
            15,
            color: valueColor ?? MonitorColors.secondaryText,
            weight: FontWeight.w600,
          ),
        ],
      ),
    );
  }
}
