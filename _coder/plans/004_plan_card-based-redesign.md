---
title: Card-based redesign of every screen, with far less text
description: Every screen becomes a stack or grid of simple cards (icon, a few words, one value or control). Explanations move behind an info button; privacy and consent meaning stays. Done page by page, one subagent per page, one commit per page, on branch feat/card-redesign.
status: closed
createdDate: 2026-11-26
modifiedDate: 2026-11-26
---

Owner's ask (26 Nov 2026): "The current pages are too textual. Plan for simpler and card based interactions/UX and UI for all screens. Redesign all screens without much text and make it page by page. Use subagents."

Work happens in the worktree `.claude/worktrees/card-redesign` on branch `feat/card-redesign` (from `main` at `7363449`). It is not merged into `main`; the owner reviews and merges. Baseline in the worktree: `flutter analyze` clean, 733 tests pass.

## Survey (26 Nov 2026)

Five read-only agents mapped every screen (sections, every string with word counts, taps, keys, the tests that assert on them). Main findings:

- Most text is prose under titles: ledes under every `SubviewHeader`, 2-line subtitles on every `SettingRow`/`SwOption`, 14–28-word empty states, 4 onboarding slides of 21–28-word paragraphs plus 3 bullets each, 8 report-read banner variants of 10–24 words, a 42-word safety footer on the You tab.
- Tests mostly find widgets by key (`home-add-report`, `consent-switch-*`, `consent-agree`, `family-*`, `draft-*`, `pair-*`, `phone-card`, `appearance-*`, `source-link-N`, `provenance-highlight-box`). Keys survive the redesign unchanged.
- Strings asserted by tests (they change only with a deliberate copy change, test and code in the same commit): shell (`swaiva`, `PRIVATE HEALTH MEMORY`, nav labels, `, Alex`, `AES-256 VAULT · OCR ON THIS PHONE`), Home tile/sheet titles, Timeline empty title, Trends empty title, Ask (`Ask your records`, `Ask your health memory`, `AI for Ask`, `How was this calculated?`, `Sources (3)`), You (`Private by design.`, `Records stay\non this phone`, `Wipe vault`, biometric lines), disclosure modal labels, lock screen lines, family privacy lines, review/draft labels and banners, onboarding slide eyebrows and buttons.
- Unverified claims shown as fact, to drop while cutting text: "Bounding box verified" (review screen, hard-coded), "Patient: Alex R. · 34 Y / M" on every rebuilt report page, profile fallback "Alex · 34 Y / Male", "Zero AI hallucinations" (onboarding), Trends footer showing internal codes (`CHOL_LDL`) instead of test names.

## Design rules (recorded as D-049)

1. **One card, one idea.** A card is an icon chip, a title of 1–3 words, and one value: a number, a chip, a toggle or a chevron. At most one meta line of ≤ 5 words. No sentences on cards.
2. **No ledes.** Screen titles are ≤ 3 words. `SubviewHeader` ledes go; tab screens rely on the shell greeting and a short title.
3. **Prose behind ⓘ.** Explanations move to an info sheet (`showSwInfo`): a title and up to 4 icon + short-line points. One tap away, never deleted when it carries privacy or safety meaning.
4. **Privacy meaning stays visible where the action is.** Consent (agree/decline, what is sent, what is never sent, how to stop), wipe and delete warnings, share-alerts, "Nothing leaves this phone", the GeneralAnswerer label "General information, not from your reports.", the medical disclaimer, citations and the writer path (on this phone / Gemini). These may get shorter, never weaker. CLAUDE.md privacy invariants and the DoD tests rule.
5. **Grids for choices.** 2-column action cards (icon + 1–2 words, optional count badge) instead of option rows with subtitles.
6. **Numbers over sentences.** Stat cards ("12 reports", "3 high") and badges instead of "You have …" lines.
7. **Empty states** are an icon, ≤ 4-word title and one button. A body line only when needed, ≤ 8 words.
8. **Snackbars** ≤ 6 words.
9. **Keep:** every `Key`, tooltip and semantics label; routes; providers and behaviour; colours only from `context.sw`; text ≥ 11; both themes; contrast pairs (`contrast_test.dart`); no `encrypt` in family strings; no new packages.
10. **Tests:** a test that asserts removed prose is updated in the same commit to assert the new short copy or the info sheet. Privacy, consent, compliance and DoD assertions keep their meaning; if wording there changes, the test still checks the same fact.

