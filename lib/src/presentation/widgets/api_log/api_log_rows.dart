part of 'api_log_tile.dart';

// Dòng thu gọn của log API (thường + compact).

// ─── Collapsed row ────────────────────────────────────────────────────────────

class _CollapsedRow extends StatelessWidget {
  final ApiLogItem log;
  final Color statusColor;
  final bool expanded;
  final bool showOrder;
  final bool showScreenBadge;
  final int? lane;
  final bool showFullUrl;
  final bool hideWebPage;
  final VoidCallback onTap;

  const _CollapsedRow({
    this.hideWebPage = false,
    required this.log,
    required this.statusColor,
    required this.expanded,
    required this.showOrder,
    required this.showScreenBadge,
    this.lane,
    required this.showFullUrl,
    required this.onTap,
  });

  static const double _hPad = 16;
  static const double _methodWidth = 48;

  /// Lề trái của nội dung (sau cột method) — dùng cho đường kẻ thụt lề.
  static const double contentInset = _hPad + _methodWidth;

  /// Tiêu đề API: phần cuối của đường dẫn, chữ hệ thống, to và đậm để dễ quét.
  /// Tiền tố (vd. /api/client/page/) chỉ hiện khi mở rộng hoặc showFullUrl.
  static Widget _buildTitle(String url, bool expanded, bool showFullUrl) {
    final clean = url.trim();
    final segments = clean.split('/').where((s) => s.isNotEmpty).toList();
    final titleStyle = MonitorTextStyle.body(
      16,
      color: MonitorColors.primaryText,
      weight: FontWeight.w600,
    ).copyWith(height: 1.25, letterSpacing: -0.2);

    if (segments.length <= 2 || showFullUrl) {
      return Text(clean, textScaler: TextScaler.noScaling, style: titleStyle);
    }

    final prefix = '/${segments.sublist(0, segments.length - 2).join('/')}/';
    final endpoint = segments.sublist(segments.length - 2).join('/');

    return Text.rich(
      TextSpan(
        children: [
          if (expanded)
            TextSpan(
              text: prefix,
              style: MonitorTextStyle.body(
                13,
                color: MonitorColors.tertiaryText,
              ),
            ),
          TextSpan(text: endpoint, style: titleStyle),
        ],
      ),
      textScaler: TextScaler.noScaling,
    );
  }

  @override
  Widget build(BuildContext context) {
    final siblingInfo = _analyzeSiblingEndpoint(log);
    final payloadRow = _buildPayloadRow(context, log);
    final displayUrl = showFullUrl ? log.url : _extractCleanPath(log.url);

    final ts = log.timestamp;
    final timeStr =
        '${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}:${ts.second.toString().padLeft(2, '0')}';
    final isError = !log.isSuccess;
    final String? errorMessage = log.errorMessage;
    final statusText = log.statusText;
    final muted = MonitorColors.secondaryText;
    final durationColor = isError
        ? MonitorColors.statusError
        : (log.isSlow ? MonitorColors.statusSlow : MonitorColors.primaryText);

    // Dòng meta: secondaryLabel, ngăn bằng "·". Status: xanh lá khi 2xx,
    // đỏ khi lỗi. "lần i/n" cam khi các lần gọi có params khác nhau.
    final metaStyle = MonitorTextStyle.body(13, color: muted);
    // Lỗi: kèm ý nghĩa của mã ("401 · Chưa đăng nhập / hết phiên") để
    // tester đọc được không cần tra mã HTTP. Chậm: nhãn "Chậm" màu cam.
    final meaning = isError ? StatusMeaning.of(log.statusCode) : null;
    final metaParts = <TextSpan>[
      TextSpan(
        text: meaning == null ? statusText : '$statusText $meaning',
        style: metaStyle.copyWith(
          color: isError
              ? MonitorColors.statusError
              : MonitorColors.statusSuccess,
          fontWeight: FontWeight.w600,
        ),
      ),
      if (!isError && log.isSlow)
        TextSpan(
          text: LocaleKeys.apiSlowTag.tr,
          style: metaStyle.copyWith(
            color: MonitorColors.statusSlow,
            fontWeight: FontWeight.w600,
          ),
        ),
      if (siblingInfo.hasMultipleCallsToEndpoint)
        TextSpan(
          text: LocaleKeys.apiCallIndex.trWith({
            'index': siblingInfo.currentCallIndex,
            'total': siblingInfo.siblings.length,
          }),
          style: siblingInfo.hasParamDiffs
              ? metaStyle.copyWith(
                  color: MonitorColors.diff,
                  fontWeight: FontWeight.w600,
                )
              : null,
        )
      else if (log.hasMultipleCalls)
        TextSpan(text: '×${log.callCount}'),
      if (showScreenBadge)
        TextSpan(text: MonitorController.formatRouteName(log.screen)),
      if (log.hasResponseSize) TextSpan(text: log.responseSizeFormatted),
      // Giai đoạn gọi (ngắn); chuỗi hàm gọi đầy đủ ở phần mở rộng.
      TextSpan(text: _triggerLabel(log, withWebPage: !hideWebPage)),
    ];
    final metaSpans = <InlineSpan>[];
    for (int i = 0; i < metaParts.length; i++) {
      if (i > 0) metaSpans.add(const TextSpan(text: '  ·  '));
      metaSpans.add(metaParts[i]);
    }

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(_hPad, 10, 6, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _methodWidth,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: _MethodBadge(method: log.method),
                  ),
                ),
                Expanded(child: _buildTitle(displayUrl, expanded, showFullUrl)),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: BodyText(
                    fmtDuration(log.duration),
                    15,
                    color: durationColor,
                    weight: isError || log.isSlow
                        ? FontWeight.w600
                        : FontWeight.w500,
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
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
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      color: MonitorColors.tertiaryText,
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
            // Câu báo lỗi máy chủ trả về — điều tester cần nhất khi API lỗi.
            if (errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(left: _methodWidth, top: 4),
                child: BodyText(
                  _listValue(errorMessage, max: StatusMeaning.maxMessage),
                  14,
                  color: MonitorColors.statusError,
                  weight: FontWeight.w500,
                ),
              ),
            if (payloadRow != null)
              Padding(
                padding: const EdgeInsets.only(left: _methodWidth, top: 5),
                child: payloadRow,
              ),
            Padding(
              padding: const EdgeInsets.only(
                left: _methodWidth,
                top: 5,
                right: 8,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(style: metaStyle, children: metaSpans),
                      textScaler: TextScaler.noScaling,
                      // Dài thì xuống dòng — không cắt thành "…".
                    ),
                  ),
                  const SizedBox(width: 8),
                  BodyText(timeStr, 13, color: MonitorColors.tertiaryText),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Đường kẻ phân cách 0.5px ở đáy, thụt lề trái như UITableView.
class _InsetDividerDecoration extends Decoration {
  final Color color;
  final double inset;
  const _InsetDividerDecoration({required this.color, required this.inset});

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _InsetDividerPainter(color, inset);
}

class _InsetDividerPainter extends BoxPainter {
  final Color color;
  final double inset;
  _InsetDividerPainter(this.color, this.inset);

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null) return;
    final y = offset.dy + size.height - 0.25;
    canvas.drawLine(
      Offset(offset.dx + inset, y),
      Offset(offset.dx + size.width, y),
      Paint()
        ..color = color
        ..strokeWidth = 0.5,
    );
  }
}

