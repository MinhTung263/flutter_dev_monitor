part of 'api_log_tile.dart';

// Sheet chọn phần cần copy.

// ─── Copy actions sheet ───────────────────────────────────────────────────────

class _CopyActionsSheet extends StatefulWidget {
  final ApiLogItem log;
  const _CopyActionsSheet({required this.log});

  @override
  State<_CopyActionsSheet> createState() => _CopyActionsSheetState();
}

class _CopyActionsSheetState extends State<_CopyActionsSheet> {
  String? _lastCopied;

  Future<void> _copy(String key, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    setState(() => _lastCopied = key);
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _lastCopied = null);
  }

  @override
  Widget build(BuildContext context) {
    final log = widget.log;
    final curl = _buildCurl(log);

    final actions = <_CopyAction>[
      _CopyAction(
        key: 'url',
        icon: Icons.link_rounded,
        label: 'URL',
        preview: log.url,
        text: log.url,
      ),
      _CopyAction(
        key: 'curl',
        icon: Icons.terminal_rounded,
        label: 'cURL',
        preview: 'curl -X ${log.method} \'${log.url}\'',
        text: curl,
      ),
      if (log.queryParams.isNotEmpty)
        _CopyAction(
          key: 'params',
          icon: Icons.tune_rounded,
          label: LocaleKeys.apiQueryParams.tr,
          preview: _fmtParams(log.queryParams),
          text: _fmtParams(log.queryParams),
        ),
      if (log.requestBody != null && log.requestBody!.isNotEmpty)
        _CopyAction(
          key: 'req_body',
          icon: Icons.upload_rounded,
          label: LocaleKeys.apiRequestBody.tr,
          preview: log.requestBody!
              .replaceAll('\n', ' ')
              .substring(0, log.requestBody!.length.clamp(0, 60)),
          text: log.requestBody!,
        ),
      if (log.responseBody != null && log.responseBody!.isNotEmpty)
        _CopyAction(
          key: 'res_body',
          icon: Icons.download_rounded,
          label: LocaleKeys.apiResponseBody.tr,
          preview: log.responseBody!
              .replaceAll('\n', ' ')
              .substring(0, log.responseBody!.length.clamp(0, 60)),
          text: log.responseBody!,
        ),
      if (log.requestHeaders.isNotEmpty)
        _CopyAction(
          key: 'req_headers',
          icon: Icons.arrow_upward_rounded,
          label: LocaleKeys.apiRequestHeaders.tr,
          preview: LocaleKeys.apiHeaderCount.trWith({
            'count': log.requestHeaders.length,
          }),
          text: _fmtHeaders(log.requestHeaders),
        ),
      if (log.responseHeaders.isNotEmpty)
        _CopyAction(
          key: 'res_headers',
          icon: Icons.arrow_downward_rounded,
          label: LocaleKeys.apiResponseHeaders.tr,
          preview: LocaleKeys.apiHeaderCount.trWith({
            'count': log.responseHeaders.length,
          }),
          text: _fmtHeaders(log.responseHeaders),
        ),
    ];

    final last = actions.length - 1;
    final endpoint = _extractCleanPath(
      log.url,
    ).split('/').where((e) => e.isNotEmpty).toList();
    final shortPath = endpoint.length > 2
        ? endpoint.sublist(endpoint.length - 2).join('/')
        : endpoint.join('/');

    // Action sheet kiểu iOS: nền grouped, thẻ lựa chọn bo góc, nút Đóng riêng.
    return MonitorThemeScope(
      child: Container(
        decoration: BoxDecoration(
          color: MonitorColors.pageBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 5,
                margin: const EdgeInsets.only(top: 8, bottom: 12),
                decoration: BoxDecoration(
                  color: MonitorColors.tertiaryText,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              BodyText(
                LocaleKeys.apiCopy.tr,
                17,
                color: MonitorColors.primaryText,
                weight: FontWeight.w600,
              ),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(
                  style: MonitorTextStyle.body(
                    13,
                    color: MonitorColors.secondaryText,
                  ),
                  children: [
                    TextSpan(
                      text: log.method,
                      style: TextStyle(
                        color: MonitorColors.methodColor(log.method),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const TextSpan(text: '  ·  '),
                    TextSpan(
                      text: log.statusText,
                      style: TextStyle(
                        color: log.isSuccess
                            ? MonitorColors.statusSuccess
                            : MonitorColors.statusError,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextSpan(text: '  ·  $shortPath'),
                  ],
                ),
                textScaler: TextScaler.noScaling,
                maxLines: 1,
                overflow: TextOverflow.fade,
              ),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    decoration: BoxDecoration(
                      color: MonitorColors.surface,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < actions.length; i++)
                          _buildRow(actions[i], showDivider: i != last),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Material(
                  color: MonitorColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    child: SizedBox(
                      height: 54,
                      width: double.infinity,
                      child: Center(
                        child: BodyText(
                          LocaleKeys.close.tr,
                          17,
                          color: MonitorColors.accent,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(_CopyAction action, {required bool showDivider}) {
    final copied = _lastCopied == action.key;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => _copy(action.key, action.text),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          foregroundDecoration: showDivider
              ? BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: MonitorColors.divider,
                      width: 0.5,
                    ),
                  ),
                )
              : null,
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: MonitorColors.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(action.icon, size: 17, color: MonitorColors.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BodyText(
                      action.label,
                      16,
                      color: MonitorColors.primaryText,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      action.preview,
                      textScaler: TextScaler.noScaling,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      style: MonitorTextStyle.mono(
                        11.5,
                        color: MonitorColors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: copied
                    ? Row(
                        key: const ValueKey('done'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                            color: MonitorColors.statusSuccess,
                          ),
                          const SizedBox(width: 4),
                          BodyText(
                            LocaleKeys.apiCopied.tr,
                            13,
                            color: MonitorColors.statusSuccess,
                            weight: FontWeight.w600,
                          ),
                        ],
                      )
                    : const CopyGlyph(key: ValueKey('copy'), size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CopyAction {
  final String key;
  final IconData icon;
  final String label;
  final String preview;
  final String text;

  const _CopyAction({
    required this.key,
    required this.icon,
    required this.label,
    required this.preview,
    required this.text,
  });
}
