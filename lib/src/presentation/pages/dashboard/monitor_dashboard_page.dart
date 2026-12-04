import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, PointMode;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'flow_map/flow_map_html_builder.dart';

import '../../controllers/monitor_controller.dart';
import '../../../core/constants/monitor_constants.dart';
import '../../../core/l10n/monitor_strings.dart';
import '../../../core/constants/monitor_filter_keys.dart';
import '../../../integration/monitor_navigator_observer.dart';
import '../../theme/monitor_theme.dart';
import '../../widgets/api_log/api_log_tile.dart';
import '../../widgets/dashboard/app_health_card.dart';
import '../../../domain/entities/api_log_item.dart';
import '../../../domain/entities/error_log_item.dart';
import '../../../domain/entities/route_log_item.dart';
import '../../../domain/entities/screen_flow.dart';
import '../../../domain/services/screen_flow_builder.dart';
import '../../../domain/services/screen_map_layout.dart';
import '../../widgets/charts/fps_chart.dart';
import '../../widgets/common/glass.dart';
import '../../widgets/dashboard/hardware_grid.dart';
import '../../widgets/dashboard/metrics_bar.dart';
import '../../widgets/dashboard/thermal_style.dart';
import '../../../domain/services/thermal_tracker.dart';
import '../../widgets/common/monitor_theme_scope.dart';
import '../../widgets/common/monitor_text.dart';
import '../../widgets/charts/ram_chart.dart';
import '../../widgets/common/responsive_dialog_wrapper.dart';
import '../../widgets/common/monitor_confirm_dialog.dart';
import '../../widgets/api_log/api_trigger_label.dart';

part 'dashboard_header.dart';
part 'empty_state.dart';
part 'api_log_section.dart';
part 'error_log_tile.dart';
part 'route_git_nodes.dart';
part 'flow_map/flow_map_section.dart';
part 'flow_map/flow_map_card.dart';
part 'flow_map/flow_map_edges_painter.dart';
part 'flow_map/flow_map_minimap.dart';
part 'flow_map/flow_map_controls.dart';
part 'screen_logs_sheet.dart';

class MonitorDashboardPage extends StatefulWidget {
  /// The route name of the initial screen to view in the dashboard.
  final String initialScreen;

  /// Creates a [MonitorDashboardPage] to display performance stats and logs.
  const MonitorDashboardPage({super.key, required this.initialScreen});

  @override
  State<MonitorDashboardPage> createState() => _MonitorDashboardPageState();
}

class _MonitorDashboardPageState extends State<MonitorDashboardPage> {
  late String _selectedScreen;
  bool _chartExpanded = false;
  bool _ramChartExpanded = false;

  /// Phần hiệu năng (RAM, App health, Thời gian tải) mở hay thu gọn — nhớ
  /// trong phiên chạy app. Mặc định thu gọn: API lên đầu cho tester.
  static bool _perfExpanded = false;
  String _filterMode = MonitorFilterKeys.defaultFilter;
  String _searchQuery = '';
  bool _apiOldestFirst = false;
  final ScrollController _scroll = ScrollController();
  bool _scrolled = false;

  /// Danh sách API đang đứng yên trong lúc người dùng cuộn đọc bên trong nó
  /// (đầu danh sách đã khuất dưới thanh điều hướng): API mới đến không chèn
  /// vào làm nhảy nội dung, mà hiện nút "N mới" để chạm cập nhật. Cuộn lên
  /// lại đầu danh sách → cập nhật trực tiếp như cũ.
  List<ApiLogItem>? _frozenLogs;
  final GlobalKey _apiListTop = GlobalKey();

