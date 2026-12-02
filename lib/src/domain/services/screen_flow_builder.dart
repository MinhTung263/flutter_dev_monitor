import '../../core/constants/monitor_constants.dart';
import '../entities/api_log_item.dart';
import '../entities/error_log_item.dart';
import '../entities/route_log_item.dart';
import '../entities/screen_flow.dart';

/// Dựng luồng màn từ nhật ký điều hướng + API + lỗi: lượt vào màn, danh sách
/// màn, lượt chuyển, cây màn. Thuần Dart (không phụ thuộc Flutter) → test
/// được độc lập với giao diện bản đồ.
abstract final class ScreenFlowBuilder {
  /// Lượt vào màn theo thời gian; API / lỗi được gán vào lượt của đúng màn
  /// (ưu tiên trùng thời gian, rồi lượt gần nhất của cùng màn).
  static List<ScreenVisit> buildVisits({
    required List<RouteLogItem> routeLogs,
    required List<ApiLogItem> apiLogs,
    required List<ErrorLogItem> errorLogs,
  }) {
    routeLogs = List<RouteLogItem>.from(routeLogs);
    apiLogs = List<ApiLogItem>.from(apiLogs);
    routeLogs.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    apiLogs.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    final List<ScreenVisit> visits = [];
    ScreenVisit? currentVisit;
    final List<String> activeStack = [];

    for (final route in routeLogs) {
      final isPageStart =
          route.event == RouteLogItem.eventPush ||
          route.event == RouteLogItem.eventReplace;

      if (isPageStart) {
        if (currentVisit != null) {
          currentVisit.endTime = route.timestamp;
        }

        if (route.event == RouteLogItem.eventPush) {
          activeStack.add(route.route);
        } else if (route.event == RouteLogItem.eventReplace) {
          if (activeStack.isNotEmpty) {
            activeStack.removeLast();
          }
          activeStack.add(route.route);
        }

        currentVisit = ScreenVisit(
          route: route.route,
          startTime: route.timestamp,
          routeItem: route,
          depth: activeStack.length,
        );
        visits.add(currentVisit);
      } else if (route.event == RouteLogItem.eventPop) {
        if (currentVisit != null) {
          currentVisit.endTime = route.timestamp;
        }

        if (activeStack.isNotEmpty && activeStack.last == route.route) {
          activeStack.removeLast();
        }

        final parentRouteName =
            activeStack.isNotEmpty && activeStack.last != route.route
            ? activeStack.last
            : MonitorConstants.unknownRoute;

        currentVisit = ScreenVisit(
          route: parentRouteName,
          startTime: route.timestamp,
          routeItem: route,
          depth: activeStack.length,
        );
        visits.add(currentVisit);
      }
    }

    for (final api in apiLogs) {
      ScreenVisit? matchedVisit;
      // Clean popup suffix if any, to match the page visit route
      final cleanScreen = api.screen.contains(' -> ')
          ? api.screen.split(' -> ')[0]
          : api.screen;
      final apiRouteBase = cleanScreen.contains('#')
          ? cleanScreen.split('#')[0]
          : cleanScreen;

      // 1. Try to find a visit of the SAME route (by base path) that overlaps in time.
      for (final visit in visits) {
        final visitRouteBase = visit.route.contains('#')
            ? visit.route.split('#')[0]
            : visit.route;
        if (visitRouteBase == apiRouteBase) {
          final afterStart =
              api.timestamp.isAfter(visit.startTime) ||
              api.timestamp.isAtSameMomentAs(visit.startTime);
          final beforeEnd =
              visit.endTime == null || api.timestamp.isBefore(visit.endTime!);
          if (afterStart && beforeEnd) {
            matchedVisit = visit;
            break;
          }
        }
      }

      // 2. If no time-matching visit of the same route is found (e.g. API logged after pop),
      // associate with the most recent visit of the SAME route (by base path) before/at the API timestamp.
      if (matchedVisit == null) {
        for (final visit in visits.reversed) {
          final visitRouteBase = visit.route.contains('#')
              ? visit.route.split('#')[0]
              : visit.route;
          if (visitRouteBase == apiRouteBase) {
            final startedBefore =
                api.timestamp.isAfter(visit.startTime) ||
                api.timestamp.isAtSameMomentAs(visit.startTime);
            if (startedBefore) {
              matchedVisit = visit;
              break;
            }
          }
        }
      }

      // 3. Fallback: if still no match, get the absolute latest visit of the same route (by base path).
      if (matchedVisit == null) {
        for (final visit in visits.reversed) {
          final visitRouteBase = visit.route.contains('#')
              ? visit.route.split('#')[0]
              : visit.route;
          if (visitRouteBase == apiRouteBase) {
            matchedVisit = visit;
            break;
          }
        }
      }

      // 4. Fallback: only if no visit of the same route exists, try matching any visit by timestamp.
      if (matchedVisit == null) {
        for (final visit in visits) {
          final afterStart =
              api.timestamp.isAfter(visit.startTime) ||
              api.timestamp.isAtSameMomentAs(visit.startTime);
          final beforeEnd =
              visit.endTime == null || api.timestamp.isBefore(visit.endTime!);
          if (afterStart && beforeEnd) {
            matchedVisit = visit;
            break;
          }
        }
      }

      if (matchedVisit != null) {
        matchedVisit.apiLogs.add(api);
      } else {
        if (visits.isNotEmpty) {
          final sameScreenVisit = visits.lastWhere((v) {
            final vBase = v.route.contains('#')
                ? v.route.split('#')[0]
                : v.route;
            return vBase == apiRouteBase;
          }, orElse: () => visits.last);
          sameScreenVisit.apiLogs.add(api);
        } else if (currentVisit != null) {
          currentVisit.apiLogs.add(api);
        }
      }
    }

    errorLogs = List<ErrorLogItem>.from(errorLogs);
    errorLogs.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    for (final err in errorLogs) {
      ScreenVisit? matchedVisit;
      // Clean popup suffix if any
      final cleanScreen = err.screen.contains(' -> ')
          ? err.screen.split(' -> ')[0]
          : err.screen;
      final errRouteBase = cleanScreen.contains('#')
          ? cleanScreen.split('#')[0]
          : cleanScreen;

      // 1. Try to find a visit of the SAME route (by base path) that overlaps in time.
      for (final visit in visits) {
        final visitRouteBase = visit.route.contains('#')
            ? visit.route.split('#')[0]
            : visit.route;
        if (visitRouteBase == errRouteBase) {
          final afterStart =
              err.timestamp.isAfter(visit.startTime) ||
              err.timestamp.isAtSameMomentAs(visit.startTime);
          final beforeEnd =
              visit.endTime == null || err.timestamp.isBefore(visit.endTime!);
          if (afterStart && beforeEnd) {
            matchedVisit = visit;
            break;
          }
        }
      }

      // 2. If no time-matching visit of the same route is found (e.g. Error logged after pop),
      // associate with the most recent visit of the SAME route (by base path) before/at the Error timestamp.
      if (matchedVisit == null) {
        for (final visit in visits.reversed) {
          final visitRouteBase = visit.route.contains('#')
              ? visit.route.split('#')[0]
              : visit.route;
          if (visitRouteBase == errRouteBase) {
            final startedBefore =
                err.timestamp.isAfter(visit.startTime) ||
                err.timestamp.isAtSameMomentAs(visit.startTime);
            if (startedBefore) {
              matchedVisit = visit;
              break;
            }
          }
        }
      }

      // 3. Fallback: if still no match, get the absolute latest visit of the same route (by base path).
      if (matchedVisit == null) {
        for (final visit in visits.reversed) {
          final visitRouteBase = visit.route.contains('#')
              ? visit.route.split('#')[0]
              : visit.route;
          if (visitRouteBase == errRouteBase) {
            matchedVisit = visit;
            break;
          }
        }
      }

      // 4. Fallback: only if no visit of the same route exists, try matching any visit by timestamp.
      if (matchedVisit == null) {
        for (final visit in visits) {
          final afterStart =
              err.timestamp.isAfter(visit.startTime) ||
              err.timestamp.isAtSameMomentAs(visit.startTime);
          final beforeEnd =
              visit.endTime == null || err.timestamp.isBefore(visit.endTime!);
          if (afterStart && beforeEnd) {
            matchedVisit = visit;
            break;
          }
        }
      }

      if (matchedVisit != null) {
        matchedVisit.errorLogs.add(err);
      } else {
        if (visits.isNotEmpty) {
          final sameScreenVisit = visits.lastWhere((v) {
            final vBase = v.route.contains('#')
                ? v.route.split('#')[0]
                : v.route;
            return vBase == errRouteBase;
          }, orElse: () => visits.last);
          sameScreenVisit.errorLogs.add(err);
        } else if (currentVisit != null) {
          currentVisit.errorLogs.add(err);
        }
      }
    }

    return visits;
  }

