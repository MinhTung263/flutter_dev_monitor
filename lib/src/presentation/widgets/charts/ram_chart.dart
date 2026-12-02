import 'package:flutter/material.dart';

import '../../../core/l10n/monitor_strings.dart';
import '../../controllers/monitor_controller.dart';
import '../../theme/monitor_theme.dart';
import '../dashboard/hardware_grid.dart' show fmtMb;
import 'line_chart.dart';
import '../common/monitor_text.dart';

/// Biểu đồ RAM kiểu iOS: số hiện tại lớn, hàng chỉ số chữ, biểu đồ đường.
class RamChartWidget extends StatelessWidget {
  final List<double> history;
  final double totalRam;

  const RamChartWidget({
    super.key,
    required this.history,
    required this.totalRam,
  });

  /// Bước lưới "đẹp" (10/20/25/50/100… MB) cho khoảng [lo, hi].
  static double _niceStep(double span) {
    const bases = [1.0, 2.0, 2.5, 5.0];
    var mag = 1.0;
    while (mag * 10 <= span) {
      mag *= 10;
    }
    for (final b in bases) {
      if (span / (b * mag) <= 4) return b * mag;
    }
    return 10 * mag;
  }

  @override
  Widget build(BuildContext context) {
    if (history.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: BodyText(
            LocaleKeys.chartNoRamData.tr,
            13,
            color: MonitorColors.secondaryText,
          ),
        ),
      );
    }

    final ctrl = MonitorController.instance;
    final maxVal = history.reduce((a, b) => a > b ? a : b);
    final minVal = history.reduce((a, b) => a < b ? a : b);
    final avgVal = history.reduce((a, b) => a + b) / history.length;
    final curVal = history.last;
    // Thang tự co theo khoảng dao động thực (như biểu đồ iOS): RAM thường
    // dao động hẹp quanh vài trăm MB — vẽ từ 0 thì đường nằm phẳng.
    final pad = ((maxVal - minVal) * 0.3).clamp(8.0, double.infinity);
    final step = _niceStep((maxVal - minVal) + 2 * pad);
    final lo = ((minVal - pad) / step).floor() * step;
    final hi = ((maxVal + pad) / step).ceil() * step;
    final chartMin = lo < 0 ? 0.0 : lo;
    final chartMax = hi <= chartMin ? chartMin + step : hi;
    final isHigh = totalRam > 0 && maxVal > totalRam * 0.8;
    final usage = totalRam > 0 ? curVal / totalRam * 100 : null;
    final totalLabel = ctrl.ramIsAppLimit
        ? LocaleKeys.chartAppLimit.tr
        : (ctrl.isSimulator
              ? LocaleKeys.chartMacRam.tr
              : LocaleKeys.chartDeviceRam.tr);

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 4, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ChartHeadline(
            label: LocaleKeys.chartRamInUse.tr,
            value: fmtMb(curVal).split(' ').first,
            unit: fmtMb(curVal).split(' ').last,
            trailing: LocaleKeys.chartSampleCount.trWith({
              'count': history.length,
            }),
            valueColor: isHigh ? MonitorColors.statusError : null,
          ),
          const SizedBox(height: 10),
          MonitorLineChart(
            values: history,
            maxY: chartMax,
            minY: chartMin,
            gridValues: [chartMin, (chartMin + chartMax) / 2, chartMax],
            axisLabel: (v) => fmtMb(v).replaceAll(' ', ''),
            color: isHigh ? MonitorColors.statusError : MonitorColors.accent,
            isBad: totalRam > 0 ? (v) => v > totalRam * 0.8 : null,
            valueLabel: fmtMb,
          ),
          const SizedBox(height: 12),
          ChartStatRow(
            stats: [
              (LocaleKeys.chartAverage.tr, fmtMb(avgVal), null),
              (LocaleKeys.chartMin.tr, fmtMb(minVal), null),
              (
                LocaleKeys.chartMax.tr,
                fmtMb(maxVal),
                isHigh ? MonitorColors.statusError : null,
              ),
            ],
          ),
          if (totalRam > 0) ...[
            const SizedBox(height: 10),
            ChartStatRow(
              stats: [
                (
                  LocaleKeys.chartUsage.tr,
                  '${usage!.toStringAsFixed(1)}%',
                  isHigh ? MonitorColors.statusError : null,
                ),
                (totalLabel, fmtMb(totalRam), null),
                ('', '', null),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
