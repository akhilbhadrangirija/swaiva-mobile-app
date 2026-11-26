import 'package:flutter/material.dart';

import '../../app/theme/app_typography.dart';
import '../../app/theme/swaiva_colors.dart';
import 'sw_components.dart';
import 'swaiva_badge.dart';

/// Card kit (D-049): small cards with an icon, a few words and one value or
/// control. Built on [SwTile], [IconChip], [SwToggle] and [SwSheet], so both
/// themes stay consistent. Colours come only from `context.sw`.

// ---------------------------------------------------------------- tones

enum SwTone { neutral, high, low, ok, review, info }

/// Foreground and background token pair for [tone] in the current theme.
(Color, Color) swToneColors(SwaivaColors c, SwTone tone) => switch (tone) {
  SwTone.neutral => (c.neutralFg, c.neutralBg),
  SwTone.high => (c.highFg, c.highBg),
  SwTone.low => (c.lowFg, c.lowBg),
  SwTone.ok => (c.okFg, c.okBg),
  SwTone.review => (c.reviewFg, c.reviewBg),
  SwTone.info => (c.infoFg, c.infoBg),
};

// ---------------------------------------------------------------- action card

/// A grid card: icon chip top-left, label bottom-left, optional count badge
/// top-right. [highlight] uses the "add" look ([SwAddTile]).
class SwActionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final int? badgeCount;
  final IconChipTone tone;
  final bool selected;
  final bool highlight;
  final String? semanticLabel;
  const SwActionCard({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.badgeCount,
    this.tone = IconChipTone.blue,
    this.selected = false,
    this.highlight = false,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final body = SizedBox(
      height: 80,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: IconChip(icon, tone: tone),
          ),
          if (badgeCount != null && badgeCount! > 0)
            Align(
              alignment: Alignment.topRight,
              child: SwaivaBadge(text: '$badgeCount', type: BadgeType.blue),
            ),
          Align(
            alignment: Alignment.bottomLeft,
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.cardTitle.copyWith(color: c.text),
            ),
          ),
        ],
      ),
    );
    const pad = EdgeInsets.all(14);
    final card = highlight
        ? SwAddTile(onTap: onTap, padding: pad, child: body)
        : SwTile(
            onTap: onTap,
            padding: pad,
            selected: selected,
            radius: c.radiusTile,
            child: body,
          );
    return Semantics(
      container: true,
      button: onTap != null,
      selected: selected,
      label: semanticLabel,
      child: card,
    );
  }
}

// ---------------------------------------------------------------- grid

/// Rows of equal-width cards. Works inside a scrolling column (no
/// scrolling of its own). An odd last card takes one cell.
class SwCardGrid extends StatelessWidget {
  final List<Widget> children;
  final int columns;
  final double gap;
  const SwCardGrid({
    super.key,
    required this.children,
    this.columns = 2,
    this.gap = 10,
  });

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      if (rows.isNotEmpty) rows.add(SizedBox(height: gap));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = 0; j < columns; j++) ...[
                if (j > 0) SizedBox(width: gap),
                Expanded(
                  child: i + j < children.length
                      ? children[i + j]
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }
}

// ---------------------------------------------------------------- stat card

