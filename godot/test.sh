#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
test_log=$(mktemp)
test_data=$(mktemp -d)
export XDG_DATA_HOME="$test_data"
trap 'rm -f "$test_log"; rm -rf "$test_data"' EXIT
"${GODOT_BIN:-/home/jess/projects/.tools/godot/godot}" --headless --import --path . 2>&1 | tee "$test_log"
if grep -Eq 'SCRIPT ERROR|Parse Error|ERROR:' "$test_log"; then
  echo "Godot reported a failure during import." >&2
  exit 1
fi
run_suite() {
  local suite="$1"
  shift
  set +e
  "${GODOT_BIN:-/home/jess/projects/.tools/godot/godot}" --headless --path . -s "tests/$suite.gd" "$@" 2>&1 | tee "$test_log"
  test_status=${PIPESTATUS[0]}
  set -e
  if grep -Eq 'SCRIPT ERROR|Parse Error|ERROR:|[1-9][0-9]* failures' "$test_log"; then
    echo "Godot reported a failure in $suite." >&2
    exit 1
  fi
  if [ "$test_status" -ne 0 ]; then exit "$test_status"; fi
}
# Real process restarts, with no rendering-method CLI override.
run_suite graphics_boot_test -- --save=low
run_suite graphics_boot_test -- --expect=low --save=medium
run_suite graphics_boot_test -- --expect=medium --save=high
run_suite graphics_boot_test -- --expect=high
# --- wave10 story --- # --- wave10 gear ---
for suite in run campaign_test campaign11_test gear_research_test story_port_test story_bonds_test story_night1_test story11_test villain11_battle_test loop_test sith_test strategy_test combat7_test hud_night1_test battle11_test missions_test missions11_test temple_view_test home_ui_test loadout_test galaxy_view_test screens_test integration_test map_art_test terrain_test; do
  run_suite "$suite"
done
run_suite terrain23_test
run_suite battle12_test
run_suite threat22_test
run_suite mobile_web1_test
run_suite rules12_test
run_suite temple12_test --resolution 844x390 -- --phone
run_suite armory12_test
run_suite graphics_test --rendering-method gl_compatibility -- --graphics=low
run_suite graphics_test --rendering-method forward_plus -- --graphics=medium
run_suite graphics_test --rendering-method forward_plus -- --graphics=high
run_suite gfx_night1_test --rendering-method gl_compatibility -- --graphics=low
run_suite gfx_night1_test --rendering-method forward_plus -- --graphics=high
run_suite gfx13_test --rendering-method gl_compatibility -- --graphics=low
run_suite gfx13_test --rendering-method forward_plus -- --graphics=medium
run_suite gfx13_test --rendering-method forward_plus -- --graphics=high
run_suite armory13_test
run_suite armory15_test
run_suite home13_test --resolution 844x390 -- --phone
run_suite home13_test --resolution 1366x768
run_suite home13_test --rendering-method gl_compatibility --resolution 844x390 -- --phone --graphics=low
run_suite battle13_test --rendering-method gl_compatibility -- --graphics=low
run_suite battle14_test --rendering-method gl_compatibility -- --graphics=low
run_suite map14_test --rendering-method gl_compatibility -- --graphics=low
run_suite map14_test --rendering-method forward_plus -- --graphics=high
run_suite map14_test --rendering-method gl_compatibility --resolution 844x390 -- --battle --graphics=low
run_suite map14_test --rendering-method gl_compatibility --resolution 1366x768 -- --battle --graphics=low
run_suite home14_test --rendering-method gl_compatibility --resolution 844x390 -- --phone
run_suite home14_test --rendering-method gl_compatibility --resolution 1366x768
run_suite story14_test --rendering-method gl_compatibility -- --graphics=low
run_suite storycontent22_test --rendering-method gl_compatibility --resolution 844x390 -- --graphics=low
run_suite galaxy15_test --rendering-method gl_compatibility --resolution 844x390 -- --phone --graphics=low
run_suite galaxy15_test --rendering-method forward_plus --resolution 1366x768 -- --graphics=high
run_suite cine15_test --rendering-method gl_compatibility --resolution 844x390 -- --graphics=low
run_suite cine15_test --rendering-method forward_plus --resolution 844x390 -- --graphics=medium --medium
run_suite jedi15_test --rendering-method gl_compatibility -- --graphics=low
run_suite show16_test --rendering-method gl_compatibility --resolution 844x390 -- --graphics=low
run_suite anim16_test --rendering-method gl_compatibility -- --graphics=low
run_suite cam16_test --rendering-method gl_compatibility --resolution 844x390 -- --graphics=low
run_suite cam16_test --rendering-method forward_plus --resolution 844x390 -- --graphics=medium --medium
run_suite armory16_test
run_suite scroll16_test --resolution 844x390
run_suite tap16_test --resolution 844x390

