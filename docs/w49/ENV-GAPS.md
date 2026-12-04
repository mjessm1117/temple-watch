# W48 environment graphics study — 2026-12-04

**Source:** W47 `9b775d1` (temporary clean clone of remote `main`). The supplied `/home/jess/projects/temple-watch` checkout was on `test/tw-screen-pass-20261201` at `1b5bc44a`, so it was left untouched. Godot 4.7.2. Captures used `--rendering-method gl_compatibility`, forced touch/phone layout, and real window rendering under Xvfb after `--import`, always through `throttled.sh` with a two-worker cap. These are **native Compatibility captures**, not a playable Web export or a phone GPU benchmark.

[Side-by-side contact sheet](shots/w48-env-contact-sheet.jpg) compares W47 with local XCOM 2 references. The snow and Temple home comparisons use different camera types, labeled on the sheet. The XCOM images remain in `/home/jess/projects/tw-reference/` and appear only in this local study sheet. No reference asset was copied into the game repo.

## Ranked gaps at 844×390

Rank is estimated player noticeability in an ordinary phone tactical view, judged against XCOM 2's [iOS tactical 07](/home/jess/projects/tw-reference/phone/2026-11-10-xcom2-ios-07.png), [02](/home/jess/projects/tw-reference/phone/2026-11-10-xcom2-ios-02.png), and [09](/home/jess/projects/tw-reference/phone/2026-11-10-xcom2-ios-09.png). These compare composition and readability, not identical settings or art styles.

| Rank | Gap, evidence, and build direction |
|---|---|
| **1 — Scene massing and backdrop** | [Temple Sweep](shots/tw-temple-sweep-844x390.png) and [Listening Post Interior](shots/tw-web_listening_post_interior-844x390.png) read as exposed rectangular boards. XCOM's phone view breaks the field into rooms, walls, upper edges, and distant layers. The Temple has perimeter columns and stepped tiles, but little enclosure near the squad; Listening Post has almost no wall silhouette in the view. [Dantooine](shots/tw-web_dantooine_crossroads-844x390.png) and [Frozen Watchpost](shots/tw-web_frozen_watchpost-844x390.png) show hard dark border strips rather than a landform or horizon. Add **visual-only** wall fragments, roof/ledge profiles, and terrain edge skirts around existing paths. Keep the rules grid, line of sight, and camera occlusion intact. |
| **2 — Ground and wall material separation** | The brown Temple, charcoal dock, yellow-green plains, and pale snow have distinct palettes, but broad surfaces repeat at one scale; wall, step, and cover faces often blend into the floor. See the 1180×830 [Temple](shots/tw-temple_sweep-1180x830.png), [dock](shots/tw-web_listening_post_interior-1180x830.png), [plains](shots/tw-web_dantooine_crossroads-1180x830.png), and [snow](shots/tw-web_frozen_watchpost-1180x830.png). XCOM shows material edges, roughness, grime, and wear at phone distance. Add two-scale breakup, authored seams/decals in a compact atlas, and separate wall/step roughness. Avoid adding a texture or material per tile. |
| **3 — Lighting, contact shadows, and grade** | The current Low tier switches **all `Light3D.shadow_enabled` off** in `graphics_settings.gd`; the broad ambient fill leaves objects floating on flat ground. Temple amber becomes nearly one value; the dock is so dark that cover and props disappear. XCOM uses directional shadow masses and warm/cool practicals. Strengthen existing cheap contact-darkening and baked/vertex occlusion, tune per-biome key/fill and exposure, and reserve glow for objectives or fixtures. A live shadow option needs a real-device budget check. |
| **4 — Cover and purposeful clutter** | In [Listening Post](shots/tw-web_listening_post_interior-1180x830.png), the repeated dark pillars imply cover but not what kind; in [Dantooine](shots/tw-web_dantooine_crossroads-1180x830.png), small rocks and barrels are scattered without clear groups. XCOM gives cover a readable physical profile and uses street furniture/debris to tell where an encounter is happening. Give half and full cover different silhouettes, arrange noninteractive clutter around cover clusters, and retain the existing blue/yellow rules outline above the art. Do not add pieces that appear to offer cover but do not. |
| **5 — Ambient life** | Static captures cannot prove motion quality, but code does: `map_presentation.gd::weather()` hides its particle node on touch devices, and the Low tier reduces particle amounts. The phone field therefore loses dust/snow/embers that help XCOM scenes feel inhabited. Use a small built-in sprite/mesh atlas for rare near-camera motes and animate existing holo or fixture emissive values; keep particles away from selection outlines and portrait text. |
| **6 — Temple home cutaway** | The [844×390](shots/tw-temple-home-844x390.png) cutaway is compressed under text panels, while the [1180×830](shots/tw-temple-home-1180x830.png) view exposes repeated pale mannequin-like figures and near-identical room modules. XCOM's [base interior reference](/home/jess/projects/tw-reference/app268500-09.jpg) is a different camera, but it shows stronger room identity and lived-in prop groupings. Vary the existing room props, silhouettes, and pools of light; make one recognizable focal point per room. This is a secondary lane after the battle field. |