/// A big number with a short label under it.
class SwStatCard extends StatelessWidget {
  final String value;
  final String label;
  final IconData? icon;
  final SwTone tone;
  final VoidCallback? onTap;
  const SwStatCard({
    super.key,
    required this.value,
    required this.label,
    this.icon,
    this.tone = SwTone.neutral,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final toned = tone != SwTone.neutral;
    final (fg, bg) = swToneColors(c, tone);
    final valueColor = toned ? fg : c.title;
    final labelColor = toned ? fg : c.textMuted;
    return SwTile(
      onTap: onTap,
      radius: c.radiusTile,
      color: toned ? bg : null,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: AppTypography.metricLarge.copyWith(
                      color: valueColor,
                    ),
                  ),
                ),
              ),
              if (icon != null) Icon(icon, size: 18, color: labelColor),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.cardSub.copyWith(color: labelColor),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- list card

/// A one-line row card: icon chip (or [leading]), title, optional short meta,
/// optional trailing widget, optional unread dot.
class SwListCard extends StatelessWidget {
  final IconData? icon;
  final IconChipTone iconTone;
  final Widget? leading;
  final String title;
  final String? meta;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool unread;
  final bool showChevron;
  const SwListCard({
    super.key,
    this.icon,
    this.iconTone = IconChipTone.blue,
    this.leading,
    required this.title,
    this.meta,
    this.trailing,
    this.onTap,
    this.unread = false,
    this.showChevron = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final lead =
        leading ?? (icon != null ? IconChip(icon!, tone: iconTone) : null);
    return SwTile(
      onTap: onTap,
      radius: c.radiusTile,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            if (lead != null) ...[lead, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.cardTitle.copyWith(color: c.text),
                  ),
                  if (meta != null)
                    Text(
                      meta!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.cardSub.copyWith(color: c.textMuted),
                    ),
                ],
              ),
            ),
            if (unread) ...[
              const SizedBox(width: 8),
              Container(
                key: const ValueKey('sw-unread-dot'),
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: c.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ],
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (showChevron) ...[
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 20, color: c.textMuted),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- toggle card

/// A card with an icon, a title and a [SwToggle]; tapping the body toggles.
class SwToggleCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? meta;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Key? switchKey;
  final VoidCallback? onInfo;
  final String? semanticLabel;
  const SwToggleCard({
    super.key,
    required this.icon,
    required this.title,
    this.meta,
    required this.value,
    this.onChanged,
    this.switchKey,
    this.onInfo,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return SwTile(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      radius: c.radiusTile,
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            IconChip(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.cardTitle.copyWith(color: c.text),
                  ),
                  if (meta != null)
                    Text(
                      meta!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.cardSub.copyWith(color: c.textMuted),
                    ),
                ],
              ),
            ),
            if (onInfo != null) SwInfoButton(onTap: onInfo!),
            SwToggle(
              key: switchKey,
              value: value,
              onChanged: onChanged,
              semanticLabel: semanticLabel ?? title,
            ),
            const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- info

/// A small muted info button with a 44px tap target.
class SwInfoButton extends StatelessWidget {
  final VoidCallback onTap;
  final String tooltip;
  const SwInfoButton({
    super.key,
    required this.onTap,
    this.tooltip = 'More info',
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      icon: Icon(
        Icons.info_outline_rounded,
        size: 20,
        color: context.sw.textMuted,
      ),
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      padding: EdgeInsets.zero,
      splashRadius: 22,
    );
  }
}

/// One line of an info sheet: an icon and a short text.
class SwInfoPoint {
  final IconData icon;
  final String text;
  const SwInfoPoint({required this.icon, required this.text});
}

/// Opens an info sheet: [title], one row per point, an optional [footer]
/// and a "Got it" button that closes it.
Future<void> showSwInfo(
  BuildContext context, {
  required String title,
  required List<SwInfoPoint> points,
  Widget? footer,
}) {
  return showSwSheet<void>(
    context,
    (ctx) => SwSheet(
      title: title,
      children: [
        const SizedBox(height: 6),
        for (final p in points)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconChip(p.icon, size: 32, iconSize: 16),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      p.text,
                      style: AppTypography.bodyMedium.copyWith(
                        color: ctx.sw.text,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (footer != null) ...[const SizedBox(height: 4), footer],
        const SizedBox(height: 8),
        SwButton.ghost('Got it', onPressed: () => Navigator.pop(ctx)),
      ],
    ),
  );
}

// ---------------------------------------------------------------- status chip

/// A compact tone-coloured pill, sentence case.
class SwStatusChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final SwTone tone;
  const SwStatusChip(
    this.label, {
    super.key,
    this.icon,
    this.tone = SwTone.neutral,
  });

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = swToneColors(context.sw, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.cardSub.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
