part of '../monitor_dashboard_page.dart';

// Thẻ màn trên bản đồ.

class _FlowMapStateCard extends StatelessWidget {
  final String route;
  final String routeType;
  final int visitCount;
  final List<ApiLogItem> apiLogs;
  final List<ErrorLogItem> flutterErrors;
  final bool isCurrent;
  final bool isFocused;
  final double width;
  final double height;
  final VoidCallback onTap;
  final VoidCallback? onOpenApis;

  const _FlowMapStateCard({
    required this.route,
    required this.routeType,
    required this.visitCount,
    required this.apiLogs,
    required this.flutterErrors,
    required this.isCurrent,
    this.isFocused = false,
    required this.width,
    required this.height,
    required this.onTap,
    this.onOpenApis,
  });

  /// Icon · màu · nhãn theo loại màn (kiểu ô icon màu của Apple).
  static (IconData, Color, String) _typeStyle(String type) {
    switch (type) {
      case 'bottomSheet':
        return (
          Icons.call_to_action_rounded,
          MonitorColors.systemPurple,
          LocaleKeys.mapRouteTypeSheet.tr,
        );
      case 'dialog':
      case 'popup':
        return (
          Icons.picture_in_picture_alt_rounded,
          MonitorColors.systemOrange,
          LocaleKeys.mapRouteTypeDialog.tr,
        );
      case 'page':
      default:
        return (
          Icons.phone_iphone_rounded,
          MonitorColors.systemBlue,
          LocaleKeys.mapRouteTypePage.tr,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalApis = apiLogs.length;
    final errorCount = apiLogs.where((api) => !api.isSuccess).length;
    final slowCount = apiLogs
        .where((api) => api.isSuccess && api.isSlow)
        .length;
    final okCount = totalApis - errorCount - slowCount;
    final issues = errorCount + flutterErrors.length;
    final (icon, tint, typeLabel) = _typeStyle(routeType);

    const radius = BorderRadius.all(Radius.circular(18));
    final highlighted = isFocused || isCurrent;
    final borderColor = highlighted
        ? MonitorColors.accent
        : (issues > 0
              ? MonitorColors.statusError.withValues(alpha: 0.45)
              : MonitorColors.divider);

    // Dòng tóm tắt API: "21 API · 1 chậm · 1 lỗi" (màu chỉ ở chữ cần chú ý).
    final apiParts = <(String, Color?)>[
      (totalApis == 0 ? LocaleKeys.mapNoApiCalls.tr : '$totalApis API', null),
      if (slowCount > 0)
        (
          LocaleKeys.apiCountSlow.trWith({'count': slowCount}),
          MonitorColors.statusSlow,
        ),
      if (issues > 0)
        (
          LocaleKeys.apiCountErrors.trWith({'count': issues}),
          MonitorColors.statusError,
        ),
    ];

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: [
                  BoxShadow(
                    color: (highlighted ? MonitorColors.accent : Colors.black)
                        .withValues(
                          alpha: highlighted
                              ? 0.22
                              : (MonitorColors.isDark ? 0.4 : 0.07),
                        ),
                    blurRadius: highlighted ? 22 : 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: MonitorColors.surface,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: radius,
                  side: BorderSide(
                    color: borderColor,
                    width: highlighted ? 2 : 0.5,
                  ),
                ),
                child: InkWell(
                  borderRadius: radius,
                  onTap: onTap,
                  child: Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 10, 8, 9),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: tint,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Icon(
                                    icon,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      // Ô cố định kích thước: chữ dài thu
                                      // nhỏ cho vừa một dòng (không "…").
                                      _fitLine(
                                        BodyText(
                                          MonitorController.formatRouteName(
                                            route,
                                          ),
                                          13.5,
                                          color: MonitorColors.primaryText,
                                          weight: FontWeight.w600,
                                        ),
                                      ),
                                      _fitLine(
                                        BodyText(
                                          '$typeLabel · ${LocaleKeys.statsVisits.trWith({'count': visitCount})}',
                                          11,
                                          color: MonitorColors.secondaryText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: onOpenApis,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _fitLine(
                                      Text.rich(
                                        TextSpan(
                                          children: [
                                            for (
                                              var k = 0;
                                              k < apiParts.length;
                                              k++
                                            )
                                              TextSpan(
                                                text: k == 0
                                                    ? apiParts[k].$1
                                                    : ' · ${apiParts[k].$1}',
                                                style: TextStyle(
                                                  color:
                                                      apiParts[k].$2 ??
                                                      (totalApis == 0
                                                          ? MonitorColors
                                                                .tertiaryText
                                                          : MonitorColors
                                                                .secondaryText),
                                                  fontWeight:
                                                      apiParts[k].$2 != null
                                                      ? FontWeight.w600
                                                      : FontWeight.w500,
                                                ),
                                              ),
                                          ],
                                        ),
                                        style: MonitorTextStyle.body(11.5),
                                        textScaler: TextScaler.noScaling,
                                        softWrap: false,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 16,
                                    color: highlighted
                                        ? MonitorColors.accent
                                        : MonitorColors.tertiaryText,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Dải trạng thái API mảnh ở mép dưới thẻ.
                      if (totalApis > 0)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 3,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (okCount > 0)
                                Expanded(
                                  flex: okCount,
                                  child: ColoredBox(
                                    color: MonitorColors.statusSuccess
                                        .withValues(alpha: 0.8),
                                  ),
                                ),
                              if (slowCount > 0)
                                Expanded(
                                  flex: slowCount,
                                  child: ColoredBox(
                                    color: MonitorColors.statusSlow,
                                  ),
                                ),
                              if (errorCount > 0)
                                Expanded(
                                  flex: errorCount,
                                  child: ColoredBox(
                                    color: MonitorColors.statusError,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Màn hiện tại: chấm xanh viền trắng + quầng như "vị trí của bạn"
          // trên Apple Maps.
          if (isCurrent)
            Positioned(
              top: -7,
              right: -7,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: MonitorColors.accent.withValues(alpha: 0.22),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: MonitorColors.accent,
                    border: Border.all(color: Colors.white, width: 2.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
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

/// Một dòng chữ trong ô cố định: thu nhỏ khi không đủ chỗ thay vì cắt.
Widget _fitLine(Widget child) => FittedBox(
  fit: BoxFit.scaleDown,
  alignment: Alignment.centerLeft,
  child: child,
);
