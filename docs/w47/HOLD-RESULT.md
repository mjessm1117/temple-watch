# W47: Temple outer gate HOLD result

## Cause and intent

HOLD counts six completed enemy phases while the gate zone is secure: on the first mission it pauses when at least two hostiles in the zone outnumber nearby allies, while gate HP and squad survival are separate loss checks. `rules12_actions.gd` sent every attacker straight to the gate even with five defenders covering it, so the gate reached zero HP on turn 4 before six holds were possible. Attackers now fight the squad when it covers the zone and attack the gate when it is uncovered, allowing six secure phases to win while a contested phase still pauses the counter.

## Changes

- `godot/scripts/rules12_actions.gd`: make objective attackers use normal squad-targeting AI when the hold zone is covered.
- `godot/tests/w47_hold_test.gd`: play the first campaign mission through six actual enemy turns, read HOLD and gate HP after each turn, verify the 6/6 win, and verify a contested turn stays at 0/6. The six-turn fixture gives defenders extra HP to isolate objective targeting from squad casualties.
- `docs/w47/HOLD-RESULT.md`: this record.

## Counter by completed enemy turn

The unchanged main run with the default deployment and no player actions reproduced the reported `1/6, 1/6, 1/6, 1/6` sequence; gate HP was `30, 24, 12, 0` after turns 1–4. The controlled test places all five defenders in passable gate-zone tiles so the hold condition is met; unchanged main failed that test with six assertions.

| Turn | Unchanged main, defended gate | Fixed, defended gate |
|---:|---|---|
| 1 | 1/6, 30 HP | 1/6, 30 HP |
| 2 | 2/6, 24 HP | 2/6, 30 HP |
| 3 | 3/6, 12 HP | 3/6, 30 HP |
| 4 | 3/6, 0 HP, loss | 4/6, 30 HP |
| 5 | Already lost | 5/6, 30 HP |
| 6 | Already lost | 6/6, 30 HP, win |

The contested fixture remains at `0/6` after its first enemy phase. The normal campaign bot won 18/20 opening gate runs after the fix.

## Gate

Headless import: exit 0, zero script errors, zero parse errors, zero Godot errors. Suites ran as `godot --headless -s tests/<suite>.gd` from the Godot project, using the local Godot 4.7.2 binary.

| Suite | Checks | Failures | Result |
|---|---:|---:|---|
| `w47_hold_test` | 26 | 0 | Pass |
| `rules12_test` | 616 | 0 | Pass |
| `battle12_test` | 22 | 0 | Pass |
| `missions_test` | 454 | 0 | Pass |
| `opening27_test` | 254 | 0 | Pass |
| `w38mission_test` | 166 | 0 | Pass |
| `gate26_pacing_test` | 14 | 0 | Pass |
| `balance29_test` | 21 | 0 | Pass |
| `phone17_test` | 846 | 6 | Same as unchanged main rerun: 846/6 |
| `w40_hud_test` | 1227 | 28 | Same as unchanged main rerun: 1227/28 |

Eight suites passed; two have the same failure counts as unchanged main in this workspace. `git diff --check` passed. The supplied playtest log and numbered shots were absent from `/home/jess/projects/tw-logs/w46/playtest/` in this workspace; the reported turn sequence was reproduced headlessly.
