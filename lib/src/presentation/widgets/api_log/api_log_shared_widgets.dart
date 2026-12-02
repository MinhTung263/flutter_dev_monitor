part of 'api_log_tile.dart';

// Widget dùng chung: nhãn mục, bảng KV, khối JSON, badge…

// ─── Shared widgets ───────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel(this.label);

  @override
  Widget build(BuildContext context) {
    return BodyText(
      _sentenceCase(label),
      13,
      color: MonitorColors.secondaryText,
      weight: FontWeight.w600,
    );
  }
}

/// "ENDPOINT URL" → "Endpoint URL", "QUERY PARAMS (3)" → "Query params (3)":
/// kiểu câu như iOS, giữ nguyên từ viết tắt ngắn (URL, API, JSON…).
String _sentenceCase(String s) {
  const keep = {'URL', 'API', 'JSON', 'ID', 'HTTP', 'CURL'};
  final words = s.split(' ');
  for (var i = 0; i < words.length; i++) {
    final w = words[i];
    if (keep.contains(w.toUpperCase())) {
      words[i] = w.toUpperCase() == 'CURL' ? 'cURL' : w.toUpperCase();
    } else if (w.toUpperCase() == w) {
      final lower = w.toLowerCase();
      words[i] = i == 0 && lower.isNotEmpty
          ? lower[0].toUpperCase() + lower.substring(1)
          : lower;
    }
  }
  return words.join(' ');
}

/// Section header row: label on left + optional copy button on right.
class _SectionRow extends StatelessWidget {
  final String label;
  final String copyText;

  const _SectionRow({required this.label, required this.copyText});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Nhãn dài (tiếng Việt) xuống dòng thay vì đẩy nút sao chép tràn ra.
        Expanded(child: _SectionLabel(label)),
        const SizedBox(width: 8),
        _InlineCopyBtn(text: copyText),
      ],
    );
  }
}

/// Small icon-only copy button with ✓ feedback.
class _InlineCopyBtn extends StatefulWidget {
  final String text;
  const _InlineCopyBtn({required this.text});

  @override
  State<_InlineCopyBtn> createState() => _InlineCopyBtnState();
}

class _InlineCopyBtnState extends State<_InlineCopyBtn> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    setState(() => _copied = true);
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _copy,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: CopyStateIcon(
          copied: _copied,
          size: 17,
          color: MonitorColors.accent,
        ),
      ),
    );
  }
}

class _KVTable extends StatelessWidget {
  final List<MapEntry<String, String>> entries;
  final Set<String> diffKeys;
  const _KVTable({required this.entries, this.diffKeys = const {}});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: MonitorColors.expandedDetailBg,
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (int i = 0; i < entries.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Container(height: 0.5, color: MonitorColors.divider),
              ),
            _KVTableRow(
              entry: entries[i],
              isDiff: diffKeys.contains(entries[i].key),
            ),
          ],
        ],
      ),
    );
  }
}

class _KVTableRow extends StatefulWidget {
  final MapEntry<String, String> entry;
  final bool isDiff;

  const _KVTableRow({required this.entry, this.isDiff = false});

  @override
  State<_KVTableRow> createState() => _KVTableRowState();
}

class _KVTableRowState extends State<_KVTableRow> {
  bool _copied = false;

  Future<void> _copyValue() async {
    await Clipboard.setData(ClipboardData(text: widget.entry.value));
    setState(() => _copied = true);
    await Future.delayed(const Duration(milliseconds: 1200));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final diffColor = MonitorColors.diff;
    final isDiff = widget.isDiff;

    return InkWell(
      onTap: _copyValue,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
              child: BodyText(
                widget.entry.key,
                13,
                color: isDiff ? diffColor : MonitorColors.secondaryText,
                weight: isDiff ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SelectionArea(
                child: MonoText(
                  widget.entry.value,
                  12.5,
                  color: isDiff ? diffColor : MonitorColors.primaryText,
                  weight: isDiff ? FontWeight.w700 : FontWeight.normal,
                ),
              ),
            ),
            const SizedBox(width: 6),
            CopyStateIcon(
              copied: _copied,
              size: 15,
              color: MonitorColors.tertiaryText,
            ),
          ],
        ),
      ),
    );
  }
}

