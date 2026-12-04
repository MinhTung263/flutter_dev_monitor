import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Defines the visual theme colors used by DevMonitor dashboard and overlay.
abstract class MonitorColors {
  static const _channel = MethodChannel('flutter_dev_monitor/system_monitor');

  static final ValueNotifier<bool> isDarkNotifier = ValueNotifier<bool>(false);
  static bool _userExplicitlySetTheme = false;

  static bool get isDark => isDarkNotifier.value;
  static set isDark(bool v) {
    _userExplicitlySetTheme = true;
    isDarkNotifier.value = v;
    _channel.invokeMethod<void>('setTheme', v).catchError((_) {});
  }

  /// Called automatically by [MonitorController] on first use — no manual
  /// init needed. Updates [isDarkNotifier] once the native read completes.
  static Future<void> load() async {
    try {
      final saved = await _channel.invokeMethod<bool>('getTheme');
      if (saved != null && !_userExplicitlySetTheme) {
        isDarkNotifier.value = saved;
      }
    } catch (_) {}
  }

  // Bảng màu theo Apple Human Interface Guidelines (iOS system colors).
  // Light / Dark lấy đúng giá trị của UIKit.

  // ── Backgrounds ───────────────────────────────────────────────────────
  /// systemGroupedBackground
  static Color get pageBackground =>
      isDark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);

  /// secondarySystemGroupedBackground — nền của các nhóm (card) trên trang.
  static Color get surface =>
      isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);

  /// tertiarySystemGroupedBackground — vùng chi tiết khi mở rộng.
  static Color get expandedDetailBg =>
      isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7);
  static Color get metricsBarBg => pageBackground;

  /// tertiarySystemFill — ô tìm kiếm, nút phụ.
  static Color get dropdownBg =>
      isDark ? const Color(0x3D767680) : const Color(0x1F767680);

  /// opaqueSeparator
  static Color get border =>
      isDark ? const Color(0xFF38383A) : const Color(0xFFC6C6C8);
  static Color get divider =>
      isDark ? const Color(0xFF38383A) : const Color(0xFFE5E5EA);

  // ── Text ─────────────────────────────────────────────────────────────
  /// label
  static Color get primaryText =>
      isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);

  /// secondaryLabel (đã trộn sẵn alpha 60% lên nền)
  static Color get secondaryText =>
      isDark ? const Color(0xFF98989F) : const Color(0xFF6C6C70);

  /// tertiaryLabel — tiền tố đường dẫn, phần phụ.
  static Color get tertiaryText =>
      isDark ? const Color(0xFF5B5B60) : const Color(0xFFAEAEB2);

  // ── System tints ──────────────────────────────────────────────────────
  static Color get systemBlue =>
      isDark ? const Color(0xFF0A84FF) : const Color(0xFF007AFF);
  static Color get systemGreen =>
      isDark ? const Color(0xFF30D158) : const Color(0xFF34C759);
  static Color get systemOrange =>
      isDark ? const Color(0xFFFF9F0A) : const Color(0xFFFF9500);

  /// Vàng hệ thống — độ tương phản trên nền sáng thấp, chỉ dùng cho chấm /
  /// biểu tượng hoặc chữ đậm.
  static Color get systemYellow =>
      isDark ? const Color(0xFFFFD60A) : const Color(0xFFD9A400);
  static Color get systemRed =>
      isDark ? const Color(0xFFFF453A) : const Color(0xFFFF3B30);
  static Color get systemPurple =>
      isDark ? const Color(0xFFBF5AF2) : const Color(0xFFAF52DE);
  static Color get systemIndigo =>
      isDark ? const Color(0xFF5E5CE6) : const Color(0xFF5856D6);

  // ── Status ───────────────────────────────────────────────────────────
  static Color get statusSuccess => systemGreen;
  static Color get statusError => systemRed;
  static Color get statusSlow => systemOrange;

  // ── Accent ────────────────────────────────────────────────────────────
  static Color get accent => systemBlue;

  // ── Phase ─────────────────────────────────────────────────────────────
  static Color get initPhase => secondaryText;
  static Color get refreshPhase => secondaryText;

  // ── Methods (tint hệ thống, dùng làm màu chữ — không làm badge) ───────
  static Color get methodGet => systemBlue;
  static Color get methodPost => systemGreen;
  static Color get methodPut => systemOrange;
  static Color get methodDelete => systemRed;

  static Color methodColor(String method) {
    switch (method.toUpperCase()) {
      case 'GET':
        return methodGet;
      case 'POST':
        return methodPost;
      case 'PUT':
      case 'PATCH':
        return methodPut;
      case 'DELETE':
        return methodDelete;
      default:
        return systemIndigo;
    }
  }

  // ── Metrics ───────────────────────────────────────────────────────────
  static Color get metricTotal => accent;
  static Color get metricInit => secondaryText;
  static Color get metricRefresh => secondaryText;

  // ── Diff params (gọi trùng endpoint với params khác nhau) ─────────────
  static Color get diff => systemOrange;

  // ── Badges ────────────────────────────────────────────────────────────
  static Color get orderBadgeBg =>
      isDark ? const Color(0xFF21262D) : const Color(0xFFE2E8F0);
  static Color get orderBadgeText =>
      isDark ? const Color(0xFF7D8590) : const Color(0xFF64748B);
  static Color get callerName => secondaryText;

  // ── Slow banner ───────────────────────────────────────────────────────
  static Color get slowBannerBg =>
      isDark ? const Color(0xFF2D1F00) : const Color(0xFFFFF3E0);
  static Color get slowBannerBorder =>
      isDark ? const Color(0xFFD29922) : const Color(0xFFFFB74D);

  // ── Charts ────────────────────────────────────────────────────────────
  static Color get fpsLine =>
      isDark ? const Color(0xFF58A6FF) : const Color(0xFF0EA5E9);
  static Color get fpsDot =>
      isDark ? const Color(0xFFF85149) : const Color(0xFFEF4444);

  // ── Overlay (floating HUD — always dark) ─────────────────────────────
  static const Color overlayBg = Color(0xEE0A0A0A);
  static const Color overlayPanelBg = Color(0xFF0D0D0D);
  static const Color overlayButtonBg = Color(0xFF1A1A1A);
  static const Color overlayBorder = Color(0xFF1F1F1F);
  static const Color overlayFps = Color(0xFF4ADE80);
  static const Color overlayAlert = Color(0xFFFF5555);
  static const Color overlayGpu = Color(0xFFFB923C);
  static const Color overlayBuild = Color(0xFFFBBF24);
  static const Color overlayMem = Color(0xFFF472B6);
  static const Color overlayApi = Color(0xFF60A5FA);
}

