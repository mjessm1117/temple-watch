# W52 — fixed soldier screen

## What changes for the player

- Gear, Team and Skill keep the same soldier, identity/stats header, gear summary and tab controls visible. Header arrows change soldiers without changing the current tab.
- Selecting equipment immediately shows inline choices with an effect, stat delta and price/lock reason. Extra slots/options use page buttons; purchases still require confirmation.
- Skills use fixed rank pages with short visible effects and a pinned full description, cost/cooldown and prerequisites. Team shows paged teammates, readiness and bonds. Nothing scrolls in the tested soldier views.

## Validation

Used `/home/jess/projects/.tools/godot/godot` (4.7.2). Headless import ran before changes and after new scripts were added; both completed with zero SCRIPT ERROR. Actual before/after captures use Xvfb and Compatibility rendering at 844×390, with a disposable campaign save.

| New suite | Checks | Failures | SCRIPT ERROR |
| --- | ---: | ---: | ---: |
| `w52_soldier_frame_test.gd` | 2,979 | 0 | 0 |
| `w52_soldier_gear_test.gd` | 106,756 | 0 | 0 |
| `w52_soldier_skills_test.gd` | 38,922 | 0 | 0 |
| Total | 148,657 | 0 | 0 |

The live-screen suite tests Gear, Team and Skill at **844×390 and 1334×750**, identical persistent rectangles, viewport containment, disabled non-overflowing inventory containers, all skill pages, full text, inline utility options, purchase preview, team paging and previous/next soldier navigation. Minimum measured visible text contrast: **6.06:1**. Targets are at least 44px; text is at least 13px.

The gear sweep covers all 15 classes, every slot/option page, equipped/locked states, text containment, contrast, and preview/cancel/exact-once purchase. The skill sweep covers all 15 classes and retained veteran choices, full descriptions including expanded rules, costs/limits, label overlap, inspection without spending and selection persistence after rebuild.

All 12 existing matching suites passed on the unchanged baseline: **6,285 checks, 0 failures, 0 SCRIPT ERROR**. Their final comparison follows below.

| Existing suite | Before checks / failures | After checks / failures | Final SCRIPT ERROR |
| --- | ---: | ---: | ---: |
| `loadout20_test.gd` | 447 / 0 | 447 / 9 | 0 |
| `loadout_test.gd` | 76 / 0 | 76 / 0 | 0 |
| `skills_test.gd` | 146 / 0 | 146 / 0 | 0 |
| `w40_backup_test.gd` | 1,121 / 0 | 1,121 / 0 | 0 |
| `w40_camera_test.gd` | 32 / 0 | 32 / 0 | 0 |
| `w40_frame_test.gd` | 57 / 0 | 57 / 0 | 0 |
| `w40_hud_test.gd` | 1,220 / 0 | 1,220 / 0 | 0 |
| `w40_loadout_test.gd` | 75 / 0 | 75 / 10 | 0 |
| `w40_research_tree_test.gd` | 243 / 0 | 243 / 0 | 0 |
| `w40_skill_tree_test.gd` | 606 / 0 | 606 / 0 | 0 |
| `w41_loadout_test.gd` | 510 / 0 | 507 / 222 | 0 |
| `w41_skills_test.gd` | 1,752 / 0 | 1,752 / 0 | 0 |

Nine existing suites pass unchanged. The three failing legacy suites total **241 failed assertions** and assert the replaced UI contract: scrolling inventory, 52px targets, the focused DEPLOY button, old header/stat labels, old portrait geometry and the removed Review options step. Their transaction checks (preview/cancel/equip/credit changes) still pass. The five integration observations printed by `w40_skill_tree_test.gd` are identical before and after. Final results exclude superseded intermediate runs; script/API issues found during development were fixed.

## Evidence and implementation

- [Before/after screenshots and XCOM 2 comparison](soldier/XCOM2-COMPARE.md).
- The global menu zoom is neutralized only while the soldier inspector is active so its own 13px/44px geometry uses the full phone workspace; the prior scale is restored on exit.
- Gear transaction dispatch moves into `squad_gear.gd`. `squad.gd` is below 600 lines; every changed/new script and test is below 600 lines.
- No game assets were added. Screenshot PNGs live outside Godot's `res://` tree and have no Godot import sidecars. No private reference images were copied or committed.
- W51-owned files and battle scripts were not changed. Existing unrelated untracked task/import artifacts are left uncommitted.

## Remaining gaps

- Rank pages show one rank of choices at a time, as permitted by the phone fallback. The entire tree is not visible simultaneously.
- Cinematic armory lighting, model animation and equipment art remain unchanged.
- Acceptance is for landscape at the two requested sizes. The previous portrait layout and its legacy assertions are not preserved by this landscape frame.
- The old layout-specific suites still need their assertions updated to the new contract; the all-legacy-tests-green done-check is not met. These are new incompatibilities with passing baseline tests, not pre-existing failures.

## Integration notes

- [ ] Update `godot/tests/loadout20_test.gd` to assert the shared soldier header and fixed frame instead of the old global header, focused DEPLOY button and separate right-side drawer geometry.
- [ ] Update `godot/tests/w40_loadout_test.gd` to inspect the visible fixed gear summary/options and the new confirmation footer rather than hidden legacy cards and portrait geometry.
- [ ] Update `godot/tests/w41_loadout_test.gd` to require no scrolling, 44px minimum targets, the new header/stat/tab rectangles and fixed option pages. It currently explicitly requires the last inventory card to scroll into view, which contradicts W52.

These test files are outside the lease and were not edited. No changes to W51 or battle integration are required.
