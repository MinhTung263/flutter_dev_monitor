import 'package:flutter/material.dart';

import '../../controllers/monitor_controller.dart';
import '../../theme/monitor_theme.dart';
import '../common/glass.dart';

/// Tay cầm khi HUD được ghim vào mép màn hình — viên kính dọc kiểu iOS 26
/// (không blur để không tốn GPU trên app chính), có thanh nắm và chấm trạng
/// thái: đỏ khi có lỗi chưa xem, còn lại theo FPS (xanh / cam / đỏ).
/// Kích thước giữ 18×48 như cũ (logic kéo / thả dựa vào kích thước này).
class FpsOverlayTuckedHandle extends StatelessWidget {
  final bool tuckedLeft;

  const FpsOverlayTuckedHandle({super.key, required this.tuckedLeft});

  @override
  Widget build(BuildContext context) {
    final radius = tuckedLeft
        ? const BorderRadius.horizontal(right: Radius.circular(12))
        : const BorderRadius.horizontal(left: Radius.circular(12));

    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: Listenable.merge([
          MonitorController.instance,
          MonitorColors.isDarkNotifier,
        ]),
        builder: (context, _) {
          final ctrl = MonitorController.instance;
          final target = ctrl.frameRateMeter.targetHz;
          final fps = ctrl.currentFps;
          final hasError =
              (ctrl.globalApiErrorCount + ctrl.flutterErrorCount) > 0 &&
              !ctrl.alertsDismissed;
          final dot = hasError
              ? MonitorColors.statusError
              : ctrl.isIdle || fps >= target * 0.9
              ? MonitorColors.statusSuccess
              : fps >= target * 0.6
              ? MonitorColors.statusSlow
              : MonitorColors.statusError;

          return SizedBox(
            width: 18,
            height: 48,
            child: GlassSurface(
              blur: false,
              borderRadius: radius,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: dot,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: 3.5,
                    height: 16,
                    decoration: BoxDecoration(
                      color: MonitorColors.tertiaryText,
                      borderRadius: BorderRadius.circular(2),
                    ),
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
