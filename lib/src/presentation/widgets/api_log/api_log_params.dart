part of 'api_log_tile.dart';

// Dải tham số nhanh + so sánh các lần gọi cùng endpoint.

// ─── Quick Params Strip (shown above Response so params are always visible) ──

class _QuickParamsStrip extends StatefulWidget {
  final ApiLogItem log;

  const _QuickParamsStrip({required this.log});

  @override
  State<_QuickParamsStrip> createState() => _QuickParamsStripState();
}

class _QuickParamsStripState extends State<_QuickParamsStrip> {
  bool _tableMode = false;
  bool _showAllChips = false;

  @override
  Widget build(BuildContext context) {
    final siblingInfo = _analyzeSiblingEndpoint(widget.log);
    final queryParams = _extractEffectiveQueryParams(widget.log);
    final bodyParams = _extractBodyMapParams(widget.log);
    final allParams = <String, String>{...queryParams, ...bodyParams};
    if (allParams.isEmpty && !siblingInfo.hasMultipleCallsToEndpoint) {
      return const SizedBox.shrink();
    }

    // Khác biệt có ý nghĩa lên trước, chữ ký đổi mỗi lần gọi (msToken,
    // X-Bogus…) xuống cuối và không tô màu "khác".
    final diffKeys = {for (final e in siblingInfo.meaningfulDiffs) e.key};
    final volatileKeys = {for (final e in siblingInfo.volatileDiffs) e.key};
    int rank(String k) => diffKeys.contains(k)
        ? 0
        : volatileKeys.contains(k)
        ? 2
        : 1;
    final entries = allParams.entries.toList()
      ..sort((a, b) => rank(a.key).compareTo(rank(b.key)));

    final diffColor = MonitorColors.diff;
    final hasDiff = diffKeys.isNotEmpty;
    final copyFormatted = entries.map((e) => '${e.key}: ${e.value}').join('\n');

    final int maxInitialChips = 6;
    final bool hasMoreChips = entries.length > maxInitialChips;
    final visibleChipEntries = (!_showAllChips && hasMoreChips)
        ? entries.take(maxInitialChips).toList()
        : entries;

    // Kiểu iOS: khối nền xám bo góc, tiêu đề kiểu câu, chip trắng không viền.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (siblingInfo.hasMultipleCallsToEndpoint && siblingInfo.hasParamDiffs)
          _SiblingRequestComparisonCard(info: siblingInfo),
        if (allParams.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 12),
            decoration: BoxDecoration(
              color: MonitorColors.expandedDetailBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text.rich(
                        TextSpan(
                          style: MonitorTextStyle.body(
                            13,
                            color: MonitorColors.secondaryText,
                            weight: FontWeight.w600,
                          ),
                          children: [
                            TextSpan(
                              text: LocaleKeys.apiParamsCount.trWith({
                                'count': entries.length,
                              }),
                            ),
                            if (queryParams.isNotEmpty && bodyParams.isNotEmpty)
                              TextSpan(
                                text:
                                    '  ·  ${LocaleKeys.apiParamsSplit.trWith({'query': queryParams.length, 'body': bodyParams.length})}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.normal,
                                ),
                              )
                            else if (bodyParams.isNotEmpty)
                              TextSpan(
                                text: '  ·  ${LocaleKeys.apiJsonBody.tr}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.normal,
                                ),
                              ),
                            if (hasDiff)
                              TextSpan(
                                text:
                                    '  ·  ${LocaleKeys.apiParamDiffCount.trWith({'count': diffKeys.length})}',
                                style: TextStyle(color: diffColor),
                              )
                            else if (siblingInfo.hasMultipleCallsToEndpoint)
                              TextSpan(
                                text:
                                    '  ·  ${LocaleKeys.apiCallIndexSame.trWith({'index': siblingInfo.currentCallIndex, 'total': siblingInfo.siblings.length})}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.normal,
                                ),
                              ),
                          ],
                        ),
                        textScaler: TextScaler.noScaling,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _TogglePill(
                      label: _tableMode
                          ? LocaleKeys.apiParamsTable.tr
                          : LocaleKeys.apiParamsChips.tr,
                      icon: _tableMode
                          ? Icons.table_rows_rounded
                          : Icons.grid_view_rounded,
                      active: _tableMode,
                      onTap: () => setState(() => _tableMode = !_tableMode),
                    ),
                    const SizedBox(width: 4),
                    _InlineCopyBtn(text: copyFormatted),
                  ],
                ),
                const SizedBox(height: 8),
                if (_tableMode)
                  _KVTable(entries: entries, diffKeys: diffKeys)
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final entry in visibleChipEntries)
                        _ParamChipItem(
                          paramKey: entry.key,
                          paramValue: entry.value,
                          isDiff: diffKeys.contains(entry.key),
                          isVolatile: volatileKeys.contains(entry.key),
                        ),
                      if (hasMoreChips)
                        GestureDetector(
                          onTap: () =>
                              setState(() => _showAllChips = !_showAllChips),
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 5,
                            ),
                            child: BodyText(
                              _showAllChips
                                  ? LocaleKeys.collapse.tr
                                  : LocaleKeys.apiShowMore.trWith({
                                      'count': entries.length - maxInitialChips,
                                    }),
                              13,
                              color: MonitorColors.accent,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ParamChipItem extends StatefulWidget {
  final String paramKey;
  final String paramValue;
  final bool isDiff;

  /// Chữ ký / nonce đổi mỗi lần gọi: chữ mờ, không tô màu "khác".
  final bool isVolatile;

  const _ParamChipItem({
    required this.paramKey,
    required this.paramValue,
    this.isDiff = false,
    this.isVolatile = false,
  });

  @override
  State<_ParamChipItem> createState() => _ParamChipItemState();
}

class _ParamChipItemState extends State<_ParamChipItem> {
  /// Giá trị dài hơn mức này thu gọn: phần đầu + "+N ký tự", chạm để mở.
  static const int _collapseAt = 48;
  static const int _collapsedChars = 32;

  bool _copied = false;
  bool _expanded = false;

  bool get _isLong => widget.paramValue.characters.length > _collapseAt;

  Future<void> _copy() async {
    await Clipboard.setData(
      ClipboardData(text: '${widget.paramKey}=${widget.paramValue}'),
    );
    setState(() => _copied = true);
    await Future.delayed(const Duration(milliseconds: 1200));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final diffColor = MonitorColors.diff;
    // Giá trị dài (token, chữ ký): phần đầu + "+N ký tự" (không "…"); chạm
    // để xem đủ / thu lại. Giá trị ngắn: chạm để chép. Giữ để chép mọi chip.
    final collapsed = _isLong && !_expanded;
    final chars = widget.paramValue.characters;
    final displayVal = collapsed
        ? chars.take(_collapsedChars).toString()
        : widget.paramValue;
    final valueColor = _copied
        ? MonitorColors.statusSuccess
        : widget.isDiff
        ? diffColor
        : widget.isVolatile
        ? MonitorColors.secondaryText
        : MonitorColors.primaryText;

    return GestureDetector(
      onTap: _isLong ? () => setState(() => _expanded = !_expanded) : _copy,
      onLongPress: _copy,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: widget.isDiff
              ? diffColor.withValues(alpha: 0.12)
              : MonitorColors.surface,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_copied) ...[
              Icon(
                Icons.check_circle_rounded,
                size: 14,
                color: MonitorColors.statusSuccess,
              ),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${widget.paramKey}=',
                      style: MonitorTextStyle.mono(
                        12.5,
                        color: widget.isDiff
                            ? diffColor
                            : MonitorColors.secondaryText,
                      ),
                    ),
                    TextSpan(
                      text: displayVal,
                      style: MonitorTextStyle.mono(
                        12.5,
                        color: valueColor,
                        weight: widget.isDiff
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    if (collapsed)
                      TextSpan(
                        text:
                            ' ${LocaleKeys.apiParamMoreChars.trWith({'count': chars.length - _collapsedChars})}',
                        style: MonitorTextStyle.mono(
                          11.5,
                          color: MonitorColors.accent,
                          weight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
                textScaler: TextScaler.noScaling,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SiblingRequestComparisonCard extends StatelessWidget {
  final _SiblingEndpointInfo info;

  const _SiblingRequestComparisonCard({required this.info});

  static String _clock(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

  static String _phase(ApiLogItem l) => _triggerLabel(l);

  @override
  Widget build(BuildContext context) {
    final diff = MonitorColors.diff;
    final n = info.siblings.length;
    final title = info.hasParamDiffs
        ? LocaleKeys.apiCompareCalls.trWith({'count': n})
        : LocaleKeys.apiCalledSameParams.trWith({'count': n});

    Widget headerCell(int i) {
      final l = info.siblings[i];
      final isCurrent = i + 1 == info.currentCallIndex;
      return Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BodyText(
              isCurrent
                  ? LocaleKeys.apiCallNumberViewing.trWith({'number': i + 1})
                  : LocaleKeys.apiCallNumber.trWith({'number': i + 1}),
              13,
              color: isCurrent
                  ? MonitorColors.accent
                  : MonitorColors.primaryText,
              weight: FontWeight.w600,
            ),
            BodyText(
              '${_clock(l.timestamp)} · ${_phase(l)}',
              11,
              color: MonitorColors.secondaryText,
            ),
          ],
        ),
      );
    }

    Widget valueCell(_ParamDiffEntry e, int i) {
      final v = e.allCallValues[i];
      final differs = v.value != e.currentValue;
      final isCurrent = v.isCurrent;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: differs || isCurrent
                ? diff.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          // Ô so sánh: giá trị dài thu gọn (xem đủ ở chip / chế độ Bảng).
          child: Text(
            _listValue(v.value, max: e.isVolatile ? 12 : 40),
            textScaler: TextScaler.noScaling,
            style: MonitorTextStyle.mono(
              12,
              color: differs || isCurrent ? diff : MonitorColors.primaryText,
              weight: isCurrent ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: MonitorColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: BodyText(
                    title,
                    15,
                    color: MonitorColors.primaryText,
                    weight: FontWeight.w600,
                  ),
                ),
                if (info.meaningfulDiffs.isNotEmpty)
                  BodyText(
                    LocaleKeys.apiParamsDiffer.trWith({
                      'count': info.meaningfulDiffs.length,
                    }),
                    13,
                    color: diff,
                    weight: FontWeight.w600,
                  ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(2, 0, 8, 6),
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              border: TableBorder(
                horizontalInside: BorderSide(
                  color: MonitorColors.divider,
                  width: 0.5,
                ),
              ),
              children: [
                TableRow(
                  children: [
                    if (info.hasParamDiffs) const SizedBox.shrink(),
                    for (var i = 0; i < n; i++) headerCell(i),
                  ],
                ),
                if (info.hasParamDiffs)
                  for (final e in info.diffEntries)
                    TableRow(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                          child: BodyText(
                            e.key,
                            13,
                            color: MonitorColors.secondaryText,
                          ),
                        ),
                        for (var i = 0; i < n; i++)
                          i < e.allCallValues.length
                              ? valueCell(e, i)
                              : const SizedBox.shrink(),
                      ],
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
