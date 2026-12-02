import 'package:flutter/material.dart';

import 'ios_theme.dart';

/// A page with an iOS large title that collapses into a centered nav-bar
/// title on scroll, followed by grouped content.
class IosPage extends StatelessWidget {
  const IosPage({
    super.key,
    required this.title,
    required this.children,
    this.actions,
  });

  final String title;
  final List<Widget> children;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.ios.background,
      body: CustomScrollView(
        slivers: [
          SliverAppBar.large(title: Text(title), actions: actions),
          SliverList(delegate: SliverChildListDelegate(children)),
          SliverToBoxAdapter(
            child: SizedBox(height: 32 + MediaQuery.paddingOf(context).bottom),
          ),
        ],
      ),
    );
  }
}

/// Inset-grouped list section: optional header, rounded card, optional footer.
class GroupedSection extends StatelessWidget {
  const GroupedSection({
    super.key,
    required this.children,
    this.header,
    this.footer,
    this.dividerIndent = 57,
    this.margin = 16,
  });

  final List<Widget> children;
  final String? header;
  final String? footer;

  /// Left inset of the hairline between rows (16 + 29 icon + 12 gap).
  final double dividerIndent;

  /// Horizontal page margin around the card.
  final double margin;

  @override
  Widget build(BuildContext context) {
    final ios = context.ios;
    final caption = TextStyle(
      fontSize: 13,
      color: ios.secondaryLabel,
      height: 1.35,
    );
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Padding(
            padding: EdgeInsets.only(left: dividerIndent),
            child: Container(height: 0.5, color: ios.separator),
          ),
        );
      }
      rows.add(children[i]);
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(margin, header == null ? 20 : 24, margin, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(header!, style: caption),
            ),
          Material(
            color: ios.surface,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(footer!, style: caption),
            ),
        ],
      ),
    );
  }
}

/// SF-style rounded-square icon tile.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    required this.color,
    this.size = 29,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size * 0.24),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size * 0.62, color: Colors.white),
    );
  }
}

/// A row inside a [GroupedSection].
class GroupedRow extends StatelessWidget {
  const GroupedRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.color,
    this.trailing,
    this.onTap,
    this.showChevron = true,
    this.titleColor,
    this.subtitleMaxLines = 2,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? color;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showChevron;
  final Color? titleColor;
  final int subtitleMaxLines;

  @override
  Widget build(BuildContext context) {
    final ios = context.ios;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              if (icon != null) ...[
                IconTile(icon: icon!, color: color ?? ios.blue),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        height: 1.25,
                        letterSpacing: -0.4,
                        color: titleColor ?? ios.label,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: subtitleMaxLines,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.3,
                          color: ios.secondaryLabel,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              if (showChevron && onTap != null) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: ios.tertiaryLabel,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Capsule button. [tinted] uses a translucent fill with colored text.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
    this.tinted = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.ios.blue;
    final style = FilledButton.styleFrom(
      backgroundColor: tinted ? c.withValues(alpha: 0.14) : c,
      foregroundColor: tinted ? c : Colors.white,
      disabledBackgroundColor: context.ios.fill,
      shape: const StadiumBorder(),
      elevation: 0,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    );
    if (icon == null) {
      return FilledButton(
        style: style,
        onPressed: onPressed,
        child: Text(label),
      );
    }
    return FilledButton.icon(
      style: style,
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}

/// Small spinner sized for a row's trailing slot.
class RowSpinner extends StatelessWidget {
  const RowSpinner({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 18,
    height: 18,
    child: CircularProgressIndicator(strokeWidth: 2),
  );
}
