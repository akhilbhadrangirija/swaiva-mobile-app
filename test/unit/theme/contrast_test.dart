import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/app/theme/swaiva_colors.dart';

/// D-038: every text colour in both themes meets WCAG AA (4.5:1 for body
/// text, 3:1 for icons and large text) on the backgrounds it is used on.
/// Translucent backgrounds are blended over what they sit on.
double ratio(Color fg, Color bg) {
  final a = fg.computeLuminance();
  final b = bg.computeLuminance();
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

Color over(Color top, Color under) => Color.alphaBlend(top, under);

void main() {
  for (final (name, c) in [
    ('dark', SwaivaColors.dark),
    ('light', SwaivaColors.light),
  ]) {
    group('$name theme', () {
      final ground = c.ground;
      final surface = over(c.surface, ground);
      final sub = over(c.surfaceSub, surface);
      final tile = over(c.tile, ground);
      final sheet = over(c.sheet, ground);
      final nav = over(c.navBg, ground);

      void aa(String label, Color fg, Color bg, [double need = 4.5]) {
        final r = ratio(fg, bg);
        expect(
          r,
          greaterThanOrEqualTo(need),
          reason: '$label: ${r.toStringAsFixed(2)} < $need',
        );
      }

      test('text on grounds and surfaces', () {
        for (final (bgName, bg) in [
          ('ground', ground),
          ('surface', surface),
          ('surfaceSub', sub),
          ('tile', tile),
          ('sheet', sheet),
        ]) {
          aa('title on $bgName', c.title, bg);
          aa('text on $bgName', c.text, bg);
          aa('textSoft on $bgName', c.textSoft, bg);
          aa('textMuted on $bgName', c.textMuted, bg);
          aa('link on $bgName', c.link, bg);
        }
      });

      test('paper cards', () {
        final paper = c.paper;
        final tint = over(c.paperTint, paper);
        aa('paperStrong', c.paperStrong, paper);
        aa('paperBody', c.paperBody, paper);
        aa('paperMuted', c.paperMuted, paper);
        aa('paperAccent', c.paperAccent, paper);
        aa('paperBody on tint', c.paperBody, tint);
        aa('paperAccent on tint', c.paperAccent, tint, 3);
        // Paper is white in both themes, so its badges have their own
        // backgrounds (D-052).
        for (final (label, fg, bg) in [
          ('high', c.paperHighFg, c.paperHighBg),
          ('low', c.paperLowFg, c.paperLowBg),
          ('review', c.paperReviewFg, c.paperReviewBg),
          ('ok', c.paperOkFg, c.paperOkBg),
          ('info', c.paperAccent, c.paperTint),
          ('neutral', c.paperBody, c.paperLine),
        ]) {
          aa('paper badge $label', fg, over(bg, paper));
        }
      });

      test('actions and navigation', () {
        aa('onPrimary', c.onPrimary, c.primary);
        for (final g in c.primaryGradient) {
          aa('onPrimary on gradient', c.onPrimary, g);
        }
        aa('onHighlight', c.onHighlight, c.highlight);
        aa('text on highlightSoft', c.text, over(c.highlightSoft, surface));
        // The nav is icon-only (D-052): icons need 3:1.
        aa('nav icon', c.navFg, nav, 3);
        aa('nav active icon', c.navActiveFg, over(c.navActiveBg, nav), 3);
        aa('accent icon on card', c.accent, tile, 3);
        for (final (label, fg, bg) in [
          ('sky', c.catBlueFg, c.catBlueBg),
          ('pink', c.catPinkFg, c.catPinkBg),
          ('violet', c.catVioletFg, c.catVioletBg),
        ]) {
          aa('$label category icon', fg, bg, 3);
          aa('text on $label tile', c.text, bg);
          aa('muted on $label tile', c.textMuted, bg);
        }
        aa('family chip', c.familyFg, over(c.familyBg, tile));
        aa('info chip', c.infoFg, over(c.infoBg, tile));
        for (final g in c.fabGradient) {
          aa('fab icon', c.fabFg, g, 3);
        }
        aa('icon chip', c.iconChipFg, over(c.iconChipBg, tile), 3);
        aa(
          'violet chip',
          c.iconChipVioletFg,
          over(c.iconChipVioletBg, tile),
          3,
        );
        aa('green chip', c.iconChipGreenFg, over(c.iconChipGreenBg, tile), 3);
        aa('toggle knob on', c.toggleKnobOn, c.toggleTrackOn, 3);
        aa('toggle knob off', c.toggleKnobOff, c.toggleTrackOff, 3);
      });

      test('status badges on ground and surface', () {
        for (final bg in [ground, surface]) {
          for (final (label, fg, tint) in [
            ('high', c.highFg, c.highBg),
            ('low', c.lowFg, c.lowBg),
            ('review', c.reviewFg, c.reviewBg),
            ('ok', c.okFg, c.okBg),
            ('info', c.infoFg, c.infoBg),
            ('neutral', c.neutralFg, c.neutralBg),
            ('local', c.localFg, c.localBg),
            ('cloud', c.cloudFg, c.cloudBg),
            ('warn', c.warnFg, c.warnBg),
            ('danger', c.dangerFg, c.dangerBg),
          ]) {
            aa('$label badge', fg, over(tint, bg));
          }
        }
      });

      test('draft row check hint (D-047)', () {
        // On the draft row card: surface in light, tile in dark.
        final card = c.isLight ? surface : tile;
        aa('check hint', c.reviewFg, over(c.reviewBg, card));
      });

      test('Ask', () {
        aa('user bubble', c.onUserBubble, c.userBubble);
        final answer = over(c.answerBg, ground);
        aa('answer text', c.answerText, answer);
        aa('answer muted', c.textMuted, answer);
        aa('cite pill', c.citeFg, over(c.citeBg, answer));
        aa('toast', c.toastFg, c.toastBg);
      });

      test('hero', () {
        for (final g in c.heroGradient) {
          aa('hero title', c.title, g);
          aa('hero body', c.textSoft, g);
          aa('hero em', c.heroEm, c.heroEmUnderline ?? g, 3);
        }
      });
    });
  }
}
