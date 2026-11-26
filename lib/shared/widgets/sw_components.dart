import 'package:flutter/material.dart';

import '../../app/theme/app_typography.dart';
import '../../app/theme/swaiva_colors.dart';
import 'dashed_rrect_painter.dart';

/// Building blocks from the design (D-038), shared by every screen so both
/// themes stay consistent. Each widget names the design class it follows.

// ---------------------------------------------------------------- text

/// `.eyebrow`: muted 10px DM Mono caps. [onPaper] for paper cards.
class Eyebrow extends StatelessWidget {
  final String text;
  final bool onPaper;
  final Color? color;
  const Eyebrow(this.text, {super.key, this.onPaper = false, this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Text(
      text.toUpperCase(),
      style: AppTypography.eyebrow.copyWith(
        color: color ?? (onPaper ? c.paperMuted : c.textMuted),
      ),
    );
  }
}

// ---------------------------------------------------------------- icon chip

enum IconChipTone { blue, violet, green }

/// `.ib`: a 36-42px icon square (radius 12) on dark; a white circle with an
/// ink icon on light.
class IconChip extends StatelessWidget {
  final IconData icon;
  final IconChipTone tone;
  final double size;
  final double iconSize;
  const IconChip(
    this.icon, {
    super.key,
    this.tone = IconChipTone.blue,
    this.size = 36,
    this.iconSize = 18,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final (bg, fg) = switch (tone) {
      IconChipTone.blue => (c.iconChipBg, c.iconChipFg),
      IconChipTone.violet => (c.iconChipVioletBg, c.iconChipVioletFg),
      IconChipTone.green => (c.iconChipGreenBg, c.iconChipGreenFg),
    };
    final d = c.isLight ? size + 6 : size;
    return Container(
      width: d,
      height: d,
      decoration: BoxDecoration(
        color: bg,
        shape: c.isLight ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: c.isLight ? null : BorderRadius.circular(size / 3),
      ),
      child: Icon(icon, size: iconSize, color: fg),
    );
  }
}

// ---------------------------------------------------------------- chips

enum PathTone { local, cloud, neutral }

/// `.chip`: small pill with an icon, 10px DM Mono.
class SwChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final PathTone tone;
  const SwChip(
    this.label, {
    super.key,
    this.icon,
    this.tone = PathTone.neutral,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final (fg, bg, border) = switch (tone) {
      PathTone.local => (c.localFg, c.localBg, c.localBorder),
      PathTone.cloud => (c.cloudFg, c.cloudBg, c.cloudBorder),
      PathTone.neutral => (
        c.textSoft,
        c.isLight ? c.surfaceSub : const Color(0x0AFFFFFF),
        c.isLight ? Colors.transparent : c.line,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: c.isLight ? null : Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(label, style: AppTypography.chip.copyWith(color: fg)),
          ),
        ],
      ),
    );
  }
}

/// `.path`: a full-width banner saying where an answer is written.
class PathBanner extends StatelessWidget {
  final String text;
  final IconData icon;
  final PathTone tone;
  final Widget? trailing;
  const PathBanner({
    super.key,
    required this.text,
    required this.icon,
    this.tone = PathTone.neutral,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final (fg, bg, border) = switch (tone) {
      PathTone.local => (c.localFg, c.localBg, c.localBorder),
      PathTone.cloud => (c.cloudFg, c.cloudBg, c.cloudBorder),
      PathTone.neutral => (c.textSoft, c.isLight ? c.tile : c.tile, c.line),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(c.isLight ? 16 : 12),
        border: c.isLight ? null : Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, height: 1.35, color: fg),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- surfaces

/// `.qa` / `.mcard` / `.opt`: a tile on the ground. Glass with a hairline
/// on dark, a filled rounded card on light. [selected] = `.opt.on`.
class SwTile extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool selected;
  final double? radius;
  final Color? color;
  const SwTile({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
    this.selected = false,
    this.radius,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final r = BorderRadius.circular(radius ?? (c.isLight ? 22 : 18));
    final bg =
        color ??
        (selected
            ? (c.isLight ? c.highlight : c.highlightSoft)
            : (c.isLight ? c.surface : c.tile));
    final border = c.isLight
        ? null
        : Border.all(color: selected ? c.primary : c.line);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(color: bg, borderRadius: r, border: border),
        child: InkWell(
          borderRadius: r,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// `.qa.add`: the dashed "add" tile on dark, a highlight-filled tile on light.
class SwAddTile extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  const SwAddTile({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final radius = c.radiusTile;
    if (c.isLight) {
      return SwTile(
        onTap: onTap,
        padding: padding,
        radius: radius,
        color: c.highlight,
        child: child,
      );
    }
    return CustomPaint(
      painter: DashedRRectPainter(
        color: c.primary.withValues(alpha: 0.55),
        borderRadius: radius,
        strokeWidth: 1.2,
      ),
      child: SwTile(
        onTap: onTap,
        padding: padding,
        radius: radius,
        color: c.primary.withValues(alpha: 0.06),
        child: child,
      ),
    );
  }
}

/// `.settings` group with `.setting` rows separated by hairlines.
class SettingsGroup extends StatelessWidget {
  final List<Widget> children;
  const SettingsGroup({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Divider(height: 1, thickness: 1, color: c.lineSoft));
      rows.add(children[i]);
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(c.isLight ? 26 : 22),
        border: c.isLight ? null : Border.all(color: const Color(0x0FCADDEF)),
      ),
      child: Column(children: rows),
    );
  }
}

/// `.setting`: icon, title, subtitle, trailing.
class SettingRow extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  final Color? subtitleColor;
  const SettingRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.danger = false,
    this.subtitleColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final titleColor = danger ? c.dangerFg : c.text;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 20,
                color: danger
                    ? c.dangerFg
                    : (c.isLight ? c.textSoft : const Color(0xFF9FB7CA)),
              ),
              const SizedBox(width: 11),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.cardTitle.copyWith(color: titleColor),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      style: AppTypography.cardSub.copyWith(
                        color: subtitleColor ?? c.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 11), trailing!],
          ],
        ),
      ),
    );
  }
}

