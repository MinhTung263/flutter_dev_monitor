import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/monitor_theme.dart';
import 'glass.dart';
import 'monitor_text.dart';
import 'monitor_theme_scope.dart';

/// Hộp xác nhận kiểu UIAlertController (iOS): tiêu đề đậm, nội dung nhỏ ở
/// giữa, hai nút chia đôi bằng đường kẻ mảnh; nút xoá màu đỏ.
/// Trả về `true` khi xác nhận, `false` khi huỷ.
class MonitorConfirmDialog extends StatelessWidget {
  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;

  /// Giữ để tương thích API cũ — kiểu iOS không dùng icon/badge.
  final IconData? icon;
  final bool isDestructive;
  final String? badgeLabel;

  const MonitorConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    this.icon,
    this.isDestructive = true,
    this.badgeLabel,
  });

  @override
  Widget build(BuildContext context) {
    return MonitorThemeScope(
      child: Builder(
        builder: (context) {
          final confirmColor = isDestructive
              ? MonitorColors.statusError
              : MonitorColors.accent;
          return Center(
            child: Material(
              type: MaterialType.transparency,
              child: SizedBox(
                width: 290,
                child: GlassSurface(
                  borderRadius: BorderRadius.circular(Glass.cardRadius),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                        child: Column(
                          children: [
                            BodyText(
                              title,
                              17,
                              color: MonitorColors.primaryText,
                              weight: FontWeight.w600,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            BodyText(
                              message,
                              13,
                              color: MonitorColors.secondaryText,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                      Container(height: 0.5, color: MonitorColors.border),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _AlertButton(
                              label: cancelLabel,
                              color: MonitorColors.accent,
                              onTap: () => Navigator.of(context).pop(false),
                            ),
                            Container(width: 0.5, color: MonitorColors.border),
                            _AlertButton(
                              label: confirmLabel,
                              color: confirmColor,
                              bold: true,
                              onTap: () {
                                HapticFeedback.mediumImpact();
                                Navigator.of(context).pop(true);
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AlertButton extends StatelessWidget {
  final String label;
  final Color color;
  final bool bold;
  final VoidCallback onTap;

  const _AlertButton({
    required this.label,
    required this.color,
    required this.onTap,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: BodyText(
            label,
            17,
            color: color,
            weight: bold ? FontWeight.w600 : FontWeight.normal,
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
