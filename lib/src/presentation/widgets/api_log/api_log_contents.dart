part of 'api_log_tile.dart';

// Nội dung tab Request / Response / Headers.

// ─── Request content ──────────────────────────────────────────────────────────

class _RequestContent extends StatelessWidget {
  final ApiLogItem log;
  final bool isFullPage;
  const _RequestContent({required this.log, this.isFullPage = false});

  @override
  Widget build(BuildContext context) {
    final siblingInfo = _analyzeSiblingEndpoint(log);
    final effectiveQuery = _extractEffectiveQueryParams(log);
    final bodyMapParams = _extractBodyMapParams(log);
    final diffKeys = siblingInfo.diffKeys;
    final hasQuery = effectiveQuery.isNotEmpty;
    final hasBody = log.requestBody != null && log.requestBody!.isNotEmpty;

    final topContent = [
      if (siblingInfo.hasMultipleCallsToEndpoint)
        _SiblingRequestComparisonCard(info: siblingInfo),
      // URL row: label + copy url + copy cURL
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _SectionLabel(LocaleKeys.apiEndpointUrl.tr),
          const Spacer(),
          _InlineCopyBtn(text: log.url),
        ],
      ),
      const SizedBox(height: 5),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: MonitorColors.expandedDetailBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _MethodBadge(method: log.method),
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
      ),
      if (hasQuery) ...[
        const SizedBox(height: 10),
        _SectionRow(
          label: LocaleKeys.apiQueryParamsTitle.trWith({
            'count': effectiveQuery.length,
          }),
          copyText: _fmtParams(effectiveQuery),
        ),
        const SizedBox(height: 5),
        _KVTable(entries: effectiveQuery.entries.toList(), diffKeys: diffKeys),
      ],
      if (bodyMapParams.isNotEmpty) ...[
        const SizedBox(height: 10),
        _SectionRow(
          label: LocaleKeys.apiBodyParamsTitle.trWith({
            'count': bodyMapParams.length,
          }),
          copyText: bodyMapParams.entries
              .map((e) => '${e.key}: ${e.value}')
              .join('\n'),
        ),
        const SizedBox(height: 5),
        _KVTable(entries: bodyMapParams.entries.toList(), diffKeys: diffKeys),
      ],
    ];

    if (!isFullPage) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...topContent,
            if (hasBody) ...[
              const SizedBox(height: 10),
              _SectionLabel(LocaleKeys.apiRawBody.tr),
              const SizedBox(height: 5),
              _BodyBlock(text: log.requestBody!),
            ],
            if (!hasQuery && !hasBody) ...[
              const SizedBox(height: 8),
              BodyText(
                LocaleKeys.apiNoRequestData.tr,
                11,
                color: MonitorColors.secondaryText,
              ),
            ],
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...topContent,
          if (hasBody) ...[
            const SizedBox(height: 10),
            _SectionLabel(LocaleKeys.apiRawBody.tr),
            const SizedBox(height: 5),
            Expanded(
              child: _BodyBlock(text: log.requestBody!, fillHeight: true),
            ),
          ],
          if (!hasQuery && !hasBody) ...[
            const SizedBox(height: 8),
            BodyText(
              LocaleKeys.apiNoRequestData.tr,
              11,
              color: MonitorColors.secondaryText,
            ),
          ],
        ],
      ),
    );
  }
}

// ─── cURL copy button ─────────────────────────────────────────────────────────

class _CurlCopyButton extends StatefulWidget {
  final String curl;
  const _CurlCopyButton({required this.curl});

  @override
  State<_CurlCopyButton> createState() => _CurlCopyButtonState();
}

class _CurlCopyButtonState extends State<_CurlCopyButton> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.curl));
    setState(() => _copied = true);
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    return _ActionPill(
      icon: _copied ? Icons.check_rounded : Icons.terminal_rounded,
      label: _copied ? LocaleKeys.apiCurlCopied.tr : 'cURL',
      onTap: _copy,
      accent: !_copied,
      color: _copied ? MonitorColors.statusSuccess : null,
    );
  }
}

/// Lý do không có nội dung phản hồi — nói rõ thay vì chỉ "không có".
String _noBodyText(ApiLogItem log) {
  final tracker = log.trackerName;
  if (tracker != null) {
    return LocaleKeys.apiNoBodyTracker.trWith({'name': tracker});
  }
  final code = log.statusCode;
  if (code == 204 || code == 205 || code == 304) {
    return LocaleKeys.apiNoBodyStatus.trWith({'code': code});
  }
  if (log.isWeb) {
    String? type;
    for (final e in log.responseHeaders.entries) {
      if (e.key.toLowerCase() == 'content-type') type = e.value;
    }
    if (type != null &&
        !RegExp(r'json|text|xml|javascript|form').hasMatch(type)) {
      return LocaleKeys.apiNoBodyBinary.trWith({'type': type.split(';').first});
    }
  }
  return LocaleKeys.apiNoResponseBody.tr;
}

class _ResponseContent extends StatelessWidget {
  final ApiLogItem log;
  final bool isFullPage;
  final VoidCallback? onSwitchToRequestTab;

  const _ResponseContent({
    required this.log,
    this.isFullPage = false,
    this.onSwitchToRequestTab,
  });

  @override
  Widget build(BuildContext context) {
    final hasBody = log.responseBody != null && log.responseBody!.isNotEmpty;
    final hasParams = _extractAllParamsMap(log).isNotEmpty;

    if (isFullPage) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hasParams)
              _QuickParamsStrip(
                log: log,
                onOpenRequestTab: onSwitchToRequestTab,
              ),
            if (hasBody)
              Expanded(
                child: _BodyBlock(text: log.responseBody!, fillHeight: true),
              )
            else
              Padding(
                padding: const EdgeInsets.all(8),
                child: BodyText(
                  _noBodyText(log),
                  11,
                  color: MonitorColors.secondaryText,
                ),
              ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasParams)
            _QuickParamsStrip(log: log, onOpenRequestTab: onSwitchToRequestTab),
          if (hasBody)
            _BodyBlock(text: log.responseBody!)
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: BodyText(
                _noBodyText(log),
                11,
                color: MonitorColors.secondaryText,
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Headers content ──────────────────────────────────────────────────────────

class _HeadersContent extends StatelessWidget {
  final ApiLogItem log;
  const _HeadersContent({required this.log});

  @override
  Widget build(BuildContext context) {
    final hasReqHeaders = log.requestHeaders.isNotEmpty;
    final hasResHeaders = log.responseHeaders.isNotEmpty;

    if (!hasReqHeaders && !hasResHeaders) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: BodyText(
          LocaleKeys.apiNoHeaders.tr,
          11,
          color: MonitorColors.secondaryText,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasReqHeaders) ...[
            _SectionRow(
              label: LocaleKeys.apiRequestHeadersTitle.tr,
              copyText: _fmtHeaders(log.requestHeaders),
            ),
            const SizedBox(height: 6),
            _KVTable(entries: log.requestHeaders.entries.toList()),
          ],
          if (hasReqHeaders && hasResHeaders) const SizedBox(height: 14),
          if (hasResHeaders) ...[
            _SectionRow(
              label: LocaleKeys.apiResponseHeadersTitle.tr,
              copyText: _fmtHeaders(log.responseHeaders),
            ),
            const SizedBox(height: 6),
            _KVTable(entries: log.responseHeaders.entries.toList()),
          ],
        ],
      ),
    );
  }
}
