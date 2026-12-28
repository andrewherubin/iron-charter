# Iron Charter Visual Pipeline - Phase 0 Foundations

**Status:** Implemented (Phase 0, 2026-12-28). Human decision record: [`DECISIONS.md`](DECISIONS.md). Sequence/roadmap authority: [`00-VISUAL_ROADMAP.md`](00-VISUAL_ROADMAP.md). Phase tracker: [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md).

This document describes the visual token, font, asset-descriptor, manifest, provenance and budget pipeline that is in the repository today. It intentionally ships no bulk illustrations, standees, VFX or UI shell rework; Phase 1 integrates `UiTokens`, the fonts, `UiVisualCatalog` and the Charter Table shell.

## 1. Quick commands

All commands run from the repository root with the project Python environment. No network is used except `fetch_fonts.py` (and `fetch_fonts.py --check` is offline).

```bash
# Single-source tokens (palette.json + typography.json -> UiTokens + tokens.css)
python tools/build_visual_tokens.py
python tools/build_visual_tokens.py --check

# Fonts (pinned OFL WOFF2 + OFL texts under assets/fonts/)
python tools/fetch_fonts.py
python tools/fetch_fonts.py --check

# Asset descriptors / prompts
python tools/asset_new.py --kind card_art --id gov_u_tax_assessor --status planned
python tools/asset_new.py --kind emblem --id charter_seal --faction neutral --status placeholder

# Compiled manifest (deterministic, checked in)
python tools/asset_build.py
python tools/asset_build.py --check

# Lint manifest, files, provenance, licences and budgets (< 5 s, zero images)
python tools/asset_lint.py --check --stats

# Optional local review sheet (writes only under ignored reports/)
python tools/asset_review.py
python tools/asset_review.py --kind card_art

# Focused Python tests
python -m unittest tools.tests.test_visual_tokens tools.tests.test_asset_new \
  tools.tests.test_asset_build tools.tests.test_asset_lint tools.tests.test_visual_fonts -v

# Full gate (tokens check, manifest check and asset lint run before Godot import)
python tools/ci.py
```

`tools/ci.py` order is: content validate -> YAML compile `--check` -> content lint -> manifest `--check` -> card cost `--check` -> site cards `--check` -> **visual tokens `--check`** -> **asset manifest `--check`** -> **asset lint `--check --stats`** -> Godot `--import` -> Python tests -> gdformat -> gdlint -> headless Godot tests -> smoke. The required check remains `quality-gate`. The three visual gates are standalone fast steps with stable keys `visual_tokens`, `asset_build`, `asset_lint` (groupable as `visual_assets`); see section 11 for tiering, speed, impact mapping and `--fast`/`--since`/`--step` integration.

## 2. Directory layout

```text
data/visual/
  budgets.json                       # accepted budget caps + per-kind derivative rules
  LICENSES.json                      # third-party licence ledger (machine-readable)
  visual-manifest.json               # compiled, committed, --check enforced
  style/
    palette.json                     # canonical materials/factions/semantics (single source)
    typography.json                  # canonical 4-family stack, roles, sizes, minimums (single source)
    style-guide.md                   # Black-Plate Charter rules, safe crop, glyph descriptions, policy
    prompt-template.md               # locked illustration prompt blocks parsed by asset_new.py
  source/<kind>/<id>.yaml            # one descriptor per asset (12 kinds)
  prompts/<kind>/<id>.md             # rendered prompt / authoring brief per asset
data/schemas/visual/
  asset-descriptor.schema.json       # descriptor YAML/JSON Schema
  visual-manifest.schema.json        # compiled manifest schema
  licenses.schema.json               # LICENSES.json schema
src/ui/ui_tokens.gd                  # GENERATED: class_name UiTokens (pure constants + faction_color)
site/assets/tokens.css               # GENERATED: CSS custom properties from palette/typography
assets/fonts/                        # 8 pinned WOFF2 weights + 4 OFL-*.txt (+ Godot .import sidecars)
assets/card_art/gen-01/{art,tokens,backs}/  # future runtime derivatives (none committed yet)
assets/ui/{emblems,icons,env,frames,atlas}/ # future shell/env derivatives (none committed yet)
assets/models/standees/              # future standee GLBs (none committed yet)
assets/vfx/, assets/audio/           # future VFX/audio (none committed yet)
site/assets/card_art/                # future web derivatives (none committed yet)
site/assets/fonts/                   # future self-hosted site fonts (none committed yet)
art-source/                          # ignored + .gdignore: masters/candidates (never committed)
reports/                             # ignored + .gdignore: review sheets/perf (never committed)
tools/
  build_visual_tokens.py  fetch_fonts.py
  visual_common.py  asset_new.py  asset_build.py  asset_lint.py  asset_review.py
tools/tests/test_visual_*.py  test_asset_*.py
```