## Shared card kit (`lib/shared/widgets/sw_cards.dart`)

Built on `SwTile`, `IconChip`, `SwChip`, `SwToggle`, `SwSheet`:

- `SwActionCard`: grid card; icon chip, label, optional count badge, optional selected state.
- `SwCardGrid`: 2-column grid with the standard gap; wraps any cards.
- `SwStatCard`: big value, short label, optional icon and tone (high/low/ok/neutral).
- `SwListCard`: row card; leading icon chip, title, optional short meta, trailing widget (badge, chevron, toggle), optional unread dot.
- `SwToggleCard`: icon, title, `SwToggle`, optional info button; takes the switch key so existing `consent-switch-*` keys move over.
- `SwInfoButton` + `showSwInfo(context, title:, points:)`: the ⓘ button and the sheet it opens.
- `EmptyState` gains an optional icon and an optional body.

Each gets a widget test (both themes) in `test/widget/sw_cards_test.dart`.

## Screenshots

`tool/screens/screens_test.dart` (outside `test/`, so the normal run skips it) renders each screen in light and dark with Roboto and Material icons from the Flutter SDK (the app's font names are not bundled, so phones show Roboto too) and writes `build/screens/<name>-<theme>.png`. Run one screen with `flutter test tool/screens/screens_test.dart --plain-name <name>`. Each page agent checks its PNGs before handing back; this is the visual check (no browsers, no emulator).

## Pages, in order

One subagent per page, run one at a time (pages share the router and tests, so parallel edits would break each other's test runs). After each: `flutter analyze` clean, full `flutter test` green, screenshots reviewed, one `feat:` commit, results recorded below.

| # | Page | Files | Card shape |
|---|---|---|---|
| 0 | Card kit + screenshots + D-049 | `sw_cards.dart`, `sw_components.dart` (EmptyState), `tool/screens/`, `docs/DECISIONS.md` | — |
| 1 | Shell + add sheet + import progress | `app_shell.dart`, `document_ingestion_service.dart` | Header: logo, bell, shield. Greeting one line. Add sheet: 3 action cards, vault chip footer. Progress: 4 step icons with one short line each |
| 2 | Home | `home_screen.dart`, `family_home_card.dart` | Short hero (title + 2 chips), 2×2 action grid (Add, Ask, Visit brief, Family with badge), stat row, trend card (value, sparkline, delta chip), 3 recent record cards |
| 3 | Timeline | `timeline_screen.dart`, `timeline_document_card.dart` | Title, filter pills, search; record cards: type icon, title, date, one status chip; actions in the menu |
| 4 | Trends | `trends_screen.dart`, `biomarker_trend_chart.dart` | Trend cards: name, latest value, sparkline, delta chip; detail (chart, readings) on tap; single-reading tests as a count chip with names |
| 5 | Ask: landing, input, AI sheet, visit brief | `ask_prep_screen.dart` | Path chip (opens AI sheet), 2×2 suggestion cards, one input bar, brief as stacked cards with counts |
| 6 | Ask: answers | `qa/presentation/widgets/*` | Answer card: lead value, short text, citation chips, one "Details" expander, path/disclaimer as one quiet line + ⓘ |
| 7 | Report viewer | `provenance_viewer_screen.dart` | Page stepper, results as chips with a count, short delete sheet; drop the fake patient line |
| 8 | Review + draft review + read banners | `review_screen.dart`, `draft_review_screen.dart`, `report_read_flow.dart` | One value card per row, status chip instead of banner prose (full line in ⓘ), check dot on doubtful values; drop "Bounding box verified" |
| 9 | You / Privacy Center | `privacy_vault_center_screen.dart`, `cloud_privacy_section.dart`, `answer_writer_section.dart` | Privacy hero stat, writer choice as 3 cards, consent toggle cards, send-log count card, security/data cards, footer disclaimer behind ⓘ |
| 10 | Consent sheet, disclosure modal, audit history, lock | `consent_notice_sheet.dart`, `disclosure_modal.dart`, `audit_history_screen.dart`, `lock_screen.dart` | Consent: sent / never sent / stop as 3 icon cards + agree/decline; disclosure: icon chips + details; audit: summary stat + one row card per decision; lock: logo, fingerprint, one line |
| 11 | Family | `family_screen.dart`, `invite_sheet.dart`, `pair_scan_screen.dart` | Status card, Show/Scan code as 2 action cards, share-alerts toggle card, alert cards with test chips, QR hero with countdown |
| 12 | Onboarding | `onboarding_screen.dart` | 4 slides: short eyebrow, 3-word title, one visual card, 3 chips |
| 13 | Sweep | all | Consistency pass across screenshots, debug APK via `tool/build_apk.sh debug`, close plan |

## Results

Every page: `flutter analyze` clean, full `flutter test` 749 passing (733 baseline + 16 card-kit tests), screenshots reviewed in both themes. Visible words are rough counts of UI copy, excluding the user's own data.

| # | Page | Commit | Words before → after | Notes |
|---|---|---|---|---|
| — | Plan | `0de559a` | | |
| 0 | Card kit, harness, D-049 | `7374a5b` | | `sw_cards.dart`; `tool/screens/screens_test.dart` (now 25 captures incl. kit, ask-answers, trends-detail, family-paired, lock, disclosure) |
| 1 | Shell, add sheet, import steps | `6cc537b` | 90 → 30 | Date line dropped; add sheet = 3 action cards |
| 2 | Home | `02d4c2f` | 95 → 35 | 2×2 actions, stats, trend card, recent cards |
| 3 | Timeline | `050826c` | 85 → 30 | Type badge, value count and provider line gone |
| 4 | Trends | `06ac254` | 125 → 25 | Detail sheet; fixed codes (`CHOL_LDL`) shown instead of names |
| 5 | Ask landing, AI sheet, brief | `814392e` | 260 → 65 | One path chip replaces banner + footer |
| 6 | Ask answers | `d7c87f1` | 75 → 40 per answer | Details expander; disclaimer behind ⓘ; GeneralAnswerer label stays visible |
| 7 | Report viewer | `33866ff` | 55 → 20 | Removed hard-coded "Patient: Alex R." line |
| 8 | Review + draft review | `ada014f` | 110 → 25 | Banner → chip + ⓘ (tests open the sheet); removed "Bounding box verified" |
| 9 | You / Privacy Center | `1ae52b0` | 420 → 110 | No invented profile fallback |
| — | Corners (owner feedback) | `8790d49` | | Radius scale hero 20 / card 18 / tile 16 / button 12 / sheet 22; nav pill 12 in an 18 bar; 66×66 add button |
| 10 | Consent, disclosure, audit, lock | `2fe4faf` | 225 → 135 | Consent facts all still visible, full notice in ⓘ |
| 12 | Onboarding | `e03563d` | 330 → 45 | Dropped "Zero AI hallucinations", "zero tracking", "zero egress" |
| 11 | Family | `3809b6c` | 170 → 45 | No "encrypt"; alerts show test chips, no values |
| — | Flaky test | `9962e3e` | | `expireAt` milliseconds could contain "110"/"224" |

Checked on the x86_64 emulator with `tool/build_apk.sh debug` builds after page 9, after onboarding and after Family.

Open:
- Light theme: white icon chips on near-white cards are faint (unchanged from the D-038 design); a tinted chip would read better.
- `PathBanner`/`PathTone.neutral` banner use and `PaperCard` are now mostly unused; leave until a cleanup.
- The harness font (Roboto from the SDK) lacks ▲ ▼ ✕; they render on phones.
- Seen on the owner's emulator data, not caused by this work: a Platelet count trend of +5722% (a reading without a unit or a misread value is compared with the others).
