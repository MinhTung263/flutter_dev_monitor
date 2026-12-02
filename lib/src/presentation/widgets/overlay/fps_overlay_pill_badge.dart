import 'dart:io' show Platform;

import 'package:flutter/material.dart';

import '../../../core/l10n/monitor_strings.dart';
import '../../controllers/monitor_controller.dart';
import '../../theme/monitor_theme.dart';
import '../common/glass.dart';
import '../common/monitor_text.dart';

/// Viên HUD thu gọn (120 px) — kiểu iOS 26:
/// máy · OS; FPS (màu theo mức, "nghỉ" khi màn đứng yên) + giật của màn
/// đang mở (số giật nặng màu đỏ); API mở · thao tác; RAM dùng / giới hạn ·
/// độ trễ mạng. Chấm đỏ/cam góc trên khi có lỗi / API chậm chưa xem.
class FpsOverlayPillBadge extends StatelessWidget {
  const FpsOverlayPillBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Material(
        type: MaterialType.transparency,
        child: ListenableBuilder(
          listenable: Listenable.merge([
            MonitorController.instance,
            MonitorColors.isDarkNotifier,
          ]),
          builder: (context, _) {
            final ctrl = MonitorController.instance;
            final target = ctrl.frameRateMeter.targetHz;
            final fps = ctrl.currentFps;
            final isIdle = ctrl.isIdle;
            final fpsColor = isIdle
                ? MonitorColors.secondaryText
                : fps >= target * 0.9
                ? MonitorColors.statusSuccess
                : fps >= target * 0.6
                ? MonitorColors.statusSlow
                : MonitorColors.statusError;

            final totalErr = ctrl.globalApiErrorCount + ctrl.flutterErrorCount;
            final hasSlow = ctrl.globalSlowApiCount > 0;
            final stalls = ctrl.health.stalls.total;
            final dups = ctrl.health.duplicates.total;
            final showAlert =
                (totalErr > 0 || hasSlow || stalls > 0 || dups > 0) &&
                !ctrl.alertsDismissed;
            final alertColor = totalErr > 0 || stalls > 0
                ? MonitorColors.statusError
                : MonitorColors.statusSlow;
            // Giật của MÀN ĐANG MỞ — cùng phạm vi với dòng API bên dưới.
            final jank = ctrl.currentScreenJank;
            final ping = ctrl.currentPingMs;
            final rawModel = ctrl.deviceModel.isNotEmpty
                ? ctrl.deviceModel
                : (Platform.isIOS ? 'iPhone' : 'Android');
            final deviceLine = compactDeviceLine(rawModel);
            // Máy ảo: "tổng RAM" là RAM của máy Mac, không phải giới hạn của
            // app → chỉ hiện phần app đang dùng.
            final isSimulator = rawModel.contains('(Simulator)');
            final ramText = ctrl.totalRam > 0 && !isSimulator
                ? '${_short(ctrl.currentRam)} / ${_short(ctrl.totalRam)}'
                : _short(ctrl.currentRam);
            final pingColor = ping == null
                ? MonitorColors.secondaryText
                : ping < 50
                ? MonitorColors.statusSuccess
                : ping < 150
                ? MonitorColors.statusSlow
                : MonitorColors.statusError;

            return Stack(
              clipBehavior: Clip.none,
              children: [
                // Chỉ cố định chiều rộng; chiều cao co theo nội dung để không
                // tràn khi cỡ chữ hệ thống lớn hơn. Mỗi dòng tự thu nhỏ cho
                // vừa — không bao giờ cắt thành "…".
                SizedBox(
                  width: OverlayLayout.pillW,
                  child: GlassSurface(
                    blur: false,
                    borderRadius: BorderRadius.circular(14),
                    padding: const EdgeInsets.fromLTRB(8, 4, 7, 5),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Máy · OS
                        _Fit(
                          child: BodyText(
                            deviceLine,
                            8.5,
                            color: MonitorColors.tertiaryText,
                            maxLines: 1,
                          ),
                        ),
                        // FPS (hoặc "nghỉ" khi màn đứng yên, không vẽ khung
                        // nào) · giật của màn này (số nặng màu đỏ)
                        _Fit(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              BodyText(
                                isIdle ? '—' : fps.toStringAsFixed(0),
                                16,
                                color: fpsColor,
                                weight: FontWeight.w700,
                              ),
                              const SizedBox(width: 2),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: BodyText(
                                  isIdle
                                      ? 'FPS ${LocaleKeys.pillIdle.tr}'
                                      : 'FPS',
                                  8.5,
                                  color: MonitorColors.secondaryText,
                                  weight: FontWeight.w600,
                                ),
                              ),
                              if (jank.jank > 0) ...[
                                const SizedBox(width: 8),
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 2),
                                  child: Text.rich(
                                    TextSpan(
                                      style: MonitorTextStyle.body(
                                        9,
                                        color: MonitorColors.statusSlow,
                                        weight: FontWeight.w600,
                                      ),
                                      children: [
                                        TextSpan(
                                          text: LocaleKeys.pillJank.trWith({
                                            'count': jank.jank,
                                          }),
                                        ),
                                        if (jank.bigJank > 0)
                                          TextSpan(
                                            text: '·${jank.bigJank}',
                                            style: TextStyle(
                                              color: MonitorColors.statusError,
                                            ),
                                          ),
                                      ],
                                    ),
                                    textScaler: TextScaler.noScaling,
                                    maxLines: 1,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        // API của màn này: lúc mở · khi thao tác
                        _PillLine(
                          spans: [
                            _label('API '),
                            TextSpan(
                              text: LocaleKeys.pillApi.trWith({
                                'load': ctrl.initApiCount,
                                'action': ctrl.refreshApiCount,
                              }),
                            ),
                          ],
                        ),
                        // RAM app đang dùng / giới hạn · độ trễ mạng
                        _PillLine(
                          spans: [
                            _label('RAM '),
                            TextSpan(text: ramText),
                            _label('  ${LocaleKeys.pillPing.tr} '),
                            TextSpan(
                              text: ping == null ? '—' : '${ping}ms',
                              style: TextStyle(color: pingColor),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (showAlert)
                  Positioned(
                    top: -3,
                    right: -3,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 18,
                        minHeight: 18,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        color: alertColor,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: MonitorColors.surface,
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: BodyText(
                        '${totalErr > 0 ? totalErr : (stalls > 0 ? stalls : (hasSlow ? ctrl.globalSlowApiCount : dups))}',
                        10,
                        color: Colors.white,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Dòng "máy · OS" gọn cho viên HUD 120px:
/// "iPad Pro 13-inch (M5) (Simulator) • iOS 26.1" → "iPad Pro 13″ M5 · Sim 26.1"
/// "Galaxy S24 Ultra (SM-S928B) • Android 15"    → "Galaxy S24 Ultra · 15".
@visibleForTesting
String compactDeviceLine(String raw) {
  final parts = raw.split(' • ');
  var name = parts.first.trim();
  var os = parts.length > 1
      ? parts.last.replaceAll('iOS ', '').replaceAll('Android ', '').trim()
      : '';
  final isSim = name.contains('(Simulator)');
  name = name.replaceAll('(Simulator)', '');
  name = name
      .replaceAllMapped(RegExp(r'(\d+(?:\.\d+)?)-inch'), (m) => '${m[1]}″')
      .replaceAll(RegExp(r'\s*\(\d+(?:st|nd|rd|th) generation\)'), '')
      // Mã model kiểu Android "(SM-S928B)" / "iPhone (iPhone19,1)": bỏ khi đã
      // có tên; ngoặc ngắn có nghĩa như "(M5)" thì giữ, bỏ dấu ngoặc.
      .replaceAllMapped(RegExp(r'\s*\(([^)]*)\)'), (m) {
        final inner = m[1]!.trim();
        final isCode =
            inner.contains('-') ||
            inner.contains(',') ||
            inner.contains('_') ||
            inner.length > 6;
        return isCode ? '' : ' $inner';
      })
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (name.isEmpty) name = parts.first.trim();
  if (isSim) {
    final sim = LocaleKeys.deviceSimulator.tr;
    os = os.isEmpty ? sim : '$sim $os';
  }
  return os.isEmpty ? name : '$name · $os';
}

/// Không cắt "…": dòng dài hơn chỗ trống thì thu nhỏ chữ cho vừa.
class _Fit extends StatelessWidget {
  final Widget child;
  const _Fit({required this.child});

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: child,
  );
}

/// "455M" / "2.9G" — dạng rất gọn cho viên HUD (như bản cũ).
String _short(double mb) {
  if (mb >= 1024) {
    final g = mb / 1024;
    return '${g >= 10 ? g.toStringAsFixed(0) : g.toStringAsFixed(1)}G';
  }
  return '${mb.toStringAsFixed(0)}M';
}

TextSpan _label(String text) => TextSpan(
  text: text,
  style: TextStyle(
    color: MonitorColors.tertiaryText,
    fontWeight: FontWeight.w600,
  ),
);

/// Một dòng chữ nhỏ trong viên HUD.
class _PillLine extends StatelessWidget {
  final List<InlineSpan> spans;
  const _PillLine({required this.spans});

  @override
  Widget build(BuildContext context) {
    return _Fit(
      child: Text.rich(
        TextSpan(
          style: MonitorTextStyle.body(
            9.5,
            color: MonitorColors.primaryText,
            weight: FontWeight.w500,
          ),
          children: spans,
        ),
        textScaler: TextScaler.noScaling,
        maxLines: 1,
      ),
    );
  }
}
