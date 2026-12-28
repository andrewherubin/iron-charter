# Visual Spike 01 — Card Art & Visual Design

**Status:** Proposed visual design spike (report only). No existing repository files were modified.
**Audited revision:** `main` at `53f1722` (reset alpha build merged; `compiled/dev` holds 65 cards + 10 Leaders + 10 Doctrines, 13 keywords, 2 tokens, 5 factions).
**Classification:** Every art-direction, palette, frame, layout, prompt, and pipeline recommendation below is **Proposed** unless explicitly marked **Implementation choice**. Nothing here is Established. This document does not promote or alter any content, rule, or decision in `DECISIONS.md`.
**Scope:** Card illustration/art direction and card visual design in Godot 4.8, with the website card gallery as a secondary delivery surface. It is not a rules, balance, or content-design document.

> **Cutover note (important):** at `53f1722` the reset alpha pool lives in `data/generations/gen-01/compiled/dev/` as `experimental` content; the runtime "accepted" pool is still empty, `site/cards.html` and the live Arena defaults still render the legacy 56-card pool, and `card_presentation.gd` still carries legacy keyword names alongside the 13 reset keywords. This report targets the **reset alpha pool** (the thing about to be live), because retrofitting the visual system twice would waste the pass. Every art/manifest example uses reset IDs such as `gov_u_tax_assessor`, `ind_l_foreman_kessler`, and `und_d_long_ledger`.

---

## 0. Executive summary

**Verdict on today's cards:** the architecture is good, the look is a polished placeholder. Cards are custom-drawn dark rectangles with a faction tint, a faction emblem in a letterbox strip where art should be, a bright six-colour type ribbon, and tiny text. At board size the "art" is about 22 px tall; on the 322×454 hover card it is about 84 px tall. Nothing on the face tells you Line vs Specialist vs Elite, every card of a faction shares the same body, and the card back literally says "OPERATION" even on a deck or hand card. It reads as a well-organised admin dashboard, not a contested capital full of institutions, arcane machines, and multi-species crews.

**Recommendation in one line:** adopt **"Black-Plate Charter"** — a limited-ink lithograph/woodcut-print look with one luminous arcane accent plate, mounted in diegetic institutional frames (enamel, riveted steel, blueprint vellum, ledger cloth, torn poster stock), on a canonical **5:7 portrait card** that shares one layout across board, hand, command, zoom, pile and web.

### Top ten recommendations

1. **Art direction — Black-Plate Charter (Proposed).** Dense soot-black keyline + midtone plate + faction colour plate + one luminous "arcane plate". Three values, one glow, strong silhouette; readable at 64 px and still worth inspecting at 380 px. It is printmaking, not steampunk pastiche: no default brass goggles, top hats, or Victorian London. Full rationale in §2.
2. **Canonical card geometry (Proposed).** One 5:7 portrait face (`500×700` design units) replaces seven ad-hoc rectangles. Target sizes: board `108×151`, hand `100×140`, zoom `380×532`, command `108×151`, pile `40×56`, mini `36×50`. Art occupies the full upper **~58%** of the card (an 8:7 aperture), with the nameplate and cost rail overlaid on a top scrim — roughly 3× more visible art than today.
3. **Faction identity through materials and colour, not just hue (Proposed).** Government = blue enamel + brass + red wax; Military = field-olive canvas + parkerised steel + vermilion signal marks; Industry = soot plate + foundry ochre + aether-blue conduits; Commerce = verdigris ledger cloth + brass + burgundy ribbon; Underworld = plum-black poster stock + copper + gaslight gold. Each faction also gets a distinct pip *shape* so colour is never the only cue.
4. **Card type through frame architecture, not a rainbow ribbon (Proposed).** Unit = field plate; Infrastructure = plant/blueprint plate; Directive = dispatch/writ; Operation = sealed dossier with a latch (and a real card back); Leader = command portrait whose art breaks the inner frame; Doctrine = charter broadside sealed in an engraved border. Type icons and microcopy live on a neutral brass/ink plaque. This removes the current orange/red/yellow/blue/purple/teal ribbon competing with the five faction hues.
5. **Tier as physical rank, not gacha rarity (Proposed).** Line = single stamped rule; Specialist = one extra corner clasp / double keyline; Elite = engraved double plate with a narrow, slow brass sheen on hover/zoom; Leader = command crest and heavier frame. No rainbow foil, no random particle haze, no slot-machine energy.
6. **Keywords and states are stamps and tokens, not more coloured pills (Proposed).** 13 neutral engraved keyword glyphs + `Keyword N` on vellum/ink chips; compact faces show at most two chips and defer reminders to zoom. States move to a bottom status rail and overlays: commit/exert desaturates art and stamps it, pin lays a chain across the art, damage turns the P/T plate and marks the portrait, tokens are amber rivets. Text is never 6 px again.
7. **Illustration system and art pipeline (Proposed).** Build a real illustration for every card (85 pieces: 65 cards + 10 Leaders + 10 Doctrines; plus 2 tokens and 1 card back). Recommended pipeline: **designed vector/procedural fallback plates first**, then a **10-piece AI-assisted pilot** under one style lock, then a **45-piece Wave 1** (20 Leaders/Doctrines + 25 first-contact cards), then the remaining 40. Use permissive open-weight models locally (FLUX.1 schnell Apache-2.0 or an explicitly Apache-2.0 Qwen-Image checkpoint) or a human commission for hero pieces, with a provenance ledger and licence review. Free tooling and traps are detailed in §3.5–§3.6.
8. **Keep art out of rules content (Implementation choice).** Art lives in a separate presentation manifest keyed by `card_id` (`data/visual/gen-01/card_art.json`), not in compiled/content-hash definitions. It cannot affect replay hashes, AI, networking, or rules validation, and hidden cards never resolve an art lookup until revealed.
9. **Phase order (Proposed).** Phase 0 (high-impact code-only pass: tokens, new layout, procedural fallback plates, type icons, card back, status rail, fonts) delivers most of the "looks like a real game" jump before a single image is generated. Phase 1 wires the art manifest/loader and pilot. Phase 2 ships the art library + polish. Phase 3 defers animated/alt-art/3D gimmicks.
10. **Designer decisions needed first (§5.10):** confirm direction A vs B/C; approve font and palette tokens; approve AI-assisted-art policy and provenance requirements; choose the paid/human commission budget (if any); confirm card-size/panel-height changes can precede or ride with cutover; decide whether full rules revamp lands before art library completion.

---

## 1. Current card audit

### 1.1 How a card is rendered today

All in-match cards use `UiCardWidget` (`src/ui/card_widget.gd`), a single custom-drawn `Control`. `_draw()` paints everything with `StyleBoxFlat` and CanvasItem primitives: rounded frame, body panel, name plate, a letterbox "art" region, type ribbon, rules/chips, cost cluster, P/T badge, status badges, and a procedural card back. There is no art texture except `res://assets/icon.png` on the back, and no bundled display or UI font: card text uses `ThemeDB.fallback_font`. `UiCardPresentation` supplies pure presentation data (palette, status badges, cost parts, rules text); `UiCardDecor` draws ribbons and compact chips; `UiEmblem` draws five procedural faction marks. Rules logic stays in core and is not touched by any of this.

Arena scale comes from `_compute_ui_scale()` (`arena_view.gd:94-100`): base logical arena height is 648 px (`size.y / 648.0`, clamped `0.85..1.8`); the project is a 1280×720 viewport with `canvas_items` stretch and `expand` aspect (`project.godot`). Hover zoom is `330×462 × ui_scale` and follows the cursor (`arena_view.gd:131-132, 221-237`).

| Mode | Widget base size | Actual face rect (at scale 1) | Face aspect | What is actually shown |
| --- | --- | --- | --- | --- |
| `BATTLEFIELD` | 100×116 | 96×112 (98×114 on hover) | 0.86 | Name, ~22 px art-emblem strip, type ribbon, keyword chips or first ability name, P/T plaque, stacked status chips |
| `HAND` | 92×106 | 82×92 (86×94 on hover) | 0.89 | Same compact details; names/type labels truncate; no rules |
| `ZOOM` | 330×462 | 322×454 | 0.71 (≈5:7) | Name, ~84 px art-emblem strip, type ribbon, full rules (flavor **only** when rules are empty), P/T, status chips |
| `COMMAND` (Leader / Doctrine) | 96×110 | 92×106 | 0.87 | Same as compact; status badges are suppressed in COMMAND mode, so Doctrine "READY/USED" never appears on the face (only the section hint and playable rim indicate it) |
| `PILE` | 40×48 | 36×44 | 0.82 | Mini face: name band, art-emblem strip, P/T or truncated type label |
| `MINI` (set Operations / pile preview) | 34×46 | 30×42 | 0.71 | Card back only; "SET" label on the back |
| Drag preview wrapper | 92×124 | Widget draws its own `BATTLEFIELD` face inside | — | Reuses board-face layout |

Source anchors: base sizes and extents `card_widget.gd:87-109, 286-313`; face proportions `382-384`; drawing entry `251-277`; pile face `411-499`; card back `796-860`; rules fitting `654-703`; compact chips `card_type_decor.gd:142-216`.

**Current geometry in one line:** a card is mostly chrome. Name + type ribbon + gaps take roughly half the face; the "art window" is **20% of inner height on zoom and 22% on compact**, producing a 3.4:1–4.2:1 letterbox strip only 18–22 px tall on board/hand and ~84 px tall on zoom. `UiEmblem.draw_emblem` is centered in that strip, over a body-light fill and a 48%-height dark shade overlay. In other words, the current art slot is a faction icon plate, not an illustration window.

### 1.2 Colour, type and decoration as implemented

| Element | Current behaviour | Consequence |
| --- | --- | --- |
| Faction palette | `UiPresenter.faction_color`: Industry `#F29E59`, Military `#E67373`, Commerce `#F2D973`, Government `#8CC7F2`, Underworld `#B89EF2`, generic `#C7BDA3` | All five are high-lightness pastels of similar value; orange/red and yellow/orange sit close together, and color is the only pip distinction |
| Card body | `frame = #13151B`-ish; `body = accent.darkened(0.84)`; `body_light = accent.darkened(0.64)` (`card_presentation.gd:301-324`) | Every card in a faction has the same near-black tinted plate; faction colour is mostly visible at borders/pips, not as a designed material |
| Type ribbon | Six saturated full-width ribbons: Unit `#F09461`, Leader `#FFAD57`, Infrastructure `#73BFE0`, Directive `#F2D16B`, Operation `#AD8FE6`, Doctrine `#6BD1B8` (`card_presentation.gd:19-27`, `card_type_decor.gd:8-56`) | The ribbon is the loudest thing on the card and introduces six hues that fight the five faction hues (e.g. Commerce + Directive = yellow on yellow; Government + Directive = blue on yellow) |
| Typography | Godot fallback font everywhere; name ~10 px board / 9 px hand / 18 px zoom; type ribbon label ~8/7/13 px; P/T ~10/8/33 px; keyword chips ~7/6 px; status badges min 6 px; zoom rules start 11 px and can auto-shrink to 8 px (`card_widget.gd:531, 565-568, 676-683, 709, 746`; `card_type_decor.gd:26-29, 162`) | Long names truncate with "..." (`Combined Arm...` in `site/gameplay.png`); 6–8 px text is decorative, not readable; fallback font has no institutional character |
| Cost cluster | Generic circle + leftward row of coloured circular pips at the art window's top-right; zero generic still draws a "0" badge | Crowded on 82 px hand cards; generic "0" wastes the most precious corner; cost is visually detached from the name |
| Keywords on compact faces | `draw_compact_details` shows all keyword labels as tiny tinted chips in the rules box, wrapping to a second row if space allows; otherwise first ability name or type subtitle | Keywords are tiny and use the type colour, so they read as decoration; long keyword combos (e.g. two keywords) can wrap under P/T/status chips |
| Status badges | Stacked bottom-left text chips (`READY`, `COMMITTED`, `SUMMONING SICK`, `PINNED`, `+1/+1 xN`, `DMG n`, `ATTACKING Pn`, `BLOCKING`...) rendered at 6 px compact | Up to five tiny chips stack over the rules region; status is text-only, low contrast, and competes with keyword chips |
| Tier / set / rarity | Tier not shown on the card face at all; no set mark; no foil/treatment difference | The tier system (Line / Specialist / Elite / Leader) is invisible in play, and Elites do not feel special |
| Faction emblem | Procedural gear/shield/diamond/temple/eye in the art strip; also tiny in the player bar | Reads as generic iconography; the emblem is doing the job illustration should do |
| Card back | Dark rounded frame with amber corner slashes, `icon.png` centered, "IRON CHARTER" and **"OPERATION"** (or "SET" in MINI) | Placeholder copy is wrong for decks/hands/opponents; uses a detailed raster app icon as a card-back illustration |

### 1.3 What works (keep it)

- **Single, data-driven widget.** One `UiCardWidget` handles every mode, with options for selection/playability/drop/reveal. Adding a texture layer and a token table does not require a scene-tree rewrite.
- **Rules-free presentation helpers.** `card_presentation.gd`, `card_type_decor.gd`, `keyword_reminder.gd`, and `counter_badges.gd` only project view/definition fields; the UI never computes outcomes or legality. Keep this boundary intact.
- **Useful presentation state already exists.** `status_badges`, `power_toughness` (damage reduces displayed toughness; buff/nerf colouring), `cost_parts` (multi-faction pips), `token_profile`, and `UiCounterBadges` cover real reset mechanics. Art/frame work can consume these; it should not invent parallel state.
- **Hover zoom and tooltips.** Hover zoom gives full rules without cluttering the board, and the tooltip is generated from the same presentation helpers. The interaction model (hover for detail, click/drag for actions) is sound and should not change.
- **Keyword reminders from one registry.** `UiKeywordReminder` already loads `data/content/effect-vocabulary.json` and 13 launch keywords; new keyword chips/glyphs should hang off that same source rather than hard-coding names.
- **Custom CanvasItem drawing is a good fit for Godot 2D.** Frames, bevels, seals and rule lines stay crisp at any scale and avoid a huge pre-rendered spritesheet. Only illustration needs raster textures.
- **Reduced-motion / no-animation rules tests.** UI tests are scene-boundary smoke tests today; rules tests never depend on visuals. Keep new animation out of logic and deterministic tests.

### 1.4 What feels flat, placeholder, or actively bad

| Area | Problem | Why it matters |
| --- | --- | --- |
| Art absence | No illustration; the emblem is centered in a strip, shaded over, with no scene, character, place or action | Cards cannot be recognised by picture; no collectible pull; "cards with actual pictures" is the designer's explicit ask |
| Art window is letterboxed | 20–22% of height, 3.4:1–4.2:1; 18–22 px tall on board/hand | Even good illustrations cannot read in a strip, especially with name, cost, type and scrim stacked on or around it |
| Inconsistent aspect ratios | Hand 0.89, board 0.86, zoom 0.71, pile 0.82, mini 0.71; all layout is proportional to whatever rectangle is available | A card visually jumps shape between hand, board and hover; art crop, typography and P/T cannot be tuned once |
| Flat colour identity | Body is just faction color darkened 84%; all cards in a faction look the same; no paper, metal, enamel, blueprint or wear | Factions are supposed to be institutions with different materials, not five accent hex swaps |
| Competing type colours | Six bright ribbon hues plus five faction hues plus status/counter colours | Visual hierarchy is inverted: type ribbon shouts loudest, actual art/name/stats are quiet |
| Tiny text + truncation | 6–8 px statuses/chips; 8 px-minimum zoom rules; names ellipsized | Fails legibility at 720p and on the 1600×864 screenshot used on the website; long reset names (e.g. `Guildmaster Orla Vey`, `Arrears Adjudicator`) will truncate |
| No tier expression | Tier is only a tag on the website and data | Elite cards are mechanically stronger and limited to 8 per deck; players cannot see that on the table |
| Status presentation | Stacked text chips at 6 px, bottom-left | Noise where rules text lives on zoom; hard to scan board and tell ready/committed/pinned/damaged at a glance |
| Card back | Wrong "OPERATION" label on generic backs; app icon as art | Breaks the fiction and looks like a prototype |
| Board context | Arena chrome is flat dark panels with 1 px borders; card faces use the same value range | Nothing makes cards pop as objects; the whole match reads as spreadsheet UI |
| Reset disconnect | `site/cards.html` shows legacy cards and legacy keywords; UI keyword names still include legacy 15 | The public gallery does not yet sell the reset alpha pool |

### 1.5 Hard constraints any redesign must respect

| Constraint | Detail | Design/implementation consequence |
| --- | --- | --- |
| Rules-free UI | UI reads `PlayerView` + compiled definitions/content; never computes legality, costs, outcomes, triggers. (`ARCHITECTURE.md` §1, §8) | Card layout consumes fields already projected (`cost`, `type`, `keywords`, `power/toughness`, `damage`, badges, `tier`, `factions`). Art metadata is presentation-only; no card rules in art files or shaders |
| Engine / renderer | Godot 4.8 stable, typed GDScript; `GL Compatibility` renderer; 1280×720 base viewport, `canvas_items` stretch, aspect `expand`; arena UI scale `0.85..1.8` (`_compute_ui_scale` base 648) | Avoid compute shaders, SubViewports per card, 3D tilt/parallax, or huge always-resident textures. Test at 16:9 and ultrawide |
| Hidden information | Opponent hands, decks, face-down Operations and unrevealed cards must not show identity/art; hidden-information tests forbid leaks | Art lookup only for known/visible cards; face-down/unknown uses card back; no hover zoom that reveals identity; don't bake card names into public texture paths used by hidden UI |
| Modes and density | Board 9-unit Standard decks plus tokens; hand typically 5–10; 6-player readability is an architectural requirement; hover zoom must not swallow the board | Compact face must remain identifiable by **art + silhouette + cost + P/T** at ~100 px wide; no essential info only in hover zoom (name, cost, P/T, state must be on the compact face) |
| Layout budget | `arena_layout.gd`: side `SECTION_HEIGHT 152`, tier-2 strip 56, top bar 34, center bar 40, hand panel 114; 648 px logical height at 720p | A 5:7 card requires taller sections/hand panel. Estimate: `34 + 178 + 40 + 178 + 34 + 152 + 10 gaps = 626 px` — fits 648 with ~22 px slack; verify in-engine and keep `_ui_scale` clamp |
| Hover zoom | `ZOOM_SIZE` 330×462 at scale 1; cursor-following, 4 px margin, non-interactive | Larger 380×532 zoom still fits 720p; lazy-load high-res art on hover; keep zoom click-through and avoid covering the hovered card when possible |
| Site gallery | `site/cards.html` is a generated self-contained static page (`tools/build_site_cards.py`), filters/search; CI runs `--check`; currently still legacy pool and text-only cards | Site needs the same palette tokens, art assets, card layout (HTML/CSS recommended), alt text, lazy loading, no runtime server; generator must stay self-contained and deterministic |
| Licensing | Repo licence is undecided (U-01); dependencies must be free/no-cost | Prefer MIT/Apache-2.0/BSD/ISC/CC0/OFL; track CC-BY attribution and avoid NC/SA/copyleft assets in shipped files (§3.5) |

---

## 2. Visual identity and art direction

### 2.1 Design thesis and anti-goals

Iron Charter is not "a card game with steampunk gear on it." It is about **organisations competing to write the charter of a capital**: ministries, ledgers, factories, regiments and syndicates, in a world where magic is ordinary infrastructure and species are colleagues, crews and rivals rather than races. The visual identity should make three things legible before a player reads a word:

1. **Institution:** every card is an artefact issued by an organisation — a stamped plate, filed writ, factory plate, ledger leaf, field manual, or sealed dossier.
2. **Consequence:** something is happening in the picture — a tax is being assessed, a line is moving, a position is being fortified, a door is about to be kicked in.
3. **A city where magic is infrastructure:** rune-etched pistons, bound elementals, glowing ward-seals, living ledger-engines, constructs on the payroll. Magic is a second light source in the scene, not a rare sparkle.

**Explicit anti-goals (Proposed):**