Kinds (12): `card_art`, `leader_art`, `doctrine_art`, `token_art`, `emblem`, `icon`, `font`, `ui`, `env`, `standee`, `vfx`, `audio`.

## 3. Tokens, palette and typography

- **Source of truth:** `data/visual/style/palette.json` and `typography.json`. Values match `00-VISUAL_ROADMAP.md` §1.5, §2 rows 3-4, §3.1 and §3.3 (materials + surfaces, per-faction deep/mid/light/arcane/UI accents + secondary materials, semantic state colours; 4 OFL families, 10 type roles, 7 px absolute minimum, 12 px rules floor, 1.35 line-height, contrast targets 7:1/4.5:1).
- **Generated outputs:** `src/ui/ui_tokens.gd` (`class_name UiTokens`, pure `RefCounted` constants plus `faction_color(faction, shade = "ui")`) and `site/assets/tokens.css` (`:root` custom properties `--ic-*`). Both include source SHA-256 digests in their generated header and end with LF. `build_visual_tokens.py --check` is a CI gate; missing/drifted output fails. Do not hand-edit generated files.
- **No rules logic:** `UiTokens` has no core/content/scene dependencies, asserted by `tests/unit/architecture/visual_tokens_boundary_test.gd`; values are asserted against the source files in `tests/unit/ui/ui_tokens_test.gd` and Python token tests.
- **Phase 1 slice:** `UiTheme` now loads the 8 OFL WOFF2 roles via `font_role()` and consumes `UiTokens` for palette/semantic/stylebox/button tokens; `UiCardWidget`/renderer helpers use the typography roles and `UiCardLayout` uses the accepted 5:7 / 8:7 geometry. Missing font files fall back with a single warning. Font rendering was checked in Godot 4.8 both headlessly (loaded `FontFile` metrics) and in rendered 1280x720-class captures; visual sizing/DPI sweeps remain WP-1.4.

## 4. Fonts (4 OFL families, 8 uncut static WOFF2 weights)

All fonts are upstream, unmodified WOFF2 builds pinned by commit, byte count and SHA-256 in `tools/fetch_fonts.py`; licence texts are shipped beside them. Reserved Font Names (e.g. IBM "Plex") are preserved because nothing is modified or subsetted.

| Family | Weights | Source commit | Font bytes |
| --- | --- | --- | ---: |
| Barlow Condensed | SemiBold 600, Bold 700 | `jpt/barlow@dc2940e2e04ef4ec96c07e23e0f02aefbddd343b` | 121,568 |
| IBM Plex Sans | Regular 400, SemiBold 600 | `IBM/plex@63f350c122ddcf6d36be39d1a363bb623e45533a` | 134,468 |
| IBM Plex Mono | Medium 500, SemiBold 600 | `IBM/plex@63f350c122ddcf6d36be39d1a363bb623e45533a` | 101,000 |
| Source Serif 4 | SemiBold 600, SemiBold Italic 600 | `adobe-fonts/source-serif@80d3f8894c09c937bebfa9011247d2e1c79fd6f4` | 144,008 |
| **Total** | **8 files** | | **501,044 bytes** (+ 17,503 bytes LF-normalized OFL texts = **518,547 bytes**) |

- Budget: `fonts` class 0.8 MB (current 0.52 MB), per-file hard cap 120 KB (largest 80,732 B). Within target, so TTF fallback/subsetting is not needed; no paid/local system fonts are committed.
- Godot 4.8 imports the WOFF2 files headlessly and generates committed `.import` sidecars; `fetch_fonts.py --check` verifies bytes/hashes/WOFF2 magic offline. Tests skip gracefully if fonts are absent in a stripped fixture and never access the network.
- `typography.json` maps every role (`card_name`, `pt`, `keyword_chip`, `card_microcopy`, `rules_reminder`, `flavour`, `board_chrome_label`, `board_body`, `numerals`, `charter_title`) to a family, weights and sizes; `UiTokens` exposes family names, `res://assets/fonts/...` file constants, role-size constants and minimums.
- Site self-hosted WOFF2 and `@font-face` rules are Phase 2/3 site-sync work (tokens.css currently exposes families/sizes, no external/CDN calls).

