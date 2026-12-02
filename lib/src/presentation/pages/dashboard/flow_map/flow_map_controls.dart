part of '../monitor_dashboard_page.dart';

// Lưới chấm nền, nút zoom, sheet tìm màn.

class _CanvasGridPainter extends CustomPainter {
  final double canvasWidth;
  final double canvasHeight;
  final bool isDark;

  _CanvasGridPainter({
    required this.canvasWidth,
    required this.canvasHeight,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    // Lưới chấm rất nhạt — chỉ gợi không gian, không gây nhiễu.
    final dotColor = isDark
        ? MonitorColors.divider.withValues(alpha: 0.9)
        : MonitorColors.border.withValues(alpha: 0.55);

    paint.color = dotColor;

    const double step = 28.0;
    final List<Offset> points = [];

    for (double x = 0; x <= canvasWidth; x += step) {
      for (double y = 0; y <= canvasHeight; y += step) {
        points.add(Offset(x, y));
      }
    }

    canvas.drawPoints(PointMode.points, points, paint);
  }

  @override
  bool shouldRepaint(covariant _CanvasGridPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.canvasWidth != canvasWidth ||
        oldDelegate.canvasHeight != canvasHeight;
  }
}

class _ZoomControls extends StatelessWidget {
  final TransformationController transformationController;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;

  const _ZoomControls({
    required this.transformationController,
    required this.onZoomIn,
    required this.onZoomOut,
  });

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      borderRadius: BorderRadius.circular(Glass.controlHeight),
      child: ValueListenableBuilder<Matrix4>(
        valueListenable: transformationController,
        builder: (context, matrix, _) {
          final double scale = matrix.getMaxScaleOnAxis();
          final int percentage = (scale * 100).round();

          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: Icon(
                  Icons.remove_rounded,
                  color: MonitorColors.accent,
                  size: 18,
                ),
                onPressed: onZoomOut,
                tooltip: LocaleKeys.mapZoomOut.tr,
                constraints: const BoxConstraints(
                  minWidth: Glass.controlHeight,
                  minHeight: Glass.controlHeight,
                ),
                padding: EdgeInsets.zero,
                style: const ButtonStyle(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              Container(
                constraints: const BoxConstraints(minWidth: 40),
                alignment: Alignment.center,
                child: BodyText(
                  '$percentage%',
                  12,
                  color: MonitorColors.secondaryText,
                  weight: FontWeight.w600,
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.add_rounded,
                  color: MonitorColors.accent,
                  size: 18,
                ),
                onPressed: onZoomIn,
                tooltip: LocaleKeys.mapZoomIn.tr,
                constraints: const BoxConstraints(
                  minWidth: Glass.controlHeight,
                  minHeight: Glass.controlHeight,
                ),
                padding: EdgeInsets.zero,
                style: const ButtonStyle(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MapSearchSheet extends StatefulWidget {
  final List<String> routes;
  final ValueChanged<String> onSelected;

  const _MapSearchSheet({required this.routes, required this.onSelected});

  @override
  State<_MapSearchSheet> createState() => _MapSearchSheetState();
}

class _MapSearchSheetState extends State<_MapSearchSheet> {
  final TextEditingController _searchController = TextEditingController();
  List<String> _filteredRoutes = [];

  @override
  void initState() {
    super.initState();
    _filteredRoutes = widget.routes;
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text.toLowerCase().trim();
    setState(() {
      if (query.isEmpty) {
        _filteredRoutes = widget.routes;
      } else {
        _filteredRoutes = widget.routes.where((r) {
          final title = MonitorController.formatRouteName(r).toLowerCase();
          final path = r.toLowerCase();
          return title.contains(query) || path.contains(query);
        }).toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: MonitorColors.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(Glass.cardRadius),
          ),
        ),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.6,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 5,
              margin: const EdgeInsets.only(top: 8, bottom: 8),
              decoration: BoxDecoration(
                color: MonitorColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Row(
                children: [
                  BodyText(
                    LocaleKeys.mapSearchTitle.tr,
                    17,
                    weight: FontWeight.w600,
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      color: MonitorColors.secondaryText,
                      size: 18,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    constraints: const BoxConstraints.tightFor(
                      width: 30,
                      height: 30,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: MonitorColors.dropdownBg,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 16.0,
                vertical: 8.0,
              ),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                cursorColor: MonitorColors.accent,
                style: MonitorTextStyle.body(15).copyWith(inherit: true),
                decoration: InputDecoration(
                  hintText: LocaleKeys.mapSearchHint.tr,
                  hintStyle: MonitorTextStyle.body(
                    15,
                    color: MonitorColors.secondaryText,
                  ).copyWith(inherit: true),
                  prefixIcon: Icon(
                    Icons.search,
                    color: MonitorColors.secondaryText,
                    size: 20,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.clear,
                            color: MonitorColors.secondaryText,
                            size: 18,
                          ),
                          onPressed: () => _searchController.clear(),
                        )
                      : null,
                  filled: true,
                  fillColor: MonitorColors.dropdownBg,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Divider(height: 0.5, thickness: 0.5, color: MonitorColors.divider),
            Flexible(
              child: _filteredRoutes.isEmpty
                  ? Container(
                      padding: const EdgeInsets.all(32),
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.search_off_rounded,
                            size: 40,
                            color: MonitorColors.secondaryText,
                          ),
                          const SizedBox(height: 8),
                          BodyText(
                            LocaleKeys.mapSearchNotFound.tr,
                            13,
                            color: MonitorColors.secondaryText,
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: _filteredRoutes.length,
                      padding: const EdgeInsets.all(12),
                      itemBuilder: (context, index) {
                        final r = _filteredRoutes[index];
                        final title = MonitorController.formatRouteName(r);
                        final isPopup =
                            r.contains('dialog') || r.contains('bottomSheet');

                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          leading: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: MonitorColors.dropdownBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              isPopup
                                  ? Icons.filter_none_rounded
                                  : Icons.crop_portrait_rounded,
                              size: 16,
                              color: MonitorColors.secondaryText,
                            ),
                          ),
                          title: BodyText(title, 14, weight: FontWeight.w600),
                          subtitle: MonoText(
                            r.contains('#') ? r.split('#').first : r,
                            11,
                            color: MonitorColors.secondaryText,
                          ),
                          onTap: () {
                            Navigator.of(context).pop();
                            widget.onSelected(r);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
