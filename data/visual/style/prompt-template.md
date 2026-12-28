# Iron Charter Prompt Template — Black-Plate Charter v1

**Status:** Accepted 2026-12-28 (Phase 0; VD-05). Use only for **illustration** assets (`card_art`, `leader_art`, `doctrine_art`, `token_art`). Shell/brand assets (emblems, icons, frames, card back, Charter Seal, UI, environment, standees, VFX, audio, fonts) are original vector/procedural/Blender/authoring work — no generative AI finals.

**Slot order (keep stable):**
`[global style lock + medium + lighting + palette anchors] + [faction visual language] + [card subject/action] + [composition/crop/safe area] + [negative prompt]`

**Per-asset prompt files:** `data/visual/prompts/<kind>/<id>.md` (scaffolded by `tools/asset_new.py`). Every prompt file records the rendered prompt, negative prompt, model/version, seed/params, references/rights, human finish notes, and iteration notes. All source text and style cues live in [`style-guide.md`](style-guide.md); palette hex values come from [`palette.json`](palette.json).

`tools/asset_new.py` parses the `<!-- block:name -->` sections below. Keep marker names stable; changing the template starts a new style version and requires a new style pilot review.

---

## Global style lock (append to every illustration prompt)

<!-- block:style_lock -->
STYLE LOCK - "Black-Plate Charter" v1:
limited-edition industrial lithograph and wood-engraving, dense soot-black ink keyline,
one flat midtone plate, one limited faction colour plate, one small luminous arcane accent plate,
confident slightly rough engraved contours, selective hatching in shadows,
visible fine paper tooth and subtle halftone grain, off-register print charm,
clear three-value composition, strong readable silhouette, one physical key light plus one arcane rim light,
muted field colours with one saturated faction accent, no text, no lettering, no border, no card frame.
<!-- /block:style_lock -->

## Negative prompt (mandatory)

<!-- block:negative -->
NEGATIVE:
text, letters, typography, watermark, signature, logo, card frame, border, magic circle template,
photorealistic 3D render, glossy digital painting, anime, chibi, cute mascot, neon cyberpunk,
steampunk cosplay, brass goggles on everyone, top hat, Victorian street urchin cliche,
real-world national flags, real-world military insignia, modern firearms, copyrighted character,
gore, extra fingers, deformed hands, blurry mush, low-contrast grey mud, cluttered collage,
multiple unrelated scenes, blown-out highlights, lens flare.
<!-- /block:negative -->

## Faction style blocks

### Government