  /// Hiện API mới: cập nhật danh sách rồi cuộn tới chỗ chúng (đầu danh
  /// sách khi xếp mới nhất trước, cuối danh sách khi cũ nhất trước).
  void _showNewItems() {
    setState(() => _frozenLogs = null);
    if (!_scroll.hasClients) return;
    double target;
    if (_apiOldestFirst) {
      target = _scroll.position.maxScrollExtent;
    } else {
      final t = _apiListOffset();
      if (t == null) return;
      target = t;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      final to = _apiOldestFirst ? max : target.clamp(0.0, max);
      _scroll.animateTo(
        to,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    });
  }

  /// Vị trí cuộn đưa đầu danh sách API (ngay dưới bộ lọc) lên sát thanh
  /// điều hướng; `null` khi chưa dựng xong.
  double? _apiListOffset() {
    if (!_scroll.hasClients) return null;
    final box = _apiListTop.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    final listTop = box.localToGlobal(Offset(0, box.size.height)).dy;
    final navBottom =
        MediaQuery.paddingOf(context).top + Glass.controlHeight + 20;
    return _scroll.offset + listTop - navBottom;
  }

  /// Bàn phím của ô tìm kiếm đang hiện (để chỉ cuộn một lần mỗi lần mở).
  bool _keyboardShown = false;

