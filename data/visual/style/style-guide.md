# Iron Charter Style Guide — Black-Plate Charter Table

**Style version:** `black-plate-charter-v1`
**Status:** Accepted (designer/lead review, 2026-12-28). Authoritative decision record: [`docs/visual-spikes/DECISIONS.md`](../../../docs/visual-spikes/DECISIONS.md). Source specification: [`docs/visual-spikes/00-VISUAL_ROADMAP.md`](../../../docs/visual-spikes/00-VISUAL_ROADMAP.md) and the detailed spikes (`01` cards/art, `02` standees, `03` motion, `04` board, `05` pipeline).
**Machine-readable sources of truth:** [`palette.json`](palette.json) and [`typography.json`](typography.json). Generated outputs: `src/ui/ui_tokens.gd` and `site/assets/tokens.css`.

## 1. Identity in one paragraph

Iron Charter is a **gaslit war-room table in a dark-industrial capital where contested charters are argued with limited-ink lithograph plates, institutional frames, and chunky painted-miniature crews** — print-sharp artefacts on a warm, legible table; heavy, legible, mechanical motion; magic as a second light source, never a neon skin.

The four expressions of the identity:

| Expression | What it is |
| --- | --- |
| **Cards and art — Black-Plate Charter** | Limited-ink industrial lithograph / wood-engraving: soot keyline, one midtone plate, one faction colour plate, **one** luminous arcane plate; mounted in diegetic institutional frames (enamel, riveted steel, blueprint vellum, ledger cloth, torn poster stock). |
| **Board — The Charter Table** | Orthographic 2D playfield on a gaslit war-room table: neutral five-socket **Charter Seal**, **Charter Line** spine, each side a **faction desk kit** (~70 % primary material, ~30 % coalition pin/stripe), physical pile/resource metaphors, calm-zone mats. |
| **Pieces — Charter Miniatures** | Deployed Units, Leaders and tokens stand as chunky 2.5–3-head tabletop miniatures on faction-shaped plinths in one shared 3D stage behind the 2D arena; the 2D **standee plate** and hover zoom stay authoritative. |
| **Motion and feel — Ledger and Lever** | State is immediate; motion explains the delta. State-first, source -> transit -> landing/delta, one beat per cause, skippable, speed-controlled, reduced-motion aware; weighty mechanical easing, no gimmick loops. |

## 2. Pillars (every visual decision must serve these)

1. **Institution first.** Every object looks *issued by an organisation* — stamped, filed, plated, sealed, ruled. Factions are materials and procedures, not hue swaps.
2. **Consequence, visibly told.** A card or beat answers *what is happening, to what, from where, how much* — across the whole board, not in a tooltip.
3. **A city where magic is infrastructure.** One arcane accent plate per picture, tied to a drawn source (seal, conduit, wire, ledger, drum, coin); magic is ordinary utility, never a rare sparkle or a neon wash.
4. **Well-made artefacts, not a casino.** Tactile print sharpness, restrained brass sheen; no gacha foil, no rainbow holo, no 3D card tilt.
5. **Readable before it is rich.** Cards and text are the brightest, sharpest elements; calm zones under text (background luminance variation <= ~8 %); colour is never the only cue (shape + icon + label).
6. **The capital is contested, never owned.** Neutral five-socket Charter Seal; no faction flag on the skyline or centre; victory stamps the match-record folio, not the city.
7. **Rules-free and leak-proof by construction.** Art/frames/motion read projected `PlayerView`/presented fields only; art is keyed in presentation manifests (never in content definitions or hashes); hidden/face-down cards never resolve art, names, sounds, or standees.

**Mood:** lamplit, weighty, institutional, contested, legible. Gaslight-warm key light on charcoal-blue steel, brass, vellum, enamel and smoked glass; one cold teal arcane fill; rich material contrast against soot; serious, political, occasionally wry (ledgers and cudgels, not gore or misery). Printmaking and civic hardware, **not** Victorian pastiche.

## 3. Illustration rules — Black-Plate Charter