## 5. Budgets (accepted review caps)

`data/visual/budgets.json` is machine-readable and enforced by `asset_lint.py`; changing a cap requires a documented decision/PR note. Units: 1 KB = 1,000 bytes, 1 MB = 1,000,000 bytes; VRAM in MiB.

| Class | Cap | Enforcement |
| --- | ---: | --- |
| `tracked_repo_alpha` / `tracked_repo_launch` | 70 MB / 90 MB | alpha hard (git tracked + untracked non-ignored payload) |
| `site_alpha` / `site_launch` | 12 MB / 14 MB | alpha hard (all files under `site/`) |
| `card_runtime_art` | 24 MB | hard (card/leader/doctrine/token runtime derivatives + shared card back) |
| `web_art` | 9 MB | hard (`web_thumb`/`web_dialog`) |
| `shell_env_fonts` | 8 MB | hard (fonts, UI, env, emblems, icons) |
| `fonts` / `font_file` | 0.8 MB / 120 KB | hard sub-budget (font files + OFL texts) / per-file |
| `standees_pilot` / `standees_full` | 1 MB / 4 MB | hard; pilot cap applied while <= 13 model GLBs present |
| `vfx` / `audio` | 1.6 MB / 2 MB | hard |
| `single_file` | 1 MB | hard across repo inventory |
| VRAM (`ui_steady` / `with_standees` / `hard`) | 64 / 96 / 128 MiB | measured in Phase 1-2 perf harness (`perf_smoke.gd`, not CI) |

Per-kind derivative rules in `budgets.json` encode dimensions, formats, allowed path prefixes, required roles per status, per-file hard caps and average warnings:

- Illustration runtime small: 512x448 WebP, avg 55 KB / **hard 90 KB**; runtime zoom: 1024x896 WebP, avg 180 KB / **hard 260 KB**; web thumb: 320x280 WebP, avg 25 KB / **hard 30 KB**; web dialog: 512x448 WebP, avg 65 KB / **hard 90 KB**. Hard caps and class caps are blocking; average breaches are reported as soft warnings until batch rollout.
- Standee GLBs: token <= 10 KB, line <= 30 KB, leader <= 60 KB, 1 material max 2, no textures v1 (descriptor `standee_class` enforced).
- VFX sheets <= 200 KB each (4-8 shared sheets); audio one-shots <= 80 KB; icons/emblems sub-budget 0.2 MB; env/kits sub-budget 4.5 MB; site fonts sub-budget 0.15 MB.

`budgets.json` also records accepted performance targets (60 fps @1080p iGPU, p95 <= 16.7 ms, p99 <= 33 ms, standee stage <= 2 ms GPU / <= 1 ms CPU @12, <= 80 draw calls, <= 60k tris, boot/setup/zoom/hitch/import budgets, < 5 s lint, < 15 min quality gate).

## 6. Asset descriptor contract & status model

`asset_new.py` scaffolds `data/visual/source/<kind>/<id>.yaml` plus `data/visual/prompts/<kind>/<id>.md`. Content-bound kinds (`card_art`, `leader_art`, `doctrine_art`, `token_art`) require the ID to exist in the live compiled manifest (`data/generations/gen-01/manifest.json`) for the matching content kind (`card`, `leader`, `doctrine`, `token`) and store `content_id == id`. Standees may map one or several live IDs via `content_id`/`content_ids`; other kinds use free snake_case asset IDs.

**Statuses:**

