import 'package:flutter/material.dart';

import 'ios_theme.dart';
import 'ios_widgets.dart';

enum ConsoleState { idle, busy, ok, error }

/// Runs demo actions one at a time and keeps a short status line.
mixin ConsoleRunner<T extends StatefulWidget> on State<T> {
  String consoleText = 'Ready. Tap a row to run it.';
  ConsoleState consoleState = ConsoleState.idle;
  String? runningLabel;

  bool get isBusy => runningLabel != null;

  void setConsole(String text, ConsoleState state) {
    if (!mounted) return;
    setState(() {
      consoleText = text;
      consoleState = state;
    });
  }

  Future<void> run(String label, Future<String?> Function() action) async {
    if (isBusy) return;
    setState(() {
      runningLabel = label;
      consoleText = 'Running: $label…';
      consoleState = ConsoleState.busy;
    });
    try {
      final detail = await action();
      setConsole(
        'Done: $label${detail == null ? '' : '\n$detail'}',
        ConsoleState.ok,
      );
    } catch (e) {
      setConsole('Failed: $label\n$e', ConsoleState.error);
    } finally {
      if (mounted) setState(() => runningLabel = null);
    }
  }

  /// Trailing spinner for the row currently running.
  Widget? busyTrailing(String label) =>
      runningLabel == label ? const RowSpinner() : null;
}

/// Grouped card showing the latest console line.
class ConsoleCard extends StatelessWidget {
  const ConsoleCard({
    super.key,
    required this.text,
    required this.state,
    this.footer,
  });

  final String text;
  final ConsoleState state;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final ios = context.ios;
    final (Color color, String tag) = switch (state) {
      ConsoleState.idle => (ios.gray, 'Ready'),
      ConsoleState.busy => (ios.orange, 'Running'),
      ConsoleState.ok => (ios.green, 'Success'),
      ConsoleState.error => (ios.red, 'Error'),
    };
    return GroupedSection(
      header: 'Console',
      footer: footer,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    tag,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                text,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  fontFamily: 'monospace',
                  fontFamilyFallback: const ['Menlo', 'Courier'],
                  color: ios.label,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
