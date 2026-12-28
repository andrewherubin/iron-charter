# Visual Decision Record — Black-Plate Charter Table

**Date:** 2026-12-28
**Status:** Accepted (designer/lead review decision) — resolves the Proposed items VD-01..VD-12 of [`00-VISUAL_ROADMAP.md`](00-VISUAL_ROADMAP.md) with the review adjustments below.
**Authority:** This file is the authoritative decision record for the visual direction and Phase 0 implementation. The five source reports and `00-VISUAL_ROADMAP.md` remain the detailed technical/art specifications; where the review adjustment changes a budget or production-timing rule, this record wins.
**Related:** [`00-VISUAL_ROADMAP.md`](00-VISUAL_ROADMAP.md) · [`VISUAL_PIPELINE.md`](VISUAL_PIPELINE.md) · [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md) · repository [`DECISIONS.md`](../../DECISIONS.md) (U-01 remains Unresolved) · implementation `data/visual/*`.

## 1. Classification

Using the repository `DECISIONS.md` labels:

- **Established (2026-12-28 designer/lead review):** the **Black-Plate Charter Table** direction and VD-01..VD-12 are accepted, subject to the adjustments in §3.
- **Established (scope guard):** no bulk card illustration production now; a small 10-image style pilot comes only after content/mechanic direction settles, before any Wave 1/2 (85 images) or full 57-standee rollout.
- **Implementation choice:** file layout, concrete tool internals, generated token names, schema shapes, pipeline statuses and fallback identifiers documented in `VISUAL_PIPELINE.md` and implemented in `tools/`.
- **Unresolved:** **U-01** (repository/asset licence) remains open; project-original art stays `license: pending-U-01`. The designer must settle U-01 (and update the U-10 wording in repository `DECISIONS.md`) before public commercial distribution. This record is not legal advice; re-verify licences/terms at download time.

## 2. Accepted direction

**Black-Plate Charter Table** — gaslit war-room table in a dark-industrial capital; limited-ink lithograph/institutional frames for cards and art; orthographic 2D Charter Table playfield; chunky painted-miniature **Charter Miniatures** standees on a shared 3D stage behind authoritative 2D plates; **Ledger & Lever** state-first motion; magic as one arcane accent plate tied to a drawn source; neutral five-socket Charter Seal; the capital is contested, never owned.

The four expressions and pillars in `00-VISUAL_ROADMAP.md` §1 are accepted as written. No alternative direction from the spikes is adopted.

## 3. Review adjustments (binding)

### 3.1 Budget caps adjusted up

Caps in `data/visual/budgets.json` supersede the §3.8 table in `00-VISUAL_ROADMAP.md` for these classes:

| Budget class | Roadmap §3.8 value | Accepted value (2026-12-28) |
| --- | ---: | ---: |
| Card/Leader/Doctrine runtime art (85 entries + tokens/back) | <= 20 MB | **<= 24 MB** |
| Web art (85 x 2 derivatives) | <= 6.5 MB | **<= 9 MB** |
| `site/` Pages artifact | <= 8 MB alpha / <= 10 MB launch | **<= 12 MB alpha / <= 14 MB launch** |
| Tracked repository payload | <= 50 MB alpha / <= 75 MB launch | **<= 70 MB alpha / <= 90 MB launch** |
| Shell + environment + faction kits + UI + frames + icons + emblems + fonts | <= 7 MB | **<= 8 MB** |
| Standees (GLB) | pilot <= 1 MB; full <= 4 MB | **pilot <= 1 MB; full <= 4 MB** (unchanged) |
| VFX sheets | <= 1.6 MB | **<= 1.6 MB** (unchanged) |
| Audio (if approved) | <= 2 MB alpha | **<= 2 MB** (unchanged) |
| Steady-state UI texture VRAM | <= 64 MiB | **<= 64 MiB** (unchanged) |
| Total VRAM with standees | <= 96 MiB steady / <= 128 MiB hard | **<= 96 MiB steady / <= 128 MiB hard** (unchanged) |

**Per-file hard caps and averages stay as `00-VISUAL_ROADMAP.md` §3.2:**

