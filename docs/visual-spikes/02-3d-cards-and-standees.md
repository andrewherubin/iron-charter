# Visual Spike 02 — 3D Cards and Standee Miniatures on the Arena Board

**Status:** Visual/technical spike report only. Nothing in `src/`, `data/`, `tests/`, `project.godot`, or existing docs was changed; no branch, commit, or push was made.
**Snapshot examined:** `main` at `53f1722` (2026-12-28), Godot 4.8, GL Compatibility, reset alpha cutover in progress (65 cards / 10 Leaders / 10 Doctrines / 13 keywords; 45 Unit designs, 10 Leaders, 2 tokens in the dev bundle; legacy 56-card pool still live until RESET-50).
**Designer request:** incorporate 3D models for cards so that, for example, Units stand up as 3D models on the board, for much better table presence without a 3D rules-engine rewrite.
**Designer clarification folded in:** free (no-cost) external libraries, addons, tools, asset packs, AI generators, fonts, icons, and VFX are explicitly allowed, with licence/attribution/redistribution terms and non-free traps flagged. Repository licence is not chosen yet (`U-01`), so every third-party item is assessed for how it interacts with an undecided licence.

**Classification key (per `DECISIONS.md`):** **Established**, **Proposed** (recommendation awaiting designer acceptance), **Unresolved** (needs a designer decision), **Implementation choice** (agent-owned technical call). Everything recommended below is **Proposed** unless marked otherwise; the implementation mechanics are **Implementation choice** if the designer approves the direction. This report is not legal advice: licences change and should be re-read at download time.

**Inputs read:** `AGENTS.md`, `ARCHITECTURE.md`, `DECISIONS.md` (targeted), `TESTING.md`, `project.godot`, `.gitignore`, `.gdlintrc`, `tools/ci.py`, `tools/ci_smoke.gd`, `docs/design-brief.md`, `docs/design-reset/FACTION_VISION_OVERVIEW.md`, `docs/design-reset/reset-alpha-pool.md`, `src/core/state/player_view.gd` (targeted), `src/ui/boot.gd` (targeted), `src/ui/arena_view.gd`, `src/ui/arena_layout.gd`, `src/ui/board_view.gd`, `src/ui/card_widget.gd`, `src/ui/card_presentation.gd`, `src/ui/card_type_decor.gd`, `src/ui/theme.gd`, `src/ui/ui_motion.gd`, `src/ui/arena_feedback.gd`, `src/ui/ui_presenter.gd` (targeted), `src/ui/backdrop.gd`, `src/ui/emblem.gd`, `tests/unit/architecture/reset22_ui_boundary_test.gd`, `tests/unit/architecture/reset31_slice_boundary_test.gd`, `tests/unit/architecture/seeded_randomness_test.gd`, `tests/unit/ui/slice_presentation_smoke_test.gd`.

---

## 0. Executive summary

1. **Recommendation: Option C — a single shared 3D "standee stage" layered behind the existing 2D Arena, with 2D stat plates remaining the interactive and readable surface.** One `SubViewport` renders all battlefield Units and Leaders as chunky low-poly miniatures on a dark table plane. The existing 2D `UiCardWidget` stays the hit target, drag source, drop target, hover-zoom trigger, and source of P/T + status chips. Hand, piles, Leader/Doctrine slots, Operations, Infrastructure, pending-decision UI, and the zoom card all remain 2D cards.
2. **Why not the alternatives.** A full 3D table (option A) re-implements every input, text, and readability problem the current Arena already solved. One `SubViewport` per unit/card (option B) multiplies render targets and 3D passes per board and breaks down when Muster/Assemble/Conscription flood the board with tokens. Option D (pre-rendered 2D sprites of 3D models) is the zero-risk fallback and shares the same art pipeline and metadata manifest; it is the fallback ladder's second rung.
3. **The project's current GL Compatibility renderer is sufficient for this style.** Compatibility supports core 3D, MSAA 3D (no alpha-to-coverage), SSAA, directional/omni/spot lights with shadows (multi-pass; keep to one shadowed light), simplified glow, and — new in 4.8 — decals. It lacks FXAA/SMAA/TAA, PCSS, contact shadows, and SSAO-quality post effects; the miniature look should rely on flat/vertex-colour materials, one warm key light, ambient fill, and cheap blob shadows rather than on post-processing. Keep `gl_compatibility`; do not switch the whole project to Forward+ for this feature.
4. **The layout has room for ~4–5 standees per side before horizontal scroll.** At 1280×720 logical, each side's board area is roughly 210 px tall; the Units lane content is roughly 500–530 px wide × 120–135 px tall (current battlefield card = 100×116 × `_ui_scale`). A standee must read at about 90–125 px tall, which strongly favours exaggerated, chunky tabletop-miniature proportions over realistic ones.
5. **Zero rules coupling.** The stage consumes only what `UiArenaView.update_view` already receives (`PlayerView` card dictionaries + content definitions). Model metadata lives in a UI-only `data/visual/standees.json` manifest, is never sent to clients/AI, never enters `content_hash`/replays/`PlayerView`, and is not part of the content compiler. Missing manifest entries degrade to a generic primitive; disabled/headless/reduced-motion paths fall back to today's 2D cards.
6. **Pilot plan.**
   - **Phase 0 — blockout quick win (S, 2–4 dev days, zero art):** single `SubViewport` stage with primitive-built standees (cylinder base + capsule/box body + sphere head, faction colour), 2D `UiCardWidget` standee-plate mode, sync/reconcile, spawn/attack/hit/death motions, `--standees=on|off|auto` flag, headless guard, and benchmark.
   - **Phase 1 — vertical-slice pilot (M, ~2–3 weeks with art):** 13 real low-poly GLBs (5 faction line archetypes, 1 heavy construct/artillery body, 5 Leaders, 2 tokens) from original/CC0 kitbash, manifest, full event mapping, reduced motion, perf + readability pass with the designer.
   - **Phase 2 — rollout (L, art-dominated):** all 45 Units + 10 Leaders + 2 tokens through ~15–20 kitbash archetypes; optional infrastructure props; polish; optional bake of 8-direction sprites (option D) as a quality/performance insurance policy.
7. **Free tooling/free assets are sufficient; no paid dependency is needed.** Primary stack: Godot 4.8 built-ins (glTF import, `SubViewport`, `Tween`, `MultiMeshInstance3D`), **Blender** and/or **Blockbench** (GPL tools; outputs are yours), **glTF-Transform** (MIT, optional), **Kenney / Quaternius / KayKit CC0 packs** for prototype bodies, props, and bases, **Google Fonts OFL** and **game-icons.net CC-BY** for UI polish, and optionally **Phantom Camera** (MIT) or **Effekseer** (MIT, GDExtension) later. AI 3D generators are optional ideation only: TripoSR/TRELLIS/TripoSG are MIT, while Stable Fast 3D, Hunyuan3D, Mixamo, Sketchfab NC assets, and free tiers of hosted generators carry restrictions that are poor fits for an undecided repo licence.
8. **Decisions needed from the designer** (see §7): standee scope (Units + Leaders only), art-direction sign-off, camera feel, token treatment, animation intensity, whether CC-BY attribution is acceptable under the future repo licence, and who authors the models.

---

## 1. Current state and goal framing

### 1.1 What exists today (measured from the snapshot)

| Area | Current state | Consequence for 3D |
| --- | --- | --- |
| Renderer / display | `project.godot`: Godot 4.8, `rendering_method="gl_compatibility"` (desktop and `.mobile`), `gl_compatibility` feature tag; 1280×720 logical viewport; fullscreen (`mode=3`); `canvas_items` stretch, `expand` aspect; clear colour `Color(0.055, 0.06, 0.075)`. | 3D is available; stay renderer-agnostic. Logical resolution stays 720p high; physical resolution scales with the monitor, so the 3D viewport must render at physical pixel scale to stay crisp. |
| Arena structure (`arena_layout.gd`) | `UiArenaView` (a `Control`) builds everything in code: top-level `VBox`: opponent bar (34 px), opponent `BoardMat` side area (min 152, expand), center bar (40), player side area, player bar (34), hand panel (min 114). Side areas hold Leader/Doctrine support (198 px), Units lane (stretch 1.45), Infrastructure lane (min 140, stretch 1.0), Operations lane (154 px), and a 56 px support strip. | Two side rows (opponent above, human below). Units lane is the natural 3D window. All other lanes are dense 2D text/small cards. |
| Units lane geometry | `make_section(..., scrollable=true)` wraps lane content in a horizontal `ScrollContainer`; battlefield cards are `UiCardWidget.Mode.BATTLEFIELD` at 100×116 × `_ui_scale` (plus hover growth). `_compute_ui_scale()` = `clamp(arena_height / 648, 0.85, 1.8)`. At 1280×720 the arena is ~664 px tall, each side area is ~210 px, lane content is ~500–530 × ~120–135 px: **about 4–5 cards visible before horizontal scroll**. | Standees must be designed for ~95–125 px screen height. Horizontal scrolling must move standees with the widgets (or lanes must be restructured later). |
| Card rendering (`card_widget.gd`) | Custom `_draw()` cards, no card art textures: frame, cost cluster, type ribbon, emblem, compact keyword chips, P/T badge, status chips, hover zoom (`Mode.ZOOM` 330×462 rendered on hover in `UiArenaView`). Dragging uses Godot's built-in drag system (`_get_drag_data`/`force_drag`, `_can_drop_data`, `_drop_data`). Signals: `clicked`, `hover_changed`, `dropped_on`. | Keep this widget as the hit target and rules-text surface. A standee-plate mode is a small addition, not a replacement. |
| Other card-like zones | Hand cards 92×106 (logical draw 82×92); piles (`Mode.PILE` 40×48 previews); Operations `Mode.MINI` 34×46; Doctrine/Leader slots `Mode.COMMAND` 96×110; Leader deployed on the battlefield renders in the Units lane. | Hand/piles/Operations/Infrastructure/Leader-zone stay 2D. A deployed Leader is a battlefield Unit-like permanent and belongs in the 3D stage. |
| Update model (`arena_view.gd`) | `update_view(...)` takes a full snapshot every time, calls `UiArenaFeedback.capture_previous()` (snapshots widget centres), then clears and **rebuilds every widget** (`_clear()` + `queue_free()`); resize re-invokes `update_view`. | Any 3D stage **must keep persistent nodes keyed by `instance_id` and reconcile diffs**, not rebuild on each view update. Widget rects are only valid after container layout, so standee sync is deferred until layout settles. |
| Feedback / motion | `UiMotion.plan_feedback(events)` is a pure, headless-testable planner (spawn, move, processed, draw, attack, block, damage_unit, damage_player, destroyed, sacrificed, leader_left, exile, return, reclaim, token_removed, pinned, shield, debt, doctrine, ability, life, resource, phase). `UiArenaFeedback.play()` executes 2D primitives (pop, pulse, flash, shake, floating text, beam) using `_card_widgets` and `prev_widget_centers`. | Add a standee dispatch beside the 2D effect execution; keep `plan_feedback` as the single event→presentation mapping. Motion timing is UI-only and non-blocking. |
| Visual identity | Procedural dark-industrial theme (`theme.gd`): deep slate panels, amber accents, faction colours in `ui_presenter.gd` (industry orange `#F29E59`, military red `#E67373`, commerce gold `#F2D973`, government blue `#8CC7F2`, underworld violet `#B89EF2`, generic warm grey `#C7BDA3`). Procedural faction emblems (`emblem.gd`) and gradient/gear backdrop (`backdrop.gd`). | Faction palette and emblem shapes already exist and should drive miniature plinths and colour blocking. |
| Assets | `assets/` contains only the app icon (`icon.png/.ico/.svg` + `.import`). No 3D assets, no model pipeline, no `*.glb`, no fonts. | This would be the first art-asset pipeline in the repo; conventions and licence records must be set up with the first asset. |
| Tests / CI | Headless runner (`tests/run_tests.gd`); UI tests instantiate `UiArenaView.new()` without adding it to a tree and `free()` it; `reset22_ui_boundary_test.gd` forbids rules computations in listed UI files and requires pure helpers to extend `RefCounted` with no core imports; `seeded_randomness_test.gd` bans unseeded RNG/time in `src/core`; `ci_smoke.gd` asserts **zero autoloads** and instantiates `boot.tscn` headlessly; `quality-gate` runs `gdformat --check src tests tools`, `gdlint src tests tools` (max line 120), headless `--import`, tests, and smoke. | New UI code must be typed, formatted, headless-safe (no `SubViewport`/GPU dependency when headless), add no autoloads, and keep all pure planning/mapping in `RefCounted` helpers that are unit-testable synchronously. |
| Multiplayer scope | Current Arena renders two sides (human + one opponent via `UiDragDrop.other_seat`). 3–6 seat readability is a broader pre-existing UI issue. | Standee stage mirrors the current 2-side presentation; it does not solve multi-seat layout and does not need to. |

### 1.2 What "3D cards / standees" could mean

Three different ideas hide behind the request. They have very different costs:

