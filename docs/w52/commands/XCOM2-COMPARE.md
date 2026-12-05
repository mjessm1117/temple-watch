# W52 command HUD compared with XCOM 2

Scope: Lane 1, based on `ea0fa0e4`, using the external December 5 playability audit and battle comparison. Reference imagery remains outside this public repository. The PNGs here show Temple Watch only.

| Comparison / audit item | Status | Implementation and evidence |
| --- | --- | --- |
| Top 10 rank 1: every available order together | Fixed on tested phone sizes | The bottom grid contains all selected-soldier commands, including disabled skills, items and objective interactions. Each has a numbered glyph and label. No More or Other branch. The grid wraps to bounded rows when a single XCOM-style row cannot fit 44px targets. |
| Top 10 rank 2: direct squad selection | Fixed on tested phone sizes | Persistent initial buttons show AP, ACTED or DOWNED, with a selected border and 44px previous/next controls. The selected-soldier plate includes name, class, HP pips and AP. |
| Top 10 rank 3: compact aim odds | Fixed in focused layout tests | Shooter and target identities, hit, crit and normal damage range share a compact bottom decision band. The former large equation card is hidden. Aim replaces the commands while the footer remains visible. |
| Top 10 rank 4: target arrows and chip | Fixed in focused layout tests | Previous/next and target chip have at least 44px visible touch boxes. Confirm and Cancel keep their positions when cycling targets. |
| Audit Lane 1 / finding 1: scrolling More | Fixed | Available orders remain in the fixed deck. Battle HUD scroll containers have both axes disabled. |
| Audit Lane 1 / findings 2, 15: stacked/clipped decisions | Fixed in focused layout tests | Story choices defer during targeting, details or End Turn confirmation. Decision choices fit a bounded bottom panel, with wrapping rows in portrait. Commands yield that area while the decision is active. |
| Audit Lane 1 / finding 16: opening radio obscures map | Fixed in focused layout tests | Radio/comms use a reserved header line outside the actionable map; long radio copy is truncated there. Narrative decision text wraps fully inside its separate decision panel. |
| Audit Lane 1 / finding 17: oversized aim card | Fixed | Compact aim band leaves the projected target and shooter visible in the tested legal-shot fixtures. |
| Audit Lane 1 / finding 18: End Turn touch | Automated checks only | End Turn stays in the lower-right corner. Remaining AP prompts for confirmation; no AP ends immediately. Physical iPhone touch latency remains unmeasured. |
| Audit Lane 1 / finding 19: hidden objective rule | Fixed | The HUD spells out the enemy-phase hold increment and the mission-specific contested threshold alongside progress and zone counts. |
| Audit Lane 1: FPS/status collision | Fixed | Opt-in FPS sits at the far right of the reserved radio row, separate from status controls. |

XCOM 2 keeps tactical actions and squad state around the edges while the shot composition carries the target. This implementation follows that placement: command grid above a persistent soldier/squad footer, with a temporary aim decision in the same command region. It uses multiple rows on narrow glass so touch targets remain usable. When a full skill set needs a third command row, the camera controls switch to a horizontal row above it; camera framing excludes those controls.

See [VALIDATION.md](VALIDATION.md) for measured runs and legacy-test conflicts. Headless checks do not establish physical iPhone performance. Legacy suites that require the removed More menu or equation card need migration outside this lane's test-file lease.
