import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/l10n/monitor_strings.dart';
import '../../../domain/entities/overlay_state_entity.dart';

/// Thước đo căn giao diện, theo hệ khoảng cách của EasyPOS
/// (`docs/SPACING_GUIDELINES.md`, `docs/ui/style_guide.md`):
///
/// * Thang khoảng cách `AppSpace`: 4 · 8 · 12 · 16 · 24 · 32.
/// * Lề trang `ShareDimens.pageMargin` = 12, lề trong thẻ `cardPadding` = 16,
///   vạch kẻ dòng thụt `rowDividerIndent` = 52 (tính từ mép thẻ).
/// * `AppPadding` / `AppEdgeInsets` (= `REdgeInsets`) nhân hệ số ScreenUtil
///   `.r` → lưới nhân cùng hệ số ([GridMetrics.screenUtilScale]) để vạch lưới
///   trùng với giá trị thực trên máy. Lề trang (`context.pageInsets`) là dp cố
///   định nên các đường lề KHÔNG nhân hệ số.
///
/// Các chế độ (nút "Lưới" trên HUD bấm để chuyển):
/// * [GridMode.margins]   — Lề trang: 12 · trong thẻ 28 · vạch kẻ 64 · vùng an toàn.
/// * [GridMode.grid8]     — Lưới 4 (đậm mỗi 16) + thước dp.
/// * [GridMode.grid16]    — Lưới 8 (đậm mỗi 16) + thước dp.
/// * [GridMode.crosshair] — Tâm màn hình + 1/4, 3/4.
class FpsOverlayGridPainter extends CustomPainter {
  final GridMode mode;
  final bool isDark;
  final EdgeInsets? padding;

  const FpsOverlayGridPainter({
    required this.mode,
    required this.isDark,
    this.padding,
  });

  // Màu hệ thống iOS.
  Color get _blue => isDark ? const Color(0xFF0A84FF) : const Color(0xFF007AFF);
  Color get _pink => isDark ? const Color(0xFFFF375F) : const Color(0xFFFF2D55);
  Color get _purple =>
      isDark ? const Color(0xFFBF5AF2) : const Color(0xFFAF52DE);
  Color get _gray => isDark ? const Color(0xFF98989F) : const Color(0xFF8E8E93);

  @override
  void paint(Canvas canvas, Size size) {
    if (mode == GridMode.off) return;
    final pad = padding ?? EdgeInsets.zero;
    final scale = GridMetrics.screenUtilScale(size);

    switch (mode) {
      case GridMode.margins:
        _paintMargins(canvas, size, pad);
      case GridMode.grid8:
        _paintGrid(canvas, size, unit: 4, majorEvery: 4, scale: scale);
      case GridMode.grid16:
        _paintGrid(canvas, size, unit: 8, majorEvery: 2, scale: scale);
      case GridMode.crosshair:
        _paintCrosshair(canvas, size);
      case GridMode.off:
        break;
    }
  }

  // ── Lề trang ──────────────────────────────────────────────────────────
  void _paintMargins(Canvas canvas, Size size, EdgeInsets pad) {
    const page = GridMetrics.pageMargin;
    const inCard = page + GridMetrics.cardPadding;
    const divider = page + GridMetrics.rowDividerIndent;

    final band = Paint()..color = _pink.withValues(alpha: 0.08);
    canvas.drawRect(Rect.fromLTWH(0, 0, page, size.height), band);
    canvas.drawRect(
      Rect.fromLTWH(size.width - page, 0, page, size.height),
      band,
    );

    _vLine(canvas, size, page, _pink, 1.2);
    _vLine(canvas, size, size.width - page, _pink, 1.2);
    _vLine(canvas, size, inCard, _blue, 1);
    _vLine(canvas, size, size.width - inCard, _blue, 1);
    _vLine(canvas, size, divider, _purple, 1, dashed: true);

    if (pad.top > 0) _hLine(canvas, size, pad.top, _gray, 1, dashed: true);
    if (pad.bottom > 0) {
      _hLine(canvas, size, size.height - pad.bottom, _gray, 1, dashed: true);
    }
    _hLine(canvas, size, pad.top + page, _pink, 1.2);
    _hLine(canvas, size, size.height - pad.bottom - page, _pink, 1.2);

    _legend(canvas, Offset(divider + 8, pad.top + page + 8), [
      (LocaleKeys.gridLegendPageMargin.tr, _pink),
      (LocaleKeys.gridLegendCardInset.tr, _blue),
      (LocaleKeys.gridLegendDivider.tr, _purple),
      if (pad.top > 0 || pad.bottom > 0)
        (LocaleKeys.gridLegendSafeArea.tr, _gray),
    ]);
  }

