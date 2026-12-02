import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dev_monitor/flutter_dev_monitor.dart';

import '../services/dio_client.dart';
import '../ui/console.dart';
import '../ui/ios_theme.dart';
import '../ui/ios_widgets.dart';
import 'ram_growth_screen.dart';

/// Triggers the problems DevMonitor's health checks detect.
class AppHealthScreen extends StatefulWidget {
  const AppHealthScreen({super.key});

  @override
  State<AppHealthScreen> createState() => _AppHealthScreenState();
}

class _AppHealthScreenState extends State<AppHealthScreen> with ConsoleRunner {
  static const _duplicate = 'Duplicate API';
  static const _freeze = 'UI freeze';
  static const _slow = 'Slow API';

  /// Same GET three times within ~300 ms.
  Future<String?> _duplicateApi() async {
    final codes = await Future.wait([
      for (var i = 0; i < 3; i++)
        Future<String>.delayed(Duration(milliseconds: 120 * i), () async {
          try {
            final res = await dio.get('/posts/1');
            return '${res.statusCode}';
          } on DioException catch (e) {
            return e.response?.statusCode?.toString() ?? e.type.name;
          }
        }),
    ]);
    return '3× GET /posts/1 in ~240 ms → ${codes.join(', ')}';
  }

  /// Blocks the main isolate synchronously for ~1.2 s.
  Future<String?> _uiFreeze() async {
    // Let the "Running" state paint first so the freeze is visible.
    await WidgetsBinding.instance.endOfFrame;
    final sw = Stopwatch()..start();
    var spins = 0;
    while (sw.elapsedMilliseconds < 1200) {
      spins++;
    }
    return 'Main thread blocked for ${sw.elapsedMilliseconds} ms ($spins spins)';
  }

  /// A request that takes about 2 s.
  Future<String?> _slowApi() async {
    final sw = Stopwatch()..start();
    final res = await dio.get('https://httpbin.org/delay/2');
    return 'GET httpbin.org/delay/2 → ${res.statusCode} in ${sw.elapsedMilliseconds} ms';
  }

  @override
  Widget build(BuildContext context) {
    final ios = context.ios;
    return IosPage(
      title: 'App health lab',
      actions: [
        IconButton(
          tooltip: 'Open dashboard',
          icon: const Icon(Icons.insights_rounded),
          onPressed: () => DevMonitor.openDashboard(context),
        ),
      ],
      children: [
        ConsoleCard(text: consoleText, state: consoleState),
        GroupedSection(
          header: 'Network',
          children: [
            GroupedRow(
              icon: Icons.copy_all_rounded,
              color: ios.orange,
              title: _duplicate,
              subtitle: 'Same GET /posts/1 three times within 300 ms',
              trailing: busyTrailing(_duplicate),
              showChevron: false,
              onTap: isBusy ? null : () => run(_duplicate, _duplicateApi),
            ),
            GroupedRow(
              icon: Icons.hourglass_bottom_rounded,
              color: ios.indigo,
              title: _slow,
              subtitle: 'httpbin.org/delay/2 — takes over 1 s',
              trailing: busyTrailing(_slow),
              showChevron: false,
              onTap: isBusy ? null : () => run(_slow, _slowApi),
            ),
          ],
        ),
        GroupedSection(
          header: 'Main thread',
          footer: 'Freezes of 700 ms or longer are flagged.',
          children: [
            GroupedRow(
              icon: Icons.ac_unit_rounded,
              color: ios.teal,
              title: _freeze,
              subtitle: 'Busy-loop the UI isolate for 1.2 s',
              trailing: busyTrailing(_freeze),
              showChevron: false,
              onTap: isBusy ? null : () => run(_freeze, _uiFreeze),
            ),
          ],
        ),
        GroupedSection(
          header: 'Memory',
          footer:
              'Each visit keeps ~9 MB alive. Open the screen 3+ times to '
              'trigger the RAM-leak suspicion.',
          children: [
            GroupedRow(
              icon: Icons.memory_rounded,
              color: ios.purple,
              title: 'RAM growth on revisit',
              subtitle: 'Leaks ~9 MB every time it opens',
              onTap: () =>
                  pushNamedPage(
                    context,
                    '/app-health/ram-growth',
                    (_) => const RamGrowthScreen(),
                  ).then((_) {
                    if (mounted) setState(() {});
                  }),
            ),
          ],
        ),
      ],
    );
  }
}
