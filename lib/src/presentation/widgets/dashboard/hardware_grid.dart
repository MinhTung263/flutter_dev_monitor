import 'package:flutter/material.dart';

import '../../../core/constants/monitor_constants.dart';
import '../../../core/l10n/monitor_strings.dart';
import '../../controllers/monitor_controller.dart';
import '../../theme/monitor_theme.dart';
import '../common/monitor_text.dart';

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
/// * RAM: iOS máy thật so với GIỚI HẠN của app (vượt là bị hệ điều hành kill);
///   Android / simulator so với RAM cả máy.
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
        final ramTotal = ctrl.totalRam;
        final ramRatio = ramTotal > 0 ? ramUsed / ramTotal : 0.0;
        final ramSub = ramTotal <= 0
            ? '—'
            : ctrl.ramIsAppLimit
            ? LocaleKeys.hwRamLimit.trWith({'value': fmtMb(ramTotal)})
            : (ctrl.isSimulator ? LocaleKeys.hwRamMac : LocaleKeys.hwRamDevice)
                  .trWith({'value': fmtMb(ramTotal)});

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

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Stat(
                label: 'RAM',
                value: fmtMb(ramUsed),
                sub: ramSub,
                ratio: ramRatio,
                warnAt: ctrl.ramIsAppLimit ? 0.7 : 0.85,
                // RAM hiển thị là của app — đã trừ phần monitor đang giữ.
                note: ctrl.monitorRam >= 0.05
                    ? LocaleKeys.hwExcludesMonitor.trWith({
                        'value': fmtMb(ctrl.monitorRam),
                      })
                    : null,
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
      },
    );
  }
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

  const _Stat({
    this.note,
    required this.label,
    required this.value,
    required this.sub,
    required this.ratio,
    required this.warnAt,
  });

  @override
  Widget build(BuildContext context) {
    final r = ratio.clamp(0.0, 1.0).toDouble();
    final barColor = r >= warnAt
        ? (r >= (warnAt + 1) / 2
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