| Principle | Rule |
| --- | --- |
| **Plate count** | 1 black/soot keyline plate + 1 midtone (warm grey/vellum shadow or deep faction shadow) + 1 faction colour plate + **one** luminous arcane/accent plate. Every illustration must read as shape blocks at 100 px. |
| **Line** | Confident engraved/lithographic contour, 2–4 px at 1024x896 zoom scale (~1–2 px at 512), thicker on silhouette edges, selective hatching only in shadow. |
| **Value** | Three clear values plus glow: light focal area (face, seal, flame, blade) against a dominant dark/mid field. No full-image low-contrast murk. The focal point must survive a 22 px thumbnail and the 64x56 blur read test. |
| **Colour** | Muted field colours (~60 % of image), one saturated faction colour (~20–25 %), one arcane/ember accent (~10–15 %); no rainbow casts; skin/wood/steel are desaturated warm/cool neutrals. |
| **Light** | One physical key light (furnace, gas lamp, window, flare, overcast) plus optional arcane rim/fill from glyphs. Arcane light is always tied to a drawn source. |
| **Texture** | Subtle plate grain/paper tooth, halftone dots or dry-brush speckle in midtones; **never** over text wells or faces; clean edges on frames. |
| **Composition** | One subject or tight group occupying 60–75 % of frame; clear silhouette against a lighter/darker backdrop; action verb visible (counting, hauling, aiming, signing, marching, wiring); camera at human eye level except Infrastructure (low angle for scale). |
| **Text in art** | **No readable generated lettering.** Use abstract glyph marks, tally strokes, seals and signage shapes; all real text is drawn by the UI/vector layer. |
| **Species** | Humans, dwarves, elves, goblins, constructs, dragon-blooded/drakes, gargoyles and bound elementals appear across all factions as staff, crews, officers, clerks, brokers and citizens — never species-locked to a faction. |
| **Suffix consistency** | Every illustration prompt ends with the same style lock and negative list; palette hexes come from the faction table; type template comes from the card type. |

### 3.1 Faction visual systems (canonical, mirrors `palette.json`)

| Faction | Deep / mid / light plate | Arcane plate | UI signal accent | Secondary + paper materials | Material / frame language | Motifs | Key light | Emblem / pip / standee base |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Government** ("Law made real") | `#11273F` / `#2E5B86` / `#7FB3DD` | **Wardlight** `#C8ECF2` | `#8CC7EF` | brass `#C89A4D`, wax red `#A6372F`, vellum `#E7DCC4` | Stamped blue enamel, brass rules, red wax seals, stamped vellum; double-ruled charter border | Ministries, chimneys, clock-tower hearts, iron gates, courtrooms, census rolls, scales, charter-stones | Cold clerestory/gas-arc; hard courtroom shadows; wax red as small warm accent | **Charter Gate** (pediment + columns + seal) / hexagon enamel roundel / **square plinth** |
| **Military** ("Organized force") | `#1E261F` / `#5A6A4E` / `#AEB89A` | **Signal-fire** `#FFE08A` | `#E07070` | gunmetal `#3B434C`, signal vermilion `#C44A32`, khaki `#C9B98E` | Parkerised steel edges, olive canvas/webbing, field-manual pages, serial plates; no polished gold | Ramparts, earthworks, signal towers, drums, watch-fires, drill yards, **abstract rampart/chevron sigils only** | Overcast field + smoke/flare; signal red/orange hard accent against olive-grey | **Rampart Shield** (shield + three-step rampart + chevron) / shield-chevron pip / **hex plinth** |
| **Industry** ("Productive conversion") | `#2C1A12` / `#D27A2E` / `#F3B45F` | **Aether-blue** `#6AD4F0` | `#F59E5B` | soot `#13161A`, steel `#6F7B87`, blueprint cyan `#86C7D9`, hazard chalk `#E9DEC6` | Riveted iron plate, copper/firebrick, gauge bezels, blueprint-vellum text well, chalk marks | Smokestacks, cranes, treadle wheels, boilers, gear-tooth halos, rune-stamped plates, bound elementals, constructs | Furnace orange from below + cold conduit blue; embers in smoke; warm rim on workers | **Gear-Halo** (12-tooth ring + keystone) / gear-hex pip / **cog/gear-ring base** |
| **Commerce** ("Exchange and obligation") | `#0E2928` / `#2F8A80` / `#7EC9BD` | **Gilt-verdant** `#9FE8B8` | `#F2D975` | brass `#C89A4D`, burgundy `#7A2E3A`, ledger cream `#E8DCC2` | Teal ledger cloth, brass corner protectors, burgundy ribbon, ruled ivory paper, wax seals | Counting houses, ledger-engines, coin-scales, promissory notes, tolls, vaults, canal barges | Warm lamplight in dark panelled rooms, banker-lamp pool; soft brass reflections | **Charter Coin** (receivership diamond + balance bars + coin dot) / diamond pip / **coin-diamond plinth** |
| **Underworld** ("Favors and leverage") | `#1D1324` / `#7A3F78` / `#C39AD0` | **Cipher-violet** `#C693FF` | `#B49BF2` | copper `#C57C49`, gaslight gold `#D8B45E`, soot `#0D0B10`, bone paper `#D9CDBB` | Torn poster stock, black wax seals, cheap copper rivets, greasy paper, knotted wire, ragged edge motif | Docklands, wharf pilings, lantern rows, masked couriers, cipher wire, hollow coins, black ledgers | Single low amber gas lamp, deep plum pools, rim-lit silhouettes, thin smoke veils | **Hollow Eye** (tally-stroke eye around a hollow coin) / hollow circle pip / **irregular shard/octagon base** |