| Status | Meaning | Ships? | Requirements |
| --- | --- | --- | --- |
| `planned` | Brief/prompt stage, no committed art | No - fallback | Descriptor + prompt scaffold; provenance/licence optional |
| `placeholder` | First-class "no art yet"; procedural fallback | No - fallback | No derivatives; licence defaults to `pending-U-01` |
| `pilot` | Local style/pilot candidate being reviewed | No - fallback | Provenance source kind + licence required; derivatives optional |
| `approved` | Designer/lead sign-off; may ship | Yes | Required runtime derivatives, complete provenance/licence, alt text (for visual kinds), reviewer/date/batch |
| `published` | Approved plus web derivatives / site publish | Yes | `approved` requirements + required web derivatives |
| `archived` | Retired asset (files if still present must be valid) | No - fallback | Descriptor retained; no required derivatives |

- **Fallback/resolution chain:** every manifest entry carries `resolution.chain` and `resolution.fallback`. Missing/planned/pilot/placeholder/archived/failed art resolves to `procedural_charter_plate_fallback`; fonts to `fallback_font_warn_once`; standees use `[hidden_face_down_skip, explicit_model, class_faction_default, primitive_blockout, 2d_card_fallback]`; other runtime kinds use `manifest_runtime -> procedural_fallback`.
- **Hidden/legacy guard:** content lookup is `(content_kind, content_id)` and never display name; every manifest declares `presentation_contract.hidden_face_down = never_resolve_art_name_sound_standee_for_hidden_or_face_down`. Legacy iteration-1 IDs (`ind_card_01`, `*_leader_N`, `*_doctrine_N`, `*_worker_token`, `*_recruit_token`) and reserved hidden/face-down IDs are rejected by `asset_new.py`, build and lint.
- **Content-ID-driven resilience:** content additions without a descriptor are allowed (coverage stats show missing descriptors; UI falls back). If content is renamed/removed, the old descriptor becomes an unknown content ID and fails build/lint until updated/deleted, while the new content ID uses fallback until a descriptor is added. Display names in `content.name` are derived live at compile time.
- **Prompt template:** `data/visual/style/prompt-template.md` holds parseable `<!-- block:name -->` sections (style lock, negative prompt, 5 faction blocks, 7 type blocks, composition/safe-zone, shell/brand policy). `asset_new.py` renders them into each illustration prompt file; approved AI-assisted/hybrid art requires a prompt file containing `STYLE LOCK` and `NEGATIVE`.

Example descriptor (`data/visual/source/card_art/gov_u_tax_assessor.yaml` sketch):

```yaml
schema_version: 1
asset_id: card_art.gov_u_tax_assessor
kind: card_art
id: gov_u_tax_assessor
status: pilot                    # planned|pilot|approved|published|archived|placeholder
content_id: gov_u_tax_assessor   # required for illustration kinds, must match live content
title: Tax Assessor
style_version: black-plate-charter-v1
focal: [0.54, 0.58]
brief: One or two concrete sentences...
alt_text: Required before approved/published (visual kinds)
prompt_file: data/visual/prompts/card_art/gov_u_tax_assessor.md
provenance:
  source_kind: ai_assisted       # original|ai_assisted|hybrid|cc0|cc_by|commissioned|procedural|ofl|third_party
  tool: ComfyUI
  tool_version: pinned-version
  model: FLUX.1 schnell
  model_revision: pin-hash
  model_license_snapshot_url: https://...
  seed: 123456
  params: {aspect: "8:7", steps: 4}
  references: []
  master_location: art-source/card_art/gov_u_tax_assessor/master.png
  human_edits: Krita paint-over, crop, grade
  license: pending-U-01          # or allowlisted SPDX
  terms_snapshot: https://... @ 2026-12-28
review:
  approved_by: designer
  approved_on: '2026-12-28'
  batch: pilot-01
derivatives:
- role: runtime_small
  path: res://assets/card_art/gen-01/art/gov_u_tax_assessor_512.webp
- role: runtime_zoom
  path: res://assets/card_art/gen-01/art/gov_u_tax_assessor_1024.webp
```

Descriptor schema: `data/schemas/visual/asset-descriptor.schema.json`. Derivative roles: `runtime_small`, `runtime_zoom`, `web_thumb`, `web_dialog`, `runtime`, `font`, `model`, `back_small`, `back_large`, `vfx_sheet`, `audio_clip`.

## 7. Provenance, AI split policy and licences

