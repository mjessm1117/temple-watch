# GATE PASSED

W47 focused gate on `main` at `dead523` (after cherry-picking `2412e22b` and `be317363` onto `1f9e4aed`). Godot 4.7.2 headless; both fresh worktrees were imported before testing.

| Suite | Checks | Failures | New failures |
| --- | ---: | ---: | ---: |
| `w47_endturn_test.gd` | 13 | 0 | 0 |
| `w47_hold_test.gd` | 26 | 0 | 0 |
| `phone29_test.gd` | 66 | 0 | 0 |
| `w38bar_test.gd` | 76 | 1 | 0 |
| `w40_hud_test.gd` | 1226 | 28 | 0 |
| **Total** | **1407** | **29** | **0** |

Baseline on unchanged `1f9e4aed`: `phone17_test.gd` 846 checks, 6 failures; `w40_hud_test.gd` 1227 checks, 28 failures; `w38bar_test.gd` 75 checks, 1 failure. The `w38bar` failure is the same `disabled auto-select preserves selection` assertion. All 28 `w40_hud` failure labels match the base run. The fixed suites have one additional `w38bar` check and one fewer `w40_hud` check. `git diff --check 1f9e4aed HEAD` passed.
