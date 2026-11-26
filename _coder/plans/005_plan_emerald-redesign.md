---
title: Emerald redesign of every screen
description: Restyle the whole app to the Emerald prototype (swaiva-mobile-emerald-2.html), with its palette, fonts, header, icon nav, menu drawer, Records tab and per-screen layouts. Foundation first, then one page per commit on branch feat/emerald-redesign.
status: closed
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

One page per commit. Page 1 ran in this worktree; at the owner's request ("use subagents") pages 2–7 then ran in parallel, each in its own worktree (`feat/emerald-p2` … `p7`, from `0c701b8`), and were merged here. Each: `flutter analyze` clean, full `flutter test` green, screenshots (`tool/screens/screens_test.dart`) checked in both themes against the design outline.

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
| 1 | Home + Records | `b926712` | Owner and paired profile cards (`records/presentation/widgets/profile_card.dart`), family alert row, quick actions, history range pills, recent card. Quiet "Your records stay on this phone." line replaces the hero chips. +5 tests. |
| 2 | Timeline + Trends | `b85c59e` | Shared `TimelineViewsHeader` with the Timeline/Trends switch; featured trend card + 2-column grid. No page-level range pills on Trends (range stays in the detail sheet). +1 test. |
| 3 | Ask + visit brief | `7c1ab76` | Ask/Visit prep switch, path notice that states only what the current writer does, writer chip on every answer, visible disclaimer. Not built: urgent-care red card, template amber note, "sent to Google" box (would need grounding changes). |
| 4 | Import + review + viewer | `8d21e97` | Add sheet, import steps, one card per draft row (amber when to check), white report paper with emerald highlight. Not built: the ShareIn confirm sheet (the app saves shared files directly; adding a step changes behaviour). |
| 5 | Privacy + consent + send log | `c9709d8` | Hero with real stats, writer radios, consent rows in one card, Appearance as a segmented control, send-log card + filtered log screen, consent sheet as labelled rows. |
| 6 | Family | `c5b24d9` | Indigo pair card with stats, share-alerts switch, alert list, QR sheet, scan screen. Not built: Show/Scan switch and design-only action cards. |
| 7 | Onboarding + lock | `d97f43a` | Four slides in the new look; lock screen with Unlock button and the no-screen-lock notice. Not built: "Open Android settings" (no native channel). |
| — | Merges + sweep | `09c02d0`, `03e52bc` | Harness conflicts resolved by keeping every page's captures. Arrow glyph fallback to Swaiva Display; lab prefix dropped from recent titles; colour-literal allowlist tightened. 755 tests. |
| — | Visual sweep | `46f7fc0` | A review agent checked every capture in both themes. Fixed: full-width empty states, 14px segment labels (design), soft shadows in the harness (tests paint `BoxShadow` unblurred unless `debugDisableShadows` is off; the "grey band" under cards was that, not the app). 755 tests. Debug APK `dist/swaiva-1.0.2-build8-debug.apk`. |

## Open (for the owner)

- **Not built, would change behaviour or need new data:** the ShareIn confirm sheet (shared files are saved directly today), "Open Android settings" on the no-lock screen (needs a native channel), Ask's urgent-care card / template amber note / "sent to Google" box (grounding changes), the Family Show/Scan switch, page-level range pills on Trends, a relationship label for the paired person ("Amma" is the stored name).
- **Copy kept because tests assert it:** add-sheet tiles "Scan report" / "Upload file" / "Samples", review title "Check results".
- **To check on a phone:** fonts, shadows and arrows (→ ↗ come from Swaiva Display as a fallback; ▲ ▼ ✓ from the system font).
- The no-lock notice on the lock screen is reachable only if the lock screen is shown on a phone without a screen lock, which D-037 avoids; it is kept for that state.