  // ── Lưới + thước ──────────────────────────────────────────────────────
  void _paintGrid(
    Canvas canvas,
    Size size, {
    required int unit,
    required int majorEvery,
    required double scale,
  }) {
    final step = unit * scale;
    if (step <= 0) return;
    final minor = Paint()
      ..color = _blue.withValues(alpha: isDark ? 0.16 : 0.12)
      ..strokeWidth = 0.5;
    final major = Paint()
      ..color = _blue.withValues(alpha: isDark ? 0.40 : 0.32)
      ..strokeWidth = 0.8;

    var i = 0;
    for (double x = 0; x <= size.width; x += step, i++) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        i % majorEvery == 0 ? major : minor,
      );
    }
    i = 0;
    for (double y = 0; y <= size.height; y += step, i++) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        i % majorEvery == 0 ? major : minor,
      );
    }

    _rulers(canvas, size, scale);

    final scaleNote = (scale - 1).abs() > 0.01
        ? ' · ×${scale.toStringAsFixed(2)}'
        : '';
    _legend(canvas, Offset(24, (padding?.top ?? 0) + 24), [
      ('${LocaleKeys.gridLegendGrid.trWith({'unit': unit})}$scaleNote', _blue),
    ]);
  }

  /// Thước dp ở mép trên & mép trái: vạch mỗi 4, vạch dài mỗi 16, số mỗi 48.
  void _rulers(Canvas canvas, Size size, double scale) {
    const thickness = 16.0;
    final bg = Paint()
      ..color = (isDark ? Colors.black : Colors.white).withValues(alpha: 0.82);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, thickness), bg);
    canvas.drawRect(Rect.fromLTWH(0, 0, thickness, size.height), bg);

    final tick = Paint()
      ..color = _gray
      ..strokeWidth = 0.6;
    final limit = math.max(size.width, size.height);
    for (var v = 0; v * 4 * scale <= limit; v++) {
      final dp = v * 4;
      final p = dp * scale;
      final len = dp % 48 == 0 ? 10.0 : (dp % 16 == 0 ? 7.0 : 3.5);
      if (p <= size.width) {
        canvas.drawLine(Offset(p, 0), Offset(p, len), tick);
        if (dp % 48 == 0 && dp > 0) {
          _rulerLabel(canvas, '$dp', Offset(p + 2, 2));
        }
      }
      if (p <= size.height) {
        canvas.drawLine(Offset(0, p), Offset(len, p), tick);
        if (dp % 48 == 0 && dp > 0) {
          _rulerLabel(canvas, '$dp', Offset(2, p + 1));
        }
      }
    }
  }

  void _rulerLabel(Canvas canvas, String text, Offset at) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: _gray, fontSize: 7.5, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  // ── Tâm ───────────────────────────────────────────────────────────────
  void _paintCrosshair(Canvas canvas, Size size) {
    _vLine(canvas, size, size.width / 2, _blue, 1.2);
    _hLine(canvas, size, size.height / 2, _blue, 1.2);
    for (final f in const [0.25, 0.75]) {
      _vLine(
        canvas,
        size,
        size.width * f,
        _blue.withValues(alpha: 0.6),
        0.8,
        dashed: true,
      );
      _hLine(
        canvas,
        size,
        size.height * f,
        _blue.withValues(alpha: 0.6),
        0.8,
        dashed: true,
      );
    }
    _legend(canvas, Offset(size.width / 2 + 6, size.height / 2 + 6), [
      (
        '${LocaleKeys.gridLegendCenter.tr} · '
            '${size.width.round()}×${size.height.round()}',
        _blue,
      ),
    ]);
  }

  // ── Tiện ích vẽ ───────────────────────────────────────────────────────
  void _vLine(
    Canvas c,
    Size s,
    double x,
    Color color,
    double w, {
    bool dashed = false,
  }) {
    _line(c, Offset(x, 0), Offset(x, s.height), color, w, dashed);
  }

  void _hLine(
    Canvas c,
    Size s,
    double y,
    Color color,
    double w, {
    bool dashed = false,
  }) {
    _line(c, Offset(0, y), Offset(s.width, y), color, w, dashed);
  }

  void _line(Canvas c, Offset a, Offset b, Color color, double w, bool dashed) {
    final p = Paint()
      ..color = color.withValues(alpha: color.a * 0.85)
      ..strokeWidth = w;
    if (!dashed) {
      c.drawLine(a, b, p);
      return;
    }
    final len = (b - a).distance;
    if (len <= 0) return;
    final dir = (b - a) / len;
    for (double t = 0; t < len; t += 8) {
      c.drawLine(a + dir * t, a + dir * math.min(t + 4, len), p);
    }
  }

  /// Chú thích dạng viên nhỏ: chấm màu + tên.
  void _legend(Canvas canvas, Offset at, List<(String, Color)> items) {
    var y = at.dy;
    for (final (label, color) in items) {
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black,
            fontSize: 10,
            fontWeight: FontWeight.w600,
            height: 1.1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final h = tp.height + 8;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(at.dx, y, tp.width + 24, h),
          const Radius.circular(100),
        ),
        Paint()
          ..color = (isDark ? const Color(0xFF1C1C1E) : Colors.white)
              .withValues(alpha: 0.92),
      );
      canvas.drawCircle(
        Offset(at.dx + 10, y + h / 2),
        3.5,
        Paint()..color = color,
      );
      tp.paint(canvas, Offset(at.dx + 18, y + 4));
      y += h + 4;
    }
  }

  @override
  bool shouldRepaint(covariant FpsOverlayGridPainter oldDelegate) =>
      oldDelegate.mode != mode ||
      oldDelegate.isDark != isDark ||
      oldDelegate.padding != padding;
}

