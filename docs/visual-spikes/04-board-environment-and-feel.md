# Visual Spike 04 — Board Environment & Feel

**Status:** Visual design spike — **report only**. No existing repository file, code, data, or test is changed by this spike.
**Baseline:** `main` at `53f1722` (read 2026-12-28). Reset alpha scope: 5 factions, 65 cards / 10 Leaders / 10 Doctrines, 13 keywords, 24-Unit-minimum decks.
**Deliverable:** `docs/visual-spikes/04-board-environment-and-feel.md`.
**Authority labels used here** (per `AGENTS.md` / `DECISIONS.md`):

- **Observed** — verified from the repository at this baseline.
- **Proposed** — visual, UX, or content direction awaiting designer approval.
- **Implementation choice (recommended)** — technical path owned by the coding agent unless the designer objects.
- **Unresolved** — needs designer input (collected in §6.3).

All art-direction, layout, theming, and asset proposals below are **Proposed** until accepted. No gameplay rule, card, keyword, counter, zone, or deck rule is changed by anything in this document. The designer's clarification on free external tools/assets is incorporated in §5.4.

---

## 0. Executive summary

### The problem in one sentence

The current Arena screen is a **functional dark-slate dashboard**: rounded panels, amber labels, blank dark lanes, and an almost invisible procedural backdrop. It reads cleanly, but it does not yet look like *competing institutions contesting a dark-industrial capital*.

### The recommendation in one sentence

Adopt **“The Charter Table”** as the game's visual home: a gaslit war-room table where each organization's half is a **faction desk kit** (its materials, seal, gauge, and inlay) and the center is a neutral, unclaimed **Charter Line**; build it as **2D+ (Control theme + 9-slice textures + baked/layered 2D environment + light shaders)**, not a live 3D table.

### Top recommendations

1. **Create one focal spine: the Charter Line (§4.2).** Replace the separate 46 px app bar + floating 40 px center bar feel with one integrated table rail + a central neutral *Charter Line*: unclaimed five-socket medallion, turn number, five-phase brass track, status/prompt, and a docked action pod (`End Development`, `Confirm Attack`, `Clear`, `Drop to Play`). The capital is visibly *contested*, never owned.
2. **Make each side a place, not a panel (§2, §3, §4.3).** Replace the 72%-transparent `BoardMat` with a mat that has material, edge, and faction kit: Government = chancery marble/blueprint glass and verdigris brass; Military = riveted gunmetal and oxblood; Industry = blackened cast iron, copper, soot; Commerce = bottle-green leather, gilt ledger lines, diamond seal; Underworld = lacquered black glass with violet underlight and keyhole-eye seal. Primary faction dominates; secondary coalition is a thin accent pin/stripe.
3. **Fix hierarchy and type before adding art (§1, §4).** The baseline uses 7–8 px section hints/titles at 1280×720, all panels at the same visual weight, and a permanent orange `DROP TO PLAY` box competing with every primary action. Proposed: minimum 10 px labels, 13–14 px body, 22–24 px Life numbers, one primary brass CTA, status text 12–13 px, and `Drop to Play` that only lights while dragging.
4. **Turn game objects into physical metaphors (§4.4).** Piles become a Processed **spindle** (adjacent to the resource gauges it feeds), Graveyard **disposal tray**, Exile **sealed case**, Deck **archive stack**, Operations **wax-sealed folios**, Life a **targetable Charter Seal medallion**, resources **faction gauges**, counters **stamped ledger chips** with icons + labels. All keep current click/drop/tooltip behavior and exact state semantics.
5. **Give empty space a job (§4.3).** Replace blank dark lanes with faint blueprint ghost slots (≤12% opacity) and 11–12 px zone headers/counts; remove most 7 px instructional hints and rely on existing tooltips/help.
6. **Bundle an intentional, free type/icon system (§5.4).** OFL fonts (Source Serif 4, Barlow + Barlow Semi Condensed, IBM Plex Mono) and a small icon set (Lucide ISC + Game-icons.net CC BY 3.0) replace the current theme fallback font and developer-looking labels.
7. **Roll out in three phases (§6.1).** Phase 1 (layout/type/palette/procedural chrome, no external art) delivers most of the perceived improvement; Phase 2 adds the environment/faction art, shaders, and site sync; Phase 3 covers illustrations and optional extras. Avoid live 3D, avoid non-commercial/free-tier traps, and keep every third-party input license-clean while U-01 is unresolved.

### Status at a glance

| Area | Baseline (`53f1722`) | After this spike's recommendation |
| --- | --- | --- |
| Backdrop | Procedural gradient + near-invisible grid/gear arcs (`src/ui/backdrop.gd`) | Baked/layered gaslit war-room environment with optional gentle parallax/shaders and a static fallback |
| Mat | 72%-alpha rounded `StyleBoxFlat`; same for both sides | Neutral slate/leather table plated with five faction kits; coalition secondary accent |
| Focal point | None; 46 px top bar + 40 px overloaded center bar | Top rail + neutral **Charter Line** with unclaimed Charter Seal |
| Faction color | 22 px emblem + thin card border; amber chrome collides with Industry/Commerce | Faction-owned mat trim, gauges, seals, watermark; neutral chrome decoupled to brass/gaslight |
| Piles / resources | Text tiles in rounded boxes; Processed third in row | Physical object metaphors; Processed next to gauges; counts 10–11 px |
| Typography | Theme fallback font; 7–8 px hints | OFL trio; labels ≥10 px, body 13–14 px |
| Setup / game over | Flat form panels / plain dim overlay | Two rival dossiers / stamped match-record folio |
| Runtime tech | 2D Controls + procedural draw, GL Compatibility | 2D+ hybrid: 9-slice, layered 2D backdrop, light shaders; no live 3D |
| External assets | Only `assets/icon.*`; no bundled font | §5.4 curated free stack + `CREDITS.md` / `THIRD_PARTY_NOTICES.md` |

---

## 1. Current board & UI audit

### 1.1 What exists today (observed structure)

The current shell is built in code (no scenes beyond `src/ui/boot.tscn`), with `project.godot` at 1280×720 base, fullscreen (`window/size/mode=3`), `canvas_items` stretch + `expand` aspect, and `gl_compatibility` renderer.

#### 1.1.1 App shell and screen flow

| Region / screen | Baseline implementation (`53f1722`) | Notes |
| --- | --- | --- |
| App root | `src/ui/boot.gd` builds `UiBackdrop` → 8 px `MarginContainer` → `TopBar` (min 46 px) + content holder (arena + setup overlay z=10) + modal layer z=80 | No main menu; full-screen game opens directly onto Match Setup |
| Top bar | 30 px app icon; “IRON CHARTER” 18 px + **“ARENA PLAYTEST”** 9 px; Ghost/Secondary buttons: Actions, Log, Help, Update panel, Match Setup, Quit | Internal playtest label is player-facing |
| Arena root | `src/ui/arena_layout.gd`: VBox = opponent bar (34 px) → opponent mat → center bar (40 px) → player mat → player bar (34 px) → hand panel (min 114 px); 2 px gutters | Fixed 1 v 1 (`_opponent` / `_player`); FX layer z=50, hover zoom z=60, game-over layer z=70, modals z=80 |
| Arena flow | `src/ui/arena_view.gd` consumes `PlayerView` + legal actions; drag/drop + click; center-bar primary buttons; automatic phase advance; combat staging; decision modal (minimizable) | Rules-free and projection-safe; no UI rule computation |
| Setup | `src/ui/setup_screen.gd`: dim overlay + header + two `SeatPanel`s + bottom bar; faction row of 5 toggle buttons; Leader/Doctrine `OptionButton` dropdowns; two 62 px text previews; seed field; Start/Cancel | Functional; visually a settings form |
| Modals | `boot.gd` modal layer: 580 px panel, scroll body, Actions fallback list, Log, Help, pile/card/doctrine info, payment/blocker-order/generic decision flows, confirmations | Behavior is rich; all styling is flat panels |
| Legacy sidebar | `src/ui/action_panel.gd` (right-side action panel + log) still exists and is included in the UI boundary test, but is not mounted by `boot.gd` | Do not spend art budget on it unless a sidebar returns |
| Site | `site/index.html` inline CSS; `site/cards.html` generated by `tools/build_site_cards.py` (checked in CI); `site/gameplay.png` 1600×830 | Site is coherent but generic dark SaaS; `cards.html` and parts of `index.html` still describe the legacy 56-card / 15-keyword set at this baseline |

#### 1.1.2 Match screen anatomy (observed)

| Zone | Layout / sizes at base scale | What it looks like |
| --- | --- | --- |
| Player side bar | 34 px `SideBarPanel`; 22 px emblem; role 8 px; name 14 px; `LIFE` 8 px + 20 px value; drop hint 9 px; status 10 px right; reset counter labels ≈9.5 px | Thin dark strip; name in faction color; doubles as attack/target drop zone on the Life area |
| Board mat | `BoardMat` = `StyleBoxFlat` `rgba(0.048,0.055,0.072,0.72)`, 8 px radius, 1 px border, 5 px padding; each mat ~210 px tall at 1280×720 | Nearly transparent over the same dark background; reads as a rounded section, not a physical mat |
| Tier 1 (battlefield) | HBox: `support` 198 px (Leader 96 px + Doctrine 96 px) │ divider │ Units (expand, ratio 1.45) │ divider │ Infrastructure (min 140 px, expand, ratio 1.0) │ divider │ Operations (154 px) | Each section has only a 2 px amber tick, 8 px uppercase title, 7 px hint, and 1 px vertical dividers |
| Tier 2 (support rail) | 56 px `SupportStrip`: Resources (expand, ratio 1.0) + 5 pile tiles (ratio 1.15) in order **Graveyard, Exile, Processed, Deck, Hand** | Resource chips are 128×24 rounded rectangles with text (`IND  2/2`, `GEN  1/2`); pile tiles show a 34×38 preview, 8 px title, 11 px count, 8 px top-card label |
| Center bar | 40 px `BarPanel`: `TURN 1` 14 px, initiative label, five phase pills (`START/DRAW/DEVELOPMENT/COMBAT/END`), status 11 px clipped to 96 characters, up to 2 primary buttons, `DROP TO PLAY` drop zone 138×28 | Phase state works well; too many roles in one 40 px strip; bright filled amber `DROP TO PLAY` is always visually loud |
| Hand | Min 114 px `FieldPanel`; 64 px tag column (`HAND`, count 9 px); horizontal `ScrollContainer` of 92×106 cards, non-overlapping, centered | Reads as a toolbar strip rather than cards held at the table edge |
| Card widgets | `UiCardWidget` custom `_draw`: board 100×116, hand 92×106, command 96×110, mini 34×46, pile 40×48, zoom 330×462; fallback `ThemeDB.fallback_font`; card back draws `assets/icon.png` | Type is shown by a color ribbon + icon + label; art is a procedural gradient block; compact cards omit rules text until hover zoom; full zoom rules auto-fit 11→8 px |
| Game over | Full-rect dim `rgba(0.02,0.025,0.035,0.78)` + 420 px `GameOverPanel`: `VICTORY/DEFEAT/DRAW` 34 px, result, `Turn N`, buttons New Match / Replay Same Seed / View Board | Blunt overlay; hides the board; no match summary |
| Backdrop | `UiBackdrop._draw`: 28 gradient bands, 5 very low-alpha amber circles, 56 px white grid at alpha 0.018, three brass arcs at alpha ≤0.055, one teal arc at 0.045 | Effectively a flat dark gradient at normal viewing distance |
| Theme | `UiTheme` colors (deep `#08090c`-range blues, amber `#f2b352`, teal `#5cc7c2`, red, green, steel) + ~20 `StyleBoxFlat` variations, radius 4–12 px | Consistent but generic “dark dashboard”; every panel has the same construction grammar |

#### 1.1.3 What the current screenshot shows

`site/gameplay.png` (1600×830; board area cropped below the top bar) shows Industry vs Military on turn 5, Development phase:

- Two large, nearly black mats with faint divider lines and empty areas dominating Infrastructure and Operations.
- Cards are small, dark rounded rectangles with colored rims and green READY/playable glows; a single amber-filled `End Development` button and a bright `DROP TO PLAY` plate are the strongest colors on screen.
- Piles and resource chips are uniform dark rounded boxes; nothing visually connects “Processed” to “Resources”.
- No environment, no mat material, no table edge, no focal object, and no sense of a place called the capital.

### 1.2 What works and must be preserved

These are real assets; visual work should wrap them, not replace or fork them.

1. **The two-tier mat maps cleanly to the rules.** Leader/Doctrine/Units/Infrastructure/Operations on top; resources + five inspectable piles beneath. Every zone and pile has a home, and all eight zones are reachable.
2. **Rules-free UI boundary.** `src/ui/` renders `PlayerView`, legal actions, registry/content data, and submits intents; `tests/unit/architecture/reset22_ui_boundary_test.gd` enforces no rules computation in presentation files. Any visual layer must stay in the UI layer.
3. **Hidden-information discipline.** Face-down Operations show card backs; opponent hand/deck show counts/backs; pile inspection is projection-safe. Art must not add “peeking” affordances or leak identities.
4. **Interaction completeness.** Drag-and-drop onto sections/targets, click-to-act, multi-choice menu, `DROP TO PLAY`, minimizable decisions with reopen, explicit combat staging (`Confirm Attack` / `Confirm Blocks` / `Clear`), fallback full action list, match log, Help, confirmations, keyboard `Esc`.
5. **Readability mechanisms already present.** Hover zoom 330×462 with edge clamping, playable green glow, selected gold outline, valid/invalid drop outline, remaining-toughness P/T display, status badges, keyword tooltips, projected counter badges, combat preview text.
6. **Scaling foundation.** Fullscreen default, 1280×720 logical base, `canvas_items` + `expand`, `_ui_scale = clamp(size.y / 648.0, 0.85, 1.8)` for arena elements, hover zoom scales with it; headless test suite covers layout helpers and critical interaction paths.
7. **Existing palette and icon motif.** Deep navy/charcoal + warm amber + teal + five faction hues are a good base; `assets/icon.svg` (ratchet gear ring, three towers, ember diamond, teal arcs) is a distinctive mark worth turning into the game's core motif system.
8. **Site information architecture.** Hero → board → how it plays → factions → alpha features → download → FAQ is clear; the screenshot frame and faction top-border cards are a usable starting point.

### 1.3 What feels flat, generic, or uninspiring

