# W48 B3 — props and ambient life

Temple Sweep now has a brazier, holocron shelves, stone benches, and fallen stone grouped on existing cover. Listening Post Interior has cargo crates and tool racks at its cover sites, with a muted holo pulse and steam. Sparse dust and embers move above the tactical outlines on touch Low, while the cyan selection and gold objective markers remain readable.

## Files changed

- `godot/scripts/w33c_theme_dressing.gd` — calls the W48 cover-site dresser.
- `godot/scripts/w23_lightfx_ambient.gd` — makes existing motes smaller and lifts them above selection rings.
- `godot/scripts/w48_props_clusters.gd` — chooses sites from objective and squad positions, then batches details inside real cover cells.
- `godot/scripts/w48_props_ambient.gd` — one built-in MultiMesh draw for bounded dust, embers, steam, and holo flicker.
- `godot/tests/w48_props_rules_test.gd`, `godot/tests/w48_props_capture.gd` — rule invariance and native Compatibility captures.
- `docs/w48/props/shots/*.jpg` — eight before/after captures, all below 1 MiB.

All new geometry is procedural. Added textures: 0 MiB. Added local lights: 0. The ambient pool uses at most six quads on Low and eight otherwise.

## Tests

| Suite | This lane | Clean main snapshot | Result |
|---|---:|---:|---|
| `w48_props_rules_test.gd` | 59 checks, 0 failures | N/A, new suite | Cover footprints, movement, cover HP, and fixed-point LOS unchanged; touch Low ambient advances. |
| `lightfx23_test.gd` | 20 checks, 0 failures | 20 checks, 0 failures | Existing Low ambient contract passes. |
| `graphics_test.gd` | 127 checks, 0 failures | 127 checks, 0 failures | Existing renderer coverage passes. |

Native Compatibility captures and these suites produced zero new `SCRIPT ERROR` lines. `git diff --check` passes.

## Performance counters

Godot `Performance` draw calls / primitives in a native Compatibility touch-layout capture. Primitives are predominantly triangles; these are not phone frame-rate measurements.

| Map and viewport | Before, clean main | After | Change |
|---|---:|---:|---:|
| Temple Sweep, 844×390 | 91 / 97,297 | 94 / 98,764 | +3 / +1,467 |
| Temple Sweep, 1180×830 | 107 / 101,004 | 110 / 102,471 | +3 / +1,467 |
| Listening Post Interior, 844×390 | 84 / 90,908 | 87 / 91,460 | +3 / +552 |
| Listening Post Interior, 1180×830 | 99 / 92,515 | 102 / 93,067 | +3 / +552 |

## Shots

| Map | 844×390 | 1180×830 |
|---|---|---|
| Temple before | [JPG](props/shots/before-temple_sweep-844x390.jpg) | [JPG](props/shots/before-temple_sweep-1180x830.jpg) |
| Temple after | [JPG](props/shots/after-temple_sweep-844x390.jpg) | [JPG](props/shots/after-temple_sweep-1180x830.jpg) |
| Dock before | [JPG](props/shots/before-web_listening_post_interior-844x390.jpg) | [JPG](props/shots/before-web_listening_post_interior-1180x830.jpg) |
| Dock after | [JPG](props/shots/after-web_listening_post_interior-844x390.jpg) | [JPG](props/shots/after-web_listening_post_interior-1180x830.jpg) |

## Integration notes and known gaps

- `godot/scripts/map_presentation.gd::weather()`: set `node.amount` to `mini(int(settings.n), 30)` when `preload("res://scripts/phone_layout.gd").touch_device()` is true, and delete the existing touch-device `node.visible = false` line. The current `graphics_settings.gd` Low particle multiplier is 0.2, so a capped source yields about six weather particles on phone Low instead of hiding all of them. B4 owns these files.
- This lane adds no extension dependency. B4 still owns the Web export and real-phone check; the current source's inactive Terrain3D/Effekseer packaging blocks a playable Web export in the W48 study.
- The checkout's `.git` directory is read only in this run. `git switch w48-props` failed while creating `.git/index.lock`, so this lane could not commit or push its changes.