| Interpretation | Description | Fit for Iron Charter |
| --- | --- | --- |
| **3D card slabs / full 3D table** | Cards themselves are 3D objects (thick card meshes with texture faces) in a 3D scene; camera orbits; board is a 3D table; hand and piles are fanned meshes. | Poor as a first step. Rules text must stay crisp and instantly readable; 65 cards × two faces at readable texel density, 3D text or per-card textures, raycast drag-drop, piles, zoom… this is a different game client, not a presentation upgrade. |
| **3D standee miniatures on bases** | Each deployed Unit/Leader is a small physical-feeling miniature on a faction base, standing on the tabletop aligned with its lane; cards in hand/zones stay 2D. | **Best fit.** It directly delivers "units stand up 3D models on the board" and tabletop presence, leverages the Unit-forward reset (24–27 Units per Standard deck), and leaves the proven 2D HUD untouched. |
| **3D card tilt / foil / parallax on hover** | Cards tilt in 3D or have foil shimmer on hover/zoom. | Low value vs cost. Requires rendering each card face into a texture (SubViewport or baked art), which doesn't exist today (cards are drawn procedurally). Defer; a 2D lift/glow (already partly present) is cheaper. |

**Recommended scope (Proposed):**

| Surface | Presentation | Why |
| --- | --- | --- |
| Battlefield **Units** (incl. tokens) in both Units lanes | **3D standee miniature** from the single shared stage + 2D stat plate (name, P/T, status chips, selection/playable/target outlines). | Primary board presence; the request; largest number of objects. |
| Battlefield **Leaders** | 3D standee, ~1.25× scale, 1.35× plinth, unique silhouette; remainder of card data stays on the 2D plate + hover zoom. | Leaders are Units on the board (I-32); they should feel like the centrepiece. |
| Hand, deck, graveyard, exile, processing, Operations, Leader Zone, Doctrine, **Infrastructure lane** | **2D exactly as today.** | Text density, small sizes, face-down/hidden states, and infrastructure's card-like mechanics; zero risk. |
| Hover zoom, pending decisions, combat preview, centre bar, log, setup, game-over | **2D exactly as today.** | Reading and decisions stay in the existing, tested UI. |
| Hover/selection/targeting glows | 2D outlines around the standee plate footprint in v1; optional subtle 3D rim/tint in Phase 2. | 2D state is authoritative and readable on any renderer. |

### 1.3 Boundaries this spike does not cross

- **No core, content-schema, action-protocol, projection, RNG, replay, or hash changes.** The stage is `src/ui/`-only; it imports no `res://src/core/` modules and performs no rules computation (same contract as `reset22_ui_boundary_test.gd`).
- **No hidden-information change.** Face-down Operations never appear on the stage; only public/known battlefield cards are rendered. Nothing new is sent to clients or AI.
- **No fixed-timestep / deterministic-rules impact.** All motion is presentation only; no test depends on animation timing. Pure standee helpers are deterministic functions of their inputs (no `randi()`, no clocks).
- **No new autoloads or required addons.** `ci_smoke.gd` asserts zero autoloads; the recommended path uses only engine features and committed `.glb` files.

---

## 2. Option comparison

| Criterion | **A. Full 3D table scene** | **B. 2D UI + SubViewport/ViewportTexture per unit/card** | **C. Hybrid: one 3D stage layer + 2D HUD/plates** | **D. 2D sprites pre-rendered from 3D models** |
| --- | --- | --- | --- | --- |
| Visual impact | Highest: unified 3D world, real lighting, camera move | Medium-high: each unit is real 3D, but isolated; no shared table, lighting is per-box | High: real 3D minis, shared lighting/shadows/depth/animation on one table, aligned to lanes | Medium: looks 3D, but static rendering (no live light/tilt); lunge/topple need extra baked frames or 2D transform hacks |
| Implementation effort | XL: new scene, input/picking, layout, card text in 3D, piles, zoom, accessibility, tests | M–L: viewport lifecycle per widget, per-card texture registration, drag-preview/zoom reuse, token floods | **M**: one viewport, one stage node, plate mode in existing widget, reconcile + motion, fallback | **S–M**: 3D art shared with C; bake pipeline + `Sprite2D`/`TextureRect` state; trivial engine side |
| Asset cost | Same models + 3D/2D card faces, table set, camera polish | Same models; per-unit viewport framing logic | Same models; table plane + plinth/ring parts | Same models + render/bake script (Blender or Godot tool viewport) |
| Performance | Medium: fine on dGPU, risky on iGPU at 720p+ with 3D UI text; Compatibility weaker at many lights/transparent surfaces | **Poor–medium:** N render targets (each 128×160-ish) + N 3D passes + N camera/light setups; worst on Compatibility multi-pass; pathologically bad with 10+ tokens per side | **Excellent:** 1 render target, 1 camera, 1 shadowed light max, 20–40 small meshes (~10–30k tris), token `MultiMesh` | **Best:** plain 2D textured quads or Controls, zero 3D per frame |
| Input / drag-drop / targeting | Everything rewritten (raycast picking, hover, drag threshold, previews, drop zones) | Per-widget `SubViewportContainer` input forwarding quirks; drag previews of 3D views; double hit-testing | **Unchanged:** 2D `UiCardWidget` hit rect stays authoritative; no 3D physics picking; all existing drag/drop/click/combat staging code works | Unchanged 2D |
| Readability | Hardest at 100 px card sizes; rules text in 3D is poor | Good: card face stays 2D, art/standee is inset | **High:** 2D plate shows P/T + chips at readable size; hover zoom shows the full card; 3D is flavour + gestalt | High (same plates), but fewer visual state cues |
| Testability | Low: nearly every UI test assumption changes | Medium: pure helpers testable, but more scene surface; viewport creation in headless needs gating | **High:** pure catalog/layout/motion/sync helpers unit-tested headless; stage gated off headless; existing UI tests untouched | Highest: fully 2D, sprite lookup pure |
| UX complexity | High: camera, depth ambiguity, hover intent, zoom conflicts | Low–medium | Low–medium: same interactions as today; new setting on/off; opponent/player rows aid orientation | Lowest |
| Renderer risk | High | Medium–high (viewport edges/transparency across renderers) | **Medium–low**, with a hard 2D fallback switch | None |
| Verdict | Reject for now | Reject as default (optional single zoom-preview viewport later) | **Recommended** | **Recommended fallback** (same art/manifest pipeline) |

### 2.1 Why not per-unit `SubViewport`s (option B) — the arithmetic

A per-unit `SubViewport` costs, per standee: a render target (colour + depth) cleared and re-rendered every frame, a camera, viewport setup/state changes, and post-render texture bind. In Godot 4 with Compatibility, each such viewport is a separate 3D pass, and shadowed lights are multi-pass. A typical board shows 4–10 permanents per side; a token turn (Tax Assessor Muster 2, Charterworks Crew Assemble 2, Conscription Drive 2 Conscripts, Rolling Line 2 Citizens, Fallback 1–2) can momentarily double that. At 24–40 active viewports the per-frame overhead and GPU-state churn dwarf the cost of drawing 24–40 tiny meshes once. Option C renders the same meshes in **one** pass into **one** target. Per-card viewports are only attractive if standees must sit inside rigid card rectangles, which is exactly what the standee design avoids.

### 2.2 Why not a full 3D table (option A)

The current 2D Arena encodes a lot of playtested UX: custom-drawn card faces with fitted rules text, fitted fonts, cost pips, type ribbons, compact keyword chips, P/T badges, status badges, hover zoom, pile previews, drop zones, combat staging, decision prompts, and ~20 UI test files. Option A throws all of that into question to gain depth the tabletop standee layer already provides. It is a post-alpha/client-rewrite conversation, not a visual spike.

### 2.3 Recommended path and fallback ladder

```text
Phase 0 blockout (primitives, single stage, plates)
      │  reads well + hits budget?
      ▼
Phase 1 pilot (13 real models, both sides, full event mapping)
      │  designer approves + 60 fps on target class?
      ▼
Phase 2 rollout (57 designs via kitbash) ──► polish (optional infra props, 3D rim cues)
      │
      ├─ performance/quality shortfall? ──► Option D: bake 8-direction sprites from the same models
      │                                      (one switch in UiStandeeLayer; 2D-only rendering)
      └─ any failure / user setting Off / headless ──► today's 2D card faces (zero regression)
```

All three rungs are controlled by one setting/CLI flag (`--standees=auto|on|blockout|sprites|off`, **Proposed**) and one `UiStandeeCatalog` resolver, so fallback is never a rewrite.

---

## 3. Art and asset direction for 3D Units

### 3.1 Style target: chunky tabletop miniatures in a dark-industrial diorama

- **Read as physical miniatures on a table, not as realism.** 2.5–3 heads tall (heroic-brute proportions), oversized heads/hats/hands/props, thick simple forms, faceted low-poly surfaces (flat shading on purpose), exaggerated silhouette readable as a black shape at 100 px.
- **Non-photoreal, flat/vertex-colour PBR:** matte painted-miniature look. Roughness 0.8–0.95; metallic 0–0.25 only on small trims; no albedo/normal/ORM texture maps for line units; tiny emissive accents only (furnace glow, lantern, visor, seal glyph). No photoscanned textures, no realistic PBR, no subsurface.
- **Miniature-plinth presentation:** every standee stands on an integral base (round/gear/square/hex/coin/shard by faction), which is also the natural place for faction colour, leader/token distinction, and status markers. The base hides feet issues, makes "board game mini" read instantly, and gives shadow/blob contact.
- **Size in world units (suggested):** 1 unit = 1 m of "table space", table plane at y = 0; line unit ≈ 0.55 wide × 1.35 tall on a 0.42-radius base; Leader ≈ 0.75 × 1.75 on a 0.56-radius base (double rim/plaque); tokens ≈ 0.95 tall on a 0.30-radius base. These sizes are tuned so the camera (§4.3) lands them at roughly 95–120 px (line), 125–150 px (Leader), 65–80 px (token) at 1280×720 logical.
- **Two doorways:**
  - **Original/kitbash (recommended final art):** bodies, heads, hats, and props built in Blender or Blockbench from primitives and modular parts, faction-coloured with vertex colours. Full control, coherent silhouettes, CC0/original provenance.
  - **CC0 pack bridge (fast start):** Kenney, Quaternius, or KayKit miniatures can serve as Phase 1 stand-ins (retextured/repainted to faction palettes) while original kitbash parts are built. Their proportions are more "cute game character" than "dark-industrial miniature", so treat them as scaffolding, not final identity.

### 3.2 Faction silhouettes, materials, bases (based on the alpha pool and existing palette)

