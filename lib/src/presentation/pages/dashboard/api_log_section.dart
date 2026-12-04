part of 'monitor_dashboard_page.dart';

// ─── API list (sliver, inset grouped) ─────────────────────────────────────────

class _SliverApiList extends StatelessWidget {
  final List<ApiLogItem> logs;
  final String selectedScreen;
  final bool oldestFirst;

  const _SliverApiList({
    required this.logs,
    required this.selectedScreen,
    required this.oldestFirst,
  });

  @override
  Widget build(BuildContext context) {
    final items = oldestFirst ? logs.reversed.toList() : logs;
    final last = items.length - 1;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList.builder(
        itemCount: items.length,
        itemBuilder: (_, i) {
          final item = items[i];
          // API của WebView: tên trang hiện MỘT lần làm tiêu đề nhóm mỗi khi
          // đổi trang, thay vì lặp lại ở từng dòng.
          final page = item.isWeb ? item.webPage : null;
          final pageHeader =
              page != null &&
              (i == 0 || !items[i - 1].isWeb || items[i - 1].webPage != page);
          final tile = ApiLogTile(
            key: ValueKey(item.id),
            log: item,
            showOrder: false,
            showScreenBadge: selectedScreen == MonitorConstants.allScreensKey,
            showDivider: i != last,
            hideWebPage: page != null,
          );
          return ClipRRect(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(i == 0 ? Glass.cardRadius : 0),
              bottom: Radius.circular(i == last ? Glass.cardRadius : 0),
            ),
            child: pageHeader
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _WebPageHeader(label: item.webPageLabel ?? page),
                      tile,
                    ],
                  )
                : tile,
          );
        },
      ),
    );
  }
}