| # | Issue (observed) | Why it matters |
| --- | --- | --- |
| 1 | **“Dark SaaS dashboard” surface language.** Every region is a rounded `StyleBoxFlat` slate panel with an amber accent line. There is no material, edge, light, depth, or place. | It reads as an admin tool, not a tabletop contest in a dark-industrial world. |
| 2 | **Backdrop is imperceptible.** Grid alpha 0.018 / gear arcs ≤0.055 over near-black; `BoardMat` is 72% transparent over the same color. | All the procedural backdrop code produces almost no visual result; the board and background visually merge into one flat field. |
| 3 | **No focal hierarchy.** Top bar, bars, mats, support rail, center bar, and hand all have similar darkness and weight. Empty lanes are huge blank slabs; cards, piles, and text compete without a clear visual path. | Player attention has to search for “what matters now”; the board does not feel composed. |
| 4 | **Empty states are dead space.** “No units deployed”, “No infrastructure built”, “No Operations set” sit in large empty boxes. | Early turns — the most important for first impressions and learning — are the emptiest-looking screens. |
| 5 | **Faction identity is thin and partly self-defeating.** Faction color appears mainly in a 22 px emblem, name text, card border, and small resource chip. Global amber is close to Industry orange and Commerce gold; teal is both secondary accent and Hand/blocking/initiative color. Dual-faction cards use only the first faction's accent (`card_palette`). | Five factions do not *feel* like five institutions on the table; the coalition layer is nearly invisible. |
| 6 | **Typography is accidental and too small.** Cards use `ThemeDB.fallback_font`; labels/hints are 7–8 px at 1280×720 (`title 8`, `hint 7`, pile `title 8`, `top 7.5`, side role 8, hand tag 10). The site uses Segoe UI/Consolas, a separate system stack. | Hard to read on 1080p/4K TVs and streams; tiny uppercase labels read as debug HUD; brand voice differs between game and site. |
| 7 | **Piles/resources are literal boxes, not physical objects.** Resource chip = text in a 128×24 box; piles = generic tiles; Processed sits *third* in the row, away from the resources it produces. | Missed storytelling opportunity and weaker comprehension of Processing, the core economy mechanic. |
| 8 | **Center bar is overloaded.** 40 px strip carries turn, initiative, five phases, status (truncated at 96 chars), up to two action buttons, and a permanent orange drop zone. Primary buttons appear/disappear in the middle of the screen. | Important prompts get clipped; action location jumps; `DROP TO PLAY` always competes for attention even when not dragging. |
| 9 | **Setup and game-over are admin dialogs.** Setup is dropdowns + text boxes; game over is a dim rectangle + three buttons. | First and last impressions — biggest moments for worldbuilding and payoff — are the least designed. |
| 10 | **Cards are functional but flat.** Procedural gradient art block, flat frame, icon reused as card back at full color. | Cards are the most-touched objects; they should be the brightest, most tactile objects on the table. |
| 11 | **No ambient life, and no motion preference.** Only event feedback animates; no reduced-motion check exists (`UiMotion._can_animate` only checks `is_inside_tree`). | Board feels static between actions; accessibility gap. |
| 12 | **Site doesn't sell the fantasy.** Dark gradient marketing page with a screenshot of empty dark panels; `cards.html` is a text card list; no emblem art or key art. | The first thing a potential player sees doesn't communicate “institutions contesting a capital”. |
| 13 | **Internal labels leak.** Top bar says `ARENA PLAYTEST`; default player names are `You` / `AI` with faction suffix. | Undercuts the setting; minor but easy to fix. |

### 1.4 Layout and readability constraints

Observed constraints from source and tests, plus proposed targets. Any redesign must satisfy all of these.

| Constraint | Observed at baseline | Implication / proposed target |
| --- | --- | --- |
| **Aspect ratio / resolution** | 1280×720 base, fullscreen, `canvas_items` stretch, aspect `expand`; `_ui_scale` clamps 0.85–1.8 | Design at 1280×720; verify 1366×768, 1600×900, 1920×1080, 2560×1440, 3440×1440, 3840×2160. 16:9 gets no extra logical height; 16:10 gets ~11% more; 21:9 gets side width. |
| **Vertical budget** | At 1280×720 content height = 652 px: top bar is outside arena (46 px + 8 px margins); inside arena opponent bar 34 + mats ~210 each + center 40 + player bar 34 + hand 114 + 10 gaps | Do not add chrome. Proposed 1280×720 budget: top rail 40 + opponent mat 245 + Charter Line 46 + player mat 245 + hand 114 + gaps/margins ≈ 30 = 720; mats actually gain ~35 px. |
| **Card sizes / hit targets** | Board 100×116, hand 92×106, command 96×110, mini 34×46, pile preview 40×48, zoom 330×462; drag ghost 92×124 | Keep cards ≥ current board size; never shrink to make room for art. Hover zoom stays ≥330×462 logical and clamped to viewport. |
| **Many Units / tokens** | Units lane is a single horizontal `ScrollContainer`; 24+ Unit decks and Muster/Assemble/Fallback Citizen/Conscript tokens can flood the board; current ~7 cards visible in Units at 1280×720 (≈750 px lane) | Target: 8 cards clearly visible at 1280×720 before scroll; strong overflow affordance (fade edges + chevrons + “+N” count); header shows total count (e.g., `UNITS · 7 (3 tokens)`); optional Phase 3 compact identical-token squads, never while they are legal targets/attackers/blockers. |
| **Hand** | Opening hand 5, no hand limit; flat row in horizontal scroll | Fan/overlap: full gap up to 5–6 cards; gradual overlap 6–10; scroll or capped overlap beyond; hovered card lifts and neighbors spread; hover zoom must clear hand/mats. |
| **Piles** | Five tiles always visible; click to inspect; drag a target effect onto pile; counts + top card for Graveyard/Exile/Processed; backs for Deck/Hand | Keep five always-visible drop targets and exact click/drop/modals. Reorder Processed next to Resources. Titles ≥9–10 px, counts 11–12 px, top card 9 px. |
| **Resources** | Up to six possible chips (5 factions + generic); typical 1–3; labels like `IND  2/2`, `GEN  1/2` are asserted by `arena_helpers_test.gd` | Preserve label strings/tooltips (or update tests deliberately). Gauges must fit primary + secondary + generic at 1280 without wrapping; zero/empty chips dimmed. |
| **Counters** | Reset: Debt (cap 3), Ward, Command (cap 5), Leverage (cap 6); legacy Shield/Debt fallback fields exist; badges 8–9.5 px in side bar | Each counter must have icon + name + value + tooltip; never color-only; reserve space so gains don't shift Life. |
| **Targeting / combat preview** | Hover zoom z=60; FX layer z=50; gameplay layer beneath; `CombatUI.combat_preview`/`combat_status`; confirm buttons in center bar | Overlay arrows/lines/ribbons draw on FX layer from widget centers; previews use existing projected helpers only; no rules math added in UI. |
| **Prompts / decisions** | Decision modal 580 px wide, min body 300 px, minimizable; center bar shows `Open Decision`; status truncated at 96 chars | New prompt/ribbon must not resize mats; allow 12–13 px status and full text in tooltip; keep `Minimize`/`Esc`/reopen and button labels tested (`Confirm Attack (n)`, `Confirm Blocks (n)`, `Clear`, `Open Decision`). |
| **Test contracts** | UI tests instantiate views off-tree; assert sizes (hand 92×106, command 96×110, pile 40×48, zoom 330×462 × scale), `StyleBoxFlat` for PrimaryButton, specific labels/tooltips/pile order helpers, node fields (`_player`, `_opponent`, `_primary_box`, `_hand_box`, `_step_nodes`, `_gameover_layer`) | Preserve public/internal handles and helper behavior where practical; change visual contracts and their assertions only deliberately; all new nodes must be headless-safe (no tree/timing dependence in `_init`). |
| **Accessibility** | Text minimums as low as 7 px; card widgets use `focus_mode = FOCUS_NONE`; no reduced-motion setting; colors carry state (green playable, red invalid, gold selected) | Raise minimum text sizes; texture low-contrast under text; pair color with icon/shape/text; add motion toggle; preserve Esc/Enter on buttons; flag full keyboard card navigation as a follow-up (not solved by art alone). |
| **Streaming / overlays** | Nothing reserves stream-safe space; brand/dev labels in corners | Keep critical info (Life, counters, hand, Confirm/End buttons) inside central ~92% width; keep non-critical chrome (brand, metadata, help) in corners; optional streamer/compact mode can hide seed/build metadata. |
| **Future 2–6 players** | Arena is hard-coded to 2 sides | Do not build multi-seat now; design faction art to degrade to trim-only compact rows for 3+ seats, and avoid center art that assumes exactly two sides. |

---

## 2. Visual concept and art direction

### 2.1 Design goals and guardrails

**Five adjectives for the target feel:** *lamplit, weighty, institutional, contested, legible.* Not neon cyberpunk, not high-fantasy tavern parchment, not cartoon steampunk.

Non-negotiables derived from the setting and existing guardrails:

- **Institutions, not creatures.** The board should feel like a place where charters, ledgers, production, command, and leverage are contested — offices, seals, gauges, dossiers, records.
- **Magic is pervasive but not the whole shell.** Arcane machinery can appear as teal glass filaments, glowing ink, etched sigils in brass/glass; magic's spectacle belongs primarily in card art.
- **No canonical owner of the capital.** Center art must never crown one faction or imply a score/ownership track. Five equal empty sockets, no flags on the skyline, neutral “match record” victory stamp — never a faction owning the city.
- **Dark industrial, not grimdark sludge.** Rich material contrast (brass/ivory/parchment/glass against blackened steel/charcoal) keeps it readable and inviting; darkness is the frame, not every pixel.
- **Cards are the stars.** The environment stays lower-contrast at the playable surface; cards, prompts, and targets are the brightest, sharpest elements.

### 2.2 Three concept directions

#### Direction A — **The Charter Table** *(recommended)*

A massive shared table in a gaslit war room inside a converted exchange or ministry hall. Two rival organizations sit across the table; the capital's unclaimed charter lies between them under a brass compass-gear seal with five equal sockets. Around the table, through tall arched windows and in the failing light: soot-stained rooftops, chimneys, a distant dome, gas lamps in fog, maybe a faint arcane-teal glow in the glass or a tram cable. On the table: charcoal-blue slate/leather mats with faint city-plan contours, brass rails and corner brackets, a parchment charter strip, wax-sealed folios, stamped gauges, ink trays, a ledger edge for the hand. Each faction's half of the table is dressed by its own material kit; the center line and city remain neutral.

- **Metaphors:** board mat = the organization's side of the table; resources = stamped brass gauges/ledgers fed by a Processed spindle; Life = the organization's wax-sealed charter medallion; Operations = sealed folios; hand = cards held at the desk edge; center = the Charter Line where the contest is argued.
- **Lighting:** warm gaslight pool from the table center/top, cool teal arcane fill from window/glass, deep vignette. The active side's lamp glows; the center seal stays five-neutral.
- **Why it works:** it fits *all five* institutional factions, naturally motivates every current UI object, extends to setup (“two dossiers”), deckbuilder (“the archive”), and results (“the match record”), and supports a flat readable playfield with atmosphere at the edges.
- **Risks to avoid:** generic WWII war-room map table; real-world flags/maps/insignia; excessive parchment everywhere. Differentiators: the ratchet-gear **Charter Seal** (derived from `assets/icon.svg`), **five faction desk kits**, **arcane gaslight** palette, and the **Charter Line** interaction spine.

#### Direction B — **The Foundry Floor**

The board is a cutaway of an arcane industrial hall: riveted iron floor plates, grates, steam pipes, overhead gantry shadows, belts, flywheels and furnaces. Each player commands a production bay; the center is a shared drive shaft/flywheel that drives both sides' machinery; resources are pressure dials and feed lines; cards are stamped work plates; furnaces throw orange light, steam drifts across catwalks.

- **Strengths:** maximum industrial spectacle, strong light/shadow drama, obvious resource/pile metaphors, superb showcase for Industry.
- **Weaknesses:** over-indexes Industry and makes Government, Commerce, and Underworld feel like guests; steampunk cliché risk; nearest competitor to “generic factory board”; metallic texture/ember noise behind cards hurts readability; more expensive lighting/asset work; weak natural fit for deckbuilder/setup documents.
- **Best use:** keep as the **Industry faction kit** and an optional future campaign backdrop; do not make it the universal shell.

#### Direction C — **The Gaslit Chancery**

A dark Victorian-occult ministry archive at night: an enormous open charter ledger/folio across a desk, dark wood and ink, wax seals, brass lamps, smoked glass, rain-streaked arched windows and violet-teal skyline; faint glyphs in ink and reflections. Each player owns one page; the center spine is the binding crease and a silk ribbon; piles are card-catalog drawers and bookmarks; resources are inked ledger tallies.

- **Strengths:** strong institutional/arcane identity; natural for paper, seals, dossiers and typography; cheaper 2D asset production; very distinctive versus sci-fi war rooms; fits Government/Commerce/Underworld especially well.
- **Weaknesses:** quieter and less visceral; risks reading as “library desk” rather than a contest for a capital; less industrial heft for Industry/Military; paper/wood textures can fight dark UI contrast if overdone.
- **Best use:** borrow its **paper, ink, wax-seal, folio and smoked-glass materials** for UI chrome and the setup/result screens.

### 2.3 Comparison and recommendation

| Criterion (1–5) | A. The Charter Table | B. The Foundry Floor | C. The Gaslit Chancery |
| --- | :---: | :---: | :---: |
| Fit with “institutions contesting a capital” | **5** | 3 | 4 |
| Neutrality across all five factions | **5** | 2 | 4 |
| Readability as a card playfield | **4** (with calm-zone rules) | 2 | 3 |
| Distinctiveness vs genre defaults | **4** | 3 | 4 |
| Extends to setup / deckbuilder / results / site | **5** | 2 | 4 |
| Asset cost / production risk | **3** (moderate; reusable kits) | 2 (high) | 4 (lower) |
| “Dark industrial” spectacle | **4** | 5 | 3 |
| **Overall** | **Recommended** | Industry kit / future campaign | Material library + UI language |

**Recommendation:** **Direction A — The Charter Table**, with Direction C's material vocabulary (parchment charter, wax seals, ink, smoked glass, dossiers) and Direction B's hardware vocabulary (riveted brackets, pressure gauges, foundry heat for the Industry kit). Working title for the art direction: **“The Charter Table — a gaslit war room over an industrial capital.”**

### 2.4 Art direction bible (Proposed)

#### 2.4.1 Viewpoint, composition, and camera

