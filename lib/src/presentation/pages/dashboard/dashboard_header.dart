part of 'monitor_dashboard_page.dart';

// ─── Dashboard header ─────────────────────────────────────────────────────────

class _DashboardHeader extends StatelessWidget {
  final String screen;
  final List<double> chartData;
  final bool chartExpanded;
  final VoidCallback onChartToggle;
  final List<double> ramChartData;
  final bool ramChartExpanded;
  final VoidCallback onRamChartToggle;
  final double totalRam;
  final VoidCallback onPickScreen;

  /// Phần hiệu năng (RAM / bộ nhớ, biểu đồ FPS, RAM) đang mở. Mặc định thu
  /// gọn thành một nút để danh sách API (thứ tester xem nhiều nhất) hiện
  /// ngay dưới tên màn.
  final bool perfExpanded;
  final VoidCallback onPerfToggle;

  const _DashboardHeader({
    required this.screen,
    required this.chartData,
    required this.chartExpanded,
    required this.onChartToggle,
    required this.ramChartData,
    required this.ramChartExpanded,
    required this.onRamChartToggle,
    required this.totalRam,
    required this.onPickScreen,
    required this.perfExpanded,
    required this.onPerfToggle,
  });

  @override
  Widget build(BuildContext context) {
    final ctrl = MonitorController.instance;
    final avgFps = chartData.isEmpty
        ? null
        : chartData.reduce((a, b) => a + b) / chartData.length;
    final lastRam = ramChartData.isEmpty ? null : ramChartData.last;
    final t = ctrl.health.thermal;
    final thermal = t.isSimulator ? ThermalLevel.unknown : t.level;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Large title kiểu iOS — bấm để đổi màn hình.
          GestureDetector(
            onTap: onPickScreen,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 2),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      MonitorController.formatRouteName(screen),
                      textScaler: TextScaler.noScaling,
                      style: MonitorTextStyle.body(
                        30,
                        color: MonitorColors.primaryText,
                        weight: FontWeight.w700,
                      ).copyWith(letterSpacing: -0.6),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 26,
                    color: MonitorColors.accent,
                  ),
                ],
              ),
            ),
          ),
          if (ctrl.deviceModel.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 10),
              child: BodyText(
                ctrl.deviceModel,
                13,
                color: MonitorColors.secondaryText,
              ),
            )
          else
            const SizedBox(height: 10),
          if (perfExpanded) ...[
            GlassCard(child: MonitorHardwareGrid(currentScreen: screen)),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              // Thu gọn: hiện sẵn FPS / RAM để vẫn liếc được hiệu năng.
              _ChartToggle(
                icon: Icons.monitor_heart_outlined,
                label: LocaleKeys.dashboardPerformance.tr,
                value: perfExpanded
                    ? ''
                    : 'FPS ${avgFps == null ? '—' : avgFps.toStringAsFixed(0)}'
                          ' · RAM ${lastRam == null ? '—' : fmtMb(lastRam)}'
                          // Máy ấm / nóng: hiện luôn khi đang thu gọn.
                          '${thermal.index >= ThermalLevel.fair.index ? ' · ${thermal.label}' : ''}',
                expanded: perfExpanded,
                onTap: onPerfToggle,
              ),
              if (perfExpanded)
                _ChartToggle(
                  icon: Icons.speed_rounded,
                  label: 'FPS',
                  value: avgFps == null ? '—' : avgFps.toStringAsFixed(0),
                  expanded: chartExpanded,
                  onTap: onChartToggle,
                ),
              if (perfExpanded)
                _ChartToggle(
                  icon: Icons.memory_rounded,
                  label: 'RAM',
                  value: lastRam == null ? '—' : fmtMb(lastRam),
                  expanded: ramChartExpanded,
                  onTap: onRamChartToggle,
                ),
            ],
          ),
          if (perfExpanded && chartExpanded) ...[
            const SizedBox(height: 10),
            GlassCard(
              padding: const EdgeInsets.all(8),
              child: FpsChartWidget(history: chartData),
            ),
          ],
          if (perfExpanded && ramChartExpanded) ...[
            const SizedBox(height: 10),
            GlassCard(
              padding: const EdgeInsets.all(8),
              child: RamChartWidget(history: ramChartData, totalRam: totalRam),
            ),
          ],
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _ChartToggle extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool expanded;
  final VoidCallback onTap;

  const _ChartToggle({
    required this.icon,
    required this.label,
    required this.value,
    required this.expanded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = expanded ? Colors.white : MonitorColors.primaryText;
    final sub = expanded
        ? Colors.white.withValues(alpha: 0.8)
        : MonitorColors.secondaryText;
    return GlassCapsule(
      selected: expanded,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: expanded ? fg : MonitorColors.accent),
          const SizedBox(width: 6),
          BodyText(label, 13, color: fg, weight: FontWeight.w600),
          if (value.isNotEmpty) ...[
            const SizedBox(width: 6),
            // Màn hẹp: giá trị xuống dòng thay vì tràn ra ngoài nút.
            Flexible(child: BodyText(value, 13, color: sub)),
          ],
          const SizedBox(width: 2),
          Icon(
            expanded
                ? Icons.keyboard_arrow_up_rounded
                : Icons.keyboard_arrow_down_rounded,
            size: 16,
            color: sub,
          ),
        ],
      ),
    );
  }
}

