part of 'api_log_tile.dart';

// Trang chi tiết một API (MonitorApiDetailPage).

class MonitorApiDetailPage extends StatefulWidget {
  final ApiLogItem log;
  const MonitorApiDetailPage({super.key, required this.log});

  @override
  State<MonitorApiDetailPage> createState() => _MonitorApiDetailPageState();
}

class _MonitorApiDetailPageState extends State<MonitorApiDetailPage> {
  void _openCopySheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      routeSettings: const RouteSettings(
        name: MonitorConstants.copyActionsSheet,
      ),
      builder: (_) => _CopyActionsSheet(log: widget.log),
    );
  }

  @override
  Widget build(BuildContext context) {
    final log = widget.log;
    final segs = _extractCleanPath(
      log.url,
    ).split('/').where((e) => e.isNotEmpty).toList();
    final title = segs.length > 2
        ? segs.sublist(segs.length - 2).join('/')
        : segs.join('/');

    return ValueListenableBuilder<bool>(
      valueListenable: MonitorColors.isDarkNotifier,
      builder: (context, value, child) {
        // iOS 26: nút tròn kính, tiêu đề giữa; thẻ tóm tắt + segmented tab +
        // nội dung trong thẻ trắng bo góc.
        return MonitorResponsiveDialogWrapper(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            toolbarHeight: 60,
            leadingWidth: 64,
            backgroundColor: MonitorColors.pageBackground,
            elevation: 0,
            scrolledUnderElevation: 0,
            surfaceTintColor: Colors.transparent,
            centerTitle: true,
            leading: Center(
              child: GlassCircleButton(
                icon: Icons.arrow_back_ios_new_rounded,
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
            // Hai đoạn cuối của đường dẫn: xuống tối đa 2 dòng, dài hơn thì
            // thu nhỏ cho vừa (AppBar mặc định cắt bằng "…").
            title: FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: BodyText(
                  title,
                  title.length > 24 ? 15 : 17,
                  color: MonitorColors.primaryText,
                  weight: FontWeight.w600,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.visible,
                ),
              ),
            ),
            actions: [
              _GlassGlyphButton(
                onTap: () => _openCopySheet(context),
                child: const CopyGlyph(size: 18),
              ),
              const SizedBox(width: 12),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _DetailSummaryCard(log: log),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _DetailTabsSection(log: log, isFullPage: true),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Nút tròn kính chứa widget icon tuỳ ý (vd. [CopyGlyph]).
class _GlassGlyphButton extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;
  const _GlassGlyphButton({required this.child, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      borderRadius: BorderRadius.circular(Glass.controlHeight),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox.square(
            dimension: Glass.controlHeight,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

/// Thẻ tóm tắt đầu trang Chi tiết: method + URL đầy đủ, dòng chỉ số, hàm gọi.
class _DetailSummaryCard extends StatelessWidget {
  final ApiLogItem log;
  const _DetailSummaryCard({required this.log});

  @override
  Widget build(BuildContext context) {
    final ts = log.timestamp;
    final time =
        '${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}:${ts.second.toString().padLeft(2, '0')}';
    final isError = !log.isSuccess;
    final meta = MonitorTextStyle.body(13, color: MonitorColors.secondaryText);
    final parts = <TextSpan>[
      TextSpan(
        text: log.statusText,
        style: meta.copyWith(
          color: isError
              ? MonitorColors.statusError
              : MonitorColors.statusSuccess,
          fontWeight: FontWeight.w600,
        ),
      ),
      TextSpan(
        text: fmtDuration(log.duration),
        style: meta.copyWith(
          color: isError
              ? MonitorColors.statusError
              : (log.isSlow
                    ? MonitorColors.statusSlow
                    : MonitorColors.primaryText),
          fontWeight: FontWeight.w600,
        ),
      ),
      if (log.hasResponseSize) TextSpan(text: log.responseSizeFormatted),
      TextSpan(text: _triggerLabel(log)),
      if (log.hasMultipleCalls) TextSpan(text: '×${log.callCount}'),
      TextSpan(text: time),
    ];
    final spans = <InlineSpan>[];
    for (var i = 0; i < parts.length; i++) {
      if (i > 0) spans.add(const TextSpan(text: '  ·  '));
      spans.add(parts[i]);
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: MonitorColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: _MethodBadge(method: log.method),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SelectionArea(
                  child: MonoText(
                    log.url,
                    12.5,
                    color: MonitorColors.primaryText,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(style: meta, children: spans),
            textScaler: TextScaler.noScaling,
          ),
          if (log.hasCallerName) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Icons.call_made_rounded,
                  size: 14,
                  color: MonitorColors.tertiaryText,
                ),
                const SizedBox(width: 6),
                Expanded(
                  // Chuỗi gọi đầy đủ (onInit → loadData…), xuống dòng nếu dài.
                  child: MonoText(
                    log.origin.chainLabel,
                    12,
                    color: MonitorColors.secondaryText,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailTabsSection extends StatefulWidget {
  final ApiLogItem log;
  final bool isFullPage;
  const _DetailTabsSection({required this.log, this.isFullPage = false});

  @override
  State<_DetailTabsSection> createState() => _DetailTabsSectionState();
}

class _DetailTabsSectionState extends State<_DetailTabsSection> {
  late int _tab;

  @override
  void initState() {
    super.initState();
    final log = widget.log;
    final hasResBody = log.responseBody != null && log.responseBody!.isNotEmpty;
    final hasReqPayload =
        (log.requestBody != null && log.requestBody!.isNotEmpty) ||
        _extractEffectiveQueryParams(log).isNotEmpty;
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
    final content = Container(
      decoration: BoxDecoration(
        color: MonitorColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: _buildContent(log, isFullPage: widget.isFullPage),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (log.isSlow) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: _SlowBanner(duration: log.duration),
          ),
          const SizedBox(height: 10),
        ],
        _TabBar(
          tabs: tabLabels,
          active: _tab,
          onTap: (i) => setState(() => _tab = i),
        ),
        const SizedBox(height: 10),
        if (widget.isFullPage) Expanded(child: content) else content,
      ],
    );
  }

  Widget _buildContent(ApiLogItem log, {bool isFullPage = false}) {
    switch (_tab) {
      case 0:
        return _RequestContent(log: log, isFullPage: isFullPage);
      case 1:
        return _ResponseContent(
          log: log,
          isFullPage: isFullPage,
          onSwitchToRequestTab: () => setState(() => _tab = 0),
        );
      case 2:
        return isFullPage
            ? SingleChildScrollView(child: _TimelineContent(log: log))
            : _TimelineContent(log: log);
      case 3:
        return isFullPage
            ? SingleChildScrollView(child: _HeadersContent(log: log))
            : _HeadersContent(log: log);
      default:
        return const SizedBox();
    }
  }
}
