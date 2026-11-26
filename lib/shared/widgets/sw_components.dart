import 'package:flutter/material.dart';

import '../../app/theme/app_typography.dart';
import '../../app/theme/swaiva_colors.dart';
import 'dashed_rrect_painter.dart';

/// Building blocks from the Emerald design (D-052), shared by every screen
/// so both themes stay consistent. One layout in both themes: cards are
/// borderless on a soft shadow; inside sheets they are outlined. Colours
/// come only from `context.sw`.

// ---------------------------------------------------------------- text

/// Small caps label ("LAST UPDATED :"): 11px 500, upper-cased. [onPaper]
/// for report pages.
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

/// Section head (`h2` "YOUR RECORDS"): Display 15px 500 caps, with an
/// optional trailing action (usually a [SwPillButton]).
class SectionHead extends StatelessWidget {
  final String text;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  const SectionHead(
    this.text, {
    super.key,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(0, 24, 0, 12),
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                text.toUpperCase(),
                style: AppTypography.section.copyWith(color: c.textSoft),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- icon chip

/// Tints for [IconChip]. `blue` is the default accent tint (emerald in the
/// Emerald palette; the name is kept so older call sites compile). `sky`,
/// `pink` and `violet` are the category tints, `indigo` is family.
enum IconChipTone { blue, violet, green, sky, pink, indigo, neutral }

/// Foreground and background of [tone] in the current theme.
(Color, Color) iconChipColors(SwaivaColors c, IconChipTone tone) =>
    switch (tone) {
      IconChipTone.blue => (c.iconChipFg, c.iconChipBg),
      IconChipTone.green => (c.iconChipGreenFg, c.iconChipGreenBg),
      IconChipTone.violet => (c.catVioletFg, c.catVioletBg),
      IconChipTone.sky => (c.catBlueFg, c.catBlueBg),
      IconChipTone.pink => (c.catPinkFg, c.catPinkBg),
      IconChipTone.indigo => (c.familyFg, c.familyBg),
      IconChipTone.neutral => (c.neutralFg, c.neutralBg),
    };

/// A tinted rounded square (40px, radius 10) with an icon.
class IconChip extends StatelessWidget {
  final IconData icon;
  final IconChipTone tone;
  final double size;
  final double iconSize;
  const IconChip(
    this.icon, {
    super.key,
    this.tone = IconChipTone.blue,
    this.size = 40,
    this.iconSize = 20,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final (fg, bg) = iconChipColors(c, tone);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(c.radiusTile),
      ),
      child: Icon(icon, size: iconSize, color: fg),
    );
  }
}

// ---------------------------------------------------------------- avatar

/// The ringed initial avatar from the profile cards: a coloured ring, a
/// gap, then a tinted disc with the initial. [family] uses indigo.
class SwAvatar extends StatelessWidget {
  final String name;
  final double size;
  final bool family;
  const SwAvatar({
    super.key,
    required this.name,
    this.size = 58,
    this.family = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final ring = family ? c.familyDot : c.primary;
    final (fg, bg) = family
        ? (c.familyFg, c.familyBg)
        : (c.iconChipFg, c.iconChipBg);
    final initial = name.trim().isEmpty
        ? '·'
        : name.trim().characters.first.toUpperCase();
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size > 40 ? 3 : 2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: ring, width: 2),
        ),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Text(
            initial,
            style: TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: size > 40 ? 20 : 16,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- chips

enum PathTone { local, cloud, neutral }

/// Small round pill with an optional icon, 11px 600.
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
      PathTone.local => (c.localFg, c.localBg, null),
      PathTone.cloud => (c.cloudFg, c.cloudBg, null),
      PathTone.neutral => (c.textSoft, c.surface, c.line),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: border == null ? null : Border.all(color: border),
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

/// A notice box saying where an answer is written, or any short notice:
/// outlined card on neutral, tinted and outlined on local/cloud.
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
      PathTone.neutral => (c.textSoft, c.surface, c.line),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(c.radiusCard),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 8),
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

/// A raised card on the ground: card colour, radius 12, soft shadow. The
/// base of every Emerald card (profile cards, trend card, record lists).
class SwCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? borderColor;
  const SwCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final r = BorderRadius.circular(c.radiusCard);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: r, boxShadow: c.cardShadow),
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: r,
          side: borderColor == null
              ? BorderSide.none
              : BorderSide(color: borderColor!),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// A tile: on the ground it is a raised card ([SwCard] look); with
/// [outlined] (inside sheets and cards) it has a hairline and no shadow.
/// [selected] = the chosen option: tinted fill and an accent outline.
class SwTile extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool selected;
  final double? radius;
  final Color? color;
  final bool outlined;
  final Color? borderColor;
  const SwTile({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
    this.selected = false,
    this.radius,
    this.color,
    this.outlined = false,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    final r = BorderRadius.circular(radius ?? c.radiusCard);
    final bg = color ?? (selected ? c.highlightSoft : c.surface);
    final Color? edge = selected
        ? c.primary
        : (borderColor ?? (outlined ? c.line : null));
    final raised = !outlined && !selected && color == null;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: raised ? c.cardShadow : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: r,
            border: edge == null
                ? null
                : Border.all(color: edge, width: selected ? 1.5 : 1),
          ),
          child: InkWell(
            borderRadius: r,
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// The "add" / quick-action tile: card colour with an emerald hairline.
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
    return SwTile(
      onTap: onTap,
      padding: padding,
      outlined: true,
      borderColor: c.localBorder,
      child: child,
    );
  }
}

/// A card of rows separated by hairlines.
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
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(c.radiusCard),
        boxShadow: c.cardShadow,
      ),
      child: Container(
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(c.radiusCard),
        ),
        child: Column(children: rows),
      ),
    );
  }
}

