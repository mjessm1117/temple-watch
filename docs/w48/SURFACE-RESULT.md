# W48 B2 — Surface result

Temple Sweep now has varied sandstone slabs, darker risers, worn joints, and cooler recesses around its warm key. Listening Post Interior has a brighter blue work deck, readable cover faces, and a warm key with a cool fill. Units and actual cover tiles gain contact darkening on Low, while the cyan selection and gold objective cues remain visible at 844×390.

## Files changed

- `godot/assets/env/terrain.gdshader`, `stone.gdshader`: world-space broad tone, fine grime, joints, edge wear, separate riser and wall response, and base darkening. Plains and snow retain their W47 shading path.
- `godot/data/maps/themes.json`, `godot/scripts/gfx_theme_presets.gd`: Temple and dock surface colors, key, fill, ambient, exposure, and Low grade. Other biome presets and theme entries remain unchanged.
- `godot/scripts/env_art.gd`: shared atlas binding, one nonshadowing directional fill in Temple and dock on Low, stronger unit contact pool, one batched cover contact pool, and brighter objective rings.
- `godot/assets/env/w48/surface_marks.png` and its Godot import file: one procedural 256×256 RGBA atlas, 125 KiB source and about 0.33 MiB uncompressed with mips. Procedural asset; no third-party license.
- `godot/tests/w48_surface_rules_test.gd`, `w48_surface_capture.gd`: rules snapshot and reproducible Compatibility captures.
- `docs/w48/surface/**`: captures and focused run logs.

## Focused suites

All runs used Godot 4.7.2 and Compatibility. Main was a clean `9b775d1b` archive in `/tmp`, tested with the same renderer. The new suite has no main counterpart.

| Suite | Main | B2 |
|---|---:|---:|
| `w48_surface_rules_test` | — | 7 checks, 0 failures |
| `gfx13_test` | 30, 0 | 30, 0 |
| `gfx_night1_test` | 257, 0 | 257, 0 |
| `graphics_test` | 127, 0 | 127, 0 |
| `lightfx23_test` | 20, 0 | 20, 0 |
| `terrain23_test` | 22, 0 | 22, 0 |
| `readability33_test` | 57, 0 | 57, 0 |
| `map_art_test` | 189,833, 0 | 189,833, 0 |

The capture driver passed on both map families at both sizes; its assertions confirm the new atlas, both Low contact pools, the fill, and disabled key shadows. It uses real Xvfb window frames with forced touch layout. The rules test compares the full board and passability mask plus fixed LOS and cover samples before and after art construction, and confirms that the art adds no collision objects. Test and capture logs contain zero `SCRIPT ERROR` lines. Editor import has four pre-existing Terrain3D plugin `SCRIPT ERROR` lines here versus five on main; none point to B2 files. `git diff --check` passed.

## Godot Performance counters

Draws and triangles are single rendered Compatibility frames, including HUD and units. Full views reveal enemies; detail views keep the mission's concealed state to show the objective clearly. Counts are native host render work, not phone frame-rate measurements.

| View | Before draws / triangles | After draws / triangles |
|---|---:|---:|
| Temple 844×390 | 159 / 156,073 | 160 / 156,109 |
| Temple 1180×830 | 182 / 158,294 | 183 / 158,330 |
| Dock 844×390 | 227 / 176,919 | 229 / 177,029 |
| Dock 1180×830 | 213 / 183,768 | 214 / 183,846 |
| Temple detail 844×390 | 91 / 97,297 | 92 / 97,333 |
| Dock detail 844×390 | 87 / 82,753 | 88 / 82,831 |

The increment is at most two draws and 110 triangles in these matched views. The new fill is directional and casts no shadow; B2 adds no local light. The full-view totals exceed the study's fixed planning ceilings because this capture reveals additional enemies and uses a different camera. The matched detail pairs stay within those ceilings.

## Shots

- Temple: [844 before](surface/shots/before-temple_sweep-844x390.png) → [844 after](surface/shots/after-temple_sweep-844x390.png); [1180 before](surface/shots/before-temple_sweep-1180x830.jpg) → [1180 after](surface/shots/after-temple_sweep-1180x830.jpg).
- Dock: [844 before](surface/shots/before-web_listening_post_interior-844x390.png) → [844 after](surface/shots/after-web_listening_post_interior-844x390.png); [1180 before](surface/shots/before-web_listening_post_interior-1180x830.jpg) → [1180 after](surface/shots/after-web_listening_post_interior-1180x830.jpg).
- Clean 844×390 contrast checks: [Temple before](surface/shots/before-temple_sweep-detail-844x390.png) → [Temple after](surface/shots/after-temple_sweep-detail-844x390.png); [dock before](surface/shots/before-web_listening_post_interior-detail-844x390.png) → [dock after](surface/shots/after-web_listening_post_interior-detail-844x390.png). The Temple's selected guardian has a cyan ring near the squad, and the dock's selected guardian has a cyan ring below the gold-ringed terminal. Both gold objective headings remain legible over the surface. The dock cover silhouettes are visible in the after shot rather than merging into black.

All retained PNG and JPG shots are under 1 MiB.

## Integration notes and known gaps

- `godot/scripts/combat_scene.gd::_build_terrain()`: after a terrain revision rebuild, run the B2 atlas binding and cover-contact rebuild on Low as well as initial construction. The current Low route only calls `map_presentation.apply_environment()` there; `Graphics.apply_node()` later calls `env_art.apply_environment()` on initial setup. `godot/scripts/map_art_geometry.gd::backdrop()` assigns the W23 atlas during every rebuild, so without this integration a destroyed-cover rebuild can revert new floor/stone batches and leave the old cover contact pool until the next graphics pass.
- `godot/scripts/map_presentation.gd::ring()` and `refresh_markers()`: carry the slightly raised, wider gold objective ring into later marker rebuilds. B2 widens initial objective MultiMesh transforms in `env_art.gd`; a later objective refresh recreates the original thin ring. Keep its unchanged tile coordinates and collision-free presentation.
- `godot/scripts/graphics_settings.gd`: retain Low's all-shadows-off policy; the B2 fill and contact cues already work with it.
- The provided checkout's `.git` directory is read-only in this sandbox. `git switch w48-surface` failed on `.git/index.lock`, so this lane could not commit or push its branch here. The working files and checks are complete.
