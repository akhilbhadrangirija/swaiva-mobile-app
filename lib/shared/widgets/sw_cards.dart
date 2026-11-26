import 'package:flutter/material.dart';

import '../../app/theme/app_typography.dart';
import '../../app/theme/swaiva_colors.dart';
import 'sw_components.dart';
import 'swaiva_badge.dart';

/// Card kit (D-049, Emerald look D-052): small cards with an icon, a few
/// words and one value or control. Built on [SwTile], [IconChip], [SwToggle]
/// and [SwSheet], so both themes stay consistent. Colours come only from
/// `context.sw`.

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

/// Quick-action tile ("Add Report", "Visit Brief", "Ask AI"): 104 tall,
/// card colour with an emerald hairline, icon over a centred label,
/// optional count badge top-right. [selected] tints it.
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
    final (fg, _) = iconChipColors(c, tone);
    final iconColor = tone == IconChipTone.blue ? c.accent : fg;
    final body = SizedBox(
      height: 76,
      child: Stack(
        children: [
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 28, color: iconColor),
                const SizedBox(height: 12),
                Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontSans,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    height: 1.25,
                    color: c.text,
                  ),
                ),
              ],
            ),
          ),
          if (badgeCount != null && badgeCount! > 0)
            Align(
              alignment: Alignment.topRight,
              child: SwaivaBadge(text: '$badgeCount', type: BadgeType.ok),
            ),
        ],
      ),
    );
    const pad = EdgeInsets.symmetric(horizontal: 8, vertical: 14);
    final card = SwTile(
      onTap: onTap,
      padding: pad,
      selected: selected,
      outlined: true,
      borderColor: c.localBorder,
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

/// A number with a short label under it. With [tint] it is the profile
/// card's stat tile: a category-tinted box (radius 10) with the icon on top,
/// an 18px value and an 11px label. Without, a raised card with a big value;
/// a [tone] other than neutral colours it as a status.
class SwStatCard extends StatelessWidget {
  final String value;
  final String label;
  final IconData? icon;
  final SwTone tone;
  final IconChipTone? tint;
  final VoidCallback? onTap;
  const SwStatCard({
    super.key,
    required this.value,
    required this.label,
    this.icon,
    this.tone = SwTone.neutral,
    this.tint,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    if (tint != null) {
      final (fg, bg) = iconChipColors(c, tint!);
      return Material(
        color: bg,
        borderRadius: BorderRadius.circular(c.radiusTile),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(c.radiusTile),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: fg),
                  const SizedBox(height: 8),
                ],
                Text(
                  value,
                  maxLines: 1,
                  style: AppTypography.metricTile.copyWith(color: c.text),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardSub.copyWith(
                    fontSize: 11,
                    color: c.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final toned = tone != SwTone.neutral;
    final (fg, bg) = swToneColors(c, tone);
    final valueColor = toned ? fg : c.title;
    final labelColor = toned ? fg : c.textMuted;
    return SwTile(
      onTap: onTap,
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                    padding: const EdgeInsets.only(top: 5),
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
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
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
              style: AppTypography.badge.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );
  }
}