/// A row: icon, title, subtitle, trailing.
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
              Icon(icon, size: 20, color: danger ? c.dangerFg : c.textSoft),
              const SizedBox(width: 12),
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
                    const SizedBox(height: 2),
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
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          ],
        ),
      ),
    );
  }
}

/// Switch: 44x26 track, 20px knob.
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
    const w = 44.0;
    const h = 26.0;
    const pad = 3.0;
    const knob = h - pad * 2;
    return Semantics(
      toggled: value,
      label: semanticLabel,
      enabled: onChanged != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Opacity(
            opacity: onChanged == null ? 0.6 : 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: w,
              height: h,
              padding: const EdgeInsets.all(pad),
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

/// A section head above a group, with an optional action. Same look as
/// [SectionHead].
class GroupTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const GroupTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return SectionHead(
      text,
      trailing: trailing,
      padding: const EdgeInsets.fromLTRB(0, 24, 0, 12),
    );
  }
}

/// The hairline that fades out at both ends (under the header, inside
/// profile cards).
class SwFadeDivider extends StatelessWidget {
  const SwFadeDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final f = context.sw.fade;
    return Container(
      height: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [f.withValues(alpha: 0), f, f.withValues(alpha: 0)],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- buttons

enum SwButtonKind { primary, ghost, danger }

/// Full-width button: 52 tall, radius 12, 15px 600. [small] is the compact
/// "View Details" button: radius 9, 8x14 padding.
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
    final bg = primary
        ? c.primary
        : danger
        ? c.dangerBg
        : c.surface;
    final Color? edge = primary
        ? null
        : danger
        ? c.dangerBorder
        : c.chipLine;
    final r = BorderRadius.circular(small ? c.radiusSmall : c.radiusButton);
    final enabled = onPressed != null;
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: small ? 16 : 20, color: fg),
          SizedBox(width: small ? 6 : 10),
        ],
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.button.copyWith(
              fontSize: small ? 14 : 15,
              fontWeight: primary ? FontWeight.w600 : FontWeight.w500,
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
            color: bg,
            border: edge == null ? null : Border.all(color: edge),
          ),
          child: InkWell(
            borderRadius: r,
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: small ? 40 : 52),
              child: Padding(
                padding: small
                    ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
                    : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The outlined round pill ("View All", "Manage"): 12px 500, card colour,
/// hairline. Tap target at least 44 tall.
class SwPillButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final String? semanticLabel;
  const SwPillButton(this.label, {super.key, this.onTap, this.semanticLabel});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Center(
            widthFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: c.chipLine),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: AppTypography.fontSans,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: c.text,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Segmented control ("Timeline views", Appearance): a grey well with the
/// active segment on a card-coloured, shadowed pill.
class SwSegmented extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;
  final List<Key?>? keys;
  final String? semanticLabel;
  const SwSegmented({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
    this.keys,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Semantics(
      label: semanticLabel,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: c.deep,
          borderRadius: BorderRadius.circular(c.radiusButton),
        ),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == selected,
                  child: GestureDetector(
                    key: keys != null && i < keys!.length ? keys![i] : null,
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSelected(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == selected ? c.surface : Colors.transparent,
                        borderRadius: BorderRadius.circular(c.radiusSmall),
                        boxShadow: i == selected
                            ? [
                                BoxShadow(
                                  color: c.shadow,
                                  blurRadius: 3,
                                  offset: const Offset(0, 1),
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontSans,
                          fontSize: 14,
                          fontWeight: i == selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: i == selected ? c.link : c.textSoft,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- sheets

/// Sheet body: grab handle, title (Display 22), optional sub line, content.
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
          20,
          10,
          20,
          24 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: c.chipLine,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  title!,
                  style: AppTypography.h2.copyWith(
                    fontWeight: FontWeight.w500,
                    color: c.title,
                  ),
                ),
              ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  subtitle!,
                  style: AppTypography.cardSub.copyWith(color: c.textMuted),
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
/// It opens on the root navigator by default: the shell draws its nav and
/// add button over the tab navigators, so a sheet opened there would sit
/// under them with its bottom buttons covered.
Future<T?> showSwSheet<T>(
  BuildContext context,
  WidgetBuilder builder, {
  bool dismissible = true,
  bool useRootNavigator = true,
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
    ),
    constraints: BoxConstraints(
      maxHeight: MediaQuery.of(context).size.height * 0.92,
    ),
    builder: builder,
  );
}

/// An option row in a sheet: outlined tile with an icon chip, title,
/// subtitle; the chosen one is tinted with an accent outline.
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
        outlined: true,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            IconChip(icon, tone: tone),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.cardTitle.copyWith(color: c.text),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: AppTypography.cardSub.copyWith(color: c.textMuted),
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

/// Top bar of a full screen: round back/close button, title, small
/// subtitle, actions.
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
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        children: [
          _BarButton(
            icon: close ? Icons.close_rounded : Icons.arrow_back_rounded,
            tooltip: close ? 'Close' : 'Back',
            onTap: onBack ?? () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.h3.copyWith(
                    fontSize: 17,
                    color: c.title,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.cardSub.copyWith(color: c.textMuted),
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
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Material(
            color: c.surface,
            shape: CircleBorder(side: BorderSide(color: c.line)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(icon, size: 20, color: c.text),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sticky bottom bar with the main action of a full screen.
class SwDock extends StatelessWidget {
  final List<Widget> children;
  const SwDock({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final c = context.sw;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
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
              if (i > 0) const SizedBox(height: 10),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// Horizontally scrolling outlined pills ("6M 1Y All"); the active one is
/// tinted with an accent outline.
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
            if (i > 0) const SizedBox(width: 8),
            Material(
              color: i == selected ? c.highlightSoft : c.surface,
              shape: StadiumBorder(
                side: BorderSide(color: i == selected ? c.primary : c.chipLine),
              ),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => onSelected(i),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 36),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Text(
                      labels[i],
                      style: TextStyle(
                        fontFamily: AppTypography.fontSans,
                        fontSize: 13,
                        fontWeight: i == selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: i == selected ? c.link : c.text,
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

/// Empty state: dashed box with an optional icon, a bold line, an optional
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
    final box = CustomPaint(
      painter: DashedRRectPainter(
        color: c.chipLine,
        borderRadius: c.radiusCard,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[IconChip(icon!), const SizedBox(height: 12)],
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTypography.h3.copyWith(fontSize: 16, color: c.text),
            ),
            if (body != null) ...[
              const SizedBox(height: 4),
              Text(
                body!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, height: 1.5, color: c.textMuted),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 14), action!],
          ],
        ),
      ),
    );
    return SizedBox(width: double.infinity, child: box);
  }
}

/// Page heading: a lead line (or eyebrow), the big title, an optional lede.
/// Matches the design's "Your / Records" and "Welcome back to your /
/// Health Memory" headings.
class SubviewHeader extends StatelessWidget {
  final String eyebrow;
  final String title;

  /// Words after [title], in the accent colour.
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
        if (eyebrow.isNotEmpty)
          Text(eyebrow, style: AppTypography.lead.copyWith(color: c.textMuted)),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: Text.rich(
            TextSpan(
              style: AppTypography.h1.copyWith(color: c.title),
              children: [
                TextSpan(text: title),
                if (titleEm != null)
                  TextSpan(
                    text: titleEm,
                    style: TextStyle(color: c.heroEm),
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
              style: TextStyle(fontSize: 13, height: 1.5, color: c.textSoft),
            ),
          ),
      ],
    );
  }
}