- **AI split (VD-05):** `budgets.json` marks `generative_ai_allowed: true` only for `card_art`, `leader_art`, `doctrine_art`, `token_art`. Any `ai_assisted`/`hybrid` provenance on emblems, icons, fonts, UI, env, standees, VFX or audio fails build and lint. AI-assisted illustration approvals require tool/version, model/revision, licence snapshot URL, prompt file, seed, params, references, master location under `art-source/`, human edits, licence, terms snapshot, reviewer/date/batch and alt text (`tests` cover both pass and forbidden-shell cases).
- **Provenance minimum for materialized assets (pilot/approved/published or with derivatives):** `source_kind` + `license`; approved/published additionally require reviewer, date, batch, alt text where configured, required derivatives, and kind-specific fields (CC-BY attribution, OFL ledger item, AI fields).
- **Licence allowlist (U-01 pending):** `LICENSES.json` carries `allowlist_spdx` = CC0-1.0, CC-BY-3.0, CC-BY-4.0, OFL-1.1, MIT, ISC, Apache-2.0, BSD-2-Clause, BSD-3-Clause, HPND, Unlicense; forbidden markers NC, ND, SA, GPL, AGPL and non-commercial terms are rejected. Original project art stays `pending-U-01` until the designer resolves U-01.
- **`LICENSES.json` ledger:** one item per third-party component with asset_id, title, author, source URL, upstream commit, SPDX id, licence URL/text file, modifications, attribution, used_in paths, obtained date, terms snapshot and files (path/bytes/sha256). Lint validates schema, allowlist/forbidden markers, file existence and byte/hash parity. Current entries: the four OFL font families (`font.barlow_condensed`, `font.ibm_plex_sans`, `font.ibm_plex_mono`, `font.source_serif_4`).
- **Third-party/OFL/CC-BY/CC0 assets** must set `provenance.license_item_id` to an existing ledger item; fonts do this and lint verifies.
- **No Git LFS, no masters/candidates in git:** `art-source/` and `reports/` are gitignored and contain `.gdignore`; `.gitattributes` marks woff2/glb/bin/ico binary. Phase 2 closeout will populate `THIRD_PARTY_NOTICES.md`, `CREDITS.md`, in-game Credits & Licenses and site colophon.

## 8. Manifest contract (`data/visual/visual-manifest.json`)

Deterministic compile of sorted descriptors + live content metadata + licence ledger; no timestamps or volatile paths. Top-level:

- `schema_version`, `generator: asset_build`, `generator_version`, `style_version`;
- `presentation_contract` (`hidden_face_down`, `content_lookup`, `missing_art_fallback`);
- `content` (`generation`, `source`, `content_hash`, `content_fingerprint`, `snapshot_sha256`, `counts`) - snapshot hash changes when live content IDs/names/types/keywords change;
- `budgets_sha256`, `licenses_sha256` (detect budget/ledger tampering), embedded `licenses` sorted copy;
- `resolution_defaults` per kind and `counts` (`total`, `by_kind`, `by_status`);
- `entries` sorted by `asset_id`, each with: `asset_id`, `kind`, `id`, `status`, `title`, `content_id`, `content_ids`, `standee_class`, `content` (derived metadata + `content_sha256` for content-bound assets), `focal`, `alt_text`, `prompt_file`, `source_file`, `provenance`, `review`, `derivatives` (role, path, format, width/height parsed from file header, bytes, SHA-256) and `resolution` (`chain`, `fallback`, `available`).

`asset_build.py --check` fails on stale/tampered manifests, missing derivative files or invalid descriptors. `asset_lint.py --check --stats` validates schema + freshness + independent manifest/files/provenance/budget checks and prints coverage/budget stats (`--stats`). Phase 0 current state: 11 entries (4 approved fonts + 7 placeholders: `ui.card_back` and 6 emblems), 8 derivative files (501,044 bytes), content coverage 0/65 cards, 0/10 Leaders, 0/10 Doctrines, 0/2 tokens (expected before content/mechanic direction).

## 9. How to add an asset (workflow)

