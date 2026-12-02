import 'package:flutter/material.dart';

/// Apple system colors (iOS 26) used across the example app.
@immutable
class IosPalette {
  const IosPalette._({
    required this.background,
    required this.surface,
    required this.label,
    required this.secondaryLabel,
    required this.tertiaryLabel,
    required this.separator,
    required this.fill,
    required this.blue,
    required this.green,
    required this.orange,
    required this.red,
    required this.purple,
    required this.indigo,
    required this.teal,
    required this.gray,
  });

  final Color background;
  final Color surface;
  final Color label;
  final Color secondaryLabel;
  final Color tertiaryLabel;
  final Color separator;
  final Color fill;
  final Color blue;
  final Color green;
  final Color orange;
  final Color red;
  final Color purple;
  final Color indigo;
  final Color teal;
  final Color gray;

  static const light = IosPalette._(
    background: Color(0xFFF2F2F7),
    surface: Color(0xFFFFFFFF),
    label: Color(0xFF000000),
    secondaryLabel: Color(0x993C3C43),
    tertiaryLabel: Color(0x4D3C3C43),
    separator: Color(0x4A3C3C43),
    fill: Color(0x1F787880),
    blue: Color(0xFF007AFF),
    green: Color(0xFF34C759),
    orange: Color(0xFFFF9500),
    red: Color(0xFFFF3B30),
    purple: Color(0xFFAF52DE),
    indigo: Color(0xFF5856D6),
    teal: Color(0xFF30B0C7),
    gray: Color(0xFF8E8E93),
  );

  static const dark = IosPalette._(
    background: Color(0xFF000000),
    surface: Color(0xFF1C1C1E),
    label: Color(0xFFFFFFFF),
    secondaryLabel: Color(0x99EBEBF5),
    tertiaryLabel: Color(0x4DEBEBF5),
    separator: Color(0x99545458),
    fill: Color(0x3D767680),
    blue: Color(0xFF0A84FF),
    green: Color(0xFF30D158),
    orange: Color(0xFFFF9F0A),
    red: Color(0xFFFF453A),
    purple: Color(0xFFBF5AF2),
    indigo: Color(0xFF5E5CE6),
    teal: Color(0xFF40C8E0),
    gray: Color(0xFF8E8E93),
  );
}

extension IosColors on BuildContext {
  IosPalette get ios => Theme.of(this).brightness == Brightness.dark
      ? IosPalette.dark
      : IosPalette.light;
}

/// Builds a Material theme that looks like iOS: grouped background, no
/// ripples, Cupertino page transitions, 34pt large titles.
ThemeData buildIosTheme(Brightness brightness, {String? fontFamily}) {
  final p = brightness == Brightness.dark ? IosPalette.dark : IosPalette.light;
  final scheme = ColorScheme.fromSeed(seedColor: p.blue, brightness: brightness)
      .copyWith(
        primary: p.blue,
        onPrimary: Colors.white,
        secondary: p.indigo,
        surface: p.surface,
        onSurface: p.label,
        onSurfaceVariant: p.secondaryLabel,
        error: p.red,
        outline: p.separator,
        outlineVariant: p.separator,
        surfaceTint: Colors.transparent,
      );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: fontFamily,
  );
  final text = base.textTheme.apply(bodyColor: p.label, displayColor: p.label);

  return base.copyWith(
    scaffoldBackgroundColor: p.background,
    canvasColor: p.background,
    splashFactory: NoSplash.splashFactory,
    highlightColor: p.fill,
    hoverColor: p.fill,
    textTheme: text.copyWith(
      // Used by SliverAppBar.large for the expanded large title.
      headlineMedium: text.headlineMedium?.copyWith(
        fontSize: 34,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.37,
        color: p.label,
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.background,
      foregroundColor: p.blue,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      iconTheme: IconThemeData(color: p.blue),
      actionsIconTheme: IconThemeData(color: p.blue),
      titleTextStyle: text.titleMedium?.copyWith(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: p.label,
      ),
    ),
    dividerTheme: DividerThemeData(color: p.separator, thickness: 0.5),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.gray),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.label,
      contentTextStyle: TextStyle(color: p.surface, fontSize: 15),
      shape: const StadiumBorder(),
    ),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final platform in TargetPlatform.values)
          platform: const CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}

/// Pushes [builder] with a named [RouteSettings] so the monitor's screen map
/// shows a readable route name.
Future<T?> pushNamedPage<T>(
  BuildContext context,
  String name,
  WidgetBuilder builder, {
  Object? arguments,
}) {
  return Navigator.of(context).push<T>(
    MaterialPageRoute<T>(
      settings: RouteSettings(name: name, arguments: arguments),
      builder: builder,
    ),
  );
}