- **Playfield is orthographic 2D.** Cards, text, and drop zones stay axis-aligned in the screen plane; no tilted/perspective cards, no 3D rotation, no camera zoom during play.
- **Shallow depth lives outside the playfield.** The room/skyline is a framed backdrop with a slight perspective (one-point-ish, low horizon, architectural framing); the tabletop mats and objects are drawn in clean orthographic top-down with soft top-left key light and contact shadows. Optional parallax moves only the room layers by ±4–8 px.
- **Three nested rings of attention:**
  1. **Outer room** — skyline, windows, fog, lamp glow, soot, distant furnaces/tram; visible above the top rail and peeking around table edges/ultrawide margins.
  2. **Table frame** — brass rail, rivets, corner brackets, wood/leather edge, the Charter Line and its medallion.
  3. **Playfield** — calm, low-contrast mats; faction kit on the edges; cards and interactive states are the brightest/most saturated elements.
- **Calm-zone rule:** under cards, text, piles, and gauges, background luminance variation ≤ ~8%; no high-frequency detail; texture is felt more than seen. Character lives at edges, corners, headers, and behind empty states.

#### 2.4.2 Light and color

- **Key light:** warm gaslight, slightly above/center (≈3000–3500 K feel), falling off smoothly toward corners. Paper/brass catch warm highlights; blackened steel stays cool-dark.
- **Fill/rim:** cold teal “arcanum” from upper-left windows/glass filaments, low saturation; also used for active/ready/arcane cues.
- **Faction light:** only in faction-owned chrome (emblem, gauge rim, mat corner inlay, Life seal rim, active lamp at the Charter Line edge). Never flood a whole mat or the center.
- **Palette tokens (unify game + site; keep existing site hexes as the base):**

| Token | Hex | Use |
| --- | --- | --- |
| `bg.deep` | `#0b0e13` | Outer room shadows, deepest background |
| `bg.panel` | `#141a22` | Modal/panel fallback, dark metal |
| `bg.panel2` | `#1a222c` | Raised panel, chrome |
| `line` | `#2b3643` | Hairlines, inert borders |
| `text` | `#e6ebf2` | Primary text |
| `text.muted` | `#94a1b2` | Secondary text |
| `brass` / `gold` | `#edc46d` | Neutral chrome accent, etched labels, focus, **not** faction-owned |
| `ember` | `#ff9a3c` | Primary CTA heat, gaslight core, Industry-owned accents (only when faction) |
| `teal` | `#5fd6d0` | Arcane/active/ready/blocking cue (with icon/label) |
| `danger` | `#f0726b` | Invalid, damage, defeat |
| `paper` | `#e8dcc3` | Charter/parchment surfaces, dark ink text `#1b1611` on paper only |
| `industry` | `#f59e5b` | Industry faction |
| `military` | `#e07070` | Military faction |
| `commerce` | `#f2d975` | Commerce faction |
| `government` | `#8cc7ef` | Government faction |
| `underworld` | `#b49bf2` | Underworld faction |

- **Decouple amber from “generic accent”.** Neutral chrome uses desaturated **brass/gaslight** for hairlines, labels, and focus; saturated **ember** is reserved for the primary CTA and Industry; **Commerce gold** is cleaner/brighter and always paired with diamond/ledger geometry. Faction color is never the only channel — names and emblem shapes do the identifying.

#### 2.4.3 Materials

| Surface | Material description | Where |
| --- | --- | --- |
| Table frame | Blackened steel + tarnished brass rail, fine edge wear, rivets, corner brackets | Top rail, Charter Line, mat corners |
| Neutral mat | Charcoal-blue slate/leather micrograin with faint engraved city-plan contours (very low contrast) | Shared base under both sides |
| Charter folio | Warm off-white parchment/cotton paper with deckled or bound edge, ink lines, wax seals | Center charter pastiche, setup dossiers, result record, tooltips? (not on small text panels) |
| Smoked glass | Dark teal-tinted glass, thin brass mullions, faint inner glow | Charter Seal lens, dividers, Exile case, screen accents |
| Faction materials | See §3.2 (ivory/blueprint, gunmetal/oxblood, cast iron/soot/copper, leather/gilt, lacquer/violet glass) | Each side's mat/frame/gauges |
| Paper/card stock | Slightly fibrous matte card frame with beveled/weighted edge, subtle sheen on hover only | Card faces/backs (Phase 2 polish) |

#### 2.4.4 Motif system (from `assets/icon.svg`)

- **Ratchet gear ring** — outer table border corners, Charter Seal bezel, loading/phase transitions, site dividers.
- **Three towers / central spire** — etched into the neutral Charter Seal and used as a skyline silhouette; never color-coded to a faction.
- **Ember diamond** — interactive/focus marker, Life-drop target marker, primary CTA highlight; amber.
- **Teal arc** — arcane/active indicator; pairs with lamp glow and ready/active states.
- **Faction emblems** — keep the existing silhouettes from `UiEmblem` (gear, shield, diamond, temple, eye) but redraw as a coherent family: shared circle/ring construction, 24/32/48 px optical sizes, one-color and seal variants, SVG exports shared by game and site. Original work; no external heraldry pack needed.

#### 2.4.5 Typography (Proposed; all free OFL fonts)

| Role | Family (OFL 1.1) | Weights / usage |
| --- | --- | --- |
| Display / titles / Leader names / result | **Source Serif 4** (`adobe-fonts/source-serif`) | SemiBold/Bold; screen titles, `VICTORY`, Charter Line medallion captions, dossier headers; not for rules text at small sizes |
| UI body | **Barlow** (`jpt/barlow`) | Regular/Medium 13–15 px; body, buttons, prompts, modal copy |
| Zone labels, HUD, buttons (caps) | **Barlow Semi Condensed** | SemiBold uppercase with 4–8% tracking; zone headers, phase rail, small labels (≥10 px) |
| Counts / data / seed / stats | **IBM Plex Mono** (`IBM/plex`) | Life numbers, resource `2/2`, counters, turn, seed, deck counts; tabular numerals |

- Bundle only the weights used (static TTF/WOFF2) or a single variable font per family; keep `OFL.txt` and author notices in `assets/fonts/licenses/`; add a short font credit in the in-game Credits modal and `THIRD_PARTY_NOTICES.md`.
- Do not use system Segoe UI/Consolas or Adobe-font subscriptions in shipped files (not redistributable); do not fetch Google Fonts at runtime (offline + privacy).

#### 2.4.6 Atmosphere and motion

- **Ambient layer:** slow fog band drift (20–30 s loop), lamp glow breathing ±3–5% at <0.5 Hz, 12–24 drifting embers/dust motes confined to the outer room/table edges, optional faint steam near Industry/foundry cues. Nothing moves behind card rules text.
- **Interaction layer:** keep the existing event-driven `UiMotion`/`UiArenaFeedback` plan; reskin beams as brass/ink tracers, damage as stamped impacts, processing as a card snapping onto the spindle with gauge needle pulse; typical feedback 180–420 ms, non-blocking. No long turn delays.
- **Reduced motion:** stops all ambient loops/parallax/particles/shake; keeps ≤120 ms opacity/position fades for state changes. Exposed in Settings and auto-respected if OS setting is detectable.

#### 2.4.7 The “no canonical owner” art rules

1. Center seal has **five identical unlit sockets**; no faction emblem is larger or centered; no faction color fills the seal.
2. The only faction color near center is a small **active-player lamp/underline** at the top or bottom edge of the Charter Line, which moves each turn.
3. Skyline/backdrop contains no faction flags or emblems; no real-world city landmarks or maps.
4. Victory presses the winner's seal onto the **match record folio**, with the line “The charter remains contested”; never onto the capital or center seal.
5. Draws show a neutral split/unpressed seal; no faction gains a permanent center position.

---

## 3. Faction board theming

### 3.1 How much of the table belongs to a faction

The table is a **shared neutral object** with **faction desk kits** applied to each player's half. This keeps all five factions in the same game and avoids turning the board into five unrelated skins.

| Layer | Ownership | Visible elements | Share of surface |
| --- | --- | --- | --- |
| Universal table | Neutral | Room backdrop, table frame, mat base texture, Charter Line, Charter Seal, phase track, pile object shapes, card geometry | 100% base |
| Primary faction kit | Player's primary faction | Mat border/inlay and corner hardware, nameplate/emblem seal, resource gauge skin, Life Seal material/enamel, faint watermark, active lamp hue, gauge accent | ~70% of faction expression |
| Secondary coalition accent | Player's secondary faction | Thin inner inlay stripe/half-pin on the nameplate, small secondary emblem pin, second faction's gauge color naturally, card rim secondary tone | ~30%; never a half-and-half mat |
| Semantic states | Universal | Playable glow (green), selected (gold), valid drop (green + check/outline), invalid (red + cross/outline), attack/block lines (amber/teal), target reticle | Overrides faction chrome; consistent across all five |

### 3.2 Five faction kits (Proposed)

All hues use the site/UI faction tokens above. Each kit should be recognizable at a glance from the mat edge/large seal, without reading text.

| Faction | Kit name | Mat / material | Inlay & motifs | Life / Charter Seal | Resource gauge | Avoid |
| --- | --- | --- | --- | --- | --- | --- |
| **Government** | *The Chancery* | Pale grey-blue registry stone / blueprint under smoked glass; thin verdigris-brass border | Fluted-column pinstripes, measured registry grid, concentric seal rings, wax-stamped notices; symmetric geometry | Engraved pale-blue enamel seal with column/temple mark | Stamped brass registrar counter with square/column tick and cool blue index | Marble-white glare behind text; heavy gold (that's Commerce) |
| **Military** | *The Garrison* | Gunmetal deck plate over oxblood-red enamel; riveted corner brackets | Chevron rank stripes, fictional shield/laurel-less crest, stencilled numerals, canvas strap accents | Brass-rimmed steel medallion with red index enamel | Knurled shell-casing/steel dial gauge, red marker | Real-world flags/insignia; skulls; all-red flood |
| **Industry** | *The Foundry* | Blackened cast-iron floor plate, soot haze, copper rivets, grate cut-outs | Gear teeth, serial-number plates, hazard-stripe corner inlay (muted brass/copper), steam-worn edges; ember glow only at edges | Riveted boiler-plate medallion with glowing ember glass | Pressure dial with copper coil/needle; gauge pulses on processing | Full steampunk gears everywhere; orange flood behind cards |
| **Commerce** | *The Exchange* | Deep bottle-green/black leather with gold tooling; crisp ledger ruling; brass corner protectors | Diamond maker's mark, coin-edge borders, ledger columns, ticker-tape strip | Embossed stock-certificate medallion with gilt diamond | Balance/coin-slot gauge with bright gilt inlay and ledger ticks | Sharing amber with neutral chrome; monopoly money/kitsch |
| **Underworld** | *The Syndicate* | Black lacquered wood / obsidian glass; subtle violet underlight at edges; hand-worn scratches | Keyhole-eye filigree, cipher marks, cut-out corners, mismatched stamp marks, a hidden second seam | Violet smoked-glass eye seal in blackened brass | Unmarked glass vial / tally gauge with violet liquid glow | Cartoon knives/skulls; too dark/low contrast; neon cyberpunk |

**Kit reuse:** one 9-slice border/inlay kit + one emblem seal + one gauge skin + one medallion/life-seal material per faction; combine with the universal mat/table. This keeps art production bounded (see §5.5) and makes a sixth future faction a data/asset addition rather than a layout change.

### 3.3 Neutral vs faction-skinned table

| Mode | When used | What is shown |
| --- | --- | --- |
| **Full faction kits** (default for 1 v 1) | Standard desktop match, Medium/High art quality | Both 1 v 1 sides get their primary faction's full mat kit + coalition accent. Best first impression and faction feel. |
| **Trim-only neutral table** | `Art detail: Simplified/Low`, user toggle “Faction mat art: Off”, accessibility/streaming preference, and any future 3+ player match | Neutral slate/leather mat; faction shown by seal/emblem, nameplate, gauge accents, and a thin faction-colored edge stripe. Same layout and hitboxes, fewer textures. |
| **Coalition strip** | Any coalition deck | Primary kit dominates; secondary gets a 6–8 px inner inlay stripe, a small secondary seal pin beside the name, and its own gauge. Dual-faction card frames can split the rim: primary accent outer/hot side, secondary thin inner line. |

- Faction colors on cards: keep primary-faction accent dominance. For dual-faction cards, `card_presentation.card_palette` currently ignores the second faction; a split-rim variant (primary 2/3, secondary 1/3) is a Phase 2 card-frame polish item, coordinated with tests that read the palette.
- Five-player FFA/team (future M6): do **not** stack five full mat kits. Use compact neutral rows with faction rails/seals; team identity uses neutral seat shapes/patterns (solid/dashed brass ring), never faction colors.
- Setup and result screens should preview the selected faction kit accent immediately (dossier edge, seal, lamp), so choosing a faction feels like choosing a side of the table.

---

## 4. Information architecture and layout redesign

### 4.1 Principles

1. **One table, two desks, one contested center.** The screen should read bottom-to-top as *your desk → the Charter Line → their desk → the room beyond*.
2. **Focus in the middle, character at the edges.** Highest contrast/whiteness: cards, active prompt, primary CTA. Textures and atmosphere recede toward the room and under content.
3. **Every zone has a stable place and a visible count.** No layout jumps when buttons appear, counters are gained, or a card is processed. Counts live in headers; hints move to tooltips/help.
4. **Functional art only.** Every ornament answers a question: where am I (table/room), who am I (faction kit/seal), what is this object (pile/resource/card type), what can I do now (lamp/glow/CTA/prompt).
5. **Rules-free presentation.** All previews, legality, badges remain computed by existing core projection/legal-action helpers; visual layers only display them.

### 4.2 Proposed match-screen wireframe (1280×720, 16:9)

```text
┌─ 8–10 px room/frame reveal: gaslit skyline + fog + table edge, brass hairline ─────────────┐
│ TOP RAIL 40px  [seal] IRON CHARTER · GEN 1 DUEL · SEED 1A2B       [Log] [Actions] [Help] [☰] │
├────────────────────────────────────────────────────────────────────────────────────────────┤
│ OPPONENT MAT (expand ≈245px)  ── primary faction kit border / corner brackets / watermark ── │
│  [emblem] AI · MILITARY  [secondary pin]      LIFE ◉24   (Debt)(Ward)(Cmd)(Lev)   WAITING      │
│  ┌ LEADER dock ┐┌ DOCTRINE plaque ┐│ UNITS · 5            │ INFRASTRUCTURE · 2 │ OPERATIONS · 1│
│  │              ││                  ││ [card][card][card]…  │ [card][card]       │ [◫ folio]     │
│  └──────────────┘└──────────────────┘│                      │                    │               │
│  ── SUPPORT RAIL 48–52px: [MIL gauge 2/2][GEN gauge 1/1]═══(Processed)(Grave)(Exile)(Deck)(Hand) │
├────────────────════════════ THE CHARTER LINE 46px ════════════════════════════════════════┤
│  TURN 05      ◉START─◉DRAW─◉DEVELOPMENT─○COMBAT─○END     status / combat ribbon     [End Development ▸] [Drop to play] │
│               [five-socket neutral Charter Seal medallion]          (active-side lamp under/above line) │
├────────────────────────────────────────────────────────────────────────────────────────────┤
│ YOUR MAT (expand ≈245px)   ── Industry primary kit + Commerce secondary stripe ──            │
│  ┌ LEADER dock ┐┌ DOCTRINE plaque ┐│ UNITS · 7            │ INFRASTRUCTURE · 1 │ OPERATIONS · 0│
│  │              ││                  ││ [card][card][card]…  │ [card]             │ (empty ghost) │
│  └──────────────┘└──────────────────┘│                      │                    │               │
│  ── SUPPORT RAIL: [IND gauge 3/3][COM gauge 1/1][GEN 1/2]═══(Processed 2)(Grave 1)(Exile 0)(Deck 33)(Hand 5) │
│  [emblem] YOU · INDUSTRY · +Commerce     LIFE ◉27  (Debt 1)(Ward 2)             YOUR TURN      │
├──────────────────────────── HAND / DESK EDGE 114px ───────────────────────────────────────┤
│  HAND · 5         [fanned overlapping cards, hover lifts + opens 330×462 zoom]               │
└────────────────────────────────────────────────────────────────────────────────────────────┘
```

Notes on the wireframe:

- The **Life Seal and counters** belong to each side's outer edge (opponent top, player bottom near hand), so the contested center stays clean and attacks naturally travel inward toward the Charter Line (or onto the opponent's Life Seal plate).
- The **Charter Line** is the visual spine; the **Charter Seal medallion** sits on it as a neutral object and carries the turn number; phase nodes run outward from it. The action pod docks at the right end.
- Hand panel has no boxed tag column; it is a desk-edge band with an etched `HAND · n` label and centered fan.

