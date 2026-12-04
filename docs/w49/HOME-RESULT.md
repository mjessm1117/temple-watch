# W49 Temple home cutaway

Council seats, archive shelves and reading light, training dummies, a medical tank, a parked shuttle, and other room-specific props now give built rooms distinct silhouettes. Stationary staff wear muted robes in reading, kneeling, and attending poses; patrols have smaller robed silhouettes and only some carry sabers. Warm and cool emissive floor pools distinguish rooms without active local lights, and shorter phone labels cover less of the cutaway.

## Files

- `godot/scripts/campaign/temple_geometry.gd` — invokes room focals, replaces mannequin-like stationary figures with batched built-in meshes, varies patrol appearance, disables the old per-room lights.
- `godot/scripts/campaign/temple_view.gd` — uses compact room names at phone width.
- `godot/scripts/campaign/w49_home_focals.gd` — procedural room props and emissive pools; no added textures or third-party assets.
- `godot/tests/w49_home_test.gd` — focal, pose, light, and collision checks.
- `godot/tests/w49_home_capture.gd` and `godot/tests/w49_home_capture.gd.uid` — matched native Compatibility captures.
- `docs/w49/home/shots/before-home-844x390.jpg`, `after-home-844x390.jpg`, `before-home-1180x830.jpg`, `after-home-1180x830.jpg` — four screenshots, each below 1 MiB.
- `docs/w49/HOME-RESULT.md` — this report.

## Scoped suites

Godot 4.7.2 Compatibility; the same existing suites ran on the base versions of both leased scripts and on this lane. All final runs and captures have zero `SCRIPT ERROR` lines. Checks / failures:

| Suite | Base | W49 |
|---|---:|---:|
| `w49_home_test.gd` | new | 93 / 0 |
| `temple_view_test.gd` | 151 / 0 | 151 / 0 |
| `spaces23_test.gd` | 81 / 0 | 81 / 0 |
| `home14_test.gd` | 59 / 0 | 59 / 0 |
| `home_ui_test.gd` | 162 / 0 | 162 / 0 |
| `temple12_test.gd` | 53 / 0 | 53 / 0 |
| `temple19_test.gd` | 93 / 0 | 93 / 0 |
| `temple21_test.gd` | 58 / 0 | 58 / 0 |
| `temple25_test.gd` | 91 / 9 | 91 / 9 |
| `temple32_test.gd` | 106 / 0 | 106 / 0 |
| `home13_test.gd` | 472 / 0 | 472 / 0 |
| `strategy20_test.gd` | 211 / 0 | 211 / 0 |
| `strategy_test.gd` | 121 / 0 | 121 / 0 |
| `graphics_test.gd` | 127 / 0 | 127 / 0 |
| `show16_test.gd` | 36 / 0 | 36 / 0 |
| `w43_rooms_test.gd` | 484 / 34 | 484 / 28 |
| `w43_tablet_test.gd` | 12 / 0 | 12 / 0 |
| `gear_research_test.gd` | 359 / 0 | 359 / 0 |
| `home14_test.gd -- --phone` | 66 / 1 | 66 / 1 |

The pre-existing `temple25_test.gd` failures concern labels at the screen edge. The pre-existing `w43_rooms_test.gd` failures concern labels overlapping other room hit targets; compact labels reduce these by six. The phone `home14_test.gd` failure is an Armory heading in the Squad screen, outside this lane.

## Native Compatibility counters and shots

The capture uses a developed Temple, forced touch/Low layout, and Godot `Performance` counters in one native Xvfb frame. Counts include the home UI. These are render-work measurements, not frame-rate claims.

| Size | Before draws / primitives | After draws / primitives | Shots |
|---|---:|---:|---|
| 844×390 | 438 / 188,200 | 406 / 158,637 | [before](home/shots/before-home-844x390.jpg) · [after](home/shots/after-home-844x390.jpg) |
| 1180×830 | 445 / 202,094 | 413 / 153,165 | [before](home/shots/before-home-1180x830.jpg) · [after](home/shots/after-home-1180x830.jpg) |

Both final views stay below the 420-draw ceiling. Added textures: 0 MiB. Active local room lights: 0; the existing 22 `RoomPractical` nodes remain disabled for compatibility with room contracts. Static props and staff merge by shared materials; no collision, pathing, or rules objects are added. `git diff --check` passes.

An extra `--full` capture probe with all four spires and three vaults active measured 381 draws at 844×390 and 402 at 1180×830; its temporary images were discarded.

## Integration notes and known gaps

The 844×390 cutaway still has only a narrow band between the stacked top panels and bottom navigation. A clean panel fix is outside this lease:

1. In `godot/scripts/campaign/temple.gd::_build_shell`, change `CUTAWAY_SAFE_TOP` from `146.0` to `102.0` for compact landscape, leaving the header at its current height. The task rail is already positioned at `safe.y + 54` through `safe.y + 102` there.
2. In `godot/scripts/campaign/w44_people_strip.gd::add_rail`, place `People44Rail` beside `TaskRailCard` for compact landscape: `offset_left = view.size.x - safe.z - 296`, `offset_right = -safe.z - 164`, `offset_top = safe.y + 54`, `offset_bottom = safe.y + 102`. Set its compact landscape label to `PEOPLE · %d` using `entries.size()`, with the current two-line text as its tooltip. This keeps the Galaxy card at the far right and frees 44 vertical pixels for the cutaway.
3. Re-capture at 844×390 and re-run `temple21_test.gd`, `temple25_test.gd`, `strategy20_test.gd`, `w43_rooms_test.gd`, and `home14_test.gd` after that panel change.

The capture is native Compatibility rendering; a real phone Web check remains for integration.

The checkout's `.git` index is read-only in this run (`git switch w49-home` could not create `.git/index.lock`), so the finished lane files could not be committed or pushed here. The launcher can commit the leased paths listed above; the pre-existing untracked `docs/TASK.md`, `docs/w49/COMMON.md`, `docs/w49/ENV-GAPS.md`, and `worker-task-task-aaa6ce8a.md` were left untouched.
