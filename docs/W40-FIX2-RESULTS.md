# W40 integration fix 2

Base: `56744f4`. This change repairs the requested integration regressions and updates retired test contracts to W40 behavior. It does not publish or deploy.

## Changes

- Campaign and armory tests now exercise optional S2 training points and preview/confirm instead of indexing the retired linear-promotion array. The loop test closes the saved soldier inspector before using Done. These were the sources of the three blocking script errors.
- Phone objective/badge positioning has one owner. The backup badge refreshes with selection, shows a readable status, and opens the explicit helper picker. The portrait objective stays inside its header with gate HP, hold/stalled progress and zone counts; full details remain tappable. The landscape aim panel grows inward instead of clipping its controls at the screen edge. Odds details fit beside the command column; the armory carousel clears the footer.
- Desktop shows at most five actions plus More. Overflow retains equipped actions, disabled explanations, and chain recommendations. Both the bar and its open sheet fold during aim. The desktop fallback is absent on phones; the separate existing phone command sheet remains available.
- Fresh Padawans retain both automatic Guardian class actions and full Focus after the rank-one base kit is initialized. Trooper basic medkit/frag remain separate from class powers and optional equipment. W40's basic equipment contract is troop-only.
- Research checks cover the 36 legacy definitions, 12 R2 studies, and 29 legacy entries exposed in Advanced. Strategy checks exercise S2 learning/respec and retain training-job coverage.
- The armor-band regression uses an explicit `[4, 6]` damage fixture: armor 2 gives normal `[2, 4]`, critical `[4, 6]`, graze `[1, 1]`. The Legend rescue clock restores the shipped W39 calibration of 24 turns.
- Touch tests measure CSS coordinates rather than mixing backing pixels, scaled HUD coordinates, and a hard-coded multiplier. The camera fixture dismisses the opening radio card before tapping the soldier behind it; normal HUD gesture ownership is preserved.

## Focused verification

All twelve requested non-cinematic suites pass, totaling 2,554 checks:

| Suite | Checks | Final log under `/home/jess/projects/tw-logs/w40/fix2/` |
| --- | ---: | --- |
| campaign | 48 | `final-campaign_test.log` |
| loop | 358 | `final-loop_test.log` |
| armory12 | 74 | `final-armory12_test.log` |
| battle14 | 214 | `battle14-portrait-header.log` |
| hud_night1 | 356 | `hud_night1-r4.log` |
| tap16 | 173 | `tap16-final.log` |
| strategy | 121 | `strategy.log` |
| battle13 | 86 | `battle13-final.log` |
| gear_research | 359 | `gear_research.log` |
| combat7 | 119 | `combat7.log` |
| run | 369 | `run.log` |
| core17 | 277 | `core17.log` |

Rescue bot wins: Story 19/20, Normal 9/20, Hard 4/20, Legend 2/20.

Related checks also pass: Mobile Web 1 (46), Scroll16 (11), W40 Camera (32), W39 Readout (225), W34A Actionbar (136), E31 (15), PhoneUI18 (615), PhoneHUD28 (67), W40 HUD (1,220), W40 Backup (1,121), W40 Loadout (71), W40 Research (215), W40 Skill Tree (601), and W39 Tough (13). The skill-tree hook observations below remain separate from its passing assertions.

At DPR 3, the headless layout tests measure clipped, visible hit rectangles in CSS pixels (logical screen coordinates, not 3× backing pixels):

| Viewport | Tactical minimum | Aim minimum |
| --- | --- | --- |
| 956×440 | 52.8×52.8 | 44.4×48.0 |
| 844×390 | 52.8×52.8 | 44.4×48.0 |
| 390×844 | 52.8×52.8 | 44.4×44.4 |

The old battle14 value of 22.68px measured a projected character body, not a button. Its camera assertions now follow the W40 safe board and opening view while the added assertions directly measure controls.

## Live browser evidence

Desktop WebKit with an iPhone Safari user agent, mobile touch settings and DPR 3 reached the real campaign battle through native, trusted touch input at all three requested sizes. Tactical controls measured at least 52.8 CSS pixels on the short side; aim controls measured at least 44.4. The sampled tactical/aim controls had no clipped buttons or button overlaps. Shoot cancellation preserved AP and ammunition. A 956×440 run selected Doc Bren as Rhal's backup through the scrolling helper picker, entered armed Shoot, and canceled back to available/unspent.

- [Portrait battle and complete header](/home/jess/projects/tw-logs/w40/fix2/browser/verified/390x844-objective/390x844-dpr3-battle.png)
- [All three viewport measurements and touch evidence](/home/jess/projects/tw-logs/w40/fix2/browser/verified/measurements.json)
- [844×390 settled proof](/home/jess/projects/tw-logs/w40/fix2/browser/verified/844x390-settled/844x390-dpr3-result.json)
- [956×440 backup arm/cancel proof](/home/jess/projects/tw-logs/w40/fix2/browser/verified/956x440-backup/956x440-dpr3-result.json)

Landscape evidence uses PCK SHA-256 `a9501f4b59f9f8b2c70014550b472ab43e266410b17b456a1d435c98d7c2f750`. The last portrait-only header correction uses `ba2afc804e23642774138d6c764ab9d1633e9ab9d8dd882fef9601574aa48ccc`; the source manifest records only `hud_phone.gd` changing between them. These are WebKit emulation measurements, not physical iPhone validation. Existing WebKit `glBlitFramebuffer` diagnostics are retained in the console evidence. Loadout input was verified visually where its footer telemetry was stale; the battle/aim measurements above use live HUD rectangles.

## Remaining evidence and limits

- Cine15 remains above its draw ceilings: 115 aim versus 103 allowed, 99 tactical versus 87 allowed. The GLES texture shutdown reports also reproduce on shipped W39. No threshold was relaxed to hide this result.
- The existing next gate entry, `075-jedi18_test`, crashes at line 126 on the retired `row.tree.trunk` data. Both the interrupted base gate and the focused reproduction show it. It is recorded rather than expanded into this fix under the fleet's base-failure rule.
- `w40_skill_tree_test` passes 601 checks but still reports five unresolved integration-hook observations. Passing its exit status does not prove those hooks are complete.
- The optional, ungated `combat7_test -- --bots --legend` remains 0/20 on both shipped W39 and this checkout.
- Full gate: pending. The unchanged inventory has 182 invocations. The background runner and per-suite logs live under `/home/jess/projects/tw-logs/w40/fix2/`; `full-gate.log` records the driver, and `gate-result.json` records the tested commit and completion state. No full-gate pass is claimed here.
