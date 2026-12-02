part of 'monitor_dashboard_page.dart';

// ─── Error list ───────────────────────────────────────────────────────────────

/// Chuỗi locale viết HOA → kiểu câu (iOS): "HIỆN TẠI" → "Hiện tại".
String _logSentenceCase(String s) {
  final t = s.trim();
  if (t.isEmpty) return t;
  final lower = t.toLowerCase();
  return lower[0].toUpperCase() + lower.substring(1);
}

String _logClock(DateTime ts) =>
    '${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}:${ts.second.toString().padLeft(2, '0')}';

/// Dòng phụ kiểu iOS: các phần ngăn bằng "·", chữ secondaryLabel 13.
Widget _logMetaLine(List<TextSpan> parts, {IconData? icon}) {
  final style = MonitorTextStyle.body(13, color: MonitorColors.secondaryText);
  final spans = <InlineSpan>[];
  for (int i = 0; i < parts.length; i++) {
    if (i > 0) spans.add(const TextSpan(text: '  ·  '));
    spans.add(parts[i]);
  }
  return Row(
    children: [
      if (icon != null) ...[
        Icon(icon, size: 14, color: MonitorColors.secondaryText),
        const SizedBox(width: 5),
      ],
      Flexible(
        child: Text.rich(
          TextSpan(style: style, children: spans),
          textScaler: TextScaler.noScaling,
        ),
      ),
    ],
  );
}

class _ErrorLogTile extends StatefulWidget {
  final ErrorLogItem error;
  const _ErrorLogTile({required this.error});

  @override
  State<_ErrorLogTile> createState() => _ErrorLogTileState();
}

class _ErrorLogTileState extends State<_ErrorLogTile> {
  bool _expanded = false;

  void _toggle() => setState(() => _expanded = !_expanded);

  void _copy(BuildContext context, ErrorLogItem e) {
    Clipboard.setData(
      ClipboardData(
        text: LocaleKeys.errorCopyText.trWith({
          'message': e.message,
          'stack': e.stackTrace,
        }),
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          LocaleKeys.errorCopied.tr,
          style: MonitorTextStyle.body(
            14,
            color: MonitorColors.primaryText,
            weight: FontWeight.w500,
          ),
        ),
        backgroundColor: MonitorColors.surface,
        behavior: SnackBarBehavior.floating,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  Widget _copyButton(BuildContext context, ErrorLogItem e) {
    return GestureDetector(
      onTap: () => _copy(context, e),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 30,
        height: 26,
        child: const Center(child: CopyGlyph(size: 17)),
      ),
    );
  }

  Widget _stackBlock(ErrorLogItem e, Color background) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: SelectionArea(
        child: MonoText(
          e.stackTrace.split('\n').take(20).join('\n'),
          11,
          height: 1.5,
          color: MonitorColors.secondaryText,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.error;
    final timeStr = _logClock(e.timestamp);
    final typeLabel = _logSentenceCase(e.type);
    final chevron = Icon(
      _expanded
          ? Icons.keyboard_arrow_up_rounded
          : Icons.keyboard_arrow_down_rounded,
      color: MonitorColors.tertiaryText,
      size: 20,
    );

    // Thẻ lỗi độc lập (bản đồ luồng): nền trắng bo 16, không viền màu.
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: MonitorColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: _toggle,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.error_outline_rounded,
                        size: 18,
                        color: MonitorColors.statusError,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          BodyText(
                            e.message,
                            15,
                            color: MonitorColors.primaryText,
                            weight: FontWeight.w600,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: _logMetaLine([
                                  TextSpan(
                                    text: typeLabel,
                                    style: MonitorTextStyle.body(
                                      13,
                                      color: MonitorColors.statusError,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                  TextSpan(
                                    text: MonitorController.formatRouteName(
                                      e.screen,
                                    ),
                                  ),
                                ]),
                              ),
                              const SizedBox(width: 8),
                              BodyText(
                                timeStr,
                                13,
                                color: MonitorColors.tertiaryText,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 2),
                    _copyButton(context, e),
                    chevron,
                  ],
                ),
              ),
            ),
            if (_expanded && e.stackTrace.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: _stackBlock(e, MonitorColors.expandedDetailBg),
              ),
          ],
        ),
      ),
    );
  }
}