| Faction | Accent (from `ui_presenter.gd`) | Silhouette / posture | Materials & motifs | Base shape | Representative alpha Units → archetype |
| --- | --- | --- | --- | --- | --- |
| **Government** — "Law made real" | Blue `#8CC7F2` | Tall, upright, symmetrical, composed; vertical staffs, scrolls, seals | Pale stone-blue cloth, steel-blue armour, brass seal/gavel, parchment, small lantern of office | **Square plinth**, beveled, blue rim | Tax Assessor, Census Clerk, Assessment Auditor, Grand Assessor → *robed official / clerk with ledger*; Pound Warden, Ward Constable, Circuit Reeve, High Constable → *constable with domed helmet, truncheon & ward-shield*; Street Works Crew → *public-works labourer with shovel/bucket & blue armband* (cross-faction kit) |
| **Military** — "Organized force" | Red `#E67373` | Broad, angular, square shoulders; banners, shields, long weapons | Crimson greatcoats, gunmetal armour, tan leather; brass gorgets; banner poles | **Hexagonal plinth**, red rim | Checkpoint Guard, Rampart Captain → *shield guard / captain with tower shield & spear*; Ramshead Sapper, Breach Column → *sapper with ram-head hammer/charge satchel*; Standard Bearer, Field Adjutant → *officer with banner/gorget*; Ration Runner, Supply Sergeant → *runner/quartermaster with pack & canteen*; Siege Bombard → *crew-served bombard (miniature + barrel)* |
| **Industry** — "Productive conversion" | Orange/amber `#F29E59` | Stocky, grounded, top-heavy props; goggles, aprons; big tools | Brass/copper, dark iron, soot, rivets, furnace-orange emissive vents, steam-pipe backpacks | **Cog/gear ring base**, amber rim | Line Crew, Shift Bell Crew, Charterworks Crew → *crew worker with mallet/wrench & flat cap*; Rivet Fitters, Chopshop cross-kit → *fitter with rivet gun & goggles*; Boiler Tender → *tender with furnace poker & glowing boiler canister*; Crane Overseer → *overseer with hook-staff/cane*; Acquisition Broker → *broker with coin satchel*; Demolition Frame, Cogwork Leviathan → *walker construct / heavy automaton with piston arms* |
| **Commerce** — "Exchange and obligation" | Gold `#F2D973` | Lean, neat, upright; top hats, waistcoats, ledgers, strongboxes | Mustard-gold cloth, brass trim, ink-black ledger covers, coin stacks, paper | **Coin/diamond plinth**, gold rim | Notice Server, Ledger Runner, Collection Agent → *clerk/runner with ledger & satchel*; Repossession Crew, Consolidator → *burly mover/enforcer with crate, ledger-chain & club*; Bond Enforcer → *enforcer with debt-token chain*; Ledger Auditor, Arrears Adjudicator → *auditor with spectacles, abacus & scales*; Principal Receiver → *magnate with top hat & strongbox* |
| **Underworld** — "Favors and leverage" | Violet `#B89EF2` | Crouched, asymmetric, hooded/cloaked; low centres of gravity; lanterns | Dark leather, patched cloth, ash/soot, violet phosphor lanterns and embers | **Irregular shard/octagon slab**, violet rim | Grave Runner, Sootline Lookout → *hooded runner/lookout with lantern & spade*; Lantern Row Recruiter → *recruiter raising a lantern on a pole/placard*; Wharf Tallyman → *tallyman with slate & wharf hook*; Dockside Bagman → *bagman hauling a sack*; Tallyhouse Enforcer, Harbor Fixer → *enforcer/fixer with chain, cosh or wrench in long coat*; Cinder Row Reckoner → *ash-masked reckoner with glowing ember lantern* |
| **Tokens** | Warm grey `#C7BDA3` / red-orange conscript accent | **Citizen:** small plain civilian, neutral stance, no faction colour. **Conscript:** small soldier, hunched forward, cap/armband, tiny flag or pointed rifle. | Cheap, matte, minimal; single mesh each; emissive none | **Plain round token disc**, thin rim (warm grey / orange) | `citizen_token`, `conscript_token` (1/1; shared mesh per type, owner/faction colour on the rim only if needed) |
| **Leaders** (10) | Faction accent + **brass/gold double rim** | 1.25× scale on 1.35× plinth; unique hat/headgear + signature prop + one idle flourish | Faction palette plus a gold/brass band and one emissive or moving element | **Larger faction base with plaque/double rim** | Magistrate Aldous (gavel + scale); Master of Works (compass/plumb + blueprint roll); Marshal Vane (sabre + command banner); Intendant Harrow (ledger + seal staff); Foreman Kessler (hammer + megaphone/whistle); Director Maren Holt (blueprint + cane); Bailiff Sera Quill (writ scroll + quill/baton); Guildmaster Orla Vey (coin scale + cane); Broker Vex (lantern-cane + coin); Dockboss Sable (anchor-chain hook + heavy coat) |

That gives **57 unit-like designs** (45 Units + 10 Leaders + 2 tokens) from roughly **15–20 modular body/head/prop archetypes** plus 10 bespoke Leader builds — not 57 independent sculpts. Kitbash parts:

- **Bodies (≈8–10):** upright coat/robe, stocky worker, armoured guard, seated/robed official, hooded crouch, lean runner, burly enforcer, heavy construct chassis, small token civilian, small token soldier.
- **Heads/hats (≈10):** domed constable helmet, officer cap, top hat, flat cap + goggles, hood, official wig/chain of office, ash mask, bare simple head (3 variants), construct sensor head.
- **Props (≈14):** ledger/scroll, banner pole, tower shield, spear, ram hammer, wrench/mallet, shovel/bucket, lantern (pole/hand), sack/crate/strongbox, gavel, scales, hook/chain, cane, boiler canister.
- **Bases (6):** faction-specific unit plinth, leader double plinth, token disc, generic fallback.

### 3.3 Detail levels and budgets

| Class | Triangle budget | Materials | Texture maps | Approx. GLB size | Per-side count |
| --- | --- | --- | --- | --- | --- |
| Token (Citizen / Conscript) | 150–300 tris | 1 | none (vertex colours) | ≤ 10 KB | up to 10+ via `MultiMesh`/pooling |
| Line Unit | 400–900 tris | 1 vertex-colour material (+ optional shared emissive override) | none | ≤ 30 KB | 4–10 typical |
| Leader | 1,200–2,500 tris | 2 max (body + emissive prop/trim) | none | ≤ 60 KB | 1 |
| Base/plinth | 40–120 tris (merged into model; shared fallback mesh) | shares body material | none | — | — |

No LOD chain is needed at these counts; decimation is only a cleanup tool if a generated/kitbash mesh overshoots (Blender Decimate modifier). If a lighting/texture pass later wants a palette atlas, cap it at 64×64 (nearest or linear) shared by all models.

### 3.4 Visual state cues: 2D is authoritative, 3D embellishes

| Game state (from `PlayerView` card dict) | 2D plate (must always show) | 3D standee (optional, secondary) |
| --- | --- | --- |
| Ready | READY chip / plate accent | Upright idle sway |
| Committed (exerted / attacked) | COMMITTED chip | Slumped/leaning pose, slightly rotated, dimmer rim |
| Summoning sick | SICK chip | Slight wobble/desaturated rim (do not rely on colour alone) |
| Pinned | PINNED chip | Locked-down slump + amber ring pulse on base |
| Damage > 0 | P/T in remaining-toughness form, red tint, DMG chip | Recoil when damaged; persistent low red base glow at lethal-1 |
| `+1/+1` counters | Counter chip(s) `+1/+1 xN` | Extra rivets/pauldron studs on base rim (N small dots) |
| Attacking / blocking / selected / playable / target | Existing outlines and chips (`ATTACKING Pn`, `BLOCKING`) | Lunge (attack) / brace (block) motion; subtle rim tint pulse |
| Token | TOKEN chip + token name/P/T | Smaller plain pawn, round disc base |
| Face-down or hidden | Never a standee | Never rendered |

**Rule of thumb:** no rules-relevant fact may exist only in the 3D model. A colour-blind, low-vision, or attachments-disabled player must get every fact from the 2D plate and zoom exactly as today.

### 3.5 Readability around 3D models

- The 2D plate sits at the bottom of the standee footprint inside the same ~100×130 px slot: name (1 line, truncated, 9–10 pt), P/T badge (largest element), and up to ~2 status chips (existing `_compact_badge_text` truncation rules). The 3D figure occupies the area above and behind the plate.
- Hovering the plate still opens the existing `Mode.ZOOM` 330×462 card at the cursor — full rules text, keyword reminders, token rules. This is the readability escape hatch and must stay untouched.
- Plate background: dark translucent pill (`Color(0.025, 0.03, 0.04, 0.88)`) with 1 px faction/state border so text never sits directly on 3D pixels.
- Max visible standees per side before scroll: whatever the lane shows (4–5). The plate list and standees scroll together (anchors derived from widget global rects, clipped to the lane rect), and the lane header already shows unit count; consider a "+N" overflow chip at the lane edge in Phase 2 if the board grows.

---

## 4. Technical architecture in Godot 4.8

### 4.1 Renderer analysis: stay on GL Compatibility

Verified against Godot 4.8 documentation/notes (see §8):

| Feature | Compatibility (current) | Forward+ | Implication |
| --- | --- | --- | --- |
| Driver | OpenGL 3.3 / GLES 3.0 | Vulkan / D3D12 / Metal | Compatibility runs on the widest hardware and matches CI/boot config. |
| Core 3D, directional/omni/spot lights, shadows | Yes; shadowed lights use multi-pass; up to 8 directional lights; 8 omni/spot per mesh | Yes (clustered) | Use **one** shadow-casting directional light (or none + blob shadows), ambient fill, no light stacks. |
| MSAA 3D / SSAA | **Yes** (no alpha-to-coverage) / **Yes** | Yes / Yes | Anti-alias with MSAA 2×–4× on the SubViewport and/or `scaling_3d_scale` supersampling. |
| MSAA 2D / FXAA / SMAA / TAA / FSR2 | No / no (recent parity work exists but docs still list no) / no / no / no | Yes | Do not rely on post AA; supersampling the small 3D target is cheap. |
| PCSS soft shadows, contact shadows, light projectors | No | PCSS directional/omni/spot yes; contact shadows yes | Do not plan on soft cinematic shadows; use tight shadow map or fake blobs. |
| Glow, SSAO, tonemap | Glow (simplified), basic depth effects; colour precision RGBA8 | Full | Keep lighting contrast in authored colours; avoid subtle gradient reliance on post. |
| Decals (new in 4.8) | **Yes** (limited decal counts) | Yes | Optional for base emblems/scorch marks; blob-shadow quads are simpler for v1. |
| Trail3D (new in 4.8) | Available | Available | Not needed for standees. |
| Texture streaming (new in 4.8) | No | Forward+/Mobile only | Irrelevant: standees use vertex colours / no textures. |

**Decision (Implementation choice if approved):** keep `renderer/rendering_method="gl_compatibility"`. For a renderer A/B, run the same scene once with the CLI override `--rendering-method forward_plus` (no project change) and compare only if Compatibility blocks a needed effect. Switching the project to Forward+ is a product-level compatibility decision (Vulkan/D3D12/Metal requirement) and is not warranted by stylized low-poly miniatures.

### 4.2 Viewport topology and node tree (Option C)

**One** `SubViewport` renders the whole stage; a `TextureRect` displays `viewport.get_texture()` as a mouse-transparent layer beneath the 2D widgets.

```text
Boot (Control, src/ui/boot.gd)
└─ UiArenaView (Control, src/ui/arena_view.gd)
   ├─ StandeeLayer (Control, mouse_filter=IGNORE)          # NEW: drawn first = behind board chrome
   │  ├─ StageViewport (SubViewport)
   │  │  │   size = arena rect in physical px (capped), transparent_bg = true (verify §4.2 notes),
   │  │  │   own_world_3d = true, msaa_3d = 2x, scaling_3d_scale = 1.0, update mode = ALWAYS when active
   │  │  └─ StageRoot (Node3D, src/ui/standee_stage.gd)
   │  │     ├─ WorldEnvironment (ambient colour, no sky, no post)
   │  │     ├─ KeyLight (DirectionalLight3D, shadow optional)
   │  │     ├─ Table (MeshInstance3D: dark slab + faint rim lines, static)
   │  │     ├─ Camera3D (fixed perspective, FOV ~30°, calibrated per row)
   │  │     ├─ Stage (Node3D)        # persistent standees keyed by instance_id
   │  │     │  ├─ Standee_1042 (Node3D: Root → Pivot → Model + BaseRing + BlobShadow)
   │  │     │  └─ ...
   │  │     └─ FxPool (Node3D)        # optional pooled dust/impact sprites later
   │  ├─ StageTexture (TextureRect, texture = StageViewport.get_texture(),
   │  │               expand_mode = EXPAND_IGNORE_SIZE, stretch_mode = STRETCH_SCALE,
   │  │               mouse_filter = IGNORE, full-rect anchors)
   │  └─ (later) StageSprites (TextureRect/Sprite2D fallback for Option D)
   ├─ Margin / RootBox (existing 2D layout: bars, lanes, hand panel)
   │  ├─ opponent BoardMat (theme override: StandeeBoardMat with low alpha when stage active)
   │  │  └─ Units lane ─ UiCardWidget(standee_plate=true)  # NEW mode: hit target + P/T plate
   │  └─ player BoardMat / lanes / hand exactly as today
   ├─ FxLayer (existing 2D beams / floating text, z=50)
   └─ Zoom / GameOver layers (existing)
```

Key points:

- **Ordering.** `StandeeLayer` is the first child of `UiArenaView`, so `Margin`/`RootBox` draw over it. In normal mode the side `BoardMat` panel (`arena_layout.gd`, `UiTheme.panel("BoardMat")`) has alpha 0.72 and would dim the stage, so when standees are active the two side panels get a style override (`StandeeBoardMat`: same fill at ~0.15–0.3 alpha or fully transparent with a subtle 1 px rim). When disabled, the default style is restored and the layout is pixel-identical to today. All other panels/bars/hand stay as they are and naturally mask the stage where it should not show.
- **Background/transparency.** Prefer `StageViewport.transparent_bg = true` so the existing procedural `UiBackdrop` stays visible around the table slab. Godot 4 supports transparent SubViewports for 3D, but the Environment background mode interacts with it (a `BG_COLOR`/`BG_SKY` environment paints an opaque background; `BG_CANVAS`/clear behaviour has had renderer-specific fixes, e.g. a Compatibility background-clearing issue reported in 4.3 and fixed in early 2025). **Step 0 must verify** the chosen Environment setup in Compatibility 4.8 (transparent vs. opaque). The fallback is an opaque viewport whose background colour equals `UiTheme.BG_DEEP` (0.03, 0.035, 0.047), with the table slab providing depth; the arena interior is already near-black, so the visual difference is small.
- **Do not use `SubViewportContainer`.** Using a `TextureRect` with `get_texture()` and `mouse_filter = IGNORE` guarantees no input is forwarded into the 3D viewport; there is no double hit-testing.
- **Resolution.** `canvas_items` stretch keeps the logical layout at 1280×720 while the window can be 1080p/1440p/4K. A `SubViewport` sized to the logical arena rect would be upscaled and looked soft, so size the SubViewport to the arena's **physical pixel rect** (`arena.get_global_rect().size` × the root viewport's stretch/screen scale; compute from `get_viewport().get_screen_transform()` or the ratio of window pixel size to logical size), capped at e.g. 1920×1080 backing pixels; at 4K, render at 1080p-class and let the canvas stretch upscale (the minis are stylized; soft edges are acceptable) or raise the cap only after profiling. Supersample with `msaa_3d = 2x` (cheap, compatible) and optionally `scaling_3d_scale = 1.25` instead of 4× MSAA on weak GPUs.
- **Resize handling.** Rebuilding widgets on resize already happens in `_apply_resize`. Resize the SubViewport debounced (after layout, same deferred pattern as `_resize_queued`), then re-sync anchors; avoid reallocating render targets during the drag-resize storm.
- **Update mode.** While idle sway or a tween is active: `UPDATE_ALWAYS`. For reduced motion/static mode: `UPDATE_ONCE` and re-trigger on changes; when the arena is hidden behind setup/game-over: `UPDATE_DISABLED`. Measure both; default `UPDATE_ALWAYS` while the match is visible.