run_suite w17_wire_test
run_suite core17_test
run_suite temple19_test
run_suite jedi18_test
run_suite soldier18_test
run_suite balance18_audit
run_suite phone17_test --rendering-method gl_compatibility --resolution 844x390 -- --graphics=low
run_suite hud18_test --rendering-method gl_compatibility --resolution 844x390 -- --graphics=low
run_suite decision22_test --rendering-method gl_compatibility --resolution 844x390 -- --graphics=low; run_suite decision22_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low --portrait
run_suite phoneui18_test --rendering-method gl_compatibility --resolution 844x390 -- --graphics=low
run_suite rankup19_test --rendering-method gl_compatibility --resolution 844x390
run_suite battle19_test --rendering-method gl_compatibility --resolution 667x375 -- --graphics=low
run_suite phone_detect20_test --rendering-method gl_compatibility --resolution 844x390 -- --graphics=low
run_suite loadout20_test --rendering-method gl_compatibility --resolution 956x440
run_suite armory21_test --rendering-method gl_compatibility --resolution 844x390
run_suite camera20_test --rendering-method gl_compatibility --resolution 844x390
run_suite feelcam22_test --rendering-method gl_compatibility --resolution 844x390
run_suite feelcam24_test --rendering-method gl_compatibility --resolution 390x844
run_suite story20_test --rendering-method gl_compatibility --resolution 844x390
run_suite strategy20_test --rendering-method gl_compatibility --resolution 844x390
run_suite economy25_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite art20_test --rendering-method gl_compatibility --resolution 844x390
run_suite temple21_test --rendering-method gl_compatibility --resolution 844x390; run_suite temple21_test --rendering-method gl_compatibility --resolution 390x844 -- --portrait; run_suite temple21_test --rendering-method gl_compatibility --resolution 1366x768 -- --desktop
run_suite galaxy21_test --rendering-method gl_compatibility -- --graphics=low
run_suite galaxy25_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite galaxy32_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite economy32_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite menus21_test --rendering-method gl_compatibility --resolution 844x390
run_suite impact22_test --rendering-method gl_compatibility --resolution 844x390 -- --graphics=low
run_suite lightfx23_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite impact24_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite storydelivery22_test --rendering-method gl_compatibility --resolution 844x390 -- --graphics=low
run_suite units23_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite spaces23_test --rendering-method gl_compatibility --resolution 390x844 -- --portrait; run_suite spaces23_test --rendering-method forward_plus --resolution 1280x720
run_suite uiart23_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite threat24_test
run_suite command24_test --rendering-method gl_compatibility --resolution 1280x720
run_suite camgest24_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite hud24_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite temple25_test --rendering-method gl_compatibility --resolution 844x390; run_suite temple25_test --rendering-method gl_compatibility --resolution 390x844 -- --portrait; run_suite temple25_test --rendering-method gl_compatibility --resolution 1366x768 -- --desktop
run_suite roster25_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite menus25_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite opening27_test
run_suite tactics27_test
run_suite phone27_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite impact27_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite jedi_tiers28_test
run_suite soldier_chains28_test
run_suite class_tree28_test --rendering-method gl_compatibility --resolution 956x440
run_suite phonehud28_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite phonemove28_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite story29_test
run_suite balance29_test
run_suite battle29_test
run_suite phone29_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite w34a_actionbar_test --rendering-method gl_compatibility --resolution 956x440 -- --graphics=low
run_suite scroll29_test --rendering-method gl_compatibility --resolution 844x390 -- --graphics=low
run_suite menu32_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite a30_test
run_suite b30_test
run_suite c30_test
run_suite d30_test
run_suite decisions31_test
run_suite phoneaim31_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite impact31_test
run_suite render31_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite e31_test --rendering-method gl_compatibility --resolution 844x390
run_suite temple32_test --rendering-method gl_compatibility --resolution 390x844 -- --portrait
run_suite people32_test --rendering-method gl_compatibility --resolution 390x844 -- --graphics=low
run_suite maplayout33_test
run_suite terrain33_test
run_suite mapart33_test
run_suite readability33_test
run_suite w34b_facing_test --rendering-method gl_compatibility --resolution 844x390
run_suite w34c_enemyturn_test
run_suite w41_loadout_test
run_suite w41_skills_test
run_suite w41_menus_test
run_suite w41_battle_test
