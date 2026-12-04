# W48 B1 — architecture and backdrop

## Player view

Temple terraces now have cut wall faces and ledge profiles that make the raised zones read as built rooms. Listening Post full-cover runs form taller broken wall silhouettes, while half cover stays at waist height. Panning toward the room zones reveals door frames, roof lines, and layered skirts beyond the board edge.

## Files changed

- `godot/scripts/map_art_geometry.gd`, `godot/scripts/map_art_edges.gd`, `godot/scripts/w48_architecture.gd`
- `godot/tests/w48_arch_rules_test.gd`, `godot/tests/w48_arch_capture.gd`
- `docs/w48/arch/shots/` (matched before/after views), this result file

The kit calls the existing `graphics_batch.gd` `put` path, so its boxes and low-poly profiles share materials and MultiMesh buckets. All pieces are procedural; no textures, local lights, collision, pathing, cover values, or LOS data were added or changed.

## Scoped tests

Clean main was `origin/main` at `9b775d1b`, unpacked into `/tmp/w48arch-main`; the same Godot 4.7.2 Compatibility commands ran there. The new suite's four main failures are the expected assertions for architecture that main does not contain. Its rule-state and no-collision assertions pass on main.

| Suite | This branch | Clean main |
|---|---:|---:|
| `w48_arch_rules_test.gd` | 10 checks, 0 failures | 10 checks, 4 expected art-absence failures |
| `map_art_test.gd` | 194,367 checks, 0 failures | 189,833 checks, 0 failures |
| `mapart33_test.gd` | 656 checks, 0 failures | 652 checks, 0 failures |
| `side26_readability_test.gd` | 9 checks, 0 failures | 9 checks, 0 failures |
| `terrain23_test.gd` | 22 checks, 0 failures | 22 checks, 0 failures |

No new `SCRIPT ERROR` lines in these suite runs. `git diff --check` passed.

## Native Compatibility counters

Godot `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` / `RENDER_TOTAL_PRIMITIVES_IN_FRAME`, including the battle HUD and units. These are single native Xvfb frames with forced touch layout, not phone performance measurements.

| View | 844×390 before → after | 1180×830 before → after |
|---|---:|---:|
| Temple squad | 93 / 98,539 → 97 / 100,795 | 107 / 100,116 → 111 / 102,372 |
| Listening Post squad | 92 / 85,066 → 93 / 90,014 | 101 / 83,569 → 102 / 88,517 |
| Temple room pan | 93 / 97,301 → 96 / 99,461 | 106 / 100,970 → 109 / 103,130 |
| Listening Post room pan | 72 / 74,347 → 73 / 79,295 | 80 / 66,066 → 81 / 71,014 |

Largest increment: +4 draws and +4,948 rendered primitives, below the +40 / +40,000 lane budget. Added texture memory: 0; added local lights: 0.

## Shots

All files are under 1 MB. Each pair uses the same camera and touch HUD; 1180×830 files are JPEG to meet the size limit.

| Map and framing | 844×390 | 1180×830 |
|---|---|---|
| Temple squad | [before](arch/shots/before-temple-844x390.png) · [after](arch/shots/after-temple-844x390.png) | [before](arch/shots/before-temple-1180x830.jpg) · [after](arch/shots/after-temple-1180x830.jpg) |
| Listening Post squad | [before](arch/shots/before-dock-844x390.png) · [after](arch/shots/after-dock-844x390.png) | [before](arch/shots/before-dock-1180x830.jpg) · [after](arch/shots/after-dock-1180x830.jpg) |
| Temple room pan | [before](arch/shots/before-temple-room-844x390.png) · [after](arch/shots/after-temple-room-844x390.png) | [before](arch/shots/before-temple-room-1180x830.jpg) · [after](arch/shots/after-temple-room-1180x830.jpg) |
| Listening Post room pan | [before](arch/shots/before-dock-room-844x390.png) · [after](arch/shots/after-dock-room-844x390.png) | [before](arch/shots/before-dock-room-1180x830.jpg) · [after](arch/shots/after-dock-room-1180x830.jpg) |

## Integration notes and remaining gap

- `godot/scripts/game.gd::_ready` centers the phone camera on the squad, then defers `cam.frame_selected_safe29`. The Listening Post squad starts on an open apron, so its first 844×390 view still reads as open even though the room-pan view shows the new walls. B4 should test a map-specific opening frame that includes some of row 19's existing full-cover room wall while keeping the squad and cyan/gold markers visible; the deferred selected framing must honor that choice. This file is outside B1's lease.
- The off-board roof and door layers appear during panning and in wider frames; most lie beyond the first phone frame. No map rows or cover placements were changed to bring them closer.
- Web export and real-device graphics measurements belong to the integration lane.
