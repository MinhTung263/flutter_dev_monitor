part of 'api_log_tile.dart';

// Phần mở rộng của dòng API: tab, chân, nút, timeline.

// ─── Expanded detail (tabbed) ─────────────────────────────────────────────────

class _ExpandedDetail extends StatefulWidget {
  final ApiLogItem log;
  final VoidCallback? onCollapse;
  const _ExpandedDetail({required this.log, this.onCollapse});

  @override
  State<_ExpandedDetail> createState() => _ExpandedDetailState();
}

class _ExpandedDetailState extends State<_ExpandedDetail> {
  late int _tab;

  @override
  void initState() {
    super.initState();
    final log = widget.log;
    final hasResBody = log.responseBody != null && log.responseBody!.isNotEmpty;
    final hasReqPayload =
        (log.requestBody != null && log.requestBody!.isNotEmpty) ||
        _extractEffectiveQueryParams(log).isNotEmpty;
    // Open RESPONSE tab by default when response body exists (since QuickParamsStrip
    // shows request params right above the response!). Otherwise open REQUEST if present.
    _tab = (hasResBody || !log.isSuccess || !hasReqPayload) ? 1 : 0;
  }

  List<String> _buildTabLabels(ApiLogItem log) {
    final paramCount = _extractAllParamsMap(log).length;
    final hdrCount = log.requestHeaders.length + log.responseHeaders.length;
    return [
      paramCount > 0
          ? '${LocaleKeys.apiTabRequest.tr} $paramCount'
          : LocaleKeys.apiTabRequest.tr,
      LocaleKeys.apiTabResponse.tr,
      LocaleKeys.apiTabTimeline.tr,
      hdrCount > 0
          ? '${LocaleKeys.apiTabHeaders.tr} $hdrCount'
          : LocaleKeys.apiTabHeaders.tr,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final log = widget.log;
    final tabLabels = _buildTabLabels(log);
    // iOS 26: segmented control + nút tròn Copy, nội dung trong thẻ bo góc,
    // hàng nút capsule ở cuối.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (log.isSlow) ...[
            _SlowBanner(duration: log.duration),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: _TabBar(
                  tabs: tabLabels,
                  active: _tab,
                  onTap: (i) => setState(() => _tab = i),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: MonitorColors.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            clipBehavior: Clip.antiAlias,
            child: _buildContent(log),
          ),
          const SizedBox(height: 10),
          _ExpandedDetailFooter(
            log: log,
            onCollapse: widget.onCollapse,
            onCopy: () => _showCopySheet(context, log),
          ),
        ],
      ),
    );
  }

  void _showCopySheet(BuildContext context, ApiLogItem log) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      routeSettings: const RouteSettings(
        name: MonitorConstants.copyActionsSheet,
      ),
      builder: (_) => _CopyActionsSheet(log: log),
    );
  }

  Widget _buildContent(ApiLogItem log) {
    switch (_tab) {
      case 0:
        return _RequestContent(log: log);
      case 1:
        return _ResponseContent(
          log: log,
          onSwitchToRequestTab: () => setState(() => _tab = 0),
        );
      case 2:
        return _TimelineContent(log: log);
      case 3:
        return _HeadersContent(log: log);
      default:
        return const SizedBox();
    }
  }
}

// ─── Expanded detail footer ──────────────────────────────────────────────────

class _ExpandedDetailFooter extends StatelessWidget {
  final ApiLogItem log;
  final VoidCallback? onCollapse;
  final VoidCallback? onCopy;

  const _ExpandedDetailFooter({
    required this.log,
    this.onCollapse,
    this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final curl = _buildCurl(log);

    return Row(
      children: [
        // Cụm nút trái cuộn ngang được khi màn hẹp (không tràn).
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Mở màn chọn phần để copy (URL, cURL, params, body, headers).
                if (onCopy != null) ...[
                  _ActionPill(
                    leading: const CopyGlyph(size: 16),
                    label: LocaleKeys.apiCopy.tr,
                    accent: true,
                    onTap: onCopy!,
                  ),
                  const SizedBox(width: 8),
                ],
                _CurlCopyButton(curl: curl),
                const SizedBox(width: 8),
                _ActionPill(
                  icon: Icons.open_in_full_rounded,
                  label: LocaleKeys.apiDetails.tr,
                  onTap: () {
                    Navigator.of(context).push(
                      MonitorResponsiveRoute(
                        builder: (_) => MonitorApiDetailPage(log: log),
                        settings: const RouteSettings(
                          name: MonitorConstants.apiDetailPage,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        if (onCollapse != null) ...[
          const SizedBox(width: 8),
          _RoundIconButton(
            icon: Icons.keyboard_arrow_up_rounded,
            tooltip: LocaleKeys.collapse.tr,
            onTap: onCollapse!,
          ),
        ],
      ],
    );
  }
}

/// Nút capsule iOS (nền fill xám, chữ màu nhấn / chữ chính).
class _ActionPill extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final String label;
  final VoidCallback onTap;
  final bool accent;
  final Color? color;

  const _ActionPill({
    this.icon,
    this.leading,
    required this.label,
    required this.onTap,
    this.accent = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final fg =
        color ?? (accent ? MonitorColors.accent : MonitorColors.primaryText);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: MonitorColors.dropdownBg,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading ?? Icon(icon, size: 16, color: fg),
            const SizedBox(width: 5),
            BodyText(label, 14, color: fg, weight: FontWeight.w600),
          ],
        ),
      ),
    );
  }
}

/// Nút tròn nhỏ nền fill (Copy / chia sẻ).
class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;

  const _RoundIconButton({
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? '',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: MonitorColors.dropdownBg,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 18, color: MonitorColors.accent),
        ),
      ),
    );
  }
}

