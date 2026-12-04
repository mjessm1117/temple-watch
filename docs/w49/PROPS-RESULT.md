# W49 props — outdoor sites and ambient life

Dantooine Crossroads now has a vaporator, supply crates, a cart, fence posts, and grass grouped on existing cover near the objective, deployment, and combat lanes. Frozen Watchpost has a sensor dish, heat lamp, supply crates, fuel drums, and ice chips at equivalent cover sites. Small pollen motes drift on Dantooine while snow falls and spindrift blows around the Watchpost work sites, including on touch Low.

## Files changed and added

- `godot/scripts/w48_props_clusters.gd` — dispatches the existing W48 cluster system to the two outdoor maps.
- `godot/scripts/w48_props_ambient.gd` — adds capped pollen, snowfall, and spindrift to its built-in MultiMesh path.
- `godot/scripts/w49_props_outdoor.gd` — selects sites from objective, squad, and lane data and batches the two prop families in real cover cells.
- `godot/tests/w49_props_rules_test.gd` — checks all path cells, cover, LOS, click collision, prop footprints, family coverage, and touch ambient caps.
- `godot/tests/w49_props_capture.gd` — captures both outdoor maps and the W48 regression maps in the touch layout.
- `docs/w49/PROPS-RESULT.md` — this report.
- `docs/w49/props/shots/before-web_dantooine_crossroads-844x390.jpg`
- `docs/w49/props/shots/before-web_dantooine_crossroads-1180x830.jpg`
- `docs/w49/props/shots/after-web_dantooine_crossroads-844x390.jpg`
- `docs/w49/props/shots/after-web_dantooine_crossroads-1180x830.jpg`
- `docs/w49/props/shots/before-web_frozen_watchpost-844x390.jpg`
- `docs/w49/props/shots/before-web_frozen_watchpost-1180x830.jpg`
- `docs/w49/props/shots/after-web_frozen_watchpost-844x390.jpg`
- `docs/w49/props/shots/after-web_frozen_watchpost-1180x830.jpg`
- `docs/w49/props/shots/before-temple_sweep-844x390.jpg`
- `docs/w49/props/shots/before-temple_sweep-1180x830.jpg`
- `docs/w49/props/shots/after-temple_sweep-844x390.jpg`
- `docs/w49/props/shots/after-temple_sweep-1180x830.jpg`
- `docs/w49/props/shots/before-web_listening_post_interior-844x390.jpg`
- `docs/w49/props/shots/before-web_listening_post_interior-1180x830.jpg`
- `docs/w49/props/shots/after-web_listening_post_interior-844x390.jpg`
- `docs/w49/props/shots/after-web_listening_post_interior-1180x830.jpg`

Geometry and FX are procedural. New textures: 0 MiB. Added local lights: 0. Every shot is below 1 MiB.

## Tests

| Suite | This lane | Clean HEAD | Result |
|---|---:|---:|---|
| `w49_props_rules_test.gd` | 61 checks, 0 failures | N/A, new suite | All outdoor rules and click safety checks pass; touch Low and the 30-instance upper cap pass. |
| `w48_props_rules_test.gd` | 39 checks, 2 failures | 39 checks, 2 failures | Identical pre-existing failure: its prop-count filter skips scenery records, then asserts that props exist. |
| `mapart33_test.gd` | 664 checks, 0 failures | 664 checks, 0 failures | All 64 maps pass. |

Native Compatibility captures and scoped suites produced zero `SCRIPT ERROR` lines. `git diff --check` passes.

## Performance counters

Godot `Performance` draw calls / primitives in native Compatibility touch-layout captures. These are not phone frame-rate results.

| Map and viewport | Before, clean HEAD | After | Change |
|---|---:|---:|---:|
| Dantooine, 844×390 | 82 / 88,249 | 86 / 90,484 | +4 / +2,235 |
| Dantooine, 1180×830 | 99 / 89,860 | 103 / 92,095 | +4 / +2,235 |
| Frozen Watchpost, 844×390 | 84 / 84,301 | 89 / 85,072 | +5 / +771 |
| Frozen Watchpost, 1180×830 | 101 / 85,912 | 106 / 86,683 | +5 / +771 |
| Temple Sweep, 844×390 | 98 / 100,980 | 98 / 100,980 | 0 / 0 |
| Temple Sweep, 1180×830 | 114 / 104,687 | 114 / 104,687 | 0 / 0 |
| Listening Post, 844×390 | 89 / 96,472 | 89 / 96,472 | 0 / 0 |
| Listening Post, 1180×830 | 104 / 98,079 | 104 / 98,079 | 0 / 0 |

## Shots

| Map | 844×390 | 1180×830 |
|---|---|---|
| Dantooine before | [JPG](props/shots/before-web_dantooine_crossroads-844x390.jpg) | [JPG](props/shots/before-web_dantooine_crossroads-1180x830.jpg) |
| Dantooine after | [JPG](props/shots/after-web_dantooine_crossroads-844x390.jpg) | [JPG](props/shots/after-web_dantooine_crossroads-1180x830.jpg) |
| Frozen Watchpost before | [JPG](props/shots/before-web_frozen_watchpost-844x390.jpg) | [JPG](props/shots/before-web_frozen_watchpost-1180x830.jpg) |
| Frozen Watchpost after | [JPG](props/shots/after-web_frozen_watchpost-844x390.jpg) | [JPG](props/shots/after-web_frozen_watchpost-1180x830.jpg) |
| Temple before | [JPG](props/shots/before-temple_sweep-844x390.jpg) | [JPG](props/shots/before-temple_sweep-1180x830.jpg) |
| Temple after | [JPG](props/shots/after-temple_sweep-844x390.jpg) | [JPG](props/shots/after-temple_sweep-1180x830.jpg) |
| Listening Post before | [JPG](props/shots/before-web_listening_post_interior-844x390.jpg) | [JPG](props/shots/before-web_listening_post_interior-1180x830.jpg) |
| Listening Post after | [JPG](props/shots/after-web_listening_post_interior-844x390.jpg) | [JPG](props/shots/after-web_listening_post_interior-1180x830.jpg) |

## Integration notes and known gaps

- `godot/scripts/map_presentation.gd::weather()` still sets `node.visible = false` on touch devices. In the integration lane, replace that line with a touch cap of `node.amount = mini(int(settings.n), 30)` so the existing global weather emitter becomes visible at its Low multiplier. This lane's independent, built-in ambient pool is already visible on touch Low and uses at most 18 quads there or 30 otherwise.
- Native Compatibility captures verify visual placement and counters; real-device performance and Web weather integration remain for the integration lane.
- This run's `.git` directory is read only. `git switch w49-props` failed while creating `.git/index.lock`, so these finished files could not be committed or pushed here.
