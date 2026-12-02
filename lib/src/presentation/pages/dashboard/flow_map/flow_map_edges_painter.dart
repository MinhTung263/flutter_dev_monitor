part of '../monitor_dashboard_page.dart';

// Vẽ đường nối giữa các màn (cong / vuông góc / cung / thanh dọc).

class _StateGraphPainter extends CustomPainter {
  final List<ScreenTransition> transitions;
  final Map<String, Offset> nodePositions;
  final double cardWidth;
  final double cardHeight;
  final bool isDark;
  final MapPathMode pathMode;
  final String? focusedRoute;
  final double pulseProgress;
  final Set<String> issueRoutes;
  final Map<String, String> routeTypes;

  /// Bố cục Luồng: nối kiểu cây thư mục — thanh dọc từ mép trái thẻ cha,
  /// rẽ ngang vào mép trái thẻ con; ẩn đường quay lại.
  final bool railMode;

  _StateGraphPainter({
    this.railMode = false,
    required this.transitions,
    required this.nodePositions,
    required this.cardWidth,
    required this.cardHeight,
    required this.isDark,
    this.pathMode = MapPathMode.curved,
    this.focusedRoute,
    this.pulseProgress = 0.0,
    required this.issueRoutes,
    required this.routeTypes,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    final arrowPaint = Paint()..style = PaintingStyle.fill;

    final Set<String> bidirectionalKeys = {};
    for (final t in transitions) {
      final reverseKey = '${t.to}->${t.from}';
      if (transitions.any((x) => x.key == reverseKey)) {
        bidirectionalKeys.add(t.key);
      }
    }

    final bool hasFocusActive = focusedRoute != null;

    for (final t in transitions) {
      final fromPos = nodePositions[t.from];
      final toPos = nodePositions[t.to];
      if (fromPos == null || toPos == null) continue;

      final bool isSelf = t.from == t.to;
      if (railMode && (t.isBack || isSelf)) continue;
      final bool isBidirectional = bidirectionalKeys.contains(t.key);
      final rail = railMode ? _railPath(fromPos, toPos) : null;
      final path =
          rail ??
          _buildPath(
            fromPos: fromPos,
            toPos: toPos,
            isBack: t.isBack,
            isSelf: isSelf,
            isBidirectional: isBidirectional,
            size: size,
          );

      final String targetType = routeTypes[t.to] ?? '';
      final bool isDialog =
          targetType == 'dialog' ||
          targetType == 'sheet' ||
          targetType == 'bottomSheet' ||
          targetType == 'popup' ||
          t.to.toLowerCase().contains('dialog') ||
          t.to.toLowerCase().contains('bottomsheet');
      final bool isFocused =
          focusedRoute != null &&
          (t.from == focusedRoute || t.to == focusedRoute);

      final double alphaMultiplier = hasFocusActive
          ? (isFocused ? 1.0 : 0.15)
          : 1.0;

      // Đường nối trung tính; chỉ màu khi mang ý nghĩa (lỗi = đỏ,
      // đang chọn = accent). Back / dialog phân biệt bằng nét đứt.
      // Kiểu connector của Freeform: xám trung tính, nét mảnh; đường QUAY
      // LẠI chỉ là gợi ý (rất mờ) để không rối mắt.
      Color lineColor;
      double lineAlpha;
      if (isFocused) {
        lineColor = MonitorColors.accent;
        lineAlpha = t.isBack ? 0.55 : 0.95;
      } else if (t.isBack) {
        lineColor = MonitorColors.tertiaryText;
        lineAlpha = 0.3;
      } else {
        lineColor = MonitorColors.tertiaryText;
        lineAlpha = isDialog ? 0.7 : 0.85;
      }
      lineAlpha *= alphaMultiplier;

      final strokeW = t.isBack
          ? 1.0
          : isFocused
          ? 2.0
          : (t.count > 1 ? math.min(2.2, 1.4 + t.count * 0.2) : 1.4);

      linePaint.color = lineColor.withValues(alpha: lineAlpha);
      linePaint.strokeWidth = strokeW;
      linePaint.strokeCap = StrokeCap.round;

      if (t.isBack) {
        _drawDashedPath(canvas, path, linePaint, const [2.0, 5.0]);
      } else if (isDialog) {
        _drawDashedPath(canvas, path, linePaint, const [6.0, 4.0]);
      } else {
        canvas.drawPath(path, linePaint);
      }

      final pathMetrics = path.computeMetrics().toList();
      for (final metric in pathMetrics) {
        if (metric.length < 10) continue;

        // 1. Sleek Arrowhead at end
        final tangentEnd = metric.getTangentForOffset(metric.length - 3);
        if (tangentEnd != null) {
          final angle = -tangentEnd.angle;
          final pEnd = tangentEnd.position;
          final double arrowSize = isFocused ? 8.0 : 7.0;
          final arrowPath = Path()
            ..moveTo(pEnd.dx, pEnd.dy)
            ..lineTo(
              pEnd.dx - arrowSize * math.cos(angle - 0.45),
              pEnd.dy - arrowSize * math.sin(angle - 0.45),
            )
            ..lineTo(
              pEnd.dx - (arrowSize * 0.6) * math.cos(angle),
              pEnd.dy - (arrowSize * 0.6) * math.sin(angle),
            )
            ..lineTo(
              pEnd.dx - arrowSize * math.cos(angle + 0.45),
              pEnd.dy - arrowSize * math.sin(angle + 0.45),
            )
            ..close();

          arrowPaint.color = lineColor.withValues(alpha: lineAlpha);
          canvas.drawPath(arrowPath, arrowPaint);
        }

        // 2. Animated Flow Wave / Particle
        // Chỉ chạy chấm trên đường đang chọn (đỡ nhiễu khi xem tổng thể).
        if (pulseProgress >= 0.0 && isFocused && !t.isBack) {
          final double phase = (t.key.hashCode.abs() % 100) / 100.0;
          final double particleOffset =
              metric.length * ((pulseProgress + phase) % 1.0);
          final particleTangent = metric.getTangentForOffset(particleOffset);
          if (particleTangent != null) {
            // Chấm nhỏ chạy dọc đường — không glow.
            final particlePaint = Paint()
              ..color = lineColor.withValues(
                alpha: math.min(1.0, lineAlpha + 0.25),
              )
              ..style = PaintingStyle.fill;
            canvas.drawCircle(
              particleTangent.position,
              isFocused ? 2.6 : 2.0,
              particlePaint,
            );
          }
        }

        // 3. Traffic Badge for count > 1
        if (t.count > 1 && !t.isBack && (!hasFocusActive || isFocused)) {
          final midTangent = metric.getTangentForOffset(metric.length * 0.5);
          if (midTangent != null) {
            final midPos = midTangent.position;
            final String countText = '×${t.count}';
            final textSpan = TextSpan(
              text: countText,
              style: MonitorTextStyle.body(
                10,
                color: isFocused
                    ? MonitorColors.accent
                    : MonitorColors.secondaryText,
                weight: FontWeight.w600,
              ),
            );
            final textPainter = TextPainter(
              text: textSpan,
              textDirection: TextDirection.ltr,
            )..layout();

            final badgeW = textPainter.width + 12.0;
            const badgeH = 17.0;
            final badgeRect = RRect.fromRectAndRadius(
              Rect.fromCenter(center: midPos, width: badgeW, height: badgeH),
              const Radius.circular(badgeH / 2),
            );

            final badgeBgPaint = Paint()
              ..color = MonitorColors.surface
              ..style = PaintingStyle.fill;
            final badgeBorderPaint = Paint()
              ..color = MonitorColors.divider
              ..strokeWidth = 0.5
              ..style = PaintingStyle.stroke;

            canvas.drawRRect(badgeRect, badgeBgPaint);
            canvas.drawRRect(badgeRect, badgeBorderPaint);

            textPainter.paint(
              canvas,
              Offset(
                midPos.dx - textPainter.width / 2,
                midPos.dy - textPainter.height / 2,
              ),
            );
          }
        }
      }
    }
  }

  /// Đường "thanh dọc" (cây thư mục): xuống từ gần mép trái thẻ cha, bo góc,
  /// rẽ ngang vào mép trái thẻ con. null nếu con không nằm dưới-phải cha.
  Path? _railPath(Offset from, Offset to) {
    final railX = from.dx - cardWidth / 2 + 18;
    final startY = from.dy + cardHeight / 2;
    final endX = to.dx - cardWidth / 2;
    final endY = to.dy;
    if (endY <= startY || endX <= railX + 8) return null;
    const r = 10.0;
    return Path()
      ..moveTo(railX, startY)
      ..lineTo(railX, endY - r)
      ..quadraticBezierTo(railX, endY, railX + r, endY)
      ..lineTo(endX, endY);
  }

  Path _buildPath({
    required Offset fromPos,
    required Offset toPos,
    required bool isBack,
    required bool isSelf,
    required bool isBidirectional,
    required Size size,
  }) {
    if (isSelf) {
      final double topCenterY = fromPos.dy - cardHeight / 2;
      final double startX = fromPos.dx + cardWidth * 0.22;
      final double endX = fromPos.dx - cardWidth * 0.22;
      final p = Path()..moveTo(startX, topCenterY);
      p.cubicTo(
        startX + 30.0,
        topCenterY - 45.0,
        endX - 30.0,
        topCenterY - 45.0,
        endX,
        topCenterY,
      );
      return p;
    }

    final double dx = toPos.dx - fromPos.dx;
    final double dy = toPos.dy - fromPos.dy;
    final double dist = math.sqrt(dx * dx + dy * dy);

    if (pathMode == MapPathMode.orthogonal) {
      final bool isDown = dy >= 0;
      final double trackShiftX = isBack
          ? 26.0
          : (isBidirectional ? -26.0 : 0.0);
      final double trackShiftMidY = isBack
          ? (isDown ? -18.0 : 18.0)
          : (isBidirectional ? (isDown ? 18.0 : -18.0) : 0.0);

      final Offset startPoint = isDown
          ? Offset(fromPos.dx + trackShiftX, fromPos.dy + cardHeight / 2)
          : Offset(fromPos.dx + trackShiftX, fromPos.dy - cardHeight / 2);
      final Offset endPoint = isDown
          ? Offset(toPos.dx + trackShiftX, toPos.dy - cardHeight / 2)
          : Offset(toPos.dx + trackShiftX, toPos.dy + cardHeight / 2);

      final double midY = (startPoint.dy + endPoint.dy) / 2 + trackShiftMidY;
      const double radius = 16.0;

      final p = Path()..moveTo(startPoint.dx, startPoint.dy);
      if ((startPoint.dx - endPoint.dx).abs() < 10.0) {
        p.lineTo(endPoint.dx, endPoint.dy);
      } else {
        final double dirY = (endPoint.dy - startPoint.dy).sign;
        final double dirX = (endPoint.dx - startPoint.dx).sign;
        final double r = math.min(
          radius,
          math.min(
            (startPoint.dx - endPoint.dx).abs() / 2,
            (startPoint.dy - endPoint.dy).abs() / 2,
          ),
        );

        p.lineTo(startPoint.dx, midY - dirY * r);
        p.quadraticBezierTo(
          startPoint.dx,
          midY,
          startPoint.dx + dirX * r,
          midY,
        );
        p.lineTo(endPoint.dx - dirX * r, midY);
        p.quadraticBezierTo(endPoint.dx, midY, endPoint.dx, midY + dirY * r);
        p.lineTo(endPoint.dx, endPoint.dy);
      }
      return p;
    }

    if (pathMode == MapPathMode.curved) {
      Offset startPoint;
      Offset endPoint;
      Offset c1;
      Offset c2;

      final double lateralAnchorShift = isBack
          ? 32.0
          : (isBidirectional ? -24.0 : 0.0);

      if (isBack) {
        final bool bendLeft = fromPos.dx >= toPos.dx;
        final double lateralOffset = bendLeft ? -75.0 : 75.0;
        startPoint = Offset(
          fromPos.dx +
              (bendLeft ? -cardWidth / 3 : cardWidth / 3) +
              lateralAnchorShift,
          fromPos.dy - cardHeight / 2,
        );
        endPoint = Offset(
          toPos.dx +
              (bendLeft ? -cardWidth / 3 : cardWidth / 3) +
              lateralAnchorShift,
          toPos.dy + cardHeight / 2,
        );
        c1 = Offset(startPoint.dx + lateralOffset, startPoint.dy - 48.0);
        c2 = Offset(endPoint.dx + lateralOffset, endPoint.dy + 48.0);
      } else if (dy.abs() >= dx.abs() || dy.abs() > cardHeight) {
        // Khác tầng → luôn nối đáy cha ↔ đỉnh con (kể cả nhánh xa ngang),
        // tránh đường cắt ngang từ cạnh bên.
        final bool isDown = dy > 0;
        startPoint = Offset(
          fromPos.dx + lateralAnchorShift,
          fromPos.dy + (isDown ? cardHeight / 2 : -cardHeight / 2),
        );
        endPoint = Offset(
          toPos.dx + lateralAnchorShift,
          toPos.dy + (isDown ? -cardHeight / 2 : cardHeight / 2),
        );
        final double handleY = (endPoint.dy - startPoint.dy) * 0.5;
        c1 = Offset(startPoint.dx, startPoint.dy + handleY);
        c2 = Offset(endPoint.dx, endPoint.dy - handleY);
      } else {
        final bool isRight = dx > 0;
        startPoint = Offset(
          fromPos.dx + (isRight ? cardWidth / 2 : -cardWidth / 2),
          fromPos.dy + lateralAnchorShift * 0.5,
        );
        endPoint = Offset(
          toPos.dx + (isRight ? -cardWidth / 2 : cardWidth / 2),
          toPos.dy + lateralAnchorShift * 0.5,
        );
        final double handleX = (endPoint.dx - startPoint.dx) * 0.5;
        c1 = Offset(startPoint.dx + handleX, startPoint.dy);
        c2 = Offset(endPoint.dx - handleX, endPoint.dy);
      }

      final p = Path()..moveTo(startPoint.dx, startPoint.dy);
      p.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, endPoint.dx, endPoint.dy);
      return p;
    }

    // Default: MapPathMode.arc (Outward Quadratic Arc)
    if (dist < 1.0) return Path()..moveTo(fromPos.dx, fromPos.dy);
    final double ux = dx / dist;
    final double uy = dy / dist;

    final double edgeOffsetFrom = _getEdgeOffset(ux, uy);
    final double edgeOffsetTo = _getEdgeOffset(-ux, -uy);

    final startPoint =
        fromPos + Offset(ux * edgeOffsetFrom, uy * edgeOffsetFrom);
    final endPoint = toPos - Offset(ux * edgeOffsetTo, uy * edgeOffsetTo);

    final double curveOffset = isBack
        ? (-38.0 - dist * 0.045)
        : (isBidirectional ? (30.0 + dist * 0.035) : (20.0 + dist * 0.025));

    final double px = -uy;
    final double py = ux;

    final controlPoint = Offset(
      (startPoint.dx + endPoint.dx) / 2 + px * curveOffset,
      (startPoint.dy + endPoint.dy) / 2 + py * curveOffset,
    );

    return Path()
      ..moveTo(startPoint.dx, startPoint.dy)
      ..quadraticBezierTo(
        controlPoint.dx,
        controlPoint.dy,
        endPoint.dx,
        endPoint.dy,
      );
  }

