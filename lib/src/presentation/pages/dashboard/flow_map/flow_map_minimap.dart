part of '../monitor_dashboard_page.dart';

// Minimap góc dưới bản đồ.

class _MiniMap extends StatelessWidget {
  final TransformationController transformationController;
  final Map<String, Offset> nodePositions;
  final List<ScreenTransition> transitions;
  final String activeRoute;
  final double canvasWidth;
  final double canvasHeight;
  final Size viewportSize;
  final Function(Offset localPos)? onGesture;
  final Set<String> issueRoutes;

  static const double width = 136.0;
  static const double height = 88.0;

  /// Kích thước thẻ trên bản đồ (khớp _FlowMapStateCard) — dùng chung cho
  /// vẽ minimap và đổi toạ độ khi chạm.
  static const double cardHalfW = 87.5;
  static const double cardHalfH = 40.0;
  static const double padding = 8.0;

  const _MiniMap({
    required this.transformationController,
    required this.nodePositions,
    required this.transitions,
    required this.activeRoute,
    required this.canvasWidth,
    required this.canvasHeight,
    required this.viewportSize,
    required this.issueRoutes,
    this.onGesture,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanStart: (details) => onGesture?.call(details.localPosition),
      onPanUpdate: (details) => onGesture?.call(details.localPosition),
      onTapDown: (details) => onGesture?.call(details.localPosition),
      child: ValueListenableBuilder<Matrix4>(
        valueListenable: transformationController,
        builder: (context, matrix, _) {
          const radius = BorderRadius.all(Radius.circular(18));
          return SizedBox(
            width: width,
            height: height,
            child: Stack(
              children: [
                const Positioned.fill(
                  child: GlassSurface(
                    borderRadius: radius,
                    child: SizedBox.expand(),
                  ),
                ),
                ClipRRect(
                  borderRadius: radius,
                  child: CustomPaint(
                    size: const Size(width, height),
                    painter: _MiniMapPainter(
                      matrix: matrix,
                      nodePositions: nodePositions,
                      transitions: transitions,
                      activeRoute: activeRoute,
                      canvasWidth: canvasWidth,
                      canvasHeight: canvasHeight,
                      viewportSize: viewportSize,
                      width: width,
                      height: height,
                      isDark: MonitorColors.isDark,
                      issueRoutes: issueRoutes,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MiniMapPainter extends CustomPainter {
  final Matrix4 matrix;
  final Map<String, Offset> nodePositions;
  final List<ScreenTransition> transitions;
  final String activeRoute;
  final double canvasWidth;
  final double canvasHeight;
  final Size viewportSize;
  final double width;
  final double height;
  final bool isDark;
  final Set<String> issueRoutes;

  _MiniMapPainter({
    required this.matrix,
    required this.nodePositions,
    required this.transitions,
    required this.activeRoute,
    required this.canvasWidth,
    required this.canvasHeight,
    required this.viewportSize,
    required this.width,
    required this.height,
    required this.isDark,
    required this.issueRoutes,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (nodePositions.isEmpty) return;

    double minX = double.infinity;
    double maxX = double.negativeInfinity;
    double minY = double.infinity;
    double maxY = double.negativeInfinity;

    for (final pos in nodePositions.values) {
      if (pos.dx < minX) minX = pos.dx;
      if (pos.dx > maxX) maxX = pos.dx;
      if (pos.dy < minY) minY = pos.dy;
      if (pos.dy > maxY) maxY = pos.dy;
    }

    const double cardHalfW = _MiniMap.cardHalfW;
    const double cardHalfH = _MiniMap.cardHalfH;

    minX -= cardHalfW;
    maxX += cardHalfW;
    minY -= cardHalfH;
    maxY += cardHalfH;

    final contentW = (maxX - minX).abs();
    final contentH = (maxY - minY).abs();
    final double safeContentW = contentW < 1 ? 1 : contentW;
    final double safeContentH = contentH < 1 ? 1 : contentH;

    const double padding = _MiniMap.padding;
    final double scaleX = (width - padding * 2) / safeContentW;
    final double scaleY = (height - padding * 2) / safeContentH;
    final double mmScale = math.min(scaleX, scaleY);

    final double offsetX =
        padding + (width - padding * 2 - safeContentW * mmScale) / 2;
    final double offsetY =
        padding + (height - padding * 2 - safeContentH * mmScale) / 2;

    Offset toMiniMap(Offset point) => Offset(
      (point.dx - minX) * mmScale + offsetX,
      (point.dy - minY) * mmScale + offsetY,
    );

    // 0. Lưới chấm mờ (như nền bản đồ / Freeform).
    final dot = Paint()
      ..color = MonitorColors.tertiaryText.withValues(alpha: 0.22);
    for (double y = 6; y < size.height; y += 8) {
      for (double x = 6; x < size.width; x += 8) {
        canvas.drawCircle(Offset(x, y), 0.6, dot);
      }
    }

    final nodeW = math.max(8.0, cardHalfW * 2 * mmScale);
    final nodeH = math.max(5.0, cardHalfH * 2 * mmScale);

    // 1. Đường đi tới: cong mềm đáy cha → đỉnh con (bỏ đường quay lại).
    final linePaint = Paint()
      ..color = MonitorColors.tertiaryText.withValues(alpha: 0.6)
      ..strokeWidth = 0.9
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final t in transitions) {
      if (t.isBack || t.from == t.to) continue;
      final from = nodePositions[t.from];
      final to = nodePositions[t.to];
      if (from == null || to == null) continue;
      final a = toMiniMap(from);
      final b = toMiniMap(to);
      final down = b.dy >= a.dy;
      final start = Offset(a.dx, a.dy + (down ? nodeH / 2 : -nodeH / 2));
      final end = Offset(b.dx, b.dy + (down ? -nodeH / 2 : nodeH / 2));
      final midY = (start.dy + end.dy) / 2;
      canvas.drawPath(
        Path()
          ..moveTo(start.dx, start.dy)
          ..cubicTo(start.dx, midY, end.dx, midY, end.dx, end.dy),
        linePaint,
      );
    }

    // 2. Thẻ: ô trắng viền mảnh; màn có lỗi viền đỏ; màn hiện tại xanh.
    final fill = Paint()..color = MonitorColors.surface;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    Offset? currentCenter;
    for (final entry in nodePositions.entries) {
      final center = toMiniMap(entry.value);
      if (entry.key == activeRoute) {
        currentCenter = center;
        continue;
      }
      final rrect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: nodeW, height: nodeH),
        Radius.circular(math.min(3.0, nodeH / 3)),
      );
      canvas.drawRRect(rrect, fill);
      final hasIssue = issueRoutes.contains(entry.key);
      stroke
        ..color = hasIssue
            ? MonitorColors.statusError
            : MonitorColors.tertiaryText.withValues(alpha: 0.55)
        ..strokeWidth = hasIssue ? 1.3 : 0.8;
      canvas.drawRRect(rrect, stroke);
    }
    // Màn hiện tại vẽ sau cùng (nổi lên trên) kèm quầng như Apple Maps.
    if (currentCenter != null) {
      final rrect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: currentCenter, width: nodeW, height: nodeH),
        Radius.circular(math.min(3.0, nodeH / 3)),
      );
      canvas.drawRRect(
        rrect.inflate(2.5),
        Paint()..color = MonitorColors.accent.withValues(alpha: 0.22),
      );
      canvas.drawRRect(rrect, Paint()..color = MonitorColors.accent);
    }

    // 3. Khung vùng đang xem = đúng phần nhìn thấy trên bản đồ.
    final Matrix4 inv = Matrix4.copy(matrix)..invert();
    final tl = toMiniMap(MatrixUtils.transformPoint(inv, Offset.zero));
    final br = toMiniMap(
      MatrixUtils.transformPoint(
        inv,
        Offset(viewportSize.width, viewportSize.height),
      ),
    );
    var view = Rect.fromPoints(tl, br);
    // Mọi thẻ đã nằm trong vùng đang xem → không cần khung (không có gì để
    // kéo tới).
    final nodesBox = Rect.fromLTRB(
      offsetX,
      offsetY,
      offsetX + safeContentW * mmScale,
      offsetY + safeContentH * mmScale,
    ).deflate(1);
    final coversAll =
        view.contains(nodesBox.topLeft) && view.contains(nodesBox.bottomRight);
    // Thu nhỏ quá thì vẫn đủ lớn để nhìn thấy; giữ trong mép minimap.
    if (view.width < 12 || view.height < 9) {
      view = Rect.fromCenter(
        center: view.center,
        width: math.max(12, view.width),
        height: math.max(9, view.height),
      );
    }
    final bounds = (Offset.zero & size).deflate(3);
    view = view.intersect(bounds);
    if (!view.isEmpty && !coversAll) {
      final vr = RRect.fromRectAndRadius(view, const Radius.circular(6));
      canvas.drawRRect(
        vr,
        Paint()..color = MonitorColors.accent.withValues(alpha: 0.10),
      );
      canvas.drawRRect(
        vr,
        Paint()
          ..color = MonitorColors.accent.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MiniMapPainter oldDelegate) {
    return oldDelegate.matrix != matrix ||
        oldDelegate.viewportSize != viewportSize ||
        oldDelegate.canvasWidth != canvasWidth ||
        oldDelegate.canvasHeight != canvasHeight ||
        oldDelegate.isDark != isDark;
  }
}