/// `.toggle`: 40x24 on dark, 46x28 on light.
class SwToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;
  const SwToggle({
    super.key,
    required this.value,
    this.onChanged,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final w = c.isLight ? 46.0 : 40.0;
    final h = c.isLight ? 28.0 : 24.0;
    final pad = c.isLight ? 3.0 : 2.0;
    final knob = h - pad * 2;
    return Semantics(
      toggled: value,
      label: semanticLabel,
      enabled: onChanged != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Opacity(
            opacity: onChanged == null ? 0.6 : 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: w,
              height: h,
              padding: EdgeInsets.all(pad),
              decoration: BoxDecoration(
                color: value ? c.toggleTrackOn : c.toggleTrackOff,
                borderRadius: BorderRadius.circular(h),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 200),
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: knob,
                  height: knob,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: value ? c.toggleKnobOn : c.toggleKnobOff,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `.group-title`: an eyebrow above a settings group, with an optional action.
class GroupTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const GroupTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Eyebrow(text)),
          ?trailing,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- buttons

enum SwButtonKind { primary, ghost, danger }

/// `.btn.primary` / `.btn.ghost`: full width, 14 padding, 14.5px 600.
class SwButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final SwButtonKind kind;
  final bool small;
  final bool expand;
  const SwButton(
    this.label, {
    super.key,
    this.icon,
    this.onPressed,
    this.kind = SwButtonKind.primary,
    this.small = false,
    this.expand = true,
  });

  const SwButton.ghost(
    this.label, {
    super.key,
    this.icon,
    this.onPressed,
    this.small = false,
    this.expand = true,
  }) : kind = SwButtonKind.ghost;

  /// Destructive action (wipe, delete, unpair).
  const SwButton.danger(
    this.label, {
    super.key,
    this.icon,
    this.onPressed,
    this.small = false,
    this.expand = true,
  }) : kind = SwButtonKind.danger;

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final primary = kind == SwButtonKind.primary;
    final danger = kind == SwButtonKind.danger;
    final fg = primary
        ? c.onPrimary
        : danger
        ? c.dangerFg
        : c.text;
    final r = BorderRadius.circular(c.radiusButton);
    final enabled = onPressed != null;
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: small ? 16 : 18, color: fg),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: small ? 13 : 14.5,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ),
      ],
    );
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: r,
            gradient: primary
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: c.primaryGradient,
                  )
                : null,
            color: primary
                ? null
                : danger
                ? c.dangerBg
                : (c.isLight ? c.surface : c.tile),
            border: primary || c.isLight
                ? null
                : Border.all(
                    color: danger ? c.dangerBorder : const Color(0x33CADDEF),
                  ),
          ),
          child: InkWell(
            borderRadius: r,
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: small
                    ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
                    : const EdgeInsets.all(14),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- sheets

/// `.sheet` body: grab handle, title (`h3`), optional sub line, content.
class SwSheet extends StatelessWidget {
  final String? title;
  final String? subtitle;
  final List<Widget> children;
  const SwSheet({super.key, this.title, this.subtitle, required this.children});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          18,
          10,
          18,
          20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: c.isLight
                      ? const Color(0xFFC3CDD7)
                      : const Color(0x40CADDEF),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 6),
                child: Text(
                  title!,
                  style: AppTypography.sheetTitle.copyWith(color: c.title),
                ),
              ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  subtitle!,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: c.textSoft,
                  ),
                ),
              ),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Opens [child] (usually a [SwSheet]) as a modal bottom sheet in the
