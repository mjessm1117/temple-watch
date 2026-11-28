# W41 Lane A — LOADOUT

Base: `main` (e9df2a8 — W40). Branch: `w41/loadout`.

## Goal
Fix the loadout screen on phone (closes gaps 1–4, 10 from the spec). Every soldier prep step fits at 844×390 and 390×844 without scrolling or clipping.

## Context
Jess's feedback (2026-11-27): add swipe/arrow nav between soldiers (a red-arrow indicator by the soldier name). The right column of the screen is empty on phone — use it for soldier info.

W41 spec gaps:
1. Drawer too short, kit cards cut off
2. Starter kit unclear (Utility Empty label wrong, medkit icon on empty slot)
3. Stats missing from soldier view
4. Lineup header takes too much height; roster cards clip the figures
10. Tap targets under 52px in loadout

XCOM Armory layout (tw-reference/app268500-11.jpg — private, never copy):
- Left column: 5 slot cards with big art + slot tag
- Centre: hero figure large
- Right: name/rank/class header + stat grid + selected item detail

## Changes

### Lineup view (squad.gd `_layout`)
- Compact header: one 36px line "SQUAD · Cr 500 · Intel 1 · Ky 1" (no second row)
- Soldier figures fill the band; name plates BELOW figures' feet, never on top
- Plate shows: name, class icon, "Rank N" (not "TN"), HP
- Swipe/arrow nav between soldiers: left/right arrows (52px) on the name plate; also swipeable
- "Tap a soldier to edit" hint on first visit only
- Back bottom-left, DEPLOY bottom-right (52px each)

### Soldier view landscape (844×390 / 956×440)
Three-column XCOM armory layout:
- Left (~28%): scrollable inventory column. Slot cards: Weapon, Saber, Armor, Utility, plus basic-gear items (Medkit ×2, Frag ×1). Each card ≥52px tall, full item name + "DMG 5–7", "AC 1". Empty slot reads "Utility slot: empty – tap to equip". Only this column scrolls.
- Centre (~32%): soldier figure
- Right (~40%): header (rank, name, class), stat grid (HP / Aim / Mob / Will / Armor), selected item detail (name, description, equip/review button)
- Tabs GEAR / TEAM / SKILL in fixed order, 52px. Remove the "×" tab. Back closes the soldier.
- Action row (60px, bottom): SWAP left, CONFIRM right (52px+). Lane B's skill tree signals into CONFIRM.

### Soldier view portrait (390×844)
- Soldier band: 28% of height
- Stat strip below
- Scrollable inventory list
- Footer: Back left, DEPLOY/CONFIRM right

### Kit truth
- Kit lines from `Details.kit_lines` + basic-gear API
- "Utility Empty" only if truly empty, reads "Utility slot: empty – tap to equip"
- Medkit and Frag each their own card; never merged into kit line string

### File splits (squad.gd is 661 lines — must end under 600)
- NEW `loadout_phone_layout.gd`: `_layout`, footer geometry, column sizing
- NEW `loadout_stats.gd`: stat grid drawing, name plate, rank label

## Write lease (exact)
`godot/scripts/campaign/squad.gd`, `loadout_arsenal.gd`, `loadout_details.gd`, `loadout_stage.gd`, `loadout_actor.gd`, `loadout_style.gd`, `loadout_capture.gd`, `w40_loadout.gd`, NEW `loadout_phone_layout.gd`, NEW `loadout_stats.gd`, NEW `godot/tests/w41_loadout_test.gd`

## Read-only (do not edit)
`phone_layout.gd`, `touch_scroll.gd`, `touch_input.gd`, `w40_frame.gd`, `campaign/ui.gd`, `campaign/state.gd`, `campaign/gear.gd`, `campaign/progression.gd`, `w40_skill_rules.gd`, `w40_research_rules.gd`, `research_queue.gd`, `w40_basic_gear.gd`, `godot/test.sh`, all `scenes/*.tscn`

## Must run (all 0 fail before commit)
Run via: `godot --headless --path godot -s tests/<suite>.gd` with fresh user-data dir (`--user-data-dir /tmp/tw-w41a-$$`).
Use `tools/throttled.sh` with max 2 workers for any parallel test run.

Suites: `w41_loadout_test` (new), `w40_loadout_test`, `loadout_test`, `loadout20_test`, `armory12_test`, `armory13_test`, `armory15_test`, `armory16_test`, `armory21_test`, `c30_test`, `rankup19_test` (at 844x390), `campaign_test`, `class_tree28_test`, `gear_research_test`, `integration_test`, `loop_test`, `mobile_web1_test`, `people32_test`, `screens_test`, `tap16_test`, `uiart23_test`, `w40_skill_tree_test`

## Output
- Commit on `w41/loadout` with all suites green
- Do NOT merge to main
- Exit when tests pass and commit is done
