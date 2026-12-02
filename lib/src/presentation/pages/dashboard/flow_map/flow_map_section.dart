part of '../monitor_dashboard_page.dart';

class _FlowMapList extends StatefulWidget {
  final bool isFullScreen;
  const _FlowMapList({this.isFullScreen = false});

  @override
  State<_FlowMapList> createState() => _FlowMapListState();
}

/// Giữ tên công khai cũ; thuật toán ở [ScreenMapLayout] (domain).
typedef MapLayoutMode = ScreenMapLayoutMode;

enum MapPathMode { curved, orthogonal, arc }

class _FlowMapListState extends State<_FlowMapList>
    with TickerProviderStateMixin {
  final TransformationController _transformationController =
      TransformationController();
  late AnimationController _animationController;
  late AnimationController _pulseAnimationController;
  Animation<Matrix4>? _mapAnimation;

  // Cong mềm hợp với bố cục lệch tự nhiên; nút trên thanh công cụ đổi được
  // sang vuông góc (sơ đồ tổ chức) / cung.
  MapPathMode _pathMode = MapPathMode.curved;
  String? _focusedRoute;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _animationController.addListener(() {
      if (_mapAnimation != null) {
        _transformationController.value = _mapAnimation!.value;
      }
    });
    _pulseAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  void _animateToMatrix(Matrix4 targetMatrix) {
    _mapAnimation =
        Matrix4Tween(
          begin: _transformationController.value,
          end: targetMatrix,
        ).animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeOutCubic,
          ),
        );
    _animationController.forward(from: 0.0);
  }

  final Map<String, Offset> _treePositions = {};
  final Map<String, Offset> _gridPositions = {};
  final Map<String, Offset> _streamPositions = {};
  final Map<String, Offset> _circularPositions = {};

  MapLayoutMode _layoutMode = MapLayoutMode.tree;

  Map<String, Offset> get _activePositions {
    switch (_layoutMode) {
      case MapLayoutMode.tree:
        return _treePositions;
      case MapLayoutMode.grid:
        return _gridPositions;
      case MapLayoutMode.stream:
        return _streamPositions;
      case MapLayoutMode.circular:
        return _circularPositions;
    }
  }

  TapDownDetails? _doubleTapDetails;
  bool _isInitialMatrixSet = false;
  double _lastViewportWidth = 0.0;
  double _lastViewportHeight = 0.0;
  double _lastCanvasWidth = 0.0;
  final Set<String> _draggedRoutes = {};

  /// Lấy dữ liệu từ controller (+ màn hiện tại khi chưa có nhật ký điều
  /// hướng) rồi giao cho [ScreenFlowBuilder] (domain) dựng luồng.
  List<ScreenVisit> _buildScreenVisits() {
    final routeLogs = List<RouteLogItem>.from(
      MonitorController.instance.routeLogs,
    );
    if (routeLogs.isEmpty) {
      final topRoute = MonitorNavigatorObserver.pageStack.isNotEmpty
          ? MonitorNavigatorObserver.pageStack.last
          : MonitorConstants.unknownRoute;
      if (topRoute != MonitorConstants.unknownRoute) {
        routeLogs.add(
          RouteLogItem(
            id: 0,
            event: RouteLogItem.eventReplace,
            route: topRoute,
            timestamp: DateTime.now().subtract(const Duration(minutes: 1)),
          ),
        );
      }
    }
    return ScreenFlowBuilder.buildVisits(
      routeLogs: routeLogs,
      apiLogs: MonitorController.instance.globalApiLogs,
      errorLogs: MonitorController.instance.errorLogs,
    );
  }

  void _handleMiniMapGesture(
    Offset localPos,
    Size viewportSize,
    double canvasWidth,
    double canvasHeight,
  ) {
    if (_activePositions.isEmpty) return;

    double minX = double.infinity;
    double maxX = double.negativeInfinity;
    double minY = double.infinity;
    double maxY = double.negativeInfinity;

    for (final pos in _activePositions.values) {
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
    final double scaleX = (_MiniMap.width - padding * 2) / safeContentW;
    final double scaleY = (_MiniMap.height - padding * 2) / safeContentH;
    final double mmScale = math.min(scaleX, scaleY);

    final double offsetX =
        padding + (_MiniMap.width - padding * 2 - safeContentW * mmScale) / 2;
    final double offsetY =
        padding + (_MiniMap.height - padding * 2 - safeContentH * mmScale) / 2;

    final double worldX = (localPos.dx - offsetX) / mmScale + minX;
    final double worldY = (localPos.dy - offsetY) / mmScale + minY;

    final currentMatrix = _transformationController.value;
    final double currentScale = currentMatrix.getMaxScaleOnAxis();

    final tx = viewportSize.width / 2 - worldX * currentScale;
    final double ty = viewportSize.height / 2 - worldY * currentScale;

    setState(() {
      final Matrix4 newMatrix = Matrix4.identity();
      newMatrix.multiply(Matrix4.translationValues(tx, ty, 0.0));
      newMatrix.multiply(
        Matrix4.diagonal3Values(currentScale, currentScale, currentScale),
      );
      _transformationController.value = newMatrix;
    });
  }

  void _showScreenApisBottomSheet(
    String route,
    List<ApiLogItem> allApis,
    List<ErrorLogItem> errors,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      routeSettings: const RouteSettings(
        name: MonitorConstants.screenApiDetailSheet,
      ),
      builder: (_) => MonitorThemeScope(
        child: _ScreenLogsSheet(route: route, apis: allApis, errors: errors),
      ),
    );
  }

  /// Phóng / thu quanh TÂM VÙNG ĐANG XEM (giữ nguyên chỗ đang nhìn, không
  /// kéo về giữa cây).
  void _zoom(double factor) {
    if (_activePositions.isEmpty) return;
    final current = _transformationController.value;
    final double currentScale = current.getMaxScaleOnAxis();
    if (currentScale.isNaN || currentScale.isInfinite || currentScale <= 0.05) {
      return;
    }
    final double targetScale = (currentScale * factor).clamp(0.15, 2.0);
    _animateToMatrix(
      _scaledAround(
        current,
        Offset(_lastViewportWidth / 2, _lastViewportHeight / 2),
        targetScale / currentScale,
      ),
    );
  }

  /// Ma trận [m] sau khi phóng [f] lần quanh điểm [p] trên MÀN HÌNH:
  /// T(p) · S(f) · T(−p) · m.
  static Matrix4 _scaledAround(Matrix4 m, Offset p, double f) {
    return Matrix4.translationValues(p.dx, p.dy, 0)
      ..multiply(Matrix4.diagonal3Values(f, f, f))
      ..multiply(Matrix4.translationValues(-p.dx, -p.dy, 0))
      ..multiply(m);
  }

  void _zoomIn() {
    _zoom(1.2);
  }

  void _zoomOut() {
    _zoom(1 / 1.2);
  }

  void _handleDoubleTap() {
    if (_doubleTapDetails == null) return;
    final localPos = _doubleTapDetails!.localPosition;
    final matrix = _transformationController.value.clone();
    final currentScale = matrix.getMaxScaleOnAxis();
    if (currentScale.isNaN || currentScale.isInfinite || currentScale <= 0.05) {
      return;
    }

    if (currentScale >= 2.0) {
      _resetZoom();
      return;
    }

    // Phóng quanh đúng điểm chạm trên màn hình (localPosition của
    // GestureDetector bọc InteractiveViewer là toạ độ màn hình).
    final double target = (currentScale * 1.4).clamp(0.15, 2.0);
    _animateToMatrix(_scaledAround(matrix, localPos, target / currentScale));
  }

  void _resetZoom() {
    setState(() {
      _activePositions.clear();
      _draggedRoutes.clear();
    });
    // Wait for the layout to rebuild with default positions, then recenter
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _recenterCamera();
      }
    });
  }

  Future<void> _confirmAndResetZoom(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      routeSettings: const RouteSettings(
        name: MonitorConstants.resetConfirmDialog,
      ),
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => MonitorConfirmDialog(
        title: LocaleKeys.resetConfirmTitle.tr,
        message: LocaleKeys.resetLayoutConfirmMessage.tr,
        confirmLabel: LocaleKeys.confirm.tr,
        cancelLabel: LocaleKeys.cancel.tr,
        icon: Icons.restart_alt_rounded,
        isDestructive: false,
        badgeLabel: LocaleKeys.badgeResetView.tr,
      ),
    );
    if (confirmed == true && mounted) {
      _resetZoom();
    }
  }

  void _recenterCamera({bool animate = true}) {
    if (_lastViewportWidth <= 0 || _lastViewportHeight <= 0) return;

    if (_activePositions.isEmpty) {
      final initialTx = (_lastViewportWidth - _lastCanvasWidth) / 2;
      final targetMatrix = Matrix4.translationValues(initialTx, 0.0, 0.0);
      if (animate) {
        _animateToMatrix(targetMatrix);
      } else {
        _transformationController.value = targetMatrix;
      }
      return;
    }

    double minX = double.infinity;
    double maxX = -double.infinity;
    double minY = double.infinity;
    double maxY = -double.infinity;

    for (final pos in _activePositions.values) {
      if (pos.dx < minX) minX = pos.dx;
      if (pos.dx > maxX) maxX = pos.dx;
      if (pos.dy < minY) minY = pos.dy;
      if (pos.dy > maxY) maxY = pos.dy;
    }

    const double cardWidth = 175.0;
    const double cardHeight = 80.0;

    // Vừa khít cả cây trong vùng KHÔNG bị che: trên là thanh công cụ nổi,
    // dưới là nút zoom + minimap.
    const double margin = 24.0;
    const double topInset = 72.0;
    const double bottomInset = 96.0;
    final double viewW = _lastViewportWidth;
    final double viewH = math.max(
      120.0,
      _lastViewportHeight - topInset - bottomInset,
    );
    final double graphWidth = (maxX - minX) + cardWidth + margin * 2;
    final double graphHeight = (maxY - minY) + cardHeight + margin * 2;

    final double graphCenterX = (minX + maxX) / 2;
    final double graphCenterY = (minY + maxY) / 2;

    double fitScale = math.min(viewW / graphWidth, viewH / graphHeight);
    if (fitScale.isNaN || fitScale.isInfinite || fitScale <= 0.0) {
      fitScale = 1.0;
    } else {
      // Cây nhỏ được phóng to cho vừa (tối đa 1.5×), cây lớn thu nhỏ hết cỡ.
      fitScale = fitScale.clamp(0.15, 1.5);
    }

    final double tx = (viewW / 2) - (graphCenterX * fitScale);
    final double ty = topInset + (viewH / 2) - (graphCenterY * fitScale);

    final targetMatrix = Matrix4.identity()
      ..setEntry(0, 0, fitScale)
      ..setEntry(1, 1, fitScale)
      ..setEntry(2, 2, fitScale)
      ..setEntry(0, 3, tx)
      ..setEntry(1, 3, ty);

    if (animate) {
      _animateToMatrix(targetMatrix);
    } else {
      _transformationController.value = targetMatrix;
    }
  }

  void _focusOnNode(String route) {
    final pos = _activePositions[route];
    if (pos == null) return;

    setState(() => _focusedRoute = route);
    const double fitScale = 0.95;
    // Căn giữa vùng không bị thanh công cụ (trên) / zoom + minimap (dưới) che.
    final double tx = (_lastViewportWidth / 2) - (pos.dx * fitScale);
    final double ty =
        72 + (_lastViewportHeight - 72 - 96) / 2 - (pos.dy * fitScale);

    final targetMatrix = Matrix4.identity()
      ..setEntry(0, 0, fitScale)
      ..setEntry(1, 1, fitScale)
      ..setEntry(2, 2, fitScale)
      ..setEntry(0, 3, tx)
      ..setEntry(1, 3, ty);

    _animateToMatrix(targetMatrix);
  }

  void _showSearchNodeSheet(List<String> routes) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      routeSettings: const RouteSettings(name: MonitorConstants.mapSearchSheet),
      builder: (context) {
        return MonitorThemeScope(
          child: _MapSearchSheet(
            routes: routes,
            onSelected: (route) {
              _focusOnNode(route);
            },
          ),
        );
      },
    );
  }

  Future<void> _exportInteractiveMapHtml(
    List<String> uniqueRoutes,
    List<ScreenTransition> transitions,
    double canvasWidth,
    double canvasHeight,
  ) async {
    try {
      // Calculate sharing origin bounds before async gap
      final box = context.findRenderObject() as RenderBox?;
      final Rect? sharePositionOrigin = box != null
          ? (box.localToGlobal(Offset.zero) & box.size)
          : null;

      final visits = _buildScreenVisits();

      // Calculate API and error mappings
      final Map<String, List<ApiLogItem>> routeApis = {};
      final Map<String, List<ErrorLogItem>> routeErrors = {};
      final Map<String, int> routeVisits = {};
      final Map<String, Set<String>> seenApiOrders = {};
      final Map<String, Set<String>> seenErrorKeys = {};
      final Map<String, String> routeTypes = {};

      for (final r in uniqueRoutes) {
        routeApis[r] = [];
        routeErrors[r] = [];
        routeVisits[r] = 0;
        seenApiOrders[r] = {};
        seenErrorKeys[r] = {};
        routeTypes[r] = 'page';
      }

      for (final visit in visits) {
        if (!routeApis.containsKey(visit.route)) continue;
        routeTypes[visit.route] = visit.routeItem.routeType;
        for (final api in visit.apiLogs) {
          final key =
              '${api.timestamp.microsecondsSinceEpoch}_${api.method}_${api.url}';
          if (seenApiOrders[visit.route]!.add(key)) {
            routeApis[visit.route]!.add(api);
          }
        }
        for (final err in visit.errorLogs) {
          final key =
              '${err.timestamp.microsecondsSinceEpoch}_${err.message.hashCode}';
          if (seenErrorKeys[visit.route]!.add(key)) {
            routeErrors[visit.route]!.add(err);
          }
        }
        routeVisits[visit.route] = routeVisits[visit.route]! + 1;
      }

      final activeRoute = visits.isNotEmpty ? visits.last.route : '';

      final List<Map<String, dynamic>> nodes = [];
      for (final route in uniqueRoutes) {
        final apis = routeApis[route] ?? [];
        final errors = routeErrors[route] ?? [];
        final pos = _activePositions[route] ?? Offset.zero;
        nodes.add({
          'route': route,
          'title': MonitorController.formatRouteName(route),
          'x': pos.dx,
          'y': pos.dy,
          'isCurrent': route == activeRoute,
          'visitCount': routeVisits[route] ?? 0,
          'routeType': routeTypes[route] ?? 'page',
          'apis': apis
              .map(
                (api) => {
                  'method': api.method,
                  'url': api.url,
                  'statusCode': api.statusCode == ApiLogItem.statusUnknown
                      ? '—'
                      : api.statusCode,
                  'duration': api.duration,
                  'phase': apiTriggerLabel(api),
                  'timestamp': api.timestamp.toIso8601String(),
                  'requestHeaders': api.requestHeaders,
                  'requestBody': api.requestBody,
                  'responseHeaders': api.responseHeaders,
                  'responseBody': api.responseBody,
                  'responseBytes': api.responseBytes,
                },
              )
              .toList(),
          'errors': errors
              .map(
                (err) => {
                  'message': err.message,
                  'stackTrace': err.stackTrace,
                  'type': err.type,
                  'timestamp': err.timestamp.toIso8601String(),
                },
              )
              .toList(),
        });
      }

      final List<Map<String, dynamic>> transitionsData = transitions
          .map((t) => {'from': t.from, 'to': t.to, 'isBack': t.isBack})
          .toList();

      final Map<String, dynamic> exportData = {
        'layoutMode': _layoutMode.name,
        'canvasWidth': canvasWidth,
        'canvasHeight': canvasHeight,
        'nodes': nodes,
        'transitions': transitionsData,
      };

      final String jsonData = jsonEncode(exportData).replaceAll('</', '<\\/');
      final String htmlContent = _buildHtmlTemplate(jsonData);

      final tempDir = Directory.systemTemp;
      final tempFile = File('${tempDir.path}/interactive_flow_map.html');
      await tempFile.writeAsString(htmlContent);

      debugPrint(
        '[DevMonitor] HTML file written: ${tempFile.path}, size=${await tempFile.length()} bytes',
      );
      debugPrint('[DevMonitor] HTML content length: ${htmlContent.length}');

      if (!mounted) return;

      final shareText = LocaleKeys.mapSubject.tr.isNotEmpty
          ? LocaleKeys.mapSubject.tr
          : LocaleKeys.mapSubject.tr;

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(tempFile.path, mimeType: 'text/html')],
          subject: shareText,
          sharePositionOrigin: sharePositionOrigin,
        ),
      );
    } catch (e) {
      debugPrint('[DevMonitor] Error exporting HTML map: $e');
    }
  }

  /// Delegates to [buildFlowMapHtml] defined in flow_map_html_builder.dart.
  String _buildHtmlTemplate(String jsonData) =>
      buildFlowMapHtml(jsonData: jsonData);

  @override
  void dispose() {
    _pulseAnimationController.dispose();
    _animationController.dispose();
    _transformationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visits = _buildScreenVisits();

    if (visits.isEmpty) {
      return const _EmptyState();
    }

    final uniqueRoutes = ScreenFlowBuilder.uniqueRoutes(visits);
    final transitions = ScreenFlowBuilder.transitions(visits);

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportSize = Size(constraints.maxWidth, constraints.maxHeight);

        const double cardWidth = 175.0;
        const double cardHeight = 80.0;

        const double baseCenterX = 1200.0;
        const double baseStartY = 600.0;

        final tree = ScreenFlowBuilder.tree(uniqueRoutes, transitions);
        // Thuật toán bố cục ở domain (thuần Dart); ở đây chỉ đổi sang Offset
        // và giữ nguyên các thẻ người dùng đã kéo.
        final points =
            const ScreenMapLayout(
              cardWidth: cardWidth,
              cardHeight: cardHeight,
              centerX: baseCenterX,
              startY: baseStartY,
            ).layout(
              _layoutMode,
              tree: tree,
              routes: uniqueRoutes,
              transitions: transitions,
              viewportAspect: viewportSize.height > 0
                  ? viewportSize.width / viewportSize.height
                  : 1.0,
            );
        for (final e in points.entries) {
          if (_draggedRoutes.contains(e.key)) continue;
          _activePositions[e.key] = Offset(e.value.x, e.value.y);
        }

        // Bounding box of content
        double minX = double.infinity;
        double maxX = -double.infinity;
        double minY = double.infinity;
        double maxY = -double.infinity;

        for (final pos in _activePositions.values) {
          if (pos.dx < minX) minX = pos.dx;
          if (pos.dx > maxX) maxX = pos.dx;
          if (pos.dy < minY) minY = pos.dy;
          if (pos.dy > maxY) maxY = pos.dy;
        }

        final double graphContentW = (maxX.isFinite && minX.isFinite)
            ? (maxX - minX + cardWidth)
            : 400.0;
        final double graphContentH = (maxY.isFinite && minY.isFinite)
            ? (maxY - minY + cardHeight)
            : 400.0;

        final double canvasWidth = math.max(
          viewportSize.width,
          graphContentW + 2000.0,
        );
        final double canvasHeight = math.max(
          viewportSize.height,
          graphContentH + 2000.0,
        );

        _lastViewportWidth = viewportSize.width;
        _lastViewportHeight = viewportSize.height;
        _lastCanvasWidth = canvasWidth;

        if (!_isInitialMatrixSet && viewportSize.width > 50) {
          _isInitialMatrixSet = true;
          _recenterCamera(animate: false);
        }

        final Map<String, List<ApiLogItem>> routeApis = {};
        final Map<String, List<ErrorLogItem>> routeErrors = {};
        final Map<String, int> routeVisits = {};
        final Map<String, Set<String>> seenApiOrders = {};
        final Map<String, Set<String>> seenErrorKeys = {};
        final Map<String, String> routeTypes = {};

        for (final r in uniqueRoutes) {
          routeApis[r] = [];
          routeErrors[r] = [];
          routeVisits[r] = 0;
          seenApiOrders[r] = {};
          seenErrorKeys[r] = {};
          routeTypes[r] = 'page';
        }

        for (final visit in visits) {
          if (!routeApis.containsKey(visit.route)) continue;
          routeTypes[visit.route] = visit.routeItem.routeType;
          for (final api in visit.apiLogs) {
            final key =
                '${api.timestamp.microsecondsSinceEpoch}_${api.method}_${api.url}';
            final seen = seenApiOrders[visit.route]!;
            if (seen.add(key)) {
              routeApis[visit.route]!.add(api);
            }
          }
          for (final err in visit.errorLogs) {
            final key =
                '${err.timestamp.microsecondsSinceEpoch}_${err.message.hashCode}';
            final seen = seenErrorKeys[visit.route]!;
            if (seen.add(key)) {
              routeErrors[visit.route]!.add(err);
            }
          }
          routeVisits[visit.route] = routeVisits[visit.route]! + 1;
        }

        final activeRoute = visits.isNotEmpty ? visits.last.route : '';

        final issueRoutes = <String>{};
        for (final route in uniqueRoutes) {
          final apis = routeApis[route] ?? [];
          final errors = routeErrors[route] ?? [];
          final hasSlow = apis.any((api) => api.isSlow);
          final hasError = errors.isNotEmpty;
          if (hasSlow || hasError) {
            issueRoutes.add(route);
          }
        }

        return Scaffold(
          backgroundColor: MonitorColors.pageBackground,
          body: Stack(
            children: [
              GestureDetector(
                onDoubleTapDown: (details) => _doubleTapDetails = details,
                onDoubleTap: _handleDoubleTap,
                child: InteractiveViewer(
                  transformationController: _transformationController,
                  constrained: false,
                  minScale: 0.15,
                  maxScale: 2.5,
                  boundaryMargin: const EdgeInsets.all(500.0),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (_focusedRoute != null) {
                        setState(() => _focusedRoute = null);
                      }
                    },
                    child: Container(
                      width: canvasWidth,
                      height: canvasHeight,
                      color: MonitorColors.pageBackground,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _CanvasGridPainter(
                                canvasWidth: canvasWidth,
                                canvasHeight: canvasHeight,
                                isDark: MonitorColors.isDark,
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: AnimatedBuilder(
                              animation: _pulseAnimationController,
                              builder: (context, _) {
                                return CustomPaint(
                                  painter: _StateGraphPainter(
                                    transitions: transitions,
                                    nodePositions: _activePositions,
                                    cardWidth: cardWidth,
                                    cardHeight: cardHeight,
                                    isDark: MonitorColors.isDark,
                                    pathMode: _pathMode,
                                    focusedRoute: _focusedRoute,
                                    pulseProgress:
                                        _pulseAnimationController.value,
                                    issueRoutes: issueRoutes,
                                    routeTypes: routeTypes,
                                    railMode:
                                        _layoutMode == MapLayoutMode.stream,
                                  ),
                                );
                              },
                            ),
                          ),
                          for (final route in uniqueRoutes) ...[
                            if (_activePositions.containsKey(route))
                              Positioned(
                                left:
                                    _activePositions[route]!.dx - cardWidth / 2,
                                top:
                                    _activePositions[route]!.dy -
                                    cardHeight / 2,
                                child: GestureDetector(
                                  onPanUpdate: (details) {
                                    setState(() {
                                      final double currentScale =
                                          _transformationController.value
                                              .getMaxScaleOnAxis();
                                      if (currentScale > 0.05 &&
                                          currentScale.isFinite) {
                                        final currentPos =
                                            _activePositions[route] ??
                                            const Offset(
                                              baseCenterX,
                                              baseStartY,
                                            );
                                        final newDx =
                                            (currentPos.dx +
                                                    details.delta.dx /
                                                        currentScale)
                                                .clamp(
                                                  cardWidth / 2 + 16.0,
                                                  canvasWidth -
                                                      cardWidth / 2 -
                                                      16.0,
                                                );
                                        final newDy =
                                            (currentPos.dy +
                                                    details.delta.dy /
                                                        currentScale)
                                                .clamp(
                                                  cardHeight / 2 + 16.0,
                                                  canvasHeight -
                                                      cardHeight / 2 -
                                                      16.0,
                                                );
                                        _activePositions[route] = Offset(
                                          newDx,
                                          newDy,
                                        );
                                        _draggedRoutes.add(route);
                                      }
                                    });
                                  },
                                  child: _FlowMapStateCard(
                                    route: route,
                                    routeType: routeTypes[route] ?? 'page',
                                    visitCount: routeVisits[route] ?? 0,
                                    apiLogs: routeApis[route] ?? [],
                                    flutterErrors: routeErrors[route] ?? [],
                                    isCurrent: route == activeRoute,
                                    isFocused: route == _focusedRoute,
                                    width: cardWidth,
                                    height: cardHeight,
                                    onTap: () {
                                      setState(() {
                                        if (_focusedRoute == route) {
                                          final apis = routeApis[route] ?? [];
                                          final errors =
                                              routeErrors[route] ?? [];
                                          _showScreenApisBottomSheet(
                                            route,
                                            apis,
                                            errors,
                                          );
                                        } else {
                                          _focusedRoute = route;
                                        }
                                      });
                                    },
                                    onOpenApis: () {
                                      setState(() => _focusedRoute = route);
                                      final apis = routeApis[route] ?? [];
                                      final errors = routeErrors[route] ?? [];
                                      _showScreenApisBottomSheet(
                                        route,
                                        apis,
                                        errors,
                                      );
                                    },
                                  ),
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 16,
                right: 16,
                child: _MiniMap(
                  transformationController: _transformationController,
                  nodePositions: _activePositions,
                  transitions: transitions,
                  activeRoute: activeRoute,
                  canvasWidth: canvasWidth,
                  canvasHeight: canvasHeight,
                  viewportSize: viewportSize,
                  issueRoutes: issueRoutes,
                  onGesture: (localPos) => _handleMiniMapGesture(
                    localPos,
                    viewportSize,
                    canvasWidth,
                    canvasHeight,
                  ),
                ),
              ),
              Positioned(
                bottom: 16,
                left: 16,
                child: _ZoomControls(
                  transformationController: _transformationController,
                  onZoomIn: _zoomIn,
                  onZoomOut: _zoomOut,
                ),
              ),
              Positioned(
                top: widget.isFullScreen
                    ? MediaQuery.of(context).padding.top + 16
                    : 16,
                right: 16,
                child: GlassSurface(
                  borderRadius: BorderRadius.circular(Glass.controlHeight),
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.isFullScreen) ...[
                        IconButton(
                          icon: Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: MonitorColors.accent,
                            size: 16,
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                          tooltip: LocaleKeys.mapBack.tr,
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: Glass.controlHeight,
                          ),
                          style: const ButtonStyle(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          padding: EdgeInsets.zero,
                        ),
                      ],
                      // 1. Layout mode
                      IconButton(
                        icon: Icon(
                          _layoutMode == MapLayoutMode.tree
                              ? Icons.account_tree_rounded
                              : _layoutMode == MapLayoutMode.grid
                              ? Icons.grid_view_rounded
                              : _layoutMode == MapLayoutMode.stream
                              ? Icons.view_stream_rounded
                              : Icons.circle_outlined,
                          color: MonitorColors.accent,
                          size: 18,
                        ),
                        onPressed: () {
                          setState(() {
                            _isInitialMatrixSet = false;
                            _activePositions.clear();
                            _draggedRoutes.clear();
                            if (_layoutMode == MapLayoutMode.tree) {
                              _layoutMode = MapLayoutMode.grid;
                            } else if (_layoutMode == MapLayoutMode.grid) {
                              _layoutMode = MapLayoutMode.stream;
                            } else if (_layoutMode == MapLayoutMode.stream) {
                              _layoutMode = MapLayoutMode.circular;
                            } else {
                              _layoutMode = MapLayoutMode.tree;
                            }
                          });
                        },
                        tooltip: _layoutMode == MapLayoutMode.tree
                            ? LocaleKeys.mapSwitchGrid.tr
                            : _layoutMode == MapLayoutMode.grid
                            ? LocaleKeys.mapSwitchStream.tr
                            : _layoutMode == MapLayoutMode.stream
                            ? LocaleKeys.mapSwitchCircular.tr
                            : LocaleKeys.mapSwitchTree.tr,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: Glass.controlHeight,
                        ),
                        style: const ButtonStyle(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                      // 2. Path Style mode (Curved / Metro / Arc)
                      IconButton(
                        icon: Icon(
                          _pathMode == MapPathMode.curved
                              ? Icons.alt_route_rounded
                              : _pathMode == MapPathMode.orthogonal
                              ? Icons.polyline_rounded
                              : Icons.gesture_rounded,
                          color: MonitorColors.accent,
                          size: 18,
                        ),
                        onPressed: () {
                          setState(() {
                            if (_pathMode == MapPathMode.curved) {
                              _pathMode = MapPathMode.orthogonal;
                            } else if (_pathMode == MapPathMode.orthogonal) {
                              _pathMode = MapPathMode.arc;
                            } else {
                              _pathMode = MapPathMode.curved;
                            }
                          });
                        },
                        tooltip: _pathMode == MapPathMode.curved
                            ? LocaleKeys.mapPathModeCurved.tr
                            : _pathMode == MapPathMode.orthogonal
                            ? LocaleKeys.mapPathModeMetro.tr
                            : LocaleKeys.mapPathModeArc.tr,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: Glass.controlHeight,
                        ),
                        style: const ButtonStyle(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                      // 3. Recenter camera
                      IconButton(
                        icon: Icon(
                          Icons.gps_fixed_rounded,
                          color: MonitorColors.accent,
                          size: 18,
                        ),
                        onPressed: _recenterCamera,
                        tooltip: LocaleKeys.mapRecenterCamera.tr,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: Glass.controlHeight,
                        ),
                        style: const ButtonStyle(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.search_rounded,
                          color: MonitorColors.accent,
                          size: 18,
                        ),
                        onPressed: () => _showSearchNodeSheet(uniqueRoutes),
                        tooltip: LocaleKeys.mapSearchScreen.tr,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: Glass.controlHeight,
                        ),
                        style: const ButtonStyle(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        padding: EdgeInsets.zero,
                      ),

                      IconButton(
                        icon: Icon(
                          Icons.share_rounded,
                          color: MonitorColors.accent,
                          size: 18,
                        ),
                        onPressed: () => _exportInteractiveMapHtml(
                          uniqueRoutes,
                          transitions,
                          canvasWidth,
                          canvasHeight,
                        ),
                        tooltip: LocaleKeys.mapExportWeb.tr,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: Glass.controlHeight,
                        ),
                        style: const ButtonStyle(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.refresh_rounded,
                          color: MonitorColors.accent,
                          size: 18,
                        ),
                        onPressed: () => _confirmAndResetZoom(context),
                        tooltip: LocaleKeys.mapResetLayoutZoom.tr,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: Glass.controlHeight,
                        ),
                        style: const ButtonStyle(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                      IconButton(
                        icon: Icon(
                          widget.isFullScreen
                              ? Icons.fullscreen_exit_rounded
                              : Icons.fullscreen_rounded,
                          color: MonitorColors.accent,
                          size: 18,
                        ),
                        onPressed: () {
                          if (widget.isFullScreen) {
                            Navigator.of(context).pop();
                          } else {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                settings: const RouteSettings(
                                  name: MonitorConstants.flowMapFullScreen,
                                ),
                                builder: (context) => const Scaffold(
                                  body: _FlowMapList(isFullScreen: true),
                                ),
                              ),
                            );
                          }
                        },
                        tooltip: widget.isFullScreen
                            ? LocaleKeys.mapExitFullScreen.tr
                            : LocaleKeys.mapFullScreen.tr,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: Glass.controlHeight,
                        ),
                        style: const ButtonStyle(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