| Derivative | Dimensions | Average / hard cap |
| --- | --- | --- |
| Illustration runtime small | 512x448 WebP opaque | <= 55 KB avg / **90 KB hard** |
| Illustration runtime zoom | 1024x896 WebP opaque | <= 180 KB avg / **260 KB hard** |
| Web thumb | 320x280 WebP opaque | <= 25 KB avg / **30 KB hard** |
| Web dialog | 512x448 WebP opaque | <= 65 KB avg / **90 KB hard** |

Also unchanged: single committed file <= 1 MB hard; standee per-file caps token <= 10 KB / line <= 30 KB / leader <= 60 KB; font file <= 120 KB, font family budget <= 0.8 MB (current 8 WOFF2 weights = 501,044 bytes + 17,503 bytes of LF-normalized OFL texts; no TTF fallback needed); 4-8 VFX sheets <= 200 KB each; mono OGG one-shots <= 80 KB. Units are decimal KB/MB (1,000 / 1,000,000 bytes) per `budgets.json`; VRAM is MiB (1,048,576 bytes).

### 3.2 No bulk illustration production now

- **Do not bulk-produce card illustrations now.** Cards, content IDs/names and mechanics are being iterated/redesigned with the new engine mechanics.
- Phase 0 delivers the style/pipeline foundation only; later, after content/mechanic direction settles, produce a **small 10-image style pilot** (per `00-VISUAL_ROADMAP.md` WP-2.2) before any bulk Wave 1/2 (85 illustrations) or full 57-design standee rollout.
- Setup/board/card-frame procedural shell work (Phases 0-1) can proceed in parallel.
- The asset pipeline is **content-ID-driven** and resilient to card additions/renames/changes:
  - descriptors/prompts live under `data/visual/source/<kind>/<id>.yaml` and `data/visual/prompts/<kind>/<id>.md`;
  - content-bound descriptors are validated against the live compiled manifest (`data/generations/gen-01/manifest.json`) and fail lint when stale/unknown;
  - content with no descriptor or non-approved status resolves to the designed **procedural Charter-plate fallback** (never blank/error); missing descriptors are coverage warnings, not failures;
  - no legacy-ID art or models; legacy/face-down reserved IDs are rejected by the pipeline.

### 3.3 Standees remain a committed pilot target

- **Charter Miniatures** standees remain a committed target, gated through the Phase 1 blockout pilot and Phase 2 13-GLB pilot; no bulk full 57-design production yet.
- One shared `SubViewport` 3D stage behind the 2D arena; 2D standee plates remain authoritative for hit targets, state, hover zoom and accessibility.
- Fallback ladder: `auto`/`on` live stage -> baked 8-yaw sprite fallback (Option D) -> `blockout` primitives -> `off`/headless 2D cards; hidden/face-down cards never render standees.
- **No Godot addons in Phases 0-3** (engine built-ins only; no autoloads).

### 3.4 AI split policy, licensing and motion accepted

- **AI split policy accepted (VD-05):**
  - Shell/brand assets — **emblems, icons, frames, card back, Charter Seal, UI, environment/mats, standees, VFX, audio, fonts** — are original vector/procedural/Blender-kitbash/authored work; **no generative AI in shipped finals**.
  - Card/Leader/Doctrine/Token **illustrations** may be **AI-assisted** using local permissive models (FLUX.1 schnell Apache-2.0, FLUX.2 klein 4B Apache-2.0 if confirmed at checkpoint, Qwen-Image original Apache-2.0; SDXL base/OpenRAIL++ or SD1.5 only as 4 GB-VRAM fallback with recorded restrictions) with **mandatory human/Krita finishing**, fixed style lock, provenance and designer batch approval. Optional paid human commission remains a designer budget choice/fallback.
  - Forbidden: hosted free tiers, FLUX dev, research/community-capped models, uncleared LoRAs, living-artist/studio/franchise prompts, real-world insignia/flags.
