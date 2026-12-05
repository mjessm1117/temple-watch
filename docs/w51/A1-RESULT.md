# W51 A1 — home layout regions

## What changed

On landscape phones, the Temple room map starts at y=64 below one top row. On portrait phones, the map receives 540 px and the Rooms drawer opens only when requested. The People panel takes the content region while the task card and People cue remain hidden until it closes.

## Files changed or added

- `godot/scripts/campaign/temple.gd`
- `godot/scripts/campaign/temple_nav.gd`
- `godot/tests/w51_layout_test.gd`
- `godot/tests/w51_layout_test.gd.uid`
- `docs/w51/A1-RESULT.md`
- `godot/addons/effekseer/icon16.png.import`
- `godot/addons/effekseer/icon64.png.import`
- `godot/addons/terrain_3d/icons/autoshader.svg.import`
- `godot/addons/terrain_3d/icons/color_paint.svg.import`
- `godot/addons/terrain_3d/icons/height_add.svg.import`
- `godot/addons/terrain_3d/icons/height_div.svg.import`
- `godot/addons/terrain_3d/icons/height_flat.svg.import`
- `godot/addons/terrain_3d/icons/height_mul.svg.import`
- `godot/addons/terrain_3d/icons/height_slope.svg.import`
- `godot/addons/terrain_3d/icons/height_smooth.svg.import`
- `godot/addons/terrain_3d/icons/height_sub.svg.import`
- `godot/addons/terrain_3d/icons/holes.svg.import`
- `godot/addons/terrain_3d/icons/layers.svg.import`
- `godot/addons/terrain_3d/icons/multimesh.svg.import`
- `godot/addons/terrain_3d/icons/navigation.svg.import`
- `godot/addons/terrain_3d/icons/picker_checked.svg.import`
- `godot/addons/terrain_3d/icons/region_add.svg.import`
- `godot/addons/terrain_3d/icons/region_remove.svg.import`
- `godot/addons/terrain_3d/icons/terrain3d.svg.import`
- `godot/addons/terrain_3d/icons/texture_paint.svg.import`
- `godot/addons/terrain_3d/icons/texture_spray.svg.import`
- `godot/addons/terrain_3d/icons/wetness.svg.import`
- `docs/w51/layout/shots/after-busy-1180x830.jpg`
- `docs/w51/layout/shots/after-busy-1366x768.jpg`
- `docs/w51/layout/shots/after-busy-390x844.jpg`
- `docs/w51/layout/shots/after-busy-844x390.jpg`
- `docs/w51/layout/shots/after-busy-956x440.jpg`
- `docs/w51/layout/shots/after-home-1180x830.jpg`
- `docs/w51/layout/shots/after-home-1366x768.jpg`
- `docs/w51/layout/shots/after-home-390x844.jpg`
- `docs/w51/layout/shots/after-home-844x390.jpg`
- `docs/w51/layout/shots/after-home-956x440.jpg`
- `docs/w51/layout/shots/after-people-1180x830.jpg`
- `docs/w51/layout/shots/after-people-1366x768.jpg`
- `docs/w51/layout/shots/after-people-390x844.jpg`
- `docs/w51/layout/shots/after-people-844x390.jpg`
- `docs/w51/layout/shots/after-people-956x440.jpg`
- `docs/w51/layout/shots/before-busy-1180x830.jpg`
- `docs/w51/layout/shots/before-busy-1366x768.jpg`
- `docs/w51/layout/shots/before-busy-390x844.jpg`
- `docs/w51/layout/shots/before-busy-844x390.jpg`
- `docs/w51/layout/shots/before-busy-956x440.jpg`
- `docs/w51/layout/shots/before-home-1180x830.jpg`
- `docs/w51/layout/shots/before-home-1366x768.jpg`
- `docs/w51/layout/shots/before-home-390x844.jpg`
- `docs/w51/layout/shots/before-home-844x390.jpg`
- `docs/w51/layout/shots/before-home-956x440.jpg`
- `docs/w51/layout/shots/before-people-1180x830.jpg`
- `docs/w51/layout/shots/before-people-1366x768.jpg`
- `docs/w51/layout/shots/before-people-390x844.jpg`
- `docs/w51/layout/shots/before-people-844x390.jpg`
- `docs/w51/layout/shots/before-people-956x440.jpg`