### 4.3 Vertical budget and responsive behavior

**Proposed 1280×720 logical budget** (≈ values; validate in prototype):

| Band | Height | Notes |
| --- | ---: | --- |
| Outer frame top/bottom | 20 | 10 px each; parallax/room visible, table edge |
| Top Rail | 40 | Replaces 46 px `TopBar`; sits on table frame, not a separate rounded panel |
| Opponent mat | 245 (expand) | Tier 1 ≈171 + support rail 52 + padding/headers ≈22 |
| Charter Line | 46 | Plus optional floating combat/prompt ribbon overlay on FX layer when needed |
| Player mat | 245 (expand) | Same structure |
| Hand / desk edge | 114 | Fan cards; can grow slightly at taller aspect ratios |
| Gaps | 10 | ~2 px interior seams (not visible gutters) |
| **Total** | **720** | Mats gain ~35 px each versus baseline |

- **16:10 / 16:9 with larger windows:** `_ui_scale` grows up to 1.8 as today; mats absorb extra height; fonts/controls scale; cards stay ≥ current logical size.
- **21:9 ultrawide:** cap playfield content width (~1920 logical px) centered; room, table ends, and skyline fill side margins; top rail spans full width with metadata toward center.
- **4:3 / below 1280×720:** not a launch target; drop room margins, compact top rail labels, keep horizontal scroll on lanes; test 1024×768 as degraded only.
- **DPI / 4K:** keep `canvas_items` + `expand`; prefer 9-slice/vector for chrome; raster plates at 2560×1440 are upscaled for 4K (acceptable for soft atmosphere), while emblems/icons/9-slice corners are authoring at 2× logical resolution. Expose a **UI Scale** setting (90 / 100 / 115 / 130%) applied through theme font sizes + layout metrics, not a blurry canvas zoom.
- **Text scaling:** all layout constants that affect text height derive from `ui_scale` × user UI scale; mats and hand check minimum heights so larger text doesn't clip. Do not let art budget force labels below 10 px.

### 4.4 Zone-by-zone redesign specifications

#### 4.4.1 Outer room & top rail

- **Baseline:** flat near-black backdrop; 46 px opaque `TopBar` with logo, `ARENA PLAYTEST`, six text buttons/Update, consumes vertical space and reads like a dev console.
- **Proposed:** 8–12 px room/frame reveal around the table; top rail is a 40 px dark steel/brass strip over the upper room (semi-opaque gradient, not a floating rounded card). Left: 24 px seal/app icon + `IRON CHARTER` in Barlow Semi Condensed caps + small match metadata `GEN 1 · DUEL · SEED 1A2B` (IBM Plex Mono for seed; hide seed in streamer mode). Right: icon + text buttons or Lucide icons with tooltips: `Log`, `Actions`, `Help`, `Settings` (contains Update check, Motion, Art detail, UI scale, Credits) and `Quit`. Remove `ARENA PLAYTEST`; optionally show a small `ALPHA` chip only in dev builds. Keep help/log/action modal functions and confirmation behavior unchanged.

#### 4.4.2 Organization plate & Life Seal

- **Baseline:** 34 px player bar with 22 px emblem, role/name, `LIFE` 20 px number, tiny counter labels, drop hint, status; Life area acts as attack drop target.
- **Proposed:** 34–38 px **Organization Plate** embedded into the mat's outer frame:
  - 28 px faction seal (SVG/emblem) + name `YOU · INDUSTRY` / `AI · MILITARY`; primary faction name in faction color; secondary as `+ COMMERCE` in a small pin with secondary emblem.
  - **Life Seal:** 44–48 px circular/hex brass medallion at the outer corner with a 22–24 px tabular number (IBM Plex Mono) and small `LIFE` caption. Plate is a drop zone for attacks/self-target cards; on valid drag-over it grows a gold/teal reticle ring + `TARGET` microcopy (shape + text, not color alone). Low life ≤5 uses danger ring + icon/pulse, not color alone. Eliminated: seal stamped `ELIMINATED`, desaturated.
  - **Active/status lamp:** small brass lamp beside name glows teal/gold for `YOUR TURN` / `ACTIVE TURN`, amber for `DECIDING`, dim for `WAITING`, red icon+label `ELIMINATED`. Keep exact status words.
  - **Counter strip:** stamped ledger chips for `Debt`, `Ward`, `Command`, `Leverage` with icon + label + value, each with existing tooltip text; nonzero chips animate pop/pulse on change; zero chips ghosted or hidden without shifting Life. Icons are distinct: Debt = chained coin/ledger notch, Ward = glass shield, Command = chevron/command baton, Leverage = eye/key. Colors pair with text; never color-only. Legacy view keeps Shield/Debt path working.
  - **Initiative** (“2nd player +1 primary, N turns”) appears as a small brass pin/lamp on the Charter Line near the turn number with the existing tooltip/copy; no large text.

#### 4.4.3 Leader and Doctrine docks

- **Baseline:** two 96×110 card-like `COMMAND` widgets in 96 px sections labeled `LEADER` and `DOCTRINE`, with 7 px drag hints.
- **Proposed:** one **Command Dock** (~184–198 px wide, same as today) with two distinct slots inside the mat:
  - **Leader slot:** a clipped dossier/ID card (keep ~96×110 or 92×106) with a brass clip visual, portrait/art area, name strip, and subtle faction tab. Empty: etched ghost portrait silhouette + `LEADER` + short “Deploy Leader” only when playable/dragging. Deployed: empty slot shows a small arrow and `Deployed in Units →` etched label; clicking still selects/inspects as today.
  - **Doctrine slot:** a **charter plaque / bound folio** rather than a second card box: slightly taller/wider visual (keep the same hit area and drag/click payload), ribbon bookmark in primary color, wax-seal readiness lamp (lit = available; stamped/dim `USED` = spent), name + 2-line summary hint at 10–11 px. Hover zoom still opens the full Doctrine card.
  - Keep `Mode.COMMAND` widget contract and `committed`/`used`/`playable` states; visual frame changes can be phased.

#### 4.4.4 Battlefield lanes: Units, Infrastructure, Operations

- **Baseline:** three boxless sections with 8 px amber titles, 7 px hints, 1 px dividers, horizontal scrolling; empty states are plain text.
- **Proposed:**
  - **Header:** 10–11 px Barlow Semi Condensed uppercase cap label with count (`UNITS · 7`, `INFRASTRUCTURE · 2`, `OPERATIONS · 1`; optionally `· 3 tokens`). Drop instructions/hints go to tooltips; when hovering/dragging a valid card, header or ghost slot may glow and show a short 10 px hint (e.g., `Deploy`).
  - **Ghost slots:** low-opacity (≤12%) blueprint line art unique to each lane — leader pennant, wax-sealed scroll, three unit chevrons/figures, factory/arch for Infrastructure, sealed envelope for Operations; centered in the empty lane with a short empty label. Disappears as soon as content exists. Makes early-game boards composed rather than vacant.
  - **Units lane:** width priority (ratio ≥1.45; take width from support/ops if needed). Card size stays ≥100×116 logical, optionally 104×120 if prototype confirms fit at 720p. Horizontal scroll with edge fade masks + left/right chevron or `+N more` indicator; mouse-wheel horizontal scroll. Header count includes tokens. (Optional Phase 3: when 3+ identical Citizen/Conscript tokens exist and none is a legal target/attacker/blocker, collapse to a stacked squad chip `Citizen ×3`; click expands; never collapse during targeting/combat previews.)
  - **Infrastructure lane:** keep min ~140 px expanding; cards 100×116; ghost blueprint of an arched machine hall; horizontal scroll when >1–2.
  - **Operations lane:** ~150–154 px; face-down folios instead of generic card minis: leather/cloth folio 36–40×48 with wax seal; own known Operations show faction-colored seal + name on hover; opponent Operations show neutral black seal with `SET OPERATION`; max 8 shown then `+N` as today. Click/hover behavior unchanged (no peeking).
  - **Separators:** replace plain 1 px lines with engraved brass seams/hairlines within the mat texture; visually quieter than headers but still structural.

#### 4.4.5 Support rail: resource gauges and pile objects

- **Baseline:** 56 px strip; Resources at left (text chips) and five generic tiles (Graveyard, Exile, Processed, Deck, Hand).
- **Proposed order:** `[Resource gauges] — conduit — [Processed] [Graveyard] [Exile] [Deck] [Hand]`. Processed moves next to resources so the processing economy reads left-to-right: *processed Unit → capacity gauge*.
  - **Resource gauges:** 118–132 × 34–40 px logical (fits 3 across; 4+ compress by dropping caption text, never the `avail/cap` numbers). Faction glyph at left, label `IND 2/2` in IBM Plex Mono (preserve `IND  2/2` / `GEN  1/2` strings for existing tests unless deliberately updated), available value emphasized; full = warm/active brass rim; zero available = dim + slash/empty notch icon; zero capacity = hidden as today. Generic gauge uses brushed neutral steel, never a faction hue; tooltip unchanged (`Pays generic costs only`, no process claim). Processing drag-over gives gauge a needle-kick highlight.
  - **Conduit:** static etched brass line from Processed tile to gauges; pulses warm when a `unit_processed` event plays (visual feedback only; it must not imply capacity *only* comes from Processing at all times — it is an ornament).
  - **Pile objects (48–56 px tall):**
    - **Processed:** vertical brass spindle/rack with 1–2 peeking card faces, count, title `PROCESSED`; top card 9 px; empty shows bare spindle.
    - **Graveyard:** shallow iron/ash tray with top card face peeking + count, title `GRAVE`.
    - **Exile:** lead-edged smoked-glass case with pale violet seal/rim + top card face + count, title `EXILE`.
    - **Deck:** archive card stack/box with a simplified card-back motif (not the full app icon), count + `HIDDEN` (no top name).
    - **Hand:** card-count plate (`HAND 5`, `SHOWN` for self / `HIDDEN` for opponent) not a pile preview; title 9–10 px.
  - All five remain clickable inspect + drop targets; tooltips keep exact pile descriptions; title/count/top-card sizes increase to 9–12 px. `ui_scale` still applies.

#### 4.4.6 The Charter Line (center bar replacement)

- **Baseline:** 40 px `BarPanel` with turn, initiative, five phase pills, status clipped to 96 chars, up to two action buttons, `DROP TO PLAY`.
- **Proposed:** 46 px neutral brass/parchment rail across the mat seam:
  - **Left:** `TURN 05` in IBM Plex Mono 16–18 px + small active-side lamp/arrow (top/bottom edge underline toward active player).
  - **Center-left:** five phase nodes on an engraved rail: `START · DRAW · DEVELOPMENT · COMBAT · END`; active node lit warm/raised with label 11 px ink-on-brass or bright; done nodes muted teal with check; upcoming dim brass. Keep `UiPresenter.PHASE_STEPS` names and phase state helper.
  - **Center:** the **Charter Seal medallion** (40–44 px, ratchet gear ring, three towers etched, five equal unlit sockets, turn number in center). Optional decorative only; never has a faction fill.
  - **Center-right:** status/prompt text 12–13 px (wrap to 2 lines if needed over a floating prompt pod; not clipped at 96 chars visually; keep full tooltip). On combat staging, this area can expand into a **combat preview ribbon** on the FX layer showing the existing `CombatUI.combat_preview` lines (effective power, Vigil/Breakthrough, damage/ward/life outcome) without changing mat heights.
  - **Right action pod:** primary buttons (up to 2) + `Clear`/`Open Decision` as today; primary = brass/ivory plate with dark ink, secondary = dark steel with brass rim, ghost = text. `DROP TO PLAY` becomes a drop plate that is low-contrast etched when idle and illuminates with amber rim + `Release to play` when a card is dragged; stays a 138×28+ drop target when active. Button labels (`End Development`, `Confirm Attack (n)`, `Confirm Blocks (n)`, `Clear`, `Skip Blocks`, `Resolve Combat`, `Open Decision`) remain unchanged so tests/help copy stay valid.
  - **Decision minimized:** `Open Decision` + `Decision pending` remain visible as today.
  - **Stable geometry:** action pod has fixed min-width budget; button appearance never resizes the line or mats. Long phase names fit in 11 px caps at 1280; abbreviate metadata before critical text if needed.

#### 4.4.7 Hand / desk edge

- **Baseline:** 114 px `FieldPanel` with 64 px `HAND` tag + horizontal scroll row of 92×106 cards.
- **Proposed:** 114 px dark leather/steel desk-edge band with top shadow; left etched `HAND · 5` (14 px count, 10 px label); centered fan:
  - Up to 5–6 cards: full width with 6–8 px gaps (opening hand looks generous).
  - 7–10 cards: overlap progressively (each card keeps at least 48–56 px exposed clickable strip); hovered card lifts 10–14 px, rotates to upright (if slight fan angle used, ≤4°), and neighbors spread slightly so its name/frame is readable; no hover tilt distorting text.
  - >10–12 cards: capped overlap + horizontal scroll (`HAND · n` remains visible) or two-line peek in Phase 3; never hide card count.
  - Playable hand cards get a 3–4 px lift + green edge/glow (not only color: small playable diamond marker), selected gold edge. Drag ghost unchanged size/offset.
  - Hover zoom (330×462 logical) still positions near cursor, clamped to viewport, z=60 above FX layer and below modals.