**What already works:** Four biome palettes, stepped Temple terrain, instanced batching, clear team cyan versus objective gold, basic procedural sky, and a Low-tier contact-darkening pool. The plan should build on these; copying XCOM assets or its exact color scheme is unnecessary.

## Capture inventory and count baseline

All paths are under `shots/`. Draw calls and primitives are Godot `Performance` counters in the native Compatibility capture, including HUD and units. They are **not phone performance measurements**. The additional Temple Extraction pair was captured but its scripted dialogue covers the center, so it was not used for ranking: [844×390](shots/tw-temple_extract-844x390.png), [1180×830](shots/tw-temple_extract-1180x830.png). [A tighter Listening Post frame](shots/tw-web_listening_post_interior-close-844x390.png) confirms the same wall and cover gap.

| View | 844×390 PNG | Draws / triangles | 1180×830 PNG | Draws / triangles |
|---|---|---:|---|---:|
| Temple Sweep, Temple battle hall | [open](shots/tw-temple-sweep-844x390.png) | 94 / 97,423 | [open](shots/tw-temple_sweep-1180x830.png) | 139 / 103,959 |
| Listening Post Interior | [open](shots/tw-web_listening_post_interior-844x390.png) | 92 / 89,573 | [open](shots/tw-web_listening_post_interior-1180x830.png) | 135 / 95,454 |
| Dantooine Crossroads, outdoors | [open](shots/tw-web_dantooine_crossroads-844x390.png) | 130 / 92,735 | [open](shots/tw-web_dantooine_crossroads-1180x830.png) | 133 / 92,741 |
| Frozen Watchpost, outdoors | [open](shots/tw-web_frozen_watchpost-844x390.png) | 131 / 88,803 | [open](shots/tw-web_frozen_watchpost-1180x830.png) | 134 / 88,809 |
| Temple home cutaway | [open](shots/tw-temple-home-844x390.png) | 392 / 171,504 | [open](shots/tw-temple-home-1180x830.png) | 390 / 184,300 |

**Proposed initial budgets, pending real-phone validation:** battle view ≤180 total draw calls, ≤145,000 visible triangles, ≤48 MiB resident environment textures including mips, ≤4 MiB FX atlases, and ≤2 nonshadowing local practical lights in view. These are planning ceilings, not measured safe limits. Keep visual art increments within roughly +40 draws and +40,000 triangles over the baseline. The home cutaway needs a separate ceiling because it already draws about 390 calls; first target ≤420 without adding new room render passes. Check texture memory, WebGL errors, warmth, and visual legibility on real iPhone Safari and Android Chrome before accepting any ceiling or enabling shadows.

## Tool fit and Web export finding

