import 'api_log_item.dart';
import 'error_log_item.dart';
import 'route_log_item.dart';

/// Một lượt ở trên một màn (từ lúc vào tới lúc rời), kèm API / lỗi xảy ra
/// trong lúc đó.
class ScreenVisit {
  final String route;
  final DateTime startTime;
  DateTime? endTime;
  final List<ApiLogItem> apiLogs = [];
  final List<ErrorLogItem> errorLogs = [];
  final RouteLogItem routeItem;
  final int depth;

  ScreenVisit({
    required this.route,
    required this.startTime,
    required this.routeItem,
    required this.depth,
  });

  Duration get duration => endTime != null
      ? endTime!.difference(startTime)
      : DateTime.now().difference(startTime);

  int get errorCount => apiLogs.where((api) => !api.isSuccess).length;
  int get slowCount => apiLogs.where((api) => api.isSlow).length;
  int get successCount =>
      apiLogs.where((api) => api.isSuccess && !api.isSlow).length;
}

/// Lượt chuyển từ màn [from] sang [to] (gộp theo cặp, đếm [count]).
/// [isBack] = quay lại (pop) chứ không phải mở mới.
class ScreenTransition {
  final String from;
  final String to;
  int count = 1;
  final bool isBack;

  ScreenTransition({required this.from, required this.to, this.isBack = false});

  String get key => '$from->$to';
}

/// Cây màn: cha của một màn = màn đã mở nó LẦN ĐẦU (theo thời gian).
class ScreenTree {
  final Map<String, String> parent;
  final Map<String, List<String>> children;
  final List<String> roots;
  final Map<String, int> depth;

  /// Thứ tự đọc: cha trước, các con (theo thứ tự mở) ngay sau.
  final List<String> order;

  const ScreenTree({
    required this.parent,
    required this.children,
    required this.roots,
    required this.depth,
    required this.order,
  });
}
