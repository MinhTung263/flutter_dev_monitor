import 'package:flutter/material.dart';

import '../../controllers/monitor_controller.dart';
import '../../../core/constants/monitor_filter_keys.dart';
import '../../../core/l10n/monitor_strings.dart';
import '../../theme/monitor_theme.dart';
import '../common/monitor_text.dart';

class MonitorMetricsBar extends StatelessWidget {
  final String screen;
  final String? activeFilter;
  final ValueChanged<String>? onFilterChanged;

  const MonitorMetricsBar({
    super.key,
    required this.screen,
    this.activeFilter,
    this.onFilterChanged,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: MonitorController.instance,
      builder: (context, _) {
        final ctrl = MonitorController.instance;
        final stats = ctrl.screenStats(screen);
        // Giật của màn đang chọn ("Tất cả" = cả phiên).
        final jank = ctrl.jankFor(screen);

        _Cell filterCell({
          required String label,
          required int count,
          required int ms,
          required String key,
        }) {
          final active = activeFilter == key;
          // Số API đặt cạnh nhãn ("INIT · 2") để ô hẹp vẫn đủ chỗ cho số giờ.
          return _Cell(
            label: count == 0 ? label : '$label · $count',
            value: count == 0 ? '--' : fmtDuration(ms),
            active: active,
            onTap: onFilterChanged == null
                ? null
                : () => onFilterChanged!(
                    active ? MonitorFilterKeys.defaultFilter : key,
                  ),
          );
        }

        final footer = stats.openCount == 0
            ? null
            : [
                LocaleKeys.loadTotalLine.trWith({
                  'ms': fmtDuration(stats.openMs),
                  'count': stats.openCount,
                }),
                if (stats.inferredCount > 0)
                  LocaleKeys.loadInferredCount.trWith({
                    'count': stats.inferredCount,
                  }),
                if (stats.visitCount > 1)
                  LocaleKeys.loadVisitSuffix.trWith({
                    'number': stats.visitCount,
                  }),
              ].join(' · ');

        // Hàng 4 ô: Init · Ready · Thao tác (bấm để lọc danh sách API) ·
        // Jank. Chữ tự thu nhỏ cho vừa — không bao giờ cắt thành "…".
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          decoration: BoxDecoration(
            color: MonitorColors.surface,
            borderRadius: BorderRadius.circular(24),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      filterCell(
                        label: LocaleKeys.triggerInit.tr,
                        count: stats.initCount,
                        ms: stats.initMs,
                        key: MonitorFilterKeys.init,
                      ),
                      const _VDivider(),
                      filterCell(
                        label: LocaleKeys.triggerReady.tr,
                        count: stats.readyCount,
                        ms: stats.readyMs,
                        key: MonitorFilterKeys.ready,
                      ),
                      const _VDivider(),
                      filterCell(
                        label: stats.actionCycles > 1
                            ? '${LocaleKeys.triggerAction.tr} #${stats.actionCycles}'
                            : LocaleKeys.triggerAction.tr,
                        count: stats.actionCount,
                        ms: stats.actionMs,
                        key: MonitorFilterKeys.interaction,
                      ),
                      const _VDivider(),
                      _Cell(
                        label: jank.stutterRate > 0
                            ? '${LocaleKeys.overlayJankLabel.tr} · ${jank.stutterRate.toStringAsFixed(0)}%'
                            : LocaleKeys.overlayJankLabel.tr,
                        value: jank.bigJank > 0
                            ? '${jank.jank} (!${jank.bigJank})'
                            : '${jank.jank}',
                        valueColor: jank.bigJank > 0
                            ? MonitorColors.statusError
                            : (jank.jank > 0 ? MonitorColors.statusSlow : null),
                      ),
                    ],
                  ),
                ),
                Container(height: 0.5, color: MonitorColors.divider),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (footer != null) ...[
                        BodyText(
                          footer,
                          12,
                          color: MonitorColors.primaryText,
                          weight: FontWeight.w500,
                        ),
                        const SizedBox(height: 2),
                      ],
                      BodyText(
                        LocaleKeys.loadTimingHint.tr,
                        11,
                        color: MonitorColors.secondaryText,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _VDivider extends StatelessWidget {
  const _VDivider();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Container(width: 0.5, color: MonitorColors.divider),
  );
}

class _Cell extends StatelessWidget {
  final String label;
  final String value;

  final Color? valueColor;
  final bool active;
  final VoidCallback? onTap;

  const _Cell({
    required this.label,
    required this.value,
    this.valueColor,
    this.active = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = MonitorColors.accent;
    // FittedBox(scaleDown): chữ dài / số lớn thu nhỏ cho vừa ô thay vì "…".
    Widget fit(Widget child) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: child,
    );
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          color: active ? accent.withValues(alpha: 0.08) : null,
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              fit(
                BodyText(
                  label,
                  12,
                  color: active ? accent : MonitorColors.secondaryText,
                  maxLines: 1,
                ),
              ),
              const SizedBox(height: 2),
              fit(
                BodyText(
                  value,
                  20,
                  color: valueColor ?? MonitorColors.primaryText,
                  weight: FontWeight.w600,
                  maxLines: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
