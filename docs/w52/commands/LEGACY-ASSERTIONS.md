# Existing assertion deltas

These are unchanged existing suites rerun for this lease. The final counts are in [VALIDATION.md](VALIDATION.md). They are not reported as passing. Many assertions specifically require the removed More/Other path, the old left action column, the old expanded odds panel, or logical dimensions without conversion to visible pixels. Other failures still require integration review; new W52 acceptance tests do not automatically erase a legacy failure.

## Integration review beyond retired layout assertions

- **Shooter framing:** `battle12_test` still reports the shooter’s projected torso point inside the aim strip. The new suite and rendered evidence show both fighters, but that is a weaker criterion than keeping the torso point clear; review camera composition before closing this assertion.
- **Movement cover information:** `phone29_test` expects the old visible odds panel to carry a shield cue during a move preview. That panel is intentionally retired. The old check does not establish that equivalent cover/risk information is readable in the new move presentation; verify the replacement rather than deleting the check.
- **Typography and spacing:** `tap16_test` has 42 baseline failures in other screens. Its added battle failures concern a 14 CSS pixel font floor and 8 pixel gaps. The compact layout deliberately uses tighter spacing and some smaller labels; review those accessibility expectations separately from the verified 44 pixel hit targets.
- **Radio timing:** `w42_text_test` checks that the card is hidden after a 2.7 second wait, while the radio tween’s low-priority path uses a 2.2 second hold plus a 0.7 second fade. The docking location changed; the visibility/timing assertion needs an explicit review, not an assumption that every failure is only geometry.
- **Skill routes:** several old action tests stop at the removed More/Other or margin adapter controls. Migrate those tests to the visible command buttons, then re-run their ability execution assertions. New visibility coverage does not replace every older gameplay assertion.

## d30_test

D30 TEST RESULTS: 21 checks, 6 failures · SCRIPT ERROR: 0 · exit 1.

- D30 (844, 390) Other collapsed by default
- D30 (844, 390) chain ability in MORE
- D30 (844, 390) utility in MORE
- D30 (390, 844) Other collapsed by default
- D30 (390, 844) chain ability in MORE

[Full log](logs/after-d30_test.log): 6 distinct failure/error messages.

## storydelivery22_test

StoryDelivery22: 69 checks, 1 failures; opening taps 6 -> 6; briefing 5 -> 5; debrief 5 -> 5; max words 37 -> 37; max chars 232 -> 232 · SCRIPT ERROR: 0 · exit 1.

- compact two-choice turn prompt

[Full log](logs/after-storydelivery22_test.log): 1 distinct failure/error messages.

## battle12_test

BATTLE12 TEST RESULTS: 22 checks, 1 failures · SCRIPT ERROR: 0 · exit 1.

- phone aim strip clears Republic Soldier

[Full log](logs/after-battle12_test.log): 1 distinct failure/error messages.

## battle13_test

BATTLE13 TEST RESULTS: 100 checks, 10 failures · SCRIPT ERROR: 0 · exit 1.

- phone keeps Move and overflow reachable at turn start
- phone mission objective and turn count fit
- FIRE is reachable at (844, 390)
- phone uses 48 physical pixel icon touch buttons
- phone shows at most five actions plus More

[Full log](logs/after-battle13_test.log): 9 distinct failure/error messages.

## battle19_test

BATTLE19 TEST RESULTS: 153 checks, 23 failures · SCRIPT ERROR: 0 · exit 1.

- BATTLE19: (667, 375) Momentum clears MOVE hint
- BATTLE19: (667, 375) larger existing portrait
- BATTLE19: (667, 375) more list scrollable
- BATTLE19: (667, 375) scroll button exists
- BATTLE19: (667, 375) rifle lower than battle camera

[Full log](logs/after-battle19_test.log): 23 distinct failure/error messages.

## decision22_test

DECISION22 TEST RESULTS: 61 checks, 11 failures · SCRIPT ERROR: 0 · exit 1.

- phone displays large live hit odds: 95% HIT · 4–6 DMG · 1 AP vs 95
- active known aim target keeps odds visible
- PhoneMenu has 44px target at (844, 390)
- UnitPrevious has 44px target at (844, 390)
- UnitNext has 44px target at (844, 390)

[Full log](logs/after-decision22_test.log): 11 distinct failure/error messages.

## decision22_test-portrait

DECISION22 TEST RESULTS: 31 checks, 4 failures · SCRIPT ERROR: 0 · exit 1.

- portrait move cost is visible above tray
- AimStrip aim control inside phone at (390, 844): [P: (8.0, 632.0), S: (374.0, 100.0)]
- aim controls are separate at (390, 844)
- portrait readout clears lower aim controls at (390, 844)

[Full log](logs/after-decision22_test-portrait.log): 4 distinct failure/error messages.

## hud24_test

HUD24: 1629 checks, 3 failures · SCRIPT ERROR: 0 · exit 1.

- HUD24: B1 one portrait odds card
- HUD24: K12 battle settings scroll with touch
- HUD24: K12 iPhone drag scrolls controls

[Full log](logs/after-hud24_test.log): 3 distinct failure/error messages.

## phone26_hud_test

