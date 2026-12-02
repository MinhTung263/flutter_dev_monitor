part of 'monitor_dashboard_page.dart';

// ─── Route log section ────────────────────────────────────────────────────────

/// Data model for one row in the git-style graph.
class _GitNode {
  final Object item;

  /// 0-indexed lane (column) where this event's dot sits.
  final int lane;

  /// Lanes that have a vertical line going UP (toward newer events = rows above).
  final Set<int> topLanes;

  /// Lanes that have a vertical line going DOWN (toward older events = rows below).
  final Set<int> bottomLanes;

  /// True when this is a PUSH and the new lane branches from its parent.
  final bool isBranch;

  /// True when this is a POP and the lane merges back to its parent.
  final bool isMerge;

  /// The active navigator routes on the stack during this transition.
  final List<String> activeStack;

  /// Number of APIs called during this route session.
  int apiCount = 0;

  /// Total duration (in ms) of APIs called during this route session.
  int apiDurationMs = 0;

  _GitNode({
    required this.item,
    required this.lane,
    required this.topLanes,
    required this.bottomLanes,
    this.isBranch = false,
    this.isMerge = false,
    required this.activeStack,
  });

  RouteLogItem get routeItem => item as RouteLogItem;

  int get maxLane {
    final all = <int>{...topLanes, ...bottomLanes, lane};
    return all.isEmpty ? 0 : all.reduce(math.max);
  }
}

/// Replays [logs] (newest-first) chronologically and computes a [_GitNode]
/// per event that encodes lane positions and connector geometry.
List<_GitNode> _buildGitNodes(List<RouteLogItem> logs) {
  if (logs.isEmpty) return [];

  // logs is newest-first → reverse for chronological replay
  final chrono = logs.reversed.toList();

  // Compute navigator stack state after each chronological event.
  // states[0] = empty (before first event), states[i+1] = after chrono[i].
  final states = <List<String>>[[]];
  for (final item in chrono) {
    final s = List<String>.from(states.last);
    switch (item.event) {
      case RouteLogItem.eventPush:
        s.add(item.route);
        break;
      case RouteLogItem.eventPop:
        if (s.isNotEmpty) s.removeLast();
        break;
      default: // REPLACE
        if (s.isNotEmpty) s.removeLast();
        s.add(item.route);
    }
    states.add(s);
  }

  final nodes = <_GitNode>[];
  for (int di = 0; di < chrono.length; di++) {
    final ci = chrono.length - 1 - di; // chronological index
    final item = chrono[ci];
    final before = states[ci]; // stack before this event
    final after = states[ci + 1]; // stack after this event

    final int lane;
    final bool isBranch;
    final bool isMerge;

    switch (item.event) {
      case RouteLogItem.eventPush:
        lane = before.length; // 0-indexed depth of the newly pushed route
        isBranch = before.isNotEmpty; // branch from parent lane
        isMerge = false;
        break;
      case RouteLogItem.eventPop:
        lane = after.length; // depth of the route that was popped
        isBranch = false;
        isMerge = after.isNotEmpty; // merge to parent lane
        break;
      default: // REPLACE keeps the same depth
        lane = math.max(0, before.length - 1);
        isBranch = false;
        isMerge = false;
    }

    // topLanes: lanes active AFTER the event (connecting to rows above = newer)
    final topLanes = Set<int>.from(List.generate(after.length, (i) => i));
    // bottomLanes: lanes active BEFORE the event (connecting to rows below = older)
    final bottomLanes = Set<int>.from(List.generate(before.length, (i) => i));

    nodes.add(
      _GitNode(
        item: item,
        lane: lane,
        topLanes: topLanes,
        bottomLanes: bottomLanes,
        isBranch: isBranch,
        isMerge: isMerge,
        activeStack: List<String>.from({...before, ...after}),
      ),
    );
  }
  return nodes;
}