### 4.3 Camera, lighting, environment, table

- **Camera:** one perspective `Camera3D`, FOV ~28–32° (long-lens look reduces perspective divergence between the 3D table rows and the flat 2D lanes), positioned above and slightly in front of the human side (e.g. around `Vector3(0, 9.5, 6.5)` looking at `Vector3(0, 0.4, -1.0)`), so the human's row is near/lower on screen and the opponent's row is far/upper — matching the 2D lane order. No orbit, no zoom, no drag; fixed and stable. (Orthographic is a valid designer alternative; see §7.)
- **Row calibration:** for each row (seat 0 z = 0, seat 1 z = −2.6), probe the camera's projection of two world x points with `Camera3D.unproject_position()` to get a linear world-x → arena-x mapping that places standee feet at the horizontal centre of their 2D slot rects. Because the mapping is affine after calibration, `UiStandeeLayout` stays a pure, testable function (`u` from slot/lane rect → world x/z), and the camera is tuned once.
- **Lighting:** `WorldEnvironment` with `background_mode = BG_COLOR` (or transparent per §4.2), `ambient_light_source = AMBIENT_SOURCE_COLOR`, cool slate ambient (`#2A3442`-ish, energy ~0.5–0.7), plus **one** warm-neutral `DirectionalLight3D` key from upper-left-front (energy ~1.0–1.3). Phase 0: **no real-time shadows**; a soft radial blob quad under each base (shared unshaded transparent material or additive quad) gives contact and depth with zero shadow-map cost and identical results on every renderer. Phase 1: try `shadow_enabled = true` on the key light with a tight `directional_shadow_max_distance` (~10–14 units) and 2048 atlas; compare visuals vs. cost in Compatibility (remember: shadowed lights are multi-pass and change lighting appearance). Never add a second shadowed light. No SSAO/glow dependence in v1; emissive materials read fine without bloom (keep emission colours bright).
- **Table:** a single matte dark slab (`BoxMesh` or plane) matching `BG_PANEL`/`BG_DEEP`, with subtle thin bevelled lines/rim per side row (MeshInstance3D strips or vertex-coloured slab) and nothing else; the 2D chrome owns all information. If the stage is opaque, the slab can carry a gentle vertex-colour gradient from top to bottom so it doesn't look like a flat rectangle.
- **Fog/DOF/bloom:** none. Depth from scale, overlap, lighting, blob shadows, and table contact.

### 4.4 Instancing, resources, batching, memory

- **Persistent registry:** `StageRoot` keeps `_standees: Dictionary[int, StandeeNodeHandle]` where each handle holds `{root, pivot, model, base_ring, blob, tween, state, base_transform, exiting}`. `sync(anchors, cards, content)` reconciles; existing nodes are re-posed/re-tinted, never rebuilt. Removed instance IDs play a short fade/topple in an `_exiting` list before `queue_free()`.
- **Shared resources:** each GLB's `PackedScene` loaded once and cached in `UiStandeeCatalog` (`Dictionary[String, PackedScene]`); each mesh/material shared across instances. Alternate states (hover glow, pinned) use shared override materials or `GeometryInstance3D.set_instance_shader_parameter` rather than per-instance material duplication. Palette-driven variation is baked into distinct GLBs/vertex colours per model key (no runtime shader palette lookup needed).
- **Tokens:** `citizen_token` and `conscript_token` use one shared mesh each; render via `MultiMeshInstance3D` (per-instance transform, per-instance color for rim/owner if wanted) or a small pool of `MeshInstance3D` nodes (simpler animations). `MultiMesh` is the right tool if `Muster`/`Assemble` waves frequently exceed ~8 tokens per side; a pooled-node path is simpler for Phase 0.
- **Draw calls:** with 40 heterogeneous standees at 1 material each = ~40 draw calls (+ bases merged into model meshes, + blobs as one shared material = ~40–80 extra calls; tokens add 1–2). Triangles: 40 × ~700 ≈ 28k. This is trivial for desktop 2018+ integrated graphics; do not over-engineer batching. If leaders use a second material, +1 draw call each. Avoid per-frame allocations in `_process` and `sync`.
- **Loading:** lazy-load the GLB on the first deploy of a model key (30 KB file, single-digit ms) and cache; optionally prefetch all manifest models at match start/Setup screen via `ResourceLoader.load_threaded_request` if a first-deploy hitch is measurable. Total on-disk asset weight for the full alpha pool: ~1.5–3 MB; GPU-side mesh memory well under 16 MB.
- **GPU memory:** main cost is the render target: 1280×664 RGBA8 ≈ 3.4 MB (+ depth); 1920×996 ≈ 7.6 MB (+ depth); MSAA 2× roughly doubles/triples depth/colour buffers (≈ 15–30 MB at 1080p-class). Stay under ~32–48 MB total delta by capping backing resolution at 1080p-class and using 2× MSAA.

### 4.5 Animation architecture

- **No per-standee `AnimationPlayer`/`AnimationTree`.** 20–40 instances × animation trees is unnecessary overhead for a handful of short motions. Use a small deterministic **procedural animator** on each handle: `Tween`s on `root.position`/`pivot.rotation`/`pivot.scale`, plus an idle phase in `StageRoot._process(delta)`.
- **Idle:** gentle vertical bob (amplitude ~0.015–0.03 units) + tiny yaw sway (±2–3°) on `pivot`, phase offset derived from `instance_id` (e.g. `float(iid % 17) / 17.0 * TAU`) so instances don't move in lockstep; **never** use `randi()`/time-seeded randomness for phase. Idle amplitude scales with state: ready = gentle; committed = slumped static (lean ~8–12°, slightly lower), pinned = lower still + small tremble; Leader gets a slightly larger prop flourish. `_process` is disabled when reduced motion or stage disabled, and skips handles not visible.
- **Event motions** (started fire-and-forget from `UiArenaFeedback`, non-blocking, durations UI-only):

| Plan kind (`UiMotion.plan_feedback`) | Standee motion | Duration / notes |
| --- | --- | --- |
| `spawn` | Drop-in: start y +1.2, scale 0.85 → 1 with squash, small dust ring optional | ~0.28 s, `TRANS_BACK`/`EASE_OUT` |
| `attack` | Lunge toward target row (forward z toward opponent / player seat direction) + forward pitch, then settle | ~0.36 s out-and-back |
| `block` | Brace/lean toward attacker with short sideways slide | ~0.30 s |
| `damage_unit` | Recoil away + pitch back + brief red emissive/albedo flash; respect lethal | ~0.26 s |
| `destroyed`, `sacrificed`, `leader_left` | Topple: rotate up to ~80–90° around base edge, sink slightly, fade/scale down, then free | ~0.45 s; `_exiting` until done |
| `pinned` | Locked slump + amber base ring pulse | ~0.35 s pulse; state persists via sync |
| `ability`, `exile_on_death`, `pinned` etc. | Short base pulse/flash; `exile`/`return`/`reclaimed` mostly handled by sync enter/exit fades | — |
| Any other plan kind | `ignore` (explicit mapping test enforces every kind is either mapped or ignored) | — |

