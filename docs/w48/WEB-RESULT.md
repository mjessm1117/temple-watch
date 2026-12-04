# W48 B4a — Phone Web build gate

## Player result

The Web game reaches its main menu at 844×390. A touch on Direct Rescue opens a battle with the player in control on turn 1. Terrain3D and Effekseer remain available in the source tree for future experiments, but the Web game does not load them.

## Files changed

- `godot/project.godot`: disabled the Terrain3D and Effekseer editor plugins.
- `godot/export_presets.cfg`: excluded both addon folders from the Web preset only; the Windows preset is unchanged.
- `godot/addons/terrain_3d/terrain.gdextension` and `godot/addons/effekseer/effekseer.gdextension`: removed only Web library entries. Windows library entries remain.
- `tools/w48_web_check.sh` and `tools/w48_web_check.cjs`: repeatable import, direct export, local server, and Playwright Chromium touch boot check.
- `docs/w48/web/menu-844x390.png`, `battle-844x390.png`, and `boot.json`: browser proof.

## Checks

| Check | Result | Main reference |
|---|---|---|
| `godot --headless --path godot --import` | Pass; 0 `SCRIPT ERROR` lines | W48 study reported 5 Terrain3D script errors on W47 main before this change. |
| `godot --headless --path godot --export-release Web /tmp/w48-web/index.html` | Pass on complete rerun; `[ DONE ] savepack`; 0 script errors; 0 packed Terrain3D/Effekseer files | W48 study export failed at 98% on missing Effekseer wasm. |
| `bash tools/w48_web_check.sh` | Pass; Chromium 844×390 touch reached menu and Direct Rescue battle, player phase, turn 1, 7 HUD controls | New gate; no main equivalent. |
| `bash -n`, `node --check`, `git diff --check` | Pass | No matching Godot test suite changed. |

Browser proof: [menu](web/menu-844x390.png), [battle](web/battle-844x390.png), [state](web/boot.json). This establishes boot and navigation, not phone frame rate or physical-device compatibility.

## W47 play-site export path

The W47 repository's publishing command is `tools/web/export_web.sh`, recorded in `CLAUDE.md`. It runs `tools/web/prepare_web.py` to make a disposable Godot copy; that helper omits the entire `addons` and `tests` directories and removes the editor-plugin section from the copied `project.godot`. The script imports that copy, applies Web texture overrides, then exports it to `build/web` for the play-site release. Thus the W47 publication path avoided the extensions even though a direct export from main failed. The live site's exact deployed artifact was not independently inspected.

## Integration notes

- Search of `godot/scripts`, `godot/scenes`, and `godot/data` found no runtime references to Terrain3D or Effekseer classes, resources, or paths. No guard is needed outside this lease.
- The first direct export wrote all output and completed savepack, then Godot exited 134 during shutdown, a case already handled by the older Web script. The complete rerun exited successfully. The new checker accepts exit 134 only with fresh nonempty HTML, PCK, and WASM files and `[ DONE ] savepack` in the log.
- Headless WebKit could not launch on this host because `gstreamer1.0-libav` is missing. The installed headless Chromium shell lacked WebGL2; system Chromium under Xvfb with software WebGL2 passed. This is a browser boot check, not a real-phone test.
- `--import` generated untracked Godot `.uid` and `.import` files. They are not part of this lane's commit.
