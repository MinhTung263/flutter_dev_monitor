import 'package:flutter_dev_monitor/src/domain/entities/route_log_item.dart';
import 'package:flutter_dev_monitor/src/domain/entities/screen_flow.dart';
import 'package:flutter_dev_monitor/src/domain/services/screen_flow_builder.dart';
import 'package:flutter_dev_monitor/src/domain/services/screen_map_layout.dart';
import 'package:flutter_test/flutter_test.dart';

/// Nhật ký: S → H → (P → G ↩, P ↩) → (K → L ↩, K ↩) → B ↩ → P ↩
List<RouteLogItem> _logs() {
  final t0 = DateTime(2026, 1, 1, 10);
  var i = 0;
  RouteLogItem e(String ev, String r) => RouteLogItem(
    id: i,
    event: ev,
    route: r,
    timestamp: t0.add(Duration(seconds: i++)),
  );
  const push = RouteLogItem.eventPush, pop = RouteLogItem.eventPop;
  return [
    e(push, 'S'),
    e(push, 'H'),
    e(push, 'P'),
    e(push, 'G'),
    e(pop, 'G'),
    e(pop, 'P'),
    e(push, 'K'),
    e(push, 'L'),
    e(pop, 'L'),
    e(pop, 'K'),
    e(push, 'B'),
    e(pop, 'B'),
    e(push, 'P'),
    e(pop, 'P'),
  ];
}

void main() {
  final visits = ScreenFlowBuilder.buildVisits(
    routeLogs: _logs(),
    apiLogs: const [],
    errorLogs: const [],
  );
  final routes = ScreenFlowBuilder.uniqueRoutes(visits);
  final transitions = ScreenFlowBuilder.transitions(visits);
  final tree = ScreenFlowBuilder.tree(routes, transitions);

  test('cây màn: cha = màn mở lần đầu, thứ tự đọc cha trước con', () {
    expect(routes, ['S', 'H', 'P', 'G', 'K', 'L', 'B']);
    expect(tree.roots, ['S']);
    expect(tree.parent, {
      'H': 'S',
      'P': 'H',
      'G': 'P',
      'K': 'H',
      'L': 'K',
      'B': 'H',
    });
    expect(tree.order, ['S', 'H', 'P', 'G', 'K', 'L', 'B']);
    expect(tree.depth['L'], 3);
    // H → P đi 2 lần, gộp thành một lượt chuyển ×2.
    expect(transitions.firstWhere((t) => t.key == 'H->P').count, 2);
  });

  const layout = ScreenMapLayout(
    cardWidth: 175,
    cardHeight: 80,
    centerX: 1200,
    startY: 600,
  );

  bool overlaps(Map<String, dynamic> pts) {
    final list = pts.values.toList();
    for (var a = 0; a < list.length; a++) {
      for (var b = a + 1; b < list.length; b++) {
        if ((list[a].x - list[b].x).abs() < 175 &&
            (list[a].y - list[b].y).abs() < 80) {
          return true;
        }
      }
    }
    return false;
  }

  for (final mode in ScreenMapLayoutMode.values) {
    test('bố cục ${mode.name}: đủ mọi màn, không thẻ nào đè nhau, ổn định', () {
      Map<String, dynamic> run() => layout.layout(
        mode,
        tree: tree,
        routes: routes,
        transitions: transitions,
        viewportAspect: 1.4,
      );
      final pts = run();
      expect(pts.keys.toSet(), routes.toSet());
      expect(overlaps(pts), isFalse);
      expect(run(), pts); // mở lại vẫn y nguyên
      expect(pts.values.every((p) => p.x >= 0 && p.y >= 0), isTrue);
    });
  }

  test('cây: con nằm dưới cha; luồng: mỗi màn một dòng theo thứ tự cây', () {
    final t = layout.treeLayout(tree);
    for (final e in tree.parent.entries) {
      expect(t[e.key]!.y, greaterThan(t[e.value]!.y));
    }
    final s = layout.stream(tree);
    final ys = [for (final r in tree.order) s[r]!.y];
    expect(ys, [...ys]..sort());
  });

  test('vòng tròn: màn nhiều kết nối nhất ở giữa', () {
    expect(ScreenMapLayout.hubOf(routes, transitions), 'H');
    final c = layout.circular(tree, routes: routes, transitions: transitions);
    expect(c['H']!.x, 1200);
  });

  test('lượt chuyển quay lại được đánh dấu isBack', () {
    final back = transitions.where((t) => t.isBack).map((t) => t.key).toSet();
    expect(back, containsAll(<String>{'G->P', 'P->H', 'L->K', 'K->H'}));
    expect(
      transitions.whereType<ScreenTransition>().length,
      transitions.length,
    );
  });
}
