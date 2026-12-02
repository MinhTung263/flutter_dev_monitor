import 'package:flutter/material.dart';

import '../../../core/l10n/monitor_strings.dart';
import '../../controllers/monitor_controller.dart';
import '../../theme/monitor_theme.dart';
import 'line_chart.dart';
import '../common/monitor_text.dart';

/// Biểu đồ FPS kiểu iOS: số trung bình lớn, biểu đồ đường có vạch mục tiêu
/// (60/120 Hz) nét đứt, hàng chỉ số chữ.
class FpsChartWidget extends StatelessWidget {
  final List<double> history;

  const FpsChartWidget({super.key, required this.history});

  @override
  Widget build(BuildContext context) {
    final h = history;
    if (h.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: BodyText(
            LocaleKeys.chartNoFpsData.tr,
            13,
            color: MonitorColors.secondaryText,
          ),
        ),
      );
    }
    final target = MonitorController.instance.frameRateMeter.targetHz;
    final maxVal = h.reduce((a, b) => a > b ? a : b);
    final minVal = h.reduce((a, b) => a < b ? a : b);
    final avgVal = h.reduce((a, b) => a + b) / h.length;
    final ceil = (maxVal > 65 || target > 65) ? 120.0 : 60.0;
    Color level(double v) => v >= target * 0.9
        ? MonitorColors.statusSuccess
        : v >= target * 0.6
        ? MonitorColors.statusSlow
        : MonitorColors.statusError;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 4, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ChartHeadline(
            label: LocaleKeys.chartAverageFps.tr,
            value: avgVal.toStringAsFixed(0),
            unit: 'FPS',
            trailing:
                '${LocaleKeys.chartTargetHz.trWith({'hz': target.toStringAsFixed(0)})} · '
                '${LocaleKeys.chartSampleCount.trWith({'count': h.length})}',
            valueColor: level(avgVal),
          ),
          const SizedBox(height: 10),
          MonitorLineChart(
            values: h,
            maxY: ceil,
            gridValues: ceil == 120 ? [0, 60, 120] : [0, 30, 60],
            axisLabel: (v) => v.toStringAsFixed(0),
            color: MonitorColors.accent,
            referenceY: target,
            isBad: (v) => v < target * 0.6,
            valueLabel: (v) => '${v.toStringAsFixed(0)} FPS',
          ),
          const SizedBox(height: 12),
          ChartStatRow(
            stats: [
              (LocaleKeys.chartAverage.tr, avgVal.toStringAsFixed(1), null),
              (
                LocaleKeys.chartMin.tr,
                minVal.toStringAsFixed(1),
                minVal < target * 0.6 ? MonitorColors.statusError : null,
              ),
              (LocaleKeys.chartMax.tr, maxVal.toStringAsFixed(1), null),
            ],
          ),
        ],
      ),
    );
  }
}
