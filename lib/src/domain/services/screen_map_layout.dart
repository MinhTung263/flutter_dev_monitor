import 'dart:math' as math;

import '../entities/screen_flow.dart';

/// Các kiểu bố cục của bản đồ màn.
enum ScreenMapLayoutMode { tree, grid, stream, circular }

/// Tính vị trí (tâm thẻ) của từng màn trên bản đồ cho mỗi kiểu bố cục.
/// Thuần Dart (dùng [math.Point], không phụ thuộc Flutter) → test được độc
/// lập với giao diện.
///
/// Mọi bố cục đều dựa trên [ScreenTree] (cha = màn mở lần đầu) nên luôn giữ
/// đúng thứ tự đọc.
class ScreenMapLayout {
  final double cardWidth;
  final double cardHeight;

  /// Tâm ngang / mép trên mong muốn của nội dung trên canvas.
  final double centerX;
  final double startY;

  /// Mép trái tối thiểu (canvas không có toạ độ âm).
  final double minLeft;

  const ScreenMapLayout({
    required this.cardWidth,
    required this.cardHeight,
    required this.centerX,
    required this.startY,
    this.minLeft = 1000,
  });

  Map<String, math.Point<double>> layout(
    ScreenMapLayoutMode mode, {
    required ScreenTree tree,
    required List<String> routes,
    required List<ScreenTransition> transitions,
    double viewportAspect = 1,
  }) {
    switch (mode) {
      case ScreenMapLayoutMode.tree:
        return treeLayout(tree);
      case ScreenMapLayoutMode.grid:
        return grid(tree, viewportAspect: viewportAspect);
      case ScreenMapLayoutMode.stream:
        return stream(tree);
      case ScreenMapLayoutMode.circular:
        return circular(tree, routes: routes, transitions: transitions);
    }
  }

