# Focused battle HUD validation

Base: `ea0fa0e4`. Required `godot --headless --import` completed before suites. The baseline runs in a detached pristine checkout. Tests are serial, with isolated user data; no full project gate was run. `logs/suites.txt` records exact existing-suite arguments. New W52 acceptance suites are recorded below and in COMMANDS-RESULT.md. Legacy portrait fixtures can be coerced to a desktop backing size by existing headless graphics initialization; the new W52 suites explicitly verify actual viewport aspect ratio and scale touch targets to visible pixels.

Existing coverage includes every suite directly referencing a leased filename plus battle12, battle13, d30, w38bar, w42_numbers, tap16, and menus25 behavior coverage. `decision22_test` runs landscape and portrait as in the project runner.

| Existing suite / configuration | Base failures | After failures | Base script errors | After script errors | Base exit | After exit |
|---|---:|---:|---:|---:|---:|---:|
| battle12_test | 0 | 1 | 0 | 0 | 0 | 1 |
| battle13_test | 0 | 10 | 0 | 0 | 0 | 1 |
| battle19_test | 0 | 23 | 0 | 0 | 0 | 1 |
| d30_test | 0 | 6 | 0 | 0 | 0 | 1 |
| decision22_test | 0 | 11 | 0 | 0 | 0 | 1 |
| decision22_test-portrait | 0 | 4 | 0 | 0 | 0 | 1 |
| e31_test | 0 | 0 | 0 | 0 | 0 | 0 |
| hud18_test | 0 | 0 | 0 | 0 | 0 | 0 |
| hud24_test | 0 | 3 | 0 | 0 | 0 | 1 |
| phone26_hud_test | 0 | 68 | 0 | 0 | 0 | 68 |
| phone29_test | 0 | 8 | 0 | 0 | 0 | 1 |
| phoneaim31_test | 0 | 0 | 0 | 0 | 0 | 0 |
| phonehud28_test | 1 | 1 | 0 | 0 | 1 | 1 |
| phoneui18_test | 0 | 20 | 0 | 0 | 0 | 1 |
| story14_test | 0 | 0 | 0 | 0 | 0 | 0 |
| story29_test | 0 | 0 | 0 | 0 | 0 | 0 |
| storydelivery22_test | 0 | 1 | 0 | 0 | 0 | 1 |
| w34a_actionbar_test | 0 | 267 | 0 | 0 | 0 | 11 |
| w38bar_test | 0 | 13 | 0 | 0 | 0 | 1 |
| w38hit_test | 0 | 0 | 0 | 0 | 0 | 0 |
| w40_hud_test | 0 | 143 | 0 | 0 | 0 | 1 |
| w41_battle_test | 0 | 31 | 0 | 0 | 0 | 1 |
| w42_numbers_test | 0 | 0 | 0 | 0 | 0 | 0 |
| w42_text_test | 0 | 6 | 0 | 0 | 0 | 1 |
| w50_fps_test | 0 | 0 | 0 | 0 | 0 | 0 |
| tap16_test | 42 | 80 | 0 | 0 | 1 | 1 |
| menus25_test | 0 | 0 | 0 | 0 | 0 | 0 |

Raw logs retain assertion descriptions and engine output. Baseline capture produced all four images with zero capture failures and zero `SCRIPT ERROR`; renderer-resource teardown warnings/errors exist on the baseline fixture. These screenshots measure desktop Compatibility rendering at phone viewport sizes, not iPhone hardware performance.

## New W52 acceptance suites

| Suite | Checks | Failures | SCRIPT ERROR |
|---|---:|---:|---:|
| [w52_commands_aim_test](logs/w52_commands_aim_test.log) | 756 | 0 | 0 |
| [w52_commands_backup_test](logs/w52_commands_backup_test.log) | 180 | 0 | 0 |
| [w52_commands_details_test](logs/w52_commands_details_test.log) | 390 | 0 | 0 |
| [w52_commands_overlays_test](logs/w52_commands_overlays_test.log) | 82 | 0 | 0 |
| [w52_commands_roster_test](logs/w52_commands_roster_test.log) | 19284 | 0 | 0 |
| [w52_commands_test](logs/w52_commands_test.log) | 3810 | 0 | 0 |

## Captured visible controls (actual pixels)

Geometry is converted from logical viewport units to saved-image pixels. These captures use a 1.2 content scale: the baseline aim arrows measure 44.4×48 visible pixels here, so this capture configuration does not reproduce the earlier audit’s reported 37×40 target size. The new acceptance suites enforce the visible 44px minimum across viewport scales, including actual portrait. Turn-start preserves the deployed selection and initial radio; other states use a staged legal shooter/target fixture.

| Capture | Buttons in visible tree | Clipped | Below 44px visible size |
|---|---:|---:|---:|
| before turn-start 844x390 | 14 | 0 | 0 |
| before all-commands 844x390 | 20 | 3 | 3 |
| before aim 844x390 | 10 | 0 | 0 |
| before end-turn 844x390 | 13 | 0 | 0 |
| after turn-start 844x390 | 30 | 0 | 0 |
| after all-commands 844x390 | 31 | 0 | 0 |
| after aim 844x390 | 16 | 0 | 0 |
| after end-turn 844x390 | 11 | 0 | 0 |
| after turn-start 390x844 | 30 | 0 | 0 |
| after aim 390x844 | 16 | 0 | 0 |

All six after-capture runs also assert the objective is visible and contained by the header background, and that the saved texture has the requested dimensions. Per-suite logs and `before-summary.json` / `after-summary.json` are authoritative; superseded intermediate runner logs are kept outside the repository.
