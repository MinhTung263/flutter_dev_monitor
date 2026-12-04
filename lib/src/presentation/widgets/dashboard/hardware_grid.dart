import 'package:flutter/material.dart';

import '../../../core/constants/monitor_constants.dart';
import '../../../core/l10n/monitor_strings.dart';
import '../../controllers/monitor_controller.dart';
import '../../theme/monitor_theme.dart';
import '../common/monitor_text.dart';
import '../../../domain/services/thermal_tracker.dart';
import 'thermal_style.dart';

/// "1.2 GB" / "475 MB" — đổi đơn vị theo độ lớn, giống Cài đặt của iOS.
String fmtMb(double mb) {
  if (mb >= 1024) {
    final gb = mb / 1024;
    return '${gb >= 100 ? gb.toStringAsFixed(0) : gb.toStringAsFixed(1)} GB';
  }
  if (mb >= 10) return '${mb.toStringAsFixed(0)} MB';
  return '${mb.toStringAsFixed(1)} MB';
}

String fmtGb(double gb) =>
    gb >= 100 ? '${gb.toStringAsFixed(0)} GB' : '${gb.toStringAsFixed(1)} GB';

/// Ba chỉ số thiết bị: RAM app, dung lượng app, cache ảnh.
///
/// * RAM: RAM app đang chiếm so với RAM thật của cả máy (% chiếm), kèm RAM
///   máy còn trống; iOS máy thật thêm GIỚI HẠN hệ điều hành cấp cho app
///   (vượt là bị kill) — thanh chuyển cam / đỏ khi gần giới hạn đó.
/// * Lưu trữ: dung lượng app chiếm; thanh tiến độ là mức đầy của bộ nhớ máy
///   (đỏ khi gần đầy) — trước đây so với mốc cố định 2 GB nên hay đỏ oan.
/// * Ảnh: cache ảnh của Flutter so với giới hạn `imageCache.maximumSizeBytes`.
class MonitorHardwareGrid extends StatelessWidget {
  final String currentScreen;
  const MonitorHardwareGrid({super.key, required this.currentScreen});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: MonitorController.instance,
      builder: (context, _) {
        final ctrl = MonitorController.instance;
        final samples = currentScreen == MonitorConstants.allScreensKey
            ? ctrl.globalRamHistory
            : ctrl.ramHistoryMap[currentScreen] ?? [];
        final ramUsed = samples.isNotEmpty ? samples.last : ctrl.currentRam;
        final deviceRam = ctrl.deviceRam;
        final ramRatio = deviceRam > 0 ? ramUsed / deviceRam : 0.0;
        final ramSub = deviceRam <= 0
            ? '—'
            : (ctrl.isSimulator
                      ? LocaleKeys.hwRamShareOfMac
                      : LocaleKeys.hwRamShareOfDevice)
                  .trWith({
                    'percent': _percent(ramRatio),
                    'value': fmtMb(deviceRam),
                  });
        // Gần giới hạn app (iOS máy thật) mới là nguy cơ bị kill.
        final limitRatio = ctrl.ramIsAppLimit && ctrl.totalRam > 0
            ? ramUsed / ctrl.totalRam
            : null;
        final ramNotes = [
          if (ctrl.deviceRamFree >= 0)
            LocaleKeys.hwRamDeviceFree.trWith({
              'value': fmtMb(ctrl.deviceRamFree),
            }),
          if (ctrl.ramIsAppLimit && ctrl.totalRam > 0)
            LocaleKeys.hwRamAppLimit.trWith({'value': fmtMb(ctrl.totalRam)}),
          // RAM hiển thị là của app — đã trừ phần monitor đang giữ.
          if (ctrl.monitorRam >= 0.05)
            LocaleKeys.hwExcludesMonitor.trWith({
              'value': fmtMb(ctrl.monitorRam),
            }),
        ];

        final totalDisk = ctrl.totalDisk;
        final freeDisk = ctrl.freeDisk;
        final diskRatio = totalDisk > 0
            ? 1 - (freeDisk / totalDisk).clamp(0.0, 1.0)
            : 0.0;
        final diskSub = totalDisk > 0
            ? LocaleKeys.hwDeviceFree.trWith({'value': fmtGb(freeDisk)})
            : '—';

        final imgMb = ctrl.imageCacheMb;
        final imgMaxMb = ctrl.imageCacheMaxMb > 0
            ? ctrl.imageCacheMaxMb
            : 100.0;

        final grid = IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Stat(
                label: LocaleKeys.hwRamApp.tr,
                value: fmtMb(ramUsed),
                sub: ramSub,
                ratio: ramRatio,
                warnAt: 0.5,
                warnRatio: limitRatio,
                note: ramNotes.isEmpty ? null : ramNotes.join('\n'),
              ),
              const _Divider(),
              _Stat(
                label: LocaleKeys.hwAppStorage.tr,
                value: fmtMb(ctrl.appDiskUsed),
                sub: diskSub,
                ratio: diskRatio,
                warnAt: 0.9,
              ),
              const _Divider(),
              _Stat(
                label: LocaleKeys.hwImageCache.tr,
                value: fmtMb(imgMb),
                sub:
                    '/ ${fmtMb(imgMaxMb)} · '
                    '${LocaleKeys.hwImageCount.trWith({'count': ctrl.imageCacheCount})}',
                ratio: imgMb / imgMaxMb,
                warnAt: 0.9,
              ),
            ],
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            grid,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(height: 0.5, color: MonitorColors.divider),
            ),
            _ThermalLine(thermal: ctrl.health.thermal),
          ],
        );
      },
    );
  }
}