#### 4.4.8 Modals, decisions, and inspect

- **Decision / choice modal:** keep 580 px width, scroll body min 300 px, minimize/Esc, button logic. Reskin as a **Decision Docket**: parchment/ivory sheet on dark steel backing with brass clip, serif title (`DECISION REQUIRED`), Barlow 15 px prompt, option rows with brass hover rail and clear radio/check/order numbers; validation/disabled states icon + text. Scrim `rgba(6,8,12,0.6)`; no blur needed in Phase 1.
- **Pile / card info / help / log modals:** dark ledger pages with brass header, Source Serif 4 titles, 13 px body, Lucide close icon + text; preserve scrolling and searchable Credits section.
- **Hover zoom:** 330×462 with card frame polish; keep fitted rules text behavior (`UiCardWidget.fit_rules_font_size`), but raise readable floor from 8 px to 9 px only if fit tests confirm; keep test assertions updated deliberately. Hover zoom should have slightly stronger shadow/edge so it floats above busy art.
- **Z-order unchanged:** FX z=50, zoom z=60, game-over z=70, modal z=80. New decorative environment sits behind all gameplay controls and never intercepts mouse input.

#### 4.4.9 Combat, targeting, and preview

- **Targeting mode:** when a card is selected/dragged with legal targets, dim non-targets slightly (≤20%) and mark valid targets with a **brass/teal reticle + icon/label** (not color alone); invalid targets get a small cross/deny outline on hover. Target lines originate from source card center and end at target Life Seal/card center, drawn on FX layer using existing projected widget centers.
- **Attack staging:** staged attackers connect to opponent's Life Seal or target seat via amber brass-tinted lines with arrowheads; staged blockers connect blocker→attacker in teal/steel with a shield glyph. Lines have distinct dash/arrow patterns so colorblind users can distinguish attack vs block. Each staged card keeps `ATTACKING Pn` / `BLOCKING` badges, enlarged for legibility.
- **Preview ribbon:** when combat staging is active, the Charter Line's status area shows `CombatUI.combat_preview` / `combat_status` output (existing rules-free projected numbers): effective power after Vigil, Breakthrough excess to player, lethal on blockers, Ward absorption, projected life totals. Layout: up to 2–3 short lines in a floating docket above the line; never pushes mats. Confirm/Clear buttons remain in the action pod; staging never submits on click/drag.
- **Event feedback:** keep the existing deterministic plan in `UiMotion.plan_feedback`; reskin beams/floats with palette/shadows. `UiArenaFeedback.capture_previous` relies on widget centers; keep widget handles/keys stable for tests.

### 4.5 Setup, lobby, deckbuilder, results, and site treatments

#### 4.5.1 Match Setup — “Two Dossiers” (Phase 1 concept can be built without external art)

```text
                    MATCH SETUP · GENERATION 1
        "Choose the institutions that will contest the charter."
┌─ YOUR DOSSIER ─────────────────────┐   ┌─ RIVAL DOSSIER ────────────────────┐
│ [seal] YOU · PLAYER 1              │   │ [seal] CPU · PLAYER 2              │
│ FACTION: (Gear)(Shield)(Diamond)   │   │ FACTION: (Gear)(Shield)(Diamond)   │
│          (Temple)(Eye)  ← selected │   │          (Temple)(Eye)             │
│ Identity line: "Productive capacity"│   │ Identity line: "Organized force"   │
│ LEADER  [ dossier A ][ dossier B ] │   │ LEADER  [ dossier A ][ dossier B ] │
│ DOCTRINE [ folio A ][ folio B ]    │   │ DOCTRINE [ folio A ][ folio B ]    │
│ Selected preview: stats, rules,    │   │ Selected preview: stats, rules,    │
│ keyword reminder, flavor           │   │ keyword reminder, flavor           │
└────────────────────────────────────┘   └────────────────────────────────────┘
  REGISTRY SEED [ 1        ]  Same seed + choices = same match.    [Cancel] [Seal & Start ▸]
```

- Replace five plain toggle buttons with **five crest seals** across each dossier (selected = raised/sealed + faction-colored edge + name; unselected = dim steel; still buttons with text labels/tooltips). Faction color themes the dossier's left edge/seal only.
- Replace Leader/Doctrine dropdowns with **two side-by-side dossier cards/folios** per slot (reset alpha has 2 per faction) showing name, type/keywords, and 1-line summary; clicking selects; full preview remains below in a paper-textured inset with scroll if needed. Fallback to `OptionButton` can remain for >2 options/future content; preserve `selections()` keys, validation, `configure()`, signals, and `UiSetupView` helpers.
- Seed as a stamped registry plate in IBM Plex Mono; errors shown as a red-wax inline banner (same error strings).
- Start CTA brass/ivory `Seal & Start`; on start, brief folder-close/seal press ≤450 ms then board crossfade (skippable, off under reduced motion). Header icon uses seal; drop `ARENA PLAYTEST`.
- Save `setup_screen.gd`'s existing structure/tests; visual rebuild should keep public methods (`configure`, `open_setup`, `close_setup`, `is_open`, `set_error`, `selections`).

#### 4.5.2 Matchmaking / lobby (future M6; concept only)

- “War Room at the table”: seats around the Charter Table as brass lamps/chairs; human at bottom center, opponents top/left/right. Occupied seat = lamp lit in that player's faction hue + dossier seal; empty = unlit socket; CPU = engraved brass plate. Team identity uses neutral ring/bolt markers on seats, not faction colors. Host badge = small key/seal; Ready = stamped seal; chat/log in a side ledger drawer. No layout or code work in this spike; keep neutral `trim-only` visual mode for 3–6 seats.

#### 4.5.3 Deckbuilder (future screen; concept)

- **“The Charter Archive”:** left rail = archive catalog drawers/filters (faction, type, cost, keyword; search); center = card catalog grid/list with mini frames and a large inspect pane; right = **Charter Folio** (deck) showing stacked pages/card rows grouped by Units / Infrastructure / Directives / Operations with mono ledger counters (`40 / 40`, `Units 24+`) and large brass gauges for deck legality; primary faction colors the folio spine, secondary a narrow stripe. Cost curve rendered as a small brass bar-ledger, not a corporate chart. Use existing card presentation helpers; deck validation stays in core. Reuse site `cards.html` visual language once reset card gallery is regenerated.

#### 4.5.4 Game over — “The Match Record” (Phase 1)

- Keep a scrim so the board recedes, but let the table remain visible; center a **stamped match-record folio** (wax seal + docket): serif `VICTORY` / `DEFEAT` / `DRAW` with result string, `Turn N`; winner's faction emblem pressed on the *record folio*, never on the center Charter Seal; subtitle **“The charter remains contested.”** Show compact summary if already available in view/events (turn, life remaining, winner seat); omit anything requiring new rules/state. Buttons: `New Match...`, `Replay Same Seed`, `View Board` (existing signals/labels). Draw = neutral split/unpressed seal. Reduced motion: no stamp animation, just fade.

#### 4.5.5 Site (`index.html`, `cards.html`, `gameplay.png`)

- **Phase 2 sync (Proposed):** replace hero gradient with key art derived from the Charter Table (war-room window / table edge, dark so text stays readable); brass hairline frame around screenshots; H1 in Source Serif 4 with Barlow Semi Condensed labels; self-hosted OFL WOFF2 fonts with license files (no runtime Google Fonts call); five faction cards get original emblem SVGs + matching material thumbnails; hero screenshot becomes the new 16:9 game capture inside a brass plate.
- **`cards.html`** is generated by `tools/build_site_cards.py` and checked by CI (`build_site_cards.py --check`), and is still legacy content at this baseline. Do **not** hand-edit it; restyle via the generator and regenerate at reset cutover, so card entries read as archive catalog slips (emblem + type chip + cost pips + rules + keyword chips) and use reset copy.
- Keep site tokens identical to §2.4.2 by copying a small shared `tokens.css` or documenting parity; site should not drift into separate colors.

### 4.6 Accessibility, streaming, and DPI notes

- **Contrast & texture:** primary text ≥ 7:1 on its panel; secondary ≥ 4.5:1; no texture luminance variation >8% under text. Card rules text always on card stock, never directly on busy mat art. Check ghost slots at ≤12% opacity.
- **Not color-only:** faction = emblem + name + color; counters = icon + label + value; playable = lift/diamond + green edge; valid/invalid drop = check/cross + line style; phase = label + node fill; active player = lamp position + text.
- **Reduced motion:** Settings toggle `Motion: Full / Subtle / Off` (default Full for fresh installs; auto-subtle if a reduced-motion preference is available). Off disables parallax, particles, lamp flicker, shakes, ambient loops; interactions become instant or ≤120 ms fades. Add a headless test for the setting and keep `UiMotion` pure planner tests unchanged.
- **Focus/keyboard:** keep existing button focus styles visible; set card widgets to focusable in a Phase 3 keyboard-navigation pass if desired (current `focus_mode = NONE` on cards is a known gap; art does not fix it). Help remains accessible without a mouse? At least modal close/focus stays as today.
- **Streaming-safe layout:** critical controls (Life Seals, counters, hand, Charter Line action pod, phase/status) stay inside central 92% width and above the bottom 4 px; brand/metadata/settings sit in corners that overlays often cover. Optional Settings → `Streamer layout` hides seed/version and compacts top-rail metadata.
- **Text size:** minimum 10 px labels at 720p, 13 px body, 12 px hints, 22–24 px Life. Hover zoom readable floor 9 px if fits; otherwise keep 8 px only as last-resort clamp and document.

---

## 5. Implementation options in Godot 4.8

### 5.1 Comparison of technical approaches

| Option | What it means in Godot 4.8 | Effort | Risk | Visual ceiling | Readability / scaling | Recommendation |
| --- | --- | --- | --- | --- | --- | --- |
| **A. 2D Control theme only** | `Theme` + `StyleBoxFlat`/`StyleBoxTexture` 9-slice, `FontFile`/`FontVariation`, SVG/drawn icons, redrawn `_draw` cards/backdrop (no images) | Low–Medium | Low | Medium–High | Excellent; vector/9-slice scale cleanly | **Required foundation** (Phase 1) |
| **B. 2D + shaders / particles / parallax** | Keep all gameplay Controls; add layered environment Control/`CanvasLayer`; `CanvasItem` shaders for grain/fog/vignette/light, `CPUParticles2D` embers, `Parallax2D`/manual small offset | Medium | Medium (perf, readability, GL Compatibility quirks) | High | Good if restricted to edges/static fallback | **Add in Phase 2** behind quality/motion toggles |
| **C. Baked 2.5D plates** | Render room/table/medallion with Blender + free CC0 textures in an offline pipeline; ship layered 2D PNG/WebP plates; no 3D runtime | Medium (artist/tool time) | Low–Medium (pipeline, art consistency) | Very High | Excellent; same 2D layout | **Recommended for environment art** |
| **D. Live 3D board/camera/lighting** | `SubViewport`/`Node3D` table, `Camera3D`, `WorldEnvironment`, lights, cards as 3D/quad textures or SubViewport textures; 2D overlay | High | High (input projection, text crispness, GPU/perf, GL Compatibility limits, test/headless complexity, content pipeline) | Highest theoretical | Poor–Medium: needs texture baking, perspective conflicts with flat readable cards | **Not recommended for alpha**; only revisit as a separate prototype if Phase 2 feels insufficient |
| **E. Hybrid “2D+ Table” (A + B + C)** | 2D Control playfield; baked/layered environment + 9-slice kits; light in-house shaders/particles optional and disableable; procedural fallback | Medium | Medium | Very High for the cost | Excellent | **Recommended** |

### 5.2 Recommended architecture: the 2D+ Table

**Core rule:** gameplay controls stay in the same Control tree with the same layout/interaction contracts. The environment is a *decorative backdrop+siblings* layer behind them; FX stay as today's overlay. No gameplay state moves into 3D, shaders, or textures.

```text
boot.gd (Control, UiTheme)
├─ EnvironmentBackdrop  (new/extended UiBackdrop Control, mouse_filter=IGNORE, full rect)
│   ├─ far skyline layer      (parallax 0.25×)    ┐
│   ├─ room/window layer      (parallax 0.5×)     ├─ static by default; gentle offset + shader/particles if Motion=Full & ArtDetail=High
│   ├─ lamp/fog glow layer    (noise/flicker)     ┘
│   └─ table frame/vignette + optional embers (CPUParticles2D, ≤24)
├─ MarginContainer
│   └─ VBox
│       ├─ TopRail (replaces boot _build_top_bar; 40px)
│       ├─ UiArenaView
│       │   ├─ opponent mat (BoardMat stylebox/paint + faction kit skin)
│       │   ├─ CharterLine (turn/medallion/phases/status/action pod/drop plate)
│       │   ├─ player mat
│       │   ├─ HandDesk (fan)
│       │   ├─ _fx_layer (z=50, mouse ignore)
│       │   ├─ _zoom_widget (z=60)
│       │   └─ _gameover_layer (z=70)
│       └─ (future: lobby/deckbuilder scenes)
├─ UiSetupScreen (z=10, own styled dossiers)
└─ modal layer (z=80)
```

- **Where layers live:** use a plain full-rect Control behind the root (like current `UiBackdrop`) for Phase 1–2. If live 3D ever gets prototyped, it goes in a `SubViewport` rendered into a background `TextureRect`/`CanvasLayer` at layer -10; gameplay stays 2D. Do not move cards into 3D.
- **Shaders:** only three small original `canvas_item` shaders (or none if static plates look good): `paper_grain` (tileable noise overlay, 0.03–0.06 strength), `fog_drift` (two scrolling noise textures on outer room, low alpha), `vignette_lamp` (radial warm/cool falloff; can also be a baked texture). Optional `seal_stamp` reveal for results. Each material exposes `enabled`, `intensity`, and respects `ArtDetail=Low`.
- **Parallax:** manual offset of 2–3 environment child layers from mouse position (lerp ±4–8 px) is trivial, headless-safe, and avoids a camera; or `Parallax2D` nodes. Never move the playfield or cards. Disabled by default? Proposed: subtle on by default at High, off at Low/Motion=Off.
- **Headless safety:** environment node checks `is_inside_tree()` before tweens/particles; no tree/viewport dependency in `_init`; missing texture path falls back to current procedural draw. Shader compile is irrelevant to headless tests.

### 5.3 Integration with existing UI scripts and tests

