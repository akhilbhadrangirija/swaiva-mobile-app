---
title: Emerald redesign of every screen
description: Restyle the whole app to the Emerald prototype (swaiva-mobile-emerald-2.html), with its palette, fonts, header, icon nav, menu drawer, Records tab and per-screen layouts. Foundation first, then one page per commit on branch feat/emerald-redesign.
status: wip
createdDate: 2026-11-26
modifiedDate: 2026-11-26
---

Owner's ask (26 Nov 2026): "i want to change these design as seen in swaiva-mobile-emerald-2.html".

Work happens in the worktree `.claude/worktrees/emerald` on branch `feat/emerald-redesign` (from `main` at `b688253`). Not merged into `main`; the owner reviews and merges. Baseline: `flutter analyze` clean, 749 tests pass.

## The design

A clickable prototype: 24 screens, each in light and dark, all inline styles (no shared CSS). Read with a script that splits it per screen and prints an outline (tag, key styles, text); dark values come from pairing each light element with its dark twin.

- **Palette:** neutral grey ground, white cards with a soft two-layer shadow, ink `#1C1C1E`, emerald accent (`#047857` buttons/active, `#10B981` icons/lines; dark `#34D399` on `#062E22`). Status chips: high red, low violet, review amber, info/cloud blue, neutral grey, family indigo. Category tiles: blue, pink, violet. Dark: `#0F1115` ground, `#1A1D23` cards.
- **Type:** Space Grotesk for h1–h3, Google Sans Flex for everything else. No mono font. Section heads are 15px 500 uppercase with 0.03em tracking.
- **Shape:** cards 12, inner tiles 10, buttons 12 (52 tall) or 9 (small), chips and pills round, sheets 24 on top, icon chips 40×40 r10.
- **Shell:** header with a menu button, `SWAIVA` wordmark and a round bell with an unread dot; a hairline fade under it. Nav: white 72-tall bar (r10), icon-only, five tabs (Home, Timeline, Records, Ask, You), the active one on an emerald-tint 48×48 r12 square; a 56×56 r16 emerald add button to its left. A menu drawer (312 wide, r24 on the right) holds the owner, Family alerts, Pair a family phone, Privacy Center, Send log, Answers & on-device model, Appearance, Help & safety, version and the emergency line.
- **Screens** (design id → app): Main → Home; Records → new Records tab; Timeline and Trends share a two-way "Timeline views" switch; You → Privacy Center; AddRecord/ShareIn → add sheet; Processing → import steps; Review/ReviewManual → draft review; Source → report viewer; Ask/AskAnswer/AskStates → Ask; Brief → visit brief; MemberAmma → Family alerts; FamilyPair/FamilyScan → invite sheet and scan; Consent → share-alerts consent sheet; AuditLog → send log; Menu → drawer; Onboarding; AppLock/AppLockNoLock → lock screen.

## Rules

- Keep behaviour, routes, providers, every `Key`, tooltip and semantics label. Privacy invariants, DoD tests and D-049's privacy-meaning rule stand: consent facts, wipe/delete warnings, "Nothing leaves this phone", the GeneralAnswerer label, the disclaimer, citations and the writer path stay visible.
- Colours only from `context.sw`; contrast pairs in `contrast_test.dart` must pass in both themes; text ≥ 11 (D-040); no "encrypt" in family strings; no new packages.
- Design sample data (Arjun, Lakshmi, Riverside lab, counts) is never hard-coded: names come from the stored profile name and the paired person's local name, numbers from the database. Where the app has no data for a design element, leave it out rather than invent it.
- A test asserting changed copy is updated in the same commit.

## Steps

One page per commit. Each: `flutter analyze` clean, full `flutter test` green, screenshots (`tool/screens/screens_test.dart`) checked in both themes against the design outline.

| # | Page | Main files |
|---|---|---|
| 0 | Foundation: tokens, fonts, type, theme, shared kit, header, icon nav, drawer, Records route, D-052 | `swaiva_colors.dart`, `app_typography.dart`, `app_theme.dart`, `sw_components.dart`, `sw_cards.dart`, `app_shell.dart`, `app_router.dart`, `pubspec.yaml`, `assets/fonts/` |
| 1 | Home + Records tab | `home_screen.dart`, new `records_screen.dart`, profile card |
| 2 | Timeline + Trends | `timeline_screen.dart`, `trends_screen.dart` |
| 3 | Ask, answers, states, visit brief | `ask_prep_screen.dart`, `qa/presentation/widgets/*` |
| 4 | Add sheet, import steps, review, manual entry, report viewer | `app_shell.dart` sheet, `draft_review_screen.dart`, `review_screen.dart`, `provenance_viewer_screen.dart` |
| 5 | You/Privacy, consent sheet, send log | `privacy_vault_center_screen.dart`, `consent_notice_sheet.dart`, `audit_history_screen.dart` |
| 6 | Family: alerts, pair, scan | `family_screen.dart`, `invite_sheet.dart`, scan screen |
| 7 | Onboarding, lock | `onboarding_screen.dart`, `lock_screen.dart` |
| 8 | Sweep and debug APK | all |

## Results

| # | Page | Commit | Notes |
|---|---|---|---|
| — | Plan | `f250d4a` | |
| 0 | Foundation | `fed7b92` | Tokens, fonts (about 520 KB), type, kit, shell, drawer, Records route, D-052. 749 tests. Contrast-driven changes from the design listed in D-052. |