- No generic steampunk (brass goggles, top hats, cogs glued to things, Victorian London pastiche).
- No generic high fantasy (heroic knights, glowing crystals, orcs vs humans, chosen-one poses).
- No neon cyberpunk / purple-blue SaaS gradients; the current lime-green playable glow is a warning sign.
- No real-world national, ideological, religious or military insignia; Military uses abstract ramparts/chevrons/signal shapes, never real flags or eagle-and-wreath analogues.
- No grimdark for its own sake (no piles of skulls, no gore); the tone is serious, political, occasionally wry — ledgers and cudgels, not misery.
- No species-coded factions; species are visible across all five institutions.
- No gacha-bait foiling, slot-machine particle buckets, or 3D tilt on gameplay cards. Tactility should feel like **well-made physical artefacts**, not a casino.

### 2.2 Three concrete style directions

| Direction | What it looks like | Strengths | Weaknesses / risks | Best use |
| --- | --- | --- | --- | --- |
| **A. Black-Plate Charter** *(Recommended)* | Limited-edition industrial lithograph / wood-engraving: dense soot keyline, one midtone plate, one faction colour plate, one luminous arcane plate; paper tooth and slight off-register halftone; bold silhouettes and poster clarity; frames as stamped institutional artefacts | Reads at 40–110 px; unmistakably its own thing; combines institutional print culture with magic and species; AI/hybrid consistency achievable with 3–4 flat plates + ink line; scales to web | Needs strong art direction to avoid looking drab or like "old-timey propaganda"; linework must be enforced; battle scenes can get busy if keyline discipline slips | Whole game: all cards, UI frames, card back, website, marketing |
| **B. Nocturne Oil / Aetheric Realism** | Lush chiaroscuro oil painting: soot-black environments pierced by arcane aether-blue, furnace orange and gaslight gold; painterly figures, machines and dragons; "AAA collectible" atmosphere | Highest immediate spectacle and collectible appeal; ideal for large Leader portraits and splash art; magic feels vast | Muddy at 100 px; expensive to generate consistently; AI drifts toward generic Magic-like fantasy painting; texture memory and review time higher; frames must be very simple to not fight the art | **Secondary layer only:** lighting model inside illustrations (dramatic single key light + arcane rim), and future alternate/collector art for 10 Leaders |
| **C. Bureau Noir / Diegetic Documents** | Cards are case files, permits, wanted notices, blueprint sheets, newspaper clippings, ticket stubs and stamped forms; art is a pasted engraving/photo, redaction bars, seals, coffee rings, filing holes | Extremely strong institutional theme; cheap, fast and consistent with vector/CSS; Directives, Doctrines and Infrastructure write themselves; great website | Alone, it becomes paperwork and loses emotional pull for Units, dragons and crews; "bureaucracy core" can feel cold; still needs illustration for characters | **Structural layer:** card types and frames; Directive/Operation/Doctrine composition language; sidebars and site chrome |

**Recommendation: A as the system, absorbing C's diegetic frame/document language and B's chiaroscuro lighting only inside pictures.** That gives one coherent identity: *Black-Plate Charter*. In practice:

- **Illustrations:** 2–4 ink plates, strong ink keyline, a single dramatic light source + one arcane/ember accent light, paper/plate grain, slight deliberate misregistration overlaid in post; no soft-focus digital airbrush.
- **Frames:** diegetic institutional materials (enamel, riveted iron, blueprint vellum, ledger cloth, torn poster stock) rendered cleanly and geometrically — not ornate Victorian filigree. The frame should look manufactured/stamped, with restrained 1.5–2 px keylines at 100 px width.
- **Copy/type:** condensed industrial-grotesque display (Barlow Condensed / IBM Plex Sans Condensed) + humanist sans body (Source Sans 3); smallcaps for type lines, no blackletter.
- **UI chrome:** recedes to soot/graphite/steel; action accent stays ember/amber (already the brand colour in the icon and site); faction colour arrives through cards and hairlines, not entire panels.

### 2.3 The "Black-Plate Charter" style guide

| Principle | Rule | Why |
| --- | --- | --- |
| Plate count | 1 black/soot keyline plate + 1 midtone (usually warm grey/vellum shadow or deep faction shadow) + 1 faction colour plate + **one** luminous magic/accent plate | Keeps every illustration legible as shape blocks at 100 px; enforces cohesion across 85 images |
| Line | Confident engraved/lithographic contour, 2–4 px at 1024×896 zoom scale (≈1–2 px at 512), thicker on silhouette edges, selective hatching only in shadow | Reads at small sizes; avoids thin-line web illustration that disappears on board cards |
| Value | Three clear values plus glow: light focal area (face, seal, flame, blade) against a dominant dark/mid field; no full-image low-contrast murk | Focal point must survive 22 px tall thumbnail; value contrast matters more than detail |
| Colour | Muted field colours (60% of image), one saturated faction colour (20–25%), one arcane/ember accent (10–15%); no rainbow casts; skin/wood/steel are desaturated warm/cool neutrals | Prevents "AI rainbow soup", makes factions readable at a glance, keeps magic special without being rare in the world |
| Light | One physical key light (furnace, gas lamp, window, flare, overcast) + optional arcane rim/fill from glyphs; arcane light is always tied to a drawn source | Magic is visible and causal; scenes feel staged rather than flash-lit |
| Texture | Subtle plate grain/paper tooth, halftone dots or dry-brush speckle in midtones; **never** over text wells or faces; clean edges on frames | Tactile print feel without hurting text readability or performance |
| Composition | One subject or tight group; 60–75% of frame area; clear silhouette against lighter/darker backdrop; action verb visible (counting, hauling, aiming, signing, marching, wiring); camera at human eye level except Infrastructure (low angle for scale) | Art must answer "what is this card doing?" across all types |
| Text in art | No readable generated lettering. Use abstract glyph marks, tally strokes, seals and signage shapes; any real title/type text is drawn by the UI/vector layer | AI text is unreliable; duplication with card text adds noise; accessibility needs crisp real text |
| Species | Humans, dwarves, elves, goblins, constructs, dragon-blooded/drakes, gargoyles appear as staff, crews, officers, clerks, brokers and citizens across all factions; proportions and silhouettes stay consistent (see §2.6) | Reflects the setting's multi-species institutions without species-locked factions |
| Suffix consistency | Every prompt ends with the same style lock and negative list; palette hexes come from faction table; type template comes from card type | Makes batch output look like one art programme rather than 85 artists |

### 2.4 Faction visual systems

Shared chassis tokens (Proposed; also useful as CSS variables and Godot constants):

| Token | Hex | Use |
| --- | --- | --- |
| Soot | `#0B0D11` | Deepest board/backdrop, keyline black, art darks |
| Graphite | `#161A21` | Card base, panel fill |
| Iron | `#2B323D` | Frame mid-metal, dividers |
| Steel | `#7D8A99` | Secondary metal, muted labels |
| Vellum | `#E9DEC6` | Paper text wells, light type, research notes |
| Parchment shadow | `#C8B89A` | Paper midtone |
| Brass | `#C89A4D` | Generic cost housing, charter hardware, tier clasps |
| Brass light | `#EBC77F` | Brass highlight / sheen |
| Ember | `#E3812F` | Brand/action accent, primary UI buttons, active phase |
| Ember light | `#FFB65F` | Hover/hot highlight |
| Ready jade | `#65B98C` | Ready/playable/positive state (less neon than current `#7FEB9E`) |
| Warning amber | `#E2A23D` | Buffs/caution/used-ish states |
| Danger crimson | `#D24B40` | Damage, lethal, destructive warnings |
| Ward frost | `#6DB8D6` | Ward/defensive state, informational |
| Pin violet | `#A27BD0` | Pinned/exiled/illicit state accents |

**Faction table (Proposed):**

| Faction | Primary palette (deep / mid / light) | Secondary & paper | Material / frame language | Place motifs | Lighting signature | Arcane plate (magic light) | Card treatment | Pip shape & emblem |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Government** — "Law made real" | Enamel blue `#11273F` / `#2E5B86` / `#7FB3DD` | Brass `#C89A4D`, wax red `#A6372F`, vellum `#E7DCC4` | Stamped blue enamel, brass rules, red wax seals, stamped vellum; double-ruled charter border | Ministries and chimneys, clock-tower hearts, iron gates, courtrooms lit by gas-arc, census rolls, stockades, charter-stones, tax barges, scales, columns | Cold clerestory/gas-arc top light, hard courtroom shadows, red wax only as a small warm accent | **Wardlight** `#C8ECF2`: geometric seal rings, legal glyphs, ward circles; magic as procedure made visible | Deep blue enamel frame, brass top rule & corner studs, vellum text well, wax-seal tier accent; Leader: bronze-and-enamel portrait; Doctrine: illuminated civic charter | Hexagonal blue enamel roundel with brass rim + column/charter-star glyph. Emblem: **Charter Gate** — pediment, three columns, wax-seal/star above |
| **Military** — "Organized force" | Field olive `#1E261F` / `#5A6A4E` / `#AEB89A` | Gunmetal `#3B434C`, signal vermilion `#C44A32`, khaki `#C9B98E` | Parkerised steel edges, olive canvas/webbing, worn field-manual pages, stamped serial plates; no polished gold | Banners and signal flags, drums, watch-fires, field manuals, muster rolls, drill yards, earthworks, signal towers, clockwork command cabinets, requisition crates; **abstract rampart/chevron sigils only** | Overcast field light, low smoke and muzzle flare; signal red/orange hard accent against olive-grey | **Signal-fire** `#FFE08A`: rune-cut drums/horns with visible resonance arcs, glowing command sigils, tracer-arc diagrams | Riveted gunmetal-olive frame, reinforced corners, canvas-textured text well, chevron rank notches; Leader: field portrait in weathered plate; Doctrine: field-manual broadside with diagram | Shield/chevron token in field olive with vermilion bar. Emblem: **Rampart Shield** — shield outline with three-step rampart and central chevron |
| **Industry** — "Productive conversion" | Furnace brown `#2C1A12` / `#D27A2E` / `#F3B45F` | Soot `#13161A`, steel `#6F7B87`, blueprint cyan `#86C7D9`, hazard chalk `#E9DEC6` | Riveted iron plate, copper/firebrick accents, pressure-gauge bezels, blueprint-vellum text well, chalk marks, brass serial tags | Smokestack forests, crane silhouettes, treadle wheels, assembly jigs, boilers, gear-tooth halos, pipes, gauges, rune-stamped serial plates, bound elementals, constructs at work | Furnace orange from below + cold aether-blue from conduits; embers in smoke; warm rim highlights on workers | **Aether-blue** `#6AD4F0`: glowing conduits, rune-etched pistons, bound elementals in glass/iron, speaking engines | Soot-iron face with rivets, ochre hazard/chalk rule, blueprint grid behind text well, gauge-bezel tier marks; Leader: grease-and-ember workshop portrait; Doctrine: technical plate/broadside | Hexagonal gear-tooth token with molten-orange center. Emblem: **Gear-Halo** — twelve-tooth gear ring around a keystone/ingot |
| **Commerce** — "Exchange and obligation" | Verdigris `#0E2928` / `#2F8A80` / `#7EC9BD` | Brass `#C89A4D`, burgundy `#7A2E3A`, ledger cream `#E8DCC2` | Engraved brass corners, teal ledger cloth/leather, burgundy ribbon, ruled ivory paper, counting-frame bars, wax seals | Counting houses, ledger-engines, clockwork clearing-houses, coin-scales, promissory notes, ribboned contracts, warehouse cranes, canal barges, toll gates, auction gavels, vault doors | Warm lamplight in dark panelled interiors, green banker-lamp pool, soft brass reflections, long shadows | **Gilt-verdant** `#9FE8B8`: living contract ink, luminous ledger lines binding debtor and creditor, glowing weights on coin-scales, awakened ledgers | Teal cloth-bound frame, brass corner protectors, ribbon bookmark/clasp, ledger-ruled cream text well; Leader: merchant-banker portrait with brass appointments; Doctrine: illuminated ledger page | Diamond/coin token in verdigris with brass rim and ledger-line notch. Emblem: **Charter Coin** — diamond/receivership seal with inner balance bars and small coin dot |
| **Underworld** — "Favors and leverage" | Plum-black `#1D1324` / `#7A3F78` / `#C39AD0` | Copper `#C57C49`, gaslight gold `#D8B45E`, soot `#0D0B10`, bone paper `#D9CDBB` | Torn poster stock, black wax seals, cheap copper rivets, greasy smoke-stained paper, knotted wire/cipher cuts, deckled or raggedly torn edge motif | Docklands and back rooms, wharf pilings, tallyhouse windows, lantern rows, masked couriers, cipher wire, hollow coins, black ledgers, pinned notices, long shadows in alleys | Single low gaslight/amber lamp, deep plum/black pools, rim-lit silhouettes, thin smoke veils | **Cipher-violet** `#C693FF`: glowing cipher marks, knotted-wire glyphs, hollow coins humming, animated ink on stolen ledgers | Plum-black poster frame with torn/deckled inner edge and copper staples, off-register ink, black wax seal; Leader: noir low-angle portrait; Doctrine: torn manifesto/broadsheet | Round plum token with copper rim and eye/hollow-coin cut-out. Emblem: **Hollow Eye** — open eye formed by tally strokes around a hollow coin |

**Why these choices:**

- **Pip shapes** are all distinct even in greyscale: Government hexagon, Military shield/chevron, Industry gear-hex, Commerce diamond, Underworld hollow circle/eye. Generic cost stays a brass octagon/rivet with a numeral. This fixes colour-only reliance and helps colour-blind players.
- **Brass appears in every faction but in different roles**: seal/wax/stamp for Government, only serial plates for Military, gauge bezels for Industry, coins/corners for Commerce, cheap wire/staples for Underworld. Brass does not mean "steampunk"; it means "infrastructure of records and value".
- **Warm vs cool balance:** Government and Commerce are cool/mid with warm small accents; Industry is hot orange vs cold blue; Military is low-saturation olive/steel with red signal; Underworld is dark low-key plum with amber. No two factions share a dominant hue or a lighting direction.
- **Different institutions, shared city:** Government and Commerce share civic architecture and paperwork but Government is stone/enamel/public and Commerce is cloth/brass/private. Military and Industry share steel but Military is weathered/issued and Industry is built/fiery. Underworld borrows discarded pieces of all four (torn notices, stolen ledgers, surplus copper) — it lives off the formal city.

### 2.5 Card types, tiers, keywords and faction identity inside the frame

**Type language (Proposed; frame architecture first, icon + microcopy second):**

| Type | Frame archetype | Art brief archetype | Bottom / stat treatment | Type icon (refine current) |
| --- | --- | --- | --- | --- |
| **Unit** | "Field Plate": clean chamfered rectangle, metal corners, standard text well | Character, crew, construct or beast in a concrete role/action; eye-level camera; single clear silhouette; environmental context behind | P/T plate bottom-right; keyword chips row; counters and statuses on rail | Diamond (four-point rivet) — keep but refine to a beveled lozenge |
| **Infrastructure** | "Plant / Blueprint Plate": heavy foundation bar, corner gussets, faint blueprint grid in text well, art slightly wider feel via low-angle establishing shot | Place or machine as the hero: facility, tower, engine, ledger-house, works; show scale with tiny workers/lamps/wagons; no single character portrait | No P/T; footer seal + tier notches; text well extends down | Square plinth with pediment/roof (keep current building icon, make it more architectural) |
| **Directive** | "Dispatch / Writs": art panel reads as a sealed poster/writ inset; top-right corner clipped or folded; one ruled order line; bigger text well | Document or propaganda vignette: a writ, notice, order, poster, blueprint or ledger entry being issued/enforced, with a clear action implication; bold central object + wax seal | No P/T; footer "ONE-SHOT" microcopy or order number; seal motif | Lightning/order bolt (keep but turn into a stamped arrow-bolt) |
| **Operation** | "Sealed Dossier": dark clasp border, tamper-evident seal motif, envelope/latch corner, face-down back is primary presentation | Hidden plan or trap: a place/object about to trigger something; camera slightly low or over-the-shoulder; tension and concealment; red-string/cipher line hints | No P/T; footer "TRAP" / "SET" only when face-up; UI adds a face-down `SET` badge separately | Downward triangle/dagger clasp (keep triangle, add latch notch) |
| **Leader** | "Command Portrait": tall 5:7, art breaks slightly past the inner top/side keyline (2–3 design units), heavier crest/command band, descends into a double-width name ribbon; larger P/T plaque | Waist-up / three-quarter portrait; leader in their seat of power with signature prop and faction architecture behind; face and hands readable; strong single key light | P/T plate bottom-right; command crest top-center or on name ribbon; tier is "Leader" by frame | Starburst/rosette (keep 10-point star but sharpen into an engraved command seal) |
| **Doctrine** | "Charter Broadside": single tall vellum/ledger/poster leaf inside an engraved border; top crest pendant; rules set like charter clauses; no P/T; persistent ornament band (wave/rune/lattice) down both sides | Manifesto, emblem or iconographic scene — not a character portrait. A central symbolic composition that can be understood as a poster: object/landscape/geometry that embodies the strategic idea | No P/T; "PERSISTENT" microcopy; bottom seal and doctrine title; READY/USED as UI stamp | Split tablet/banner (keep two-bar icon, refine to a tablet with seal) |
| **Token** | "Civic Slip": simplified neutral parchment/steel slip, no cost, lighter frame; small enough to read at `36×50` pile/mini and `100×140` hand | Citizen: ordinary city residents (multi-species, civilian clothes, tools, lanterns); Conscript: drilled levies with vermilion armband/chevron and a visible "must attack / no block" stance | P/T 1/1 always visible; `Citizen` or `Conscript`; capability flags as a corner icon + text on zoom | Neutral roundel (Citizen: circle with three-person/crowd mark; Conscript: triangle with forward chevrons) |

**Type identity rule:** a blind player should distinguish Unit / Infrastructure / Directive / Operation / Leader / Doctrine from silhouette + layout at arm's length, even in greyscale. Colour is a supporting cue only.

**Tier treatment (Line / Specialist / Elite / Leader) (Proposed):**

| Tier | Physical metaphor | On-face cue (visible at board size) | On hover/zoom | Foil/sheen |
| --- | --- | --- | --- | --- |
| **Line** (`tier_1`) | Standard-issue field plate | Single thin keyline; no clasp; 1 small rule notch | Tier label `LINE` in type line/tooltip | None |
| **Specialist** (`tier_2`) | Reinforced plate | One brass/steel corner clasp on the bottom-left of the name frame OR double keyline on one side; 2 notches | `SPECIALIST` microcopy + subtle engraved inner rule | None |
| **Elite** (`tier_3`) | Engraved double plate | Double keyline + both top corners have small metal clasps; 3 notches; tier mark on P/T plate corner | `ELITE` microcopy; slow narrow brass sheen crosses the frame/art | Restrained: static diagonal glint on frame at ~6–8% opacity; optional slow 4–6 s sweep when hovered/zoomed; **no rainbow** |
| **Leader** (`leader`) | Command charter | Distinct command frame, crest/rosette, wider name ribbon, art breaks inner frame top; P/T plate heavier | `LEADER` microcopy; command gold sheen | Subtle warm foil sheen on crest + frame, same mechanism as Elite; respects reduce-motion |

No rarity gem, no "rare=gold, epic=purple" hue logic, no random holo patterns. Tier is a *deckbuilding and prestige* signal; its visual treatment should feel like rank and material, not loot-box rarity.

**Keyword visual language (Proposed):**

