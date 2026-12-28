# Iron Charter Visual — Implementation Status

**Updated:** 2026-12-28
**Authority:** [`DECISIONS.md`](DECISIONS.md) (accepted VD-01..VD-12 + review adjustments) · [`00-VISUAL_ROADMAP.md`](00-VISUAL_ROADMAP.md) · [`VISUAL_PIPELINE.md`](VISUAL_PIPELINE.md)

## Summary

Phase 0 foundations are **implemented and gated** (tokens/palette/typography, fonts, style guide/prompt template, asset descriptor/build/lint/review pipeline, schemas, tests, CI steps, docs). **Phase 1 slice landed:** `UiTheme` now consumes `UiTokens` palette/semantic tokens and the eight OFL font roles (verified loading WOFF2 in Godot 4.8), `UiCardWidget` renders the approved 5:7 face / 8:7 art aperture / ledger plates through pure `UiCardLayout` + `UiCardArtPlate`/`UiCardFaceRenderer`/`UiCardBackRenderer` helpers (procedural Charter-plate fallback, no card art), and the Charter Table shell has tokenized top rail (no `ARENA PLAYTEST`), board sections, six-phase Charter Line with neutral five-socket `UiCharterSeal` and active-side lamp, resource/pile support rail with Processed adjacent to gauges, hand desk, game-over folio, and Ledger & Lever pacing/reduced-motion helper hooks. **No bulk illustrations, standees, VFX or rules/content changes** were made. Remaining Phase 1 work: feedback director/sequencer, standee blockout pilot, readability/accessibility matrix, modal/setup full dossier pass, and the rest of WP-1.1..1.6 below. Phases 2-3 remain pending; content/mechanic direction must settle before the 10-image style pilot and any Wave 1/2 illustration or full 57-standee rollout. The visual checks follow the approved **test-loop speed** direction: fast standalone token/manifest/lint steps (~2.0-2.5 s total with no image assets; target <= 5 s, no Godot/network/Pillow), default tests on tiny synthetic fixtures, and rendered/real-image/perf checks opt-in/deep/nightly/manual only (see `VISUAL_PIPELINE.md` section 11).

## Phase 0 — Foundation & lock

| WP | Status | Delivered / notes |
| --- | --- | --- |
| **WP-0.1 Direction lock & style-frame proofs** | **Decision lock complete; mock/pilot proof deferred** | `DECISIONS.md` records accepted Black-Plate Charter Table direction and review adjustments (budgets, no bulk art, standees committed pilot, AI/licensing/motion). Bulk/model-proof work intentionally not run; later small 10-image style pilot only after content/mechanic direction. |
| **WP-0.2 Source of truth: tokens, fonts, style guide** | **Complete for tokens/fonts/style; wireframes/85 briefs deferred** | `palette.json`, `typography.json` -> generated `src/ui/ui_tokens.gd` + `site/assets/tokens.css` (`--check` + parity tests); 8 static OFL WOFF2 weights + 4 OFL texts (501,044 + 17,503 bytes) in `assets/fonts/` via pinned `tools/fetch_fonts.py`; `style-guide.md`, `prompt-template.md`; `UiTokens` boundary/value tests. Board/card wireframes and 85 per-card art briefs wait for content direction/Phase 1 shell. |
| **WP-0.3 Event projection, canonical planner & epoch safety** | **Pending (separate engine work)** | Not part of this visual foundations work package; no engine/rules changes. |
| **WP-0.4 Asset contract & pipeline scaffolding** | **Pipeline complete; UI catalog/perf harness deferred** | `data/visual/` tree, `budgets.json` (updated caps), `LICENSES.json`, schemas (`data/schemas/visual/`), descriptors/prompts seed (4 approved font descriptors + 7 placeholders: `ui.card_back`, 6 emblems), deterministic `visual-manifest.json`, `asset_new.py`, `asset_build.py`, `asset_lint.py`, `asset_review.py`, tiered Python tests with synthetic fixtures, fast standalone CI checks (`visual_tokens`, `asset_build`, `asset_lint`) before Godot import, ignored `art-source/`/`reports/` with `.gdignore`, binary `.gitattributes` flags. Pure `UiVisualCatalog` runtime helper, `UiCardWidget` integration, `perf_smoke.gd`, baseline captures remain Phase 1 follow-ups. |
| **WP-0.5 Baseline capture** | **Pending** | Screenshots/perf baseline under ignored `reports/` not captured in this work package. |

**Phase 0 exit gate status:** decisions recorded (yes); tokens/fonts generated (yes); asset build/lint gates green in local `python tools/ci.py` (yes); no content/rules diff (yes). WP-0.3 event projection/planner and baseline capture are tracked separately and not claimed by this work package.

## Phase 1 — In progress (rapid high-impact shell; no illustrations required)