class _CompactCollapsedRow extends StatelessWidget {
  final ApiLogItem log;
  final Color statusColor;
  final bool expanded;
  final bool showFullUrl;
  final VoidCallback onTap;

  const _CompactCollapsedRow({
    required this.log,
    required this.statusColor,
    required this.expanded,
    required this.showFullUrl,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final compactPayloadRow = _buildCompactPayloadRow(log);
    final methodColor = MonitorColors.methodColor(log.method);

    final ts = log.timestamp;
    final timeStr =
        '${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}:${ts.second.toString().padLeft(2, '0')}';

    // Shorten URL path (clean endpoint path without query string)
    String displayUrl = log.url;
    if (!showFullUrl) {
      displayUrl = _extractCleanPath(log.url);
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Row 1: Method Badge + Status Code + Duration + Multi-call count + Spacer + Timestamp + Detail button + Expand
            Row(
              children: [
                // Method Badge
                BodyText(
                  log.method,
                  12,
                  color: methodColor,
                  weight: FontWeight.w700,
                ),
                const SizedBox(width: 6),
                // Status Code
                BodyText(
                  log.statusText,
                  12,
                  color: log.isSuccess
                      ? MonitorColors.statusSuccess
                      : MonitorColors.statusError,
                  weight: FontWeight.w600,
                ),
                const SizedBox(width: 5),
                // Duration
                BodyText(
                  fmtDuration(log.duration),
                  12,
                  color: log.isSlow
                      ? MonitorColors.statusSlow
                      : MonitorColors.secondaryText,
                ),
                if (log.hasMultipleCalls) ...[
                  const SizedBox(width: 4),
                  _CallCountBadge(count: log.callCount),
                ],
                const Spacer(),
                BodyText(timeStr, 12, color: MonitorColors.tertiaryText),
                const SizedBox(width: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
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
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.open_in_new_rounded,
                      color: MonitorColors.secondaryText,
                      size: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  expanded ? Icons.expand_less : Icons.expand_more,
                  color: MonitorColors.secondaryText,
                  size: 13,
                ),
              ],
            ),
            const SizedBox(height: 4),
            // Row 2: Full-width URL
            BodyText(
              displayUrl,
              14,
              color: MonitorColors.primaryText,
              weight: FontWeight.w600,
            ),
            if (compactPayloadRow != null) ...[
              const SizedBox(height: 3),
              compactPayloadRow,
            ],
          ],
        ),
      ),
    );
  }
}