Species are secondary to faction identity. Tokens are neutral: **Citizen** = warm neutral vellum/round disc; **Conscript** = steel slip / red-orange cap + vermilion chevrons + `CANNOT BLOCK` / `MUST ATTACK` capability icons.

### 3.2 Card types and visual language

| Type | Frame architecture | What the picture depicts | Camera / composition default |
| --- | --- | --- | --- |
| **Unit** | Field Plate: chamfered rectangle, metal corners, standard text well | A character, tight crew, construct or creature doing its institutional job; role prop and hands clearly readable; faction environment behind | Eye-level or slight low angle; one dominant figure/group at 55–70 % of frame |
| **Infrastructure** | Plant/Blueprint Plate: heavy foundation bar, corner gussets, faint blueprint grid in text well | A place or machine as protagonist (mill, bureau, counting house, signal relay, tribunal, ledger-engine, backroom) with tiny workers/lamps for scale | Low-angle establishing shot; subject spans 50–70 % of frame; strong silhouette |
| **Directive** | Dispatch/Writ: clipped/folded top-right corner, vellum well `#E9DEC6` / ink `#17130E` | The instrument of policy in action: writ, notice, order or poster being issued/enforced; bold central object + seal; abstract tally strokes only | Object-centred poster vignette; central document fills 35–55 % of frame |
| **Operation** | Sealed Dossier: clasp border, tamper-evident seal, recessed window | A hidden plan, ambush or trap about to spring: quiet place, implied trigger and threat discoverable on second look; no gore, no resolved action | Slightly high or over-the-shoulder tension; strong negative space |
| **Leader** | Command Portrait: crest/rosette, heavier name ribbon, art breaks inner frame, larger P/T plaque | Waist-up/three-quarter command portrait in a seat of power with signature prop and faction architecture behind | Figure fills 60–75 % of frame; face in upper-middle third; distinct silhouette per Leader |
| **Doctrine** | Charter Broadside: engraved side ornament, vellum well, top crest pendant, persistent ornament band | A manifesto/emblem/iconographic scene embodying the strategic idea; symbolic, not a character portrait and not a literal rules diagram | Poster/tarot-like, near-symmetrical or strong diagonal; centrepiece fills 55–75 % of frame |
| **Token** | Civic Slip: neutral vellum/steel slip, no cost, lighter frame | Citizen: ordinary city people at work/errands (multi-species); Conscript: drilled levies with vermilion armband/chevron and visible must-attack/no-block stance | Simple big-shape portrait/waist-up or small group; clear read at 36 px |

**Tier hardware (no rarity gems, no rainbow foil):** `tier_1` line = single thin keyline + 1 notch; `tier_2` specialist = one brass/steel clasp or one double keyline + 2 notches; `tier_3` elite = double keyline + both top corners clasped + 3 notches + static glint <= 8 % opacity (slow shared sheen sweep only on hover/zoom, off in reduced motion); Leader = command crest/rosette + warm foil sheen on crest/frame (same restrained mechanism).

**Faction pip shapes (distinct in greyscale):** Government hexagon, Military shield/chevron, Industry gear-hex, Commerce diamond, Underworld hollow coin. Generic cost is a brass octagon/rivet with a numeral.

### 3.3 Composition, crop and safe-zone rules (8:7 art aperture)

