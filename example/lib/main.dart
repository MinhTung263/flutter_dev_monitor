import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';

import 'screens/home_screen.dart';
import 'ui/ios_theme.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.fontFamily, this.themeMode = ThemeMode.system});

  /// Only set by tests (golden previews need a bundled font).
  final String? fontFamily;

  final ThemeMode themeMode;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DevMonitor Lab',
      debugShowCheckedModeBanner: false,
      navigatorObservers: [DevMonitor.observer],
      builder: DevMonitor.builder(),
      themeMode: themeMode,
      theme: buildIosTheme(Brightness.light, fontFamily: fontFamily),
      darkTheme: buildIosTheme(Brightness.dark, fontFamily: fontFamily),
      home: const HomeScreen(),
    );
  }
}
