# W49 common rules (all lanes) — read before your lane spec

Wave 49 = second half of the Environment kit (Jess picked "Environment kit wave 2", 2026-12-04). Base: main fc20268a (W48 live).
W48 built the kit for Temple Sweep and Listening Post Interior. Read what it did first: docs/w48/ARCH-RESULT.md, SURFACE-RESULT.md, PROPS-RESULT.md, and the code they name. REUSE that kit; extend it, do not fork a second system.
W49 targets: **Dantooine Crossroads** (plains) and **Frozen Watchpost** (snow) battlefields, and the **Temple home cutaway**. Study: docs/w49/ENV-GAPS.md (gaps 1-6, budgets).

## Hard rules
- Repo CLAUDE.md is law. Files under 600 lines (split into new files if needed).
- Write ONLY the files in your lane's lease. Anything needed outside it goes under "Integration notes" in your result (file, function, exact change).
- Visual pieces NEVER change rules: tile grid, pathing, cover values, line of sight, click targets, camera occlusion. Extend W48's rules-unchanged test to your maps; it must fail on any difference.
- Never add a piece that looks like cover but isn't, or hides a reachable tile from the tactical camera. Temple and Listening Post must look the same as W48 or better (re-capture them as a regression check).
- No runtime dependency on Terrain3D or Effekseer. Built-in Godot only (Compatibility renderer, MultiMesh, common materials, simple shaders, CPU/GPU particles that work in gl_compatibility).
- Assets: procedural (GDScript or Blender headless) or CC0 with the licence noted. No Meshy. Never copy XCOM 2 or Star Wars assets; the repo is PUBLIC.
- Every new PNG/asset: run `godot --headless --import` and commit its `.import` sidecar with it (W48 shipping failed twice on this). If the web export raster allowlist (tools/, see commit 5e36da55) must list the file, put that under Integration notes.
- Budgets vs W48 numbers for the same view: battle at most +40 draws and +40,000 triangles; home cutaway at most 420 draws total; new textures at most 8 MiB with mips; at most 2 non-shadowing local lights in view. Report before/after from Godot `Performance`.
- Phone first: judge at 844x390 (and 1180x830). Selection cyan and objective gold stay clearly readable.

## Tests and proof
- `godot --headless -s tests/<suite>.gd`. Never `--run-tests=`. If GODOT_BIN is unset, find the binary (home: /home/jess/projects/.tools/godot/godot).
- Run `godot --headless --import` before tests when you added assets.
- Lane gate = suites you add or change + every suite touching a file you edited. Pre-existing failures on main are not regressions: compare counts against a clean main checkout in /tmp. Zero new SCRIPT ERROR lines.
- Capture before (main) and after shots at 844x390 and 1180x830 with gl_compatibility under Xvfb in the touch/phone layout (same method as the W48 lanes; reuse their capture scripts). Save under docs/w49/<lane>/shots/, each under 1 MB.
- No frame-rate claims from this machine or emulation.

## Git
- Commit to branch w49-<lane>; push ONLY that branch. Never push main, never touch the play site, never deploy.
- If `.git` is read-only in your sandbox (happened on 2 W48 lanes), do not fight it: leave the finished files in place and list every changed/added path in the result file. They are committed on return.
- No nested git clones inside this folder; scratch clones go in /tmp.
- Finish local checks, commit, push the branch, write the result file, EXIT. Do not wait on CI.

## Result file (docs/w49/<LANE>-RESULT.md)
1. What a player will see differently, 3 plain sentences.
2. Files changed/added (full list).
3. Suites run with pass/fail counts, and main's counts.
4. Counters before/after.
5. Shot paths.
6. Integration notes and known gaps.