- Card canvas is **500x700** (5:7); art aperture is **468x409.5** at `x 16–484, y 22–431.5` (**8:7**). Leader aperture is larger (`480x420`, `x 10–490, y 16–436`); Doctrine `448x392`; Token `y 20–410`.
- Deliver illustrations pre-cropped to **8:7** from a master (1600x1400 or 2048x1792). Runtime small **512x448**, runtime zoom **1024x896**, web thumb **320x280**, web dialog **512x448**.
- **Top 30 %** may be covered by the dark top scrim (`#080B10`, 84 % -> 0), cost rail and name bar; use it for sky/architecture/atmosphere — never eyes, faces, seals, signatures or key props.
- **Bottom 6 %** may be touched by the type-band lip/vignette; keep feet, hands and key props slightly above it.
- **Left/right 7 %** are crop/bleed tolerance; keep the primary subject inside the central 86 % width.
- **Primary focal point** (face, seal, main prop, engine core) near **(54 %, 58 %)**, inside the central safe rectangle `x 24–78 %, y 34–88 %`.
- **Leader portraits:** keep face/eyes at `x 30–70 %, y 36–66 %`; shoulders/crest may approach the upper corners.
- **Readability test:** downscale to **64x56**, apply a 1.5 px blur; silhouette and focal light must still be identifiable.
- **Crop guidance for generators:** generate at 4:3 (e.g. 1600x1200) or directly 8:7; if 4:3, compose inside the central 8:7 crop and trim sides in post. Do not generate square and crop top/bottom.
- **No generated text, borders, card frames, logos, UI badges or watermarks.** Frames/type/cost/P-T are always engine/vector rendered.
- **Calm zones:** no texture under text wells; background luminance variation under text <= ~8 %; rules text contrast >= 4.5:1.

### 3.4 Keyword glyphs (13 original vector glyphs, neutral ink/brass)

Original vector glyphs are the permanent set; game-icons.net CC-BY is interim/support only. Glyphs must read at 12 px, use one idea, and pair with the keyword name + `N` (never colour-only).

| Keyword | Glyph concept |
| --- | --- |
| **Muster** | Three figure-dots under a raised banner |
| **Assess** | Scroll with added coin/weight |
| **Warrant** | Rolled writ with seal |
| **Command** | Chevron / bugle knot |
| **Vigil** | Shield with eye/arrow |
| **Breakthrough** | Arrow piercing a line |
| **Mobilize** | Gear with forward chevron |
| **Assemble** | Bell / people ring |
| **Refit** | Crossed wrench/swap arrows over a rivet |
| **Collect** | Coin into ledger slot |
| **Buyout** | Hand / contract swallow |
| **Extort** | Hooked coin / dagger |
| **Fallback** | Broken gear with sprout/people dots |

**Type glyphs (original vector):** Unit diamond rivet; Infrastructure plinth/arch; Directive stamped arrow-bolt; Operation dagger-triangle latch; Leader rosette; Doctrine tablet+seal; Token roundel; Conscript forward chevrons.

**Player counter shapes:** Debt (brass ledger tally/chain, cap 3, projected-lethal `LETHAL` tag), Ward (teal hex plate/ring, uncapped, expires at Start S6), Command (red-brass chevrons, cap 5), Leverage (violet hollow coin/knotted wire, cap 6). Icon + label + value + tooltip always; zero chips ghost/hide without shifting layout.

**Card state cues:** Ready = jade dot/lit seal; Committed/Exerted = 40 % desaturation + grey bar, no rotation; Summoning sick = frost hourglass; Pinned = iron clamp/chain with plum accent; Damaged = crimson slash + remaining toughness on the plate; `+1/+1` = green/brass rivet xN; Attacking = vermilion arrow tab; Blocking = teal shield tab; Used Doctrine = dimmed + `USED` stamp; Conscript flags = cannot-block shield-slash + must-attack arrow.

### 3.5 Palette semantics (mirrors `palette.json`)

- **Materials:** soot `#0B0D11`, graphite `#141A22`, iron `#2B323D`, steel `#7D8A99`, vellum `#E9DEC6`, brass `#C89A4D`, ember `#E3812F` (plus parchment shadow, brass light, ember light). Generic chrome uses brass/steel only; **ember is reserved for primary CTA/active/drop-armed and Industry accents — never generic decoration or amber-tinted section titles.**
- **Surfaces:** ink `#1B1610` / vellum ink `#17130E` on paper; inkwell `#0E1218`; inkwell text `#EDE5D6`; scrim `#080B10`.
- **Semantic:** ready jade `#65B98C`, ward `#5FD6D0`, debt `#FFB85C`, command `#E88F70`, leverage `#C2A3FA`, `+1/+1` buff `#7FEA9E`, danger/damage `#D24B40`, pin `#A27BD0`, life-loss violet-white `#D8CCFF`.