<!-- block:faction_government -->
GOVERNMENT - Law made real: official blue enamel (#2E5B86) and brass (#C89A4D) with red wax (#A6372F) on warm vellum (#E7DCC4); gas-arc and cold clerestory light, hard courtroom shadows; cyan-white Wardlight (#C8ECF2) geometric seal rings and legal glyphs as the only magic light; motifs: ministry chimneys, clock towers, iron gates, charter stones, writs, columns and scales; institutional, orderly, imposing, never royal or religious.
<!-- /block:faction_government -->

### Military

<!-- block:faction_military -->
MILITARY - Organized force: field olive (#5A6A4E) canvas and parkerized gunmetal (#3B434C) with khaki (#C9B98E) and small vermilion signal marks (#C44A32); overcast field light, smoke, low watch-fires; pale signal-gold (#FFE08A) resonance rings from rune-cut drums and horns as the only magic light; motifs: ramparts, signal towers, earthworks, banners with abstract rampart/chevron sigils, mixed-species ranks; pragmatic, disciplined, no real-world national or ideological symbols.
<!-- /block:faction_military -->

### Industry

<!-- block:faction_industry -->
INDUSTRY - Productive conversion: soot-black iron (#13161A) and firebrick with foundry ochre/molten orange (#D27A2E) and blueprint cyan (#86C7D9); furnace glow from below, sparks and smoke; cold aether-blue (#6AD4F0) rune-lit conduits, bound elementals and speaking engines as the only magic light; motifs: smokestack forests, cranes, gears, pressure gauges, treadle wheels, blueprint grids, chalk marks, constructs at work; loud, warm, ingenious, relentless.
<!-- /block:faction_industry -->

### Commerce

<!-- block:faction_commerce -->
COMMERCE - Exchange and obligation: verdigris teal (#2F8A80) ledger cloth and dark wood with brass (#C89A4D), burgundy (#7A2E3A) ribbon and ledger cream paper (#E8DCC2); warm banker's-lamp pools and cool green-grey window light; glowing gilt-green (#9FE8B8) contract ink, ledger lines and coin-scale weights as the only magic light; motifs: counting houses, ledger-engines, coin-scales, sealed contracts, vaults, warehouse cranes, canal barges; prosperous, precise, quietly coercive.
<!-- /block:faction_commerce -->

### Underworld

<!-- block:faction_underworld -->
UNDERWORLD - Favors and leverage: plum-black (#1D1324) night, torn poster stock, cheap copper (#C57C49) and amber gaslight gold (#D8B45E); single low gas lamp, wet cobbles, smoke pools and rim-lit silhouettes; violet cipher (#C693FF) glyphs on knotted wire, hollow coins and stolen ledgers as the only magic light; motifs: wharves, lantern rows, tallyhouses, masks, black wax seals, cipher marks, long shadows; street-level, intimate, tense, never ethnic or exoticised.
<!-- /block:faction_underworld -->

## Card-type templates

### Unit

<!-- block:type_unit -->
UNIT ILLUSTRATION: a character/crew/construct of the faction doing a concrete institutional job, eye-level camera, one dominant figure or tight group occupying 55-70% of the frame, role prop and hands clearly readable, faction environment behind, one physical key light, clear silhouette.
<!-- /block:type_unit -->

### Infrastructure

<!-- block:type_infrastructure -->
INFRASTRUCTURE ILLUSTRATION: the place or machine is the protagonist, low-angle establishing shot of a structure or arcane engine spanning 50-70% of the frame, tiny workers and lamps for scale, strong architectural silhouette, one working magical element integrated into the machinery.
<!-- /block:type_infrastructure -->

### Directive

<!-- block:type_directive -->
DIRECTIVE ILLUSTRATION: poster-like object-centred vignette of an official instrument in action - a stamped writ, notice, sealed order or propaganda broadside at the centre with its immediate consequence implied; bold shape of paper, seal and wax; abstract tally strokes only, no readable text.
<!-- /block:type_directive -->

### Operation

<!-- block:type_operation -->
OPERATION ILLUSTRATION: quiet, tense trap or hidden plan about to trigger - a place with one concealed mechanism, wire, latch or waiting silhouette; slightly high or over-the-shoulder view, strong negative space, amber or signal light pools, no gore, no visible text.
<!-- /block:type_operation -->

### Leader

<!-- block:type_leader -->
LEADER PORTRAIT: waist-up/three-quarter command portrait, figure occupying 60-75% of the frame, face near the upper-middle third, signature prop and seat of office, faction architecture and power detail behind, dramatic single key light with a small arcane rim light, completely distinct silhouette and pose.
<!-- /block:type_leader -->

### Doctrine

<!-- block:type_doctrine -->
DOCTRINE BROADSIDE: symbolic poster/tarot composition with one conceptual centrepiece - object, structure or landscape embodying the strategic idea - near-symmetrical or strong diagonal, no single hero portrait, space for a seal/crest, poster clarity, ink plates and one arcane plate.
<!-- /block:type_doctrine -->

### Token

<!-- block:type_token -->
TOKEN ILLUSTRATION: simple, low-detail civic portrait or small group with a big readable shape at 36 px; Citizen shows ordinary multi-species city residents at work or errands in neutral vellum/steel tones; Conscript shows drilled levies with vermilion armbands/chevrons and a visible must-attack/no-block stance; neutral paper/steel frame, avoid heavy faction materials and clutter.
<!-- /block:type_token -->

## Composition / crop / safe area (append to every illustration prompt)

<!-- block:composition -->
COMPOSITION / CROP / SAFE AREA:
8:7 art aperture, center-safe composition for an 8:7 crop; primary focal point near (54%, 58%) inside x 24-78%, y 34-88%;
top 30% may sit under a dark scrim/name bar - keep it to sky/architecture/atmosphere, never faces, eyes, seals, signatures or key props;
keep feet/hands/key props above the bottom 6%; keep the primary subject inside the central 86% width;
Leader eyes/face at x 30-70%, y 36-66%; one clear silhouette and focal light readable at 64x56 with 1.5 px blur;
no readable text, lettering, borders, card frames, UI badges, logos or watermarks; master 1600x1400 or 2048x1792 PNG, delivered pre-cropped 8:7.
<!-- /block:composition -->

## Shell / brand / non-illustration policy

<!-- block:shell_policy -->
SHELL / BRAND POLICY:
Original vector, procedural, Blender-kitbash or authored work only - no generative AI finals for emblems, icons, frames, card back, Charter Seal, UI, environment, standees, VFX, audio or fonts.
No real-world flags, military insignia, religious/ideological symbols, trademarks, living-artist/studio/franchise references, or real-world landmark maps.
The capital is contested, never owned: the Charter Seal uses five equal unlit sockets and no faction emblem; do not bake readable text, logos or UI labels into art.
Record provenance (author, tool, licence, files, hashes) in the descriptor and LICENSES.json; original project art stays license: pending-U-01 until U-01 is resolved.
<!-- /block:shell_policy -->

## Provenance fields to record before any candidate becomes approved

- Tool / version and model / revision / hash (AI-assisted or hybrid only); licence snapshot URL and date.
- Prompt file path, seed and params, reference IDs + rights (no living artists, studios, franchises or copyrighted characters).
- Master location under ignored `art-source/` (never committed; no masters/candidates/LFS in git).
- Human finishing / Krita edits, reviewer, approval date and batch.
- Alt text for approved illustrations (required, concise visual description, no rules text).
- Derivative files produced by the build pipeline (512x448 and 1024x896 runtime WebP; 320x280 and 512x448 web WebP) with bytes and SHA-256 recorded in the compiled manifest.