## Tests

Godot 4.7.2: `--headless --import` completed before tests and captures. All runs below had **0 SCRIPT ERROR**. `git diff --check` passed. The required A1 gate and focused passing suites have 0 failures:

| Suite | A1 checks / failures | Main checks / failures |
| --- | ---: | ---: |
| w51_layout_test | 86 / 0 | new |
| w51_layout_test -- --capture-after (Xvfb) | 101 / 0 | before capture: 15 / 0 |
| home_ui_test | 162 / 0 | 162 / 0 (COMMON reference) |
| menus21_test | 38 / 0 | 38 / 0 (COMMON reference) |
| w44_people_test | 28 / 0 | 28 / 0 (COMMON reference) |
| w43_tablet_test | 12 / 0 | 12 / 0 (COMMON reference) |
| home13_test (desktop) | 471 / 0 | 471 / 0 (verified) |
| home14_test | 58 / 0 | not run on main |
| temple_view_test | 151 / 0 | not run on main |
| temple21_test | 58 / 0 | not run on main |
| menus25_test | 37 / 0 | not run on main |
| w43_nav_test | 52 / 0 | not run on main |

Other targeted legacy suites reveal checks tied to old layout behavior or pre-existing failures. They remain **known gaps**, not a passing lane gate:

| Suite | A1 checks / failures | Main checks / failures | Finding |
| --- | ---: | ---: | --- |
| home13_test -- --phone | 43 / 4 | 51 / 0 | Four room names exceed their tap plate width after cutaway resize; A4 owns room labels. |
| temple25_test | 90 / 9 | 91 / 9 | Old center exclusion checks already fail on main. |
| temple32_test | 106 / 3 | 106 / 0 | Expects portrait Rooms drawer open and uses full-screen projection coordinates. |
| w43_task_test | 13 / 6 | 13 / 4 | Two new width failures: the task now shares the top row with People. Four copy/line failures predate A1. |
| w41_menus_test | 2843 / 1 | 2994 / 2 | Start Research exposure check fails on both. |
| w43_rooms_test | 484 / 27 | 484 / 28 | Label/tap target collisions already fail on main; A4 owns placement. |

## Layout contract at the five sizes

| Size | Home chrome / cutaway actual rect | People open | Readout | Text and targets |
| --- | --- | --- | --- | --- |
| 390×844 | chrome ends y=172; cutaway y=180–720 = 540 px, 64% height | task and cue hidden; cutaway hidden; panel clears header/footer | none | task fits; 44 px targets; cue/prompts still ellipsize (A2) |
| 844×390 | chrome ends y=60; cutaway starts y=64 | same | none | task fits one line; 44 px targets; cue ellipsizes (A2) |
| 956×440 | chrome ends y=60; cutaway starts y=64 | same | none | task fits one line; 44 px targets; cue ellipsizes (A2) |
| 1180×830 | chrome ends y=60; cutaway starts y=64 | same | x=12–196, outside cutaway | task fits one line; People cue is still 44 px (A2) |
| 1366×768 | chrome ends y=154; cutaway starts y=158 | same | x=12–196, outside cutaway | task fits one line; People cue is still 44 px (A2) |

The layout suite checks actual node rect separation, task text width, phone rail tap height, portrait cutaway height, and People open/close at each size. Each screenshot is under 1 MB. The fixture has first mission complete, Archives built, and 1000 credits; busy captures also have five mission offers and active Ataru research.

## Screenshots

### Before