/// Tiêu đề nhóm API theo trang web trong WebView (tên trang / đường dẫn).
class _WebPageHeader extends StatelessWidget {
  final String label;
  const _WebPageHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: MonitorColors.dropdownBg,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 7, 16, 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                Icons.language_rounded,
                size: 15,
                color: MonitorColors.secondaryText,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: BodyText(
                label,
                12.5,
                color: MonitorColors.secondaryText,
                weight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Section header (iOS: tiêu đề đậm + hành động màu nhấn bên phải) ─────────

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? trailingLabel;
  final IconData? trailingIcon;
  final VoidCallback? onTrailingTap;

  const _SectionHeader({
    required this.title,
    this.trailingLabel,
    this.trailingIcon,
    this.onTrailingTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Text(
              title,
              textScaler: TextScaler.noScaling,
              style: MonitorTextStyle.body(
                20,
                color: MonitorColors.primaryText,
                weight: FontWeight.w700,
              ).copyWith(letterSpacing: -0.4),
            ),
          ),
          if (trailingLabel != null)
            GestureDetector(
              onTap: onTrailingTap,
              behavior: HitTestBehavior.opaque,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BodyText(trailingLabel!, 15, color: MonitorColors.accent),
                  if (trailingIcon != null) ...[
                    const SizedBox(width: 3),
                    Icon(trailingIcon, size: 16, color: MonitorColors.accent),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Segmented control (iOS 26: rãnh capsule + "thấu kính" trắng nổi) ─────────

class _SegmentedFilter extends StatelessWidget {
  final List<ApiLogItem> allLogs;
  final String activeFilter;
  final ValueChanged<String> onChanged;

  const _SegmentedFilter({
    super.key,
    required this.allLogs,
    required this.activeFilter,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    int count(bool Function(ApiLogItem) f) => allLogs.where(f).length;
    final segments = <(String key, String label, int count, Color? tint)>[
      (MonitorFilterKeys.all, LocaleKeys.segmentAll.tr, allLogs.length, null),
      // Chỉ hiện khi có thứ không phải API (thống kê, tệp tĩnh, WebSocket…).
      if (allLogs.any((l) => !l.isApi)) ...[
        (
          MonitorFilterKeys.apiOnly,
          LocaleKeys.segmentApiOnly.tr,
          count((l) => l.isApi),
          null,
        ),
        (
          MonitorFilterKeys.nonApi,
          LocaleKeys.segmentNonApi.tr,
          count((l) => !l.isApi),
          null,
        ),
      ],
      (
        MonitorFilterKeys.slow,
        LocaleKeys.segmentSlow.tr,
        count((l) => l.isSlow),
        MonitorColors.statusSlow,
      ),
      (
        MonitorFilterKeys.error,
        LocaleKeys.segmentErrors.tr,
        count((l) => !l.isSuccess),
        MonitorColors.statusError,
      ),
      for (final m in [
        MonitorFilterKeys.get,
        MonitorFilterKeys.post,
        MonitorFilterKeys.put,
        MonitorFilterKeys.delete,
      ])
        (m, m, count((l) => l.method == m), MonitorColors.methodColor(m)),
      // Mỗi màn web (trang trong WebView) một ô, theo thứ tự xuất hiện.
      for (final page in {
        for (final l in allLogs.reversed)
          if (l.webPage != null) l.webPage!,
      })
        (
          '${MonitorFilterKeys.webPagePrefix}$page',
          'Web · ${WebPages.labelOf(page)}',
          count((l) => l.webPage == page),
          null,
        ),
    ].where((s) => s.$1 == MonitorFilterKeys.all || s.$3 > 0).toList();
    // "Chỉ API" khi không có gì khác API: ô đó ẩn → tô "Tất cả" (cùng nội
    // dung).
    final active = segments.any((s) => s.$1 == activeFilter)
        ? activeFilter
        : (activeFilter == MonitorFilterKeys.apiOnly
              ? MonitorFilterKeys.all
              : activeFilter);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: MonitorColors.dropdownBg,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final seg in segments)
              GestureDetector(
                onTap: () => onChanged(seg.$1),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: active == seg.$1
                        ? (MonitorColors.isDark
                              ? const Color(0xFF636366)
                              : Colors.white)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(100),
                    boxShadow: active == seg.$1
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
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BodyText(
                        seg.$2,
                        14,
                        color: active == seg.$1 && seg.$4 != null
                            ? seg.$4
                            : MonitorColors.primaryText,
                        weight: active == seg.$1
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                      const SizedBox(width: 5),
                      BodyText(
                        '${seg.$3}',
                        14,
                        color: MonitorColors.secondaryText,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─── Glass search (iOS 26: ô tìm kiếm nổi ở đáy màn hình) ────────────────────

class _GlassSearchBar extends StatefulWidget {
  final String query;
  final ValueChanged<String> onChanged;

  const _GlassSearchBar({required this.query, required this.onChanged});

  @override
  State<_GlassSearchBar> createState() => _GlassSearchBarState();
}

class _GlassSearchBarState extends State<_GlassSearchBar> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.query,
  );

  @override
  void didUpdateWidget(covariant _GlassSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.query != _controller.text) _controller.text = widget.query;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      borderRadius: BorderRadius.circular(100),
      child: SizedBox(
        height: 46,
        child: Row(
          children: [
            const SizedBox(width: 14),
            Icon(
              Icons.search_rounded,
              size: 20,
              color: MonitorColors.secondaryText,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Material(
                type: MaterialType.transparency,
                child: TextField(
                  controller: _controller,
                  onChanged: widget.onChanged,
                  cursorColor: MonitorColors.accent,
                  style: MonitorTextStyle.body(
                    16,
                    color: MonitorColors.primaryText,
                  ).copyWith(inherit: true),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: LocaleKeys.searchPlaceholder.tr,
                    hintStyle: MonitorTextStyle.body(
                      16,
                      color: MonitorColors.secondaryText,
                    ).copyWith(inherit: true),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ),
            if (widget.query.isNotEmpty)
              GestureDetector(
                onTap: () {
                  _controller.clear();
                  widget.onChanged('');
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Icon(
                    Icons.cancel_rounded,
                    size: 18,
                    color: MonitorColors.tertiaryText,
                  ),
                ),
              )
            else
              const SizedBox(width: 14),
          ],
        ),
      ),
    );
  }
}

// ─── Glass navigation bar (nổi trên nội dung, tiêu đề nhỏ hiện khi cuộn) ─────

class _GlassNavBar extends StatelessWidget {
  final bool scrolled;
  final String title;
  final VoidCallback onTitleTap;
  final Widget leading;
  final Widget trailing;

  const _GlassNavBar({
    required this.scrolled,
    required this.title,
    required this.onTitleTap,
    required this.leading,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bar = Padding(
      padding: EdgeInsets.fromLTRB(16, top + 8, 16, 8),
      child: SizedBox(
        height: Glass.controlHeight + 4,
        child: Row(
          children: [
            leading,
            Expanded(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 180),
                opacity: scrolled ? 1 : 0,
                child: GestureDetector(
                  onTap: scrolled ? onTitleTap : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: BodyText(
                            title,
                            17,
                            color: MonitorColors.primaryText,
                            weight: FontWeight.w600,
                          ),
                        ),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: MonitorColors.secondaryText,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            trailing,
          ],
        ),
      ),
    );

    // Scroll edge effect kiểu iOS 26: khi nội dung đã cuộn dưới thanh, nền
    // thanh gần đặc + blur mạnh, và một dải mờ dần ở mép dưới để nội dung
    // nhạt dần thay vì bị cắt cứng.
    if (!scrolled) return bar;
    final bg = MonitorColors.pageBackground;
    // Trên màn lớn trang nằm trong hộp thoại bo góc 28 — vùng blur phải bo
    // đúng góc trên, nếu không BackdropFilter vẽ tràn ra thành góc vuông.
    final inDialog = MediaQuery.sizeOf(context).width > 640;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: inDialog
              ? const BorderRadius.vertical(top: Radius.circular(28))
              : BorderRadius.zero,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
            child: ColoredBox(color: bg.withValues(alpha: 0.92), child: bar),
          ),
        ),
        IgnorePointer(
          child: Container(
            height: 18,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [bg.withValues(alpha: 0.92), bg.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Search Bar ──────────────────────────────────────────────────────────────

class _SearchBar extends StatefulWidget {
  final String query;
  final ValueChanged<String> onChanged;
  final bool transparent;

  const _SearchBar({
    required this.query,
    required this.onChanged,
    this.transparent = false,
  });

  @override
  State<_SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends State<_SearchBar> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.query);
  }

  @override
  void didUpdateWidget(covariant _SearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.query != oldWidget.query && widget.query != _controller.text) {
      _controller.text = widget.query;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: widget.transparent
          ? Colors.transparent
          : MonitorColors.pageBackground,
      padding: widget.transparent
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(
        height: 40,
        // Search field kiểu iOS: nền tertiarySystemFill, không viền.
        decoration: BoxDecoration(
          color: MonitorColors.dropdownBg,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Icon(
                Icons.search,
                size: 16,
                color: MonitorColors.secondaryText,
              ),
            ),
            Expanded(
              child: TextField(
                controller: _controller,
                onChanged: widget.onChanged,
                style: TextStyle(
                  color: MonitorColors.primaryText,
                  fontSize: 12,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: LocaleKeys.searchPlaceholder.tr,
                  hintStyle: TextStyle(
                    color: MonitorColors.secondaryText,
                    fontSize: 12,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                ),
              ),
            ),
            if (widget.query.isNotEmpty)
              GestureDetector(
                onTap: () {
                  _controller.clear();
                  widget.onChanged('');
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(
                    Icons.clear,
                    size: 16,
                    color: MonitorColors.secondaryText,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

enum FlowDisplayMode { all, routesOnly }

// ─── Nút "N mới" khi danh sách đang đứng yên ──────────────────────────────────

class _NewItemsPill extends StatelessWidget {
  final int count;
  final bool up;
  final VoidCallback onTap;

  const _NewItemsPill({
    required this.count,
    required this.up,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: MonitorColors.accent,
          borderRadius: BorderRadius.circular(100),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
              size: 15,
              color: Colors.white,
            ),
            const SizedBox(width: 6),
            BodyText(
              LocaleKeys.apiNewItems.trWith({'count': count}),
              13.5,
              color: Colors.white,
              weight: FontWeight.w600,
            ),
          ],
        ),
      ),
    );
  }
}