### 3.6 Typography minimums (mirrors `typography.json`)

Four-family OFL 1.1 stack, static weights, Latin, 8 files (WOFF2):

- **Barlow Condensed** SemiBold/Bold — card names, zone/phase labels, buttons, stamps, keyword chips, microcopy, board chrome.
- **IBM Plex Sans** Regular/SemiBold — UI body, rules/reminders, summaries, status/prompts/log.
- **IBM Plex Mono** Medium/SemiBold — P/T alternative, costs, life, counters, seed, counts; tabular numerals.
- **Source Serif 4** SemiBold/SemiBold Italic — Charter titles, Doctrine/Leader names, VICTORY/DEFEAT/Draw, flavor, site H1.

Minimums: **no text below 7 px**; rules/reminder text **>= 12 px floor** (target 14 px, line-height 1.35) on zoom/web/inspector; board body 13–14 px; board chrome labels >= 10 px; contrast >= 7:1 primary and >= 4.5:1 secondary; **no `ThemeDB.fallback_font` in shipped builds** (missing-file fallback only, warned once).

## 4. Anti-goals and negative list (reject in review)

- **No generic steampunk** (everyone in brass goggles/top hats, cogs glued to everything, Victorian London pastiche) and **no generic high fantasy** (chosen-one knights, glowing crystals).
- **No neon cyberpunk / purple-blue SaaS gradients / lime playable bloom**; arcane is one accent plate tied to a drawn source.
- **No gacha energy:** no rainbow/continuous foil, no rarity gems, no slot-machine particle auras, no 3D tilt/parallax on gameplay cards, no loot-box hue logic.
- **No dark-on-dark or tiny-type readability problems:** no 6–8 px rules/status text, no texture under rules text, no full-bleed art competing with names/P-T, no colour-only state.
- **No hidden-information leaks:** no art/alt/tooltip/sound/hover-zoom/standee resolution for hidden or face-down cards; no raw engine events sent to UI/audio.
- **No over-animation:** no unskippable beats, no animation gating state/prompts, no `Engine.time_scale` hit-stop, no per-card idle wobble, no screen-shake stacks or full-screen flashes, no ambient motion behind cards/text.
- **No canonical owner of the capital:** no faction-coloured centre seal, no single faction emblem on the Charter Seal or skyline, no score/ownership track.
- **No real-world flags, insignia, religious/ideological symbols, or living-artist/studio/franchise prompts**; no real-world London/landmark maps; no gore/skulls.
- **No paid dependency, hosted-AI free-tier pipeline, non-permissive model weights, NC/SA/ND/GPL/AGPL assets or copied code, Git LFS, or masters/candidates in Git.**
- **Prompt negative list (mandatory in every illustration prompt):** text, letters, typography, watermark, signature, logo, card frame, border, magic circle template, photorealistic 3D render, glossy digital painting, anime, chibi, cute mascot, neon cyberpunk, steampunk cosplay, brass goggles on everyone, top hat, Victorian street urchin cliche, real-world national flags, real-world military insignia, modern firearms, copyrighted character, gore, extra fingers, deformed hands, blurry mush, low-contrast grey mud, cluttered collage, multiple unrelated scenes, blown-out highlights, lens flare.

## 5. AI, licensing and provenance policy

### 5.1 AI split policy (VD-05)

- **Shell / brand assets: no generative AI in shipped finals.** Emblems, icons, frames, card back, Charter Seal, UI, mats/backdrop, and **standees** are original vector/procedural/Blender-kitbash/code work. AI ideation is permitted only for internal sketches that are not shipped.
- **Card / Leader / Doctrine / Token illustrations: AI-assisted plates allowed** using local permissive models only: FLUX.1 schnell (Apache-2.0), FLUX.2 klein 4B (Apache-2.0 if confirmed at checkpoint), Qwen-Image original (Apache-2.0); SDXL base OpenRAIL++ / SD1.5 only as a 4 GB-VRAM fallback with recorded use restrictions. Mandatory human/Krita finishing and curation, provenance, fixed style lock, 4 candidates per approved asset, and explicit designer batch approval. Optional paid human commission is a designer budget choice, not a dependency.
- **Forbidden finals:** hosted free tiers (Gemini/AI Studio, Bing, Firefly, Leonardo, Canva, Ideogram, Meshy/Tripo/Rodin), FLUX.1/2 dev, Qwen-Image-2.1/research, Stability Community-capped models, uncleared LoRAs/fine-tunes, real-world/copyrighted prompts, gore. Do not mix models mid-batch; pin revision and snapshot licence terms.
- **Content production timing:** do **not** bulk-produce card illustrations now. Cards/mechanics are still being redesigned; produce only the Phase 0 style/pipeline and, later, a small 10-image style pilot after content/mechanic direction settles. Wave 1/2 (85 images) and the full 57-design standee rollout wait for that direction. The asset pipeline is content-ID-driven and generic for missing/unapproved art (procedural fallback plates).

