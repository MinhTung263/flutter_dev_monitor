import 'package:flutter/material.dart';

import '../ui/ios_theme.dart';
import '../ui/ios_widgets.dart';

/// Test bed for the monitor's grid / ruler overlay.
///
/// Page margin is 12 px and card padding 16 px; everything in the "aligned"
/// examples sits on the 4·8·12·16·24·32 spacing scale.
class AlignmentTestScreen extends StatelessWidget {
  const AlignmentTestScreen({super.key});

  static const double pageMargin = 12;
  static const double cardPadding = 16;
  static const List<double> scale = [4, 8, 12, 16, 24, 32];

  @override
  Widget build(BuildContext context) {
    final ios = context.ios;
    return IosPage(
      title: 'Grid Lab',
      children: [
        GroupedSection(
          margin: pageMargin,
          children: [
            GroupedRow(
              icon: Icons.info_rounded,
              color: ios.blue,
              title: 'How to test',
              subtitle:
                  'Long-press the HUD to open the panel, turn on Grid or '
                  'Ruler, then check the examples below.',
              subtitleMaxLines: 3,
            ),
          ],
        ),
        GroupedSection(
          header: 'Spacing scale',
          margin: pageMargin,
          dividerIndent: cardPadding,
          children: [
            Padding(
              padding: const EdgeInsets.all(cardPadding),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final s in scale) _ScaleSwatch(size: s, color: ios.blue),
                ],
              ),
            ),
            for (final s in scale) _PaddingBand(inset: s),
          ],
        ),
        GroupedSection(
          header: 'Aligned · 12 margin, 16 padding',
          margin: pageMargin,
          dividerIndent: cardPadding,
          children: [
            _ProfileCard(
              padding: const EdgeInsets.all(cardPadding),
              gap: 12,
              color: ios.green,
              icon: Icons.check_rounded,
              title: 'Aligned profile',
              badge: 'OK',
            ),
          ],
        ),
        GroupedSection(
          header: 'Misaligned · 13 / 19 padding, 4px drift',
          margin: pageMargin,
          dividerIndent: cardPadding,
          children: [
            _ProfileCard(
              padding: const EdgeInsets.fromLTRB(13, 12, 19, 12),
              gap: 19,
              color: ios.red,
              icon: Icons.close_rounded,
              title: 'Shifted profile',
              badge: 'OFF',
              badgeOffset: const Offset(0, 4),
            ),
          ],
        ),
        GroupedSection(
          header: 'Center guides',
          margin: pageMargin,
          dividerIndent: cardPadding,
          children: [
            Padding(
              padding: const EdgeInsets.all(cardPadding),
              child: Column(
                children: [
                  _CenterBox(label: 'Centered', color: ios.green),
                  const SizedBox(height: 12),
                  Transform.translate(
                    offset: const Offset(7, 0),
                    child: _CenterBox(
                      label: 'Off-center (+7 px)',
                      color: ios.red,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(cardPadding),
              child: Row(
                children: [
                  Expanded(
                    child: _Tile(label: '1/2', color: ios.indigo),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _Tile(label: '1/2', color: ios.indigo),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ScaleSwatch extends StatelessWidget {
  const _ScaleSwatch({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(size >= 16 ? 4 : 1),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${size.toInt()}',
          style: TextStyle(fontSize: 12, color: context.ios.secondaryLabel),
        ),
      ],
    );
  }
}

/// Shows an [inset] px padding as a tinted band around a white block.
class _PaddingBand extends StatelessWidget {
  const _PaddingBand({required this.inset});

  final double inset;

  @override
  Widget build(BuildContext context) {
    final ios = context.ios;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              '${inset.toInt()} px',
              style: TextStyle(fontSize: 13, color: ios.secondaryLabel),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              color: ios.orange.withValues(alpha: 0.25),
              padding: EdgeInsets.all(inset),
              child: Container(height: 16, color: ios.orange),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.padding,
    required this.gap,
    required this.color,
    required this.icon,
    required this.title,
    required this.badge,
    this.badgeOffset = Offset.zero,
  });

  final EdgeInsets padding;
  final double gap;
  final Color color;
  final IconData icon;
  final String title;
  final String badge;
  final Offset badgeOffset;

  @override
  Widget build(BuildContext context) {
    final ios = context.ios;
    return Padding(
      padding: padding,
      child: Row(
        children: [
          IconTile(icon: icon, color: color, size: 40),
          SizedBox(width: gap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 17, color: ios.label)),
                const SizedBox(height: 4),
                Text(
                  'Padding ${padding.left.toInt()} / ${padding.right.toInt()} · gap ${gap.toInt()}',
                  style: TextStyle(fontSize: 13, color: ios.secondaryLabel),
                ),
              ],
            ),
          ),
          Transform.translate(
            offset: badgeOffset,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: ShapeDecoration(
                color: color.withValues(alpha: 0.15),
                shape: const StadiumBorder(),
              ),
              child: Text(
                badge,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CenterBox extends StatelessWidget {
  const _CenterBox({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 224,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color, width: 1),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(label, style: TextStyle(fontSize: 15, color: color)),
    );
  }
}