/// Dòng "Nhiệt máy": mức nóng hiện tại (+ °C pin trên Android) và màn nóng
/// nhất trong phiên.
class _ThermalLine extends StatelessWidget {
  final ThermalTracker thermal;
  const _ThermalLine({required this.thermal});

  @override
  Widget build(BuildContext context) {
    final t = thermal;
    final color = t.isSimulator ? MonitorColors.tertiaryText : t.level.color;
    final hottest = t.isSimulator ? null : t.hottestScreen;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.thermostat_rounded, size: 18, color: color),
          const SizedBox(width: 6),
          BodyText(
            LocaleKeys.thermalTitle.tr,
            13,
            color: MonitorColors.secondaryText,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                BodyText(
                  thermalSummary(t),
                  13,
                  color: t.isSimulator ? MonitorColors.tertiaryText : color,
                  weight: FontWeight.w600,
                  textAlign: TextAlign.end,
                ),
                if (hottest != null)
                  BodyText(
                    LocaleKeys.thermalHottest.trWith({
                      'screen': hottest.key,
                      'level': hottest.value.label,
                    }),
                    11,
                    color: MonitorColors.tertiaryText,
                    textAlign: TextAlign.end,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "7" / "0.4" — phần trăm gọn, không hiện "0" khi app chiếm rất ít.
String _percent(double ratio) {
  final p = ratio * 100;
  if (p >= 1) return p.toStringAsFixed(0);
  return p <= 0 ? '0' : p.toStringAsFixed(1);
}

class _Divider extends StatelessWidget {
  const _Divider();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Container(width: 0.5, color: MonitorColors.divider),
  );
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final double ratio;
  final double warnAt;

  /// Dòng ghi chú phụ (vd. RAM đã trừ phần của monitor).
  final String? note;

  /// Tỉ lệ quyết định màu cảnh báo, khi khác [ratio] (vd. RAM so với giới
  /// hạn của app trong khi thanh vẽ phần chiếm của cả máy).
  final double? warnRatio;

  const _Stat({
    this.note,
    this.warnRatio,
    required this.label,
    required this.value,
    required this.sub,
    required this.ratio,
    required this.warnAt,
  });

  @override
  Widget build(BuildContext context) {
    final r = ratio.clamp(0.0, 1.0).toDouble();
    final w = warnRatio ?? r;
    final warnLevel = warnRatio == null ? warnAt : 0.7;
    final barColor = w >= warnLevel
        ? (w >= (warnLevel + 1) / 2
              ? MonitorColors.statusError
              : MonitorColors.statusSlow)
        : MonitorColors.accent;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            BodyText(label, 12, color: MonitorColors.secondaryText),
            const SizedBox(height: 2),
            BodyText(
              value,
              20,
              color: MonitorColors.primaryText,
              weight: FontWeight.w600,
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: r,
                minHeight: 5,
                backgroundColor: MonitorColors.dropdownBg,
                valueColor: AlwaysStoppedAnimation<Color>(barColor),
              ),
            ),
            const SizedBox(height: 6),
            BodyText(sub, 11, color: MonitorColors.secondaryText),
            if (note != null) ...[
              const SizedBox(height: 2),
              BodyText(note!, 10.5, color: MonitorColors.tertiaryText),
            ],
          ],
        ),
      ),
    );
  }
}
