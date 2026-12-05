# W52 battle commands

- All selected-soldier orders are visible together in a bounded bottom grid, with numbered icons, labels and no More/Other navigation.
- Tap squad initials directly or use large previous/next controls; selected name, class, HP/AP and the fixed End Turn corner remain visible.
- Aim puts both fighters, hit, crit and damage beside fixed confirmation controls; story decisions and End Turn confirmations share the command area one at a time.

## Validation

Base: `ea0fa0e4`. Branch: `w52-commands`. Required headless import completed before tests. Six new focused suites pass **24,502 checks with zero failures and zero SCRIPT ERROR**. They cover command geometry/touch and a real move/shot/turn sequence, all six campaign soldiers and full momentum, compact aim, modal/comms/FPS behavior, details/settings routing, and all backup-helper choices at 844×390, 956×440 and 390×844. Aim and the six-soldier suite also check safe-area insets. Exact suite counts and before/after legacy results are recorded in [commands/VALIDATION.md](commands/VALIDATION.md).

Before/after Temple Watch captures and geometry JSON are in [commands](commands/). [XCOM2-COMPARE.md](commands/XCOM2-COMPARE.md) maps the first four ranked gaps and Lane 1 findings. No XCOM reference image was copied into the repository.

The 27 existing test configurations have **696 assertion failures after, versus 43 on the base**, with zero SCRIPT ERROR in both runs. Nine configurations pass after this change. The required all-existing-suites-pass done-check remains unmet.

`hud_phone.gd` was split into command-deck, icon, camera-art, backup-grid, readout, details and tag helpers to meet the 600-line cap (591 lines). Settings uses its existing full-screen page instead of stacking a second Controls form inside the battle card. Combat rules, campaign scripts, game.gd, camera scripts and art were not edited. No full gate, export, push or deployment was run.

## Remaining gaps

- Physical iPhone latency and gesture accuracy require device verification; headless geometry and desktop-rendered captures do not establish them.
- The existing-suite gate is **not green**. Many assertions require the former More menu, left action column, central equation card, or larger historical target sizes. The exact failures are retained in [LEGACY-ASSERTIONS.md](commands/LEGACY-ASSERTIONS.md), including checks that still need integration review. This lane cannot change those existing test files.
- Desktop at 1366×768 retains its existing soldier selector; its action bar now exposes every available action without More. The new direct squad strip is scoped to the phone/tablet HUD.
- Radio uses one line and truncates long communications; full narrative decisions remain in their bounded choice panel.
- Legacy coverage still flags shooter torso clearance, move-preview cover information, radio timing and typography/spacing. These require review beyond migrating retired-layout assertions.

## Integration notes

- [ ] Update obsolete assertions in existing HUD suites to the new command-grid/compact-aim contract; only new `w52_commands*` tests were leased here. See the exact before/after table in VALIDATION.md.
- [ ] Review shooter framing in the legacy aim fixture before changing `cam_combat.gd`; camera edits were outside this lease.
- [ ] Verify replacement move-preview cover cues, typography/spacing and radio-dismiss timing against the specific failures in LEGACY-ASSERTIONS.md.
- [ ] Fix the headless portrait fixture in `graphics_settings.gd` or shared existing test setup: an unbacked window narrower than 486 pixels is silently resized to 1366×768. New suites preserve portrait backing aspect and assert actual viewport orientation.
- [ ] Verify the fixed-corner End Turn and full battle route on a physical iPhone.
- [ ] Investigate renderer-resource teardown warnings shared by the baseline capture/test harnesses, outside this HUD lease.

Unrelated generated import sidecars were moved to `/tmp/_to_delete/tw-w52-commands-import-sidecars-20261205-120917`. The two original untracked task notes were preserved.