  /// Các màn theo thứ tự vào lần đầu (bỏ màn không xác định).
  static List<String> uniqueRoutes(List<ScreenVisit> visits) {
    final List<String> routes = [];
    for (final visit in visits) {
      if (visit.route != MonitorConstants.unknownRoute &&
          !routes.contains(visit.route)) {
        routes.add(visit.route);
      }
    }
    if (routes.isEmpty) {
      routes.add(MonitorConstants.unknownRoute);
    }
    return routes;
  }

  /// Lượt chuyển giữa các lượt vào màn liên tiếp, gộp theo cặp (giữ thứ tự
  /// xuất hiện lần đầu).
  static List<ScreenTransition> transitions(List<ScreenVisit> visits) {
    final Map<String, ScreenTransition> transitionMap = {};
    for (int i = 0; i < visits.length - 1; i++) {
      final from = visits[i].route;
      final to = visits[i + 1].route;
      if (from == to ||
          from == MonitorConstants.unknownRoute ||
          to == MonitorConstants.unknownRoute) {
        continue;
      }
      final isBack = visits[i + 1].routeItem.event == RouteLogItem.eventPop;
      final key = '$from->$to';
      if (transitionMap.containsKey(key)) {
        transitionMap[key]!.count++;
      } else {
        transitionMap[key] = ScreenTransition(
          from: from,
          to: to,
          isBack: isBack,
        );
      }
    }
    return transitionMap.values.toList();
  }

  /// Cây màn (cha = màn mở lần đầu) + thứ tự đọc.
  static ScreenTree tree(
    List<String> routes,
    List<ScreenTransition> transitions,
  ) {
    final routeSet = routes.toSet();
    final parent = <String, String>{};
    final children = <String, List<String>>{
      for (final r in routes) r: <String>[],
    };
    final seen = <String>{if (routes.isNotEmpty) routes.first};
    for (final t in transitions) {
      if (t.isBack || t.from == t.to) continue;
      if (!routeSet.contains(t.from) || !routeSet.contains(t.to)) continue;
      seen.add(t.from);
      if (!seen.add(t.to)) continue;
      parent[t.to] = t.from;
      children[t.from]!.add(t.to);
    }
    final roots = routes.where((r) => !parent.containsKey(r)).toList();
    final depth = <String, int>{};
    final order = <String>[];
    void walk(String r, int d) {
      depth[r] = d;
      order.add(r);
      for (final c in children[r]!) {
        walk(c, d + 1);
      }
    }

    for (final r in roots) {
      walk(r, 0);
    }
    return ScreenTree(
      parent: parent,
      children: children,
      roots: roots,
      depth: depth,
      order: order,
    );
  }
}