  void _drawDashedPath(
    Canvas canvas,
    Path path,
    Paint paint,
    List<double> dashArray,
  ) {
    final pathMetrics = path.computeMetrics();
    for (final metric in pathMetrics) {
      double distance = 0.0;
      int dashIndex = 0;
      bool draw = true;
      while (distance < metric.length) {
        final double len = dashArray[dashIndex % dashArray.length];
        final double nextDistance = math.min(distance + len, metric.length);
        if (draw) {
          final extract = metric.extractPath(distance, nextDistance);
          canvas.drawPath(extract, paint);
        }
        distance = nextDistance;
        dashIndex++;
        draw = !draw;
      }
    }
  }

  double _getEdgeOffset(double ux, double uy) {
    final double halfW = cardWidth / 2;
    final double halfH = cardHeight / 2;
    if (ux.abs() < 0.001) return halfH;
    final double slope = uy / ux;
    final double xDist = halfW;
    final double yDist = (halfW * slope).abs();
    if (yDist <= halfH) {
      return math.sqrt(xDist * xDist + yDist * yDist);
    } else {
      final double yDist2 = halfH;
      final double xDist2 = (halfH / slope).abs();
      return math.sqrt(xDist2 * xDist2 + yDist2 * yDist2);
    }
  }

  @override
  bool shouldRepaint(covariant _StateGraphPainter oldDelegate) {
    return true;
  }
}