/// design's style.
/// [dismissible] false keeps it open until the sheet closes itself.
Future<T?> showSwSheet<T>(
  BuildContext context,
  WidgetBuilder builder, {
  bool dismissible = true,
  bool useRootNavigator = false,
}) {
  final c = context.sw;
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    isScrollControlled: true,
    isDismissible: dismissible,
    enableDrag: dismissible,
    useSafeArea: true,
    backgroundColor: c.sheet,
    barrierColor: c.scrim,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(c.radiusSheet)),
      side: c.isLight
          ? BorderSide.none
          : const BorderSide(color: Color(0x24CADDEF)),
    ),
    constraints: BoxConstraints(
      maxHeight: MediaQuery.of(context).size.height * 0.92,
    ),
    builder: builder,
  );
}

/// `.opt`: an option row in a sheet: icon chip, title, subtitle.
class SwOption extends StatelessWidget {
  final IconData icon;
  final IconChipTone tone;
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? trailing;
  const SwOption({
    super.key,
    required this.icon,
    this.tone = IconChipTone.blue,
    required this.title,
    this.subtitle,
    this.selected = false,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SwTile(
        onTap: onTap,
        selected: selected,
        padding: const EdgeInsets.all(13),
        radius: c.isLight ? 22 : 16,
        child: Row(
          children: [
            IconChip(icon, tone: tone, size: 40, iconSize: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.cardTitle.copyWith(
                      color: selected && c.isLight ? c.onHighlight : c.text,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: AppTypography.cardSub.copyWith(
                        color: selected && c.isLight
                            ? c.onHighlight
                            : c.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- screens

/// `.sbar`: top bar of a full screen: back/close, title, small subtitle.
class ScreenBar extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final bool close;
  final List<Widget> actions;
  const ScreenBar({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.close = false,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 10),
      child: Row(
        children: [
          _BarButton(
            icon: close
                ? Icons.close_rounded
                : Icons.arrow_back_ios_new_rounded,
            tooltip: close ? 'Close' : 'Back',
            onTap: onBack ?? () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.title,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: c.textMuted),
                  ),
                ],
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _BarButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: c.isLight ? c.surface : c.tile,
        shape: CircleBorder(
          side: c.isLight ? BorderSide.none : BorderSide(color: c.line),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 18, color: c.textSoft),
          ),
        ),
      ),
    );
  }
}

/// `.sdock`: sticky bottom bar with the main action of a full screen.
class SwDock extends StatelessWidget {
  final List<Widget> children;
  const SwDock({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
      decoration: BoxDecoration(
        color: c.dock,
        border: Border(top: BorderSide(color: c.line)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// `.filters`: horizontally scrolling pills; the active one is filled.
class FilterPills extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;
  const FilterPills({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) const SizedBox(width: 7),
            Material(
              color: i == selected
                  ? c.primary
                  : (c.isLight ? c.surface : const Color(0x08FFFFFF)),
              shape: StadiumBorder(
                side: c.isLight
                    ? BorderSide.none
                    : BorderSide(color: i == selected ? c.primary : c.line),
              ),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => onSelected(i),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 38),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    child: Text(
                      labels[i],
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: i == selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: i == selected ? c.onPrimary : c.textSoft,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// `.empty`: dashed box with an optional icon, a bold line, an optional
/// short explanation and an optional action.
class EmptyState extends StatelessWidget {
  final String title;
  final String? body;
  final IconData? icon;
  final Widget? action;
  const EmptyState({
    super.key,
    required this.title,
    this.body,
    this.icon,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return CustomPaint(
      painter: DashedRRectPainter(
        color: c.isLight ? const Color(0x2E0B0E12) : c.line,
        borderRadius: 20,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
        child: Column(
          children: [
            if (icon != null) ...[IconChip(icon!), const SizedBox(height: 10)],
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: c.text,
              ),
            ),
            if (body != null) ...[
              const SizedBox(height: 4),
              Text(
                body!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.55,
                  color: c.textMuted,
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 14), action!],
          ],
        ),
      ),
    );
  }
}

/// `.subview` heading: big title and a lede paragraph.
class SubviewHeader extends StatelessWidget {
  final String eyebrow;
  final String title;

  /// Words after [title] shown like the hero's `<em>` (lighter blue on
  /// dark, marker underline on light).
  final String? titleEm;
  final String? lede;
  const SubviewHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    this.titleEm,
    this.lede,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Eyebrow(eyebrow),
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 8),
          child: Text.rich(
            TextSpan(
              style: AppTypography.h1.copyWith(color: c.title),
              children: [
                TextSpan(text: title),
                if (titleEm != null)
                  TextSpan(
                    text: titleEm,
                    style: TextStyle(
                      color: c.heroEm,
                      fontWeight: c.isLight ? FontWeight.w500 : FontWeight.w400,
                      background: c.heroEmUnderline == null
                          ? null
                          : (Paint()..color = c.heroEmUnderline!),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (lede != null)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              lede!,
              style: TextStyle(fontSize: 13.5, height: 1.55, color: c.textSoft),
            ),
          ),
      ],
    );
  }
}