- 13 ownerless keywords, so keyword chips are **neutral stamped tabs**, not faction-coloured: warm vellum/ink or dark steel with a 1 px brass keyline; keyword name + `N` in condensed semibold; glyph in ink/brass. Cross-faction cards therefore look natural in any faction frame.
- Custom 16×16/24×24 vector glyphs for each keyword (simple, one idea, readable at 12 px): Muster = three figure-dots under a raised banner; Assess = scroll with added coin/weight; Warrant = rolled writ with seal; Command = chevron/bugle knot; Vigil = shield with eye/arrow; Breakthrough = arrow piercing a line; Mobilize = gear with forward chevron; Assemble = bell/people ring; Refit = crossed wrench/swap arrows over a rivet; Collect = coin into ledger slot; Buyout = hand/contract swallow; Extort = hooked coin/dagger; Fallback = broken gear with sprout/people dots. Icons are symbolic, not literal clip-art.
- Compact face: maximum **two chips** (`Muster 2`, `Assess 1`) on one row under the type line; remaining keywords (never more than 2 approved in alpha per `FACTION_VISION_OVERVIEW`) fit; if data later allows 3, show `+N` overflow.
- Zoom: keyword line rendered as chips followed by generated reminder text (from `UiKeywordReminder`), full rules below. Keywords remain actual text in the rules text too, so search/tooltips/site stay consistent.
- Status/counter tokens use fixed semantic shapes: ready = jade dot; committed/exerted = grey horizontal bar/rotation stamp; summoning sick = frost hourglass/droplet; pinned = chain link; damage = red slash/crack; +1/+1 = brass rivet; attacking = vermilion arrow; blocking = frost shield; used Doctrine = "USED" stamp over greyed crest. Text labels appear on zoom/hover tooltip, not stacked as tiny chips.

### 2.6 Species and magic presence guidance

**Magic — "a second light, an ordinary utility":**

- Magic appears in every faction's art and machines: Government ward-seals and glyph-stamped charters; Military rune-drums, signal horns that bend sound, glowing command sigils; Industry aether conduits, bound elementals in boilers, speaking engines, rune-stamped serial plates; Commerce living contract ink, ledger-engines, coin-scales with luminous weights, debt-chains of light; Underworld cipher-wire, glowing marks, hollow coins, masks with faint glyphs.
- **Visual rule:** arcane light must come from a drawn source (glyph, wire, boiler, seal, coin, drum) and use the faction arcane hex. It is an accent plate, not a full-card blue glow. Magical creatures (drakes, elementals, constructs, gargoyles) are shown as colleagues, assets or hazards in the scene — not as rare "summoned" exceptions.
- Spell-like Directives/Operations still show the **institutional instrument** doing the magic: a signed writ that ignites, a ledger that writes itself, a signal flare that calls down fire. This keeps magic tied to the game's organisation theme.

**Species — "staff of every institution, never a faction flag":**

| Species | Consistent visual cues (Proposed) | Where they appear |
| --- | --- | --- |
| Humans | Base proportions; varied ages/builds, working clothes/uniforms rather than hero armour | Everywhere |
| Dwarves | Short, broad, strong hands/forearms; braided or cropped hair/beards; heavy aprons, tool belts, rivet goggles pushed up | Industry crews, Military sappers, Government public works, Commerce mint-wardens, Underworld forgers |
| Elves | Tall, narrow silhouettes, long limbs, sharply cut coats/robes; restrained jewellery; no generic "woodland" bows | Government jurists/record-keepers, Commerce old-charter brokers, Underworld fixers in borrowed uniforms |
| Goblins | Small, quick, large ears/noses, sharp teeth; layered workwear, satchels, abacuses, courier caps | Commerce clerks/couriers/tax-farmers, Underworld lookouts/runners, Industry line runners, Government inspectors |
| Constructs | Deliberately made: riveted iron/ceramic/brass bodies, visible hinge or rune-plate; varied forms (clerk-engines, herald-automata, porter frames, ledger-minders); treated as staff/citizens, not endless identical robots | Everywhere, especially Industry, Government, Commerce; silent labour and uncanny clerks |
| Dragon-blooded / drakes | Rare, large or distinctive: scaled skin, horns/crests, slit pupils; tailored coats/uniforms; not fire-breathing monsters on every street | Leaders (e.g. Guildmaster Orla Vey, Dockboss Sable options), couriers, heavy labour, one or two Elite Unit cards |
| Gargoyles / stone-folk | Porous stone texture, wings folded like cloaks, stillness broken by small motion | Government courthouse guardians, High Tribunal, old city infrastructure |
| Elementals | Bound inside machinery or visible as glowing sigils/plumes of aether-blue/ember; never generic floating blobs | Industry boilers, aether conduits, arcane machinery |

**Application notes:** each faction should visibly show 2–3 species across its 13 cards, with Leaders and key Units giving the clearest cues. Do not make every goblin a Commerce card or every construct an Industry card; Government's heralds and clerks, Underworld's ledger-minders and Industry's speaking engines are all constructs. This keeps species secondary to faction identity while making the setting feel populated.

### 2.7 Free visual tooling and asset sources (licence-aware)

This section is deliberately concrete about free options because the repo licence is not chosen yet (U-01) and a "free" tool often hides a paid tier, attribution term, or share-alike trap.

