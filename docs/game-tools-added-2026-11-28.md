# Game Tools Assessment — Temple Watch
Date: 2026-11-28 request · assessed 2026-12-04
Source: /home/jess/hive/agents/temple-watch/INBOX-game-tools-2026-11-28.md

| Tool | Status | Reason | Web-export impact |
|---|---|---|---|
| Jolt Physics | built-in | Godot 4.7 built-in; enabled via `3d/physics_engine="Jolt Physics"` in project.godot | none — no binary added |
| Effekseer | added (desktop only) | Lightsaber/Force VFX; v1.80.7 in addons/effekseer; linux+windows bins only | web: no .wasm binary ships — Effekseer won't load on web; falls back to existing particles |
| Terrain3D | added (desktop only) | Battlefield sculpting; v1.1.0-stable in addons/terrain_3d; linux+windows bins only | web: no .wasm binary ships — Terrain3D won't load on web; web build skips terrain plugin |
| Recast Navigation | built-in | Godot's NavigationServer3D uses Recast internally; no extra plugin needed | none — no binary added |
| FastNoise2 | deferred | GDExtension v0.1-alpha crashes Godot 4.7.2 headless; not safe to add now | n/a — not added |
| Voxel Tools | deferred | GDExtension aborts the headless editor check on Godot 4.7.2; not safe to add now | n/a — not added |
| Material Maker | skipped | Standalone texture-authoring app, not a Godot plugin; exports assets, doesn't ship in-game | none |
| ozz-animation | skipped | Godot 4 has a full AnimationPlayer/AnimationTree runtime; no value over built-in for this project | none |
| meshoptimizer | skipped | Godot's import pipeline already uses meshoptimizer for LODs at build time; no runtime plugin needed | none |
| The Forge | skipped | Separate rendering engine framework; incompatible with Godot's renderer; would require rewriting the engine | none |

## Summary (5 lines)

Jolt Physics and Recast Navigation were already built into Godot 4.7 and needed no files added.
Effekseer (lightsaber/Force VFX) and Terrain3D (battlefield sculpting) were added for desktop; both lack .wasm binaries so they fall back gracefully on web — Effekseer falls back to existing particles, Terrain3D's plugin simply won't load.
FastNoise2 and Voxel Tools are GDExtensions that crash or abort the Godot 4.7.2 headless import; both deferred until stable releases exist.
Material Maker, ozz-animation, meshoptimizer, and The Forge are either standalone tools, already-covered built-ins, or incompatible with Godot's renderer — all skipped with no web-export risk.
Web export (GitHub Pages / phone) is unaffected: no .wasm binaries were added, and the web build will skip the two desktop-only plugins.