  /// Bàn phím hiện lên che nửa dưới màn: cuộn để danh sách API (kết quả
  /// tìm kiếm) nằm ngay dưới thanh điều hướng, phía trên bàn phím. Chỉ cuộn
  /// xuống, không kéo ngược nếu đang đọc sâu trong danh sách.
  void _revealApiListForKeyboard() {
    final target = _apiListOffset();
    if (target == null || target <= _scroll.offset) return;
    _scroll.animateTo(
      target.clamp(0.0, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  bool _readingInsideList() {
    final box = _apiListTop.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return false;
    final listTop = box.localToGlobal(Offset(0, box.size.height)).dy;
    final navBottom =
        MediaQuery.paddingOf(context).top + Glass.controlHeight + 20;
    return listTop < navBottom;
  }

  MonitorController get _ctrl => MonitorController.instance;

  void _onScroll() {
    final v = _scroll.hasClients && _scroll.offset > 44;
    if (v != _scrolled) setState(() => _scrolled = v);
    final reading = _readingInsideList();
    if (reading && _frozenLogs == null) {
      setState(() => _frozenLogs = List.of(_ctrl.apiLogs));
    } else if (!reading && _frozenLogs != null) {
      setState(() => _frozenLogs = null);
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedScreen = widget.initialScreen;
    _ctrl.selfActivity.mark();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _ctrl.isDashboardOpen = true;
        _ctrl.updateDashboardView(_selectedScreen);
        _ctrl.dismissAlerts();
      }
    });
    MonitorController.instance.addListener(_onControllerUpdate);
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ctrl.isDashboardOpen = false;
    });
    MonitorController.instance.removeListener(_onControllerUpdate);
    _scroll.dispose();
    super.dispose();
  }

  void _onControllerUpdate() {
    if (!mounted) return;
    if (_selectedScreen != MonitorConstants.allScreensKey &&
        !_ctrl.visitedScreens.contains(_selectedScreen)) {
      final selectedBase = _selectedScreen.contains('#')
          ? _selectedScreen.split('#').first
          : _selectedScreen;
      for (final s in _ctrl.visitedScreens) {
        final sBase = s.contains('#') ? s.split('#').first : s;
        if (sBase == selectedBase) {
          _selectedScreen = s;
          _ctrl.updateDashboardView(s);
          break;
        }
      }
    }
    setState(() {});
  }

  void _onScreenChanged(String screen) {
    setState(() {
      _selectedScreen = screen;
      _frozenLogs = null;
      _filterMode = MonitorFilterKeys.defaultFilter;
      _searchQuery = '';
    });
    _ctrl.updateDashboardView(screen);
  }

  Future<void> _showResetConfirmDialog(
    BuildContext context, {
    required String message,
    required VoidCallback onConfirm,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      routeSettings: const RouteSettings(
        name: MonitorConstants.resetConfirmDialog,
      ),
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => MonitorConfirmDialog(
        title: LocaleKeys.resetConfirmTitle.tr,
        message: message,
        confirmLabel: LocaleKeys.confirm.tr,
        cancelLabel: LocaleKeys.cancel.tr,
        icon: Icons.delete_sweep_rounded,
        isDestructive: true,
        badgeLabel: LocaleKeys.badgeResetData.tr,
      ),
    );
    if (confirmed == true && context.mounted) {
      onConfirm();
    }
  }

  List<ApiLogItem> _applyFilter(List<ApiLogItem> logs) {
    List<ApiLogItem> filtered;
    if (_filterMode.startsWith(MonitorFilterKeys.webPagePrefix)) {
      final page = _filterMode.substring(
        MonitorFilterKeys.webPagePrefix.length,
      );
      filtered = logs.where((l) => l.webPage == page).toList();
    } else if (_filterMode == MonitorFilterKeys.apiOnly) {
      filtered = logs.where((l) => l.isApi).toList();
    } else if (_filterMode == MonitorFilterKeys.nonApi) {
      filtered = logs.where((l) => !l.isApi).toList();
    } else if (_filterMode == MonitorFilterKeys.slow) {
      filtered = logs.where((l) => l.isSlow).toList();
    } else if (_filterMode == MonitorFilterKeys.error) {
      filtered = logs.where((l) => !l.isSuccess).toList();
    } else if (_filterMode == MonitorFilterKeys.load) {
      filtered = logs.where((l) => l.phase == ApiLogItem.phaseInit).toList();
    } else if (_filterMode == MonitorFilterKeys.init) {
      filtered = logs.where((l) => l.trigger == ApiTrigger.init).toList();
    } else if (_filterMode == MonitorFilterKeys.ready) {
      filtered = logs.where((l) => l.trigger == ApiTrigger.ready).toList();
    } else if (_filterMode == MonitorFilterKeys.interaction) {
      filtered = logs.where((l) => l.phase != ApiLogItem.phaseInit).toList();
    } else if (_filterMode == MonitorFilterKeys.get) {
      filtered = logs.where((l) => l.method == MonitorFilterKeys.get).toList();
    } else if (_filterMode == MonitorFilterKeys.post) {
      filtered = logs.where((l) => l.method == MonitorFilterKeys.post).toList();
    } else if (_filterMode == MonitorFilterKeys.put) {
      filtered = logs.where((l) => l.method == MonitorFilterKeys.put).toList();
    } else if (_filterMode == MonitorFilterKeys.delete) {
      filtered = logs
          .where((l) => l.method == MonitorFilterKeys.delete)
          .toList();
    } else {
      filtered = logs.toList();
    }

    if (_searchQuery.isNotEmpty) {
      filtered = filtered.where((l) => l.matchesQuery(_searchQuery)).toList();
    }
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    return MonitorThemeScope(
      child: ValueListenableBuilder<bool>(
        valueListenable: MonitorColors.isDarkNotifier,
        builder: (context, value, child) => _buildPage(context),
      ),
    );
  }

  Widget _buildPage(BuildContext context) {
    final liveLogs = _ctrl.apiLogs;
    final frozen = _frozenLogs;
    final allLogs = frozen ?? liveLogs;
    final filteredLogs = _applyFilter(allLogs);
    var newCount = 0;
    if (frozen != null) {
      final shown = {for (final l in frozen) l.id};
      newCount = liveLogs.where((l) => !shown.contains(l.id)).length;
    }
    final flutterErrors = _selectedScreen == MonitorConstants.allScreensKey
        ? _ctrl.errorLogs
        : _ctrl.errorLogs.where((e) => e.screen == _selectedScreen).toList();
    final List<RouteLogItem> routeLogs;
    if (_selectedScreen == MonitorConstants.allScreensKey) {
      routeLogs = _ctrl.routeLogs;
    } else {
      final baseRoute = _selectedScreen.contains('/')
          ? (_selectedScreen.split('/').length > 3
                ? _selectedScreen
                      .split('/')
                      .sublist(0, _selectedScreen.split('/').length - 1)
                      .join('/')
                : _selectedScreen)
          : _selectedScreen;

      final nodes = _buildGitNodes(_ctrl.routeLogs);
      routeLogs = nodes
          .where((n) => n.activeStack.contains(baseRoute))
          .map((n) => n.item as RouteLogItem)
          .toList();
    }

    final errorCount = flutterErrors.length;
    final flowCount = allLogs.length + routeLogs.length;

    final title = MonitorController.formatRouteName(_selectedScreen);

    // Bố cục iOS 26: một vùng cuộn duy nhất; thanh điều hướng kính và ô tìm
    // kiếm nổi phía trên nội dung (nội dung cuộn xuống dưới chúng).
    final Widget dashboardContent = Builder(
      builder: (context) {
        final pad = MediaQuery.paddingOf(context);
        final keyboard = MediaQuery.viewInsetsOf(context).bottom;
        final navHeight = pad.top + Glass.controlHeight + 20;
        final keyboardUp = keyboard > 0;
        if (keyboardUp && !_keyboardShown) {
          _keyboardShown = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _revealApiListForKeyboard();
          });
        } else if (!keyboardUp) {
          _keyboardShown = false;
        }
        return Stack(
          children: [
            CustomScrollView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverToBoxAdapter(child: SizedBox(height: navHeight)),
                SliverToBoxAdapter(
                  child: _DashboardHeader(
                    screen: _selectedScreen,
                    chartData: _selectedScreen == MonitorConstants.allScreensKey
                        ? List<double>.from(_ctrl.overlayFpsHistory)
                        : List<double>.from(
                            _ctrl.fpsHistoryMap[_selectedScreen] ?? [],
                          ),
                    chartExpanded: _chartExpanded,
                    onChartToggle: () =>
                        setState(() => _chartExpanded = !_chartExpanded),
                    ramChartData:
                        _selectedScreen == MonitorConstants.allScreensKey
                        ? List<double>.from(_ctrl.globalRamHistory)
                        : List<double>.from(
                            _ctrl.ramHistoryMap[_selectedScreen] ?? [],
                          ),
                    ramChartExpanded: _ramChartExpanded,
                    onRamChartToggle: () =>
                        setState(() => _ramChartExpanded = !_ramChartExpanded),
                    totalRam: _ctrl.totalRam,
                    onPickScreen: () => _openScreenPicker(context),
                    perfExpanded: _perfExpanded,
                    onPerfToggle: () =>
                        setState(() => _perfExpanded = !_perfExpanded),
                  ),
                ),
                if (_perfExpanded) ...[
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: AppHealthCard(),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: _SectionHeader(
                      title: LocaleKeys.dashboardLoadTime.tr,
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: MonitorMetricsBar(
                      screen: _selectedScreen,
                      activeFilter: _filterMode,
                      onFilterChanged: (v) => setState(() => _filterMode = v),
                    ),
                  ),
                ],
                SliverToBoxAdapter(
                  child: _SectionHeader(
                    title: 'API',
                    trailingLabel: _apiOldestFirst
                        ? LocaleKeys.dashboardOldestFirst.tr
                        : LocaleKeys.dashboardNewestFirst.tr,
                    trailingIcon: Icons.swap_vert_rounded,
                    onTrailingTap: () =>
                        setState(() => _apiOldestFirst = !_apiOldestFirst),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _SegmentedFilter(
                      key: _apiListTop,
                      allLogs: allLogs,
                      activeFilter: _filterMode,
                      onChanged: (v) => setState(() => _filterMode = v),
                    ),
                  ),
                ),
                if (filteredLogs.isEmpty)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: _EmptyState(),
                    ),
                  )
                else
                  _SliverApiList(
                    logs: filteredLogs,
                    selectedScreen: _selectedScreen,
                    oldestFirst: _apiOldestFirst,
                  ),
                // Khi bàn phím hiện: đủ chỗ trống để đầu danh sách API cuộn
                // lên sát thanh điều hướng dù kết quả tìm kiếm ít.
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: keyboardUp
                        ? MediaQuery.sizeOf(context).height - navHeight
                        : pad.bottom + 90,
                  ),
                ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: _GlassNavBar(
                scrolled: _scrolled,
                title: title,
                onTitleTap: () => _openScreenPicker(context),
                leading: _buildLeading(context),
                trailing: _buildActions(context, errorCount, flowCount),
              ),
            ),
            if (newCount > 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: (keyboard > 0 ? keyboard : pad.bottom) + 12 + 60,
                child: Center(
                  child: _NewItemsPill(
                    count: newCount,
                    up: !_apiOldestFirst,
                    onTap: _showNewItems,
                  ),
                ),
              ),
            Positioned(
              left: 16,
              right: 16,
              bottom: (keyboard > 0 ? keyboard : pad.bottom) + 12,
              child: _GlassSearchBar(
                query: _searchQuery,
                onChanged: (v) => setState(() => _searchQuery = v),
              ),
            ),
          ],
        );
      },
    );

    return MonitorResponsiveDialogWrapper(
      showCloseButton: false,
      child: dashboardContent,
    );
  }

  void _openScreenPicker(BuildContext context) {
    // visitedScreens is already newest-first (most recently visited screen at top).
    final screens = <String>[
      MonitorConstants.allScreensKey,
      ..._ctrl.visitedScreens,
    ];
    if (!screens.contains(_selectedScreen) &&
        _selectedScreen.isNotEmpty &&
        _selectedScreen != MonitorConstants.unknownRoute) {
      screens.add(_selectedScreen);
    }

    final double screenWidth = MediaQuery.of(context).size.width;
    final bool isLargeScreen = screenWidth > 640;

    if (isLargeScreen) {
      showDialog(
        context: context,
        routeSettings: const RouteSettings(name: MonitorConstants.filterDialog),
        barrierColor: Colors.black.withValues(alpha: 0.4),
        builder: (_) => MonitorThemeScope(
          child: Center(
            child: Container(
              width: 480, // Constrain width of filter dialog on tablet
              margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 15,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Glass.cardRadius + 4),
                child: Material(
                  color: Colors.transparent,
                  child: _ScreenPickerSheet(
                    screens: screens,
                    selected: _selectedScreen,
                    onSelected: (s) {
                      _onScreenChanged(s);
                      Navigator.of(context).pop();
                    },
                    isDialog: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      routeSettings: const RouteSettings(
        name: MonitorConstants.screenPickerSheet,
      ),
      builder: (_) => MonitorThemeScope(
        child: _ScreenPickerSheet(
          screens: screens,
          selected: _selectedScreen,
          onSelected: (s) {
            _onScreenChanged(s);
            Navigator.of(context).pop();
          },
        ),
      ),
    );
  }

  Widget _buildLeading(BuildContext context) {
    final bool isLargeScreen = MediaQuery.of(context).size.width > 640;
    return GlassCircleButton(
      icon: isLargeScreen
          ? Icons.close_rounded
          : Icons.arrow_back_ios_new_rounded,
      tooltip: LocaleKeys.close.tr,
      onTap: () => Navigator.of(context).pop(),
    );
  }

  Widget _buildActions(BuildContext context, int errorCount, int flowCount) {
    final int totalEvents = errorCount + flowCount;
    return GlassButtonGroup(
      actions: [
        GlassAction(
          icon: Icons.account_tree_outlined,
          badge: totalEvents,
          color: errorCount > 0 ? MonitorColors.statusError : null,
          tooltip: LocaleKeys.mapScreenMapTitle.tr,
          onTap: () => Navigator.of(context).push(
            MonitorResponsiveRoute(
              builder: (_) => const MonitorLogsPage(),
              settings: const RouteSettings(name: MonitorConstants.logsPage),
            ),
          ),
        ),
        GlassAction(
          icon: MonitorColors.isDark
              ? Icons.light_mode_outlined
              : Icons.dark_mode_outlined,
          tooltip: LocaleKeys.dashboardToggleTheme.tr,
          onTap: () => MonitorColors.isDark = !MonitorColors.isDark,
        ),
        GlassAction(
          icon: Icons.delete_outline_rounded,
          color: MonitorColors.statusError,
          tooltip: LocaleKeys.dashboardClearData.tr,
          onTap: () => _showResetConfirmDialog(
            context,
            message: LocaleKeys.resetConfirmMessage.tr,
            onConfirm: () {
              _ctrl.clearAll();
              _ctrl.clearOverlayHistory();
              setState(() => _selectedScreen = MonitorConstants.allScreensKey);
            },
          ),
        ),
      ],
    );
  }
}

class MonitorLogsPage extends StatefulWidget {
  final int initialTab;

  const MonitorLogsPage({super.key, this.initialTab = 0});

  @override
  State<MonitorLogsPage> createState() => _MonitorLogsPageState();
}

class _MonitorLogsPageState extends State<MonitorLogsPage> {
  MonitorController get _ctrl => MonitorController.instance;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_onUpdate);
  }

  @override
  void dispose() {
    _ctrl.removeListener(_onUpdate);
    super.dispose();
  }

  void _onUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _confirmReset(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      routeSettings: const RouteSettings(
        name: MonitorConstants.resetConfirmDialog,
      ),
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => MonitorConfirmDialog(
        title: LocaleKeys.resetConfirmTitle.tr,
        message: LocaleKeys.resetFlowConfirmMessage.tr,
        confirmLabel: LocaleKeys.confirm.tr,
        cancelLabel: LocaleKeys.cancel.tr,
        icon: Icons.delete_sweep_rounded,
        isDestructive: true,
        badgeLabel: LocaleKeys.badgeResetAll.tr,
      ),
    );
    if (confirmed == true && context.mounted) {
      _ctrl
        ..clearFlow()
        ..clearErrors();
    }
  }

  @override
  Widget build(BuildContext context) {
    final empty = _ctrl.globalApiLogs.isEmpty && _ctrl.routeLogs.isEmpty;

    // iOS 26: nút tròn kính, tiêu đề giữa. Chỉ còn bản đồ màn (bỏ tab Luồng /
    // Lỗi — lỗi hiện ngay trên từng màn, bấm màn để xem chi tiết).
    return MonitorResponsiveDialogWrapper(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        toolbarHeight: 60,
        leadingWidth: 64,
        leading: Center(
          child: GlassCircleButton(
            icon: Icons.arrow_back_ios_new_rounded,
            onTap: () => Navigator.of(context).pop(),
          ),
        ),
        // AppBar mặc định cắt tiêu đề bằng "…" → thu nhỏ cho vừa.
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: BodyText(
            LocaleKeys.mapScreenMapTitle.tr,
            17,
            color: MonitorColors.primaryText,
            weight: FontWeight.w600,
            overflow: TextOverflow.visible,
          ),
        ),
        centerTitle: true,
        backgroundColor: MonitorColors.pageBackground,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        actions: [
          GlassCircleButton(
            icon: Icons.delete_outline_rounded,
            color: MonitorColors.statusError,
            onTap: () => _confirmReset(context),
          ),
          const SizedBox(width: 12),
        ],
      ),
      child: ColoredBox(
        color: MonitorColors.pageBackground,
        child: empty ? const _EmptyState() : const _FlowMapList(),
      ),
    );
  }
}