PHONE26: 2986 checks, 68 failures · SCRIPT ERROR: 0 · exit 68.

- HUD has no black circle glyph
- (852, 393) menu touch area
- (852, 393) action touch area move
- (852, 393) action touch area strike
- (852, 393) action touch area push

[Full log](logs/after-phone26_hud_test.log): 68 distinct failure/error messages.

## phone29_test

PHONE29 TEST RESULTS: 235 checks, 8 failures · SCRIPT ERROR: 0 · exit 1.

- PHONE29 FAIL (956, 440) end target
- PHONE29 FAIL (956, 440) preview and confirm show shield cue
- PHONE29 FAIL (844, 390) FORCE PUSH rendered caption inside action track
- PHONE29 FAIL (844, 390) end target
- PHONE29 FAIL (844, 390) preview and confirm show shield cue

[Full log](logs/after-phone29_test.log): 8 distinct failure/error messages.

## phonehud28_test

PHONEHUD28: 67 checks, 1 failures · SCRIPT ERROR: 0 · exit 1.

- landscape map remains free for camera twist

[Full log](logs/after-phonehud28_test.log): 1 distinct failure/error messages.

## phoneui18_test

PHONEUI18 TEST RESULTS: 1588 checks, 20 failures · SCRIPT ERROR: 0 · exit 1.

- PHONEUI18: (844, 390) rendered header at most 62.5 px
- PHONEUI18: (844, 390) swipe plate hit area
- PHONEUI18: (844, 390) actual portrait at least 48 square
- PHONEUI18: (844, 390) strike stays available via column or More
- PHONEUI18: (844, 390) pips inside tray

[Full log](logs/after-phoneui18_test.log): 20 distinct failure/error messages.

## w34a_actionbar_test

W34A: 319 checks, 267 failures · SCRIPT ERROR: 0 · exit 11.

- W34A: (390, 844) EndThreatChip touch target
- W34A: (390, 844) PhoneEndTurn touch target
- W34A: (390, 844) UnitCard touch target
- W34A: (390, 844) CameraRotateLeft touch target
- W34A: (390, 844) CameraCenter touch target

[Full log](logs/after-w34a_actionbar_test.log): 264 distinct failure/error messages.

## w38bar_test

W38 BAR RESULTS: 46 checks, 13 failures · SCRIPT ERROR: 0 · exit 1.

- collapsed Other initially visible
- Back initially visible
- objective pinned in initial view
- fixture has at least three usable contextual actions: []
- unavailable objective is genuinely disabled

[Full log](logs/after-w38bar_test.log): 13 distinct failure/error messages.

## w40_hud_test

W40 HUD: 1032 checks, 143 failures · SCRIPT ERROR: 0 · exit 1.

- (1426, 1003) selected Kira status shows name/HP/armor
- (1426, 1003) status updates damage
- (1426, 1003) status updates heal
- (1426, 1003) selected Rhal status shows name/HP/armor
- (1426, 1003) selected Medic status shows name/HP/armor

[Full log](logs/after-w40_hud_test.log): 116 distinct failure/error messages.

## w41_battle_test

W41 BATTLE: 271 checks, 31 failures · SCRIPT ERROR: 0 · exit 1.

- empty projected margins activate controls
- W41 BATTLE: empty projected margins activate controls
- one action layout visible
- W41 BATTLE: one action layout visible
- Margin_wait reachable before touch

[Full log](logs/after-w41_battle_test.log): 56 distinct failure/error messages.

## w42_text_test

W42 TEXT: 146 checks, 6 failures · SCRIPT ERROR: 0 · exit 1.

- W42 TEXT: (844, 390) card sits in top battlefield margin
- W42 TEXT: (844, 390) card fades after about 2.5 seconds
- W42 TEXT: (956, 440) card sits in top battlefield margin
- W42 TEXT: (956, 440) card fades after about 2.5 seconds
- W42 TEXT: (1180, 830) card sits in top battlefield margin

[Full log](logs/after-w42_text_test.log): 6 distinct failure/error messages.

## tap16_test

TAP16 TEST RESULTS: 180 checks, 80 failures · SCRIPT ERROR: 0 · exit 1.

- TAP16 FAIL /root/RescueMission/@CanvasLayer@69/@Control@70/PhoneBattleHUD/PhoneEndTurn: battle font below 14 CSS pixels
- TAP16 FAIL /root/RescueMission/@CanvasLayer@69/@Control@70/PhoneBattleHUD/SquadStrip52/SquadMember0: battle font below 14 CSS pixels
- TAP16 FAIL /root/RescueMission/@CanvasLayer@69/@Control@70/PhoneBattleHUD/SquadStrip52/SquadMember1: battle font below 14 CSS pixels
- TAP16 FAIL /root/RescueMission/@CanvasLayer@69/@Control@70/PhoneBattleHUD/SquadStrip52/SquadMember2: battle font below 14 CSS pixels
- TAP16 FAIL /root/RescueMission/@CanvasLayer@69/@Control@70/PhoneBattleHUD/SquadStrip52/SquadMember3: battle font below 14 CSS pixels

[Full log](logs/after-tap16_test.log): 80 distinct failure/error messages.
