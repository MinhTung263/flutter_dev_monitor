import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/l10n/monitor_strings.dart';
import '../../theme/monitor_theme.dart';
import '../common/monitor_text.dart';

/// Một điểm vẽ: trung bình + thấp/cao của nhóm mẫu gộp lại (khi nhiều mẫu
/// hơn số điểm vẽ được) — giữ được các cú tụt / đỉnh ngắn thay vì bị làm mượt
/// mất.
class _Bucket {
  final double avg;
  final double min;
  final double max;
  final int from; // chỉ số mẫu đầu (gồm)
  final int to; // chỉ số mẫu cuối (gồm)
  const _Bucket(this.avg, this.min, this.max, this.from, this.to);
  bool get isGroup => to > from;
}

List<_Bucket> _bucketize(List<double> values, int maxPoints) {
  final n = values.length;
  if (n <= maxPoints) {
    return [
      for (var i = 0; i < n; i++)
        _Bucket(values[i], values[i], values[i], i, i),
    ];
  }
  final out = <_Bucket>[];
  for (var b = 0; b < maxPoints; b++) {
    final from = (b * n / maxPoints).floor();
    final to = (((b + 1) * n / maxPoints).floor() - 1).clamp(from, n - 1);
    var sum = 0.0, lo = double.infinity, hi = -double.infinity;
    for (var i = from; i <= to; i++) {
      final v = values[i];
      sum += v;
      if (v < lo) lo = v;
      if (v > hi) hi = v;
    }
    out.add(_Bucket(sum / (to - from + 1), lo, hi, from, to));
  }
  return out;
}

/// Biểu đồ đường kiểu app Sức khỏe / Chứng khoán của iOS: không khung, đường
/// lưới ngang mảnh, nhãn trục bên phải màu nhạt, một màu đường + nền mờ dần,
/// chấm giá trị cuối có viền trắng. Dùng chung cho FPS và RAM.
///
/// Nhiều dữ liệu vẫn dễ đọc:
/// * Quá số điểm vẽ được (~1 điểm / 5px) → gộp nhóm: đường = trung bình, dải
///   mờ = thấp…cao của nhóm (cú tụt ngắn vẫn thấy).
/// * [isBad]: điểm xấu (FPS tụt, RAM vượt ngưỡng) đánh chấm đỏ.
/// * Chạm / kéo ngón tay trên biểu đồ để xem giá trị từng điểm.
class MonitorLineChart extends StatefulWidget {
  final List<double> values;
  final double maxY;
  final double minY;
  final List<double> gridValues;
  final String Function(double) axisLabel;
  final Color color;
  final double height;

  /// Đường tham chiếu nét đứt (vd. mức FPS mục tiêu, giới hạn RAM).
  final double? referenceY;

  /// Giá trị "xấu" (vd. FPS < 60% mục tiêu) → chấm đỏ tại điểm đó.
  final bool Function(double v)? isBad;

  /// Nhãn giá trị khi chạm xem (mặc định = [axisLabel]).
  final String Function(double v)? valueLabel;

  const MonitorLineChart({
    super.key,
    required this.values,
    required this.maxY,
    this.minY = 0,
    required this.gridValues,
    required this.axisLabel,
    required this.color,
    this.height = 110,
    this.referenceY,
    this.isBad,
    this.valueLabel,
  });

  @override
  State<MonitorLineChart> createState() => _MonitorLineChartState();
}

class _MonitorLineChartState extends State<MonitorLineChart> {
  int? _scrub; // chỉ số nhóm đang chạm xem

  void _setScrub(Offset local, double width, int count) {
    if (count == 0 || width <= 0) return;
    final i = count == 1
        ? 0
        : (local.dx / width * (count - 1)).round().clamp(0, count - 1);
    if (i != _scrub) setState(() => _scrub = i);
  }

