import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../theme/monitor_theme.dart';

/// Bộ component theo phong cách iOS 26 "Liquid Glass": vật liệu mờ trong suốt
/// có viền sáng mảnh (specular), bo góc lớn và đồng tâm, nút dạng tròn/capsule.
///
/// Chỉ dùng [BackdropFilter] cho các phần nổi (nút, thanh điều hướng); thẻ nội
/// dung dùng [GlassCard] không blur để danh sách dài vẫn cuộn mượt.
abstract class Glass {
  /// Bán kính thẻ lớn (nhóm nội dung) — iOS 26 dùng góc rất tròn.
  static const double cardRadius = 24;
  static const double controlHeight = 40;

  static Color get fill => MonitorColors.isDark
      ? const Color(0xFF2C2C2E).withValues(alpha: 0.72)
      : Colors.white.withValues(alpha: 0.72);

  static Color get rim => MonitorColors.isDark
      ? Colors.white.withValues(alpha: 0.14)
      : Colors.white.withValues(alpha: 0.9);

  static List<BoxShadow> get shadow => [
    BoxShadow(
      color: Colors.black.withValues(alpha: MonitorColors.isDark ? 0.35 : 0.08),
      blurRadius: 18,
      offset: const Offset(0, 6),
    ),
  ];

  /// Nền kính có ánh phản chiếu ở nửa trên (trộn sẵn với [base]).
  static Gradient sheenOver(Color base) {
    final top = Color.alphaBlend(
      Colors.white.withValues(alpha: MonitorColors.isDark ? 0.08 : 0.5),
      base,
    );
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [top, base],
      stops: const [0.0, 0.6],
    );
  }
}

/// Tooltip chỉ khi có [Overlay] phía trên — widget có thể được dùng trong HUD
/// nổi (nằm ngoài Navigator), nơi Tooltip sẽ ném lỗi "No Overlay widget found".
Widget _maybeTooltip(BuildContext context, String? message, Widget child) {
  if (message == null ||
      message.isEmpty ||
      Overlay.maybeOf(context, rootOverlay: true) == null) {
    return child;
  }
  return Tooltip(message: message, child: child);
}

/// Vật liệu kính — dùng cho nút, capsule, thanh nổi.
///
/// [blur] = false: KHÔNG dùng BackdropFilter, nền gần đặc. Bắt buộc cho
/// mọi thứ nổi trên app chính (HUD): BackdropFilter phải blur lại vùng phía
/// dưới MỖI frame app vẽ → tốn GPU, gây lag trên máy POS yếu.
class GlassSurface extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color? tint;
  final bool blur;

  const GlassSurface({
    super.key,
    required this.child,
    required this.borderRadius,
    this.padding,
    this.tint,
    this.blur = true,
  });

  @override
  Widget build(BuildContext context) {
    final base = blur
        ? Glass.fill
        : (MonitorColors.isDark
              ? const Color(0xFF2C2C2E).withValues(alpha: 0.97)
              : Colors.white.withValues(alpha: 0.97));
    final content = Container(
      padding: padding,
      // Ánh phản chiếu nằm DƯỚI nội dung (trộn sẵn vào nền) để không làm
      // nhạt chữ.
      decoration: BoxDecoration(
        color: tint,
        gradient: tint == null ? Glass.sheenOver(base) : null,
        borderRadius: borderRadius,
        border: Border.all(color: Glass.rim, width: 0.8),
      ),
      child: child,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: Glass.shadow,
      ),
      child: blur
          ? ClipRRect(
              borderRadius: borderRadius,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: content,
              ),
            )
          : content,
    );
  }
}

