# W52 soldier screen vs XCOM 2

Reference inspected outside this public repository: `app268500-11.jpg` in the private `tw-reference` folder. It shows a large standing armored soldier, a compact inventory column with weapon/equipment silhouettes, and an identity/stat panel with a readable tactical explanation. Its physical armory and lighting make the equipped character the focus. No reference image or asset is copied into this repository.

The promotion comparison follows the requested XCOM 2 mechanics: rank rows, alternative abilities, locked choices, selected-choice highlighting, and a pinned explanation with action cost/cooldown. The inspected private image is an armory image, not evidence of the promotion layout.

| Gap | Before | W52 | Status |
| --- | --- | --- | --- |
| Stable soldier frame | Gear, Team and Skill rearrange the UI; Skill/Team hide the soldier | Same header, soldier rectangle, gear summary, and tab rectangle on all three tabs | Fixed |
| Identity and stats | Name/rank/class and stats occupy the right column | Pinned header with previous/next, name/rank/class, HP/AIM/MOB/WILL/DEF | Fixed; intentionally a phone-width header |
| Persistent loadout | Skill drops the gear list | Weapon/saber, armor, utility and issued basic kit remain visible with icons and names | Fixed |
| Gear swap discovery | Slot → Review options → scroll to list | Slot immediately shows options in the right panel, including effect, equipped-stat delta and availability | Fixed |
| Purchase safety | Existing preview/confirmation transaction | Same transaction; choosing an option previews, footer confirms the displayed price | Preserved |
| Gear dead space | Large unused area under Review options | Two inline options per fixed page, with explicit slot/option page buttons | Fixed |
| Promotion scroll | Tall list cuts off descriptions and later ranks | One rank of up to three choices per fixed page, including automatic class actions and veteran choices | Fixed using the allowed rank-page fallback |
| Understandable abilities | Names/icons only | Visible short effect on every card; full selected description, training/AP/Focus costs, cooldown/charges and prerequisites below | Fixed |
| Locked/selected choices | Difficult to compare while scrolling | Locked plates darken without lowering text contrast; selected plate has a gold border | Fixed |
| Team information | Scrolling roster replaces the actor | Paged teammates with readiness and soldier-specific bond level/points in the same content panel | Fixed |
| Phone targets and contrast | Layout depends on global menu zoom and overflowing containers | Own logical-pixel sizing, 44px minimum targets and 13px minimum text; measured AA contrast | Fixed at tested landscape sizes |
| Entire promotion tree at once | Large unbounded list | All choices are reachable by rank-page buttons, but not every rank is simultaneously visible | Remaining, deliberate phone-space tradeoff permitted by the spec |
| Character/art presentation | Existing stylized model and hangar | Same original game assets; no borrowed XCOM assets | Remaining: cinematic lighting, animation and equipment fidelity are unchanged |

## Local before / after captures

All six images are actual Godot Compatibility renders at 844×390. The before captures were taken from unchanged code after import. The after captures use the same fresh campaign and selected Trooper.

| Tab | Before | After |
| --- | --- | --- |
| Gear | [Before](before-gear-844x390.png) | [After](after-gear-844x390.png) |
| Team | [Before](before-team-844x390.png) | [After](after-team-844x390.png) |
| Skill | [Before](before-skill-844x390.png) | [After](after-skill-844x390.png) |

The screenshot PNGs are documentation, outside Godot's `res://` asset tree. No new game textures or meshes were added.