  void _endScrub() {
    if (_scrub == null) return;
    // Bị huỷ vì biểu đồ đang bị gỡ khỏi cây giữa lúc vẽ khung → cây đang
    // khoá, không được setState; chỉ xoá trạng thái, vẽ lại sau khung.
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      _scrub = null;
      binding.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
      return;
    }
    setState(() => _scrub = null);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final fmt = w.valueLabel ?? w.axisLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: w.height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final maxPoints = (c.maxWidth / 5).floor().clamp(12, 90);
                    final buckets = _bucketize(w.values, maxPoints);
                    final scrub = (_scrub != null && _scrub! < buckets.length)
                        ? _scrub
                        : null;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => _setScrub(
                        d.localPosition,
                        c.maxWidth,
                        buckets.length,
                      ),
                      onTapUp: (_) => _endScrub(),
                      onTapCancel: _endScrub,
                      onHorizontalDragStart: (d) => _setScrub(
                        d.localPosition,
                        c.maxWidth,
                        buckets.length,
                      ),
                      onHorizontalDragUpdate: (d) => _setScrub(
                        d.localPosition,
                        c.maxWidth,
                        buckets.length,
                      ),
                      onHorizontalDragEnd: (_) => _endScrub(),
                      onHorizontalDragCancel: _endScrub,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _LineChartPainter(
                                buckets: buckets,
                                maxY: w.maxY,
                                minY: w.minY,
                                gridValues: w.gridValues,
                                color: w.color,
                                grid: MonitorColors.divider,
                                ring: MonitorColors.surface,
                                referenceY: w.referenceY,
                                reference: MonitorColors.tertiaryText,
                                isBad: w.isBad,
                                bad: MonitorColors.statusError,
                                scrub: scrub,
                                scrubLine: MonitorColors.secondaryText,
                              ),
                            ),
                          ),
                          if (scrub != null)
                            _ScrubBubble(
                              bucket: buckets[scrub],
                              total: w.values.length,
                              x: buckets.length == 1
                                  ? c.maxWidth
                                  : scrub * c.maxWidth / (buckets.length - 1),
                              width: c.maxWidth,
                              format: fmt,
                              bad: w.isBad,
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 40,
                child: LayoutBuilder(
                  builder: (context, c) => Stack(
                    children: [
                      for (final v in w.gridValues)
                        Positioned(
                          left: 0,
                          // Căn giữa nhãn theo đường lưới nhưng giữ trong
                          // khung (không bị cắt ở mép trên / dưới).
                          top:
                              (_LineChartPainter.yFor(
                                        v,
                                        w.minY,
                                        w.maxY,
                                        c.maxHeight,
                                      ) -
                                      7)
                                  .clamp(0.0, c.maxHeight - 14),
                          child: BodyText(
                            w.axisLabel(v),
                            10,
                            color: MonitorColors.tertiaryText,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (w.values.length > 1) ...[
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 46),
            child: Row(
              children: [
                BodyText(
                  LocaleKeys.chartSamplesAgo.trWith({'count': w.values.length}),
                  10,
                  color: MonitorColors.tertiaryText,
                ),
                const Spacer(),
                BodyText(
                  LocaleKeys.chartTapToInspect.tr,
                  10,
                  color: MonitorColors.tertiaryText,
                ),
                const Spacer(),
                BodyText(
                  LocaleKeys.chartNow.tr,
                  10,
                  color: MonitorColors.tertiaryText,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Bong bóng giá trị khi chạm xem: giá trị (trung bình nhóm) + thấp–cao nếu
/// là nhóm gộp + vị trí mẫu.
class _ScrubBubble extends StatelessWidget {
  final _Bucket bucket;
  final int total;
  final double x;
  final double width;
  final String Function(double) format;
  final bool Function(double)? bad;

  const _ScrubBubble({
    required this.bucket,
    required this.total,
    required this.x,
    required this.width,
    required this.format,
    required this.bad,
  });

  @override
  Widget build(BuildContext context) {
    const bw = 116.0;
    // Đặt bên cạnh đường dọc (không che điểm đang xem): nửa trái → bên phải.
    final raw = x < width / 2 ? x + 10 : x - 10 - bw;
    final left = raw.clamp(0.0, (width - bw).clamp(0.0, width));
    final worstBad = bad != null && (bad!(bucket.min) || bad!(bucket.max));
    final pos = bucket.isGroup
        ? LocaleKeys.chartSampleRange.trWith({
            'from': bucket.from + 1,
            'to': bucket.to + 1,
            'total': total,
          })
        : LocaleKeys.chartSampleIndex.trWith({
            'index': bucket.from + 1,
            'total': total,
          });
    return Positioned(
      left: left,
      top: -4,
      width: bw,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: MonitorColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: MonitorColors.divider, width: 0.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              BodyText(
                format(bucket.avg),
                13,
                weight: FontWeight.w700,
                color: worstBad
                    ? MonitorColors.statusError
                    : MonitorColors.primaryText,
                maxLines: 1,
              ),
              if (bucket.isGroup)
                BodyText(
                  '${format(bucket.min)} – ${format(bucket.max)}',
                  10.5,
                  color: MonitorColors.secondaryText,
                  maxLines: 1,
                ),
              BodyText(pos, 10, color: MonitorColors.tertiaryText, maxLines: 1),
            ],
          ),
        ),
      ),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  final List<_Bucket> buckets;
  final double maxY;
  final double minY;
  final List<double> gridValues;
  final Color color;
  final Color grid;
  final Color ring;
  final double? referenceY;
  final Color reference;
  final bool Function(double)? isBad;
  final Color bad;
  final int? scrub;
  final Color scrubLine;

  const _LineChartPainter({
    required this.buckets,
    required this.maxY,
    required this.minY,
    required this.gridValues,
    required this.color,
    required this.grid,
    required this.ring,
    required this.referenceY,
    required this.reference,
    required this.isBad,
    required this.bad,
    required this.scrub,
    required this.scrubLine,
  });

  static double yFor(double v, double minY, double maxY, double h) {
    final range = (maxY - minY) <= 0 ? 1.0 : (maxY - minY);
    return h - ((v - minY) / range).clamp(0.0, 1.0) * (h - 6) - 3;
  }

  double _y(double v, Size s) => yFor(v, minY, maxY, s.height);

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 0.5;
    for (final v in gridValues) {
      final y = _y(v, size);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final ref = referenceY;
    if (ref != null && ref >= minY && ref <= maxY) {
      final y = _y(ref, size);
      final p = Paint()
        ..color = reference.withValues(alpha: 0.6)
        ..strokeWidth = 1;
      for (double x = 0; x < size.width; x += 6) {
        canvas.drawLine(Offset(x, y), Offset(x + 3, y), p);
      }
    }

    if (buckets.isEmpty) return;
    final n = buckets.length;
    final dx = n > 1 ? size.width / (n - 1) : 0.0;
    double xAt(int i) => n > 1 ? i * dx : size.width;
    final pts = [
      for (var i = 0; i < n; i++) Offset(xAt(i), _y(buckets[i].avg, size)),
    ];
    final grouped = buckets.any((b) => b.isGroup);

    // Dải thấp…cao của nhóm gộp (cú tụt / đỉnh ngắn vẫn thấy).
    if (grouped) {
      final band = Path()..moveTo(xAt(0), _y(buckets[0].max, size));
      for (var i = 1; i < n; i++) {
        band.lineTo(xAt(i), _y(buckets[i].max, size));
      }
      for (var i = n - 1; i >= 0; i--) {
        band.lineTo(xAt(i), _y(buckets[i].min, size));
      }
      band.close();
      canvas.drawPath(band, Paint()..color = color.withValues(alpha: 0.14));
    }

    // Ít điểm: cong mượt như iOS. Nhiều điểm: nối thẳng cho đúng hình dạng
    // (đường cong làm nhoè các thay đổi nhanh).
    final smooth = n <= 30;
    final line = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < n; i++) {
      final p0 = pts[i - 1];
      final p1 = pts[i];
      if (smooth) {
        final mx = (p0.dx + p1.dx) / 2;
        line.cubicTo(mx, p0.dy, mx, p1.dy, p1.dx, p1.dy);
      } else {
        line.lineTo(p1.dx, p1.dy);
      }
    }

    final fill = Path.from(line)
      ..lineTo(pts.last.dx, size.height)
      ..lineTo(pts.first.dx, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: grouped ? 0.14 : 0.22),
            color.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = grouped ? 1.6 : 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // Chấm đỏ tại điểm xấu (lấy cực trị xấu của nhóm).
    final badFn = isBad;
    if (badFn != null) {
      final dot = Paint()..color = bad;
      final halo = Paint()..color = ring;
      for (var i = 0; i < n; i++) {
        final b = buckets[i];
        final double? v = badFn(b.min) ? b.min : (badFn(b.max) ? b.max : null);
        if (v == null) continue;
        final o = Offset(xAt(i), _y(v, size));
        canvas.drawCircle(o, 3.2, halo);
        canvas.drawCircle(o, 2.2, dot);
      }
    }

    final s = scrub;
    if (s != null && s < n) {
      final x = xAt(s);
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = scrubLine.withValues(alpha: 0.5)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(pts[s], 5.5, Paint()..color = ring);
      canvas.drawCircle(pts[s], 4, Paint()..color = color);
    } else {
      final last = pts.last;
      canvas.drawCircle(last, 5, Paint()..color = ring);
      canvas.drawCircle(last, 3.5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter old) =>
      old.buckets.length != buckets.length ||
      (buckets.isNotEmpty &&
          (old.buckets.last.avg != buckets.last.avg ||
              old.buckets.first.avg != buckets.first.avg)) ||
      old.scrub != scrub ||
      old.maxY != maxY ||
      old.minY != minY ||
      old.color != color ||
      old.grid != grid ||
      old.referenceY != referenceY;
}

/// Hàng chỉ số dạng chữ (không ô màu): nhãn nhỏ xám + giá trị đậm.
class ChartStatRow extends StatelessWidget {
  final List<(String label, String value, Color? color)> stats;
  const ChartStatRow({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final s in stats)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BodyText(s.$1, 11.5, color: MonitorColors.secondaryText),
                const SizedBox(height: 1),
                BodyText(
                  s.$2,
                  15,
                  color: s.$3 ?? MonitorColors.primaryText,
                  weight: FontWeight.w600,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Tiêu đề biểu đồ: nhãn nhỏ + số lớn hiện tại + đơn vị.
class ChartHeadline extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final String? trailing;
  final Color? valueColor;

  const ChartHeadline({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
    this.trailing,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: BodyText(label, 13, color: MonitorColors.secondaryText),
            ),
            if (trailing != null)
              BodyText(trailing!, 12, color: MonitorColors.tertiaryText),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            BodyText(
              value,
              28,
              color: valueColor ?? MonitorColors.primaryText,
              weight: FontWeight.w700,
            ),
            const SizedBox(width: 4),
            BodyText(
              unit,
              15,
              color: MonitorColors.secondaryText,
              weight: FontWeight.w600,
            ),
          ],
        ),
      ],
    );
  }
}