- **Sync-driven state:** `sync()` applies state-derived pose targets (ready/committed/summoning_sick/pinned/damage/hover/selected/playable) and position changes. When a new snapshot arrives mid-animation, state updates apply immediately to the persistent handle while one-shot motions finish or are cut short cleanly (cancel the handle's tween, reset transform, start the new one). Entering/leaving is decided by a pure `diff(previous_ids, next_ids)` planner so it can be unit-tested without scenes.
- **Reduced motion:** setting disables idle bob, lunge, topple and shake; substitutes ≤0.08 s cross-fades and static state poses. Headless/dummy renderer: stage is never created; nothing animates.
- **Synchronisation with 2D feedback:** `UiArenaFeedback.play()` already awaits one `process_frame` and then executes each plan item against widgets (pulses, beams, floats, shakes). Add one call per plan item, e.g. `arena._standee_feedback(spec)` (no-op when stage is absent), so 2D beams/floats and 3D lunge/recoil fire in the same frame and share the same target centres (plate widgets stay in `_card_widgets`, so `_center_or_zero(iid)` keeps working for beams).

### 4.6 Picking, hover, drag-drop, targeting — 2D stays authoritative

- **No 3D physics picking, no raycasts, no `Area3D`/`CollisionObject3D`, no `SubViewport` input.** Every interactive affordance is the existing 2D `UiCardWidget` in the Units lane (standee-plate mode).
- **Hit rect:** keep the widget's slot size (≈100×116 × `_ui_scale`, or slightly taller ~100×130 at the same top-left slot) so the HBox layout, scroll extent, and `ScrollContainer` behaviour are unchanged. The rect covers the standee + plate; `mouse_filter = STOP` only on the 2D widget. The `TextureRect` stage is `mouse_filter = IGNORE`.
- **Preserved code paths:** `_gui_input` press/drag threshold, `_get_drag_data`/`_build_drag_preview`, `_can_drop_data`/`_drop_data`, `clicked`/`hover_changed`/`dropped_on`, `UiDragDrop.resolve_drop`, `_validate_card_drop`, `_on_card_dropped`, `_dispatch_resolved_drop`, combat staging (`attack_stage_requested`, `block_stage_requested`), and `_card_widgets[str(iid)]` registration all remain untouched. The drag preview can keep using the normal card preview (recognizable) or a compact plate preview (Phase 2 polish).
- **Hover zoom:** unaffected; hovering any part of the plate shows the `Mode.ZOOM` card as today.
- **3D-side decorations** (selected ring pulse, hover brighten, playable outline) are driven from the flags `UiArenaView` already computes (`selected`, `playable`, `_attack_targets`, `_blocking`), passed through `sync`; they never gate interaction.

### 4.7 Data flow and metadata mapping without rules coupling

```text
engine → PlayerView (unchanged) ─┐
content definitions (unchanged) ──┼─► UiArenaView.update_view(...)
legal actions (unchanged) ────────┘        │
                                           ├─ build 2D widgets (as today; units = standee plates)
                                           ├─ compute anchors {iid: {slot, lane, seat, flags}}
                                           │      (arena-local rects from widget/lane global rects)
                                           └─ deferred/call_deferred → StandeeLayer.push_frame(anchors, cards, content)
                                                     │  (no-op unless enabled + in tree + real renderer)
                                                     ▼
                                              StandeeStage.sync(anchors, cards, content)
                                                     │  UiStandeeCatalog.resolve(card, def, manifest, content)
                                                     │  → model key / primitive fallback / skip (not unit-like)
                                                     ▼
                                              persistent Standee handles (create/repose/retire)
feedback: UiArenaFeedback.play(arena, events) ─► 2D effects + arena._standee_feedback(spec) → StageRoot.play_motion(iid, kind)
```

- **Model metadata** lives in `data/visual/standees.json` (UI-only; proposed path, **not** wired into schema validation or `content_hash`). Structure sketch:

```json
{
  "schema_version": 1,
  "defaults": {
    "unit":   {"model": "generic_unit",   "base": "unit",   "scale": 1.0},
    "leader": {"model": "generic_leader", "base": "leader", "scale": 1.25},
    "token":  {"model": "token_citizen",  "base": "token",  "scale": 0.72}
  },
  "factions": {
    "government": {"base": "square", "accent": "#8CC7F2"},
    "military":   {"base": "hex",    "accent": "#E67373"},
    "industry":   {"base": "gear",   "accent": "#F29E59"},
    "commerce":   {"base": "coin",   "accent": "#F2D973"},
    "underworld": {"base": "shard",  "accent": "#B89EF2"}
  },
  "models": {
    "gov_clerk": {"path": "res://assets/models/standees/gov_clerk.glb", "tris": 520, "materials": 1}
  },
  "by_card_id": {
    "gov_u_tax_assessor": {"model": "gov_clerk", "base": "unit", "idle": "sway"},
    "gov_l_magistrate_aldous": {"model": "gov_leader_aldous", "base": "leader", "idle": "flourish"},
    "citizen_token":   {"model": "token_citizen",   "base": "token", "idle": "bob_slow"},
    "conscript_token": {"model": "token_conscript", "base": "token", "idle": "bob_fast"}
  }
}
```

- **Resolution order** (pure function, unit-tested):
  1. `by_card_id[card.card_id]` (covers every reset-alpha Unit, Leader, and token explicitly);
  2. if the card is face-down/unknown/hidden → never a standee;
  3. kind fallback via `defaults[unit|leader|token]` using the card's primary faction (`card.factions[0]`, else definition `factions[0]`/`faction`) for palette/base;
  4. last resort: a built-in primitive blockout spec (created in code from shared factory meshes) — never null, never an error;
  5. non-Unit/Leader cards in the Units lane (shouldn't occur; Infrastructure goes to its own lane) → skip.
- **Card facts used:** only projected fields already in `PlayerView` card dicts (`instance_id`, `card_id`, `kind`, `factions`, `is_token`, `controller_seat`, `zone`, `ready`, `committed`, `summoning_sick`, `damage`, `counters`, `pinned`/`statuses`, `capability_flags`, `power`, `toughness`, `base_power`, `base_toughness`) plus definitions already passed as `content` (`cards_by_id`, `leaders_by_id`, `tokens_by_id`, `keywords_by_id`) for names/keywords/tooltips. **No new `PlayerView` field, no core call, no rules arithmetic.**
- **Manifest ownership:** model paths are filenames derived from the model key (`res://assets/models/standees/<model>.glb`), so the manifest can omit `path` entirely in v1 (derive from `models/*.glb`). The manifest is optional at runtime: deleting it leaves the game fully playable with the 2D fallback and primitive standees if enabled. A future tiny Python/GDScript check can assert every manifest `card_id` exists in the compiled dev bundle and every GLB exists (not required for Phase 0).

### 4.8 Fallback, reduced motion, headless, and deterministic UI tests

- **Availability gate (`UiStandeeLayer.is_available()`):** false when `DisplayServer.get_name() == "headless"`, or `RenderingServer.get_current_rendering_method() == "dummy"`, or `--standees=off`, or user setting Off, or a startup probe fails. `Auto` (default) = enabled only when a real renderer/display exists and not in reduced-motion-only mode.
- **In `UiArenaView`:** the `--standees`/setting flag is read once (`UiStandeeConfig`, pure static, testable). When disabled, code paths are exactly today's (battlefield `UiCardWidget` in normal mode, default `BoardMat`, no `StandeeLayer` nodes created). When enabled but not in tree (headless unit tests instantiate `UiArenaView.new()`), the layer stays inert: no `SubViewport`, no `_process`, no GPU calls; `push_frame` returns immediately. This keeps all existing UI tests and `ci_smoke.gd` (headless boot) passing unchanged.
- **Reduced motion:** disable idle bob/lunge/topple; keep ≤0.08 s fades and static state poses. Stored in user settings (e.g., `user://settings.cfg`, loaded by a tiny `UiStandeeConfig` helper; no autoload).
- **Runtime failure:** if `SubViewport`/texture creation or GLB load throws/returns null, log once in debug and switch the arena back to 2D plates (re-run the section update); never crash a match.
- **Test strategy (headless, synchronous):**
  - Pure unit tests (`RefCounted` only, no scene tree): catalog resolution for all 57 alpha card IDs + unknown legacy IDs + missing/corrupt manifest + token IDs + face-down skip; layout mapping (u∈[0,1] → x within table bounds, seat rows distinct, monotonic, calibration solver with a stub projector); motion table (every kind from `plan_feedback` is mapped or explicitly ignored; durations/easing constants sane); idle pose determinism (same `iid` + same `t` → same pose; no `randi`/`Time`/`OS.get_ticks` calls in pure modules); sync diff planner (entered/exited/kept, ordering stability).
  - Architecture tests: pure standee helpers extend `RefCounted`, contain no `res://src/core/` imports and none of the forbidden rule-computation strings (extend the `reset22_ui_boundary_test.gd` file lists in the implementing PR); `UiArenaView` headless smoke with standee flag on: no `SubViewport` created, `_card_widgets` registers each unit instance ID, P/T labels still present, `arena.free()` clean.
  - No tests await animation frames or measure pixels. Visual alignment and frame pacing are manual checklists in the spike/pilot (run with a display, capture screenshots and Godot monitors) — not CI gates.

### 4.9 Performance budgets and measurement

| Budget | Target | How measured |
| --- | --- | --- |
| Frame rate | 60 fps locked at 1920×1080 on integrated graphics (Intel Iris Xe / AMD Radeon 6xxM class) and any discrete GPU | Godot FPS monitor + `--print-fps` run in pilot checklist |
| 3D stage cost | ≤ 2.0 ms GPU + ≤ 1.0 ms CPU main thread with ≤ 12 standees visible; ≤ 4 ms GPU at 32 standees (tokens instanced) | Frame-time comparison: standees Off vs On (same camera, same board state) |
| Draw calls / triangles added | ≤ 80 draw calls, ≤ 60k tris worst-case board; steady typical ≤ 20k tris | Godot monitors (`Rendering/Total Draw Calls in Frame`, primitives) |
| Materials / meshes | ≤ 20 unique materials across the stage; ≤ 1 shared mesh per model key, cached | Code review + inspector |
| Render target memory | ≤ 32–48 MB GPU delta at 1080p-class backing with 2× MSAA (cap 4K backing to 1080p-class) | Monitor / driver overlay |
| Asset footprint | ≤ 4 MB all GLBs on disk; ≤ 16 MB GPU mesh memory | File totals + inspector |
| Load/startup | 0 ms added to boot when disabled/headless; first-deploy standee hitch ≤ 16 ms or prefetched during Setup; match start added latency ≤ 100 ms | Timing logs in Setup and first deploy |
| Steady-state allocations | No per-frame node creation, no per-frame material/mesh duplication; only active-stage `_process` math and tweens | Profiler / code review |

### 4.10 Script/API sketch

```gdscript
# src/ui/standee_config.gd (RefCounted, pure) — flags/settings + availability gate
class_name UiStandeeConfig
extends RefCounted

static func parse_args(args: PackedStringArray) -> String:  # "auto" | "on" | "blockout" | "sprites" | "off"
	...

static func renderer_available() -> bool:
	return DisplayServer.get_name() != "headless" \
		and RenderingServer.get_current_rendering_method() != "dummy"

static func resolve_mode(requested: String, renderer_ok: bool) -> String:
	if requested == "off" or not renderer_ok:
		return "off"
	if requested == "auto":
		return "on"
	return requested
```

```gdscript
# src/ui/standee_catalog.gd (RefCounted, pure) — card -> visual spec, fallback chain, GLB cache
class_name UiStandeeCatalog
extends RefCounted

const MANIFEST_PATH := "res://data/visual/standees.json"
const MODEL_DIR := "res://assets/models/standees/"

static func load_manifest() -> Dictionary: ...  # cached; {} on missing/corrupt

## Returns {} when the card must not be a standee (face-down/hidden/non-unit),
## otherwise {"key": String, "model_key": String, "model_path": String, "primitive": bool,
##             "base": "unit"|"leader"|"token", "faction": String, "scale": float, "idle": String}.
static func resolve(card: Dictionary, def: Dictionary, content: Dictionary,
		manifest: Dictionary) -> Dictionary: ...

static func model_path(model_key: String) -> String:
	return MODEL_DIR + model_key + ".glb"
```

```gdscript
# src/ui/standee_layout.gd (RefCounted, pure) — 2D slot rects -> table coordinates
class_name UiStandeeLayout
extends RefCounted

const TABLE_HALF_WIDTH := 4.6
const ROW_Z: Array[float] = [0.0, -2.6]   # seat 0 = human/front row, seat 1 = opponent/back row

static func slot_u(slot: Rect2, lane: Rect2) -> float:
	if lane.size.x <= 0.0:
		return 0.5
	return clampf(((slot.position.x + slot.size.x * 0.5) - lane.position.x) / lane.size.x, 0.0, 1.0)

static func anchor(slot: Rect2, lane: Rect2, seat: int, sort_index: int) -> Dictionary:
	var z := ROW_Z[clampi(seat, 0, 1)]
	return {
		"x": lerpf(-TABLE_HALF_WIDTH, TABLE_HALF_WIDTH, slot_u(slot, lane)),
		"z": z + float(sort_index) * 0.001,  # stable draw-order tiebreak only
		"facing_deg": 0.0,
	}
```

```gdscript
# src/ui/standee_motion.gd (RefCounted, pure planner) — event kind -> motion + constants
class_name UiStandeeMotion
extends RefCounted

const DURATIONS := {
	"spawn": 0.28, "attack": 0.36, "block": 0.30, "hit": 0.26,
	"destroy": 0.45, "pin": 0.35, "ability": 0.30,
}
const PLAN_TO_MOTION := {
	"spawn": "spawn", "attack": "attack", "block": "block", "damage_unit": "hit",
	"destroyed": "destroy", "sacrificed": "destroy", "leader_left": "destroy",
	"pinned": "pin", "ability": "ability",
	"move": "ignore", "processed": "ignore", "draw": "ignore", "damage_player": "ignore",
	"exile": "ignore", "return_from_exile": "ignore", "exile_on_death": "ignore",
	"reclaimed": "ignore", "processing_left": "ignore", "resource_capacity_lost": "ignore",
	"token_removed": "ignore", "shield": "ignore", "debt": "ignore", "doctrine": "ignore",
	"life": "ignore", "resource_capacity": "ignore", "phase": "ignore",
}

static func motion_for_plan_kind(kind: String) -> String:
	return str(PLAN_TO_MOTION.get(kind, "ignore"))

## Deterministic idle pose (no clocks, no RNG): phase derived from instance_id.
static func idle_pose(instance_id: int, t: float, amplitude: float) -> Dictionary:
	var phase := float(absi(instance_id) % 17) / 17.0 * TAU
	var wave := sin(t * 1.6 + phase)
	return {"bob_y": wave * 0.02 * amplitude, "sway_deg": sin(t * 0.9 + phase) * 2.5 * amplitude}
```

```gdscript
# src/ui/standee_layer.gd (Control) — owns the single SubViewport + presentation TextureRect
class_name UiStandeeLayer
extends Control

var _viewport: SubViewport
var _texture_rect: TextureRect
var _stage: Node3D
var _mode: String = "off"          # "off" | "on" | "blockout" | "sprites"

func setup(mode: String) -> bool: ...       # builds viewport/stage only for on/blockout; false -> 2D fallback
func push_frame(anchors: Dictionary, cards: Dictionary, content: Dictionary) -> void: ...  # deferred, throttled
func play_motion(instance_id: int, kind: String, payload: Dictionary = {}) -> void: ...
func set_reduced_motion(enabled: bool) -> void: ...
func _sync_resolution() -> void: ...        # physical pixel rect (capped), debounced on resize
```

```gdscript
# src/ui/standee_stage.gd (Node3D, child of the SubViewport) — persistent world + standees
class_name UiStandeeStage
extends Node3D

func configure(reduced_motion: bool, blockout_only: bool) -> void: ...  # env, light, table, camera
func sync(anchors: Dictionary, cards: Dictionary, content: Dictionary) -> void: ...
func play_motion(instance_id: int, kind: String, payload: Dictionary = {}) -> void: ...
func _process(delta: float) -> void: ...    # idle poses + elapsed time only; disabled for reduced motion/empty
```

Integration touch points in existing files (small, targeted; for the implementing PR, not this spike):

- `src/ui/card_widget.gd`: add a `standee_plate` option/mode that keeps the same signals/drag/drop API and hit rect but draws the compact plate (name, P/T badge, status chips) at the bottom and leaves the upper area transparent; playable/selected/drop outlines wrap the whole footprint.
- `src/ui/arena_view.gd`: read `UiStandeeConfig` once; create the layer after entering the tree when available; add a `_standee_enabled` flag; pass `standee_plate` and switch `BoardMat` style in `_update_battlefield_sections`/`_update_side`; collect anchors after layout and push frames; call `_standee_feedback(spec)` from `play_action_feedback`; clear on `reset_for_new_match`; free-safe in tests (freeing the arena frees the layer/viewport cleanly).
- `src/ui/arena_feedback.gd`: after executing each 2D effect, call `arena._standee_feedback(spec)` if present (helper guards `has_method` or the arena always defines a no-op).
- `src/ui/arena_layout.gd`: add a `StandeeBoardMat` theme variation (low alpha) selectable at runtime; no structural layout changes in Phase 0–1.
- `src/ui/theme.gd`: add the style variation/constants if not overridden locally.
- New: `standee_config.gd`, `standee_catalog.gd`, `standee_layout.gd`, `standee_motion.gd`, `standee_layer.gd`, `standee_stage.gd`, `standee_primitive.gd` (blockout builder), plus `data/visual/standees.json` and `assets/models/standees/*.glb`.
- Not touched: `src/core/**`, `src/content/**`, `src/ai/**`, `src/sim/**`, `src/net/**`, content schemas/compiler, `project.godot` (unless a UI setting/flag is added later; CLI flags suffice for Phase 0).

---

## 5. Prototype / pilot plan

### 5.1 Phase 0 — blockout quick win (effort **S**, 2–4 developer-days, zero art assets)

**Goal:** prove the hybrid architecture, readability, and performance with primitive placeholders before investing in art.

Steps:

1. Add `UiStandeeConfig` (`--standees=auto|on|blockout|off`, default `auto`, headless off) and the availability gate.
2. Build `UiStandeeLayer` + `UiStandeeStage` with a `SubViewport` (transparent background test; fallback opaque `BG_DEEP`), one `Camera3D`, ambient `WorldEnvironment`, one unshadowed key `DirectionalLight3D`, a dark table slab, and blob-shadow quads. Verify in Compatibility 4.8: transparent vs opaque, `msaa_3d = 2x`, `scaling_3d_scale`, pixel sharpness at 1280×720 and 1920×1080.
3. Build `UiStandeePrimitive` blockout standees from `CylinderMesh` base + `CapsuleMesh`/`BoxMesh` body + `SphereMesh` head, coloured by faction accent (`UiPresenter.faction_color`), sizes by class (token/unit/leader); one shared material per faction plus cached primitive meshes.
4. Add `standee_plate` mode to `UiCardWidget`; in `UiArenaView`, render battlefield Units/Leaders as plates when the layer is active; switch side `BoardMat` to the low-alpha variation.
5. Implement `UiStandeeLayout` anchors (widget rects → `u` → world x/z), deferred sync after `update_view`/layout/resize, and pure diff planner; stage reconciles persistent nodes by `instance_id`.
6. Feed `UiArenaFeedback` plan items into `stage.play_motion` (`spawn`, `attack`, `block`, `damage_unit`, `destroyed`, `sacrificed`, `leader_left`, `pinned`) with procedural tweens and a simple idle bob; respect reduced motion (flag/setting).
7. Add pure unit tests (§4.8) and run the full local gate (`python tools/ci.py`) after implementation; then manual benchmark with the dev alpha bundle (`godot --path . -- --slice-proxy --standees=on`, proposed flag) using seeded matches with tokens (e.g., Government Tax Assessor/Notice of Assessment Muster, Military Conscription Drive, Industry Charterworks Crew).

Phase 0 acceptance criteria:

- Both sides' battlefield Units and Leaders render as blockout standees aligned to their lane slots at 1280×720 and 1920×1080; scrolling the Units lane moves standees with their plates; tokens (Citizen/Conscript) are visually distinct (smaller, thin disc base, faction-neutral/red-orange).
- All existing interactions behave identically with standees on and off: click/act, hover zoom, drag to play, drag to attack opponent life/units, block staging, process, selection, playable glow, drop messages. `--standees=off` (and headless) reproduces today's 2D view with no stage nodes.
- Seeded match with ≥6 units/side + tokens: spawn/attack/block/damage/destroy motions fire once and never duplicate, resurrect, or lose a standee when multiple snapshots arrive mid-animation.
- Headless tests and `ci_smoke.gd` pass unchanged; no new autoloads; arena headless construction creates no `SubViewport`.
- Budget: 60 fps at 1080p on the reference integrated GPU with standees On; stage GPU ≤ 2 ms / CPU ≤ 1 ms at 12 standees; ≤ 80 added draw calls; GPU memory delta ≤ 32 MB; no blur at 1080p.
- Toggle and fallback documented in the dev flag help/`--help` output (or README note in the implementation PR).

### 5.2 Phase 1 — vertical-slice pilot (effort **M**, ~2–3 weeks with art: 4–6 dev-days + 5–8 art-days)

**Goal:** prove real art direction and the complete feedback/manifest path; give the designer something to judge.

Scope:

- **13 GLB models** (original or CC0-kitbashed in Blender/Blockbench): one generic line archetype per faction (Government official, Military shield guard, Industry crew worker, Commerce clerk, Underworld lantern runner) = 5; 1 heavy construct/artillery body (reused for Industry/Military heavy Units); 2 tokens (Citizen, Conscript); 5 Leader builds (one per faction). Each stands on its faction base.
- Manifest `data/visual/standees.json` mapping all 57 alpha `card_id`s explicitly to one of the 13 models (or faction generic) so every alpha Unit/Leader/token is visually covered in the pilot; Leaders use the 5 Leader models; the rest use faction archetypes with scale/colour variation.
- Full event motion set, idle variations (Leader flourish, ready/committed/pinned poses), hover/selected/playable 3D accents (subtle), reduced-motion setting, `--standees=blockout` retained for debugging.
- Performance run across 720p/1080p/1440p windowed + fullscreen, Compatibility (and one Forward+ CLI comparison), integrated + discrete GPU if available; record numbers in a short addendum.
- Readability check with the designer: at 100% zoom on a 1080p display, from a screenshot and live play, can a player correctly identify (a) faction, (b) unit vs token vs Leader, (c) ready vs committed, (d) which unit is selected/attackable, without using the 3D cue alone?

Phase 1 acceptance criteria:

- All 13 GLBs meet the triangle/material/size budgets (§3.3, §4.9); total `assets/models/standees/` ≤ 1 MB.
- Designer approves the miniature direction (proportions, faction silhouettes, palette, base shapes, animation tone) or returns a concrete revision list.
- All Phase 0 functional criteria still pass with real models; event animations feel synchronised with 2D beams/floats; no visible 3D/2D drift at either resolution.
- Frame budget holds with the real models and 2× MSAA; startup/first-deploy hitch within budget.
- Fallback ladder sanity: flipping `--standees=off` mid-development gives pixel-identical 2D; corrupting/removing the manifest degrades to primitives/2D without errors.

### 5.3 Phase 2 — full rollout (effort **L**, art-dominated: 4–7 dev-days + 3–6 art-weeks part-time)

- Extend kitbash parts to cover all **45 Unit designs + 10 Leaders + 2 tokens** (~15–20 body/head/prop archetypes; 10 bespoke Leader builds; token meshes shared). Each `card_id` gets an explicit entry; add per-card idle/flourish tags.
- Optional polish: base-rim counter studs for `+1/+1`, subtle 3D hover/selection rim gradients, dangling lantern/banner sway, pooled dust/impact puffs (CPU-friendly), Leader deploy entrance (plinth rise), optional infrastructure static props (out-of-scope default).
- Add a credits/attribution file (`THIRD_PARTY_NOTICES.md` or `docs/credits.md`) and an in-game credits hook; add pure tests for the manifest→asset-exists check; run a full manual QA matrix (all 10 preset decks, token-heavy lines, 6-player view unaffected, reduced motion, Off, blockout, 720p/1080p/1440p/4K).
- Insurance: if the pilot proves real-time 3D is too heavy on the low-end or the look underdelivers, run the **Option D bake**: a Blender (or Godot tool viewport) script renders each model at 8 yaw angles × 2–3 frames (idle/attack/hit) into sprite atlases; `UiStandeeLayer` swaps the `SubViewport` stage for `TextureRect`/`Sprite2D` sprites with the same anchors/plates/manifest. Estimated 2–5 dev-days + bake time; art already exists.

### 5.4 Risks and mitigations

| Risk | Likelihood | Impact | Mitigation |
| --- | --- | --- | --- |
| 3D stage hurts frame rate on low-end integrated GPUs / high-DPI displays | Medium | Medium | One viewport, ≤ 1080p backing, 2× MSAA, ≤ 1 shadowed light (or blobs only), `UPDATE_ONCE` when static, fallback Off/sprites, measured in Phase 0 |
| Misalignment between 3D feet/standees and 2D slot rects across resolutions/aspect ratios | Medium | Medium | Anchors derived from actual widget/lane global rects each sync; per-row camera calibration; test 720p/1080p/1440p/4K + `expand` aspect; scroll offset included via global rects |
| `SubViewport` transparency/Environment quirks on Compatibility | Medium | Low | Verify in Phase 0 step 2; opaque `BG_DEEP` fallback matches UI palette |
| Standees visually clash with the dense dark-industrial UI or look like toy blobs | Medium | High (product) | Phase 1 art review gate with the designer; palette tied to existing faction colours; plates keep the UI language; option D/2D fallback preserves current look |
| Readability regression (P/T, status, tokens lost in 3D) | Medium | High | 2D plate mandatory; hover zoom unchanged; token distinct bases; designer readability check; no rules fact only in 3D |
| Token floods (Muster/Assemble/Conscription) cause clutter/perf spikes | Medium | Medium | Shared token meshes via `MultiMesh`/pool, smaller bases, lane scroll moves standees, cap visual extras not units, measured with token-heavy decks |
| Same-faction mirror matches confuse ownership | Low | Low | Row position (your row = near/bottom, opponent = far/top) + plate border; optional subtle seat accent on base rim |
| 2D unit widget rebuild on every `update_view` resets animation / leaks nodes | Medium | Medium | Persistent handle registry keyed by `instance_id`; pure diff planner; `_exiting` grace; test multiple updates mid-animation |
| `UiCardWidget` plate mode breaks existing click/drag/drop/zoom tests | Medium | Medium | Keep hit rect, signals, drag payload, `_card_widgets` registration identical; run existing UI suites; fallback Off path untouched |
| Headless tests / `ci_smoke` break on SubViewport or 3D nodes | Medium | High (CI gate) | Availability gate on DisplayServer/renderer; lazy layer creation only in tree; no stage creation from `UiArenaView.new()`; pure helpers tested instead |
| New `src/ui` files trip gdlint/gdformat/architecture tests | Low | Low | Typed GDScript, ≤ 120 cols, `RefCounted` pure helpers, add to boundary test in implementation PR, run `python tools/ci.py` |
| Art pipeline stalls (no artist; inconsistent kitbash; licence mess) | Medium | High | Phase 0 needs no art; Phase 1 uses a tiny fixed list or CC0 bridge packs; variant/part library defined up-front; licence records per asset; AI only as optional ideation |
| Repo licence `U-01` unresolved conflicts with CC-BY/OFL/CC0 attribution needs | Low–Medium | Medium | Prefer original + CC0; maintain notices file; avoid SA/GPL/NC/ND/paid-EULA assets until U-01 decided |
| Bleeding-edge Godot 4.8 renderer changes/regressions | Low | Low | Use only long-standing APIs (SubViewport, TextureRect, MeshInstance3D, Tween, StandardMaterial3D); verify 4.8 in Phase 0 |

### 5.5 Effort summary

| Phase | Dev effort | Art effort | Risk | Output |
| --- | --- | --- | --- | --- |
| Phase 0 blockout | **S** (2–4 days) | none | Low–Medium | Working hybrid pipeline + numbers + go/no-go |
| Phase 1 pilot | **S–M** (4–6 days) | **M** (5–8 days) | Medium | 13-model vertical slice, designer art review |
| Phase 2 rollout | **M** (4–7 days) | **L** (3–6 weeks part-time) | Medium | All 57 alpha designs, polish, QA |
| Option D bake (only if needed) | **S–M** (2–5 days) | bake script time | Low | 2D sprite fallback from same models |

### 5.6 glTF / asset conventions (Proposed)

- **Format:** binary glTF 2.0 (`.glb`) committed under `assets/models/standees/<model_key>.glb`; `.glb` is Godot's recommended 3D format. **Do not rely on direct `.blend` import in the project** (it shells out to a locally installed Blender, which CI does not have); keep `.blend`/`.bbmodel` sources out of the runtime tree (optional external/source folder or `art_src/` — decide with U-01; `.bbmodel` is an editor format, not a runtime asset).
- **Import settings:** commit each generated `.glb.import` sidecar (`.gitignore` ignores `.godot/` and `*.gd.uid`, not `*.import`). In the Import dock, disable animation import and tangent generation (`ensure_tangents = false`) when models are static meshes with vertex colours and no normal maps; leave LOD generation off. Import as `PackedScene` (default) and instantiate the root.
- **Units & orientation:** 1 unit = 1 table metre; apply all transforms in Blender; +Y up; model origin at the centre of the base bottom (y = 0 sits on the table); front faces **+Z** so the camera (on the +Z side looking toward −Z) sees the front; base radius/height consistent per class (token 0.30, unit 0.42, leader 0.56).
- **Naming:** `<faction>_<archetype>[_variant]` for Units (e.g. `mil_guard`, `ind_crew_a`, `und_lantern_runner`), `leader_<faction>_<name>`, `token_citizen`, `token_conscript`, `generic_unit`, `generic_leader`; lowercase snake_case matching manifest model keys.
- **Colour/materials:** vertex colours (`COLOR_0`) with one `StandardMaterial3D` (`vertex_color_use_as_albedo = true`, roughness ~0.88, metallic 0–0.2) per model; emissive accents either a second material slot or a baked bright vertex colour (evaluated in Phase 1). Faceted/flat normals for stylized look; no textures in v1. If Blender exports multiple material slots per colour, either merge into vertex colours via a small Blender Python step (preferred) or accept ≤ 3 shared palette materials per faction and measure draw calls.
- **Geometry hygiene:** triangulated on export, no n-gons, no unused objects, no armatures/skinning for v1 (rigid part hierarchy or single mesh per standee; if a Leader needs a moving prop, export it as a named child node `Prop` or animate procedurally by rotating a child `Node3D` around a known pivot stored in the manifest/extra node).
- **glTF extras/markers:** optional single custom node/property (e.g. `pivot_prop`, `muzzle`) or manifest fields for prop pivots; keep it minimal.
- **Optional optimization (not required at these sizes):** `gltf-transform` (MIT) to inspect/dedupe/prune; `gltfpack`/meshoptimizer (MIT) only if Godot 4.8 is verified to import the chosen compression extensions (verify first; skip for 30 KB files).
- **Licence record per asset:** source URL, author, licence, modifications, attribution string (if CC-BY), date checked; keep in `assets/models/standees/ATTRIBUTION.md` (or the repo-wide notices file) from the first imported model. CC0 assets get a provenance line anyway (courtesy and auditability).

---

## 6. Free tooling, libraries, and assets (no-cost path, licences, traps)

The recommended stack deliberately needs **no paid dependency and no new Godot addon**. Everything below is optional or adopter's choice. Licences were checked at the sources in §8 (December 2026); re-verify at download time.

### 6.1 Core toolchain (all free)

| Tool | Role in this spike | Licence / cost | Integration with Godot 4.8 | Notes / traps |
| --- | --- | --- | --- | --- |
| **Godot 4.8 built-ins** (`SubViewport`, `TextureRect`, `ViewportTexture`, `Camera3D`, `WorldEnvironment`, `DirectionalLight3D`, `MeshInstance3D`, `MultiMeshInstance3D`, `StandardMaterial3D`, `Tween`, `CPUParticles3D`, `GLTFDocument`/glTF importer) | Everything in §4 | MIT (engine) | Native | No addon/plugin enable step; zero autoloads preserved |
| **Blender** (4.x/5.x) | Kitbash/modeling, vertex colours, decimate, UV-free export, glTF 2.0 `.glb` export (built-in exporter) | GPL-3.0-or-later **application**; models you export are yours | Commit `.glb`; do not require `.blend` at import time in CI | GPL applies to Blender itself, not its output (standard understanding; not legal advice) |
| **Blockbench** | Box/low-poly modeling for chunky minis, GLB/glTF export, beginner-friendly alternative to Blender | GPL-3.0 **application**; per FAQ outputs are your artwork | Export `.glb`/`.gltf` → Godot import | `.bbmodel` is an editor source format, not a runtime asset |
| **glTF-Transform** (`@gltf-transform/cli`) | Optional CLI to inspect/prune/dedupe `.glb`, verify sizes | MIT | Runs pre-commit on `.glb` files | Node.js dependency (tool only) |
| **meshoptimizer / gltfpack** | Optional mesh compression/optimization | MIT | Verify Godot 4.8 import of `EXT_meshopt_compression`/`KHR_mesh_quantization` before use | Not needed at 30 KB per model; skip in v1 |
| **Godot GLTFDocument** | Optional in-engine/tool-script baking (e.g., Option D frame rendering via `SubViewport.get_texture().get_image()`) | MIT | Built-in | For sprite bake, Blender rendering or a Godot tool viewport both work |
| **Phantom Camera** (Godot addon) | Optional: camera framing/transitions if a future version wants subtle camera moves | MIT (addon) | Copy to `addons/phantom_camera`, enable plugin; requires Godot 4.4+ | Not needed for fixed-camera v1; keep MIT notice if vendored |
| **Effekseer + EffekseerForGodot4** | Optional VFX authoring/runtime if 3D particles outgrow built-ins | MIT (editor, runtime, Godot plugin); sample effect data CC0 | GDExtension plugin with native binaries per platform; pin a release | Large binaries (~tens of MB; iOS libs can be dropped), added CI/export surface — defer; v1 uses Tween + CPUParticles3D/quad puffs |
| **Material Maker** | Optional procedural material authoring | MIT | Export textures/materials; only if textured materials are ever needed | Overkill for flat vertex-colour minis |
| **Krita / GIMP / Inkscape / Pixelorama** | Optional 2D touch-ups: tiny emission masks, radial blob-shadow PNG, UI icons/decals | GPL-3.0 (Krita, GIMP, Inkscape) / MIT (Pixelorama) — tools; outputs yours | Export PNG/SVG into `assets/` | Prefer procedural blob shadow (shader or generated `ImageTexture`) to avoid an asset entirely |
| **ImageMagick** | Optional batch sprite-sheet assembly for Option D | ImageMagick licence (permissive, Apache-2.0-compatible style) | CLI on baked frames | Only needed for the sprite fallback |

### 6.2 Free 3D asset packs and sources (prototype bodies, props, kitbash sources)

| Source / packs | Licence & attribution | How to use here | Traps / caveats |
| --- | --- | --- | --- |
| **Kenney** (kenney.nl) — *Mini Characters* (40 assets, animated, ~700–880 tris/char), *Blocky Characters* (18 skins, 27 anims), *Factory Kit* (140 industrial models), *Conveyor Kit* (~60), *City Kit (Industrial)* (25), *Tower Defense Kit* (160), *Modular Buildings* (90+), *Game Icons* | **CC0** (no attribution required; appreciated). Some formats: GLB/FBX/OBJ/glTF + single colour texture | Best zero-risk bridge/kitbash source: bases, industrial props (cogs, pipes, crates, boilers), blocky prototype bodies for Phase 1; repaint to faction palettes | Style is brighter/blockier than Iron Charter; use as scaffolding or heavily kitbashed, not necessarily final look. Respect trademark/endorsement norms (don't imply Kenney endorses the game) |
| **Quaternius** (quaternius.com) — *Ultimate Modular Men* (11 characters, 4 swappable parts, 24 anims, CC0), *Cyberpunk Game Kit* (71 models incl. animated character, platforms, turrets, CC0), other kits | Per-pack: **CC0** or **QAL** (QAL = free commercial use, no direct resale of the kit). FAQ: most kits CC0 or QAL; no attribution required | Modular men/outfits are good body/head scaffolds; cyberpunk props for Industry/Underworld accents | **Check each pack page**: not every Quaternius kit is CC0; QAL forbids reselling the kit itself as an asset pack |
| **KayKit** (Kay Lousberg, itch.io / GitHub) — *Adventurers*, *Skeletons*, *Character Animations*, *City Builder Bits*, *Resource Bits*, etc. | **CC0** for the free packs (no attribution required); ask not to resell unmodified copies | Character rigs/anims and city/resource bits as stand-ins or kitbash sources; single gradient atlas style | Same itch profile also sells **paid EXTRA/SOURCE/Complete tiers** and mystery packs — licence is per pack page; only take files explicitly marked CC0 |
| **Poly Pizza** (poly.pizza) | Mostly **CC0 / CC-BY** (per-model); CC-BY needs attribution | Grab-bag of small props (gears, lanterns, crates, tools) to be reworked | Filter/record licence per model; avoid anything unclear; API/ToS for bulk download |
| **OpenGameArt** | Mixed: CC0, CC-BY, CC-BY-SA, GPL | Filter CC0/CC-BY for CC0/attribution-only parts | Avoid CC-BY-SA/GPL art while repo licence `U-01` is undecided; check per-file licence |
| **Sketchfab** | Downloads carry CC licences (CC0, CC-BY, and NC/ND/SA variants); account required | Occasional CC0/CC-BY props | Avoid NC/ND/SA; verify author/provenance; some "free" models require payment; no bulk scraping |
| **Poly Haven / ambientCG** | **CC0** | Optional HDRIs/textures; not needed for flat vertex-colour minis | Irrelevant to the recommended style; skip unless experimenting with lighting |
| **Mixamo** (Adobe) | Free with Adobe ID; royalty-free for commercial games; **no raw redistribution**; **no AI training**; proprietary | Not recommended for chunky minis (photoreal-ish humans, auto-rigger only bipeds, requires account) | Not open source; account/ToS dependency; can't ship raw animation files as an asset pack; animations may clash with rigid miniature style |
| **Unity Asset Store / Unreal Fab / legacy UE Marketplace / Quixel** | Proprietary EULAs; Unity assets are Unity-only; legacy UE Marketplace items are UE-only; Fab freebies vary per listing | Do not use | Licence traps for a Godot repo even when the price is $0 |

### 6.3 Fonts and icons (UI polish only; optional)

| Resource | Licence | Fit | Notes |
| --- | --- | --- | --- |
| **Google Fonts** — Oswald, Barlow Condensed, Rajdhani, Share Tech Mono, IBM Plex Sans/Mono Condensed, Saira Condensed, Chakra Petch, Bebas Neue | **SIL OFL 1.1** | Condensed industrial headers, mono numerals for P/T and resource counts, plaque labels | Free, redistributable; ship the `OFL.txt` + copyright line(s) with the font files/notices; OFL forbids selling fonts by themselves; reserved font names apply to modified fonts. Godot's built-in fallback (Open Sans, OFL) remains the baseline |
| **game-icons.net** (4,000+ SVGs) | **CC-BY 3.0** (two contributors CC0) | Keyword/status/resource icons (e.g., pinned, debt, ward, command, leverage, counters, type glyphs) if the plates need glyphs | Attribution required: "Icons made by {author}. Available on https://game-icons.net" — record author per icon in the notices file; CC-BY is fine once U-01 permits attribution |
| **Kenney Game Icons** | **CC0** | Alternative if attribution-free icons are preferred | Smaller/less thematic set |
| **Lucide** (ISC), **Tabler Icons** (MIT), **Material Symbols** (Apache-2.0), **Font Awesome Free** (icons CC-BY 4.0, fonts OFL 1.1) | Permissive/attribution | Generic UI icons if ever needed | Keep notices where required; existing procedural `UiEmblem` remains the faction identity |
| **Godot Shaders** (godotshaders.com) / shader snippets | Per-shader (commonly CC0/MIT/CC-BY — check each) | Optional dissolve/spawn, outline, hologram-foil effects | Record author + licence per shader; don't paste unlicensed shaders |

### 6.4 AI generation / ML tools (optional; not required for the recommended path)

| Tool | Licence / cost (checked) | Practicality | Recommendation / trap |
| --- | --- | --- | --- |
| **TripoSR** (VAST-AI/Stability AI) | **MIT** (code + pretrained weights) | Single-image → 3D, ~6–8 GB VRAM, fast | Cleanest licence for a local blockout generator; output topology is messy, needs retopo/cleanup; provenance of AI output may be uncopyrightable; not needed for chunky minis |
| **TRELLIS / TRELLIS.2** (Microsoft) | **MIT** for code & models (some submodules differ, e.g., nvdiffrast; TRELLIS.2 needs 24 GB NVIDIA/CUDA and is Linux-tested) | Image/text → textured 3D | Permissive, heavy hardware; treat outputs as reference/blockout only |
| **TripoSG, UniRig** (VAST) | **MIT** | Image-to-shape, auto-rigging | Same caveats |
| **InstantMesh** (TencentARC), **Step1X-3D** (StepFun) | **Apache-2.0** | Image-to-3D, higher VRAM for Step1X | Same caveats |
| **Stable Fast 3D / SPAR3D** (Stability AI) | **Stability AI Community License**: free under US$1M annual revenue, registration/HF agreement, notice/"Powered by Stability AI", revocable | ~6–10 GB VRAM | **Trap for a project whose commercial future is unknown**; not open source |
| **Hunyuan3D 2.x** (Tencent) | **Tencent Hunyuan 3D Community License**: not licensed in EU/UK/South Korea, ~1M MAU cap, notice/possible approval | Good textured output | **Trap**: territory + scale restrictions incompatible with a globally distributed repo/game |
| **Hosted generators** (Meshy, Tripo, Rodin/Hyper3D, CSM, Kaedim) | Proprietary SaaS; free tiers/credits; output rights vary by tier/plan and change | Zero setup, good-looking textured output | Not free-as-in-open; free-tier outputs may carry attribution or license limits; accounts/ToS; **do not build a required pipeline on them** |
| 2D concept generators: **FLUX.1 [schnell]** (Apache-2.0), **FLUX.1 [dev]** (non-commercial licence), **SDXL** (CreativeML OpenRAIL++-M — use restrictions, not OSI), **ComfyUI** (GPL-3.0 app) | Mixed; see left | Moodboards/concept silhouettes only | Model licence restrictions flow to outputs in some cases; outputs may lack copyright; never prompt living artists' styles/IP for shipped assets |
| **Mixamo** (3D human animation) | Proprietary, free with Adobe ID; no raw redistribution, no AI training | Not suited to chibi miniatures | Flagged in §6.2 |

**Recommended AI policy (Proposed):** AI tools are optional ideation/blockout aids only, never a required build step. Prefer permissively licensed local models (MIT/Apache) if used; do not commit outputs of restricted-licence models; record provenance for every committed asset; the final shipped minis should be original hand-authored or CC0-kitbashed work with clean provenance.

### 6.5 Licensing policy for an undecided repository licence (`U-01`)

- **Preferred tier — original work + CC0 + MIT/Apache-2.0/OFL (with notices) + CC-BY (with attribution):** everything recommended for v1 fits here. CC0 and original assets create no obligations if the designer later picks a proprietary, source-available, or open-source licence for the repo.
- **Record-keeping:** maintain a notices file (e.g. `assets/models/standees/ATTRIBUTION.md` plus a repository-level `THIRD_PARTY_NOTICES.md` when non-CC0 or licensed code/fonts/icons first land) listing: asset/file, title, author, source URL, licence (SPDX id), modifications made, attribution text shown in-game. Surface in a credits screen later.
- **Avoid while `U-01` is undecided:** CC-BY-SA / GPL / AGPL art or code (share-alike/copyleft obligations on combined/distributed work), CC-BY-NC, CC-BY-ND, "free for non-commercial", proprietary EULA assets (Unity Asset Store, legacy Unreal/Fab UE-only, Quixel), free-tier outputs of SaaS with unclear terms, restricted AI model licences (Stability Community, Tencent Hunyuan Community, Meta SAM 3D custom licence), and Mixamo raw files.
- **Tools vs. assets:** Blender/Blockbench/Krita/GIMP/Inkscape are GPL applications; using them does not make their output GPL. Do not commit tool binaries into the repo. For Godot addons (if any are adopted), vendor only under `addons/` with their `LICENSE` file and prefer MIT; the recommended path adds none.
- **Godot import artefacts:** commit `.glb` and `.glb.import`; `.godot/` cache is already ignored; `*.gd.uid` is ignored by this repo's `.gitignore` and regenerated by `godot --headless --import`. Never commit `.blend` binaries or `.godot/imported/` outputs.

---

## 7. Open designer decisions and recommendations

| ID | Decision | Why it matters | Recommendation (Proposed unless marked) | Classification |
| --- | --- | --- | --- | --- |
| V-01 | **Standee scope:** Units + Leaders only, or all permanents (incl. Infrastructure)? | Sets art volume (57 models vs +9 infrastructure props) and stage clutter | **Units + Leaders only** (tokens included as 3D shared pawns). Infrastructure stays 2D card; optional static props later | Proposed (designer confirmation requested) |
| V-02 | **Do hand/piles/zoom ever become 3D cards?** | Huge cost/readability risk; procedural card faces would need textures | **No** — all cards outside the battlefield Units lane stay 2D exactly as today; hover zoom stays 2D | Proposed |
| V-03 | **Camera feel:** fixed perspective diorama (FOV ~30°, near row = you, far row = opponent) vs. near-orthographic flat elevation vs. slight orbit/parallax on hover | Affects readability, alignment, and whether 3D looks like a tabletop or a diagram | **Fixed perspective diorama**, no user camera control in v1; optional very subtle camera parallax later only if designer asks | Unresolved (taste); default fixed perspective |
| V-04 | **Art direction sign-off:** chunky 2.5–3-head tabletop miniatures, flat/vertex-colour, non-photoreal, faction base shapes (square/hex/gear/coin/shard) | Art identity is the main deliverable of Phase 1 | Approve the §3 direction or send a concrete mood/priority revision before Phase 1 art starts | Unresolved (designer) |
| V-05 | **Leaders:** visibly larger/unique plinth (1.25× scale, double rim, signature prop, idle flourish)? | Leaders are centrepieces and a gameplay identity anchor | **Yes** | Proposed |
| V-06 | **Tokens:** 3D pawns (Citizen neutral warm-grey; Conscript red-orange cap/flag) vs. 2D tokens? | Muster/Assemble/Conscription can flood the board; tokens need instant distinction from real Units | **3D mini pawns** on thin round discs, shared meshes/instancing; smaller than Units; never styled like a full Unit | Proposed (designer confirmation requested) |
| V-07 | **Motion intensity & default:** always-on subtle idle sway/bob + event lunge/recoil/topple; or event-only; or static minis? | Table presence vs. distraction/accessibility/motion sensitivity | Subtle idle + short event motions, **Reduced Motion** setting, user toggle On/Off/Auto | Unresolved; default as recommended |
| V-08 | **3D card tilt / foil on hover/zoom** | Would need rendering card faces to textures (no art pipeline for cards today) | **Defer / not in scope**; keep existing 2D hover lift/glow; revisit after standees ship | Proposed |
| V-09 | **Infrastructure & Doctrine 3D presence** | Could add tabletop richness (small machines/monuments) | Defer to post-pilot; optional static props on the same stage if the pilot delights | Proposed |
| V-10 | **User-facing controls:** where the On/Off/Auto toggle and Reduced Motion live (Match Setup/Options/top bar) and whether `auto` defaults On | Users on weak/unsupported hardware and motion-sensitive players need an exit | Persist in `user://settings.cfg`; default `auto` (On when display+renderer available, Off headless); dev flags `--standees=…` | Proposed (Implementation choice for storage) |
| V-11 | **Model authoring & licence posture:** who makes the final minis (designer, agent-built kitbash, CC0-derived, commissioned artist) and is CC-BY attribution acceptable under the future repo licence `U-01`? | Determines Phase 2 schedule, quality ceiling, and notices burden | Prefer original + CC0; allow CC-BY (with notices) if designer is comfortable; no SA/GPL/NC/paid-EULA/AI-restricted assets; decide before Phase 2 | Unresolved (designer) |
| V-12 | **Mirror-match ownership cues:** same faction on both sides in 1v1 | Same-faction minis look identical | Rely on row position (yours near, opponent far) + plate border; optional subtle seat-accent ring on the base rim | Proposed |
| V-13 | **Legacy 56-card pool coverage before RESET-50 cutover** | Legacy Units (22 + 10 Leaders) are still live | Map legacy cards to faction-generic standees / 2D fallback; do not model legacy-only art | Proposed |
| V-14 | **Addon policy:** stay engine-only, or adopt optional MIT addons (Phantom Camera / Effekseer) later | Each addon adds plugin enable steps, binaries, upgrade surface | Stay engine-only for Phases 0–2; add nothing unless a concrete effect cannot be done with built-ins | Proposed |

**What needs designer input before Phase 1 art starts:** V-01, V-03, V-04, V-06, V-07, V-11 (plus a decision on whether Phase 0 should be implemented now as an S task).

---

## 8. Sources and references

**Repository files consulted:** `project.godot`; `AGENTS.md`; `ARCHITECTURE.md`; `TESTING.md`; `DECISIONS.md` (I-28, I-32, I-35, I-36, E-27, U-01); `docs/design-brief.md`; `docs/design-reset/FACTION_VISION_OVERVIEW.md`; `docs/design-reset/reset-alpha-pool.md`; `src/ui/arena_view.gd`; `src/ui/arena_layout.gd`; `src/ui/arena_feedback.gd`; `src/ui/ui_motion.gd`; `src/ui/card_widget.gd`; `src/ui/card_presentation.gd`; `src/ui/card_type_decor.gd`; `src/ui/theme.gd`; `src/ui/ui_presenter.gd`; `src/ui/backdrop.gd`; `src/ui/emblem.gd`; `src/ui/boot.gd`; `src/ui/controller.gd`; `src/core/state/player_view.gd`; `tests/unit/ui/slice_presentation_smoke_test.gd`; `tests/unit/architecture/{reset22_ui_boundary_test,reset31_slice_boundary_test,seeded_randomness_test,core_boundary_test}.gd`; `tools/ci.py`; `tools/ci_smoke.gd`; `.gdlintrc`; `.gitignore`.

**Godot documentation (engine facts):**

- Overview of renderers (feature matrix: Compatibility vs Mobile vs Forward+; lights/shadows; MSAA 3D yes / MSAA 2D no / FXAA/SMAA/TAA no; SSAA; PCSS/contact shadows): <https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html>
- 3D antialiasing: <https://docs.godotengine.org/en/stable/tutorials/3d/3d_antialiasing.html>
- `Viewport` (`transparent_bg`, `scaling_3d_scale`, `msaa_3d`, `render_target_update_mode`): <https://docs.godotengine.org/en/stable/classes/class_viewport.html>
- `SubViewport`: <https://docs.godotengine.org/en/stable/classes/class_subviewport.html>
- Using viewports: <https://docs.godotengine.org/en/stable/tutorials/rendering/viewports.html>
- Environment and post-processing (`BG_COLOR`, `BG_CANVAS`, glow in Compatibility): <https://docs.godotengine.org/en/stable/tutorials/3d/environment_and_post_processing.html>
- 3D lights and shadows (Compatibility multi-pass note): <https://docs.godotengine.org/en/stable/tutorials/3d/lights_and_shadows.html>
- Available 3D formats (glTF 2.0 recommended; `.blend` shells out to Blender): <https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/available_formats.html>
- `GLTFDocument`: <https://docs.godotengine.org/en/stable/classes/class_gltfdocument.html>
- Godot 4.8 release notes (decals in Compatibility, Trail3D, Forward+/Mobile texture streaming): <https://godotengine.org/releases/4.8>

**Free tools, assets, and licences (checked December 2026):**

- Blender (GPL-3.0-or-later; glTF exporter): <https://www.blender.org/> ; <https://docs.blender.org/manual/en/latest/addons/import_export/scene_gltf2.html>
- Blockbench (GPL-3.0; output ownership FAQ): <https://www.blockbench.net/> ; <https://www.blockbench.net/wiki/blockbench/faq/> ; <https://github.com/JannisX11/blockbench>
- glTF-Transform (MIT): <https://gltf-transform.dev/> ; <https://github.com/donmccurdy/glTF-Transform/blob/main/LICENSE.md>
- meshoptimizer / gltfpack (MIT): <https://meshoptimizer.org/gltf/> ; <https://github.com/zeux/meshoptimizer>
- Phantom Camera (MIT): <https://github.com/ramokz/phantom-camera> ; <https://phantom-camera.dev/>
- Effekseer (MIT) / EffekseerForGodot4 (MIT): <https://effekseer.github.io/en/> ; <https://github.com/effekseer/EffekseerForGodot4>
- Kenney (CC0): <https://kenney.nl/assets> — Mini Characters <https://kenney.nl/assets/mini-characters>; Blocky Characters <https://kenney.nl/assets/blocky-characters>; Factory Kit <https://kenney.nl/assets/factory-kit>; City Kit (Industrial) <https://kenney.nl/assets/city-kit-industrial>; Conveyor Kit <https://kenney-assets.itch.io/conveyor-kit>; Tower Defense Kit <https://kenney.nl/assets/tower-defense-kit>
- Quaternius (CC0/QAL per pack): <https://quaternius.com/> ; Ultimate Modular Men <https://quaternius.com/packs/ultimatemodularcharacters.html> ; Cyberpunk Game Kit <https://quaternius.com/packs/cyberpunkgamekit.html> ; FAQ <https://quaternius.com/faq.html>
- KayKit (CC0 packs; paid tiers on same profile): <https://kaylousberg.itch.io/kaykit-adventurers> ; <https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0>
- Poly Pizza: <https://poly.pizza/> ; OpenGameArt: <https://opengameart.org/> ; Sketchfab: <https://sketchfab.com/> ; Poly Haven (CC0): <https://polyhaven.com/> ; ambientCG (CC0): <https://ambientcg.com/>
- Mixamo licensing FAQ: <https://helpx.adobe.com/en/creative-cloud/faq/mixamo-faq.html>
- Godot Shaders: <https://godotshaders.com/> ; Material Maker (MIT): <https://github.com/RodZill4/material-maker> ; Krita: <https://krita.org/> ; GIMP: <https://www.gimp.org/> ; Inkscape: <https://inkscape.org/> ; ImageMagick: <https://imagemagick.org/>
- Game-icons.net (CC-BY 3.0): <https://game-icons.net/about.html> ; <https://github.com/game-icons/icons>
- Lucide (ISC): <https://lucide.dev/> ; Tabler Icons (MIT): <https://tabler.io/icons> ; Material Symbols (Apache-2.0): <https://fonts.google.com/icons> ; Font Awesome Free licence: <https://fontawesome.com/license/free> ; Kenney Game Icons (CC0): <https://kenney.nl/assets/game-icons>
- Google Fonts (SIL OFL 1.1): <https://fonts.google.com/> ; SIL OFL 1.1: <https://openfontlicense.org/>
- TripoSR (MIT): <https://github.com/VAST-AI-Research/TripoSR> ; TRELLIS (MIT): <https://github.com/microsoft/TRELLIS> ; Stability AI Community License: <https://stability.ai/license> ; Stable Fast 3D: <https://huggingface.co/stabilityai/stable-fast-3d> ; ComfyUI (GPL-3.0): <https://github.com/comfyanonymous/ComfyUI>

---

*End of Visual Spike 02. Report only: no repository files other than this new document were created or modified.*
