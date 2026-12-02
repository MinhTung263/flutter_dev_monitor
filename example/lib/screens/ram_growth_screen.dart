import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../ui/ios_theme.dart';
import '../ui/ios_widgets.dart';

/// Every time this screen opens it appends ~9 MB to a static list that is
/// never freed, so RAM grows across revisits.
class RamGrowthScreen extends StatefulWidget {
  const RamGrowthScreen({super.key});

  static const int chunkBytes = 9 * 1024 * 1024;

  /// Intentionally leaked buffers.
  static final List<Uint8List> leaked = [];
  static int visits = 0;

  static double get leakedMb =>
      leaked.fold<int>(0, (sum, b) => sum + b.lengthInBytes) / (1024 * 1024);

  @override
  State<RamGrowthScreen> createState() => _RamGrowthScreenState();
}

class _RamGrowthScreenState extends State<RamGrowthScreen> {
  @override
  void initState() {
    super.initState();
    // Fill with non-zero bytes so the pages are actually committed.
    final chunk = Uint8List(RamGrowthScreen.chunkBytes)
      ..fillRange(0, RamGrowthScreen.chunkBytes, 0xAB);
    RamGrowthScreen.leaked.add(chunk);
    RamGrowthScreen.visits++;
  }

  void _clear() {
    setState(() {
      RamGrowthScreen.leaked.clear();
      RamGrowthScreen.visits = 0;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Retained memory released')));
  }

  @override
  Widget build(BuildContext context) {
    final ios = context.ios;
    final visits = RamGrowthScreen.visits;
    final suspicious = visits >= 3;
    return IosPage(
      title: 'RAM growth',
      children: [
        GroupedSection(
          dividerIndent: 16,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              child: Column(
                children: [
                  Text(
                    '${RamGrowthScreen.leakedMb.toStringAsFixed(0)} MB',
                    style: TextStyle(
                      fontSize: 48,
                      fontWeight: FontWeight.w700,
                      color: suspicious ? ios.red : ios.label,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'retained by this demo',
                    style: TextStyle(fontSize: 15, color: ios.secondaryLabel),
                  ),
                ],
              ),
            ),
          ],
        ),
        GroupedSection(
          header: 'Status',
          footer:
              'Open this screen 3+ times to trigger the RAM-leak suspicion. '
              'Go back and tap the row again to add another chunk.',
          children: [
            GroupedRow(
              icon: Icons.repeat_rounded,
              color: ios.blue,
              title: 'Visits',
              trailing: Text(
                '$visits',
                style: TextStyle(fontSize: 17, color: ios.secondaryLabel),
              ),
            ),
            GroupedRow(
              icon: Icons.memory_rounded,
              color: ios.purple,
              title: 'Chunks kept alive',
              trailing: Text(
                '${RamGrowthScreen.leaked.length} × 9 MB',
                style: TextStyle(fontSize: 17, color: ios.secondaryLabel),
              ),
            ),
            GroupedRow(
              icon: suspicious ? Icons.warning_rounded : Icons.check_rounded,
              color: suspicious ? ios.orange : ios.green,
              title: suspicious ? 'Leak suspicion expected' : 'Below threshold',
              subtitle: suspicious
                  ? 'The monitor should flag RAM growth on revisit'
                  : '${3 - visits} more visit(s) needed',
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
          child: Center(
            child: PillButton(
              label: 'Clear retained memory',
              icon: Icons.delete_sweep_rounded,
              color: ios.red,
              tinted: true,
              onPressed: RamGrowthScreen.leaked.isEmpty ? null : _clear,
            ),
          ),
        ),
      ],
    );
  }
}