| Need | Recommended free option(s) | Licence / cost | How it integrates | Traps / notes |
| --- | --- | --- | --- | --- |
| Engine rendering, tweens, shaders | **Godot 4.8** built-in CanvasItem drawing, `Tween`, `ShaderMaterial`, `GradientTexture2D`, `FastNoiseLite` | MIT; no paid tier | Already the engine; no addon needed for card frames, sheen, lift, status overlays | Avoid paid asset-store addons and unmaintained UI kits; built-ins are sufficient |
| Display font | **Barlow Condensed** (SemiBold/Bold) and/or **IBM Plex Sans Condensed** | SIL OFL 1.1 (free, commercial use allowed); [Barlow](https://github.com/jpt/barlow), [IBM Plex](https://github.com/IBM/plex) | Bundle `.ttf`/variable font under `assets/fonts/`; load once into `UiTheme` and card renderer; web uses subset WOFF2 | Keep the OFL licence file; do not sell fonts; if a font has Reserved Font Names, do not redistribute modified copies under the reserved name |
| Body/rules font | **Source Sans 3** (or IBM Plex Sans) | SIL OFL 1.1; [Source Sans 3](https://github.com/adobe-fonts/source-sans) | Static Medium/Semibold for rules body; tabular numerals for costs/P/T if available | Check legibility at 12–14 px; subset for web but ship full licence text |
| Generic UI icons | **Lucide** (ISC) or **Material Symbols** (Apache-2.0) | ISC / Apache-2.0; free commercial use | Inline SVG on site; rasterised SVG or CanvasItem glyphs in Godot for small UI icons (filter, close, chevron) | Generic icons only — not for faction/keyword identity |
| Thematic icons (placeholder/reference) | **game-icons.net** (Lorc, Delapouite et al.) | **CC BY 3.0** — free commercial use **with attribution**; [game-icons.net](https://game-icons.net), [GitHub](https://github.com/game-icons/icons) | Use selectively for placeholder keyword/type glyphs while custom glyphs are drawn; credit in `docs/credits` and in-game credits | Attribution must name the author; do not resell icon packs as icons; CC BY is compatible with a commercial game if credited. Best long-term: draw your own 13 keyword + 6 type glyphs |
| Paper/grunge/blueprint textures | **ambientCG** and **Poly Haven** (CC0); or generate grain procedurally with `FastNoiseLite` | CC0 — no attribution required; [ambientCG](https://ambientcg.com), [Poly Haven](https://polyhaven.com) | Small 256–512 px tiling paper/grain overlays, or a single shader noise; avoid baking texture into 512 px art unless subtle | Avoid "free for non-commercial" texture packs and scraped Pinterest/Google Images; record source URL + licence in manifest even for CC0 |
| Vector authoring | **Inkscape** | GPL-3.0 (tool only; outputs are yours) | Draw emblems, seals, type icons, keyword glyphs, card-back ornaments; export SVG → Godot import at required scale | GPL applies to the tool, not your exported SVG; do not copy Inkscape UI/code into the project |
| Raster authoring / cleanup | **Krita** and/or **GIMP**; **Pillow** for scripting | Krita GPL-3.0, GIMP GPL-3.0, Pillow HPND (permissive) | Krita/GIMP for paint-over and corrections; Pillow in `tools/` for crop, palette check, WebP/PNG export, contact sheets | Pillow is already an easy Python dependency; no paid subscription |
| Image conversion/optimisation | **libwebp/cwebp** (BSD-3-Clause) and **oxipng** (MIT) | Permissive | Optional CLI helpers behind `tools/art_pipeline.py`; Pillow can write WebP directly | **pngquant** is GPL-3.0/commercial dual-licensed; skip unless repo licence is GPL-compatible. **Upscayl** app is AGPL-3.0 and depends on model licences; not required |
| AI generation runtime | **ComfyUI** (GPL-3.0) or **InvokeAI** Community Edition (Apache-2.0); **Krita AI Diffusion** plugin (GPL-3.0) with ComfyUI backend | Free software; licence covers the tool, not images you make | Local batch generation, inpainting, outpainting and paint-over from Krita; commit only prompts/workflows/art, never vendor tool code | **No-cost catch:** local generation needs a GPU with sufficient VRAM (~12–24 GB for full FLUX/Qwen, less with quantisation) and time. GPL/AGPL tools are fine used locally; do not link/copy their code into the game |
| AI base models | **FLUX.1 [schnell]** (Apache-2.0, 12B); **Qwen-Image / Qwen-Image-2512** explicitly under Apache-2.0 | Apache-2.0: commercial use allowed, no revenue cap; [FLUX.1 schnell](https://huggingface.co/black-forest-labs/FLUX.1-schnell), [Qwen-Image](https://github.com/QwenLM/Qwen-Image) | Pin exact checkpoint + hash + licence snapshot in provenance log; generate 4:3 or 8:7 at 1600×1400+ | **FLUX.1 [dev]/Kontext dev/Krea dev/fill/Redux and dev LoRAs are non-commercial weights** ([BFL licence](https://bfl.ai/legal/non-commercial-license-terms)) — avoid for a shippable pipeline. **Qwen-Image-2.1 is research-only**, despite the family name — use only an Apache-2.0-labelled checkpoint. SDXL/SD3.5 Community Licence is free under a revenue threshold but is not OSI open source and has use restrictions — acceptable only after review. Fine-tunes/LoRAs inherit base-model terms; check each |
| AI hosted/free tiers (exploration only) | Google AI Studio/Gemini free tier, Bing Image Creator, Adobe Firefly free credits, Canva free, Ideogram/Leonardo free credits, etc. | "Free" account tiers, not open source | Use only to explore compositions if at all; do not put outputs into shipped assets by default | Free tiers often reserve commercial-use terms, train on inputs, limit downloads/watermarks, or forbid standalone asset redistribution (e.g. Canva's free-content licence); terms change. Midjourney has no free tier. Do not rely on any hosted free tier in CI or asset production unless legal terms are checked and logged |
| Upscaling / post | Pillow Lanczos resize; optional **Real-ESRGAN** (BSD-3-Clause) | Free/permissive | Prefer generating at target resolution; use Lanczos for 512-tier downsample; Real-ESRGAN only for gentle 1.25–1.5× touch-ups, followed by grain/linework restore | AI upscalers smooth lithograph linework and invent detail; **waifu2x** MIT; **Upscayl** app AGPL-3.0 |
| 3D (optional/deferred) | **Blender** (GPL-3.0); CC0 asset libraries such as **Poly Haven**, **Kenney** | Free tools; CC0 assets | Optional bas-relief renders for card back/crests or marketing key art; not needed for 2D card faces | Sketchfab "free" downloads vary: CC0/CC-BY fine with credit; NC or "editorial" assets are not usable in a commercial game. Avoid 3D runtime cards for now |
| Site gallery JS/CSS | Native HTML/CSS/JS + `<dialog>`, `loading="lazy"`, View Transitions; optional **PhotoSwipe** (MIT) lightbox, **Splide** (MIT) carousel, **Lucide** (ISC) icons; **SVGO** (MIT) for SVG minifying | Permissive; no paid tier | Self-host small CSS/JS or inline in generated `cards.html`; no framework/build step needed | **Fancybox** is GPLv3-or-commercial — avoid while U-01 is open. **OpenMoji** is CC BY-SA 4.0 (share-alike) — avoid mixing into shipped assets. Some "free" carousels/lightboxes are non-commercial or require backlinks — check licence file |
| Visual/a11y testing | **Playwright** (Apache-2.0) + **pixelmatch** (ISC) + **axe-core** (MPL-2.0) | Permissive/weak copyleft tooling, test-only | Screenshot gallery at desktop/mobile; catch clipping/contrast; optional `axe-core` for semantics | Browsers bundled by Playwright have their own licences (open source); test tools are dev-only and not shipped |

**Licence-compatibility rules for U-01 (Proposed implementation policy):**

- **Ship-only permissive/attribution:** MIT, Apache-2.0, BSD-2/3, ISC, CC0, OFL, CC-BY 3.0/4.0 (with credits). MPL-2.0 (e.g. axe-core) is fine for dev tools, not needed in shipped assets.
- **No NC / no "free for non-commercial" / no unclear-source assets** in `assets/` or `site/`. Commercial release is the default assumption.
- **No GPL/AGPL code copied into `src/` or `site/`** while the repo licence is unknown. GPL tools (Krita, GIMP, Inkscape, Blender, ComfyUI) are used as standalone authoring tools; their outputs are not forced under GPL. Keep a `docs/credits.md` (future) and per-asset `license`, `source`, `author` fields in the art manifest.
- **AI provenance:** keep model name/version/hash, prompt, seed/job ID, tool/version, reference IDs, reviewer, date, and post-processing steps per approved art piece. Prefer human editing/overpainting so the compilation and final artwork contain protectable human authorship; do not prompt living artists by name, real-world logos, or copyrighted characters. AI outputs may not be copyrightable on their own in some jurisdictions; this is a business/legal decision for the designer, not legal advice.

---

---

## 3. Illustration system

### 3.1 What each card's picture should depict

Every card should answer three questions at a glance: **who/what is this**, **which institution**, and **what is happening**. The card type determines the *kind of subject*; the faction determines *where, with what materials, and under what light*.

| Card type | What the picture depicts | Camera / composition default | Must include | Avoid |
| --- | --- | --- | --- | --- |
| **Unit** | A character, tight crew, construct or creature doing its institutional job: assessor knocking with a writ, crew loading a press, sapper bracing a ram, construct hauling a beam, fixer counting a bribe | Eye-level or slight low angle; one dominant figure/group at 55–70% of frame; hands and signature prop clearly readable; environment behind establishes faction | Role prop (tool, writ, weapon, ledger, coin, signal horn), faction materials, at least one visible species cue, single dramatic key light | Generic hero pose with glowing weapon; face hidden under helmet; static portrait against blank gradient; floating symbols instead of a place |
| **Infrastructure** | A place or machine as protagonist: mill, bureau, counting house, signal relay, tribunal, ledger-engine, backroom, wire network | Low-angle establishing shot or wide cutaway; subject spans 50–70% of frame; tiny workers/lamps/wagons/citizens give scale; one strong silhouette | Architectural/machine identity readable at 64 px; faction colour plate in the structure; one arcane element working as infrastructure | Empty landscape; tiny building in the middle distance; diagram without a sense of place; unreadable forest of pipes |
| **Directive** | The instrument of policy in action: a notice, writ, order, poster, official order being enforced or about to land; can combine a bold object + consequence vignette | Object-centred / poster-like; central document or stamp at 35–55% frame; one implied action (hand pinning notice, gavel falling, seal cracking, line starting) | A readable **shape** of a document/order/seal; faction paper and ink materials; implication of the card's rule (not a literal rules diagram) | Literal text-heavy contract; generic scroll; swirl of pure energy with no institution; multiple competing scenes |
| **Operation** | A hidden plan, ambush, or trap about to spring: a quiet door, prepared ground, coded wire, a shadow with a lever | Slightly high or over-the-shoulder tension; negative space and a single point of focus; the "trigger" and the "threat" should both be discoverable on second look | An implied trigger (hand, wire, shadow, latch, turning key) and a place; concealed/violet-cipher or signal-gold accent as appropriate; dark, quiet mood | Gore; an action already resolved (explosion, corpse); generic hooded assassin cliché; anything that reveals the operation when face-down |
| **Leader** | A command portrait: the individual running the organisation, in their seat of power, with their instrument and faction architecture behind | Waist-up / three-quarter; figure fills 60–75% of frame; face around upper-middle third; body slightly angled, eyes to camera or just past it; low angle for authority without making them a superhero | Distinct silhouette, age/species/build, signature prop, faction palette and material, personal power detail (e.g. Aldous's bench/seal, Quill's two ledgers) | Crowns/thrones unless earned by the character; full-body tiny figure; mismatched lighting; real-world uniform cues; all ten Leaders sharing the same pose |
| **Doctrine** | A manifesto, emblem or iconographic scene — the strategic idea turned into a poster: a giant ledger forming a city, a formation that looks like a shield, a production quota dial over a factory gate, a web of streets as a living network | Poster/tarot-like, near-symmetrical or strong diagonal; one conceptual centrepiece (object/landscape/geometric emblem) at 55–75% of frame; no single hero portrait | A visual metaphor you could describe in one sentence; faction materials + arcane plate; space for a crest/seal below; symbolic, not a literal rule illustration | Random collage of icons; a character portrait (those are Leaders); unreadable diagram; actual card text baked into the art |
| **Token** | Citizens: ordinary city people at work/errands (cobbler, clerk, porter, lantern-lighter, urchin, construct); Conscripts: drilled levies with vermilion armbands/chevrons, pushed forward | Simple, low-detail portrait/waist-up or small group; big shape; neutral paper/steel frame; avoids heavy faction materials | Clear civilian vs. Conscript read at 36 px; multi-species population across the two tokens; distinct silhouette | Giving tokens faction uniforms; heroic leaders; clutter |

### 3.2 Composition, crop and safe-zone rules

**Art aperture:** the card's art window is **8:7 (1.143:1)**, full inner width, running from `y=3.5%` to `y=61.6%` of a `500×700` face (465×407 design units). It is always delivered pre-cropped to 8:7; the engine never runtime-crops different ratios.

**Output sizes (Proposed):**

| Tier | Size (8:7) | Format | Use |
| --- | --- | --- | --- |
| Master (source, not imported) | 1600×1400 or 2048×1792 | PNG RGB, 8-bit | Archive / crops / website hero / future alt sizes |
| Zoom (`large`) | 1024×896 | WebP (quality ~88–90) or imported PNG | Hover zoom, leader/doctrine command tiles, pile inspector, web large |
| Runtime (`small`) | 512×448 | WebP/PNG | Board, hand, command tiles, pile thumbnails, site grid |
| Site thumb (optional) | 320×280 | WebP q82 | Mobile grid / previews with lazy loading |

**Safe-zone rules (relative to the 8:7 art image, after crop):**

- **Top 30%** may be covered by the dark top scrim, cost rail, and name bar (cost rail y≈0–14%, name bar y≈16–30% of the art image); use it for sky/architecture/atmosphere, never eyes, faces, seals, signatures or key props.
- **Bottom 6%** may be touched by the type-band lip/vignette; keep feet/hands/key props slightly above it.
- **Left/right 7%** are crop/bleed tolerance; keep primary subject inside the central 86% width.
- **Primary focal point** (face, seal, main prop, engine core) should sit near **(54%, 58%)** of the art image, within the central safe rectangle `x 24–78%, y 34–88%`.
- **Leader portraits:** use the same 8:7 art pipeline, displayed in a slightly larger Leader aperture (480×420 units, `x=10..490, y=16..436`); the name sash overlays the lower art. Keep the face/eyes at `x 30–70%, y 36–66%` of the art image; shoulders/crest may approach the upper corners.
- **Readability test:** downscale to 64×56, apply a 1.5 px blur; the silhouette and focal light must still be identifiable. If the thumbnail is a grey-brown smear, the value design fails regardless of detail.
- **No generated text, borders, card frames, logos, UI badges, or watermarks** inside the art. The frame/type/cost/P/T are always engine-rendered.

**Crop guidance for image generators:** generate at **4:3** (e.g. 1600×1200) or directly 8:7 when the tool allows custom aspect; if generating 4:3, compose within the central 8:7 crop and trim the sides in post. Do not generate square and crop top/bottom (loses the aperture). If a tool only offers common ratios, 4:3 is the safest source ratio; 3:2 also works with side crop.

### 3.3 Art briefs for the alpha pool

Every one of the 85 illustrations needs a one-paragraph brief before generation/commissioning, stored under `data/visual/gen-01/art_briefs.yaml` (Proposed). The 20 command-zone pieces and 15 representative cards below define the tone for the rest.

#### 10 Leader portraits (highest priority; these sell the game)

| ID | Leader | Proposed portrait brief |
| --- | --- | --- |
| `gov_l_magistrate_aldous` | Magistrate Aldous | Gaunt, severe human or elven magistrate in a high-backed blue-enamel courtroom chair; one hand on a brass scale, the other on a stamped writ; red wax seal and law books on the bench; gas-arc light through tall windows throws pillar shadows behind; a faint cyan Wardlight ring on the floor. A judge-administrator, not a king. |
| `gov_l_master_of_works` | Master of Works | Broad, practical dwarven or human engineer-official in a brass-buttoned blue coat, rolled municipal plans under one arm, standing on a civic scaffold; behind, a half-built arch/tower and a gas-arc crane with a construct and crew hauling stone; cold daylight on the plans, cyan survey glyphs floating over the blueprint. |
| `mil_l_marshal_vane` | Marshal Vane | Weathered human or elven commander in an olive field coat and gorget on a rain-slick rampart; a signal horn/baton in hand, a golden signal flare rising behind his shoulder and warming his face; disciplined silent ranks and watch-fires below; practical, unroyal, no real-world insignia. |
| `mil_l_intendant_harrow` | Intendant Harrow | Sharp-eyed quartermaster-officer (goblin or human) at a canvas field desk; one hand on a ledger, the other on a brass command baton; sealed crates, a clockwork command cabinet and a rune-cut field horn behind; signal-gold resonance rings on the horn; overcast key light. |
| `ind_l_foreman_kessler` | Foreman Kessler | Solid, soot-smudged human or dwarven foreman on a foundry catwalk, one hand on the rail, a heavy rivet-wrench across one shoulder; furnace orange from below lights his jaw while an aether-blue rune-lit boiler glows behind; a bell, crane hook and tiny crew below. |
| `ind_l_director_maren_holt` | Director Maren Holt | Composed middle-aged human or elven director in a tailored soot-grey coat with brass drafting tools; standing before a wall of blueprint vellum with a half-built clockwork leviathan frame behind; aether-blue schematic lines paint her hands and glasses; warm office lamp one side, cold blueprint glow the other. |
| `com_l_sera_quill` | Bailiff Sera Quill | Sharp, unsmiling human or elven bailiff in a teal coat with brass buttons, holding two ledgers (one burgundy, one black), one finger marking a line; green banker's lamp on a desk with a brass coin-scale and wax seal; a debtor's silhouette through the counting-house glass behind. |
| `com_l_guildmaster_orla_vey` | Guildmaster Orla Vey | Imposing dragon-blooded or dwarven matriarch in teal brocade with a brass chain of office, seated at the head of a clearing-house table; one hand flattening a stamped charter, the other on a brass counting frame; ledger-engine drums and guild banners behind; warm lamp on brass, cool green window light; clerks waiting at the edge. |
| `und_l_broker_vex` | Broker Vex | Lean, amused goblin or human fixer in a plum coat, half-turned in a dockside doorway, holding a hollow copper coin up between two fingers; violet cipher marks on knuckles and a knotted wire glow faintly; fog, masts, lanterns and one watching silhouette behind; single amber gas lamp. |
| `und_l_dockboss_sable` | Dockboss Sable | Broad, calm human or construct dock boss with a copper-capped cane, standing before a warehouse manifest board hung with black-wax-sealed tallies; a line of dockworkers, urchins and a lantern row behind; low amber lamp, a violet cipher glow on the cane, no readable text. |

#### 10 Doctrine broadsides

| ID | Doctrine | Proposed iconographic brief |
| --- | --- | --- |
| `gov_d_civic_ledger` | Civic Ledger | A monumental open ledger the size of a courthouse front: ruled lines become city steps and blocks, brass portico columns rise from the spine, a red wax seal sits like a rising sun over the page; tiny clerks and citizens climb the columns of figures; a cyan Wardlight circle binds the composition. |
| `gov_d_schedule_of_fines` | Schedule of Fines | A wall-sized grid of columns and tally strokes stamped in blue-black ink, each row ending in a red wax seal; foreground brass scales where coin-weights turn into tiny pinioned figures; harsh gas-arc light rakes the grid, one cyan glyph highlights a single fateful row. |
| `mil_d_field_discipline` | Field Discipline | Seen from above, a formation of multi-species soldiers and levies kneeling/standing in precise ranks so their bodies form one great rampart/chevron; a rune-cut drum and signal banner at the centre; dust and canvas; a signal-gold ring pulses from the drum across the ranks. |
| `mil_d_officer_cadre` | Officer Cadre | Three officers of different species around a field table and clockwork command cabinet inside a canvas tent; batons and a signal horn glow signal-gold, thin lines linking them to formations waiting on a muster field beyond the open flap; overcast light, olive/steel palette. |
| `ind_d_output_quota` | Output Quota | A colossal brass-and-iron quota dial over a factory gate, its needle pressing into a red-ochre arc; workers, a construct and a steam wagon pass beneath; stacked crates form a skyline behind; furnace orange key light and aether-blue runner-lines feeding the gauge. |
| `ind_d_artificer_guilds` | Artificer Guilds | Inside a guildhall workshop, a huge gear-tooth halo frames a workbench where dwarf, goblin and human hands pass a glowing aether-blue core between a gauntlet and a half-built construct; crossed hammer and drafting compass on the wall, blueprint sheets, embers. |
| `com_d_compound_ledger` | Compound Ledger | An infinite ledger ribbon spirals upward like a tower staircase around a counting-house dome; each turn adds a brass coin and a small glowing gilt-green glyph; a tiny clerk-construct adds interest with a quill in the foreground; teal cloth, cream paper, brass, luminous green ink. |
| `com_d_creditors_docket` | Creditors' Docket | A long brass docket rail of sealed files recedes into a vaulted counting house, stern creditors seated along a bench like a jury with glowing ledgers; a brass auction bell/gavel at centre; burgundy curtains and teal shadows, warm lamp pools, gilt-green contract lines. |
| `und_d_street_network` | Street Network | An overhead oblique map of the dockside district rendered as real wet rooftops, wharf pilings and lantern rows; violet cipher-nodes connect a safehouse, a wharf, a backroom and a watch-box along thin copper threads; tiny couriers move between nodes; plum night, amber gaslight pools. |
| `und_d_long_ledger` | The Long Ledger | A black ledger ribbon unrolls from a shadowed ledger-minder construct and winds through rooftops and alleys like a living road; every tally mark along it glows violet like a half-closed eye; at the far end a debtor's door is marked in copper; amber gaslight pools below, no text. |

#### 15 representative card briefs (cover all types and factions)

| ID | Card | Proposed illustration |
| --- | --- | --- |
| `gov_u_tax_assessor` | Tax Assessor | A thin goblin or human assessor in a blue coat with a brass satchel knocks at a shabby door, a stamped notice in hand; two wary citizens wait behind on the step as the two Citizens the card musters; cold daylight, a red wax seal and one faint cyan glyph on the notice. |
| `gov_i_assessment_bureau` | Assessment Bureau | Night window of a municipal office: a clerk-construct behind a brass grille stamps a ledger while sealed notices pile up; gas-arc lamp, blue enamel plaque and red wax, shadows of waiting citizens on the frosted glass. |
| `gov_x_notice_of_assessment` | Notice of Assessment | A single cream notice pinned to a blue door with a red wax seal, edge curling; a brass column-shaped knocker beside it and a citizen's hand still raised in the foreground; cold gaslight rakes the paper, tally strokes stand in for writing. |
| `mil_u_siege_bombard` | Siege Bombard | A massive wheeled bombard dug into an earthwork, a mixed-species crew loading a rune-banded shell; spade and mud, olive steel and a signal-gold rune ring at the muzzle, a red signal flare streaking the overcast sky; low camera for scale. |
| `mil_i_signal_relay` | Signal Relay | A steel lattice tower with mirrored semaphore arms and hanging rune-cut drums on a ridge above camp; signal-gold pulses arc toward distant flag stations; dusk, watch-fires, cold smoke, tiny soldiers for scale. |
| `mil_o_killing_ground` | Killing Ground | A quiet crossroad between shuttered storehouses seen from a slight height: loose planks hide firing steps, a taut wire glints, empty crates offer cover, one hanging lantern swings amber light across the lane; no enemy visible, only the certainty of a trap. |
| `ind_u_cogwork_leviathan` | Cogwork Leviathan | A colossus of a walking engine strides along a factory rail, furnace chest glowing orange, aether-blue rune joints hissing; tiny crew on gantry platforms tighten plates; smokestacks and cranes behind; low angle, strong silhouette. |
| `ind_i_treadle_mill` | Treadle Mill | Interior of a great mill: workers and a construct walk a wide treadle wheel driving a shaft of rune-lit pistons; a fresh brass counter/ingot rests on the anvil in the foreground; furnace rim light, aether-blue glow on the pistons, blueprint pinned to a post. |
| `ind_x_pressure_release` | Pressure Release | A riveted boiler vents a roaring jet of white-orange steam at a monstrous piston; a worker in apron and goggles yanks the release chain, coat whipping; a gauge needle spikes into the red; one aether-blue rune glows on the valve wheel. |
| `com_u_principal_receiver` | Principal Receiver | A composed, tall banker-bailiff (human or dragon-blooded) in a teal coat with brass epaulettes presses one hand on a wax-sealed ledger and extends a ring of keys with the other; behind, a vaulted counting house with burgundy curtains and a debtor's silhouette; a gilt-green ledger line glows between them. |
| `com_i_counting_house` | Counting House | A teal-and-brass counting hall: clerks and a construct work abacuses and ledger drums under arched green-grey windows; on the foreground counter, a stack of coins sits beside a citizen's work roster; warm lamp pools, ledger-engine wheels turning. |
| `com_x_receivership_order` | Receivership Order | A sealed court order on a burgundy table, brass gavel resting across it; the wax seal cracks open and releases a thread of gilt-green light that coils around a collapsing coin-scale; a bailiff's silhouette fills the dark doorway behind; object-centred poster framing. |
| `und_u_lantern_row_recruiter` | Lantern Row Recruiter | A fast-talking goblin or human recruiter in a plum coat with brass tally tags stands on a wet dockside corner under a row of amber lanterns, sweeping an arm toward two wide-eyed citizens/urchins beside a handcart; fog, a violet cipher mark on the doorframe, two followers made visible. |
| `und_i_cipher_wire` | Cipher Wire | Copper wire strung between wet rooftop timbers and a dock crane, knotted with glowing violet cipher marks; a shadowed listener with a brass earpiece crouches at one junction while a small lantern-lit window glows below; night, amber pools, plum-black sky. |
| `und_o_quiet_knock` | Quiet Knock | Close, tense view of a black door in a plum-dark corridor: a gloved hand raised with a copper coin held ready against the wood; amber light leaks from under the door, a violet glyph glows at the peephole and a shadow moves behind it; minimal and poster-like. |

### 3.4 Art production options compared

| Option | Realistic cost | Time for 85 pieces | Consistency / quality | Legal / provenance | Verdict |
| --- | --- | --- | --- | --- | --- |
| **Pure AI generation** (local or hosted) | Software free locally if you own a capable GPU; hosted free tiers cost $0 but with terms/limits; electricity/time | Days–weeks for generation + 1–3 weeks curation/cleanup | High variance; needs style lock, palette cleanup, review and often paint-over; strong for environments/machines, weaker for consistent faces/species | Depends entirely on model licence + provider ToS; AI-only outputs may lack copyright protection; storefront AI disclosure may apply; must log provenance | Good bulk engine, not a turnkey art department; ship only after curation and with provenance |
| **Commissioned / hand-drawn** | Paid (not a dependency; optional budget). Typical illustration commissions are budget-dependent; get quotes. A 10-Leader + card-back/frame package is the highest-value human spend | Weeks–months for 85; 2–6 weeks for 10–15 hero pieces | Highest intentional quality/consistency when one art director and style guide are used; strongest copyright story | Clear contractual licence/assignment; human authorship | Best for identity-defining pieces if budget exists; too slow/costly for all 85 before alpha freeze |
| **Stock / asset packs** | Free–paid | Immediate | Generic fantasy/steampunk stock will not match institutions, species, magic and reset cards | Licence varies; many prohibit redistribution inside a game or are NC | **Reject for subjects.** Only CC0 texture/paper sets are worth using |
| **Hybrid procedural / vector / iconographic** | Free (Inkscape + Godot CanvasItem + Pillow) | Hours–days | Crisp, perfectly on-brand for emblems, frames, type/keyword glyphs, seals, card backs, instruction diagrams, Directives/Doctrines; less emotional for characters | Clean (own work; fonts/icons need licence notes) | **Required foundation.** Use as final fallback for every card and as final styling layer over/around generated art |
| **Human art direction + AI plates + vector/UI layer** *(Recommended)* | Free tooling + optional commissioning of 10 Leaders/back/frames; GPU/time | Days for Phase 0–1; several weeks for full 85 with review | Best effort/quality/consistency trade-off; human-authored frames/finishing give a distinct identity and protectable design | Manageable: permissive base model + logged prompts/edits + human overlays; no NC assets | **Adopt** |

### 3.5 Recommended pipeline and workflow

**Pipeline principle:** *vector/UI craft carries identity; illustration carries story.* Frames, type, pips, glyphs, seals, emblems and fallback plates are original vector/CanvasItem assets. Raster illustrations are generated or commissioned **inside** that system, then cropped, colour-checked and approved.

#### Stage 0 — Style lock (before generating anything)

1. Produce three **style-frame proofs** with the same subject (e.g. `com_u_principal_receiver`) using the Black-Plate prompt stack: one clean lithograph, one drier woodcut/ink, one slightly more painterly. Put them in a single review sheet next to current cards at board/zoom size.
2. Designer picks one. Freeze it as reference sheet(s): 1 per faction (`assets/card_art/gen-01/style_refs/<faction>_ref.webp`) plus one overall sheet showing line weight, paper grain, palette swatches, native species cues, and "do/don't" examples.
3. Store the prompt blocks and negative prompt in `data/visual/gen-01/style_prompts.yaml`; version as `black-plate-charter-v1`. Every production prompt references a fixed version string.

#### Stage 1 — Briefs

- Write one brief per card: `subject`, `action`, `setting`, `species`, `props`, `must_include`, `avoid`, `focal`, `alt` text. Start from the card's rules text and flavor: the art should illustrate the *fantasy of the mechanic* (Muster = followers arrive; Assess = a notice/summons; Buyout = one ledger absorbs another; Fallback = the crew scatters and leaves successors) without drawing icons of rules.
- Check names/flavor for specificity (e.g. `The Long Ledger`, `Cinder Row Reckoner`, `Rum...` — all alpha cards have strong nouns; use them).
- Mark sensitive items: no real-world flags/insignia, no gore, no glorified self-harm, no recognizable copyrighted characters, no living artist names in prompts.

#### Stage 2 — Generate / illustrate

- **AI route (bulk):** generate with local **ComfyUI** (GPL-3.0 tool) or **InvokeAI** (Apache-2.0) using a permissive base model (FLUX.1 schnell Apache-2.0, or an Apache-2.0 Qwen-Image checkpoint); use **Krita AI Diffusion** (GPL-3.0) + Krita for paint-over and inpainting. 4–6 candidate images per card; keep seeds/IDs.
  - If using a hosted free-tier generator, verify current ToS explicitly permits commercial use and does not require attribution or prohibit game-asset use, and log provider/model/date. Otherwise use it only for mood exploration.
- **Commission route (hero):** send the same brief, style guide, palette hex table and crop template as a single package. Commission Leaders, card back, card frames/emblems or full set depending on budget. Keep contracts explicit about exclusive commercial rights and AI-training clauses.
- **Hybrid (recommended for Directives/Doctrines):** generate a textured background/central image, then composite clean vector seals, paper edges, glyph stamps and frames via Inkscape/Godot or post-process in Pillow. This is faster to make consistent and gives a human-authored layer.

#### Stage 3 — Post-process (must be reproducible)

1. Crop to 8:7 with focal point at ~(0.54, 0.58); never cut hands/faces/seals.
2. Neutralise stray colours toward the faction palette (Pillow or Krita): clamp magenta/green outliers, keep warm/cool neutrals, keep one faction plate + one arcane plate.
3. Optional consistent grain/paper tooth overlay at low opacity (3–8%) on midtones only; keep faces clean.
4. Remove any accidental text/letters/watermarks; patch with Krita or clone; if text is integral (directives), replace with abstract tally/glyph strokes.
5. Export master (PNG), zoom 1024×896 and runtime 512×448 (WebP); inspect at 100%, 50%, 64×56 thumbnail, and under the actual name/cost scrim with the Godot card frame.
6. Record output hash + provenance.

#### Stage 4 — Review gate (two signatures: art/design + engineering)

Per piece, pass/fail checklist:

- [ ] Reads as the card at 64×56 and at board size with scrim/name/cost overlay.
- [ ] Faction palette/material immediately identifiable; only one luminous arcane accent.
- [ ] Subject fits type brief and card mechanic/flavor; no unintended text/logo/real-world insignia.
- [ ] Species depiction respectful and consistent with style guide; hands/faces clean on zoom.
- [ ] No critical detail in the top 22% or outer 7% crop zones.
- [ ] File specs correct (8:7, RGB, sizes, <250 KB zoom / <90 KB small WebP target, no alpha fringing).
- [ ] Provenance complete (tool/model/prompt/seed/editor/licence/reviewer/date).
- [ ] Alt text written (screen reader, site gallery).

Statuses in manifest: `briefed → generated → reviewed → approved` (plus `deprecated`). Only `approved` art ships in a "full art" build; entries without approved art use the procedural fallback plate, which is designed to look intentional, not broken.

#### Provenance, licensing and store risk

- Keep `data/visual/gen-01/provenance.jsonl` (or inline manifest records): `card_id`, `art_version`, `date`, `generator`, `tool_version`, `model_id`, `model_hash`, `license_snapshot_url`, `prompt_id`, `seed`, `reference_ids`, `post_processing`, `human_editor`, `reviewer`, `source_url` (if any stock/CC0 texture), `license`. No local machine paths, no secrets.
- **No-cost/legal traps to avoid:** FLUX.1 dev/ Kontext dev/ Krea dev weights (non-commercial); Qwen-Image-2.1 (research licence); SDXL/SD3.5 community licences with threshold/restrictions (review); free hosted tiers that train on inputs or forbid commercial/standalone use; Canva/Freepik-style "free" assets with attribution or non-standalone terms; stock "free for non-commercial" packs; fan art or prompts naming living artists/studios; real-world flags/uniforms/trademarks.
- **AI and copyright:** purely machine-generated images may not be protected by copyright in some jurisdictions. The human-authored frame system, type, layout, emblems, editing and curation are the protectable identity. Prefer significant human editing/overpaint for Leaders and key art; avoid claiming AI outputs are human-made. Check Steam/itch.io current AI disclosure rules before store submission; note them in `DECISIONS.md` when a pipeline is chosen (not now).
- **U-01 licence choice:** do not embed GPL/AGPL tool code or shaders in `src/` or `site/`. Fonts/icons in `assets/` need their licence files shipped or credited (`docs/credits` + in-game credits). Keep an asset-level `license` field even for CC0.
- **Attribution ledger (Proposed):** a future `docs/credits.md` listing: fonts (OFL), icons/glyphs (project-owned or CC-BY authors), textures (CC0 source optional), AI tools/models (provenance link), commissioned artists. Include short credits in the game's About screen and site footer.

### 3.6 Prompt system and example templates

#### Global style suffix (append to every prompt)

```text
STYLE LOCK — "Black-Plate Charter" v1:
limited-edition industrial lithograph and wood-engraving, dense soot-black ink keyline,
one flat midtone plate, one limited faction colour plate, one small luminous arcane accent plate,
confident slightly rough engraved contours, selective hatching in shadows,
visible fine paper tooth and subtle halftone grain, off-register print charm,
clear three-value composition, strong readable silhouette, one physical key light plus one arcane rim light,
muted field colours with one saturated faction accent, no text, no lettering, no border, no card frame.
```

```text
NEGATIVE:
text, letters, typography, watermark, signature, logo, card frame, border, magic circle template,
photorealistic 3D render, glossy digital painting, anime, chibi, cute mascot, neon cyberpunk,
steampunk cosplay, brass goggles on everyone, top hat, Victorian street urchin cliché,
real-world national flags, real-world military insignia, modern firearms, copyrighted character,
gore, extra fingers, deformed hands, blurry mush, low-contrast grey mud, cluttered collage,
multiple unrelated scenes, blown-out highlights, lens flare.
```

#### Faction style blocks (reusable `{FACTION_STYLE}`)

| Faction | Style block |
| --- | --- |
| **Government** | `GOVERNMENT — Law made real: official blue enamel (#2E5B86) and brass (#C89A4D) with red wax (#A6372F) on warm vellum; gas-arc and cold clerestory light, hard courtroom shadows; cyan-white Wardlight (#C8ECF2) geometric seal rings and legal glyphs as the only magic light; motifs: ministry chimneys, clock towers, iron gates, charter stones, writs, columns and scales; institutional, orderly, imposing, never royal or religious.` |
| **Military** | `MILITARY — Organized force: field olive (#5A6A4E) canvas and parkerized gunmetal (#3B434C) with khaki and small vermilion signal marks (#C44A32); overcast field light, smoke, low watch-fires; pale signal-gold (#FFE08A) resonance rings from rune-cut drums and horns as the only magic light; motifs: ramparts, signal towers, earthworks, banners with abstract rampart/chevron sigils, mixed-species ranks; pragmatic, disciplined, no real-world national or ideological symbols.` |
| **Industry** | `INDUSTRY — Productive conversion: soot-black iron and firebrick with foundry ochre/molten orange (#D27A2E) and blueprint cyan (#86C7D9); furnace glow from below, sparks and smoke; cold aether-blue (#6AD4F0) rune-lit conduits, bound elementals and speaking engines as the only magic light; motifs: smokestack forests, cranes, gears, pressure gauges, treadle wheels, blueprint grids, chalk marks, constructs at work; loud, warm, ingenious, relentless.` |
| **Commerce** | `COMMERCE — Exchange and obligation: verdigris teal (#2F8A80) ledger cloth and dark wood with brass (#C89A4D), burgundy (#7A2E3A) ribbon and cream ledger paper; warm banker's-lamp pools and cool green-grey window light; glowing gilt-green (#9FE8B8) contract ink, ledger lines and coin-scale weights as the only magic light; motifs: counting houses, ledger-engines, coin-scales, sealed contracts, vaults, warehouse cranes, canal barges; prosperous, precise, quietly coercive.` |
| **Underworld** | `UNDERWORLD — Favors and leverage: plum-black (#1D1324) night, torn poster paper, cheap copper (#C57C49) and amber gaslight gold (#D8B45E); single low gas lamp, wet cobbles, smoke pools and rim-lit silhouettes; violet cipher (#C693FF) glyphs on knotted wire, hollow coins and stolen ledgers as the only magic light; motifs: wharves, lantern rows, tallyhouses, masks, black wax seals, cipher marks, long shadows; street-level, intimate, tense, never ethnic or exoticised.` |

#### Card-type templates (reusable `{TYPE_TEMPLATE}`)

| Type | Template block |
| --- | --- |
| **Unit** | `UNIT ILLUSTRATION: a character/crew/construct of the faction doing a concrete institutional job, eye-level camera, one dominant figure or tight group occupying 55–70% of the frame, role prop and hands clearly readable, faction environment behind, one physical key light, clear silhouette.` |
| **Infrastructure** | `INFRASTRUCTURE ILLUSTRATION: the place or machine is the protagonist, low-angle establishing shot of a structure or arcane engine spanning 50–70% of the frame, tiny workers and lamps for scale, strong architectural silhouette, one working magical element integrated into the machinery.` |
| **Directive** | `DIRECTIVE ILLUSTRATION: poster-like object-centred vignette of an official instrument in action — a stamped writ, notice, sealed order or propaganda broadside at the centre with its immediate consequence implied; bold shape of paper, seal and wax; abstract tally strokes only, no readable text.` |
| **Operation** | `OPERATION ILLUSTRATION: quiet, tense trap or hidden plan about to trigger — a place with one concealed mechanism, wire, latch or waiting silhouette; slightly high or over-the-shoulder view, strong negative space, amber or signal light pools, no gore, no visible text.` |
| **Leader** | `LEADER PORTRAIT: waist-up/three-quarter command portrait, figure occupying 60–75% of the frame, face near upper-middle third, signature prop and seat of office, faction architecture and power detail behind, dramatic single key light with a small arcane rim light, completely distinct silhouette and pose.` |
| **Doctrine** | `DOCTRINE BROADSIDE: symbolic poster/tarot composition with one conceptual centrepiece — object, structure or landscape embodying the strategic idea — near-symmetrical or strong diagonal, no single hero portrait, spaces for seal/crest, poster clarity, ink plates and one arcane plate.` |

#### Fully composed examples (style + faction + type + subject)

```text
[1 · Government Unit] Tax Assessor
A thin goblin tax assessor in a blue enamel-buttoned coat with a brass satchel knocks at a shabby
apartment door, pressing a stamped cream notice into the owner's hand; two wary citizens wait behind
on the stair landing. Blue enamel, brass, red wax, vellum; cold gas-arc stairwell light and one
cyan-white ward glyph on the notice; soot keyline, flat midtone, blue and ochre plates, small cyan glow.
UNIT ILLUSTRATION: eye-level, figure group 65% of frame, clear silhouette.
STYLE LOCK — Black-Plate Charter v1 ... (global suffix) -- NEGATIVE: ... (global negative)
```

```text
[2 · Government Directive] Notice of Assessment
A single cream vellum notice pinned to a blue-enamel door with a red wax seal, corner curling; a brass
column-shaped knocker beside it and a citizen's hand still raised in the foreground. Gaslight rakes the
paper, abstract tally strokes and a red stamp stand in for writing, one cyan seal-glyph faintly glows.
DIRECTIVE ILLUSTRATION: object-centred poster vignette, document fills 45% of frame, bold shape, no readable text.
STYLE LOCK — Black-Plate Charter v1 ... -- NEGATIVE: ...
```

```text
[3 · Military Unit] Siege Bombard
A massive wheeled siege bombard dug into an earthwork, a mixed-species crew of dwarf, human and goblin
loading a rune-banded shell; mud, sandbags, olive canvas and parkerized steel; a signal-gold rune ring
glows at the muzzle while a red signal flare climbs the overcast sky. Low camera, weapon and crew 70% of frame.
UNIT ILLUSTRATION ... STYLE LOCK — Black-Plate Charter v1 ... -- NEGATIVE: ...
```

```text
[4 · Military Operation] Killing Ground
A quiet, empty-looking crossroad between shuttered storehouses, seen from a slight height at dusk:
loose planks conceal firing steps, a taut wire glints between crates, one hanging lantern swings amber
light across the lane. No enemy is visible, only the certainty of a prepared trap; olive, gunmetal and
ochre plates, a faint signal-gold arc from a hidden position.
OPERATION ILLUSTRATION: tense trap before it springs, negative space, no gore.
STYLE LOCK — Black-Plate Charter v1 ... -- NEGATIVE: ...
```

```text
[5 · Military Leader] Marshal Vane
Waist-up portrait of a weathered human commander in an olive field coat and gorget on a rain-slick
rampart, a rune-cut signal horn in one hand; a pale-gold signal flare rises behind his shoulder and
warms one side of his face, while cold overcast rain light cools the other. Disciplined ranks and a
watch-fire below, a banner with an abstract rampart sigil.
LEADER PORTRAIT ... STYLE LOCK — Black-Plate Charter v1 ... -- NEGATIVE: ...
```

```text
[6 · Industry Unit] Cogwork Leviathan
A colossal walking engine strides along a factory rail, furnace chest glowing orange through iron ribs,
aether-blue rune joints hissing; tiny crew on gantry platforms tighten plates with long wrenches;
smokestack forest and crane silhouettes behind under heavy smoke.
UNIT ILLUSTRATION: low angle, silhouette-first, machine fills 75% of frame.
STYLE LOCK — Black-Plate Charter v1 ... -- NEGATIVE: ...
```

```text
[7 · Industry Infrastructure] Treadle Mill
Inside a vast soot-iron mill, workers and a construct walk a wide wooden treadle wheel that drives a
shaft of aether-blue rune-lit pistons; a fresh brass counter-ingot rests on an anvil in the foreground;
blueprint grid pinned to a post, furnace rim light from a doorway, embers and steam.
INFRASTRUCTURE ILLUSTRATION: machine and workers, low wide angle, 65% of frame.
STYLE LOCK — Black-Plate Charter v1 ... -- NEGATIVE: ...
```

```text
[8 · Industry Doctrine] Artificer Guilds
Inside a guildhall workshop, a colossal gear-tooth halo frames a workbench where dwarf, goblin and
human hands pass a glowing aether-blue elemental core from a rune-etched gauntlet toward a half-finished
construct; crossed hammer and drafting compass on the wall, blueprint sheets, sparks, teal-blue and
ochre plates on soot black.
DOCTRINE BROADSIDE: symbolic poster composition, central workbench, near-symmetrical, no hero portrait.
STYLE LOCK — Black-Plate Charter v1 ... -- NEGATIVE: ...
```

```text
[9 · Commerce Unit] Principal Receiver
A tall, composed banker-bailiff in a teal coat with brass epaulettes (dragon-blooded or human) presses
one hand on a wax-sealed ledger and extends a ring of keys with the other; behind, a vaulted counting
house with burgundy curtains and a debtor's silhouette; a glowing gilt-green ledger line runs between
the book and the debtor. Warm lamp on brass, cool green window light.
UNIT ILLUSTRATION ... STYLE LOCK — Black-Plate Charter v1 ... -- NEGATIVE: ...
```

```text
[10 · Commerce Directive] Receivership Order
A sealed court order lies on a burgundy-cloth table, a brass gavel across it; the red wax seal cracks
and releases threads of gilt-green light that coil around a collapsing coin-scale; a bailiff silhouette
fills the dark counting-house doorway behind. Bold document-and-scale shape, teal, brass and warm lamp light.
DIRECTIVE ILLUSTRATION: object-centred poster vignette, no readable text.
STYLE LOCK — Black-Plate Charter v1 ... -- NEGATIVE: ...
```

```text
[11 · Underworld Unit] Lantern Row Recruiter
A fast-talking goblin recruiter in a patched plum coat with two brass tally tags leans on a dockside
corner under a row of amber lanterns, sweeping an arm toward two wide-eyed citizens/urchins beside a
handcart; wet cobbles, fog, masts, a violet cipher mark on the doorframe. Single gas lamp key, deep plum night.
UNIT ILLUSTRATION ... STYLE LOCK — Black-Plate Charter v1 ... -- NEGATIVE: ...
```

```text
[12 · Underworld Doctrine] Street Network
Oblique overhead view of a dockside district as real wet rooftops, wharf pilings and lantern rows;
violet cipher glyphs connect a safehouse, a wharf, a backroom and a watch-box with thin copper wire,
tiny couriers moving along the threads; plum-black night, amber gaslight pools, torn-paper edges.
DOCTRINE BROADSIDE: symbolic map-poster, centrepiece spans 70% of frame, no text, no legend labels.
STYLE LOCK — Black-Plate Charter v1 ... -- NEGATIVE: ...
```

**Prompt operating rules:** keep style lock text identical; vary only the subject block and faction/type block; always run the negative; prefer 4:3 or 8:7; keep any LoRA/style reference fixed by hash; do not name real artists, studios, franchises, or "in the style of Magic: The Gathering". Negative prompts and model behaviour change with model version — pin versions.

### 3.7 Naming, metadata, and manifest scheme

**Asset naming (keyed by card/entity ID from compiled definitions):**

```text
assets/card_art/gen-01/
  art/<card_id>_512.webp          # 512×448 runtime
  art/<card_id>_1024.webp         # 1024×896 zoom/inspector
  backs/card_back_512.webp        # + _256 for pile/mini
  tokens/<token_id>_512.webp      # citizen_token, conscript_token
  style_refs/<faction>_ref.webp
  style_refs/_master_ref.webp
data/visual/gen-01/
  card_art.json                   # manifest (art paths, alt, focal, licence, status)
  art_briefs.yaml                 # per-card creative briefs
  style_prompts.yaml              # versioned style/faction/type prompt blocks
  provenance.jsonl                # one line per generated/edited master
art-source/                       # .gdignore — NOT imported by Godot
  gen-01/masters/<card_id>_v###.png
  gen-01/prompts/<card_id>_v###.md
  gen-01/review/                  # contact sheets (git-ignored or docs if requested)
```

**Manifest shape (example; keys are compiled definition IDs, so they match cards, Leaders, Doctrines and tokens):**

```json
{
  "schema": 1,
  "generation": "gen-01",
  "style": "black-plate-charter-v1",
  "aperture": {"aspect": "8:7", "focal_default": [0.54, 0.58]},
  "entries": {
    "ind_u_cogwork_leviathan": {
      "entity_id": "ind_u_cogwork_leviathan",
      "entity_kind": "card",
      "factions": ["industry"],
      "art": {
        "small": "res://assets/card_art/gen-01/art/ind_u_cogwork_leviathan_512.webp",
        "large": "res://assets/card_art/gen-01/art/ind_u_cogwork_leviathan_1024.webp"
      },
      "size": {"small": [512, 448], "large": [1024, 896]},
      "focal": [0.54, 0.58],
      "alt": "A towering cogwork leviathan strides along a foundry rail, furnace chest glowing, tiny crew tightening plates as aether-blue runes glow at its joints.",
      "status": "approved",
      "revision": 2,
      "brief_id": "ind_u_cogwork_leviathan",
      "title": "Cogwork Leviathan",
      "source": "ai-assisted",
      "provenance_ref": "provenance.jsonl#ind_u_cogwork_leviathan@v2",
      "license": "project-owned; AI-assisted, see provenance"
    }
  }
}
```

Notes:

- `status`: `placeholder` (no art expected; procedural fallback is used), `approved`, or `deprecated`. Missing entries are treated as placeholder. Do **not** put unapproved/draft art in shipped manifests; keep drafts in `art-source`.
- `factions` order matters for future dual-faction cards (primary first); not used in mono alpha except validation.
- `alt` is required for approved art (site accessibility + tooltip/tofu audit). `focal` is for web/CSS `object-position` and future crop tools; engine art is pre-cropped 8:7.
- For Leaders/Doctrines/tokens use the same manifest with `entity_kind` ∈ `card | leader | doctrine | token`; IDs remain exact compiled IDs (`ind_l_foreman_kessler`, `gov_d_civic_ledger`, `citizen_token`).
- **Why not in card JSON definitions?** Adding art paths to content definitions would change compiled content, `content_hash`, golden replay headers and cross-language schema tests for zero rules benefit. Keeping it in `data/visual/` respects ARCHITECTURE's "rules exist once" and "thin presentation"; a validation tool cross-checks IDs against `compiled/dev` (later `compiled/runtime`).

---

## 4. Card frame and UI visual redesign

### 4.1 Design principles and reading hierarchy

1. **Art earns the top half.** Illustration is the recognition layer; frames are thin, dark, and quiet until you zoom in. The card should look like a lit artefact on a dark table, not a dashboard tile.
2. **Fixed 5:7 canvas, one layout engine.** Every context draws the same face at a different scale; board/hand/command simply suppress rules text and some secondary details. No more seven aspect ratios.
3. **Essential information never lives only in zoom.** Board face must expose name, cost, type by shape/icon, P/T or non-unit marker, and state. Keywords and full rules are secondary and available on hover zoom.
4. **Faction = material + palette; type = frame architecture + glyph; tier = hardware; state = overlay/token.** Each dimension gets its own visual channel so they do not fight.
5. **Print sharp, not glossy.** Frames are geometric/engraved/plated; motion is restrained; text wells are high-contrast and free of texture/noise. Foil is a material hint, not a light show.
6. **Rules-free by construction.** Frames consume presentation helpers only (`cost_parts`, `power_toughness`, `status_badges`, `keyword_labels`, `token_profile`, `card_palette`, tier/type from definition). The renderer never reads core state or computes game effects.

### 4.2 Canonical card face, anchors, and dimensions

**Design space:** `500 × 700` units, 5:7 portrait. All anchors below are in those units unless noted; at runtime multiply by `face_width / 500`.

```
┌──────────────────────────────────────────────┐  0
│  [◆ G] [pip][pip][pip]            [tier ●●○] │  top rail (y 22–82)
│ ┌──art aperture x 16–484, y 22–431.5 ──────┐ │
│ │       ART (8:7, 468×409.5 units)         │ │
│ │   focal zone ~ (269, 260)                │ │
│ │  ┌────────────────────────────────────┐  │ │  name bar y 88–146
│ │  │ NAME  (condensed semibold, 1 line) │  │ │
│ │  └────────────────────────────────────┘  │ │
│ │     bottom scrim fades at y≈431.5        │ │
│ └───────────────────────────────────────────┘ │
│  ▸ Type icon  UNIT · FACTION        LINE ●   │  type band y 431.5–487.5
│ ┌─ text well x 26–474, y 496–622/664 ───────┐ │
│ │ [Muster 2] [Assess 1]                     │ │  keyword chips (compact)
│ │ Rules / ability summary / full rules      │ │  dark inkwell or vellum
│ └───────────────────────────────────────────┘ │
│  [faction seal]                    ┌───────┐  │  footer / P/T y 626–684
│                                    │ 4/5   │  │
└────────────────────────────────────┴───────┴──┘  700
```

| Component | Anchor / geometry (500×700 units) | Compact face (board/hand/command) | Full face (zoom / web / inspector) |
| --- | --- | --- | --- |
| Outer frame | Face bounds; outer keyline 2.5–3 units; corners chamfered per type (not big rounded rectangles); safe margin 10–16 units | Same | Same |
| Art aperture | `x=16..484, y=22..431.5` → **468×409.5 = 8:7**; full-bleed inside thin 2-unit keyline with metal corner tabs; top 118 units covered by gradient scrim (`#080B10` 84% → 0%) | Draws `_512` texture; top scrim + name/cost overlay | Draws `_1024` texture; same scrim |
| Cost rail | Generic coin Ø56 at `(26, 24)` if `generic > 0`; faction pips Ø44 after it with 8-unit gap, top-aligned y=30; zero generic is omitted; pip order: primary faction first, then others (future duals) | Cost numeral 8 px board / 7.5 px hand; generic coin 12 px, pip 9.5 px; all have dark halo backing | Numeral 26 px; generic coin 45 px, pip 36 px |
| Top-right marks | Tier hardware (1–3 brass lozenges or Leader crest) at `x=430..476, y=26..56`; optional tiny faction glyph watermark | 3 tier lozenges ~7 units; no text | Same + `LINE/SPECIALIST/ELITE/LEADER` microcopy in type band |
| Name bar | `x=24..476, y=88..146`, height 58 units; dark ink ribbon over art with 1 px brass/steel hairlines top & bottom; text left at x=40, vertically centred | 8.5–9.5 px condensed semibold (hand 8–9 px); one line, auto-fit; no ellipsis unless truly impossible; condensed font makes reset names fit | 30–32 px condensed semibold (auto-shrink to 24 px) |
| Type band | `x=26..474, y=431.5..487.5` (56 units); not a full bright ribbon: hairline rule top/bottom, 30-unit type icon at x=30, type microcopy left, tier/faction microcopy right | 7 px letterspaced caps (hand 6.5 px); type icon 7 px; **frame silhouette already encodes type** | 12 px letterspaced caps; type icon 13 px; tier word visible |
| Text well | `x=26..474`; Units `y=496..622`; non-units `y=496..664`; 1.5-unit keyline + inset 14 units padding; Units/Infra/Op/Leader use dark inkwell (`#0E1218` at 90% + faction tint); **Directive/Doctrine use vellum (`#E9DEC6`) with ink text (`#17130E`)**; Token uses neutral paper slip | Keyword chips (max 2, one row) + at most one short ability-name line; no rules, no flavor; chips 7.5 px board / 7 px hand (icon optional at compact) | Keyword chips 13 px + generated reminders; rules 14 px body (auto-shrink floor 12 px, line-height 1.35); flavor 12.5 px italic when space remains after rules; max 2–3 flavor lines |
| P/T plaque | `x=348..474, y=626..684` (126×58 units), chamfered plate; metal bezel; white numerals base, jade buffed, amber damaged, crimson lethal; damage shows remaining toughness via existing helper | 10 px bold (hand 9 px); damage shows remaining toughness (a printed 4/5 with 1 damage reads `4/4`, not `4/5`) | 30 px bold; adds small `DMG n` and `PRINTED p/t` microcopy if damaged/buffed |
| Faction seal | Embossed 44-unit mark in footer at `(30, 640)`; 5–6% opacity watermark in text well bottom-left (only when it doesn't overlap text; omit if rules fill) | Visible; no watermark | Visible + watermark |
| Footer microcopy | Small tier/set code at `(410, 668)` right-aligned when not a Unit; hidden under P/T for Units | Hidden on compact except non-unit tier pips | Tiny `GEN-01 · <tier>` or collector code |
| Flavor | Not part of the art window; placed below rules on zoom if room | Hidden | Italic, quoted or attribution-style; **shown alongside rules when space allows** (fixes current "only if no rules" behaviour) |

**Resulting target sizes (Proposed; 1 design unit = face width / 500):**

| Context | Face size | Scale | Notes |
| --- | --- | --- | --- |
| Board / Command | **108×151** | 0.216 | Current board is 96×112 drawn; sections need +~25 px height (target `SECTION_HEIGHT ~176–180`) |
| Hand | **100×140** | 0.20 | Current hand face is 82×92; hand panel rises from 114 to ~152–156; 10 cards = 1000 px + gaps fits 1280 width |
| Hover zoom | **400×560** | 0.80 | Fits 1280×720 with 4 px margin; at 1080p (`ui_scale≈1.55`) becomes 620×868, still fits 1080p; current zoom 330×462 |
| Pile tile thumbnail | **40×56** | 0.08 | Card back or readable micro-face; title/count text beside it unchanged |
| Mini (set Operation preview) | **36×50** | 0.072 | Back only; UI "SET" tab overlay |
| Pile inspector grid | **144×202** | 0.288 | Thumbnails; selecting opens detail at 240×336 or zoom 400×560 |
| Website gallery | **260–300×364–420** | — | HTML/CSS face with live text, art image, zoom dialog at 400×560 |

**Layout budget check (Proposed estimate):** at 720p base logical arena height 648 px: two player bars `34×2 = 68` + centre bar `40` + hand panel `154` + two side areas `178×2 = 356` + five 2 px gaps `10` = **628 px**, leaving ~20 px slack. At taller windows `_ui_scale` scales everything up; `clamp(0.85..1.8)` remains. Confirm in-engine with 1280×720, 1366×768, 1920×1080, 2560×1080, 3840×2160. If a 9-unit board with a 6-card hand feels tight at 720p, reduce board card to 104×146 (scale 0.208) before shrinking text below thresholds.

### 4.3 Component design and type-specific frames

#### Cost, name, type line and P/T

- **Cost cluster:** no flat coloured circles. Generic cost is a dark iron/brass octagonal rivet with a warm ivory numeral. Faction pips are small stamped tokens with distinct silhouettes and glyphs: Government hexagon, Military shield, Industry gear-hex, Commerce diamond, Underworld hollow coin. They sit on a subtle dark halo/scrim over the art top-left — they no longer collide with the name or require the art window to be pushed down. Omit a zero generic token; "0 generic" is not information a player needs. If data ever has >3 pips, pips shrink 15% and stay one row up to 6; beyond that a compact `×N` fallback (not expected in alpha).
- **Name bar:** dark ink ribbon crossing the lower top of the art, 58 units tall. Condensed semibold, light vellum (`#F4ECDD`), 1 px warm highlight; small tier hardware at top-right above it. No giant rounded corners; ends cut at slight chamfer (8 units) or straight with brass end-caps on Specialist+. Use title case, not ALL CAPS, for name readability.
- **Type band:** sits directly under the art on a neutral dark strip or frame ledge. Left: type icon (engraved brass/steel). Then `UNIT`, `INFRASTRUCTURE`, `DIRECTIVE`, `OPERATION`, `LEADER`, `DOCTRINE`, `TOKEN`, then `· FACTION` on zoom; right: tier word (zoom) / tier lozenges (compact). Type microcopy is intentionally quiet; the silhouette does the work.
- **P/T plaque:** chamfered hex/plate in dark steel with brass bezel; numerals use tabular condensed bold. Use existing `UiCardPresentation.power_toughness` and `pt_color`: white base, jade buffed, amber damaged, crimson lethal. Damaged cards show the **remaining** toughness (existing `text`, e.g. `4/5` → `4/3`) plus a crimson damage slash mark on the plaque/art corner; the original/printed value can appear as microcopy on zoom. No separate damage badges in the status stack.

#### Type frames (same 5:7 canvas, distinct architecture)

| Type | Frame silhouette / hardware | Text well | Special art treatment | Compact/zoom signature |
| --- | --- | --- | --- | --- |
| **Unit — Field Plate** | Chamfered top corners (18 units), square bottom; 2.75-unit steel keyline; two rivets at name-bar ends; no corner clasp on Line | Dark inkwell, faction-tinted 4% and keyline | Standard 8:7 aperture; thin steel inner bezel; corner tabs | Diamond type glyph; P/T plate; keyword chips |
| **Infrastructure — Plant Plate** | Triangular gusset braces (28 units) at bottom corners; 8-unit foundation bar under art; heavier keyline; industrial hazard notch at top-right of frame instead of sparkle | Dark blueprint well: faint 12-unit blueprint grid (5% opacity), small corner registration mark; can extend to y=664 | Art keyline reads like a porthole/blueprint plate: 2-unit inner rule with corner ticks; low-angle art | Plinth/building glyph; no P/T; footer tier pips and seal |
| **Directive — Dispatch** | Top-right corner cut 45° (26 units); folded-corner shadow; 1.5-unit double rule; red wax seal motif near the type band (faction seal in wax tones) | **Vellum paper well** (`#E9DEC6`, ink text) with fine ledger/rule lines; deckled edge optional | Art panel is a "dispatch inset": 4-unit inner paper margin, slight top-corner fold shadow; consistent 8:7 art | Bolt/order glyph; no P/T; seal near bottom-left; "ONE-SHOT" microcopy |
| **Operation — Sealed Dossier** | Small chamfers top-left/bottom-right (12 units); dark clasp tabs on left edge + bottom; thin brass wire/clasp at top-right; darker overall value | Dark inkwell with a faint carbon-copy/dossier line; copy terse | Art shown in a recessed evidence-window: same 8:7 aperture, with a 10-unit inner steel rim drawn over the art edge (frame overlay, not a crop) | Triangle/clasp glyph; no P/T; face-down shows card back + UI `SET` latch |
| **Leader — Command Portrait** | Outer trim 10 units; heavy crest at top centre (rosette) overlapping frame; art aperture enlarged to `x=10..490, y=16..436` (480×420, still 8:7); name bar sits as a command sash over lower art at `y=398..456`; type band `y=466..502`; art "breaks" inner keyline at top corners by 3 units | Dark inkwell `y=510..624`; keywords; P/T `y=626..684` | Portrait framed by a subtle engraved arch/keystone line behind the head (not a heavy oval); art breathes to the edges | Starburst/command glyph; crest; P/T plate; `LEADER` microcopy; warm sheen on crest |
| **Doctrine — Charter Broadside** | Engraved charter border: double rule + 6-unit lattice/rune ornament band down left/right edges; top crest pendant; no cost rail; faction seal occupies top-left instead of cost | **Vellum well** from `y=496..664` with dark ink text, ruled charter lines; clause-like indent | Art 8:7 with a 10-unit inset like an illuminated plate: `x=26..474, y=22..414` (448×392) | Split-tablet glyph; no P/T; READY/USED state; footer seal |
| **Token — Civic Slip** | Simplified neutral stock: warm vellum or cool steel slip, thin brass rule, chamfered top corners; no cost, no tier hardware, no keyword chip row unless granted | Neutral slip text area: `CITIZEN` / `CONSCRIPT`; zoom shows rule text | Art aperture `y=20..410`; simpler framing | Roundel glyph; 1/1 P/T; Conscript gets vermilion diagonal band/capability icons |

#### Tier hardware details (replaces rarity gems)

- **Tier lozenges:** 1/2/3 small chamfered brass/steel lozenges in the top-right of the art (plus tier word on zoom type band). On dark art, lozenges have a 1 px dark outline; count is readable on a board card.
- **Specialist clasp:** a small 18-unit brass/silver L-clasp at the bottom-left of the name bar (or lower-left frame corner); Line has none.
- **Elite double plate:** second 1.5-unit inner keyline around the whole face + both top name-bar corners have clasps; subtle warm metallic gradient on the frame edge (static). Elite P/T plate gets a small corner notch.
- **Leader:** crest rosette at top centre + command sash name bar + larger P/T plate; no tier lozenges.
- **Foil/sheen implementation:** overlay `ColorRect`/shader on the frame only (not text/art) with a narrow diagonal highlight band (`smoothstep`), 6–8% opacity at rest on Elite/Leader, optional slow left-to-right sweep on hover/zoom (4–6 s, one pass), reduced-motion off. No rainbow hue rotation, no sparkle particles. Foil never carries meaning that isn't already in the static tier hardware.

#### Keyword chips and rules typography

- **Compact (board/hand/command):** one row of up to two neutral vellum chips in the text well: `Muster 2`, `Assess 1`. Chip: 1 px brass/ink keyline, 3-unit radius, 5-unit horizontal padding, semibold condensed 7.5 px at board scale. If the card has no keywords, show one short line of generated **ability name** (existing `first_ability_name`) or type subtitle (`ONE-SHOT`, `STRUCTURE`, `TRAP`, `PERSISTENT`) in muted steel, not a fake rules summary. Do not render rules text on compact faces.
- **Zoom / site / inspector:** keyword chips sit above rules; each displays name+N; the corresponding generated reminder text appears directly after it (`Muster 2 — When this unit enters from your hand, create 2 1/1 Citizen tokens.`) in 13 px body, then remaining rules in 14 px. Long cards (e.g. `ind_u_line_crew` with Assemble 1 + Refit 1) auto-fit rules body from 14 px down to 12 px floor; if still too tall, reduce flavor first, never below 12 px. Current 8 px floor is banned.
- **Ability names / flavor:** flavor is italic 12.5 px warm grey/ink, shown on zoom/web when rules leave at least 2 lines; flavor on Directive/Doctrine sits in the vellum well in ink; Unit/Leader flavor in inkwell light text. No flavor on compact faces.
- **Rules text color:** inkwell light vellum `#EDE5D6`; vellum ink `#1B1610`; never lower than 4.5:1 contrast at 12 px. No full-card noise/grain behind text.

### 4.4 States, overlays, and tactile motion

**Status rail (compact faces):** a bottom-left strip along the frame inside the footer (`x=28..330, y=636..684`), above the card edge and left of P/T. Statuses are 17–20 unit icons (≈4 px? no: 20 units at board 0.216 = 4.3px, too small; use 36–40 units → 8–9 px board, 29–32 px zoom) with max 4 icons + tiny count badges; text labels only on zoom/hover tooltip. If more than 4 statuses, show 3 icons + `+N`. Icons have distinct shapes and semantic colours:

| Status | Overlay / marker on face | Status-rail icon (compact) | Notes |
| --- | --- | --- | --- |
| **Ready** | No overlay; small jade dot (7 units) at top-left of P/T plate; optional subtle rim on playable | Jade filled circle | Board stays calm when most units are ready |
| **Committed / Exerted** | Art + body desaturated ~40% (shader `desaturate=0.4`), darkened 10%; grey stamped bar across lower art reading `COMMITTED`; no card rotation | Grey bar / rotate icon | Tooltip says "Committed (Exerted): cannot attack or block this turn" |
| **Summoning sick** | Small frost droplet/hourglass icon in status rail; no big overlay | Frost hourglass | Clears at start of controller's next turn |
| **Pinned** | Iron chain/staple bar laid across the art centre with 2–3 links and a plum shadow; slight plum desaturation; no text on art | Plum chain link | Tooltip includes pin reminder; art remains visible |
| **Damaged / lethal** | P/T plate shows remaining toughness; crimson corner slash and `DMG n` micro-badge on the art's top-right below tier lozenges; lethal turns the P/T plate and outer keyline crimson (no pulsing if reduced motion) | Crimson slash/crack | Exact remaining toughness is authoritative; no extra stacked text chips |
| **+1/+1 counters** | Brass rivet stack badge near P/T (`+1/+1 ×N`), 22-unit icon with count; counter count also in tooltip | Brass rivet + numeral | Counters leave with card per rules; UI reads view only |
| **Attacking / blocking** | Vermilion arrow chevron tab at top-centre of art with `ATK Pn`; frost shield tab for `BLOCK`; target outline on defending life bar/unit | Arrow / shield | Matches existing attack/block staging flags; no rule changes |
| **Used Doctrine** | Art and seal dim to ~55% brightness, grey `USED` ink stamp across lower art, footer "READY" seal unlit; no full desaturation of name (still identifiable) | Stamp icon | READY state shows lit jade seal in footer; playable adds standard playable rim |
| **Processed / Exiled / Token** | These live mainly in pile inspectors; their badges/zone chips use the semantic palette; tokens use their own slip frame | Tag icon | Pile cards can show a small zone caption outside the card face, not on it |
| **Face-down Operation / hidden card** | Full card back; UI adds small corner latch badge `SET` in the operation zone (not baked into the back); no zoom identity | Back only | Never resolve art/name for hidden cards; no leaking alt text/tooltip |

**Interaction and event motion (Proposed):**

| Interaction | Visual response | Timing | Constraints |
| --- | --- | --- | --- |
| Hand hover | Lift 4 px, scale to 1.05, shadow deepens, thin brass rim catches light; hover zoom shown | 110–130 ms ease-out; zoom shown immediately (no long delay) | Keep hand cards fitting horizontally; hover growth ≤6 px width |
| Board hover | Lift 2 px, scale 1.02, frame rim brightens ~12% | 100 ms ease-out | No rotation or wobble |
| Playable card | 1.5 px jade inner rim at 60–85% opacity, 2.8 s sine breathing on opacity only; optional small jade corner notch | 2.8 s loop; static when reduce-motion | Replaces neon green double glow; no outer bloom |
| Selected | 2.5 px ember-gold outline outside frame + four corner brackets; drop shadow warm-tinted | 100 ms fade | Distinct from playable jade; both can coexist |
| Valid / invalid drop | 2.5 px jade / crimson outer keyline, optional soft corner glow | 80 ms | Keep visible behind drag preview |
| Foil/plate sheen | Static diagonal highlight on Elite/Leader frame; one slow sweep on hover/zoom | 4.5–6 s sweep, opacity ≤8% | Shader shared across cards; disabled with reduce-motion |
| Damage event | Brief 120 ms warm flash on portrait, P/T updates, floating number from existing `UiArenaFeedback` | ≤180 ms | No full-card shake; no screen shake |
| Destroy / exhaust / exile | Existing `UiArenaFeedback` motion; card frame dims/desaturates briefly before moving | ≤250 ms | Keep deterministic state updates independent of animation |
| Hover zoom appear/disappear | Appear: tiny 60 ms fade/scale from 0.98; disappear: instant | 60 ms | Never block mouse; keep immediate for keyboard/controller? Desktop mouse-first |
| **Rejected** | 3D tilt in match, multi-layer parallax, continuous shimmer, rainbow holo, particle auras, bouncing cards, screen shake | — | All gimmick, low readability, performance/motion-sickness risk |

**Accessibility:** honour a "Reduce motion" setting later (static playable rim, no sheen sweep, no breathing); never rely on hue alone (shape-coded pips, icons + labels, P/T sign); minimum essential compact text: name 8.5 px, P/T 10 px, chips 7.5 px at 720p logical scale; if platform DPI makes that too small, scale UI via `_ui_scale` (already up to 1.8) and a future UI-scale setting. Hover-only info should also be reachable via click/tap (currently clicking selects; verify controllers later).

### 4.5 Card backs, tokens, and scale across surfaces

**Card back (Proposed):**
- One shared 5:7 back for deck, hand, opponent hidden cards and face-down Operations. Do **not** bake "OPERATION"/"SET" on the back.
- Design: soot-black/blue-black buckram or enamel plate with fine diagonal paper/cloth weave at low contrast; double brass/charter keyline with small corner lozenges; centerpiece is the existing **Iron Seal** (gear ring + civic tower + ember diamond from `assets/icon.png`/`icon.svg`), redrawn as crisp vector/plate in steel, brass and a single ember accent so it reads at 36×50 and 100×140; small `IRON CHARTER` lettering at bottom in letterspaced brass (no other text). Optional 1–2 small ember registration marks in corners.
- UI overlays: face-down Operation gets a small etched 48×20-unit latch/tag reading `SET` in the bottom-right (zone-specific, drawn by `UiCardWidget` on top of the back); pile previews and deck tiles show back + count; opponent hand/operations unaffected.
- Rendering: pre-render back at 512×717 and 256×358 (or draw vector + icon texture); resolution independent if drawn in CanvasItem, but a small prerendered raster with mipmaps is cheaper. Avoid using `icon.png` directly as a scaled illustration on the back; use a clean vector/redrawn seal.

**Tokens:**
- `citizen_token`: neutral warm vellum slip, steel keyline, brass roundel with three citizen-dot glyph; name `Citizen`; 1/1; paper tone `#E4D8C0`, ink text. Art: ordinary multi-species city people at work/queue; shared across all factions, never dressed as one faction's troops.
- `conscript_token`: cool steel/dark slip, vermilion diagonal band and forward chevrons; glyph of three forward chevrons; name `Conscript`; 1/1; zoom and tooltip list "Cannot block. Must attack if able." with two small capability icons. Art: levied ranks, multi-species, anxious/ordinary rather than elite.
- Tokens never show cost or keyword chip rows; capability icons (cannot-block shield-slash, must-attack arrow) live beside P/T.

**Scale table across surfaces:**

| Surface | Size(s) | What the visual system shows | Interaction notes |
| --- | --- | --- | --- |
| Board units/infrastructure | 108×151 | Full art, cost, name, type silhouette, P/T, two keyword chips, status rail, committed/pin/damage overlays | Hover lifts + opens 400×560 zoom; drag preview uses same face |
| Hand | 100×140 | Same compact face; no status overlays except playable/selected; one or two keyword chips | Hover raises 4 px + zoom; 10 cards fit 1280 width |
| Leader / Doctrine command tiles | 108×151 | Leader: portrait face + cost + P/T; Doctrine: broadside + READY/USED seal; command crest | Doctrine playable uses jade rim; drag to activate |
| Hover zoom | 400×560 | Full face: full rules, reminders, flavor if room, full state labels in tooltip + visual overlays, sheen optional | Cursor-following, click-through, immediately replaced as hover moves; clamp within arena bounds |
| Pile tiles (graveyard, exile, processed, deck, hand) | 40×56 thumbnail | Public zones: mini face (art + name strip) or card back for hidden; deck/opponent hidden: card back with count | Click opens pile inspector modal; mini back uses thicker simplified keyline |
| Pile inspector | Grid 144×202 thumbs; detail 400×560 | Public cards show full art; opponent hidden / deck cards show backs; selecting shows zoom detail | Search/filter unchanged; scrollable grid; no rules computed |
| Set Operations | 36×50 mini backs; 100×140 if zoom-facing | Back only + `SET` latch tag; owner can inspect face when hovering own operation? Follow current `face_down` logic; no hidden identity leak | Hover tooltip on hidden remains generic |
| Site gallery | 260–300 px wide cards (≈364–420 tall) | HTML/CSS full face with art `<img>`, live text, chips, P/T, tier, faction; filters/search; click opens zoom dialog/PhotoSwipe | See §5.6; self-hosted fonts/images; alt text; `prefers-reduced-motion` |
| Marketing / press | Any | Use pre-rendered 1000×1400 or 1600×2240 full face from same renderer/spec | No separate layout; marketing reflects real game |

### 4.6 Board chrome integration (small but important)

The cards cannot feel like artefacts if the board stays a flat admin dashboard. Proposed, restrained companion changes:

- **Surface:** darken board mats to `#0E1218` / `#12161D`; keep 1 px hairline borders (`#2A323D`) and replace the 8 px radius with 5–6 px; add an ultra-subtle 2% blueprint dot grid only on board mats, not behind text.
- **Colour discipline:** use brass/steel for structure and labels; reserve ember for active phase, primary action, selected drop target. Faction colour appears in a 2 px bar in player bars, resource chips and card frames, not in every panel title. Stop tinting all section headers amber.
- **Section headers:** small letterspaced steel/brass uppercase (10–11 px) with a 2 px faction or neutral tick; hints dimmer, not competing. Empty-state copy can be shorter.
- **Player bar:** faction emblem seal at 26–28 px (refined vector), life number in condensed bold, counter badges (Debt/Ward/Command/Leverage) as stamped tokens with distinct shapes/colours, not pills.
- **Hand panel:** dark recessed mat with subtle top edge shadow; hovered card lifts above the panel and casts onto the board; the tray label becomes small and quiet ("HAND · 5").
- **Background:** keep `UiBackdrop` dark gradient, reduce gear rings/glow slightly so cards own contrast; consider a faint radial light pool behind each side's board area (very low alpha) rather than busy texture.
- **Presentation safe:** all of this remains in `src/ui/theme.gd` + `arena_layout.gd`; no rules or hidden-info changes.

---

## 5. Implementation plan in Godot 4.8

### 5.1 Architecture and data flow

Keep the current boundary: `src/ui/` depends on core view types and compiled definitions; nothing in core/content depends on UI or art.

```text
data/visual/gen-01/card_art.json        (presentation manifest; keyed by definition ID)
assets/card_art/gen-01/art/*.webp       (imported textures)
assets/fonts/*.ttf + OFL.txt            (optional but proposed)
        │
        ▼
src/ui/card_art_library.gd              (UiCardArtLibrary: manifest load, texture cache, LRU, fallback → null)
src/ui/card_tokens.gd                   (UiCardTokens: colours, layout units, typography, type/tier treatments)
src/ui/card_layout.gd                   (UiCardLayout: pure rect math from 500×700 design space)
src/ui/card_widget.gd                   (UiCardWidget: draws frame/overlays/text; art child + sheen child)
src/ui/card_presentation.gd             (existing pure helpers; palette extends to full faction tokens)
src/ui/card_type_decor.gd               (type icons, keyword chips, tier hardware, status rail drawing helpers)
src/ui/theme.gd                         (UI chrome tokens, font loading, board palette)
        │
        ├──▶ site/cards.html + site/assets/card_art/* + site/assets/fonts/*  (via tools/build_site_cards.py)
        └──▶ tests/unit/ui/* + tools/validate_card_art.py                    (validation)
```

**Rules-free and schema-safe:**

- Do **not** add art fields to card YAML/JSON or compiled output. The manifest is separate and never enters `ContentDB`, `GameEngine`, `PlayerView`, replay hashes, or `content_hash`. It only maps `entity_id` → presentation metadata.
- Do **not** make `UiCardArtLibrary` an autoload that mutates game state; a stateless/static-free `RefCounted` or a lazily initialised singleton owned by `UiTheme`/arena is enough. Cache only textures and parsed manifest.
- **Hidden information:** `UiCardWidget` only requests art when `not face_hidden and not face_down` (or when explicitly showing a public card in a pile). Face-down/hidden back rendering must never call `UiCardArtLibrary.resolve(card_id, ...)`; hover zoom for hidden cards passes empty card data as today. Art paths/filenames in the public repo are not secret, but the runtime path must not resolve art for hidden cards (and no hidden-card tooltip/alt text).
- **No random / time-based rules:** UI animations may use time/Tween, but they never mutate state or gate actions. Deterministic fallback variants use `card_id.hash()` (string hash) or static palette order, not RNG.

### 5.2 Rendering approach in Godot 4.8

**A. Keep CanvasItem custom drawing for frames and typography (works today, crisp at all sizes).**
- Refactor `UiCardWidget` into: layout (`UiCardLayout.compute(face_rect, kind, variant)` → dictionary of rects in pixels), then draw functions in a fixed order: shadow → frame base (chamfered polygons, cached StyleBox/Stroke) → art/fallback → scrims → name bar → cost rail → type band → text well → chips/rules → seal/tier/P-T → state overlays → selection/playable/drop outlines.
- **Avoid allocation churn:** the current `_draw()` creates dozens of `StyleBoxFlat` objects per card per redraw. Cache reusable `StyleBoxFlat`/color values per token/type in `UiCardTokens` or use `draw_rect`/`draw_polyline`/`draw_colored_polygon` for straight/chamfered shapes. Target < 30 draw commands + 1 texture draw per card.
- **Chamfered polygons instead of large rounded StyleBoxes:** small corner chamfers are the visual signature; `draw_colored_polygon` + `draw_polyline` (antialiased) is cheap and crisp. Use StyleBox only for simple rectangular panels.
- **Fonts:** replace `ThemeDB.fallback_font` in card drawing with `UiTheme.display_font()` (Barlow Condensed SemiBold/Bold) and `UiTheme.body_font()` (Source Sans 3 Medium/SemiBold), loaded once from `res://assets/fonts/`. If a font file is missing, fall back to `ThemeDB.fallback_font` and log once. Expose a `UiCardTokens.FONT_*` map so tests can validate expected files exist. Note: custom `_draw` calls `font.get_string_size(..., font_size)` etc. as today; attribution/OFL text ships beside fonts.

**B. Art texture path:**
- **Phase 0 (fast path):** draw the texture directly inside `_draw()` with `draw_texture_rect(texture, art_rect, false)`, or `draw_texture_rect_region` if using an atlas-style source. Since the art aperture is a rectangle with metal frame corners drawn *over* it, no rounded-rect masking is needed; ship pre-cropped 8:7 textures. This is the lowest-risk integration.
- **Phase 1+ (state tint/desaturation):** if committed/pin/damage shaders are desired, move the art into a child `TextureRect` (`mouse_filter=IGNORE`, `show_behind_parent=true`, `expand_mode=EXPAND_IGNORE_SIZE`, `stretch_mode=STRETCH_SCALE`) positioned to the art aperture with a shared `ShaderMaterial` for desaturation/tint. The parent `_draw()` still draws the frame/scrim/name/type/P-T/text on top. Children draw behind the parent with `show_behind_parent`; verify draw order in the editor and UI smoke tests. If `show_behind_parent` causes clipping/z-order issues with drag previews, fall back to parent `_draw()` plus a simple `modulate` tint for committed (slightly darker/blue-grey) and no true desaturation.
- **Sheen overlay:** a child `ColorRect` (`mouse_filter=IGNORE`, anchors to the whole face) with one shared `ShaderMaterial`; only Elite/Leader cards instantiate/activate it; only the hovered card animates the uniform. No particles, no SubViewport, no 3D.

**C. Shared shaders (Proposed; both trivial canvas_item shaders, no addon):**

```glsl
// res://src/ui/shaders/card_sheen.gdshader — drawn on an overlay ColorRect
shader_type canvas_item;
render_mode unshaded;
uniform float band_pos : hint_range(-0.3, 1.3) = -0.25; // sweep head
uniform float band_width : hint_range(0.02, 0.25) = 0.08;
uniform float strength : hint_range(0.0, 0.20) = 0.08;
uniform vec3 tint : source_color = vec3(1.0, 0.86, 0.62);
void fragment() {
    float d = abs((UV.x + UV.y * 0.45) - band_pos);
    float band = smoothstep(band_width, 0.0, d);
    // optional hard clip to frame: ignore UV outside frame using a mask texture/uniform later
    COLOR = vec4(tint, band * strength);
}
```

```glsl
// res://src/ui/shaders/card_art_tint.gdshader — on the art TextureRect (Phase 1+)
shader_type canvas_item;
uniform float desaturate : hint_range(0.0, 1.0) = 0.0;
uniform float darken : hint_range(0.0, 0.5) = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
void fragment() {
    vec4 c = texture(TEXTURE, UV);
    float g = dot(c.rgb, vec3(0.299, 0.587, 0.114));
    c.rgb = mix(c.rgb, vec3(g) * tint, desaturate);
    c.rgb *= (1.0 - darken);
    COLOR = c;
}
```

Both are MIT-compatible original code, no external shader dependencies. If stronger visual effects are wanted later, verify the individual licence of any shader from [Godot Shaders](https://godotshaders.com) (many are CC0/MIT, some are not) before copying; do not port Shadertoy shaders with unclear licences.

**D. No addons required.** Built-in `Control`, `TextureRect`, `ColorRect`, `ShaderMaterial`, `Tween`, `FastNoiseLite` and `ResourceLoader.load_threaded_*` cover everything here. This avoids plugin maintenance, Godot 4.8 compatibility risk, and licence surface. Optional free addons (Phantom Camera, Dialogic, etc.) do not solve a problem this design has; do not add them.

### 5.3 Art library and fallback design

```gdscript
class_name UiCardArtLibrary
extends RefCounted
## Presentation-only art lookup. Never called for hidden/face-down cards.

const MANIFEST_PATH := "res://data/visual/gen-01/card_art.json"
const SMALL_LIMIT := 32          # ~32 MiB worst case
const LARGE_LIMIT := 6           # ~21 MiB worst case
const SMALL_SIZE := Vector2i(512, 448)
const LARGE_SIZE := Vector2i(1024, 896)

var _entries: Dictionary = {}    # entity_id -> manifest entry (approved only)
var _small: Dictionary = {}      # entity_id -> Texture2D
var _large: Dictionary = {}      # entity_id -> Texture2D (approved + loaded lazily)
var _small_lru: Array[String] = []
var _large_lru: Array[String] = []
var _pending: Dictionary = {}    # entity_id -> true while threaded load in flight

func load_manifest(path: String = MANIFEST_PATH) -> void:
    _entries.clear()
    if not FileAccess.file_exists(path):
        return
    var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
    if not (parsed is Dictionary):
        push_warning("Card art manifest unreadable; using procedural fallbacks.")
        return
    var raw_entries = (parsed as Dictionary).get("entries", {})
    if raw_entries is Dictionary:
        for id in (raw_entries as Dictionary).keys():
            var entry: Dictionary = (raw_entries as Dictionary)[id]
            if str(entry.get("status", "")) == "approved":
                _entries[str(id)] = entry

## Returns a texture for a VISIBLE card/Leader/Doctrine/token, or null to draw the fallback plate.
## tier: "small" | "large". Large loads are threaded; while pending, return small so the card is never blank.
func resolve(entity_id: String, tier: String = "small") -> Texture2D:
    if entity_id == "" or not _entries.has(entity_id):
        return null
    if tier == "large":
        if _large.has(entity_id):
            _touch_lru(_large_lru, entity_id, LARGE_LIMIT, _large)
            return _large[entity_id]
        _request_large_async(entity_id)
        return resolve(entity_id, "small")
    if _small.has(entity_id):
        _touch_lru(_small_lru, entity_id, SMALL_LIMIT, _small)
        return _small[entity_id]
    var path := str((_entries[entity_id].get("art", {}) as Dictionary).get("small", ""))
    if path != "" and ResourceLoader.exists(path):
        var tex := load(path) as Texture2D
        if tex != null:
            _small[entity_id] = tex
            _touch_lru(_small_lru, entity_id, SMALL_LIMIT, _small)
            return tex
    return null

func poll_large(entity_id: String) -> Texture2D:
    # Called by the hovered zoom widget; returns _large if threaded load completed this frame.
    ...

func _touch_lru(order: Array[String], id: String, limit: int, cache: Dictionary) -> void:
    order.erase(id)
    order.append(id)
    while order.size() > limit:
        var evicted: String = order.pop_front()
        cache.erase(evicted)
```

**Fallback plate (must look designed, never blank):**
- When `resolve()` returns `null`, `UiCardWidget` draws a procedural "charter plate" inside the art aperture: faction material base (brushed/enamel/blueprint/ledger cloth/dark poster tint), subtle diagonal/ledger/gear pattern derived deterministically from `card_id.hash()`, **large refined faction seal** at ~32% of aperture height with low-contrast embossed overlay, **type glyph watermark** in the opposite corner, and a thin chalk/registration line. No fake "image missing" icon, no grey checkerboard, no single flat gradient.
- Once art exists for a card, the fallback disappears automatically. Keep fallback code as unit-tested permanent safety for missing/misspelled assets and unrecognised IDs.
- Do not store per-card placeholder images; the fallback is drawn in-engine (zero asset count, resolution-independent). This is also the Phase 0 art for all 85 cards before illustrations arrive.

### 5.4 Asset pipeline, import settings, and site integration

**Import settings for textures (Godot 4.8, GL Compatibility):**

| Setting | Value | Why |
| --- | --- | --- |
| Source format | WebP (quality ~88–90) for runtime/zoom; PNG RGB for source masters only | Small disk/package; no alpha edges; WebP is imported directly as `Texture2D` by Godot 4.x |
| Color mode | RGB/RGBA8, no baked alpha gradients in art (art slot is opaque); alpha only for separate icons/ornaments | Saves memory; no fringing |
| Mipmaps | **Generate = true** for 1024 zoom textures used at board sizes; also generate for 512 textures used at 36–100 px | Avoid shimmer/alias when downscaled; choose `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS` |
| Compression | Lossless import (no S3TC/ETC2/VRAM block compression) | Block artefacts ruin lithograph linework at 100 px |
| Detect 3D | `detect_3d/compress_to = 0` (disabled) | Prevents Godot re-importing for 3D and recompressing |
| SVG (icons/emblems) | Import scalar 2–4× target or draw vector in `_draw`; keep source in `art-source/` or `assets/card_art/src/` | Crisp at all UI scales |
| Fonts | TTF/OTF; grayscale antialiasing; static weights only (SemiBold/Bold for display, Medium/SemiBold for body); ship `OFL.txt` | Avoid variable-font weight glitches in custom draw; limited weights reduce files |
| Export | Add `data/visual/*.json` to export non-resource include filter (or load via `ResourceLoader`); commit `.import`/`.uid` files for assets; never commit `.godot/imported` | Ensure manifest/art ship in builds and CI imports match |

**Import warning:** `.import` files are generated by opening the project/importing; a headless CI run should run `godot --headless --import` (or existing CI step) before tests so `ResourceLoader.exists` and `load()` work. The existing `python tools/ci.py` flow should be checked for this step; add art validation to Python CI regardless.

**Asset folder layout (final):**

```text
assets/
  fonts/
    BarlowCondensed-SemiBold.ttf
    BarlowCondensed-Bold.ttf
    SourceSans3-Medium.ttf
    SourceSans3-SemiBold.ttf
    OFL.txt
  card_art/
    gen-01/
      art/<entity_id>_512.webp          # 512×448, RGB
      art/<entity_id>_1024.webp         # 1024×896, RGB
      backs/card_back_256.webp          # 256×358 (approx 5:7)
      backs/card_back_512.webp          # 512×717
      tokens/citizen_token_512.webp     # 512×448
      tokens/conscript_token_512.webp
      style_refs/                       # approved style sheets used for generation
data/visual/gen-01/
  card_art.json                         # runtime manifest (only approved art; missing = fallback)
  art_briefs.yaml                       # briefs for all entities
  style_prompts.yaml                    # v1 prompt blocks, negative prompt
  provenance.jsonl                      # generation/edit trail
art-source/                             # .gdignore, not imported or shipped
  gen-01/masters/<entity_id>_v###.png
  gen-01/prompts/<entity_id>_v###.md
  gen-01/review/                        # contact sheets; never committed unless requested
site/assets/card_art/gen-01/            # 512/1024 WebP copies for site (generated by build script)
site/assets/fonts/                      # WOFF2 subsets + OFL
```

**Website card gallery (`site/cards.html`) (Proposed):**
- At cutover, `tools/build_site_cards.py` should render the reset pool from `compiled/dev`→`compiled/runtime` (or the accepted manifest) and embed a real card face per card, not just a text row.
- Recommended approach: **HTML/CSS card face** inside the existing `.card-item` grid (or a grid of `280px` cards), using `<img>` for art (`srcset` 512/1024, `width=512 height=448`, `loading="lazy"`, `decoding="async"`, `alt` from manifest, `object-position` from focal) plus real text for name, cost, type, rules, flavor, P/T, keywords. Why HTML/CSS over pre-rendered full-card PNGs: text stays selectable/searchable/accessible, `data-search` indexing stays trivial, site remains tiny and crisp at any DPR, and the existing filter JS keeps working. Reuse the same tokens via CSS custom properties. Add a click "Inspect" opening a native `<dialog>` zoom card at 400×560 CSS px (esc to close, focus trap; no extra dependency) or **PhotoSwipe** (MIT) if users want swipe/zoom.
- If pixel parity with in-game frames is required for marketing, add a build-time full-card snapshot pipeline later (headless Godot screenshot or Pillow renderer); do not block the gallery on it. HTML/CSS faces plus the same art/colours are sufficient and far cheaper.
- Keep `site/assets/` out of Godot import (`site/.gdignore` already exists); `build_site_cards.py --check` must still pass. Add static CSS token parity checks so web and Godot colours don't drift. Link to `OFL.txt`; include icon credits if any CC-BY glyphs are used.
- Fonts on web: self-host Barlow Condensed SemiBold/Bold + Source Sans 3 subsets as WOFF2; `@font-face` with `font-display: swap`; system-ui fallback. Do not hotlink Google Fonts at runtime.

### 5.5 Performance, memory, and UX budgets

| Budget | Target | Basis / mitigation |
| --- | --- | --- |
| Small texture VRAM | 512×448 → ~0.9–1.0 MiB each (RGBA8 padded); cache ≤32 → **≤32 MiB** | LRU cache; typical active board/hand ~15–20 distinct art pieces |
| Large texture VRAM | 1024×896 → ~3.5 MiB each; cache ≤6 → **≤21 MiB** | Threaded lazy load only for hovered/zoomed cards; swap from 512 while loading |
| Chrome / backs / fonts / icons | ≤6–8 MiB | One back at 256/512; fonts atlas; icons drawn or tiny SVG |
| Peak texture budget | **≤64 MiB** desktop target; ≤48 MiB low-end option (`SMALL_LIMIT=24, LARGE_LIMIT=4`) | No combat scene; UI-only rendering; unified 3.9+ pipeline memory |
| On-disk art (importable) | 85 cards × (40–80 KB small + 180–320 KB zoom) ≈ **18–34 MB**; backs/tokens/refs < 2 MB | WebP q88–90; masters in `art-source/` not shipped |
| Draw cost | < 30 CanvasItem commands + 1 texture per card; no per-frame `_draw` for static cards | Cache StyleBoxes; animate only hovered/selected/playable via small overlay or cached redraw |
| Hover zoom latency | Texture visible ≤ 16 ms after hover; large res swaps in seamlessly | 512 loaded synchronously on first display (cached); 1024 via `load_threaded_request`; scale 512 up as placeholder |
| Layout | Zero clipping/truncation of names, cost, P/T on 85 alpha entities at 720p and 1080p; ≤ 10 hand cards fit 1280 width | Layout unit tests over all compiled entities; screenshot captures at 1280×720, 1600×900, 1920×1080 |
| Accessibility | All essential text ≥ 8 px at 720p (non-essential microcopy ≥ 7 px with icon backup); zoom body ≥ 12 px; contrast ≥ 4.5:1; reduce-motion option | Token table + contrast check; no colour-only state/pips |
| Determinism | Art/animations do not alter state, logs, hashes, AI inputs, or tests | Manifest outside content; hidden-art lookup guard; rules tests untouched |

**Startup flow:** parse manifest once at boot (~50 entries, < 5 ms), no texture preload except card back + icons; card textures load on first visible use. In `UiArenaView.update_view`, after widgets are configured, optionally call `resolve(id, "small")` for visible cards (widget draw already does this lazily). Large art loads only when `_zoom_widget.configure` runs.

### 5.6 Tests, validation, and CI additions (Proposed)

| Check | Where | What it verifies |
| --- | --- | --- |
| Manifest/image validator | `tools/validate_card_art.py` (new; stdlib + **Pillow**, HPND) | Schema/fields, unique IDs, every `entity_id` exists in target pool (`--pool compiled/dev` now, `runtime` after cutover), required files present, PNG/WebP readable RGB/RGBA at exact sizes 512×448 and 1024×896, aspect 8:7, max file sizes, approved entries have non-empty `alt`, `license`, `source`, provenance ref; no orphan art files; reject unapproved/draft status in runtime manifest |
| Art manifest / loader tests | `tests/unit/ui/card_art_manifest_test.gd` (new) | Missing manifest → empty library/fallback; corrupt JSON → graceful; `resolve()` returns null for unknown/placeholder; approved sample loads as `Texture2D` and has expected `get_size()`; LRU eviction caps; hidden/face-down path does not call resolve (instrument or test wrapper) |
| Card layout tests | `tests/unit/ui/card_layout_test.gd` (new) | Art aperture 8:7; rects within face; name/cost/P-T/text rects do not overlap; compact vs full rules flags; leader extension anchors; token layout; all sizes scale from 500×700 |
| Presentation/token tests | extend `tests/unit/ui/card_presentation_test.gd`, `reset22_presentation_test.gd` | New faction palettes/pip shapes are distinct; 13 keyword names/glyph IDs resolve from registry; tier hardware map covers `tier_1..tier_3, leader`; existing helper behavior unchanged |
| UI smoke screenshots | existing `tools/_ux_shot.gd` / new `tools/ux_card_sheet.gd` (dev-only; outputs not committed) | Render sheets with every card type × mode × faction, with fallback and approved art; manual/design review |
| Website checks | `tools/build_site_cards.py --check`, `tools/tests/test_site_cards.py` (extend), token parity test | Gallery includes every reset card, art `srcset`, alt text, names/rules; CSS variables match Godot tokens; `--check` stale gate stays green; Playwright optional for visual regression |
| CI gate | `python tools/ci.py` | Add `python tools/validate_card_art.py`; ensure Godot import step exists for asset-loading tests; keep content validation, lint/format, headless tests, site checks green |

**Do not** add game-art validation to headless rules tests in a way that requires rendering; Python validator is the asset gate, Godot tests only load resources.

**Testing note on existing tests:** `test_card_type_colors_subtitles_and_keyword_labels` currently asserts six distinct type colours and legacy+reset keyword labels. New visual tokens can keep a `kind_color` distinct map for site tags/tooltips while frames stop using full-colour ribbons; update tests only for intentional visual API changes, never weaken unrelated assertions.

### 5.7 Phased rollout

| Phase | Scope | Assets / effort (rough) | Exit criteria |
| --- | --- | --- | --- |
| **Phase 0 — High-impact visual pass (code/vector only)** | Token table; 5:7 canonical layout; fonts; type frames/icons; faction emblems; pip tokens; procedural fallback plate; card back; status rail; taller board/hand panels; chrome palette cleanup; keyword chips; compact vs zoom logic; tests | **0 illustrations**, ~3–5 agent-days; fonts/icons free | Every card type × mode works with fallback plates; huge visual jump already; 720p/1080p screenshots reviewed; no rules/UI test regressions |
| **Phase 1 — Art plumbing + pilot** | `UiCardArtLibrary`, manifest, `tools/validate_card_art.py`, art child/shader, lazy zoom loading, fallback→art switch; HTML/CSS site gallery integration; **10-piece pilot** (5 Leaders + 5 non-Leaders spanning all types/factions) | **10 illustrations**, style refs; ~2–3 agent-days + 2–4 art/review days | Designer approves style lock + pilot at board/zoom/site sizes; memory/latency measured ≤ budget; CI asset checks green |
| **Phase 2 — Wave 1 (command zone + first-contact cards)** | Finish art for all **10 Leaders + 10 Doctrines** + **25 starter cards** (5/faction: 3 Unit + 1 Infrastructure + 1 Directive/Operation = the full Solo Starter recipe); back art; sheen polish; credits/provenance | **45 illustrations** (+2 token/back subjects), ~4–6 agent-days + 5–10 art/review days | All Leaders/Doctrines and all starter designs have approved art; manifest `approved`; site gallery regenerated with art; cards feel finished in playtest |
| **Phase 3 — Wave 2 (complete alpha art + polish)** | Remaining **40 cards**; complete site gallery zoom/lightbox, reduce-motion, accessibility, final polish; possible human upgrade of Leaders | **40 more illustrations** (85 total + tokens/back); ~2–4 agent-days + 4–8 art/review days | 85/85 approved (or documented fallback exceptions); full gate green; credits/licence/provenance complete |
| **Deferred** | Alt arts, animated key art, 3D tilt, full-bleed variant arts, dual-faction frames (build with M4/coalition content), other Generations, merch/store art | — | Revisit after reset alpha stabilizes and balance/content freeze is done |

**"Quick high-impact visual pass" recommendation:** if only one chunk is funded now, do **Phase 0** and the **5-Leader + 5-card pilot** (Phase 1). Phase 0 alone fixes layout, legibility, identity and card back without any external art; the pilot proves whether the style direction works before generating 75 more images. Do not start bulk generation before the pilot is signed off.

### 5.8 Risks and mitigations

| Risk | Likelihood / impact | Mitigation |
| --- | --- | --- |
| Style drift across 85 AI images | High / high | One style lock + permanent negative prompt + fixed reference sheets; per-faction palette clamp in post; review gate with two sign-offs; contact sheets reviewed together, not image-by-image in isolation |
| AI licence/ToS trap | Medium / high | Only Apache-2.0/permissive base models for shipped art (FLUX.1 schnell, explicitly Apache-2.0 Qwen-Image); avoid dev/research/Qwen-2.1 checkpoints; pin hashes and licence snapshots; provenance log; prefer local open tools; legal review before store submission |
| AI outputs not copyrightable / storefront disclosure | Medium / medium | Human-authored frames/emblems/card back + substantive human editing and curation; document pipeline; check Steam/itch AI disclosure; consider commissioning the 10 Leaders/card back if budget allows |
| Art mud / illegible at 100 px | High / high | Composition rule (3 values + 1 glow), 64×56 blur test, crop template, overlay check with actual scrim/cost/name; reject and regenerate rather than patch endlessly |
| Frames overwhelm art / UI too busy | Medium / high | Strict hierarchy: thin frames, type via silhouette, one coloured plate, no extra neon; fallback/board kept dark; screenshot test |
| Fonts not available / missing glyphs / file bloat | Low / medium | Bundle static OFL fonts with licence; fallback to Godot font if missing; subset web WOFF2; test all 85 names/rules for missing glyphs |
| Texture memory / load hitch on integrated GPUs | Medium / medium | 512 runtime + lazy 1024, LRU caps, no VRAM block compression, no per-card SubViewport; measure at 6-player-like card counts; lower cache budget if needed |
| Hidden information leak via art/tooltip | Low / high | Guard art lookup behind visible/known; existing hidden tests extended; no art in tooltips; back-only rendering for face-down |
| Scope creep delays reset alpha cutover | Medium / high | Phase 0 is separable and can merge with/after cutover; art manifest is additive; bulk art is post-cutover; do not block rules/balance on visuals |
| Site/game drift (legacy pool, colours, layout) | High / medium | Regenerate `site/cards.html` from reset pool at cutover; token parity test; `--check` gate; shared manifest; one HTML/CSS card face spec |
| Motion/accessibility issues | Low / medium | Reduce-motion toggle; no colour-only cues; contrast checks; larger min type; hover alternatives for keyboard/controller later |
| Licence contamination (CC-BY-SA, NC, GPL assets/code) | Low / high | Asset manifest `license` field required; allow-list; `docs/credits.md`; use tools not code; review before commit |

### 5.9 Open designer decisions

| # | Decision | Why it matters | Recommendation / default if deferred |
| --- | --- | --- | --- |
| D-V1 | **Which visual direction?** A Black-Plate Charter vs B Nocturne Oil vs C Bureau Noir vs a blend | This sets style lock, prompt stack, frames and all 85 illustrations | Adopt **A + C's frame/document language + B's lighting inside art** (as proposed); run 3-frame style test before bulk art |
| D-V2 | **Fonts and palette sign-off** (Barlow Condensed / Source Sans 3; faction hex tables) | Affects every screen, site CSS, screenshots; changing after 85 images/posters is costly | Approve token table in §2.4 or request a one-page swatch test; keep as `UiCardTokens` constants so changes are one-file |
| D-V3 | **AI-assisted art policy & provenance** | Repo needs an explicit stance on AI-generated card art, commercial-use model licences, AI disclosure, and whether AI outputs are acceptable in principle | Allow AI-assisted plates with strict provenance and human finishing; prefer local FLUX.1 schnell / Apache-2.0 Qwen-Image + Krita paint-over; no hosted free-tier outputs in shipped assets unless terms verified; log pipeline in `DECISIONS.md` |
| D-V4 | **Human commission budget / hero art** | 85 AI pieces are cheap/fast but variable; 10 commissioned Leaders + card back + frames would anchor quality | If any budget exists, commission **card back/emblem + frame system + 10 Leaders** (or at least 5 Leaders) and use AI/hybrid for the rest; else human-edit the 10 Leaders and card back |
| D-V5 | **Timing vs cutover** | `docs/design-reset/ROADMAP.md` puts site/docs sync and cutover after alpha acceptance; does the card reskin ride with cutover or follow? | Ship **Phase 0** behind normal UI changes as soon as cutover/allocation allows (it is separable and rules-free); generate bulk art after cutover/content freeze so IDs/names stop moving |
| D-V6 | **Tier expression & foil** | Whether Elite/Leader should have physically distinct hardware + subtle sheen, or remain uniform for a more sober look | Use hardware tiers + restrained brass sheen (Proposed); no rainbow/gacha foil; easy to disable sheen |
| D-V7 | **Flavor on zoom and flavor coverage** | Flavor adds voice and art direction but takes zoom space; several reset cards have no flavor yet | Show flavor on zoom/web when rules leave room; ask content owners to fill flavor later (not blocking UI) |
| D-V8 | **How far to push board/UI chrome alongside cards** | Card reskin on old dashboard looks half-done; full UI overhaul is bigger scope | Do the restrained board palette/spacing pass in §4.6 with Phase 0; defer full menus/setup/deckbuilder redesign |
| D-V9 | **Dual-faction frame treatment** | Future coalitions need primary-dominant split frame; alpha is mono only | Reserve manifest `factions` order and a split-plaque/diagonal design in tokens; build with M4/coalition UI, not now |
| D-V10 | **U-01 repository licence & credits policy** | Determines which fonts/icons/tools/assets are acceptable in `assets/` and how credits are shipped | Keep to permissive/attribution assets now; create `docs/credits.md`; decide U-01 before store distribution |

---

## 6. Prioritized recommendations and next steps

### 6.1 What to build first

| Priority | Action | Assets / effort | Why now |
| --- | --- | --- | --- |
| **P0 — do first** | Phase 0 visual pass: canonical 5:7 face, taller panels, new palette/tokens, type frames + icons, refined faction emblems, ferrule-style pip tokens, procedural fallback plates, card back, status rail, fonts, board chrome cleanup | 0 illustrations; ~3–5 agent-days (rough) | Maximum visual improvement per risk; every card immediately stops looking like a placeholder; no content/art dependency |
| **P0** | Write `art_briefs.yaml` for all 85 entities + style prompt v1 + 3-frame style test | Desk work; 1–2 days | Locks direction before generating; exposes naming/identity issues early |
| **P1 — next** | Phase 1: art manifest/library/validator + site gallery plumbing + 10-piece pilot (5 Leaders, 5 cards across types/factions) | 10 illustrations; ~2–3 agent-days + 2–4 art/review days | Proves style, pipeline, performance and site integration on a small budget before scaling |
| **P1** | Approve/ingest fonts, icon licences, provenance/credits docs; add Pillow + validator + tests to CI | ~1 agent-day | Avoids retroactive licence/provenance cleanup |
| **P2 — after pilot** | Wave 1: all 10 Leaders + 10 Doctrines + 25 starter/signature cards + tokens + back art | 45 illustrations + tokens/back; ~4–6 agent-days + 5–10 art days | Most-played / most-seen cards; Leaders/Doctrines always on screen; starter cards are first contact |
| **P2** | Site gallery full face, zoom dialog, alt text, token parity, mobile checks | Included above | Public alpha/review surface matches in-game quality |
| **P3 — later** | Wave 2 remaining 40 cards; sheen polish; accessibility/reduce-motion; optional Leader commission upgrades | 40 illustrations; ~2–4 agent-days + 4–8 art days | Completes the 85-piece library; alpha can ship with documented fallback on low-priority cards if needed |
| **Defer / reject** | 3D tilt/parallax in match, rainbow foil, animated key art, alt arts, full-bleed variant, dual-faction frames, other Generations, 3D runtime cards | — | Gimmick, cost, or out of reset alpha scope |

### 6.2 Rough asset count summary

- **Illustrations:** 65 cards + 10 Leaders + 10 Doctrines = **85** 8:7 pieces (each: 1 master + 1 zoom 1024×896 + 1 runtime 512×448).
- **Tokens:** 2 pieces (`citizen_token`, `conscript_token`).
- **Card back:** 1 design, 2 sizes (256×358, 512×717).
- **Vector / code assets:** 5 refined faction emblems, 6 type icons, 13 keyword glyphs, 5 pip tokens + generic coin, 3 tier hardware states + Leader crest, 7 status icons, ~8–10 frame variants, fallback plate generator, UI chrome tokens.
- **Fonts:** 2 families, 4 static weights (OFL) or a subset if the designer prefers one family.
- **Tooling:** `UiCardTokens`, `UiCardLayout`, `UiCardArtLibrary`, fallback renderer, `card_sheen`/`card_art_tint` shaders, `tools/validate_card_art.py`, `art_pipeline` helper (Pillow), extended site generator, tests/CI. All free/open-source; no paid dependency.

### 6.3 Concrete next-step checklist (when work is authorized)

1. Designer reviews this spike and answers **D-V1, D-V3, D-V4, D-V5** (at minimum direction, AI policy, budget, timing).
2. Produce a one-page **token proof**: 5 faction palettes + pip shapes + fonts on 5 sample cards at board/hand/zoom (can be static mockup/HTML or Phase 0 branch) for approval.
3. Implement **Phase 0** on a feature branch (`visual/card-face-v2`); run `python tools/ci.py`; capture screenshots at 1280×720, 1600×900, 1920×1080 for designer review; verify no rules/content diff.
4. Generate the **3-frame style test** and fill `art_briefs.yaml` + `style_prompts.yaml`; run the **10-piece pilot**; review via contact sheet at 64 px, board, zoom and website sizes.
5. Only after pilot sign-off, batch Wave 1 (Leaders/Doctrines + starter cards), then Wave 2; every batch goes through the art review checklist and `validate_card_art.py` before manifest status `approved`.
6. Regenerate `site/cards.html` from the reset pool with art at cutover; add token parity/asset checks to `quality-gate`; publish credits/provenance.
7. Revisit deferred items (alt arts, 3D, dual-faction) only after reset alpha playtest/balance freeze.

---

## Appendix A — Files and sources audited

- **Project/process:** `AGENTS.md`, `docs/design-brief.md` (§3 setting, §5 factions, §7 Doctrines, §9 card layers, §15.4 UI), `GAME_DESIGN.md`, `ARCHITECTURE.md` (§1, §4, §8), `docs/CARD_SYSTEM.md` (§1–§3, §8–§9), `project.godot`, `TESTING.md` (gate context).
- **Reset design/pool:** `docs/design-reset/FACTION_VISION_OVERVIEW.md`, `grounding-review.md`, `reset-alpha-pool.md`, `faction-{government,military,industry,commerce,underworld}.md` (identity/motifs/species), `ROADMAP.md` (cutover/site scope), `compiled/dev/{cards/*.json,leaders.json,doctrines.json,keywords.json,tiers.json,tokens.json,factions.json}` (exact IDs, rules, costs, flavor).
- **Current card/UI code:** `src/ui/card_widget.gd`, `card_presentation.gd`, `card_type_decor.gd`, `theme.gd`, `keyword_reminder.gd`, `counter_badges.gd`, `emblem.gd`, `ui_presenter.gd`, `arena_view.gd`, `arena_layout.gd`, `arena_piles.gd`, `backdrop.gd`, `src/ui/ui_motion.gd`, `arena_feedback.gd` (background only).
- **Site/assets:** `site/cards.html` (inline CSS/JS + legacy generated card list), `site/gameplay.png`, `site/icon.png`, `site/index.html`, `tools/build_site_cards.py`, `assets/icon.svg`/`icon.png`; `tests/unit/ui/card_presentation_test.gd`; `tests/unit/ui/` list.
- **Free-tool licence references (verify at time of use):** Godot Engine MIT (godotengine.org/license); Barlow (github.com/jpt/barlow), Source Sans 3 (github.com/adobe-fonts/source-sans), IBM Plex (github.com/IBM/plex) under SIL OFL 1.1; game-icons.net CC BY 3.0 (game-icons.net/about.html); Lucide ISC (lucide.dev); Material Symbols Apache-2.0; ambientCG/Poly Haven CC0; Inkscape/Krita/GIMP/Blender/ComfyUI GPL-3.0 (authoring tools); InvokeAI Apache-2.0 (github.com/invoke-ai/InvokeAI); Krita AI Diffusion GPL-3.0 (github.com/Acly/krita-ai-diffusion); FLUX.1 schnell Apache-2.0 (huggingface.co/black-forest-labs/FLUX.1-schnell); FLUX.1 dev non-commercial licence (bfl.ai/legal/non-commercial-license-terms); Qwen-Image Apache-2.0 repo (github.com/QwenLM/Qwen-Image; note Qwen-Image-2.1 is research-only per its model card); Pillow HPND; libwebp BSD-3; oxipng MIT; PhotoSwipe MIT; Splide MIT; Fancybox GPLv3/commercial (avoid); Playwright Apache-2.0; axe-core MPL-2.0 (dev-only); pixelmatch ISC. Licence facts can change; pin and archive the licence text with any adopted asset/tool.

## Appendix B — Assumptions and limits of this spike

- **No images were generated and no mockup branches/files were created**; this is a report. Mockup coordinates/sizes are estimates from code and arithmetic, not in-engine measurements.
- **All visual directions, palettes, layout numbers, prompt text, and effort estimates are Proposed.** Effort figures are rough planning units, not commitments.
- **Cutover state:** the report assumes the reset alpha pool (65 cards, 10 Leaders, 10 Doctrines, 13 keywords, 2 tokens) is the target; at the audited revision the site/runtime defaults still show legacy content and must be regenerated at cutover.
- **Licence facts** in §2.7/Appendix A are a planning summary, not legal advice; verify current terms and archive licence text before shipping. Repository licence U-01 remains undecided and should be settled before any non-permissive asset/tool is adopted.
- **Font metrics and text fitting** depend on the final OFL fonts; tests should assert all alpha card names/keywords/rules fit at the specified minimum sizes before accepting the font choice.