The installed project has `variant/extensions_support=false` and `variant/thread_support=false` in `godot/export_presets.cfg`; no custom Web template is configured. Both `.gdextension` files reference Web `.wasm` libraries that are absent from the W47 checkout. After a successful `--import` (five Terrain3D-related `SCRIPT ERROR` entries, far fewer than the W46 ~775), `--export-release Web` failed at 98% with **`Failed to open .../libeffekseer.nothreads.wasm`** and produced no runnable HTML. See [import log](import.log) and [export log](web-export.log). Godot's [Web export guide](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_web.html) requires Extension Support and Web-compiled libraries; [dlink-enabled templates](https://docs.godotengine.org/en/4.7/engine_details/development/compiling/compiling_for_web.html) are needed for GDExtensions. Thus neither installed graphics extension works in the **current** phone web export. Terrain3D's own [platform guide](https://terrain3d.readthedocs.io/en/1.1/docs/platforms.html) also calls Web exports experimental.

| Tool | Works in current Web build? | Fit for this wave |
|---|---|---|
| Terrain3D 1.1.0 GDExtension | **No.** Web binary absent, extension support off; editor import still reports errors. | Optional offline sculpt/prototype only if the result is baked to ordinary Godot meshes. No runtime dependency in A or B. Test a separate dlink/Web branch before considering C runtime use. |
| Effekseer 1.80.7 GDExtension | **No.** Missing `libeffekseer.nothreads.wasm` blocks export; extension support off. | Author effects offline if useful, then bake to a small flipbook atlas played by built-in Godot particles/AnimationPlayer. No runtime dependency in A or B. |
| Jolt Physics (built into Godot 4.7) | **Engine-supported, not project-runtime-verified** because this export fails before launch. It is the configured built-in module, not the old Jolt GDExtension; see [Godot's Jolt guide](https://docs.godotengine.org/en/4.7/tutorials/physics/using_jolt_physics.html). | Retain for collision/physics. It does not solve environment art or lighting. |
| Built-in Godot Compatibility renderer, MultiMesh, shaders, CPU/sprite FX | **Intended Web path; playable export still blocked by the two installed extensions.** | Primary route: existing `map_presentation`/`map_art_geometry` batching, a few shared materials, simple sky/backdrop meshes, nonshadowing practicals, baked contact cues, restrained FX. |

**Gate before graphics acceptance:** remove or exclude inactive GDExtensions from the Web package and disable their editor plugins for the production Web path; re-import, export, and open a battle on real phones. Merely toggling Extension Support is insufficient with both `.wasm` files missing. Keep any plugin enablement on a separately tested branch.

## Scope choices

| Option | One-line player-visible gist | Scope and recommendation |
|---|---|---|
| **A — Phone readability pass** | “The current boards gain clearer cover, ground variation, and light separation.” | One short wave, 3 lanes; Temple, dock, and plains exemplars plus the Web export gate. Smallest improvement, but the broad empty-stage impression remains. |
| **B — Authored environment kit (recommended)** | “Battles read as distinct Temple rooms, work sites, plains, and snowfields at phone size.” | Two waves, 4 lanes; visual-only architecture profiles, batched thematic prop groups, shared surface atlas/grade, restrained ambient life, and Temple home room variation. Best impact against implementation and Web risk. |
| **C — Full biome rebuild** | “Every battlefield gets a bespoke, layered world and stronger atmosphere.” | Three or more waves, 4 lanes across all map families; starts with B's Web-safe kit, then replaces broad procedural silhouettes and explores GDExtension Web only behind an independent proof gate. Highest art and regression cost; defer until B is measured on phones. |

### A lane leases — 3 disjoint lanes

| Lane | Exclusive file lease | Deliverable and acceptance |
|---|---|---|
| A1 — Physical readability | `godot/scripts/map_art_geometry.gd`, `godot/scripts/map_art_edges.gd`, `godot/scripts/w33c_theme_dressing.gd` | Visual-only wall/edge profiles and distinct full/half cover on Temple, dock, plains. Existing pathing, LOS, click targets unchanged. |
| A2 — Surface and light | `godot/assets/env/terrain.gdshader`, `godot/assets/env/stone.gdshader`, `godot/data/maps/themes.json`, `godot/scripts/gfx_theme_presets.gd`, `godot/scripts/env_art.gd` | Shared roughness/wear and per-biome key/fill/grade; prove cyan/gold selection contrast at 844×390. |
| A3 — Web gate and integration | `godot/scripts/map_presentation.gd`, `godot/scripts/graphics_settings.gd`, `godot/project.godot`, `godot/export_presets.cfg`, `godot/addons/terrain_3d/**`, `godot/addons/effekseer/**`, new `godot/tests/w48a_*` | Clean import/export, connect A1/A2, capture three map pairs, report counters and device check. No plugin runtime dependency. |

### B lane leases — 4 disjoint lanes

| Lane | Exclusive file lease | Deliverable and acceptance |
|---|---|---|
| B1 — Architecture and cover | `godot/scripts/map_art_geometry.gd`, `godot/scripts/map_art_edges.gd`, new `godot/scripts/w48_architecture.gd` | Wall/roof/ledge silhouettes and backdrop skirts for Temple and dock first, plains/snow second; never occlude reachable tiles or imply false cover. |
| B2 — Materials and lighting | `godot/assets/env/terrain.gdshader`, `godot/assets/env/stone.gdshader`, `godot/data/maps/themes.json`, `godot/scripts/gfx_theme_presets.gd`, `godot/scripts/env_art.gd` | Compact shared surface/mark atlas, grade, baked contact cues, limited practical lights. Show ground, wall, cover, unit, and objective separation in all four biomes. |
| B3 — Props and ambient FX | `godot/scripts/w33c_theme_dressing.gd`, `godot/scripts/w23_lightfx_ambient.gd`, new assets under `godot/assets/maps/w48/**` | Instanced clusters near combat lanes; built-in dust/ember/snow or holo flicker. No touch-device blanket hide; no extension dependency; no misleading cover. |
| B4 — Integration, home, Web | `godot/scripts/map_presentation.gd`, `godot/scripts/graphics_settings.gd`, `godot/scripts/campaign/temple_view.gd`, `godot/scripts/campaign/temple_geometry.gd`, `godot/project.godot`, `godot/export_presets.cfg`, `godot/addons/terrain_3d/**`, `godot/addons/effekseer/**`, new `godot/tests/w48b_*` | Wire the kit, remove dead Web plugin packaging, vary visible cutaway rooms, capture four map pairs plus home, run scoped tests, export Web, and measure counts/device checks. |

**B sequence:** Wave 1 establishes the Web export gate and Temple/Listening Post exemplars; Wave 2 applies the kit to Dantooine/Frozen Watchpost and the cutaway, then checks the representative map families. Parallel lanes can work from fixed interface contracts; B4 alone owns the integration file.

### C lane leases — 4 disjoint lanes

| Lane | Exclusive file lease | Deliverable and acceptance |
|---|---|---|
| C1 — World geometry | `godot/scripts/map_art_geometry.gd`, `godot/scripts/map_art_edges.gd`, new `godot/scripts/w48_world_*.gd` | Expand visual-only architecture and distant landform kits to all themes without moving rules tiles. |
| C2 — Art direction | `godot/assets/env/terrain.gdshader`, `godot/assets/env/stone.gdshader`, `godot/data/maps/themes.json`, `godot/scripts/gfx_theme_presets.gd`, `godot/scripts/env_art.gd` | Unified shared atlas, biomes, exposure and lighting; no per-map shader explosion. |
| C3 — Props, FX, home | `godot/scripts/w33c_theme_dressing.gd`, `godot/scripts/w23_lightfx_ambient.gd`, `godot/scripts/campaign/temple_view.gd`, `godot/scripts/campaign/temple_geometry.gd`, new assets under `godot/assets/maps/w48/**` | Distinct prop families and atmosphere, cutaway room identity, all via a built-in fallback path. |
| C4 — Integration and experimental tools | `godot/scripts/map_presentation.gd`, `godot/scripts/graphics_settings.gd`, `godot/project.godot`, `godot/export_presets.cfg`, `godot/addons/terrain_3d/**`, `godot/addons/effekseer/**`, new `godot/tests/w48c_*` | Integrate and budget the built-in kit first. A separate dlink/wasm prototype may test Terrain3D/Effekseer; promote either only after Web export and real-device proof. |

**Shared acceptance for any chosen option:** screenshots at 844×390 and 1180×830 on at least three maps including Temple and outdoors, plus the home cutaway; a passing Web export and phone launch; no cover/LOS/path changes from visual pieces; battle counters within the proposed ceilings or a documented tradeoff; textures inspected for phone memory. Native Xvfb counts can guide the build, but no frame-rate claim should come from WebKit emulation or this desktop renderer.