class _BodyBlock extends StatefulWidget {
  final String text;
  final bool fillHeight;
  const _BodyBlock({required this.text, this.fillHeight = false});

  @override
  State<_BodyBlock> createState() => _BodyBlockState();
}

class _BodyBlockState extends State<_BodyBlock> {
  static final RegExp _jsonTokenRegExp = RegExp(
    r'("(?:\\.|[^"\\])*")(\s*:)|("(?:\\.|[^"\\])*")|\b(true|false|null)\b|(-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)',
  );

  bool _prettyJson = true;
  bool _wordWrap = false;
  bool _searchMode = false;
  bool _tallBox = false;
  String _searchQuery = '';
  late final ScrollController _scrollController;
  late final ScrollController _horizontalScrollController;

  late String _formattedText;
  late List<String> _lines;
  int _maxLineChars = 0;
  final List<int> _matchingLineIndices = [];
  int _currentMatchIndex = 0;

  bool _isAtTop = true;
  bool _isAtBottom = false;
  int _currentTopLine = 1;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController()..addListener(_onScrollChanged);
    _horizontalScrollController = ScrollController();
    _processText();
  }

  @override
  void didUpdateWidget(covariant _BodyBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _processText();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScrollChanged);
    _scrollController.dispose();
    _horizontalScrollController.dispose();
    super.dispose();
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final offset = pos.pixels;
    final maxExt = pos.maxScrollExtent;
    final atTop = offset <= 4.0;
    final atBottom = maxExt > 0 && offset >= (maxExt - 6.0);
    final estLine = ((offset / 18.5).floor() + 1).clamp(
      1,
      _lines.length.clamp(1, 999999),
    );

    if (atTop != _isAtTop ||
        atBottom != _isAtBottom ||
        (estLine - _currentTopLine).abs() >= 2) {
      setState(() {
        _isAtTop = atTop;
        _isAtBottom = atBottom;
        _currentTopLine = atBottom ? _lines.length : estLine;
      });
    }
  }

  Future<void> _scrollToTop() async {
    if (!_scrollController.hasClients) return;
    await _scrollController.animateTo(
      0.0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
    if (_horizontalScrollController.hasClients) {
      _horizontalScrollController.animateTo(
        0.0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    }
    if (mounted) {
      setState(() {
        _isAtTop = true;
        _isAtBottom = false;
        _currentTopLine = 1;
      });
    }
  }

  Future<void> _scrollToBottom() async {
    if (!_scrollController.hasClients) return;
    final target = _scrollController.position.maxScrollExtent;
    await _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
    // Ensure exact bottom landing even when wordWrap dynamically measures lines
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final finalExtent = _scrollController.position.maxScrollExtent;
      if ((_scrollController.offset - finalExtent).abs() > 2.0) {
        _scrollController.jumpTo(finalExtent);
      }
      setState(() {
        _isAtTop = false;
        _isAtBottom = true;
        _currentTopLine = _lines.length;
      });
    });
  }

  void _processText() {
    final raw = widget.text;
    // Chịu được BOM, tiền tố XSSI, JSON mã hoá hai lần và JSON bị cắt (phản
    // hồi lớn của trang web trong WebView).
    _formattedText = _prettyJson ? JsonPretty.format(raw) : raw;
    _lines = _formattedText.split('\n');
    int maxChars = 0;
    for (final line in _lines) {
      if (line.length > maxChars) maxChars = line.length;
    }
    _maxLineChars = maxChars;
    if (_searchQuery.isNotEmpty) {
      _performSearch(_searchQuery);
    }
  }

  void _performSearch(String query) {
    _matchingLineIndices.clear();
    _currentMatchIndex = 0;
    if (query.isEmpty) return;

    final lowerQuery = query.toLowerCase();
    for (int i = 0; i < _lines.length; i++) {
      if (_lines[i].toLowerCase().contains(lowerQuery)) {
        _matchingLineIndices.add(i);
      }
    }
  }

  void _scrollToMatch(int matchIndex) {
    if (_matchingLineIndices.isEmpty ||
        matchIndex >= _matchingLineIndices.length) {
      return;
    }
    final lineIdx = _matchingLineIndices[matchIndex];
    const double lineH = 18.5;
    final targetY = (lineIdx * lineH) - 60.0;
    if (_scrollController.hasClients) {
      final clamped = targetY.clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );
      _scrollController.animateTo(
        clamped,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _nextMatch() {
    if (_matchingLineIndices.isEmpty) return;
    setState(() {
      _currentMatchIndex =
          (_currentMatchIndex + 1) % _matchingLineIndices.length;
      _scrollToMatch(_currentMatchIndex);
    });
  }

  void _prevMatch() {
    if (_matchingLineIndices.isEmpty) return;
    setState(() {
      _currentMatchIndex =
          (_currentMatchIndex - 1 + _matchingLineIndices.length) %
          _matchingLineIndices.length;
      _scrollToMatch(_currentMatchIndex);
    });
  }

  void _appendSearchHighlightedSegment(
    List<InlineSpan> out,
    String segment,
    String lowerQuery,
    TextStyle style,
  ) {
    if (segment.isEmpty) return;
    if (lowerQuery.isEmpty) {
      out.add(TextSpan(text: segment, style: style));
      return;
    }

    final lowerSeg = segment.toLowerCase();
    int start = 0;
    while (true) {
      final index = lowerSeg.indexOf(lowerQuery, start);
      if (index == -1) {
        out.add(TextSpan(text: segment.substring(start), style: style));
        break;
      }
      if (index > start) {
        out.add(TextSpan(text: segment.substring(start, index), style: style));
      }
      out.add(
        TextSpan(
          text: segment.substring(index, index + lowerQuery.length),
          style: style.copyWith(
            backgroundColor: Colors.orange.withValues(alpha: 0.85),
            color: Colors.black,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
      start = index + lowerQuery.length;
    }
  }

  TextSpan _buildHighlightedLine(
    String line,
    String query,
    TextStyle baseStyle, {
    required bool isJson,
    required bool isDark,
  }) {
    final lowerQuery = query.toLowerCase();
    if (!isJson || line.length > 500) {
      final spans = <InlineSpan>[];
      _appendSearchHighlightedSegment(spans, line, lowerQuery, baseStyle);
      return TextSpan(children: spans);
    }

    final keyColor = MonitorColors.secondaryText;
    final strColor = isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D);
    final numColor = isDark ? const Color(0xFFFDBA74) : const Color(0xFFC2410C);
    final boolColor = isDark
        ? const Color(0xFFC4B5FD)
        : const Color(0xFF6D28D9);
    final punctStyle = baseStyle.copyWith(
      color: MonitorColors.secondaryText.withValues(alpha: 0.85),
    );

    final spans = <InlineSpan>[];
    int lastEnd = 0;

    for (final match in _jsonTokenRegExp.allMatches(line)) {
      if (match.start > lastEnd) {
        _appendSearchHighlightedSegment(
          spans,
          line.substring(lastEnd, match.start),
          lowerQuery,
          punctStyle,
        );
      }

      if (match.group(1) != null) {
        // JSON key + colon
        _appendSearchHighlightedSegment(
          spans,
          match.group(1)!,
          lowerQuery,
          baseStyle.copyWith(color: keyColor, fontWeight: FontWeight.w600),
        );
        _appendSearchHighlightedSegment(
          spans,
          match.group(2) ?? ':',
          lowerQuery,
          punctStyle,
        );
      } else if (match.group(3) != null) {
        // JSON string value
        _appendSearchHighlightedSegment(
          spans,
          match.group(3)!,
          lowerQuery,
          baseStyle.copyWith(color: strColor),
        );
      } else if (match.group(4) != null) {
        // true / false / null
        _appendSearchHighlightedSegment(
          spans,
          match.group(4)!,
          lowerQuery,
          baseStyle.copyWith(color: boolColor, fontWeight: FontWeight.w600),
        );
      } else if (match.group(5) != null) {
        // number
        _appendSearchHighlightedSegment(
          spans,
          match.group(5)!,
          lowerQuery,
          baseStyle.copyWith(color: numColor, fontWeight: FontWeight.w600),
        );
      }
      lastEnd = match.end;
    }

    if (lastEnd < line.length) {
      _appendSearchHighlightedSegment(
        spans,
        line.substring(lastEnd),
        lowerQuery,
        punctStyle,
      );
    }

    return TextSpan(children: spans);
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Widget _buildQuickJumpButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required bool isActive,
    required Color borderCol,
  }) {
    return _TogglePill(
      label: label,
      icon: icon,
      active: isActive,
      onTap: onTap,
    );
  }

  Widget _buildLineRow(
    int index, {
    required bool isJson,
    required bool isDark,
    required Color lineNumCol,
    required Color borderCol,
    required bool wrap,
  }) {
    final line = _lines[index];
    final isMatchedLine =
        _searchQuery.isNotEmpty && _matchingLineIndices.contains(index);
    final isCurrentActiveMatch =
        _matchingLineIndices.isNotEmpty &&
        _currentMatchIndex < _matchingLineIndices.length &&
        _matchingLineIndices[_currentMatchIndex] == index;

    final lineNumWidth = (_lines.length.toString().length * 7.5 + 14.0).clamp(
      28.0,
      60.0,
    );

    return Container(
      color: isCurrentActiveMatch
          ? Colors.orange.withValues(alpha: 0.18)
          : isMatchedLine
          ? Colors.yellow.withValues(alpha: 0.08)
          : Colors.transparent,
      padding: EdgeInsets.symmetric(horizontal: 6, vertical: wrap ? 2.0 : 0.0),
      child: Row(
        crossAxisAlignment: wrap
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: lineNumWidth,
            child: Padding(
              padding: EdgeInsets.only(top: wrap ? 1.5 : 0.0),
              child: Text(
                '${index + 1}',
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontFamily: MonitorTextStyle.monoFontFamily,
                  fontFamilyFallback: MonitorTextStyle.monoFallback,
                  fontSize: 9,
                  color: lineNumCol,
                  height: 1.2,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 1,
            height: 14,
            color: borderCol.withValues(alpha: 0.3),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: RichText(
              maxLines: wrap ? null : 1,
              softWrap: wrap,
              overflow: TextOverflow.visible,
              text: _buildHighlightedLine(
                line,
                _searchQuery,
                TextStyle(
                  fontFamily: MonitorTextStyle.monoFontFamily,
                  fontFamilyFallback: MonitorTextStyle.monoFallback,
                  fontSize: 10.5,
                  color: MonitorColors.primaryText,
                  height: wrap ? 1.35 : 1.1,
                ),
                isJson: isJson,
                isDark: isDark,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = MonitorColors.isDark;
    // Khối code kiểu iOS: nền secondarySystemGroupedBackground, góc 14,
    // không viền; thanh tiêu đề trong suốt, chỉ có đường kẻ mảnh.
    final headerBg = MonitorColors.surface;
    final bodyBg = isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFAFAFC);
    final borderCol = MonitorColors.divider;
    final lineNumCol = MonitorColors.secondaryText.withValues(alpha: 0.5);

    final isJson = JsonPretty.looksLikeJson(widget.text);
    final sizeStr = _formatSize(widget.text.length);
    final lineCount = _lines.length;
    final bool isLongContent = lineCount > 12;

    final double linesHeight = (_lines.length * 18.5) + 16.0;
    final double maxInlineHeight = _tallBox ? 580.0 : 340.0;
    final double boxHeight = linesHeight.clamp(80.0, maxInlineHeight);

    final Widget scrollableList = SelectionArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (_wordWrap) {
            return Scrollbar(
              controller: _scrollController,
              thumbVisibility: true,
              child: ListView.builder(
                controller: _scrollController,
                itemCount: _lines.length,
                padding: EdgeInsets.only(
                  top: 8,
                  bottom: isLongContent ? 34 : 8,
                ),
                itemBuilder: (context, index) => _buildLineRow(
                  index,
                  isJson: isJson,
                  isDark: isDark,
                  lineNumCol: lineNumCol,
                  borderCol: borderCol,
                  wrap: true,
                ),
              ),
            );
          }

          final double estimatedWidth = (_maxLineChars * 6.5 + 72.0).clamp(
            280.0,
            2400.0,
          );
          final double targetWidth =
              constraints.maxWidth.isFinite &&
                  constraints.maxWidth > estimatedWidth
              ? constraints.maxWidth
              : estimatedWidth;

          return Scrollbar(
            controller: _scrollController,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _horizontalScrollController,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: targetWidth,
                child: ListView.builder(
                  controller: _scrollController,
                  itemCount: _lines.length,
                  itemExtent: 18.5,
                  padding: EdgeInsets.only(
                    top: 8,
                    bottom: isLongContent ? 34 : 8,
                  ),
                  itemBuilder: (context, index) => _buildLineRow(
                    index,
                    isJson: isJson,
                    isDark: isDark,
                    lineNumCol: lineNumCol,
                    borderCol: borderCol,
                    wrap: false,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );

    final Widget codeContent = Container(
      decoration: BoxDecoration(
        color: bodyBg,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(7.2),
          bottomRight: Radius.circular(7.2),
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(child: scrollableList),
          if (lineCount > 15)
            Positioned(
              right: 10,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: MonitorColors.surface.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(100),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.35 : 0.08,
                      ),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MonoText(
                      'L$_currentTopLine/$lineCount',
                      12,
                      color: MonitorColors.secondaryText,
                      weight: FontWeight.w600,
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: _scrollToTop,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 1,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.vertical_align_top_rounded,
                              size: 15,
                              color: !_isAtTop
                                  ? MonitorColors.accent
                                  : MonitorColors.secondaryText.withValues(
                                      alpha: 0.4,
                                    ),
                            ),
                            const SizedBox(width: 1.5),
                            MonoText(
                              LocaleKeys.apiJumpTop.tr,
                              12,
                              color: !_isAtTop
                                  ? MonitorColors.accent
                                  : MonitorColors.secondaryText.withValues(
                                      alpha: 0.4,
                                    ),
                              weight: FontWeight.bold,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 10,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      color: borderCol,
                    ),
                    GestureDetector(
                      onTap: _scrollToBottom,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 1,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.vertical_align_bottom_rounded,
                              size: 15,
                              color: !_isAtBottom
                                  ? MonitorColors.accent
                                  : MonitorColors.secondaryText.withValues(
                                      alpha: 0.4,
                                    ),
                            ),
                            const SizedBox(width: 1.5),
                            MonoText(
                              LocaleKeys.apiJumpBottom.tr,
                              12,
                              color: !_isAtBottom
                                  ? MonitorColors.accent
                                  : MonitorColors.secondaryText.withValues(
                                      alpha: 0.4,
                                    ),
                              weight: FontWeight.bold,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!widget.fillHeight && lineCount > 22) ...[
                      Container(
                        width: 1,
                        height: 10,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        color: borderCol,
                      ),
                      GestureDetector(
                        onTap: () => setState(() => _tallBox = !_tallBox),
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 1,
                          ),
                          child: Icon(
                            _tallBox
                                ? Icons.unfold_less_rounded
                                : Icons.unfold_more_rounded,
                            size: 12,
                            color: _tallBox
                                ? MonitorColors.accent
                                : MonitorColors.secondaryText,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: bodyBg,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: widget.fillHeight ? MainAxisSize.max : MainAxisSize.min,
        children: [
          // ── Header Bar ──────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
            decoration: BoxDecoration(
              color: headerBg,
              border: Border(bottom: BorderSide(color: borderCol, width: 0.8)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // "JSON" và "18 dòng · 1.1KB" xếp 2 dòng; chữ tự thu nhỏ
                // khi quá hẹp — không cắt thành "…".
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BodyText(
                          isJson ? 'JSON' : LocaleKeys.apiText.tr,
                          13,
                          color: MonitorColors.primaryText,
                          weight: FontWeight.w600,
                        ),
                        Text(
                          '${LocaleKeys.apiLineCount.trWith({'count': lineCount})} · $sizeStr',
                          maxLines: 1,
                          textScaler: TextScaler.noScaling,
                          style: MonitorTextStyle.body(
                            11,
                            color: MonitorColors.secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                ConstrainedBox(
                  // Nhóm nút bên phải tối đa ~½ bề ngang màn; chữ bên trái
                  // ("JSON 12 dòng · 1.1KB") lấy hết phần còn lại.
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.5,
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isLongContent) ...[
                          _buildQuickJumpButton(
                            icon: Icons.vertical_align_top_rounded,
                            label: LocaleKeys.apiJumpTop.tr,
                            onTap: _scrollToTop,
                            isActive: !_isAtTop,
                            borderCol: borderCol,
                          ),
                          const SizedBox(width: 3),
                          _buildQuickJumpButton(
                            icon: Icons.vertical_align_bottom_rounded,
                            label: LocaleKeys.apiJumpBottom.tr,
                            onTap: _scrollToBottom,
                            isActive: !_isAtBottom,
                            borderCol: borderCol,
                          ),
                          const SizedBox(width: 4),
                        ],
                        _TogglePill(
                          label: LocaleKeys.apiWrap.tr,
                          active: _wordWrap,
                          onTap: () => setState(() => _wordWrap = !_wordWrap),
                        ),
                        const SizedBox(width: 4),
                        if (isJson) ...[
                          _TogglePill(
                            label: _prettyJson
                                ? LocaleKeys.apiPretty.tr
                                : LocaleKeys.apiRaw.tr,
                            active: _prettyJson,
                            onTap: () {
                              setState(() {
                                _prettyJson = !_prettyJson;
                                _processText();
                              });
                            },
                          ),
                          const SizedBox(width: 4),
                        ],
                        IconButton(
                          icon: Icon(
                            _searchMode
                                ? Icons.close_rounded
                                : Icons.search_rounded,
                            size: 18,
                            color: MonitorColors.accent,
                          ),
                          onPressed: () {
                            setState(() {
                              _searchMode = !_searchMode;
                              if (!_searchMode) {
                                _searchQuery = '';
                                _matchingLineIndices.clear();
                              }
                            });
                          },
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          padding: EdgeInsets.zero,
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          tooltip: LocaleKeys.apiSearch.tr,
                        ),
                        const SizedBox(width: 4),
                        _CopyButton(text: _formattedText),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Search Sub-Bar ──────────────────────────────────────────
          if (_searchMode)
            // Ô tìm kiếm kiểu iOS: capsule nền fill, kết quả "2/5", mũi tên.
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Container(
                height: 36,
                padding: const EdgeInsets.only(left: 10, right: 4),
                decoration: BoxDecoration(
                  color: MonitorColors.dropdownBg,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: MonitorColors.secondaryText,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        autofocus: true,
                        cursorColor: MonitorColors.accent,
                        style: MonitorTextStyle.body(
                          14,
                          color: MonitorColors.primaryText,
                        ).copyWith(inherit: true),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 8,
                          ),
                          hintText: LocaleKeys.searchResponsePlaceholder.tr,
                          hintStyle: MonitorTextStyle.body(
                            14,
                            color: MonitorColors.secondaryText,
                          ).copyWith(inherit: true),
                          border: InputBorder.none,
                        ),
                        onChanged: (val) {
                          setState(() {
                            _searchQuery = val;
                            _performSearch(val);
                            if (_matchingLineIndices.isNotEmpty) {
                              _scrollToMatch(0);
                            }
                          });
                        },
                      ),
                    ),
                    if (_searchQuery.isNotEmpty) ...[
                      BodyText(
                        _matchingLineIndices.isEmpty
                            ? '0/0'
                            : '${_currentMatchIndex + 1}/${_matchingLineIndices.length}',
                        13,
                        color: MonitorColors.secondaryText,
                      ),
                      GestureDetector(
                        onTap: _prevMatch,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.keyboard_arrow_up_rounded,
                            size: 22,
                            color: MonitorColors.accent,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: _nextMatch,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 22,
                            color: MonitorColors.accent,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

          // ── Virtualized Code Content (O(1) Memory & Rendering) ───────
          if (widget.fillHeight)
            Expanded(child: codeContent)
          else
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              height: boxHeight,
              child: codeContent,
            ),
        ],
      ),
    );
  }
}

class _CopyButton extends StatefulWidget {
  final String text;
  const _CopyButton({required this.text});

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    setState(() => _copied = true);
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _copy,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: _copied
              ? MonitorColors.statusSuccess.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Chỉ icon: copy riêng khối này (nút "Copy" có chữ ở trên mới mở
            // màn chọn phần để copy).
            CopyStateIcon(
              copied: _copied,
              size: 17,
              color: MonitorColors.accent,
            ),
          ],
        ),
      ),
    );
  }
}

class _MethodBadge extends StatelessWidget {
  final String method;
  const _MethodBadge({required this.method});

  @override
  Widget build(BuildContext context) {
    final upper = method.toUpperCase();
    return BodyText(
      upper == 'DELETE' ? 'DEL' : upper,
      12,
      color: MonitorColors.methodColor(upper),
      weight: FontWeight.w700,
    );
  }
}

class _CallCountBadge extends StatelessWidget {
  final int count;
  const _CallCountBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    return BodyText('×$count', 12, color: MonitorColors.secondaryText);
  }
}

class _SlowBanner extends StatelessWidget {
  final int duration;
  const _SlowBanner({required this.duration});

  @override
  Widget build(BuildContext context) {
    final c = MonitorColors.statusSlow;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.speed_rounded, color: c, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: BodyText(
              LocaleKeys.apiSlowWarning.trWith({
                'duration': fmtDuration(duration),
              }),
              13,
              color: c,
              weight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineStep extends StatelessWidget {
  final String title;
  final String subtitle;
  final String timeStr;
  final Color color;
  final bool isFirst;
  final bool isLast;

  const _TimelineStep({
    required this.title,
    required this.subtitle,
    required this.timeStr,
    required this.color,
    this.isFirst = false,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 14,
            child: Column(
              children: [
                const SizedBox(height: 4),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      decoration: BoxDecoration(
                        color: MonitorColors.divider,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BodyText(
                    title,
                    15,
                    color: MonitorColors.primaryText,
                    weight: FontWeight.w600,
                  ),
                  const SizedBox(height: 2),
                  BodyText(subtitle, 13, color: MonitorColors.secondaryText),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          BodyText(
            timeStr,
            13,
            color: MonitorColors.secondaryText,
            weight: FontWeight.w600,
          ),
        ],
      ),
    );
  }
}

class _LogFooter extends StatelessWidget {
  final ApiLogItem log;
  const _LogFooter({required this.log});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.layers_outlined,
              size: 15,
              color: MonitorColors.tertiaryText,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: BodyText(
                '${MonitorController.formatRouteName(log.screen)}  ·  '
                '${_triggerLabel(log)}',
                13,
                color: MonitorColors.secondaryText,
              ),
            ),
          ],
        ),
        if (log.hasCallerName) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.call_made_rounded,
                size: 15,
                color: MonitorColors.tertiaryText,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: SelectionArea(
                  child: MonoText(
                    log.origin.chainLabel,
                    12,
                    color: MonitorColors.secondaryText,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