/// Pill bật/tắt nhỏ (WRAP, PRETTY, Đầu/Cuối) — nền tint khi bật.
class _TogglePill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  final IconData? icon;

  const _TogglePill({
    required this.label,
    required this.active,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final c = MonitorColors.accent;
    final fg = active ? c : MonitorColors.secondaryText;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: active ? c.withValues(alpha: 0.14) : MonitorColors.dropdownBg,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: fg),
              const SizedBox(width: 3),
            ],
            BodyText(label, 12, color: fg, weight: FontWeight.w600),
          ],
        ),
      ),
    );
  }
}

// ─── Tab bar ─────────────────────────────────────────────────────────────────

class _TabBar extends StatelessWidget {
  final List<String> tabs;
  final int active;
  final ValueChanged<int> onTap;

  const _TabBar({
    required this.tabs,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final lens = MonitorColors.isDark ? const Color(0xFF636366) : Colors.white;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: MonitorColors.dropdownBg,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int i = 0; i < tabs.length; i++)
              GestureDetector(
                onTap: () => onTap(i),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: active == i ? lens : Colors.transparent,
                    borderRadius: BorderRadius.circular(100),
                    boxShadow: active == i
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: BodyText(
                    tabs[i],
                    13,
                    color: MonitorColors.primaryText,
                    weight: active == i ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─── Timeline content (original) ─────────────────────────────────────────────

class _TimelineContent extends StatelessWidget {
  final ApiLogItem log;
  const _TimelineContent({required this.log});

  @override
  Widget build(BuildContext context) {
    final ts = log.timestamp;
    final timeStr =
        '${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}:${ts.second.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BodyText(
            LocaleKeys.apiTimelineTitle.tr,
            15,
            color: MonitorColors.primaryText,
            weight: FontWeight.w600,
          ),
          const SizedBox(height: 12),
          _TimelineStep(
            title: LocaleKeys.apiTimelineSend.tr,
            subtitle: LocaleKeys.apiTimelineSendDetail.tr,
            timeStr: timeStr,
            isFirst: true,
            color: MonitorColors.accent,
          ),
          if (log.waitMs != null && log.downloadMs != null) ...[
            _TimelineStep(
              title: LocaleKeys.apiTimelineWait.tr,
              subtitle: log.isSlow
                  ? '${LocaleKeys.apiTimelineWaitDetail.tr} '
                        '${LocaleKeys.apiTimelineNetworkSlow.tr}'
                  : LocaleKeys.apiTimelineWaitDetail.tr,
              timeStr: '+${fmtDuration(log.waitMs!)}',
              color: log.isSlow
                  ? MonitorColors.statusSlow
                  : MonitorColors.accent,
            ),
            _TimelineStep(
              title: LocaleKeys.apiTimelineDownload.tr,
              subtitle: log.hasResponseSize
                  ? '${LocaleKeys.apiTimelineDownloadDetail.tr} '
                        '(${log.responseSizeFormatted})'
                  : LocaleKeys.apiTimelineDownloadDetail.tr,
              timeStr: '+${fmtDuration(log.downloadMs!)}',
              color: MonitorColors.accent,
            ),
          ] else
            _TimelineStep(
              title: LocaleKeys.apiTimelineNetwork.tr,
              subtitle: log.isSlow
                  ? LocaleKeys.apiTimelineNetworkSlow.tr
                  : LocaleKeys.apiTimelineNetworkDetail.tr,
              timeStr: '+${fmtDuration(log.duration)}',
              color: log.isSlow
                  ? MonitorColors.statusSlow
                  : MonitorColors.accent,
            ),
          _TimelineStep(
            title: LocaleKeys.apiTimelineReceive.tr,
            subtitle: log.hasResponseSize
                ? 'HTTP ${log.statusText} · ${log.responseSizeFormatted}'
                : 'HTTP ${log.statusText}',
            timeStr: log.isSuccess
                ? LocaleKeys.apiTimelineDone.tr
                : LocaleKeys.apiTimelineError.tr,
            isLast: log.appMs == null,
            color: log.isSuccess
                ? MonitorColors.statusSuccess
                : MonitorColors.statusError,
          ),
          if (log.appMs != null)
            _TimelineStep(
              title: LocaleKeys.apiTimelineApp.tr,
              subtitle: log.appMs! >= 16
                  ? '${LocaleKeys.apiTimelineAppDetail.tr} '
                        '${LocaleKeys.apiTimelineAppSlow.tr}'
                  : LocaleKeys.apiTimelineAppDetail.tr,
              timeStr: '+${fmtDuration(log.appMs!)}',
              isLast: true,
              color: log.appMs! >= 16
                  ? MonitorColors.statusSlow
                  : MonitorColors.secondaryText,
            ),
          const SizedBox(height: 12),
          Container(color: MonitorColors.divider, height: 0.5),
          const SizedBox(height: 10),
          _LogFooter(log: log),
        ],
      ),
    );
  }
}