class _ScreenPickerSheet extends StatefulWidget {
  final List<String> screens;
  final String selected;
  final ValueChanged<String> onSelected;
  final bool isDialog;

  const _ScreenPickerSheet({
    required this.screens,
    required this.selected,
    required this.onSelected,
    this.isDialog = false,
  });

  static (String title, String? sub) _parseRoute(String route) {
    final title = MonitorController.formatRouteName(route);
    if (route == MonitorConstants.allScreensKey) {
      return (title, null);
    }
    final rawPath = route.contains('#')
        ? route.split('#').first.trim()
        : route.trim();
    if (rawPath.isNotEmpty && rawPath != title) {
      return (title, rawPath);
    }
    return (title, null);
  }

  @override
  State<_ScreenPickerSheet> createState() => _ScreenPickerSheetState();
}

class _ScreenPickerSheetState extends State<_ScreenPickerSheet> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final ctrl = MonitorController.instance;
    final filteredScreens = _search.trim().isEmpty
        ? widget.screens
        : widget.screens.where((s) {
            if (s == MonitorConstants.allScreensKey) return true;
            final q = _search.toLowerCase();
            final (title, sub) = _ScreenPickerSheet._parseRoute(s);
            return title.toLowerCase().contains(q) ||
                (sub != null && sub.toLowerCase().contains(q)) ||
                s.toLowerCase().contains(q);
          }).toList();

    final last = filteredScreens.length - 1;
    // Sheet kiểu iOS 26: nền grouped, góc lớn, danh sách inset grouped với
    // dấu ✓ màu nhấn cho mục đang chọn; số liệu chỉ là chữ phụ.
    return MonitorThemeScope(
      child: Container(
        decoration: BoxDecoration(
          color: MonitorColors.pageBackground,
          borderRadius: widget.isDialog
              ? BorderRadius.circular(Glass.cardRadius + 4)
              : const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.isDialog)
              Center(
                child: Container(
                  width: 36,
                  height: 5,
                  margin: const EdgeInsets.only(top: 8),
                  decoration: BoxDecoration(
                    color: MonitorColors.tertiaryText,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      LocaleKeys.screensTitle.tr,
                      textScaler: TextScaler.noScaling,
                      style: MonitorTextStyle.body(
                        22,
                        color: MonitorColors.primaryText,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                  GlassCircleButton(
                    icon: Icons.close_rounded,
                    tooltip: LocaleKeys.close.tr,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            if (widget.screens.length >= 5)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: _SearchBar(
                  query: _search,
                  onChanged: (v) => setState(() => _search = v),
                  transparent: true,
                ),
              ),
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.6,
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  itemCount: filteredScreens.length,
                  itemBuilder: (_, i) {
                    final s = filteredScreens[i];
                    final isSelected = s == widget.selected;
                    final isAll = s == MonitorConstants.allScreensKey;
                    final (title, sub) = _ScreenPickerSheet._parseRoute(s);

                    final List<ApiLogItem> screenLogs = isAll
                        ? ctrl.globalApiLogs
                        : [
                            ...(ctrl.initLogsMap[s] ?? const <ApiLogItem>[]),
                            ...(ctrl.refreshLogsMap[s] ?? const <ApiLogItem>[]),
                          ];
                    final apiTotal = screenLogs.length;
                    final errCount = screenLogs
                        .where((l) => !l.isSuccess)
                        .length;

                    return ClipRRect(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(i == 0 ? Glass.cardRadius : 0),
                        bottom: Radius.circular(
                          i == last ? Glass.cardRadius : 0,
                        ),
                      ),
                      child: Material(
                        color: MonitorColors.surface,
                        child: InkWell(
                          onTap: () => widget.onSelected(s),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
                            decoration: BoxDecoration(
                              border: i == last
                                  ? null
                                  : Border(
                                      bottom: BorderSide(
                                        color: MonitorColors.divider,
                                        width: 0.5,
                                      ),
                                    ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      BodyText(
                                        isAll
                                            ? LocaleKeys.allScreens.tr
                                            : title,
                                        16,
                                        color: MonitorColors.primaryText,
                                        weight: isSelected
                                            ? FontWeight.w600
                                            : FontWeight.normal,
                                      ),
                                      if (sub != null) ...[
                                        const SizedBox(height: 2),
                                        BodyText(
                                          sub,
                                          12,
                                          color: MonitorColors.secondaryText,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                if (apiTotal > 0)
                                  Text.rich(
                                    TextSpan(
                                      style: MonitorTextStyle.body(
                                        14,
                                        color: MonitorColors.secondaryText,
                                      ),
                                      children: [
                                        TextSpan(text: '$apiTotal API'),
                                        if (errCount > 0)
                                          TextSpan(
                                            text:
                                                ' · ${LocaleKeys.apiCountErrors.trWith({'count': errCount})}',
                                            style: MonitorTextStyle.body(
                                              14,
                                              color: MonitorColors.statusError,
                                            ),
                                          ),
                                      ],
                                    ),
                                    textScaler: TextScaler.noScaling,
                                  ),
                                SizedBox(
                                  width: 30,
                                  child: isSelected
                                      ? Icon(
                                          Icons.check_rounded,
                                          size: 20,
                                          color: MonitorColors.accent,
                                        )
                                      : null,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            SizedBox(height: MediaQuery.of(context).padding.bottom + 12),
          ],
        ),
      ),
    );
  }
}
