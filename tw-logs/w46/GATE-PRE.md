# W46-pre gate — 2026-12-04

Base: `main` at `9edf349` (W45). Work branch: `w46/screen-fix`.

## Source and fixes

The named worktree, source branch `test/tw-screen-pass-20261201`, and five commit objects were absent locally and from `origin`; cherry-picking and the original audit/before shots were unavailable. The useful screen fixes were applied directly to W45. The named `/home/jess/projects/tw-logs/w45/GATE.md` was also absent, so failed suites were rerun against a temporary untouched `9edf349` worktree.

- END TURN spacer: landed in `hud_controls.gd`; exactly one `end_turn_spacer` declaration.
- Stats: landed at 15px in `hud_night1.gd`; `hud_night1_test.gd` verifies it.
- BOND: landed conditional display in the night stats row and selected unit text; empty values are hidden.
- Settings: landed on desktop, tablet, and phone menu buttons. The bundled font lacks U+2699, so the visible gear is a small vector icon; tooltip is `⚙ Settings`.
- Galaxy: landed title `GALAXY COMMAND`.
- Throttle commit `c73b98c`: skipped because the object is unavailable and W45 already has a two-worker cap in `tools/run_balance_shards.sh`; this gate ran sequentially through `throttled.sh` with `THROTTLED_MAX_WORKERS=2`.

## Import, tests, export

- `godot --headless --import`: exit 0, 0 script errors, 0 parse errors on clean repeat.
- Focused gate: 54 matching/named invocations, 45 passed, 8 assertion-failing suites plus 1 non-test capture helper. 9,461 checks, 25 assertion failures; **0 new failures**. Every invocation reached completion.
- W45 baseline reruns: all nine nonpassing invocations had identical exit codes and identical pass/fail counts.
- After the settings icon refinement, `menus21_test`, `menus25_test`, `menu32_test`, `home_ui_test`, `w43_tablet_test`, and `w44_people_test` all passed again with 0 failures.
- Web export: `tools/web/export_web.sh` with `XDG_DATA_HOME` unset, exit 0. Official Godot 4.7.2 Web templates were installed in the runner because they were initially missing.

| Suite | Exit | Checks | Failures | W45 comparison |
|---|---:|---:|---:|---|
| `battle12_test` | 0 | 22 | 0 | pass |
| `battle13_test` | 1 | 86 | 4 | same as W45 |
| `battle14_test` | 1 | 214 | 4 | same as W45 |
| `battle19_test` | 0 | 157 | 0 | pass |
| `battle29_test` | 0 | 54 | 0 | pass |
| `cam16_test` | 1 | 24 | 5 | same as W45 |
| `camera20_test` | 0 | 53 | 0 | pass |
| `camgest24_test` | 0 | 44 | 0 | pass |
| `cine15_test` | 1 | 19 | 5 | same as W45 |
| `command24_test` | 0 | 32 | 0 | pass |
| `d30_test` | 0 | 69 | 0 | pass |
| `decision22_test` | 0 | 61 | 0 | pass |
| `e31_test` | 0 | 16 | 0 | pass |
| `feelcam24_test` | 0 | 23 | 0 | pass |
| `home_ui_test` | 0 | 162 | 0 | pass |
| `hud18_test` | 0 | 72 | 0 | pass |
| `hud24_test` | 0 | 369 | 0 | pass |
| `hud_night1_test` | 0 | 357 | 0 | pass |
| `impact22_test` | 1 | 51 | 3 | same as W45 |
| `impact24_test` | 1 | 36 | 1 | same as W45 |
| `impact27_test` | 0 | 34 | 0 | pass |
| `menus21_test` | 0 | 38 | 0 | pass |
| `menus25_test` | 0 | 37 | 0 | pass |
| `mobile_web1_test` | 1 | 46 | 1 | same as W45 |
| `phone17_test` | 0 | 846 | 0 | pass |
| `phone26_hud_test` | 0 | 2929 | 0 | pass |
| `phone27_test` | 0 | 261 | 0 | pass |
| `phone29_test` | 0 | 63 | 0 | pass |
| `phoneaim31_test` | 0 | 44 | 0 | pass |
| `phonemove28_test` | 0 | 36 | 0 | pass |
| `phoneui18_test` | 0 | 477 | 0 | pass |
| `preview26_test` | 0 | 11 | 0 | pass |
| `readability33_test` | 0 | 57 | 0 | pass |
| `scroll16_test` | 0 | 11 | 0 | pass |
| `story29_test` | 0 | 126 | 0 | pass |
| `tactics27_test` | 0 | 21 | 0 | pass |
| `tap16_test` | 1 | 171 | 2 | same as W45 |
| `uiart23_test` | 0 | 31 | 0 | pass |
| `w16_battle_capture` | 2 | ? | ? | same as W45 |
| `w34a_actionbar_test` | 0 | 136 | 0 | pass |
| `w36_hud_test` | 0 | 17 | 0 | pass |
| `w36_route_test` | 0 | 21 | 0 | pass |
| `w36_turn_test` | 0 | 12 | 0 | pass |
| `w37_identity_test` | 0 | 19 | 0 | pass |
| `w38bar_test` | 0 | 75 | 0 | pass |
| `w38hit_test` | 0 | 106 | 0 | pass |
| `w39_readout_test` | 0 | 225 | 0 | pass |
| `w40_hud_test` | 0 | 1221 | 0 | pass |
| `w41_battle_test` | 0 | 294 | 0 | pass |
| `w42_numbers_test` | 0 | 20 | 0 | pass |
| `w42_preview_test` | 0 | 38 | 0 | pass |
| `w42_text_test` | 0 | 77 | 0 | pass |
| `w43_tablet_test` | 0 | 12 | 0 | pass |
| `w44_people_test` | 0 | 28 | 0 | pass |

## After screenshots

WebKit iPhone emulation with touch, 844×390 and 956×440. Menu, Settings, and battle use the normal exported pack. Temple and Galaxy use Web exports of the same source with only `run/main_scene` set to that screen; the Temple story card was advanced in the browser to reveal the W45 home layout.

- 844x390: [Temple home](shots/844x390-temple-home.png), [Battle HUD / END TURN](shots/844x390-battle-hud.png), [Galaxy](shots/844x390-galaxy.png), [Settings button](shots/844x390-settings-button.png), [Settings screen](shots/844x390-settings-screen.png).
- 956x440: [Temple home](shots/956x440-temple-home.png), [Battle HUD / END TURN](shots/956x440-battle-hud.png), [Galaxy](shots/956x440-galaxy.png), [Settings button](shots/956x440-settings-button.png), [Settings screen](shots/956x440-settings-screen.png).
- Combined sheet: [w46-pre-sheet.jpg](shots/w46-pre-sheet.jpg).

No new test failures. Release permitted by the specified regression rule.