/// Nút tròn kính (nút Back / Đóng của iOS 26).
class GlassCircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final Color? color;

  const GlassCircleButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return _maybeTooltip(
      context,
      tooltip,
      GlassSurface(
        borderRadius: BorderRadius.circular(Glass.controlHeight),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: SizedBox.square(
              dimension: Glass.controlHeight,
              child: Icon(
                icon,
                size: 18,
                color: color ?? MonitorColors.primaryText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Một nút trong [GlassButtonGroup].
class GlassAction {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final Color? color;
  final int? badge;

  const GlassAction({
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.color,
    this.badge,
  });
}

/// Nhóm nhiều nút trong một capsule kính (toolbar iOS 26).
class GlassButtonGroup extends StatelessWidget {
  final List<GlassAction> actions;
  const GlassButtonGroup({super.key, required this.actions});

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      borderRadius: BorderRadius.circular(Glass.controlHeight),
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final a in actions)
              _maybeTooltip(
                context,
                a.tooltip,
                InkWell(
                  onTap: a.onTap,
                  customBorder: const StadiumBorder(),
                  child: SizedBox(
                    height: Glass.controlHeight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            a.icon,
                            size: 18,
                            color: a.color ?? MonitorColors.primaryText,
                          ),
                          if (a.badge != null && a.badge! > 0) ...[
                            const SizedBox(width: 4),
                            Text(
                              '${a.badge}',
                              textScaler: TextScaler.noScaling,
                              style: MonitorTextStyle.body(
                                12,
                                color: a.color ?? MonitorColors.secondaryText,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Thẻ nhóm nội dung (inset grouped) — nền đặc, góc lớn, không blur.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  const GlassCard({super.key, required this.child, this.padding, this.margin});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: MonitorColors.surface,
        borderRadius: BorderRadius.circular(Glass.cardRadius),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// Capsule dạng chip / nút chọn. [selected] = nền tint đặc, chữ trắng.
class GlassCapsule extends StatelessWidget {
  final Widget child;
  final bool selected;
  final Color? selectedColor;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  const GlassCapsule({
    super.key,
    required this.child,
    this.selected = false,
    this.selectedColor,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
  });

  @override
  Widget build(BuildContext context) {
    final sel = selectedColor ?? MonitorColors.accent;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: padding,
        decoration: BoxDecoration(
          color: selected ? sel : MonitorColors.surface,
          borderRadius: BorderRadius.circular(100),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: sel.withValues(alpha: 0.30),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: child,
      ),
    );
  }
}

/// Icon "copy" vẽ tay theo SF Symbols `doc.on.doc` của iOS: hai tờ giấy bo
/// góc chồng nhau, nét mảnh — thay cho `Icons.copy_rounded` (khối thô).
class CopyGlyph extends StatelessWidget {
  final double size;
  final Color? color;
  const CopyGlyph({super.key, this.size = 18, this.color});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _CopyGlyphPainter(color ?? MonitorColors.accent),
    ),
  );
}

class _CopyGlyphPainter extends CustomPainter {
  final Color color;
  const _CopyGlyphPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = (s * 0.085).clamp(1.2, 2.2).toDouble();
    final r = Radius.circular(s * 0.16);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeJoin = StrokeJoin.round;

    final front = RRect.fromLTRBR(s * 0.32, s * 0.28, s * 0.9, s * 0.94, r);
    final back = RRect.fromLTRBR(s * 0.1, s * 0.06, s * 0.68, s * 0.72, r);

    // Tờ sau chỉ lộ phần không bị tờ trước che (chừa khe hở như SF Symbols).
    canvas.save();
    canvas.clipPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRRect(front.inflate(stroke * 1.4)),
      ),
    );
    canvas.drawRRect(back, paint);
    canvas.restore();
    canvas.drawRRect(front, paint);
  }

  @override
  bool shouldRepaint(covariant _CopyGlyphPainter old) => old.color != color;
}

/// Icon copy có trạng thái: đã chép → ✓ xanh lá.
class CopyStateIcon extends StatelessWidget {
  final bool copied;
  final double size;
  final Color? color;
  const CopyStateIcon({
    super.key,
    required this.copied,
    this.size = 18,
    this.color,
  });

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 180),
    child: copied
        ? Icon(
            Icons.check_circle_rounded,
            key: const ValueKey('done'),
            size: size,
            color: MonitorColors.statusSuccess,
          )
        : CopyGlyph(key: const ValueKey('copy'), size: size, color: color),
  );
}