/// Số đo theo hệ UI EasyPOS (xem doc ở đầu file).
abstract final class GridMetrics {
  static const double pageMargin = 12; // ShareDimens.pageMargin
  static const double cardPadding = 16; // ShareDimens.cardPadding
  static const double rowDividerIndent = 52; // ShareDimens.rowDividerIndent

  /// Hệ số `.r` của ScreenUtil đúng như app tính (`Application
  /// ._resolveDesignSize`): màn lớn (desktop, rộng ≥ 1200 hoặc cạnh ngắn
  /// ≥ 800) → 1.0; tablet (cạnh ngắn > 600) thiết kế 1194×834 theo chiều
  /// xoay; điện thoại 393×852. `.r = min(rộng / thiết kế, cao / thiết kế)`
  /// (chế độ chia màn: cao tối thiểu 700).
  static double screenUtilScale(Size s) {
    if (s.isEmpty) return 1;
    try {
      if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) return 1;
    } catch (_) {}
    if (s.width >= 1200 || s.shortestSide >= 800) return 1;
    final Size design;
    if (s.shortestSide > 600) {
      design = s.width > s.height
          ? const Size(1194, 834)
          : const Size(834, 1194);
    } else {
      design = const Size(393, 852);
    }
    final sw = s.width / design.width;
    final sh = math.max(s.height, 700) / design.height;
    return math.min(sw, sh);
  }
}
