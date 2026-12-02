part of 'monitor_dashboard_page.dart';

/// Sheet "Nhật ký màn" (bấm một màn trên bản đồ): API & lỗi của riêng màn đó,
/// cùng phong cách iOS với dashboard — nền xám nhóm, danh sách thẻ trắng bo
/// góc, segmented dạng viên, ô tìm kiếm bo tròn.
class _ScreenLogsSheet extends StatefulWidget {
  final String route;
  final List<ApiLogItem> apis;
  final List<ErrorLogItem> errors;

  const _ScreenLogsSheet({
    required this.route,
    required this.apis,
    required this.errors,
  });

  @override
  State<_ScreenLogsSheet> createState() => _ScreenLogsSheetState();
}

class _ScreenLogsSheetState extends State<_ScreenLogsSheet> {
  int _tab = 0; // 0 = API, 1 = Lỗi
  String _query = '';

  @override
  void initState() {
    super.initState();
    // Màn không có API nhưng có lỗi → mở thẳng tab Lỗi.
    if (widget.apis.isEmpty && widget.errors.isNotEmpty) _tab = 1;
  }

  @override
  Widget build(BuildContext context) {
    final apis = widget.apis;
    final errors = widget.errors;
    final failed = apis.where((a) => !a.isSuccess).length;
    final slow = apis.where((a) => a.isSuccess && a.isSlow).length;
    final avg = apis.isEmpty
        ? 0
        : apis.fold<int>(0, (s, a) => s + a.duration) ~/ apis.length;
    final filtered =
        (_query.isEmpty
                ? apis
                : apis.where((l) => l.matchesQuery(_query)).toList())
            .reversed
            .toList();
    final mq = MediaQuery.of(context);

    final summary = <(String, Color?)>[
      ('${apis.length} API', null),
      if (apis.isNotEmpty)
        (LocaleKeys.sheetAvgDuration.trWith({'value': _ms(avg)}), null),
      if (slow > 0)
        (
          LocaleKeys.apiCountSlow.trWith({'count': slow}),
          MonitorColors.statusSlow,
        ),
      if (failed > 0)
        (
          LocaleKeys.sheetApiErrorCount.trWith({'count': failed}),
          MonitorColors.statusError,
        ),
      if (errors.isNotEmpty)
        (
          LocaleKeys.sheetFlutterErrorCount.trWith({'count': errors.length}),
          MonitorColors.statusError,
        ),
    ];

    return Container(
      height: mq.size.height * 0.85,
      decoration: BoxDecoration(
        color: MonitorColors.pageBackground,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Glass.cardRadius),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Thanh kéo
          Center(
            child: Container(
              width: 36,
              height: 5,
              margin: const EdgeInsets.only(top: 6, bottom: 8),
              decoration: BoxDecoration(
                color: MonitorColors.tertiaryText.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          // Tiêu đề
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 16, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BodyText(
                        LocaleKeys.sheetScreenLogsTitle.tr,
                        13,
                        color: MonitorColors.secondaryText,
                      ),
                      const SizedBox(height: 2),
                      BodyText(
                        MonitorController.formatRouteName(widget.route),
                        24,
                        color: MonitorColors.primaryText,
                        weight: FontWeight.w700,
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        children: [
                          for (var i = 0; i < summary.length; i++)
                            BodyText(
                              i == 0 ? summary[i].$1 : ' · ${summary[i].$1}',
                              13.5,
                              color:
                                  summary[i].$2 ?? MonitorColors.secondaryText,
                              weight: summary[i].$2 != null
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                GlassCircleButton(
                  icon: Icons.close_rounded,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Segmented
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _PillSegmented(
              selected: _tab,
              onChanged: (i) => setState(() => _tab = i),
              segments: [
                ('API', apis.length, null),
                (
                  LocaleKeys.segmentErrors.tr,
                  errors.length,
                  errors.isNotEmpty ? MonitorColors.statusError : null,
                ),
              ],
            ),
          ),
          if (_tab == 0 && apis.isNotEmpty) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _SheetSearchField(
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Expanded(
            child: _tab == 0
                ? (filtered.isEmpty
                      ? _SheetEmpty(
                          icon: Icons.api_rounded,
                          text: _query.isEmpty
                              ? LocaleKeys.sheetNoApiOnScreen.tr
                              : LocaleKeys.sheetNoApiMatch.trWith({
                                  'query': _query,
                                }),
                        )
                      : _GroupedList(
                          count: filtered.length,
                          bottom: mq.padding.bottom,
                          itemBuilder: (i, last) => ApiLogTile(
                            key: ValueKey(filtered[i].id),
                            log: filtered[i],
                            showOrder: false,
                            showScreenBadge: false,
                            showDivider: !last,
                          ),
                        ))
                : (errors.isEmpty
                      ? _SheetEmpty(
                          icon: Icons.check_circle_outline_rounded,
                          text: LocaleKeys.sheetNoErrorsOnScreen.tr,
                        )
                      : ListView.builder(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            0,
                            16,
                            16 + mq.padding.bottom,
                          ),
                          itemCount: errors.length,
                          itemBuilder: (_, i) => _ErrorLogTile(
                            error: errors[errors.length - 1 - i],
                          ),
                        )),
          ),
        ],
      ),
    );
  }

  static String _ms(int ms) =>
      ms >= 1000 ? '${(ms / 1000).toStringAsFixed(1)}s' : '${ms}ms';
}

/// Danh sách nhóm kiểu iOS: một thẻ trắng bo góc chứa các dòng.
class _GroupedList extends StatelessWidget {
  final int count;
  final double bottom;
  final Widget Function(int index, bool isLast) itemBuilder;

  const _GroupedList({
    required this.count,
    required this.bottom,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final last = count - 1;
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottom),
      itemCount: count,
      itemBuilder: (_, i) => ClipRRect(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(i == 0 ? Glass.cardRadius : 0),
          bottom: Radius.circular(i == last ? Glass.cardRadius : 0),
        ),
        child: ColoredBox(
          color: MonitorColors.surface,
          child: itemBuilder(i, i == last),
        ),
      ),
    );
  }
}

/// Segmented dạng viên (giống bộ lọc ở dashboard), giãn đều.
class _PillSegmented extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onChanged;
  final List<(String label, int count, Color? tint)> segments;

  const _PillSegmented({
    required this.selected,
    required this.onChanged,
    required this.segments,
  });

  @override
  Widget build(BuildContext context) {
    final lens = MonitorColors.isDark ? const Color(0xFF636366) : Colors.white;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: MonitorColors.dropdownBg,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        children: [
          for (var i = 0; i < segments.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                    color: selected == i ? lens : Colors.transparent,
                    borderRadius: BorderRadius.circular(100),
                    boxShadow: selected == i
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      BodyText(
                        segments[i].$1,
                        14,
                        color: MonitorColors.primaryText,
                        weight: selected == i
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                      const SizedBox(width: 5),
                      BodyText(
                        '${segments[i].$2}',
                        14,
                        color: segments[i].$3 ?? MonitorColors.secondaryText,
                        weight: segments[i].$3 != null
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Ô tìm kiếm bo tròn nền trắng (như thanh tìm kiếm iOS trong sheet).
class _SheetSearchField extends StatefulWidget {
  final ValueChanged<String> onChanged;
  const _SheetSearchField({required this.onChanged});

  @override
  State<_SheetSearchField> createState() => _SheetSearchFieldState();
}

class _SheetSearchFieldState extends State<_SheetSearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: MonitorColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const SizedBox(width: 10),
          Icon(
            Icons.search_rounded,
            size: 19,
            color: MonitorColors.secondaryText,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Material(
              type: MaterialType.transparency,
              child: TextField(
                controller: _controller,
                onChanged: (v) {
                  setState(() {});
                  widget.onChanged(v);
                },
                cursorColor: MonitorColors.accent,
                style: MonitorTextStyle.body(
                  15,
                  color: MonitorColors.primaryText,
                ).copyWith(inherit: true),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: LocaleKeys.sheetSearchHint.tr,
                  hintStyle: MonitorTextStyle.body(
                    15,
                    color: MonitorColors.secondaryText,
                  ).copyWith(inherit: true),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ),
          if (_controller.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                _controller.clear();
                setState(() {});
                widget.onChanged('');
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Icon(
                  Icons.cancel_rounded,
                  size: 18,
                  color: MonitorColors.tertiaryText,
                ),
              ),
            )
          else
            const SizedBox(width: 10),
        ],
      ),
    );
  }
}

class _SheetEmpty extends StatelessWidget {
  final IconData icon;
  final String text;
  const _SheetEmpty({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: MonitorColors.dropdownBg,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 26, color: MonitorColors.secondaryText),
          ),
          const SizedBox(height: 10),
          BodyText(text, 14, color: MonitorColors.secondaryText),
        ],
      ),
    );
  }
}