| File | Planned change | Contract / risk management |
| --- | --- | --- |
| `project.godot` | No required change in Phase 1–2 beyond bundling fonts/imported assets; keep `gl_compatibility`, 1280×720, `canvas_items`/`expand` | Do not switch renderer to Forward+; live 3D dropped |
| `assets/fonts/`, `assets/ui/`, `assets/env/`, `assets/emblems/`, `assets/licenses/` (new) | OFL fonts, 9-slice PNG/WebP, background plates, icons, emblem SVGs, license texts | Keep sources (`.blend`, `.kra`, Material Maker) outside `res://` or under `art-source/` with `.gdignore`; commit `.import` sidecars; include in `THIRD_PARTY_NOTICES.md` |
| `src/ui/theme.gd` | Add palette/font constants, `stylebox_texture()` helper, new variations (`TableRail`, `CharterLine`, `LifeSeal`, `Gauge*`, `PileObject`, etc.); keep existing type variations and color constants | Existing tests assert `StyleBoxFlat` on `PrimaryButton`; either keep Phase 1 buttons `StyleBoxFlat` or update that assertion intentionally alongside new texture tests. Do not remove fallback flat theme |
| `src/ui/backdrop.gd` | Extend into environment controller (or add `ui_environment.gd` used by it): layer textures/paths, parallax, particles, shader toggles, procedural fallback | Keep `class_name UiBackdrop`; `mouse_filter=IGNORE`; no required assets in headless tests; pure path helper testable off-tree |
| `src/ui/ui_settings.gd` (new, optional Phase 2) | Small UI-only settings store (motion, art detail, UI scale, streamer layout), optional `ConfigFile` under `user://` | No autoload required; static/defaults so headless tests deterministic; not referenced by core |
| `src/ui/boot.gd` | Replace `_build_top_bar` with compact top rail/table frame; fold Update/Settings; modal styling, Credits/Licenses; top-level backdrop and settings wiring | Preserve `_actions_button`, `_log_button`, `_help_button`, `_setup_button`, `_quit_button`, modal methods/signals used by tests (grep confirm before edit) |
| `src/ui/arena_layout.gd` | Rebuild regions: Organization plate, Command Dock, lane headers/ghost slots, support rail (Processed moved), Charter Line, hand fan, game-over folio | Preserve node dictionaries/keys (`leader`, `doctrine`, `resources`, `operations`, `units`, `infrastructure`, `graveyard`, `exile`, `processed`, `deck`, `hand`) and handles (`_opponent`, `_player`, `_primary_box`, `_hand_box`, `_step_nodes`, `_fx_layer`, `_zoom_widget`, `_gameover_layer`) |
| `src/ui/arena_view.gd` | Reorder/skin updates; preserve labels/tooltips; fan spacing; Life Seal drop targets; hand overflow; optional `combat_ribbon` on FX layer; no rule math | Keep `update_view` signature, `_compute_ui_scale`, `_section_for`; existing tests instantiate `UiArenaView.new()` off-tree and inspect children; do not require `_ready`/view size for logic |
| `src/ui/arena_piles.gd` | Update tile visuals, sizes 9–12 px, pile preview objects; processed adjacency via layout | Preserve `top_card_label`, preview rebuild, tests on pile helpers/labels |
| `src/ui/arena_feedback.gd`, `src/ui/ui_motion.gd` | Respect motion setting in `_can_animate`/effects; optionally restyle beam/floats; keep `plan_feedback` pure and tests | Do not change event→motion mapping semantics; no new timing requirements in tests |
| `src/ui/card_widget.gd`, `card_presentation.gd`, `card_type_decor.gd` | Phase 1: light bevel/rim/tab polish using existing `_draw`; Phase 2: optional 9-slice frame/back textures, split dual rim, emblem SVGs; keep fitted rules text | Sizes/mode constants tested (`92×106`, `96×110`, `40×48`, zoom); keep minimum sizes, drag payload logic, `fit_rules_font_size`; dual-rim change must update palette-related tests if any |
| `src/ui/emblem.gd` | Keep procedural vector drawing as fallback; optionally load SVG assets via helper for consistent game/site art | Existing primitives are already crisp; SVG optional in Phase 2 |
| `src/ui/setup_screen.gd` | Rebuild layout into two dossiers; crest buttons, selection cards, preview panel, registry seed; keep `UiSetupView` logic untouched | Preserve `selections()`, `configure()`, `open_setup()`, `close_setup()`, `is_open()`, `set_error()`, signals; `setup_view_test.gd` should stay green; add UI smoke for setup selections if feasible |
| `src/ui/choice_modals.gd`, `decision_modal.gd` | Styling only (docket/folio look, 13 px text, icon buttons) | Preserve model/helper functions and `answer_decision` payloads; `decision_modal_test` etc. stay green |
| `src/ui/action_panel.gd` | Leave untouched in Phases 1–2 (unmounted legacy); included in boundary test | Do not accidentally mount or grow a sidebar |
| `tests/unit/architecture/reset22_ui_boundary_test.gd` | Add any new UI presentation files to `UI_PRESENTATION_FILES`; keep no-rules checks | New helpers stay pure `RefCounted` (or UI-only controls with no core rules calls); no `GameState`/`DerivedState` etc. |
| `tests/unit/ui/arena_helpers_test.gd` and UI tests | Update deliberate visual-contract assertions (sizes, `StyleBoxFlat` vs `StyleBoxTexture`, label strings, order); add headless tests for theme/asset helper/contrast tokens/reduced motion | Never weaken behavioral assertions; keep counts/scope reported; run full `python tools/ci.py` (content validate, compile/lint, manifest, card cost, site check, import, Python tests, gdformat, gdlint, headless tests, smoke) |
| `tools/visual_smoke.gd` (new, optional dev-only) | Windowed deterministic capture of Setup, empty board, mid-game, combat staging, game over at 1280×720 / 1600×900 / 1920×1080 / 2560×1440 to gitignored `reports/visual/` | Not part of required CI (runners headless); use for manual/PR visual review; no generated artifacts committed |

- **Test seam advice:** keep all geometry/theme calculations in helpers that can be called headless; avoid `await`/timers in layout rebuild; keep `mouse_filter = IGNORE` on all decorative layers; ensure `get_local_mouse_position` clamping in `_place_zoom` remains unchanged.
- **Format/lint:** new GDScript follows `.gdformatrc`/`.gdlintrc`; run `gdformat` on touched files; never bypass hooks.

### 5.4 Free external assets, addons, shaders, tooling, and AI (designer clarification)

The designer explicitly allows recommending external libraries, addons, shaders, fonts, icons, textures, UI kits, tooling, and AI/generation tools **provided they are free** (no required paid/license-cost dependency). Policy used here:

> **“Free” means no-cost usable now and still license-clean if Iron Charter later charges money or changes its repository license (U-01 is unresolved).** Prefer CC0/MIT/ISC/Apache-2.0/BSD/OFL; allow CC BY with attribution; avoid NC, ND, SA, “free for non-commercial”, paid tiers, and unclear AI model terms. Offline GPL/AGPL *tools* are fine (their output is not forced under GPL); GPL/AGPL *code* linked or copied into the game is not used.

#### 5.4.1 Curated stack (recommended picks)