- 390x844: `docs/w51/layout/shots/before-home-390x844.jpg`, `docs/w51/layout/shots/before-people-390x844.jpg`, `docs/w51/layout/shots/before-busy-390x844.jpg`
- 844x390: `docs/w51/layout/shots/before-home-844x390.jpg`, `docs/w51/layout/shots/before-people-844x390.jpg`, `docs/w51/layout/shots/before-busy-844x390.jpg`
- 956x440: `docs/w51/layout/shots/before-home-956x440.jpg`, `docs/w51/layout/shots/before-people-956x440.jpg`, `docs/w51/layout/shots/before-busy-956x440.jpg`
- 1180x830: `docs/w51/layout/shots/before-home-1180x830.jpg`, `docs/w51/layout/shots/before-people-1180x830.jpg`, `docs/w51/layout/shots/before-busy-1180x830.jpg`
- 1366x768: `docs/w51/layout/shots/before-home-1366x768.jpg`, `docs/w51/layout/shots/before-people-1366x768.jpg`, `docs/w51/layout/shots/before-busy-1366x768.jpg`

### After

- 390x844: `docs/w51/layout/shots/after-home-390x844.jpg`, `docs/w51/layout/shots/after-people-390x844.jpg`, `docs/w51/layout/shots/after-busy-390x844.jpg`
- 844x390: `docs/w51/layout/shots/after-home-844x390.jpg`, `docs/w51/layout/shots/after-people-844x390.jpg`, `docs/w51/layout/shots/after-busy-844x390.jpg`
- 956x440: `docs/w51/layout/shots/after-home-956x440.jpg`, `docs/w51/layout/shots/after-people-956x440.jpg`, `docs/w51/layout/shots/after-busy-956x440.jpg`
- 1180x830: `docs/w51/layout/shots/after-home-1180x830.jpg`, `docs/w51/layout/shots/after-people-1180x830.jpg`, `docs/w51/layout/shots/after-busy-1180x830.jpg`
- 1366x768: `docs/w51/layout/shots/after-home-1366x768.jpg`, `docs/w51/layout/shots/after-people-1366x768.jpg`, `docs/w51/layout/shots/after-busy-1366x768.jpg`

## Integration notes

- [ ] `godot/scripts/campaign/w44_people_strip.gd`, `add_rail`: make the home cue one line and at most 28 px; choose words that fit the A1 top-row width without ellipsis. `fill_page`: wrap or shorten People prompts so portrait buttons show their full meaning and remain at least 44 px.
- [ ] `godot/scripts/w25_temple_ui.gd`, `add_task_rail`: replace the repeated mission tail with one action/count/deadline/destination line; fit one line on landscape and at most two on portrait. This also resolves the four pre-existing `w43_task_test` copy/line failures.
- [ ] `godot/scripts/campaign/temple_view.gd`, `_layout_phone_room_names` and `_project_rooms`: use the allocated cutaway's local bounds for name placement, keep names within tap plate widths, and avoid nearby room targets. This should resolve the four `home13_test -- --phone` failures and the label collisions in `w43_rooms_test`.
- [ ] `godot/tests/w43_task_test.gd`, `scenario`: replace the `>55% of screen` task width assertion with a check against its allocated top-row rect; A1 reserves space for People. Update the deadline/caption assertions alongside A3 copy.
- [ ] `godot/tests/temple32_test.gd`, `scenario`: expect the portrait Rooms drawer closed on home and compare focused worker positions in cutaway/global coordinates rather than scaling the cutaway projection as a full screen.
- [ ] `godot/tests/temple25_test.gd`, `run`: replace the center exclusion heuristic for room names with a cutaway-bounds check; nine center checks already fail on main.
- [ ] `godot/tests/w43_rooms_test.gd`, `scenario`: retest label avoidance after A4's placement update; main already has 28 failures.

`docs/w51/MENUS-GAPS.md` was absent from this checkout, so its study notes could not be read. Git metadata is read-only in this sandbox (`git switch -c w51-layout main` failed creating `.git/index.lock`), so the branch and commit could not be created. The 22 generated `.import` sidecars remain in place with the finished files, uncommitted. No push or merge was attempted.