1. **Scaffold:** `python tools/asset_new.py --kind <kind> --id <id> [--status planned|placeholder]` (content-bound kinds require a live content ID; `--dry-run` prints YAML without writing). Review/tighten the brief and prompt in `data/visual/prompts/<kind>/<id>.md`.
2. **Produce locally:** generate/author candidates and masters under ignored `art-source/`; for illustrations follow `style-guide.md` and the locked `prompt-template.md`, record 4 candidates, select and human-finish; never commit masters/candidates. Shell/brand/standee assets are original vector/procedural/Blender work only.
3. **Export derivatives:** create the required runtime/web derivative files at the paths in the descriptor (Phase 0 verifies existing files; Phase 2 will add the Pillow/libwebp derivative export hook `asset_build.render_derivatives`). Runtime small/zoom plus web thumb/dialog for published cards; standee GLBs under `assets/models/standees/`; fonts under `assets/fonts/`.
4. **Record provenance and review:** fill `provenance` (tool/model/licence/prompt/seed/refs/master/human edits) and `alt_text`; add ledger items/files if third-party; set `status: approved` (or `published`) only after explicit designer/lead sign-off, with `review.approved_by`, `approved_on`, `batch`.
5. **Compile and verify:** `python tools/asset_build.py` updates `data/visual/visual-manifest.json`; run `python tools/asset_build.py --check` and `python tools/asset_lint.py --check --stats`; if derivative files are new assets run `godot --headless --path . --import` to generate `.import` sidecars and commit them with the derivative (never `.godot/`).
6. **Commit:** descriptor, prompt, derivatives (+ `.import`), manifest, any tokens/fonts/licence changes and tests. Never hand-edit the manifest; never commit `reports/`, `art-source/`, masters or LFS artifacts.

**Content/art timing:** do not bulk-produce card illustrations while cards/mechanics are being iterated. After content/mechanic direction settles, run the small **10-image style pilot** (VD-05/WP-2.2) before Wave 1/2 (85 images) or the full 57-standee rollout.

## 10. Licensing / credits roadmap and open items

- **U-01 remains unresolved:** designer must choose repository/asset licence before public commercial distribution; until then all project-original art/descriptors use `license: pending-U-01`. Update U-10 wording in repository `DECISIONS.md` to match accepted art direction.
- Phase 2/3: populate `THIRD_PARTY_NOTICES.md` (verbatim licences), `CREDITS.md` (human credits/changes), in-game Help/About -> Credits & Licenses, site footer/colophon, self-hosted site WOFF2 subsets; snapshot model/tool licence pages at download time.
- Phase 0 has no image-processing dependency; Phase 2 will add pinned Pillow (and optional fonttools/brotli/oxipng) to `tools/requirements-dev.txt` when derivative/animation tooling lands. Godot addons remain forbidden through Phase 3.

## 11. Test tiers, speed and impact mapping (approved test-loop-speed direction)

The Phase 0 visual framework follows the approved **test-loop speed** direction (`docs/design-reset/test-loop-speed-spike.md`): fast deterministic checks stay in the default/full gate, while image/rendered/performance work is opt-in/deep/nightly/manual.

### 11.1 Default gate / fast visual checks (target <= 5 s total, no images)

| Standalone step key | Command | Scope | Measured local (dev host, no image assets) |
| --- | --- | --- | --- |
| `visual_tokens` | `python tools/build_visual_tokens.py --check` | Palette/typography JSON -> generated `UiTokens` + `tokens.css` drift | ~0.25-0.45 s |
| `asset_build` | `python tools/asset_build.py --check` | Descriptors + content snapshot + ledger/budget digests -> deterministic manifest drift | ~0.7-0.9 s |
| `asset_lint` | `python tools/asset_lint.py --check --stats` | Schema/freshness, files/dimensions/hard caps, provenance/licences, repo/site/class budgets, coverage stats | ~0.9-1.2 s |
| **Total** | | No Godot, no network, no Pillow/image decode, no rendering | **~2.0-2.5 s** (target <= 5 s; spikes under multi-agent host load are environmental, not algorithmic) |

Fast-path guarantees:
- All three commands are deterministic (sorted inputs, no timestamps, no wall-clock values in output). CLI runs never invoke Godot, rendering, network or Pillow; `fetch_fonts.py` network download is manual only (`--check` is offline).
- Image headers are parsed **only** for present raster derivatives. With no raster image derivatives (Phase 0 current state: only fonts/placeholders), `asset_lint.py --stats` reports `0 image file(s) header-checked` and never opens/decodes an image; it does not import Pillow. Font checks are stat/hash only plus a WOFF2 magic-byte check (`wOF2`), no font parsing.
- Within a process, schema validators are cached by schema content hash and derivative/ledger file metadata by `(path, format, mtime_ns, size)`, so `asset_lint` does not re-read/re-hash files between drift checking and independent validation. Where the repository root has no `.git` marker (temp fixtures), `asset_lint` skips spawning `git` and uses a deterministic walk instead.
- If pinned fonts are absent (e.g. a fetch did not run in a stripped dev tree), `fetch_fonts.py --check` fails clearly offline; token checks and the synthetic unit-test fixtures do not depend on installed fonts; real-repo font bundle tests skip gracefully with a fetch hint rather than touching the network.