| Need | Pick & link | License / cost | How it integrates with Godot 4.8 | Attribution / redistribution notes |
| --- | --- | --- | --- | --- |
| Display / serif titles | **Source Serif 4** — https://github.com/adobe-fonts/source-serif | SIL OFL 1.1; free | Bundle static/variable TTF (or WOFF2 if tested in 4.8); create `FontFile`/`FontVariation` and theme overrides for titles, results, Leader names | OFL permits embedding/selling; include `OFL.txt` + copyright notice with distributed font files; do not use modified font under a Reserved Font Name |
| UI / labels | **Barlow + Barlow Semi Condensed** — https://github.com/jpt/barlow | SIL OFL 1.1; free | Body and uppercase zone/phase labels via `Theme` font/font_size/font colors; subset Latin if size matters (`fonttools`, MIT, optional) | Same OFL rules; include license text; attribution good practice in Credits |
| Numerals / stats / seed | **IBM Plex Mono** (or **JetBrains Mono**) — https://github.com/IBM/plex | SIL OFL 1.1; free | Life/resource/counter/turn/seed text; use tabular digits; no ligature styling on numbers | Same OFL rules; include license text (IBM Reserved Font Name “Plex”) |
| Thematic icons (keywords, counters, piles, phases) | **Game-icons.net** — https://game-icons.net/ (repo: https://github.com/game-icons/icons) | CC BY 3.0 (some individual icons public domain); free | Download white SVGs; Godot imports SVG directly as `Texture2D` (or pre-rasterize at 2×); tint via `modulate`; use 24/32/48 px grid for consistency | **Attribution required**: author per icon, source link, CC BY 3.0 link, indicate changes (recolored/cropped). Record per-icon author in manifest; add Credits entry e.g. “Icons by Lorc, Delapouite, et al. — game-icons.net — CC BY 3.0” |
| Utility UI icons (menu, help, log, close, chevrons, settings, zoom) | **Lucide** — https://lucide.dev/ (https://github.com/lucide-icons/lucide) | ISC (Feather-derived portions MIT); free | Same SVG→Texture2D pipeline; stroke 1.75–2 px at 20–24 px; keep to ~20 utility icons | Include ISC copyright/permission notice (and Feather MIT notice) in `THIRD_PARTY_NOTICES.md`/Credits; ISC requires notice in copies |
| Surface textures (steel, iron, leather, wood, paper, slate, grime) | **ambientCG** — https://ambientcg.com/ ; **Poly Haven** — https://polyhaven.com/ | CC0; free, no attribution required | Use as raw material in Material Maker/Blender/Krita; ship only processed crops/9-slice/backplates (not 3D PBR dumps). Keep source/asset IDs in provenance manifest anyway | CC0 permits commercial redistribution/modification; do not use trademarks/logos or imply endorsement; avoid bulk-bundling entire libraries |
| Reference / structural UI shapes | **Kenney assets** — https://kenney.nl/assets (e.g., UI Pack) | CC0; free | Optional: reference proportions/knobs; style is too generic/cartoon for final dark-industrial chrome | CC0, no attribution required; record source |
| Procedural material & 9-slice authoring | **Material Maker** — https://www.materialmaker.org/ (https://github.com/RodZill4/material-maker) | MIT; free; open source | Author seamless steel/leather/paper/brass textures and panel/border 9-slices offline; export PNG at 2× logical size; Godot imports PNG/WebP | MIT tool; outputs are yours, no license contamination; keep `.ptex` sources in `art-source/` |
| 3D-to-2D baking for room/medallion/key art | **Blender** — https://www.blender.org/ ; painting in **Krita** — https://krita.org/ ; vector in **Inkscape** — https://inkscape.org/ ; optional **GIMP** — https://www.gimp.org/ | GPL-3.0-or-later (Blender/Krita/Inkscape/GIMP) **as offline tools**; free | Build room/table/charter seal lighting mock in Blender, render 2560×1440 plates/layers; paint/retouch in Krita; draw emblems/seal as SVG in Inkscape; import PNG/WebP/SVG into Godot | GPL applies to the tools, **not** to your renders/artwork/outputs (Blender explicitly states artwork is yours). Do not bundle tool binaries with the game repo; keep `.blend/.kra/.svg` sources in `art-source/` |
| Optional pixel support | **Pixelorama** — https://pixelorama.org/ (MIT); **LibreSprite** — https://libresprite.github.io/ (GPL-2.0) | Free tools | Only if any pixel icons/textures are wanted | **Aseprite is paid/source-available** — avoid as required dependency; outputs of LibreSprite/Pixelorama are yours |
| Godot runtime features | **Godot 4.8 built-ins**: `StyleBoxTexture` 9-slice, `FontFile`/`FontVariation`, `Parallax2D`, `CanvasLayer`, `ShaderMaterial`/`canvas_item` shaders, `CPUParticles2D`, `Tween`, `AnimationPlayer` — docs: https://docs.godotengine.org/en/4.8/classes/class_styleboxtexture.html , https://docs.godotengine.org/en/4.8/classes/class_parallax2d.html | MIT engine; free | No addon needed for the recommended plan; keeps project dependencies minimal | Include Godot's MIT license in game notices/export (Godot handles engine notices; add to `THIRD_PARTY_NOTICES.md` for completeness) |
| Shader starting points | **In-house shaders first** (grain, fog drift, vignette, lamp glow); optionally **Godot Shaders** — https://godotshaders.com/ | Godot Shaders per-post **CC0, MIT, or GPLv3** | Only use CC0/MIT posts; adapt to Godot 4.8 `canvas_item` shading language and `gl_compatibility`; keep attribution header + source URL; test in headless/import and low-end GPU | Avoid GPLv3 shader posts unless the repo adopts a GPL-compatible license; CC0/MIT require keeping notices (MIT) as applicable |
| Optional addons | **Phantom Camera** (MIT; camera addon) only if a later camera/parallax/3D prototype requires it; check Godot Asset Library version compatibility | MIT (verify at download) | Not needed for Phase 1–2; avoid adding dependencies for minor fades/parallax that built-ins handle | Godot Asset Library addons have mixed licenses; inspect `LICENSE` before adding; no paid-upgrade addons |
| Image optimization | **ImageMagick** (https://imagemagick.org/) or **libwebp `cwebp`** (https://developers.google.com/speed/webp) | ImageMagick License (Apache-2.0-compatible) / BSD-3-Clause; free | Compress baked PNG plates to WebP/optimized PNG before Godot import; generate mipmaps? (2D UI usually no mipmaps; test scaling) | Tools only; outputs yours; Godot import handles runtime compression |

**Not needed / avoid in this stack:** paid UI kits, Spine/TexturePacker, font subscription services, and generic fantasy UI packs that clash with the institutional tone. A custom 9-slice kit + the small font/icon stack above is cheaper, more distinctive, and license-simple.

#### 5.4.2 AI generation and upscaling (allowed as optional offline tooling)

AI is acceptable as a **free, offline, provenance-logged assistant**; it should not become a hidden paid dependency or the sole source of core brand assets.

| Tool / model | License / cost | Use for Iron Charter | Caveats / integration |
| --- | --- | --- | --- |
| **ComfyUI** — https://github.com/Comfy-Org/ComfyUI | GPL-3.0-or-later; free, local | Offline moodboards, lighting/composition studies, placeholder environment plates | GPL tool stays offline; do not vendor/copy its code into the game. Model licenses are separate; outputs are not automatically GPL, but check model terms |
| **InvokeAI** — https://github.com/invoke-ai/InvokeAI | Apache-2.0; free, local | Same as above; friendly local canvas for background/lighting variants | Hosted service terms separate; use local install. Model licenses separate |
| **FLUX.1 [schnell]** — https://github.com/black-forest-labs/flux | Apache-2.0 (model); free local weights | Commercial-compatible generation/ideation if hardware allows; keep model card/license snapshot | Heavy VRAM; quantization okay; verify exact model/card at download; FLUX.1 **[dev]** is non-commercial — **do not use for assets that may ship commercially** |
| **SDXL 1.0** — https://huggingface.co/stabilityai/stable-diffusion-xl-base-1.0 | CreativeML OpenRAIL++-M; free local | Background/lighting/concept generation; commercial outputs allowed subject to use restrictions | Not OSI permissive: review/record use restrictions, no unlawful/harmful/deceptive uses; log model version; avoid community checkpoints with unclear licenses |
| **SD 1.5** | CreativeML OpenRAIL-M; free local | Legacy/lightweight ideation only if already set up | Same OpenRAIL caution; older quality; don’t depend on it |
| **Avoid / trap models** | **FLUX.1 [dev]** = non-commercial license; **Stable Diffusion 3.5** = Stability Community License with revenue threshold/restrictions (not uniformly free); research-only weights; most random Civitai/Hugging Face LoRAs/checkpoints with bespoke/unknown terms | — | Don’t use in shipped assets unless terms are reviewed and clearly permit free commercial use for your situation; keep a model-provenance record |
| **Hosted free tiers** (Midjourney, DALL·E/ChatGPT images, Adobe Firefly, Leonardo, Canva, etc.) | Subscription/credits/watermarks; terms change; free tiers often limited or non-commercial | Not recommended as a required asset pipeline | Free access ≠ license-clean redistribution; don’t bundle outputs unless terms explicitly allow it and you log the model/plan; no account-dependent workflow in build |
| **Upscaling** | Prefer traditional resampling/vector redraw; if using Real-ESRGAN/Upscayl-type tools, verify code **and model** licenses (apps can be AGPL; model weights often differ) | Optional upscale of concept plates for mood/reference only | AI-upscaled text/UI edges get artifacts; never upscale icons, emblems, or 9-slice borders — redraw vector or re-render |

**Proposed AI policy for this project:**

1. **Use AI for ideation and soft background atmosphere only** (moodboards, color/lighting explorations, early backdrop concepts, placeholder plates). Do not use it for final emblems, icons, exact UI frames/text, or the Charter Seal geometry — those are vector/original and must be crisp at 48 px.
2. **Prefer original render/paint pipeline** for final Phase 2 shell assets (Blender + Material Maker + Krita + CC0 textures); AI-assisted finals require human repaint, no trademarks/real-world insignia, and a logged Apache-2.0/OpenRAIL-compatible model.
3. **Log every AI-assisted file**: tool+version, model+license/URL, prompt/seed, date, post-processing, and output assessment in `docs/visual-spikes/asset-provenance.md` (or `assets/PROVENANCE.md`). Note AI outputs may have uncertain copyright status in some jurisdictions; keep human-authored `.blend`/`.kra`/SVG sources as the durable IP layer.
4. **No paid/hosted generation dependency** in any reproducible asset build; no external API keys or accounts required to rebuild the shell.

#### 5.4.3 License compatibility and hygiene while U-01 (repo license) is unresolved

The repository has no chosen license yet (**U-01** unresolved). The recommended stack is deliberately **future-license-agnostic**: everything is CC0, OFL, CC BY, MIT/ISC/Apache, or offline GPL tools. If the designer later chooses proprietary/all-rights-reserved, MIT/Apache, or GPL/CC-BY-SA for the repo, none of these inputs force a change — provided notices/attribution are preserved.

| License family | Typical inputs here | What must ship | Compatible with any future repo license? | Notes |
| --- | --- | --- | --- | --- |
| CC0 | ambientCG, Poly Haven, Kenney | Nothing required (courtesy credit) | Yes | Keep provenance record for hygiene |
| MIT / ISC / BSD | Godot, Lucide, Material Maker, fonttools, cwebp | Copyright + permission notice in `THIRD_PARTY_NOTICES.md` and in-game Credits | Yes | ISC requires notice in copies; don’t strip headers |
| Apache-2.0 | InvokeAI (tool), ImageMagick-compatible | License text + NOTICE if present; patent grant | Yes | Tool usage doesn’t affect outputs; code inclusion would require notice |
| OFL 1.1 | Source Serif 4, Barlow, IBM Plex Mono | `OFL.txt` + copyright notice; no Reserved Font Names on modified fonts; don’t sell fonts standalone | Yes | Embedding in game/site is allowed; bundle license texts with fonts |
| CC BY 3.0/4.0 | Game-icons.net icons, any CC-BY art/texture | Author, source link, license link, indicate changes; keep notices in Credits/notices | Yes | Attribution must be reachable by end users (Credits modal + site footer + notices file) |
| CC BY-SA / GPL / AGPL code | e.g., GPLv3 shader posts, some OpenGameArt packs | Share-alike/copyleft obligations | Avoid while U-01 undecided | Offline GPL tools are fine; don’t copy GPL/AGPL code or shaders into the tree |
| CC BY-NC / NC-SA / “free for non-commercial” | Some asset packs/music/art | Non-commercial restriction only | **No** for a game that may ever charge or accept donations | Avoid even if alpha is free |
| CC BY-ND / “no redistribution” / paid tiers | Some free asset packs, subscription/system font services (Adobe Fonts, Fontshare terms vary), stock sites | No derivatives, no embedding, or no redistribution | Avoid unless terms explicitly allow embedding/redistribution | Not suitable for remixing/embedding without review |

**Operational requirements (Proposed):**

- Add `THIRD_PARTY_NOTICES.md` (verbatim license texts/notices grouped by component) and `CREDITS.md` (human-readable credits + URLs + changes) at repo root; add an in-game **Help/About → Credits & Licenses** scroll modal and a site footer “Credits” link. This is where CC-BY, OFL, ISC, MIT, and Apache obligations are satisfied for end users.
- Maintain `assets/PROVENANCE.md` (or `docs/visual-spikes/asset-provenance.md` until implementation) with one row per third-party file: path, source URL, author, SPDX license, download date, modifications, attribution text. Add a small Python test later to assert every file under `assets/external/` has a provenance row and its license file exists.
- Keep source/project files (`art-source/` with `.gdignore`) out of the exported game; ship only optimized textures/fonts. Commit Godot `.import` files alongside imported assets as the repo already does for `assets/icon.png.import`.
- **Non-free traps to explicitly refuse:** Shadertoy shaders under default **CC BY-NC-SA** (non-commercial + share-alike; only use if a specific shader carries an explicit MIT/CC0 license); GPLv3 shader posts from Godot Shaders unless the repo goes GPL-compatible; FLUX.1 [dev] (non-commercial); SD 3.5 community-license thresholds; unclear Civitai/Hugging Face checkpoints/LoRAs; hosted AI free tiers with watermarks/credit limits; “free for non-commercial” or “free for indie under $X” asset packs; system fonts (Segoe UI, Consolas) and subscription font services (Adobe Fonts; Fontshare terms vary) that are not clearly redistributable; Freepik/Vecteezy/Flaticon free attribution tiers (standalone redistribution restrictions); OpenGameArt mixed CC0/CC-BY/CC-BY-SA/GPL files; Unsplash/Pexels (not CC0; bundling restrictions); Shutterstock/Adobe Stock free trials; Aseprite/TexturePacker/Spine/asset-store paid tiers; any addon with no explicit license.
- This is license hygiene for a design spike, not legal advice; confirm terms when assets are actually downloaded and keep snapshots of license pages/model cards.

### 5.5 Asset manifest and rough budgets

Rough budget for **Phase 1 + Phase 2 shell** (no full card illustrations). Counts are ranges; final art direction may trim. “Logical @2×” means author at twice the logical pixel size for crisp 1440p/4K.

| Category | Assets | Count | Resolution / format | Rough compressed size |
| --- | --- | ---: | --- | ---: |
| Environment / key art | War-room window backdrop; 3 skyline/room parallax layers (far, mid, room/frame); lamp/fog glow overlays; optional 1200×630 social key art | 4–6 | 2560×1440 WebP/PNG (layers with alpha); social 1200×630 | 3–6 MB game + ~0.3 MB site |
| Table & mat base | Neutral table/mat plate (2048×1152 or 2560×1440), table-edge/frame overlay (9-slice 1024×256), corner bracket, vignette | 3–5 | 2048–2560 px plates; 9-slice @2× | 1.5–3 MB |
| Faction kits | 5 × [9-slice mat border/inlay @2×, corner/emblem seal 128–256 px, gauge skin (3 states), Life seal material, watermark/ghost accents] | 25–35 | 9-slice 256–512 px; seals 256 px; watermarks low-alpha | 2–4 MB |
| Charter Line / medallion | Charter Seal medallion 512×512 (PNG + SVG source), phase rail 9-slice, brass rail 9-slice, active lamp/underline, socket/lock accents | 5–8 | 512–1024 px; SVG | 0.5–1.2 MB |
| Pile & resource objects | Processed spindle, graveyard tray, exile case, deck archive, hand plate, operation folio (9-slice/128–256 px), gauge frame, counter chip icons | 8–12 | 128–256 px sprites/9-slice | 0.5–1 MB |
| UI icons | ~30–40 thematic (Game-icons) + ~20 utility (Lucide) = 50–60 SVGs (not all must be bundled; start with 35–45) | 35–60 | 24×24 SVG viewBox, tinted at runtime | 0.1–0.3 MB |
| Emblems / brand | 5 faction emblem SVGs (seal + one-color), charter icon/seal variants, favicon/OG exports | 8–12 | SVG originals + 512/1200 PNG exports | <0.15 MB |
| Card shell (not full illustration) | Card face 9-slice frame + card type ribbons (6), dual-faction rim overlay (5), card back 2–3 variants, pile preview frames | 15–22 | 9-slice 256–512 px @2×; card back 512×720 | 1–2 MB |
| Fonts | Source Serif 4 (2 weights), Barlow (3), Barlow Semi Condensed (2), IBM Plex Mono (2) = 9 static TTF/WOFF2 or 3 variable files + OFL texts | 3–9 files | TTF/WOFF2 | 0.6–1.5 MB |
| Shader/FX textures | Tileable paper/steel grain, fog noise (2), soft glow sprite, ember/dust sprite, vignette (optional baked) | 5–8 | 256–1024 px tiling / sprites | 0.5–1.5 MB |
| Site (Phase 2 sync) | 16:9 new gameplay capture (1600×900 or 2560×1440), key art/OG image, self-hosted WOFF2 (subset), emblem SVGs | 4–8 | WebP/PNG/WOFF2 | 0.8–2 MB |
| **Total shell** |  | **~85–140 files** |  | **~10–20 MB download, ~70–140 MB VRAM at 1440p** |

- **Largest scope variable: card illustrations.** There are 65 cards + 10 Leaders + 10 Doctrines + 2 token profiles = 87 art slots. Illustrating them is a separate art direction/art budget spike (roughly +25–45 MB and 87 assets if every slot gets unique art; a pilot of 10–15 illustrations is a better Phase 3 test). Card frames/back above are shell-only and compatible with procedural placeholder art.
- **3D source files** (`.blend`, `.kra`, `.ptex`) stay in `art-source/` (with `.gdignore`), not exported; no runtime 3D models needed for the recommended plan.
- **CI/site:** new binaries add repo weight but remain small relative to the 160 MB+ Godot binary that is already not committed (`.tools/`). `site/IronCharter-Setup.exe` is ~0.38 MB bootstrap; site pages are static GitHub Pages, so Phase 2 site assets add ~1–2 MB to Pages deployment.

### 5.6 Performance, package size, fallback, and reduced motion

- **Targets (Implementation choice, recommended):**
  - 60 fps at 1920×1080 on typical integrated graphics; 30 fps floor at 3840×2160; no gameplay frame hitching from environment loading.
  - Startup: load Phase 1–2 shell assets via `ResourceLoader.load_threaded_request` behind Setup/boot; no visible delay to first interactive frame.
  - GPU: environment costs ≤ ~2–3 ms/frame on mid integrated GPU at 1080p; no full-screen per-pixel shader loops over the playfield when the board is idle; shader layers restricted to outer room/frame or replaceable static plates while `Motion=Off/Low`.
  - Memory: environment + kits + shell textures ≤ ~140 MB VRAM at 1440p/1080p; avoid keeping 4K duplicates loaded.
- **Performance techniques:** static baked plates for room; one `CPUParticles2D` emitter with ≤24 particles; no per-frame `_draw` of full-screen gradients; cache computed widget centers; pause ambient animation when window loses focus or match is not visible; avoid multiple nested semi-transparent full-screen `ColorRect`s (each adds overdraw); use `CanvasGroup` only where glow compositing is needed; 9-slice textures instead of stretched unique panels.
- **Art detail / fallback tiers (Settings + auto):**
  - `High`: baked room + parallax + gentle shaders/particles + full faction kits + card frame textures.
  - `Simplified`: static baked room (no shaders/particles/parallax), full or trimmed faction kits, same layout.
  - `Minimal` / missing assets: current procedural `UiBackdrop` + `StyleBoxFlat` fallback, emblems drawn by `UiEmblem`, simplified color/type theme; game remains fully playable. Every texture load must be guarded by `ResourceLoader.exists()` and helper fallback.
  - `Motion: Full / Subtle / Off`: Off stops ambient loops/parallax/particles/shake and shortens fades; headless tests run with defaults and no tree-dependent animation.
- **Package size:** shell adds ~10–20 MB download (fonts/icons/plates) and ~1–2 MB site; far smaller than 87 card illustrations would add. Keep original sources out of export; use WebP/optimized PNG; no duplicate 4K masters in `res://`.
- **No live 3D** means no camera/lighting runtime, no SubViewport texture churn, no new GPU feature dependency beyond `gl_compatibility` 2D shaders/particles; lowers risk on the project's existing low-end/fullscreen targets.

---

## 6. Prioritized roadmap, risks, and open designer decisions

### 6.1 Prioritized roadmap (estimates are implementation guesses, not commitments)

#### Phase 0 — Direction lock and token pack (≈0.5–1 day, no code/assets)

- Designer reviews this spike and resolves §6.3 decisions (at minimum primary art direction, faction kit level, centerpiece, AI policy, card-art scope).
- Produce a one-page art-direction sheet: final tokens/hexes, type scale, spacing/grid, 9-slice sizes, icon sizes, faction kit swatches, asset manifest + provenance template, attribution plan (`CREDITS.md` / `THIRD_PARTY_NOTICES.md` / Credits modal).
- Capture baseline screenshots at 1280×720 / 1600×900 / 1920×1080 of Setup, empty board, mid-game, combat staging, game over.

**Exit gate:** designer approves direction A (or chosen variant) and Phase 1 scope; no external asset license ambiguity.

#### Phase 1 — “Readable table” quick wins (≈1–2 weeks dev; no external art required)

**Goal:** ~60% of the perceived “visually interesting” gain with ~15% of the art budget and low legal/production risk.

1. **Theme & tokens:** decouple neutral chrome from faction amber; apply palette/type scale; bundle OFL fonts (Source Serif 4, Barlow + Barlow Semi Condensed, IBM Plex Mono) with license files; minimum label 10 px / body 13 px.
2. **Top rail + Charter Line:** replace top bar dev chrome; remove `ARENA PLAYTEST`; build neutral Charter Seal medallion (procedural `_draw`/vector first), turn + five-phase brass track, status 12–13 px, docked action pod, drag-only `DROP TO PLAY`; preserve all button labels and decision behavior.
3. **Organization plate + Life Seal + counters:** embed in mat outer frame; targetable Life Seal medallion with reticle; stamped counter chips with icons + labels + tooltips; active-side lamp.
4. **Support rail objects:** resource gauges (same labels/tooltips), reorder Processed next to gauges, pile object frames (spindle/tray/case/archive/hand) using simple vector/9-slice procedural shapes; typography 9–12 px.
5. **Battlefield lanes:** Command Dock styling, lane count headers, ghost blueprint slots (vector), scroll fade/overflow cues, hand fan/overlap with hover lift, stable zoom.
6. **Setup dossiers (vector-first):** crest faction buttons, side-by-side Leader/Doctrine selection cards (keep `UiSetupView` logic), preview panel, registry seed; game-over match-record folio with “The charter remains contested.”; modal docket styling.
7. **Tests/docs:** deliberately update visual-contract assertions, add theme/token/reduced-motion helper tests, keep all behavioral tests; run full local gate: `python tools/ci.py` (content validate/fixtures, YAML compile/lint, legacy v2 check, manifest, card cost, site check, Godot import, Python tests, `gdformat`, `gdlint`, headless GDScript tests, smoke). Record pass/fail counts and updated visual contracts in PR.

**Exit gate:** readable at 1280×720, 1600×900, 1920×1080; no rule/UI boundary changes; all quality gates green; designer playtest says “this already feels like the game”.

#### Phase 2 — “The Charter Table” environment art pass (≈2–4 weeks with artist, can overlap Phase 1 late)

1. **Free asset/tool pipeline setup:** license/provenance files, OFL fonts, Lucide + Game-icons selections, ambientCG/Poly Haven material sourcing, Blender/Material Maker/Krita/Inkscape source folders under `art-source/` with `.gdignore`.
2. **Environment key art:** bake room/window/skyline layers + neutral table/mat plate + vignette/lamp overlays; optional small original shaders (`fog_drift`, `paper_grain`, `vignette_lamp`) + `CPUParticles2D` embers with quality/motion toggles; parallax ±4–8 px.
3. **Faction kits:** five mat border/inlay 9-slices, seals/emblems SVG, gauges, Life seal skins, watermark/ghost accents; coalition secondary accent and split-rim dual card variant.
4. **Objects & card shell:** Charter Seal medallion, pile object sprites/9-slices, operation folios, card frame/type ribbon/card back polish (keep procedural art placeholders for cards until a separate card-art decision); hover zoom polish.
5. **Screens & site:** Setup dossier key art (if not fully in Phase 1), game-over stamp animation, `assets/icon.svg` motif integration, new gameplay capture, site hero/emblem/font/color sync (self-hosted OFL WOFF2); `cards.html` regeneration at reset cutover via generator, not hand-edit.
6. **Validation:** readability/contrast audit over final art (cards/text calm zones), reduced-motion and Minimal fallback screenshots, performance check on integrated GPU at 1080p/4K, package-size check, full `python tools/ci.py`, complete provenance/credits/notices, designer playtest.

**Exit gate:** performance/readability budgets met; all third-party licenses/attributions present; no non-free/NC/GPL-code dependencies; fallback works with assets missing.

#### Phase 3 — Delight & depth (post-alpha / optional, separate estimates)

- Card illustration pilot (10–15 cards, not full 87 unless separate art spike approves) + AI/provenance decision; token squad compact display; optional log/telegraph ticker in top rail; animated faction kit details; deckbuilder “Charter Archive” and lobby “War Room” visual shells when scheduled; site/card gallery refresh; keyboard card navigation/accessibility pass.
- Live 3D table only if designer explicitly wants it after Phase 2 and accepts a separate prototype/spike; not on the alpha critical path.

#### Priority table

| Priority | Item | Impact | Effort | Risk | Phase |
| --- | --- | :---: | :---: | :---: | :---: |
| P0 | Decouple palette / type scale / bundle OFL fonts | High | Low | Low | 1 |
| P0 | Top rail + neutral Charter Line + action pod | High | Medium | Medium (layout/tests) | 1 |
| P0 | Organization plate + Life Seal + icon/label counters | High | Medium | Low–Medium | 1 |
| P0 | Support rail gauges + pile objects + Processed adjacency | High | Medium | Low | 1 |
| P1 | Ghost slots, lane headers, hand fan, Command Dock | High | Medium | Medium | 1 |
| P1 | Setup dossiers + game-over match record + modal docket | High | Medium | Low | 1 |
| P1 | Emblem SVGs + Lucide/Game-icons set | Medium | Low | Low (license notices) | 1–2 |
| P1 | Baked room/table background + neutral mat plate | Very High | Medium–High | Medium | 2 |
| P1 | Five faction mat kits + coalition accent | Very High | High | Medium | 2 |
| P2 | Original shaders + particles + parallax (optional, toggleable) | Medium–High | Medium | Medium | 2 |
| P2 | Card frame/back polish + dual rim | Medium | Medium | Low | 2 |
| P2 | Site sync (hero, emblems, fonts, screenshot) | Medium | Low–Medium | Low–Medium | 2 |
| P3 | Card illustrations, token squads, deckbuilder/lobby shells | High (later) | High | High | 3 |

### 6.2 Risks and mitigations

| Risk | Likelihood | Impact | Mitigation |
| --- | :---: | :---: | --- |
| **Readability degrades over rich art** (tiny text, texture noise, dark-on-dark) | High | High | Calm-zone luminance rule; minimum type sizes; contrast tests/audit; hover zoom unchanged; ghost slots ≤12%; validate screenshots at 1280×720 with real cards/piles. |
| **Card illustration scope explodes** (87 art slots) | High | High | This spike is shell-only; keep procedural card art for alpha; separate card-art spike/pilot of 10–15; explicit budget/gate. |
| **Art direction leans Industry/steampunk; other factions feel pasted on** | Medium | Medium | Charter Table as neutral base; five faction kits reviewed side-by-side; Foundry Floor only Industry kit/campaign backdrop; avoid gears/pipes in universal chrome. |
| **Center art implies canonical ownership** | Low | High | Five equal unlit sockets; neutral medallion; active lamp only faction color near center; no skyline flags; victory stamps match record; copy review. |
| **Layout regressions at 1280×720, large hand, 10+ units/tokens** | Medium | High | Fixed vertical budget; overflow tests (hand 12, units 12 incl. tokens, 8 Operations, 4 resources); scroll/fade/count cues; optional squad collapse only outside targeting; test 16:9/16:10/21:9. |
| **UI test/CI breakage** (sizes, `StyleBoxFlat`, node handles, labels) | Medium | Medium | Preserve handles/helpers; update visual-contract assertions deliberately; add headless tests; run full `python tools/ci.py`; keep decorative layers headless-safe and mouse-ignore. |
| **Performance on GL Compatibility / integrated GPUs / 4K** | Medium | Medium | No live 3D; static baked plates; limited shader area; particles ≤24; `ArtDetail` tiers; pause unfocused; measure before/after on target hardware. |
| **License/attribution problem or U-01 conflict** | Medium | High | Only CC0/OFL/CC-BY/MIT/ISC/Apache inputs + offline GPL tools; no NC/SA/GPL code; provenance manifest; `CREDITS.md`/`THIRD_PARTY_NOTICES.md`/in-game Credits; snapshot license terms at download. |
| **AI-generated asset terms/provenance** | Medium | Medium | Default to ideation/placeholder only; Apache-2.0/OpenRAIL logging; avoid FLUX dev/SD3.5/unclear checkpoints; human-authored sources retained; no paid/hosted dependency. |
| **“Generic war room” visual trope** | Medium | Medium | Distinctive Charter Seal from existing icon, five faction desk kits, arcane gaslight palette, Charter Line interaction spine, no real-world maps/insignia. |
| **Site drift / generated `cards.html` check failure** | Medium | Medium | Do not hand-edit `cards.html`; style through `tools/build_site_cards.py` and regenerate at reset cutover; keep site tokens mirrored; sync only after `build_site_cards.py --check` and CI pass. |
| **Motion/accessibility complaints** | Medium | Medium | Motion Off/Subtle, art detail tiers, no flashing >3 Hz, color+icon+text everywhere, streamer layout, focus styles preserved; plan keyboard navigation. |
| **Bundle/install size growth** | Low–Medium | Medium | Asset budgets ~10–20 MB shell; WebP/optimized PNG; source files outside export; no 4K duplicates; monitor repo/site size. |
| **Multi-seat future layout mismatch** (2–6 players) | Low now / High later | High | 1 v 1 alpha only; trim-only neutral compact rows for 3+ seats; avoid center assumptions beyond two sides; revisit arena layout at M6. |

### 6.3 Open designer decisions

| ID | Decision | Options | Recommendation | Why it matters |
| --- | --- | --- | --- | --- |
| **DV-01** | **Primary art direction** | A: The Charter Table (gaslit war room); B: Foundry Floor; C: Gaslit Chancery; or blend | **A**, borrowing C's paper/ink/seal materials and B's riveted gauges for Industry | Determines the entire environment, faction kit, and site language. |
| **DV-02** | **Faction mat art level for 1 v 1** | Full faction kits for both sides (default) vs neutral table + faction trim only | **Full kits in 1 v 1**; automatic/pickable trim-only neutral for Low detail, Motion Off preference, and future 3+ seats | Largest visual identity lever; adds 25–35 assets and makes each side feel like a place. |
| **DV-03** | **Centerpiece / “contested charter” motif** | Neutral five-socket Charter Seal medallion + active-side lamp vs abstract brass line with no medallion vs another neutral symbol | **Five-socket unclaimed seal medallion**; no faction fill, five equal sockets | Signature visual; must never imply canonical ownership. |
| **DV-04** | **How overt should magic/arcane be in the shell?** | Subtle (teal glass filaments, glowing ink/brass, occasional sigil) / Overt occult machinery / None | **Subtle arcane gaslight**; magic spectacle stays in card art | Sets whether the world reads “industrial fantasy” or “alternate-history industrial”. |
| **DV-05** | **Production pipeline / live 3D** | Baked Blender renders + 2D layered environment (recommended) / purely hand-painted 2D / live 3D table + camera/lighting | **Baked 3D art + 2D runtime; no live 3D** for alpha | Controls cost, performance, readability, and test risk. Live 3D needs its own spike. |
| **DV-06** | **AI art policy** | (a) No generative AI in shipped assets; (b) AI for ideation/placeholders only; (c) AI-assisted finals with Apache-2.0/OpenRAIL-compatible local models + human repaint | **(b) for alpha**, revisit (c) only with logged provenance and separate art-spike approval | Alpha currently free; future commercialization and U-01 make model terms important. |
| **DV-07** | **Card illustration scope and timing** | Keep procedural art for alpha vs pilot 10–15 illustrations in Phase 2 vs commission all 87 slots | **Keep procedural for alpha; separate card-art spike/pilot after shell** | Largest hidden cost/risk; shell alone delivers most of the board improvement. |
| **DV-08** | **Ambient motion default** | Subtle ambient motion (fog/lamps/parallax/embers) on by default vs static by default with optional motion | **Subtle ambient by default with obvious Motion Full/Subtle/Off toggle**; auto-off for reduced motion preference | Feel vs accessibility/perf; setting + static fallback resolves most objections. |
| **DV-09** | **Typography** | Bundled OFL trio (Source Serif 4 + Barlow/Semi Condensed + IBM Plex Mono) vs one sans + mono vs keep system fonts | **OFL trio** (or trim to Source Serif 4 + Barlow family if size matters) | Fixes tiny/accidental type and aligns game/site; needs designer eyes on tone. |
| **DV-10** | **Faction accent palette** | Keep current site hexes and desaturate neutral chrome (reserve ember/gold for factions) vs shift Industry/Commerce hues further apart | **Keep faction hexes; neutralize generic amber/brass chrome**; approve final swatch sheet in Phase 0 | Resolves faction-color collision without invalidating cards/site; designer sign-off needed on swatches. |
| **DV-11** | **Site sync timing and U-01** | Sync site hero/emblems/fonts in Phase 2, regenerate `cards.html` at reset cutover vs defer all site work | **Phase 2 hero/key-art/token sync; `cards.html` only via generator at reset cutover**; publish `CREDITS`/`THIRD_PARTY_NOTICES` now, pick repo license separately | Keeps generated-site CI green while making the public page match the new board. |

### 6.4 Assumptions used until the designer decides

- Primary visual direction is **The Charter Table**; neutral centerpiece is the five-socket Charter Seal; faction hexes stay as listed in §2.4.2 while neutral chrome is desaturated and `ember` is reserved.
- 1 v 1 is the only match layout built now; 3–6 player degradation is trim-only and deferred.
- Faction kits are full for 1 v 1 by default, with a Trim/Minimal fallback.
- Runtime plan is **2D+ with baked art**; no live 3D; all external inputs are CC0/OFL/CC-BY/MIT/ISC/Apache or offline GPL tools per §5.4; no non-commercial or paid dependencies.
- Shell art budget ~85–140 files / 10–20 MB download; card illustrations are out of scope for Phase 1–2.
- Existing interaction behavior, copy where tested, hidden-info handling, and rules-free UI boundary remain unchanged unless deliberately updated with tests.
- `site/cards.html` is regenerated by `tools/build_site_cards.py`; it is not hand-edited, and reset-alpha content syncing is a separate cutover task.

### 6.5 What this spike does not cover

- New gameplay rules, cards, keywords, counters, zones, or AI behavior (none are proposed here).
- Full card illustration art direction/commissioning/AI production (separate spike).
- Audio, music, voice, haptics, localization, or controller support.
- Multiplayer 3–6 seat arena layout, deckbuilder functionality, lobby implementation, campaign UI, or matchmaking infrastructure (future milestone scope).
- Site copy rewrite for reset alpha beyond visual styling; generated `cards.html` changes beyond regenerating through its generator.
- Legal advice on U-01; §5.4 is a license-hygiene plan to keep options open, not a license recommendation for the repository.

---

*End of visual spike 04. No repository files other than this report were modified.*
