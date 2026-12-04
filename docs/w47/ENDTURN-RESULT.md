# W47 End Turn result

## Cause

The phone HUD cleared its armed state after four seconds, before the two failed confirms at eight seconds. Those taps reached End Turn but only armed it again, so the enemy phase did not start. While input was busy, the button could still appear enabled even though its handler ignored the tap.

## Fix

The arm stays active until a confirm tap, Cancel, a changed action or unit, or a phase change. The button is disabled during busy input and re-enables when input is ready. End Turn still requires two taps while a squad member has actions left.

## Files changed

| File | Change |
| --- | --- |
| `godot/scripts/w38bar_flow.gd` | Remove the clock timeout and disable End Turn during busy input. |
| `godot/tests/w47_endturn_test.gd` | New 844×390 touch regression suite: one confirm at 0.5, 3, and 9 seconds; busy button behavior. |
| `godot/tests/w38bar_test.gd` | Check persistent arm and explicit Cancel. |
| `godot/tests/w40_hud_test.gd` | Check one delayed confirm. |
| `godot/tests/phone29_test.gd` | Wait for the player-phase HUD refresh before testing the re-enabled button. |

## Gate

Test name: `w47_endturn_test.gd`. It failed on base at 9 seconds and during busy input (3 of 13 checks), then passed after the fix.

| Suite | Pass | Fail |
| --- | ---: | ---: |
| `w47_endturn_test.gd` | 13 | 0 |
| `hud24_test.gd` | 369 | 0 |
| `phone29_test.gd` | 66 | 0 |
| `w34a_actionbar_test.gd` | 136 | 0 |
| `w38bar_test.gd` | 76 | 0 |
| `w40_hud_test.gd` | 1220 | 0 |
| `w41_battle_test.gd` | 294 | 0 |
| **Total** | **2174** | **0** |

Godot headless import: base and fixed both exit 0 with 0 script or parse errors. `git diff --check`: pass.