| WP | Status | Next step |
| --- | --- | --- |
| **WP-1.1 Card face v2 & vector identity kit** | **Slice landed** | `UiCardLayout` (500x700 design units, 8:7 art aperture, ledger plates, pure cost/tier helpers), `UiCardWidget` 5:7 modes (board 92x129, hand/command 86x120, zoom 400x560, pile 40x56, mini 36x50 to fit 1280x720), `UiCardArtPlate` procedural Charter-plate fallback + neutral token visuals, `UiCardFaceRenderer` ledger plates/rules 14/12px/vellum wells/status rail/overlays, `UiCardBackRenderer` neutral seal back + SET latch. Remaining: `UiVisualCatalog` texture path/briefs, refined vector glyph kit (13 keywords/6+1 types/5 emblems/status glyphs), hover zoom texture, cached draw & full card-pool render sweep. |
| **WP-1.2 Charter Table shell (vector/procedural)** | **Slice landed** | `UiTheme` tokenized palette + OFL fonts + DecisionDocket/Charter styles; top rail height 38 / brand serif / subtitle `GEN 1 · DUEL · CHARTER TABLE` (removed `ARENA PLAYTEST`); board sections with 10px headers; six-phase Charter Line with turn mono numerals, active-side faction lamp, neutral five-socket `UiCharterSeal`, ember active node; Processed pile adjacent to resource gauges; game-over Match Record folio; setup header/labels token/typography pass. Remaining: full Setup Two Dossiers art pass, board ghost slots/overflow cues, full hand desk fan/overlap, modal dossier styling depth, 104/108px card-size evaluation at >720p, backdrop/shell art pass in Phase 2. |
| **WP-1.3 Feedback foundation & reset beats** | **Hooks only** | Added pure `UiMotion` batch-cap/paced-duration helpers, default-off reduced-motion guard for pop/pulse/flash/shake, phase-change pulse on Charter Seal + phase node; full Ledger & Lever event projection/planner/sequencer/director and pooled FX remain pending per WP-1.3. |
| **WP-1.4 Readability & accessibility pass** | Pending | Contrast/type-minimum checks, colour-blind greyscale pass, Motion/Flash/Shake/UI-scale settings, screenshot matrix. |
| **WP-1.5 Standee blockout pilot** | Pending | `UiStandeeConfig` modes, single shared `SubViewport` stage, blockout standees tied to authoritative 2D plates, perf measure and designer go/no-go. Standees remain a committed pilot target; no addons. |
| **WP-1.6 Board motion polish & ambient layer (optional)** | Pending | Hover lift, shared Elite/Leader sheen, edge-only optional ambient layer. |

**Immediate Phase 1 integration follow-ups after the shell/card slice:**
1. Done in slice: fonts from `UiTokens`/`assets/fonts/` wired into `UiTheme.make_theme()` and card custom-`_draw` paths (missing-file fallback warns once; WOFF2 imports/loads in Godot 4.8; fonts/card text verified in rendered 1280x720-style captures).
2. Remaining: add pure `UiVisualCatalog` (parse `data/visual/visual-manifest.json`, resolve by `(content_kind, content_id)` or asset ID with procedural fallback, LRU caps, never resolve hidden/face-down) + headless Godot tests; wire texture path into card art aperture fallback.
3. Done in slice: UI theme/faction/card palette constants consume `UiTokens`; `site/assets/tokens.css` link/usage remains Phase 2 site sync.
4. Remaining: Phase 2 derivative-export hook in `asset_build.py` (Pillow/libwebp) and pinned dependencies when real art begins; currently only descriptor/manifest compile + header verification runs.
5. Remaining: capture baseline/perf screenshots (`WP-0.5`) under ignored `reports/visual/` outside CI (manual capture only so far).

## Phase 2 — Pending (content & art pilots; starts only after content/mechanic direction)

- **WP-2.1** Charter Table environment & faction kit art (<= 8 MB shell class; <= 12/14 MB site; <= 70/90 MB repo).
- **WP-2.2** 10-image illustration style pilot (2/faction) + style lock review — **do not start bulk art before this and content/mechanic direction**.
- **WP-2.3** Standee 13-GLB pilot (<= 1 MB) after WP-1.5 go/no-go.
- **WP-2.4** Animation depth & audio pass (placeholder CC0/jsfxr hooks only, no music in alpha).
- **WP-2.5** Credits/provenance/licensing closeout (`THIRD_PARTY_NOTICES.md`, `CREDITS.md`, in-game/site credits) and U-01 decision.

## Phase 3 — Pending (rollout)

- **WP-3.1** Card art Wave 1 (45) -> Wave 2 (40) = 85/85 after style lock + content freeze; runtime art <= 24 MB, web art <= 9 MB, per-file caps enforced.
- **WP-3.2** Full standee rollout 57 designs (<= 4 MB) with baked 8-yaw sprite fallback.
- **WP-3.3** Signature VFX (<= 1.6 MB) / audio (<= 2 MB) / optional ambient.
- **WP-3.4** Site gallery/public sync with self-hosted WOFF2, tokens.css parity, content-hashed web derivatives, `<dialog>` zoom.
- **WP-3.5** Final QA, hardware perf matrix, fallback drills, docs, designer sign-off.