  /// Cây gọn (tidy tree): mỗi nhánh chiếm đúng bề rộng các con, cha nằm giữa
  /// các con, tầng cách đều; lệch nhẹ cố định theo tên màn cho tự nhiên
  /// (nhỏ hơn khe giữa các thẻ → không đè nhau / không đổi tầng).
  Map<String, math.Point<double>> treeLayout(ScreenTree tree) {
    final slotW = cardWidth + 40.0; // bề rộng một ô lá
    final levelH = cardHeight + 80.0; // khoảng cách tầng
    final span = <String, int>{};
    int measure(String r) {
      final kids = tree.children[r] ?? const <String>[];
      final w = kids.isEmpty
          ? 1
          : kids.fold<int>(0, (sum, c) => sum + measure(c));
      span[r] = w;
      return w;
    }

    final raw = <String, math.Point<double>>{};
    void place(String r, double left, int depth) {
      final kids = tree.children[r] ?? const <String>[];
      if (kids.isEmpty) {
        raw[r] = math.Point(left + slotW / 2, depth * levelH);
        return;
      }
      var cursor = left;
      for (final c in kids) {
        place(c, cursor, depth + 1);
        cursor += span[c]! * slotW;
      }
      raw[r] = math.Point(
        (raw[kids.first]!.x + raw[kids.last]!.x) / 2,
        depth * levelH,
      );
    }

    var left = 0.0;
    for (final r in tree.roots) {
      measure(r);
      place(r, left, 0);
      // Các cây rời nhau cách thêm nửa ô cho dễ phân biệt.
      left += span[r]! * slotW + slotW / 2;
    }
    if (raw.isEmpty) return raw;

    var minX = double.infinity, maxX = -double.infinity;
    for (final p in raw.values) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
    }
    final shiftX = math.max(centerX - (minX + maxX) / 2, minLeft - minX);
    return {
      for (final e in raw.entries)
        e.key: math.Point(
          e.value.x + shiftX + (seededRandom(e.key, 1) - 0.5) * 28.0,
          e.value.y + startY + (seededRandom(e.key, 2) - 0.5) * 36.0,
        ),
    };
  }

  /// Lưới: số cột theo số màn & tỉ lệ khung nhìn, đọc trái → phải theo thứ
  /// tự cây; hàng cuối thiếu thẻ được căn giữa.
  Map<String, math.Point<double>> grid(
    ScreenTree tree, {
    double viewportAspect = 1,
  }) {
    final order = tree.order;
    final n = order.length;
    final cellW = cardWidth + 40.0;
    final cellH = cardHeight + 56.0;
    final columns = n <= 1
        ? 1
        : math
              .sqrt(n * viewportAspect * cellH / cellW)
              .ceil()
              .clamp(1, math.min(n, 8));
    final rows = (n / columns).ceil();
    final startX = centerX - (columns - 1) * cellW / 2;
    final out = <String, math.Point<double>>{};
    for (var i = 0; i < n; i++) {
      final row = i ~/ columns;
      final col = i % columns;
      final inRow = row == rows - 1 ? n - row * columns : columns;
      final rowShift = (columns - inRow) * cellW / 2;
      out[order[i]] = math.Point(
        startX + col * cellW + rowShift,
        startY + row * cellH,
      );
    }
    return out;
  }

  /// Luồng: dòng thời gian dọc như cây thư mục — mỗi màn một dòng theo thứ
  /// tự cây, thụt vào theo độ sâu.
  Map<String, math.Point<double>> stream(ScreenTree tree) {
    final rowH = cardHeight + 44.0;
    const indent = 120.0;
    final maxDepth = tree.depth.values.fold<int>(0, math.max);
    final startX = centerX - maxDepth * indent / 2;
    return {
      for (var i = 0; i < tree.order.length; i++)
        tree.order[i]: math.Point(
          startX + (tree.depth[tree.order[i]] ?? 0) * indent,
          startY + i * rowH,
        ),
    };
  }

  /// Vòng tròn (hub & spoke): màn nhiều kết nối nhất ở giữa, các màn khác
  /// trên vòng elip theo thứ tự cây; nhiều màn → 2 vòng.
  Map<String, math.Point<double>> circular(
    ScreenTree tree, {
    required List<String> routes,
    required List<ScreenTransition> transitions,
  }) {
    if (routes.isEmpty) return {};
    final hub = hubOf(routes, transitions);
    final others = tree.order.where((r) => r != hub).toList();
    final out = <String, math.Point<double>>{hub: math.Point(centerX, startY)};
    final perCard = cardWidth + 36.0;
    const innerCap = 10;
    final split = others.length > innerCap + 2;
    final inner = split ? others.sublist(0, innerCap) : others;
    final outer = split ? others.sublist(innerCap) : const <String>[];
    void ring(List<String> items, double minR) {
      if (items.isEmpty) return;
      final r = math.max(minR, items.length * perCard / (2 * math.pi));
      final rx = r * 1.25;
      final ry = r * 0.8;
      for (var i = 0; i < items.length; i++) {
        final angle = -math.pi / 2 + i * 2 * math.pi / items.length;
        out[items[i]] = math.Point(
          centerX + rx * math.cos(angle),
          startY + ry * math.sin(angle),
        );
      }
    }

    ring(inner, 230.0);
    ring(outer, 230.0 + 190.0 + inner.length * 4.0);
    return out;
  }

  /// Màn có nhiều lượt chuyển vào / ra nhất (hoà → màn xuất hiện trước).
  static String hubOf(List<String> routes, List<ScreenTransition> transitions) {
    final degree = <String, int>{for (final r in routes) r: 0};
    for (final t in transitions) {
      if (t.from == t.to) continue;
      if (degree.containsKey(t.from)) degree[t.from] = degree[t.from]! + 1;
      if (degree.containsKey(t.to)) degree[t.to] = degree[t.to]! + 1;
    }
    return routes.reduce((a, b) => degree[b]! > degree[a]! ? b : a);
  }

  /// Số giả ngẫu nhiên cố định trong [0, 1) theo [key] (mở lại vẫn y nguyên).
  static double seededRandom(String key, int salt) {
    int hash = key.hashCode ^ (salt * 0x45d9f3b);
    hash = ((hash >> 16) ^ hash) * 0x45d9f3b;
    hash = ((hash >> 16) ^ hash) * 0x45d9f3b;
    hash = (hash >> 16) ^ hash;
    return ((hash & 0x7FFFFFFF) % 10000) / 10000.0;
  }
}