### 11.2 Python test tiers

- **Default gate (fast, deterministic, synthetic fixtures):** `tools/tests/test_visual_tokens.py`, `test_visual_fonts.py`, `test_asset_new.py`, `test_asset_build.py`, `test_asset_lint.py`. Fixtures are tiny synthetic temp repos (`tools/tests/visual_test_support.py`): a small content manifest, cached small config/schema text, one tiny synthetic licence item/text, and (when a derivative test needs it) minimal 30-byte PNG/WebP or GLB/WOFF2 headers. No repository fonts/assets are copied, no pixels are decoded, no full-repository asset scan runs in the default suite, and there are no wall-clock assertions. Font bundle tests read committed `assets/fonts/*` with stat/hash only and skip if absent; no network calls.
- **Opt-in / deep / nightly / manual (not default CI):** derivative generation with Pillow/libwebp (`asset_build.render_derivatives` Phase 2 hook), real asset image decoding/dimension/quality checks against masters, contact sheets with thumbnails (`asset_review.py` with products), 64x56 + 1.5 px blur readability checks, UI screenshot/visual-regression sets, font rendering/metrics screenshots, standee rendering/perf smoke (`perf_smoke.gd`), and any Godot display/renderer-backed visual test. None of these are added to `quality-gate`.
- Do not add wall-clock assertions to tests; measure speed from CLI timings/gate logs and the full-gate timing artifact.

### 11.3 Impact mapping for `ci.py --fast` / `--since` / `--step`

The visual CLIs are standalone and can be selected independently. When the separate test-speed Phase 0 branch lands its step registry/DAG (`tools/ci.py --fast`, `--since`, `--files`, `--step`, `--jobs`, timing JSON), map changed paths conservatively as:

| Changed paths | Visual step(s) / tests to run (Tier 1) |
| --- | --- |
| `data/visual/style/palette.json`, `data/visual/style/typography.json`, `src/ui/ui_tokens.gd`, `site/assets/tokens.css`, `tools/build_visual_tokens.py`, `tools/tests/test_visual_tokens.py` | `visual_tokens` (`build_visual_tokens.py --check`) + `test_visual_tokens` |
| `data/visual/**` (source/prompts/style/budgets/LICENSES/manifest), `data/schemas/visual/**`, `tools/asset_*.py`, `tools/visual_common.py`, `tools/tests/test_asset_*.py`, `tools/tests/visual_test_support.py` | `asset_build` + `asset_lint` + `test_asset_*` |
| `assets/**`, `site/assets/**`, `assets/fonts/**`, `tools/fetch_fonts.py`, `tools/tests/test_visual_fonts.py` | `asset_build` + `asset_lint` + `test_visual_fonts` (+ `visual_tokens` if typography/generated tokens changed) |
| `docs/visual-spikes/**`, `docs/**/*.md` only | no visual runtime check required (docs only) |
| `tools/ci.py`, `tests/framework/**`, `tests/run_tests.gd`, `project.godot`, unknown paths | full Tier 2 gate (never skip required checks on unknown/config paths) |

`tools/ci.py` integration is intentionally minimal and isolated in the ordered `steps` list (three tuples immediately after the site-card check and before Godot import): add `visual_tokens`, `asset_build`, `asset_lint` steps; full gate runs them cheaply. The test-speed Phase 0 branch also edits `tools/ci.py` (step registry/DAG, `--fast`/`--since`/`--step`, CI job split); the expected merge conflict area is the `steps` list / step definition block in `tools/ci.py` — keep our three step tuples separate with their `visual_tokens`/`asset_build`/`asset_lint` keys and register them in the DAG as a fast parallel-safe group if needed. Standalone CLI commands remain authoritative even if the orchestrator changes.