### 5.2 Licensing allowlist (VD-06; U-01 unresolved)

- Allowed inputs: **original project work, CC0, OFL 1.1 (ship licence text), MIT/ISC/Apache-2.0/BSD (notices), CC-BY 3.0/4.0 (author + source + licence + changes recorded)**.
- Forbidden: CC-BY-NC/NC-SA/ND, "free for non-commercial", GPL/AGPL code copied into `src/` or `site/`, unclear-licence packs, paid font subscriptions, system fonts (Segoe UI/Consolas) in shipped files. Offline GPL/AGPL tools (Krita, GIMP, Inkscape, Blender, ComfyUI) are permitted for authoring; their outputs are not automatically GPL.
- **U-01 remains unresolved.** Project-original art carries `license: pending-U-01` until the designer chooses the repository/asset licence. Nothing in this pipeline blocks on that decision, but U-01 must be settled before public commercial distribution. `data/visual/LICENSES.json` is the machine ledger; future phases surface it in `THIRD_PARTY_NOTICES.md`, `CREDITS.md`, in-game Help/About -> Credits & Licenses, and site footer/colophon.
- **Fonts:** all four families are SIL OFL 1.1, shipped as unmodified upstream WOFF2 with their `OFL-*.txt` texts beside them in `assets/fonts/`. Reserved Font Names (e.g. IBM's "Plex") are preserved by not modifying or subsetting the files. Do not sell the fonts.

### 5.3 Provenance minimum (per approved/published asset)

Stored in the descriptor and compiled into `visual-manifest.json`: entity/content ID + derived content metadata; status; source kind (`original`, `ai_assisted`, `hybrid`, `cc0`, `cc_by`, `commissioned`, `procedural`, `ofl`, `third_party`); tool + version; model + revision/hash + licence snapshot URL/date; prompt file; seed/params; reference IDs + rights; master location (`art-source/...`, never committed); human edits/reviewer; derivatives (path, dims, bytes, SHA-256); alt text (required for approved illustrations); `license` (`pending-U-01` or allowlisted SPDX); `license_item_id` for ledger-tracked third-party items; attribution string; approved_by/approved_on/batch. **Only `approved`/`published` entries with complete provenance ship.** Masters, candidates and contact sheets live in ignored `art-source/` / `reports/`; never commit them and never use Git LFS.

## 6. Hidden-information and fallback rules

- Content/asset lookup is by `(kind, content_id)` or asset ID — never by card display name. Content definitions never carry art fields or hashes.
- **Hidden/face-down cards never resolve art, names, sounds, or standees.** Every content-bound entry carries the manifest presentation contract (`hidden_face_down: never_resolve_art_name_sound_standee_for_hidden_or_face_down`).
- Missing, placeholder, planned, pilot, archived or failed art resolves to the designed **procedural Charter-plate fallback** (never blank/error). Standees ladder: hidden skip -> explicit model -> class/faction default -> primitive blockout -> 2D card fallback.
- No legacy IDs (`ind_card_01`, `ind_leader_1`, old token names, etc.) are accepted by the pipeline; reset/live content IDs only.

## 7. Pipeline quick reference

See [`docs/visual-spikes/VISUAL_PIPELINE.md`](../../../docs/visual-spikes/VISUAL_PIPELINE.md) for commands, directory layout, status model, budgets, provenance workflow and CI gates.

```bash
python tools/build_visual_tokens.py
python tools/build_visual_tokens.py --check
python tools/asset_new.py --kind card_art --id gov_u_tax_assessor --status planned
python tools/asset_build.py
python tools/asset_build.py --check
python tools/asset_lint.py --check --stats
python tools/fetch_fonts.py --check
```