## Phase 0 gates and current metrics

- Commands: `python tools/build_visual_tokens.py --check`; `python tools/asset_build.py --check`; `python tools/asset_lint.py --check --stats`; `python tools/fetch_fonts.py --check`; full `python tools/ci.py`.
- Manifest: 11 entries (4 approved fonts, 7 placeholders); 8 derivative files (501,044 bytes).
- Fonts: 8 WOFF2 (501,044 bytes) + 4 OFL texts (17,503 bytes) = 518,547 bytes (classes: `fonts` 0.8 MB target, per-file <= 120 KB).
- Content coverage (illustrations intentionally absent): `card_art` 0/65 cards, `leader_art` 0/10 Leaders, `doctrine_art` 0/10 Doctrines, `token_art` 0/2 tokens — all resolve to procedural fallback.
- Budgets: tracked repo ~13.6 MB / 70 MB alpha; site ~1.02 MB / 12 MB alpha; shell/env/fonts class 501,044 B / 8 MB; VRAM caps recorded (64 / 96 / 128 MiB) for Phase 1 measurement.

### Test-loop speed & tier compliance (approved direction, 2026-12-28)

- **Default gate / fast visual checks (standalone CLI, no Godot/rendering/network/Pillow):**
  - `visual_tokens` = `python tools/build_visual_tokens.py --check` (~0.25-0.45 s; generated `UiTokens`/`tokens.css` drift only).
  - `asset_build` = `python tools/asset_build.py --check` (~0.7-0.9 s; descriptor/content/ledger/budget digest compile check).
  - `asset_lint` = `python tools/asset_lint.py --check --stats` (~0.9-1.2 s; schema/freshness/files/caps/provenance/budgets/coverage; stats show `image_files_checked`).
  - **Total ~2.0-2.5 s with zero images (target <= 5 s).** In-process schema-validator caching (by schema content hash) and file-metadata caching (path/format/mtime/size) remove duplicate schema compilation and re-hashing between drift check and independent validation; `asset_lint` skips the `git` subprocess for fixture roots without `.git`. Image headers are parsed only for present raster derivatives; with no raster assets there are **0 image opens** and no Pillow import. Font checks are stat/hash + `wOF2` magic only (no font parsing). Deterministic sorted inputs/output, no timestamps.
  - `asset_lint` full-repo budget inventory (`git ls-files --cached --others --exclude-standard`) runs only in the CLI gate, not in default unit tests.
- **Default Python tests (unit/pure/synthetic, in `quality-gate`):** `test_visual_tokens`, `test_visual_fonts`, `test_asset_new`, `test_asset_build`, `test_asset_lint` use tiny synthetic temp fixtures from `tools/tests/visual_test_support.py` (small content manifest, cached small config/schema text, one tiny synthetic licence item/text; no repo fonts/assets copied, no full-repo scan, no pixel decoding beyond minimal 30-byte fake PNG/WebP headers, no network, no wall-clock assertions). Font bundle tests use stat/hash only and skip gracefully if fonts are absent. Focused run ~8-9 s for all five modules on the dev host; individual test modules ~0.4-1.5 s except the lint fixture matrix (~9 s).
- **Opt-in / deep / nightly / manual (never default CI):** Pillow/libwebp derivative export (`asset_build.render_derivatives` Phase 2 hook), real image decode/dimension/quality checks against masters, contact sheets with thumbnails, 64x56 + blur readability checks, UI screenshot/visual regression, font metric/render screenshots, standee rendering/perf smoke (`perf_smoke.gd`), any Godot display-backed visual tests.
- **Impact mapping:** `data/visual/**`, `assets/**`, `site/assets/**`, `tools/asset_*.py`, `tools/visual_common.py`, `tools/build_visual_tokens.py`, palette/typography JSON, fonts and their focused tests select the visual steps; docs-only changes need none; unknown paths/`tools/ci.py`/runner/config force full Tier 2 (`VISUAL_PIPELINE.md` section 11.3). `tools/ci.py` changes are minimal: three clearly separated step tuples after site-cards and before Godot import, with stable keys `visual_tokens`, `asset_build`, `asset_lint`. The test-speed Phase 0 branch (`reset/test-speed-phase0`, local/unpushed at time of writing) modifies the same `steps` list/DAG in `tools/ci.py`; expected merge conflict area is the step-definition list in `tools/ci.py` (re-add/register the three visual tuples in its registry/DAG; standalone CLIs are unchanged). The earlier pre-requirement full gate run was stopped and the final full gate is re-run after these test-speed edits before opening the PR.

## Open questions / designer inputs

1. **U-01** repository/asset licence (and U-10 wording update) — still unresolved; original project art remains `pending-U-01`.
2. Content/mechanic direction + ID/name freeze before the 10-image style pilot and bulk art.
3. Style pilot approval (`black-plate-charter-v1`) and optional commission budget.
4. Standee pilot go/no-go and optional audio scope (VD-10).
5. Godot font rendering/metrics evaluation during Phase 1 shell work.