abstract class MonitorTextStyle {
  static const String monoFontFamily = 'monospace';

  /// 'monospace' chỉ có trên Android; iOS/macOS không có họ font này nên phải
  /// rơi về Menlo (font mono hệ thống của Apple) thay vì Courier.
  static const List<String> monoFallback = [
    'Menlo',
    'SF Mono',
    'Roboto Mono',
    'Consolas',
    'monospace',
  ];
  static const List<String> standardFontFallback = [
    '-apple-system',
    'BlinkMacSystemFont',
    'Segoe UI',
    'Roboto',
    'Helvetica Neue',
    'Arial',
    'sans-serif',
  ];

  /// Monospace — values, timestamps, route names, JSON.
  /// [color] defaults to [MonitorColors.secondaryText].
  static TextStyle mono(
    double size, {
    Color? color,
    FontWeight? weight,
    double? height,
  }) => TextStyle(
    inherit: false,
    color: color ?? MonitorColors.secondaryText,
    fontSize: size,
    fontFamily: monoFontFamily,
    fontFamilyFallback: monoFallback,
    fontWeight: weight,
    height: height,
    decoration: TextDecoration.none,
  );

  /// Uppercase bold label — section headers, event badges, chip labels.
  /// Default size 8, letterSpacing 0.4.
  static TextStyle label(
    Color color, {
    double size = 8,
    double spacing = 0.4,
  }) => TextStyle(
    inherit: false,
    color: color,
    fontSize: size,
    fontWeight: FontWeight.bold,
    letterSpacing: spacing,
    fontFamilyFallback: standardFontFallback,
    decoration: TextDecoration.none,
  );

  /// Regular (non-monospace) body text.
  /// [color] defaults to [MonitorColors.primaryText].
  static TextStyle body(
    double size, {
    Color? color,
    FontWeight weight = FontWeight.normal,
  }) => TextStyle(
    inherit: false,
    color: color ?? MonitorColors.primaryText,
    fontSize: size,
    fontWeight: weight,
    fontFamilyFallback: standardFontFallback,
    decoration: TextDecoration.none,
  );
}

abstract class OverlayLayout {
  static const double expandedW = 250.0;
  static const double expandedH = 400.0;
  static const double pillW = 120.0;
  static const double pillH = 74.0;
  static const double edgeMargin = 8.0;
}

String fmtDuration(int ms) {
  if (ms >= 1000) return '${(ms / 1000).toStringAsFixed(2)}s';
  return '${ms}ms';
}