- **Licensing accepted (VD-06):** licence-agnostic allowlist — original, CC0, OFL-1.1, MIT/ISC/Apache-2.0/BSD (notices), CC-BY 3.0/4.0 (attribution) — pending **U-01**. No NC/SA/ND/GPL/AGPL assets or copied code; no LFS; masters/candidates stay in ignored `art-source/`; derivatives only in git; `data/visual/LICENSES.json` + future `THIRD_PARTY_NOTICES.md`/`CREDITS.md` + in-game/site credits.
- **Fonts accepted:** one four-family OFL 1.1 stack — **Barlow Condensed SemiBold/Bold; IBM Plex Sans Regular/SemiBold; IBM Plex Mono Medium/SemiBold; Source Serif 4 SemiBold/SemiBold Italic** — static weights, 8 files, shipped with OFL texts. Original vector glyphs for all 13 keywords, 6+1 types, 5 emblems and counters; game-icons.net CC-BY only as interim/support if ever used.
- **Motion accepted (VD-07/VD-08):** Ledger & Lever **state-first** motion, source -> transit -> landing/delta, one beat per cause, skippable, Speed Normal/Fast(2x)/Instant, Motion Full/Subtle/Off (Off = reduced motion), Flash reduction + Shake toggles, ArtDetail tiers, Standees mode; state updates immediate, no Engine.time_scale hit-stop, no over-animation; tier expressed as physical hardware, restrained Elite/Leader sheen <= 8 % and off in reduced motion.
- **Shell/audio/scope accepted:** full **Charter Table** shell scope (top rail, Charter Line + neutral five-socket Charter Seal, organization plate + Life Seal + counters, support rail with Processed adjacent to gauges, pile objects, hand fan, Command Dock, Setup dossiers, Match Record folio, Decision Docket modals) in vector/procedural form in Phase 1; faction kit art Phase 2. Reserved/deferred: dual-faction frames, Infrastructure static props, alt arts, deckbuilder/lobby shells, live 3D table, animated key art, extra Generations, addons. Audio: placeholder CC0/jsfxr one-shots through hooks in Phase 2/3 if enabled; no music/ambient bed in alpha.

## 4. Phase 0 implementation consequences (this work package)

- Accepted tokens/data: `data/visual/style/palette.json`, `data/visual/style/typography.json`, `data/visual/budgets.json`, `data/visual/LICENSES.json`, `data/visual/style/style-guide.md`, `data/visual/style/prompt-template.md`.
- Single-source generated tokens: `python tools/build_visual_tokens.py` writes `src/ui/ui_tokens.gd` (`class_name UiTokens`) and `site/assets/tokens.css`; `--check` is in `quality-gate`. Values match `00-VISUAL_ROADMAP.md` §1.5, §2 rows 3-4, §3.1, §3.3.
- Fonts: 8 upstream WOFF2 files + 4 OFL texts under `assets/fonts/`, fetched and verified by `tools/fetch_fonts.py` (pinned commits, bytes, SHA-256). Current total: **501,044 bytes** for fonts (plus 17,503 bytes LF-normalized OFL texts = 518,547 bytes), within the 0.8 MB target and 120 KB per-file cap.
- Asset pipeline MVP: `tools/asset_new.py`, `tools/asset_build.py`, `tools/asset_lint.py`, optional `tools/asset_review.py`; schemas under `data/schemas/visual/`; manifest compiled to `data/visual/visual-manifest.json`; CI gates `asset_build.py --check` and `asset_lint.py --check --stats` run before Godot import; tests under `tools/tests/test_asset_*.py` / `test_visual_*.py`.
- No UI rendering files changed in this work package (Phase 1 integrates `UiTokens`, fonts, `UiVisualCatalog` and the Charter Table shell); no rules/content/deck changes; no bulk images, standees, or VFX yet.

## 5. Remaining designer/lead items

1. **U-01:** repository/asset licence; original project art remains `pending-U-01` until decided. Update U-10 wording to match accepted art direction.
2. **Content/mechanic direction:** freezes IDs/names enough for the post-direction 10-image pilot and later Wave 1/2; pipeline tolerates additions/renames with placeholder fallback, but renamed content invalidates stale descriptors until cleaned up.
3. **Style pilot:** approve the 10-image pilot after content direction (style lock `black-plate-charter-v1`), then Wave 1 (45) / Wave 2 (40).
4. **Standee pilots:** Phase 1 blockout go/no-go and Phase 2 13-GLB pilot approval.
5. Optional: commission budget for Leaders/card back/frames; audio scope VD-10.
6. Verify font rendering/import metrics in Godot 4.8 during Phase 1 shell work (WOFF2 files are present and verified; `UiTheme`/custom-draw wiring is a Phase 1 task).
