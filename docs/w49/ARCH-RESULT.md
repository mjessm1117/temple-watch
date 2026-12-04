# W49 architecture — outdoor landform and cover

## Player view

Dantooine's board edge now runs into low rolling ground, rock outcrops, broken stone walls, a farmstead remnant, and fence lines. Frozen Watchpost has snow drifts and ice ridges beyond the board, with a watch bunker wall and broken comms mast. Full cover has a high crowned profile while half cover stays broad and low on both maps.

## Files changed and added

- `godot/scripts/map_art_edges.gd`
- `godot/scripts/w48_architecture.gd`, `godot/scripts/w48_architecture.gd.uid`
- `godot/scripts/w49_landform.gd`, `godot/scripts/w49_landform.gd.uid`
- `godot/tests/w49_arch_rules_test.gd`, `godot/tests/w49_arch_rules_test.gd.uid`
- `godot/tests/w49_arch_capture.gd`, `godot/tests/w49_arch_capture.gd.uid`
- `docs/w49/ARCH-RESULT.md`
- `docs/w49/arch/shots/before-plains-844x390.png`, `docs/w49/arch/shots/before-plains-1180x830.jpg`, `docs/w49/arch/shots/after-plains-844x390.png`, `docs/w49/arch/shots/after-plains-1180x830.jpg`
- `docs/w49/arch/shots/before-snow-844x390.png`, `docs/w49/arch/shots/before-snow-1180x830.jpg`, `docs/w49/arch/shots/after-snow-844x390.png`, `docs/w49/arch/shots/after-snow-1180x830.jpg`
- `docs/w49/arch/shots/before-temple-844x390.png`, `docs/w49/arch/shots/before-temple-1180x830.jpg`, `docs/w49/arch/shots/after-temple-844x390.png`, `docs/w49/arch/shots/after-temple-1180x830.jpg`
- `docs/w49/arch/shots/before-dock-844x390.png`, `docs/w49/arch/shots/before-dock-1180x830.jpg`, `docs/w49/arch/shots/after-dock-844x390.png`, `docs/w49/arch/shots/after-dock-1180x830.jpg`
- `docs/w49/arch/shots/after-plains-landscape-844x390.png`, `docs/w49/arch/shots/after-plains-landscape-1180x830.jpg`, `docs/w49/arch/shots/after-snow-landscape-844x390.png`, `docs/w49/arch/shots/after-snow-landscape-1180x830.jpg`

## Scoped tests

Clean base was `fc20268a`, unpacked from `HEAD` into `/tmp/w49arch-main`. Both checkouts used Godot 4.7.2. The W49 test's four base failures are expected missing-art assertions; its tactical-state and collision assertions pass on base. `map_art_test.gd` has the same 66 pre-existing failures on both checkouts, all from W48 Temple and dock work-site scenery bounds. No new `SCRIPT ERROR` lines appeared. `git diff --check` passed.

| Suite | W49 branch | Clean base |
|---|---:|---:|
| `w49_arch_rules_test.gd` | 12 checks, 0 failures | 12 checks, 4 expected art-absence failures |
| `w48_arch_rules_test.gd` | 10, 0 | 10, 0 |
| `map_art_test.gd` | 198,935, 66 pre-existing | 195,411, 66 pre-existing |
| `mapart33_test.gd` | 669, 0 | 664, 0 |
| `side26_readability_test.gd` | 9, 0 | 9, 0 |
| `terrain23_test.gd` | 22, 0 | 22, 0 |

## Native Compatibility counters

Godot `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` / `RENDER_TOTAL_PRIMITIVES_IN_FRAME`, with battle HUD and units. These are individual native Xvfb frames, not phone frame-rate measurements. The largest measured increase is +4 draws and +7,016 rendered primitives, within the +40 / +40,000 budget. Added texture memory: 0; added local lights: 0.

| Squad view | 844×390 before → after | 1180×830 before → after |
|---|---:|---:|
| Dantooine | 91 / 89,048 → 88 / 92,992 | 100 / 87,551 → 101 / 94,567 |
| Frozen Watchpost | 87 / 80,300 → 88 / 83,916 | 100 / 81,875 → 101 / 85,491 |
| Temple regression | 100 / 102,237 → 104 / 104,543 | 114 / 103,814 → 114 / 103,814 |
| Listening Post regression | 92 / 87,476 → 92 / 87,476 | 104 / 89,049 → 104 / 89,049 |

## Shots

All files are under 1 MB. The 844×390 shots use PNG; the 1180×830 shots use JPEG. The squad framing is identical before and after. The extra landscape views show the rear structures and ridges from an off-board-facing camera.

| Map | 844×390 | 1180×830 |
|---|---|---|
| Dantooine squad | [before](arch/shots/before-plains-844x390.png) · [after](arch/shots/after-plains-844x390.png) | [before](arch/shots/before-plains-1180x830.jpg) · [after](arch/shots/after-plains-1180x830.jpg) |
| Frozen Watchpost squad | [before](arch/shots/before-snow-844x390.png) · [after](arch/shots/after-snow-844x390.png) | [before](arch/shots/before-snow-1180x830.jpg) · [after](arch/shots/after-snow-1180x830.jpg) |
| Temple squad | [before](arch/shots/before-temple-844x390.png) · [after](arch/shots/after-temple-844x390.png) | [before](arch/shots/before-temple-1180x830.jpg) · [after](arch/shots/after-temple-1180x830.jpg) |
| Listening Post squad | [before](arch/shots/before-dock-844x390.png) · [after](arch/shots/after-dock-844x390.png) | [before](arch/shots/before-dock-1180x830.jpg) · [after](arch/shots/after-dock-1180x830.jpg) |
| Dantooine landscape | [after](arch/shots/after-plains-landscape-844x390.png) | [after](arch/shots/after-plains-landscape-1180x830.jpg) |
| Frozen Watchpost landscape | [after](arch/shots/after-snow-landscape-844x390.png) | [after](arch/shots/after-snow-landscape-1180x830.jpg) |

## Integration notes and known gaps

- The W48 architecture hook now delegates plains and snow to `w49_landform.gd`. All new scenery records remain outside the rule grid; the existing cover record alone supplies each new cover silhouette. No collision, navigation, LOS, click-target, texture, or light changes were made.
- The opening 844×390 squad frame emphasizes the near edge. The farmstead, enclave wall, bunker, mast, and distant ridges appear when the camera pans toward the rear; the landscape captures show them.
- No integration-file edits are required. Web export and real-phone rendering remain for the integration lane.
- The checkout's `.git` directory is read-only in this sandbox. `git switch w49-arch` failed creating `.git/index.lock`, so these files are left in place for the launcher to commit and push. The full changed and added path list is above.
