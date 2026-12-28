# Visual Technical Pipeline & Asset Production Spike (05)

**Status:** spike report only; no engine, UI, content, CI, or asset files were changed for this report.

**Classification:** every recommendation below is **Proposed** unless it is an existing **Established** constraint or a documented **Implementation choice** in `DECISIONS.md`. **Unresolved** designer decisions are collected in §4.7. This report does not redefine art direction (spike 01), the 3D/standee direction (spike 02), animation direction (spike 03), or board layout (spike 04); it defines the technical pipeline that must make those decisions shippable.

**Snapshot examined:** `main` at `53f1722`, 2026-12-28.

- **Live alpha content:** legacy 56 cards / 10 Leaders / 10 Doctrines / 15 keywords / 2 tokens. It is what the default boot UI and `site/cards.html` currently load.
- **Reset alpha target:** 65 cards / 10 Leaders / 10 Doctrines / 13 keywords / 2 tokens / 5 factions in YAML source, compiled into the dev-only bundle at `data/generations/gen-01/compiled/dev/`; runtime accepted pool is still empty and RESET-50 cutover is pending (`docs/design-reset/reset-alpha-pool.md`, `docs/design-reset/ROADMAP.md`).
- The asset pipeline should key on **reset-alpha content IDs now** and keep procedural placeholders serving the legacy live set until cutover. Do not commission or commit 56 legacy-ID illustrations.

---

## 0. Executive summary

1. **Keep the renderer 2D-first and keep `gl_compatibility` as the default.** Iron Charter is a custom-drawn `Control` UI with one texture (`assets/icon.png`) and no art, fonts, audio, shaders, or 3D. Switching the whole project to Forward+ or rewriting the board in 3D would raise minimum GPU requirements, risk Windows/remote-desktop/Vulkan-driver failures, and cost far more than it returns. If standees are approved, embed them behind a small, optional 2D-first boundary (baked standee sprites, or one shared `SubViewport` for hover/detail), not as a board rewrite.
2. **Treat art as cached, lazy-loaded textures with live text.** Card frames, names, costs, pips, rules text, and status badges must stay rendered by Godot, not baked into images. The illustration is a replaceable texture in the existing art window (`UiCardWidget._draw_art`), with the current procedural faction emblem as the permanent fallback. This keeps balance/text edits, localization, and accessibility cheap and prevents a balance pass from invalidating 65 images.
3. **Commit only optimized runtime derivatives and provenance, not masters or candidates.** Target WebP for painterly card art, SVG for icons/emblems, GLB for any 3D export, and keep `.blend`/master PNGs/candidates out of the main repository. Do **not** introduce Git LFS: the installer's zip download and `git clone` path, `actions/checkout`, and Pages deployment do not fetch LFS objects (`tools/installer/Installer.cs`, `.github/workflows/pages.yml`).
4. **Enforce budgets in CI before mass production.** Proposed alpha ceilings: ≤ 25 MB tracked repo payload (currently 10.79 MB), ≤ 5 MB `site/` (currently 0.96 MB), ≤ 6.0 MB for all 85 current card/Leader/Doctrine runtime images combined, and ≤ 64 MiB steady-state texture VRAM on the 1v1 board. A `tools/asset_lint.py --check` step makes these hard gates; `quality-gate` stays named `quality-gate` and stays headless.
5. **Pilot 10 images across all five factions before producing 85.** Lock the art-direction style guide, prompt template, aspect/crop rule, license/provenance policy, and generator model version on a small pilot; review it on a generated contact sheet; measure load time/VRAM/draw calls; only then batch by faction. AI image output is not reproducible from seeds; commit the curated output and record provenance (tool, version, prompt, seed, parameters, license, reviewer).
6. **Budget for the 3D option separately and skeptically.** For alpha, the best cost/quality 3D path is *baked standee sprites* (render a low-poly GLB to a 2D image or tiny idle flipbook) or a single hover preview, not 45 live 3D viewports. If live standees are later approved, budget 20–30 reusable base models rather than one unique high-detail model per card.
7. **A complete free/open-source stack exists for every stage; no paid dependency is required.** Use Godot 4.8 built-ins plus Pillow/oxipng/fonttools/libwebp/glTF-Transform/glTF-Validator (all free/permissive), free authoring tools (Blender, Krita, Inkscape, GIMP, Material Maker, Penpot/Excalidraw), OFL fonts (Barlow / Barlow Condensed + IBM Plex Sans family candidates), CC0/CC-BY/ISC/MIT icons and asset packs, and permissively licensed local AI models/checkpoints where generation is used. §4.8 gives names, links, licenses, integration points, and non-free traps (FLUX `[dev]`/revenue-capped Stability models, CC-BY-NC/SA/GPL packs, LFS paid data packs, hosted free-tier terms). Because **U-01** is unresolved, keep a third-party notice ledger and avoid share-alike/non-commercial assets entirely.

**Recommended budget headline (Proposed):**

| Area | Current | Alpha target (85 faces) | Launch headroom (130–150 faces) |
| --- | ---: | ---: | ---: |
| Tracked repo payload | 10.79 MB | ≤ 25 MB | ≤ 40 MB |
| `site/` Pages payload | 0.96 MB | ≤ 5 MB | ≤ 8 MB |
| Card/Leader/Doctrine runtime art | 0 B | ≤ 6.0 MB (85 × 70 KB avg) | ≤ 10.5 MB |
| Card/Leader/Doctrine web thumbs | 0 B | ≤ 1.5 MB (320×216) | ≤ 2.5 MB |
| Icons/emblems/UI/fonts/bg | icon + 0.55 MB | ≤ 2.0 MB | ≤ 2.5 MB |
| 3D standees (if approved) | 0 | ≤ 3 MB pilot (10 models) | ≤ 15 MB for ≤ 55 unique (or reuse 20–30 base models) |
| VFX assets | 0 | ≤ 1.6 MB shared library | ≤ 2 MB |
| Steady-state texture VRAM (1080p/1440p 1v1) | ~1–2 MiB | ≤ 64 MiB | ≤ 64 MiB working set |
| Hard total asset VRAM ceiling | n/a | ≤ 128 MiB on 2 GB-class GPUs | ≤ 160 MiB |
| Cold boot → setup | not yet measured | ≤ 2.5 s dev / ≤ 5 s low-end | same |

---

## 1. Current visual/asset pipeline audit

### 1.1 Engine and display configuration

`project.godot` is intentionally minimal (28 lines):

| Setting | Current value | Technical implication |
| --- | --- | --- |
| Engine | Godot **4.8 stable** (`config/features=PackedStringArray("4.8", "GL Compatibility")`) | Typed GDScript; asset pipelines must match Godot 4.8 importer behavior; CI pins 4.8 Linux. |
| Renderer | `renderer/rendering_method="gl_compatibility"`, `.mobile="gl_compatibility"` | Desktop and mobile use OpenGL/GLES compatibility. Broad old-GPU/VM/remote-desktop reach; reduced 3D feature set. |
| Main scene | `res://src/ui/boot.tscn` (a single `Control` node with `boot.gd`) | Entire UI is built from code at runtime; there are no authored UI scenes or prefabs. |
| Icon / boot splash | `config/icon="res://assets/icon.png"`; no splash image; dark clear color | Only packaged brand image in the game. |
| Viewport / window | 1280×720 base; `window/size/mode=3` (fullscreen) | Dev machine runs 2560×1440, so `canvas_items` stretches UI 2× on the observed display. |
| Stretch | `mode="canvas_items"`, `aspect="expand"` | Custom drawing and `UiArenaView._ui_scale` handle most scaling; texture resolution must hold up at 1440p zoom. |
| Audio / input / shaders | No audio buses or sound assets; no `[input]` map; no custom shaders | Audio pipeline is greenfield. No existing shader hot paths to preserve. |

The observed dev machine (2026-12-28) is Windows 11 Home build 26300, Ryzen 5 2600X (6C/12T), 16 GB RAM, GeForce GTX 1070 Ti (4 GB), 2560×1440. That is the high-end dev baseline, not the minimum target.

### 1.2 How the UI is drawn today

The UI is a substantial, hand-authored custom-draw layer, not a placeholder scene:

- `src/ui/` has **35 `.gd` files, 12,203 lines** (excluding ignored `.uid` files), one 12-line `.tscn`, and no `.tres`, `.res`, `.gdshader`, font, audio, or texture files other than `assets/icon.png`.
- `src/ui/theme.gd` (337 lines) constructs a `Theme` in code from `StyleBoxFlat` panels and buttons. It defines semantic colors (`BG_DEEP`, `GOLD`, `AMBER`, `TEAL`, faction colors live in `UiPresenter`/card presentation, etc.). No `Theme` resource is saved.
- `src/ui/card_widget.gd` (821 lines) is a `Control` whose `_draw()` paints each card with `StyleBoxFlat`, `draw_style_box`, `draw_string`, `draw_multiline_string`, `draw_circle`, and `draw_rect`. The art area is `_draw_art()` (lines 584–608): a flat/body-color panel, a lower shade rectangle, and a procedural faction emblem (`UiEmblem.draw_emblem`) or token symbol. Card backs draw `assets/icon.png` inside the frame. `_draw_pile_face()` also calls `_draw_art()`, so any art-window change affects battlefield, hand, zoom, and pile faces together.
- `src/ui/emblem.gd` draws all faction marks procedurally (gear, shield, diamond, temple, eye, fallback hex) with vector primitives. `src/ui/card_type_decor.gd` draws type ribbons/icons procedurally.
- `src/ui/backdrop.gd` paints the "dark-industrial" background procedurally: 28 gradient bands, 5 radial glow circles, a grid, and concentric gear arcs/teeth. It redraws on resize only, not continuously.
- `src/ui/ui_motion.gd` + `src/ui/arena_feedback.gd` provide event-driven, non-blocking feedback: `pop_in`, `pulse`, `flash`, `shake`, floating text (`Label` + tween), `Line2D` beams, and a pure `plan_feedback(events)` planner. All timing is cosmetic; UI is rules-free and headless-safe.
- Typography uses `ThemeDB.fallback_font` directly in custom-draw code (`card_widget.gd`, `card_type_decor.gd`), and the code-built `Theme` elsewhere. A new font must be wired through both the Theme and the custom-draw font lookup, not just `theme.default_font`.
- There is **no card-art metadata, no asset manifest, no image lookup/caching layer, no placeholder-to-final status model**, and no content schema field for art (the `data/schemas/` definitions have no art/image fields). Art must not be added as a required schema field: content must keep validating without images.
- Palette values are duplicated across `src/ui/theme.gd`, `tools/build_site_cards.py` inline CSS, and `site/index.html` `:root`. That is acceptable today but becomes a drift risk once UI frames, site cards, and emblems use the same factions.

**Conclusion:** the codebase has a clean, isolated art seam (`UiCardWidget._draw_art`, plus `UiEmblem`, `UiCardDecor`, `UiTheme`), which is ideal for incremental art. The only missing integration is a lookup/fallback/cache helper and the actual assets.

### 1.3 Existing assets, sizes, and import state

All assets currently tracked under `assets/`:

| File | Bytes | Dimensions / role | Notes |
| --- | ---: | --- | --- |
| `assets/icon.png` | 164,222 | 512×512 | Project/window icon, card-back art, setup/boot brand. |
| `assets/icon.svg` | 13,513 | vector | Source-style crest; imported by Godot but not referenced by gameplay code as far as the audit found. |
| `assets/icon.ico` | 372,526 | 256×256 ICO | Windows shortcut/installer icon. |
| `assets/icon.png.import`, `assets/icon.svg.import` | 1,027 + 1,125 | Godot import sidecars | **Tracked** in Git. |
| `site/gameplay.png` | 299,626 | 1600×830 | Real alpha gameplay screenshot for the website. |
| `site/icon.png` | 164,222 | 512×512 | Duplicate of `assets/icon.png` for Pages. |

Import behavior observed:

- `.godot/imported/` contains three `.ctex` files of 104,984 bytes each plus `.md5` files; `.godot/` is ignored and regenerated by `godot --headless --path . --import`.
- `assets/icon.png.import` uses Godot defaults: `compress/mode=0` (lossless), `mipmaps/generate=false`, `process/fix_alpha_border=true`, `detect_3d/compress_to=1`. There is no custom import preset.
- `.gitignore` ignores `.godot/`, `reports/`, `build/`, `export/`, `*.pck`, `*.zip`, almost all `*.exe` (exception `site/IronCharter-Setup.exe`), `*.gd.uid`, and `VERSION`/`tools/dev.py`. It does **not** ignore `*.import`; current policy is to commit `.import` sidecars.
- `.gitattributes` normalizes text to LF and marks `png/jpg/jpeg/webp/ogg/wav/mp3/ttf/otf/exe/pck/zip` binary. It does not yet mark `glb`, `bin`, `ico`, `woff2`, or `ktx` binary.
- `site/.gdignore` (0 bytes) is tracked so Godot does not scan/import the web directory. Keep it; it is load-bearing.

Repository and distribution sizes measured at snapshot:

| Artifact | Files | Size | Notes |
| --- | ---: | ---: | --- |
| Tracked working tree (`git ls-files`) | 709 | **10.79 MB** | Everything a clone/zip/Pages checkout sees. |
| Working tree excluding ignored/caches | 985 | 11.69 MB | Includes local untracked `VERSION` etc.; no art yet. |
| Local `.git` object store | 5,218 loose objects | 16.03 MiB | Local clone; not a remote pack-size prediction. |
| `site/` | 6 | **1,004,270 bytes (≈ 981 KB)** | Installer 382,976; gameplay.png 299,626; icon 164,222; cards.html 127,007; index.html 30,439; `.gdignore` 0. |
| Godot runtime fetched on install | n/a | Godot 4.8 win64 GUI exe is ~160 MB locally | Installed into `.tools/godot`, outside the repo. |
| Installer stub | 1 | 382,976 bytes | Bootstrap downloads repo + Godot at install time. |

The repository is tiny today. A naive "65 full-resolution PNGs + 20 Leader/Doctrine illustrations + duplicate copies in `site/`" would multiply repo and Pages size by an order of magnitude and slow every player update and first import. That is the main reason for the budget-first approach.

### 1.4 CI, site, installer, and release pipeline

**Quality gate** (`tools/ci.py`, `.github/workflows/ci.yml`, job `quality-gate`, Ubuntu, Python 3.13, Godot 4.8 Linux, 15-minute timeout):

1. `validate_content.py --fixtures`
2. `content_compile.py --check` (reset YAML → compiled JSON freshness/drift)
3. `content_lint.py`
4. `legacy_v2_compiler.py --check`
5. `build_manifest.py --check`
6. `card_cost.py --check`
7. `build_site_cards.py --check` (currently generates `site/cards.html` from legacy Gen-1 JSON)
8. `godot --headless --path . --import`
9. `python -m unittest discover -s tools/tests -v`
10. `gdformat --check src tests tools`
11. `gdlint src tests tools`
12. `godot --headless --path . --script res://tests/run_tests.gd`
13. `godot --headless --path . --script res://tools/ci_smoke.gd`

There is **no image/asset validation, no size budget, no screenshot/visual check, no performance check, and no LFS step**. All required CI is headless. `ci.py` requires no display.

**GitHub Pages** (`.github/workflows/pages.yml`): triggers on push to `main`, uploads only `site/` as the Pages artifact, and deploys it. It does not install Python, Godot, or LFS. Anything served on the website must live under `site/`; files under `assets/` are **not** web-served. `site/cards.html` is generated as a self-contained HTML file with inline CSS/JS and currently has no `<img>` card art. `tools/build_site_cards.py` hardcodes CSS colors matching `site/index.html`/`theme.gd`, reads legacy `data/generations/gen-01/cards/*.json`, and writes with `newline="\n"`.

**Windows installer and game runtime** (`site/IronCharter-Setup.exe` built by `tools/build_installer.ps1` from `tools/installer/Installer.cs`):

- The setup stub clones `https://github.com/andrewherubin/iron-charter.git` or downloads the `main.zip` source archive, then runs `install.cmd` → `install.ps1`.
- `install.ps1` downloads Godot 4.8 stable into `.tools/godot`, runs `godot --headless --path . --import` once if the class cache is missing, and creates a desktop shortcut pointing at the GUI Godot executable with `--path <repo>`. No Python is required for players.
- Players therefore download the **entire repository source** (including `docs/`, `tests/`, `tools/`, `archive/`, and `assets/`), import assets locally, and update by `git pull`. There is no exported `.pck` or packaged art bundle yet (`build/`, `export/`, `*.pck` are ignored). Every committed asset is part of the install/update footprint and first-run import cost.
- `tools/build_installer.ps1` embeds `assets/icon.ico` into the stub. Rebuilding the installer is a manual Windows/C# step and the resulting `.exe` is tracked; the repo has no reproducibility check for the binary.

**Reset/site mismatch to respect:** `tests/unit/architecture/reset31_slice_boundary_test.gd` asserts that the live site card list does not contain reset slice cards, and `build_site_cards.py` reads the legacy JSON, not the reset compiled dev bundle. Art and site work before RESET-50 must not break that boundary test. Either keep art unpublished/placeholder on the legacy site until cutover, or do site/art integration as part of the cutover PR (with explicit legacy→reset mapping only if the designer wants art visible earlier).

### 1.5 Licensing and asset policy

- Repository is **public** (`andrewherubin/iron-charter`), owned by the designer; direct agent commits/merges are authorized when `quality-gate` passes (`DECISIONS.md` repository governance).
- **No `LICENSE` file** and no third-party assets are allowed until the designer confirms title/brand/license (**U-01**). This is unresolved and must block any third-party/AI asset publication decision.
- **Art direction is unresolved (U-10):** "Text-first UI with placeholder art; agent drafts names/lore; designer reviews at content freeze." This report therefore treats the art window/style/aspect as provisional until spike 01 and the designer lock them.
- **E-27 non-goals** include "unnecessary visual effects"; visual work must stay gameplay-first, and any 3D/VFX ambition needs explicit designer scope approval (not assumed from this report).
- No art metadata exists in content schemas today. Provenance/license fields will be new asset-pipeline data, not gameplay content. Keep game definitions valid with zero art.

### 1.6 Constraints and what they force

| Constraint | Forced design choice |
| --- | --- |
| Rules-free, headless-tested UI; `tests/run_tests.gd` runs with `--headless` | Art resolution/metadata helpers must be pure/testable without a renderer; `src/core/` and `src/content/` must never import textures or `assets/`. Headless tests validate manifests, paths, dimensions, and fallbacks, not pixels. |
| Determinism; no unseeded randomness in rules | Cosmetic variation (particles, flipbook start frame) must use a separate UI-only RNG, never the engine PRNG, and must not affect action legality, state hash, or event ordering. |
| No committed generated reports | Contact sheets, candidate sheets, perf logs, and benchmark JSON go under ignored `reports/`; only curated runtime assets and deterministic checked artifacts (manifest, site copies, `.import` sidecars) are committed. |
| Public repo + installer downloads full source + Pages serves `site/` only | Optimize derivatives aggressively; no masters/candidates in Git; duplicate only small web thumbs into `site/assets/`; no LFS; add `.gdignore` to local-only work dirs. |
| CI timeout 15 min, headless only | Asset lint must be fast Python file/schema/hash checks (< 5 s), run before Godot import; no GPU screenshot suite in required CI. Godot `--import` must stay small/fast. |
| Reset alpha dev bundle is not live; site is legacy | Key assets to reset content IDs; keep legacy fallback; plan site/cutover integration explicitly. |
| Multi-agent parallel authoring | One asset per source file; compiled manifest and site files generated deterministically, never hand-edited concurrently; batch ownership by faction; stable snake_case filenames. |
| Windows dev + Linux CI; LF normalization | Use LF for JSON/YAML/MD/SVG; binary flags for GLB/ICO/WOFF2; avoid path separators in manifests (always `res://` or forward-slash relative paths); no local absolute paths/secrets. |
| No art pipeline today | Build tooling in small Python scripts consistent with `tools/card_new.py`/`content_compile.py` patterns, with `--check` and two-way tests, rather than a bespoke editor plugin or binary pipeline. |

---

## 2. Rendering / engine configuration decision

### 2.1 Recommendation (Proposed)

**Keep the 2D-first architecture and `gl_compatibility` as the default renderer for alpha.** Add an optional, isolated 3D presentation layer only if standees are approved, and choose its form in this order:

1. **Preferred MVP:** 3D standees authored as low-poly GLBs but **baked to 2D textures** (static standee render and/or small idle flipbook) and drawn by the existing 2D card/board code. Zero live 3D passes, full Compatibility support, trivial fallback, tiny runtime cost.
2. **Optional small live layer:** one shared `SubViewport` 3D stage for a hover/zoom/inspect standee preview (or at most 4–6 visible live standees), using a simple unlit or single directional light, no GI/SSAO/SSR, 2× MSAA off by default, with baked sprite fallback. Do not create one `SubViewport` per card on the board.
3. **Not recommended for alpha:** full 3D board, Forward+ renderer, SDFGI/volumetric lighting, live 3D for every unit.

Do **not** change `project.godot` renderer settings in this pipeline phase. If 3D becomes central later, evaluate `mobile` (Vulkan) as an opt-in/default with a tested Compatibility fallback; changing `renderer/rendering_method` also needs the `config/features` tag updated and a fresh Windows/older-GPU matrix.

### 2.2 Renderer comparison for this game

| | GL Compatibility (current) | Mobile | Forward+ |
| --- | --- | --- | --- |
| API / driver | OpenGL 3.3 / GLES 3.0; ANGLE/D3D11 paths on Windows builds where available | Vulkan (desktop); low-end-friendly feature subset | Vulkan; full desktop feature set |
| 2D `Control` / custom draw / 2D shaders / particles | Full, predictable; matches current UI | Full | Full |
| 3D capability | Basic lit/unlit 3D, basic shadows, SubViewport; **no** Forward+ feature set (no SDFGI, SSR, volumetric fog, advanced post-processing/compute features); lower 3D throughput | Moderate 3D, mobile-oriented feature set; no full Forward+ effects | Full: SDFGI, SSAO, SSR, volumetric fog, advanced shadows/post-processing, compute |
| Windows compatibility risk | Lowest; works on old GPUs, VMs, RDP, software fallbacks where OpenGL/ANGLE exists | Medium: needs a working Vulkan driver; older Intel/AMD/OEM or remote sessions may fail or be slow | Highest: needs Vulkan + modern GPU; longest shader/startup warm-up |
| Startup / shader cost | Lowest | Medium | Highest |
| Fit for Iron Charter | **Best default** for 2D code-drawn UI + optional simple 3D | Candidate only if live 3D standees become a core feature and hardware coverage is tested | Overkill for card UI; would need an explicit designer decision and hardware matrix |
| Web export future | Only renderer supported if a browser build is ever considered | n/a | n/a |

**Fallback modes (Proposed):**

- Default: `gl_compatibility`, 2D UI, procedural backdrop, art textures, optional baked standee sprites.
- Accessibility/performance setting in UI (later): `Visual quality: High / Balanced / Low` controlling backdrop texture/animation, VFX density, flipbook/pulse animations, and live 3D preview; `Reduce motion` disables non-essential animations but never changes rules or input affordances.
- If a 3D-heavy mode is ever defaulted to `mobile`, show a clear error/fallback launcher path (Compatibility mode) on Vulkan failure; do not silently crash. The installer/launcher currently passes only `--path`; supporting a `--compatibility` argument or env flag is a separate implementation task.

### 2.3 Lighting, shaders, particles, and anti-aliasing rules

- **Lighting:** bake lighting into illustrations/3D textures/vertex colors. Use at most one directional light in a live 3D SubViewport. No runtime GI. Card frames and UI should use flat 2D gradients/9-patch art, not engine 3D lighting.
- **Shaders:** 2D `CanvasItem` shaders are acceptable for reusable effects (glow pulse, dissolve, damage tint), but keep a procedural/no-shader fallback and test under Compatibility. No reliance on compute shaders. Avoid per-card unique shader variants; parameterize one or two reusable materials. Shader compilation hitches are a Windows startup risk; pre-warm only if profiling shows a problem.
- **Particles:** prefer code/tween motion (`UiMotion`) and at most a few shared CPU/GPU particle presets; cap active particles (e.g., ≤ 256) and simultaneous bursts (≤ 4). No continuous full-screen particle loops; they burn battery on laptops and gain little on a strategy board.
- **Anti-aliasing:** 2D crispness comes from font rasterization, `StyleBoxFlat.anti_aliasing`, and drawing textures near 1:1 at their target display size. MSAA affects 3D, not 2D Controls; do not turn on global 4× MSAA to try to fix 2D. For the 3D layer, default MSAA off (or 2× only if measured) and do not depend on TAA/FXAA. Avoid non-integer downscaling of sharp 2D textures; add mipmaps or a thumbnail variant for strongly minified 3D/controls.
- **Fullscreen/power:** keep redraws event-driven (current pattern); pause/hide nonessential animated VFX when the window is unfocused/minimized if feasible; do not force real-time continuous rendering of static UI.

### 2.4 Asset formats, import conventions, and resolution

| Asset type | Source committed | Godot output (ignored) | Import settings (Proposed) | Notes |
| --- | --- | --- | --- | --- |
| Card/Leader/Doctrine illustration | WebP (lossy, opaque), sRGB | `.ctex` | `compress/mode=0`, `mipmaps/generate=false`, `fix_alpha_border=true`, linear filter | Runtime 640×432 (provisional 3:2); art is drawn at up to ~600 px wide at 1440p zoom. |
| Web card thumbnail | WebP (lossy), opaque | not imported (`site/` has `.gdignore`) | n/a | 320×216; lazy-loaded by `site/cards.html`; never used by the game. |
| Token/emblem/icon | SVG for vector glyphs; PNG/WebP-lossless for painted/alpha small art | `.ctex` | Icons: SVG import at appropriate `svg/scale` (rasterize to 2×–4× target); no mipmaps | No text in SVG; keep paths simple; verify Godot's SVG support for gradients/clips. |
| UI 9-patch/frames | PNG or lossless WebP with alpha | `.ctex` | lossless, no mipmaps, linear filter | Use `StyleBoxTexture`/`NinePatchRect` margins; never bake button words. |
| Fonts | TTF or WOFF2 subset + license text | `.fontdata`/import cache | Godot dynamic font, antialiasing on, hinting per test | License file must sit next to font; site uses WOFF2 subset copy if web typography adopts it. |
| 3D standee | `.glb` with embedded or shared textures | `.scn`/imported mesh/data | glTF import defaults; 3D textures power-of-two and VRAM-compressed (`compress/mode=2` or 3D auto-detect) | Prefer `.glb` over `.gltf`+`.bin`; no `.blend` in repo. |
| VFX flipbook | PNG/WebP-lossless spritesheet, power-of-two | `.ctex` | lossless, no mipmaps for 1:1 UI; linear filter | Atlas frames in manifest (`columns`, `rows`, `fps`, `frames`). |
| Audio (later) | OGG Vorbis for music, WAV/OGG for short SFX | imported stream | Loop flags for music; mono for positional/tick SFX | Not in alpha unless designer adds sound scope. |

**2D import details**

- Use sRGB color space; do **not** enable HDR, normal-map handling, or linear filtering tricks not needed for 2D.
- **Mipmaps:** off for card/UI art drawn near 1:1 (the normal case). If a texture is consistently minified > 2× (e.g., 640×432 shown in a 60 px thumbnail), either enable mipmaps on that texture or (better) generate a small thumbnail variant so the full texture is not decoded for board cards.
- **Compression:** keep texture source as WebP/PNG; Godot will decode to RGBA8 at runtime in Compatibility for 2D. Do not blindly set VRAM compression on 2D illustrations: S3TC block artifacts hurt painterly art and thin lines. If VRAM becomes a hard limit on integrated GPUs, use dedicated *small* thumbnails and lazy-load full art rather than degrading all art.
- **Alpha:** full illustration art should be opaque (no alpha) to improve compression and avoid border halos. Use alpha only for frames, 9-patches, token cutouts, and icons. Keep `fix_alpha_border=true` for alpha assets.
- **SVG:** Godot rasterizes SVG on import; author at final viewBox (e.g., 24/48/96) with no embedded raster images, fonts, or external refs. Keep SVG source tiny; fallback to a 2× PNG if a filter/gradient renders inconsistently.
- **`.import` policy:** Godot generates one `.import` sidecar per imported source file; commit these next to the source (matching `assets/icon.png.import` and `icon.svg.import`) and never commit `.godot/imported/*.ctex` or hand-edit UID paths. Asset build should run Godot `--import` once after adding/replacing sources; CI re-imports on Linux with pinned 4.8.

**Temporary aspect assumption:** the current card art window is a wide, shallow band (art height is 20% of the card face; `UiCardWidget._draw_face`), while a richer illustration usually wants ~3:2 or 4:3. This report budgets **3:2 landscape (640×432 runtime; 1536×1024 master)** with a center safe area, which crops acceptably into the current wide band and a future ~4:3 art window. This is **not** an art-direction decision; lock it in the pilot and rescale all budgets once if spike 01 chooses differently.

### 2.5 Concrete budgets

#### 2D art and UI budgets (Proposed)

| Asset class | Dimensions | Per-file target / hard cap | Count (alpha → launch) | Repo total target | Resident VRAM each | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| Card/Leader/Doctrine runtime art | 640×432 (3:2), opaque | 70 KB avg / **120 KB max** | 85 → 130–150 | ≤ 6.0 MB → ≤ 10.5 MB | 1.05 MiB RGBA8 | Lazy-loaded, LRU cache 24–32 for 1v1. |
| Web art thumbnails | 320×216 (3:2), opaque | 15 KB avg / **30 KB max** | 85 → 130–150 | ≤ 1.5 MB → ≤ 2.5 MB | n/a (site only) | In `site/assets/cards/`; `loading="lazy"`. |
| Token art | 256×256 RGBA | ≤ 60 KB | 2 → 4 | ≤ 0.12 MB | 0.25 MiB each | Lossless WebP/PNG; 1:1 tokens can reuse fallback. |
| Faction emblems / type / keyword icons | SVG (24–96 viewBox) | ≤ 10 KB each | 5 emblems + 5 type + 13 keyword icons (optional) | ≤ 0.15 MB | tiny raster atlas | Keep procedural `UiEmblem` as fallback; SVG optional refinement. |
| UI 9-patch/frame atlas | 512×256 or 1024×512 | ≤ 300 KB per atlas; total ≤ 500 KB | 1–2 | ≤ 0.5 MB | 2–4 MiB | Replaces or augments `UiTheme` flat styles. |
| Card frame overlays (optional) | 512×716 RGBA | ≤ 150 KB each; total ≤ 0.9 MB | 1 neutral + up to 6 faction variants | ≤ 0.9 MB | 1.4 MiB each | Keep one neutral tintable frame for alpha; faction frames are P2. |
| Background (optional) | 1920×1080 | ≤ 350 KB | 0–1 | ≤ 0.35 MB | 7.9 MiB | Keep procedural `UiBackdrop` in alpha if art doesn't demand replacement. |
| Fonts | TTF/WOFF2 subset | ≤ 120 KB each; total ≤ 400 KB | 3–4 files (display + body weights) | ≤ 0.4 MB | small glyph atlas | OFL/redistributable license file required; body text must remain readable at 10–14 px. |
| VFX flipbooks | 512×512, 4×4 (16 frames) | ≤ 200 KB each; total ≤ 1.6 MB | 4–8 shared sheets | ≤ 1.6 MB | 1 MiB each, cap 4 resident | Use only where procedural/tween cannot express the effect. |
| Audio (optional, later) | OGG/WAV | SFX ≤ 80 KB; music ≤ 2 MB | 8–12 SFX + 2 loops | ≤ 5 MB | streamed / small | Out of scope unless designer adds it. |

**VRAM math (2D, alpha):**

- All 85 full art textures resident without streaming: 85 × 640×432×4 = **94.0 MB** (98.5 MiB) before any UI/frames/background. That is why lazy loading is a requirement, not an optimization nit.
- 24-texture LRU cache: **25.3 MiB**; with 1-neutral frame (1.4 MiB) + UI atlas (4 MiB) + optional background (7.9 MiB) + VFX cache (4 MiB) + fonts/misc (~4 MiB) ≈ **47 MiB** steady-state; under the **64 MiB** target.
- Hard ceiling: **≤ 128 MiB** total texture/VRAM on 2 GB-class integrated GPUs; perf smoke should assert `RENDER_VIDEO_MEM_USED`/`TEXTURE_MEM_USED` under the cap for the 1v1 scenario. At 130–150 launch faces, all-resident would be 144–166 MB, so cache limit must remain independent of content count.

#### 3D standee budgets (only if 3D is approved; Proposed)

| Metric | Standard unit standee | Leader / hero | Alpha pilot | Full alpha (≤ 55 unique) |
| --- | --- | --- | --- | --- |
| Triangles | 2,000–3,500 (hard 5k) | 4,000–6,000 (hard 8k) | 10 models | 45 units + 10 Leaders (or 20–30 reused base models) |
| Material slots / draw calls | 1 (max 2) per standee | 1–2 | ≤ 2 per visible standee | ≤ 2 |
| Texture | 256×256, VRAM-compressed | 512×512, VRAM-compressed | shared palette/material where possible | 256² ≈ 0.17 MiB; 512² ≈ 0.67 MiB (incl. mips) |
| Skeleton / clips | Optional ≤ 8–12 bones; idle/attack/hit; or rigid/code-driven | ≤ 16 bones; 1–3 clips | Prefer baked sprites for board | 1–3 clips each; clip ≤ 30 KB |
| GLB file size | ≤ 200 KB target / **250 KB max** | ≤ 500 KB target / **600 KB max** | ≤ 3 MB total | ≤ 15 MB total |
| Runtime draw calls | 1–2 per visible standee; target ≤ 24 extra at 12 visible | +2 | ≤ 20 | cap visible/live instances |

- **Reuse over uniqueness:** a 150-card launch pool with 60–90 Units cannot have a unique 512²-texture, 10k-triangle model per card under a 15–40 MB repo budget. Use 20–30 faction base bodies + modular props/weapons + palette variants; map multiple card IDs to one model/variant in the manifest.
- **Live 3D cost warning:** each visible live 3D standee needs a render target and draw pass. Ten to twenty live `SubViewport`s in Compatibility is a serious low-end performance risk and complicates draw-call batching. Bake to sprites for the board; use at most one shared live preview for hover/inspect.

#### Repo, Pages, installer, and time budgets (Proposed)

| Budget | Alpha gate | Launch headroom | Enforcement |
| --- | ---: | ---: | --- |
| Tracked repo payload (all tracked files) | ≤ 25 MB | ≤ 40 MB | `asset_lint.py --check` sums tracked asset bytes + checks total repo size from `git ls-files` in CI. |
| `site/` payload (entire Pages artifact) | ≤ 5 MB | ≤ 8 MB | `asset_lint.py --check` sums `site/` bytes. |
| Any single committed file | ≤ 1 MB hard (leader GLB ≤ 600 KB; card WebP ≤ 120 KB; font ≤ 120 KB) | same | lint per-file caps; exception requires documented decision. |
| All card/Leader/Doctrine runtime art | ≤ 6.0 MB | ≤ 10.5 MB | lint sum by kind. |
| All web card thumbs | ≤ 1.5 MB | ≤ 2.5 MB | lint sum. |
| 3D standees total | ≤ 3 MB for pilot | ≤ 15 MB | lint sum. |
| First Godot import after adding alpha art (cold, dev SSD) | ≤ 15 s | ≤ 20 s | local/perf smoke; not required CI. |
| Cold boot → setup | ≤ 2.5 s dev, ≤ 5 s low-end | same | perf smoke. |
| Setup → arena | ≤ 1.0 s dev, ≤ 2.0 s low-end | same | perf smoke. |
| Required `quality-gate` runtime | stays under 15 min | same | CI timeout; asset lint < 5 s. |

### 2.6 Measurement and benchmark plan

No performance baseline for the art-enabled UI exists because there is no art yet. Establish one in the pilot (P0-6) before mass production.

**Scenarios (GUI runs, not headless):**

1. **Boot → Setup:** launch `godot --path .` to setup screen with the standard content; measure cold process start to first interactive frame, first-frame draw calls, memory.
2. **Setup → Arena:** start a deterministic 1v1 starter mirror (human vs CPU) and wait for the first playable frame; measure setup→arena time, peak hitch, sprite/texture count.
3. **Hover/zoom sweep:** hover over 10 different cards including a Leader, Doctrine, Unit, and token; measure frame-time p95/p99 and one-time texture load hitches.
4. **Scripted turn + combat:** execute a deterministic sequence of ~20 actions covering deploy, attack, block, damage, destroy, and draw; record average/p95 frame time, draw calls, particles active, VRAM.
5. **Long session:** play/auto-play 5 minutes; watch VRAM growth (cache eviction leaks), texture count, memory, and UI responsiveness.
6. **Low-end / fallback drill:** force missing/corrupt art fallback (rename a source in a local temp checkout), confirm placeholder renders and no errors; run in a VM/RDP session if available; if 3D is added, compare `gl_compatibility` vs `mobile` via command-line `--rendering-method`.

**Metrics to capture (save JSON under ignored `reports/perf/`):**

- Frame time p50/p95/p99 and FPS over the scenario; startup/transition timings (`Time.get_ticks_usec`).
- `Performance.get_monitor(...)`: `TIME_FPS`, `TIME_PROCESS`, `RENDER_TOTAL_DRAW_CALLS_IN_FRAME`, `RENDER_TOTAL_PRIMITIVES_IN_FRAME`, `RENDER_TOTAL_OBJECTS_IN_FRAME`, `MEMORY_STATIC`, `RENDER_VIDEO_MEM_USED`, `RENDER_TEXTURE_MEM_USED`; use `RenderingServer.get_rendering_info` if an enum is unavailable in 4.8.
- Texture cache stats from the art loader (`hits`, `misses`, resident count, bytes) and manifest count.
- `asset_lint.py --stats`: repo bytes, site bytes, per-kind totals, largest files.

**Hardware / environment matrix (minimum):**

- Dev baseline: Windows 11, Ryzen 5 2600X, 16 GB, GTX 1070 Ti 4 GB, 2560×1440 (measured current dev environment).
- Integrated Windows 10/11 laptop: Intel Iris Xe / UHD 620 or AMD Radeon Vega iGPU, 8 GB RAM, 1920×1080, on battery.
- Low-end / odd display: 1366×768 or 150% DPI scaling, older Intel HD 520-class if available.
- Remote/VM software or limited OpenGL path: RDP/VM with Compatibility renderer (expect lower performance; must not crash).
- Optional A/B: `--rendering-method mobile` only if 3D work proceeds; record failures explicitly.

**Acceptance thresholds (Proposed):**

- No regression > 10% in average frame time or > 50 additional draw calls versus the pre-art baseline on the dev machine without documented justification.
- 60 FPS average at 1080p on integrated Iris Xe/UHD 620-class; 60 FPS average at 1440p on GTX 1070 Ti-class; p95 ≤ 16.7 ms target, p99 ≤ 33 ms hard.
- Steady-state VRAM ≤ 64 MiB and RSS ≤ 512 MB target (≤ 1 GB hard) on 1v1.
- No first-use art load hitch > 50 ms (preload next likely card/Leader art or generate a small thumb variant if it hitches).
- Boot/setup times within the budgets above; `asset_lint.py --check` fails if repo/site/per-file limits are exceeded.

**Suggested tooling (not yet present):** a small `tools/perf_smoke.gd` (GUI only, optional `--perf-out reports/perf/<label>.json`) that uses Godot's existing boot/dev flags or a tiny presentation harness to run the scenarios, optionally captures viewport PNGs to `reports/perf/shots/` (not committed), and prints a summary table. Keep it out of required `quality-gate`; run locally on the hardware matrix and attach summaries to PRs/milestone reports. Do not add a rendered Linux CI job: headless CI cannot represent Windows GPU behavior and would add flakiness.

---

## 3. Art production pipeline (human + AI + procedural)

### 3.1 Asset target set

Reset-alpha target inventory (current → future launch headroom):

| Kind | Current reset alpha | Future launch | Notes |
| --- | ---: | ---: | --- |
| Card illustrations | 65 (45 Units, 20 non-Units) | 100–120 mono + optional 10 dual | Keyed by reset IDs (`gov_u_tax_assessor`, `ind_u_line_crew`, etc.). 4:3/3:2 art window; strongest need is Units (board presence). |
| Leader illustrations | 10 (2/faction) | 10–15 | Larger/hero treatment; can reuse as leader-zone/deck avatar. |
| Doctrine illustrations | 10 (2/faction) | 15 | Can use more emblematic/abstract compositions; still keyed separately from faction emblem. |
| Token art | 2 (`citizen_token`, `conscript_token`) | 2–4 | Small; also drawable procedurally as fallback. |
| Faction emblems | 5 | 5 | SVG; replaces/refines current procedural marks. |
| Keyword/type icons | 5 card types + 13 keywords (optional) | + | Tiny SVG set; keyword icons optional, keywords remain readable text. |
| Card backs / frames / UI atlas | 1 card back + optional neutral frame/atlas | + faction frames optional | Keep text live; frame is an overlay around the art window. |
| Background | 0 (procedural) | 0–1 | Prefer procedural until board/art direction demands a painted backdrop. |
| 3D standees | 0 | 10 pilot → up to 55 unique or 20–30 base models | Only if designer approves 3D scope; see §2.5/§3.5. |
| VFX | 0 | 4–8 shared sheets / reusable shaders | Mostly code-driven; see §3.6. |
| Fonts | 0 | 3–4 files | Required if art direction calls for a display identity; body readability is non-negotiable. |

Thematic anchors available from `reset-alpha-pool.md` / `FACTION_VISION_OVERVIEW.md` (for briefs, not final art direction): Government "law made real" (assessors, constables, ledgers, seals, tribunals, civic works); Military "organized force" (officers, signal relays, siege bombards, conscript columns); Industry (foundries, line crews, cogwork, assembly jigs, boiler tenders); Commerce (counting houses, collection notices, bonds, receivership, guildmasters); Underworld (lantern-row recruiters, wharf tallymen, cipher wires, backroom ledgers, quiet knocks). Keywords are **ownerless**; art depicts the card's faction and subject, and cross-faction keyword carriers should read as that faction's interpretation (e.g., an Industry acquisition broker, not "a Commerce card").

### 3.2 Card / Leader / Doctrine artwork pipeline (end to end)

**Step 0 — Contract and placeholder (P0).** Define the asset manifest/schema and load it in the UI via a pure catalog helper. Any content ID without an approved runtime image renders the current procedural emblem/token visual. No content schema change is required; no missing-image errors.

**Step 1 — Brief generation (automated from content).** A proposed `tools/asset_new.py` reads the content definition (reset YAML source/compiled dev or legacy JSON when needed) and produces an art brief containing: content ID, display name, kind (`card`/`leader`/`doctrine`), type, faction(s)/primary faction, tier, keywords, rules-text summary, flavor text, design intent/role (the reset YAML has a `design.intent` section), and the locked style-guide tokens. Human/agent writes the visual subject in 1–3 concrete sentences; no final text, symbols, UI, or card frame in the image.

**Step 2 — Candidate generation.** For each approved brief, generate **4 candidates** (more only for Leaders/showcase) using the locked prompt template, fixed style prefix, negative prompt, and fixed model/version per batch. Generate at master-ish resolution (e.g., 1536×1024 or the model's nearest supported ratio) with composition notes for center-safe focal point and the card window's eventual crop. Record tool/provider/model version, prompt file, seed/parameters/request ID (if any), reference images and their licenses, operator, and date in the per-asset source file. Do not use artist names or upload third-party copyrighted reference art.

**Step 3 — Selection and designer approval.** `tools/asset_review.py` builds a contact sheet (ignored `reports/asset-review/`) grouped by faction/type/tier, showing all candidates beside live card text/cost/type and placeholder for context. Designer reviews the batch. Approval is explicit: only after designer sign-off does the source descriptor become `status: approved` with `approved_by`, `approved_on`, and `batch`. `generated`/`candidate` images may be shown in local previews but never in the shipped game/Pages site.

**Step 4 — Cleanup, color matching, crop.** Select the candidate; inspect for artifacts (hands, faces, garbled text/watermarks, unintended logos, bad perspective/scale, wrong faction cues), remove stray signatures/watermarks, apply a per-card crop/transform from master to target aspect using a recorded focal point, optionally apply a subtle shared palette/LUT/contrast pass per faction/style so the batch reads consistently, and upscale only if the model's native resolution is below the master target (use a licensed upscaler and record it). Do not overlay card text or game UI in the illustration. AI text-like artifacts must be removed; no readable lettering unless it is part of a tested, intentional non-game-world texture.

**Step 5 — Export derivatives.** `tools/asset_build.py` (proposed) deterministically converts the approved master to:
- runtime **640×432 WebP (lossy, quality ≈ 85, no alpha)**, target 50–70 KB, hard cap 120 KB, stripping metadata;
- web **320×216 WebP (lossy, quality ≈ 80, no alpha)**, target 10–18 KB, hard cap 30 KB;
- optional 2× or crop variants **only** if the art-direction spike proves the single 640×432 asset fails on 4K/zoom or mobile. Do not pre-generate speculative variants.

Record dimensions, byte counts, and SHA-256 of both derivatives in the manifest. Runtime file path is stable by content ID; the hash enables cache-busting/checking.

**Step 6 — Godot import and commit.** Place the WebP in `assets/...`, run `godot --headless --path . --import` with pinned 4.8, and commit the source WebP, its `.import` sidecar, the per-asset source YAML/prompt, the regenerated manifest, any site thumb + generated site HTML change, and tests. Never commit `.godot/imported/*.ctex`, candidates, masters, or contact sheets.

**Step 7 — UI display and QA.** `UiCardWidget._draw_art` draws the resolved texture into `art_rect` (maintaining aspect via center crop/fill if needed), then draws border/shade/status overlays as today. Check at 1280×720, 1920×1080, 2560×1440, and with fallback forced. Text/pips/rules never come from the image.

**Batch cadence (Proposed):** 5-faction pilot (10 images: 2 per faction, mixing Unit + non-Unit/Leader/Doctrine) → style lock → one batch per faction (13 cards + 2 Leaders + 2 Doctrines = 17 images; Underworld/Military/etc. in any order) → tokens/emblems/icons → optional frames/fonts. At ~17 images/batch, the designer reviews one focused contact sheet at a time rather than 85 loose files.

### 3.3 Prompt and style-guide library; consistency methods

Proposed files under `data/assets/style/`:

- `style-guide.md` — human-readable art direction: medium, lighting, palette roles, composition, allowed motifs, negative list ("no card frames, no UI, no readable text, no watermarks, no logos, no photorealism unless approved"), crop/safe-area rules, faction visual cues, accessibility contrast constraints. Owned by spike 01/designer; technical pipeline only consumes it.
- `palette.json` — machine-readable palette tokens: faction primary/accent/dark/light, neutral metals, warning/danger/success, UI background/text, rarity/tier cues if any. This should become the single source for generated `UiTheme` constants and site CSS in a later phase (currently colors are duplicated in `theme.gd`, `build_site_cards.py`, and `site/index.html`). Do not make art colors depend on CSS; they are references for grading and review.
- `prompt-template.md` — locked style prefix/suffix and slot order: `[global style + medium + lighting + palette anchors] + [faction visual language] + [card subject/action] + [composition/crop/safe area] + [negative prompt]`. Keep it short and stable; put per-card detail only in subject slots.
- `prompts/{cards,leaders,doctrines,tokens,factions,ui,units3d,vfx,fonts}/<id>.md` — each prompt file contains the rendered prompt, negative prompt, reference list, model/version, seed/params, and iteration notes. Diffable, reviewable, generated from template + subject brief for the current run.

**Consistency methods (practical for a small/AI-assisted team):**

1. Lock one image model/version and sampler/settings for a whole batch; record it. Mixing models mid-batch is the main source of style drift.
2. Use a shared style prefix and a fixed negative list; keep the same aspect/safe-area composition instructions on every card.
3. Keep a small curated style reference set (approved pilot images/our own concept boards, not third-party art) and use it as image-to-image/reference conditioning if the tool supports it; record reference files and rights.
4. Apply a shared post-grade per faction (same contrast/saturation/LUT curve) and check contact sheets by faction, not just individual cards.
5. Keep silhouettes/values readable at the smallest board size (~20–30 px art band today; larger if art direction expands it): one clear focal subject, dark background separation, avoid tiny critical detail.
6. Enforce a QA checklist before approval: correct card/faction/type, no text/watermark/logo, no obvious anatomical/object artifact, center focal point within safe crop, value contrast against card body, consistent palette, no referenced artist/style copy, provenance fields complete.
7. Automated assistance only as warning: optional palette-distance/color-histogram checks and image similarity to approved references can flag outliers for human review, never replace designer approval.

### 3.4 Storage layout, naming, metadata, and manifest

See §5.1 for the full directory tree and §5.2 for a manifest sketch. Key rules:

- **Naming:** lowercase snake_case content IDs for all filenames; no spaces/version suffixes in runtime paths (e.g., `assets/cards/gov_u_tax_assessor.webp`). Alternate art, if ever added, gets an explicit suffix/variant field in the manifest, not an overwritten file.
- **Content-keyed lookup:** manifest entries carry `content_kind`, `content_id`, `generation`, `primary_faction`, `factions`, `card_type`, `tier`, `keywords` derived from content definitions. Runtime resolves by `(content_kind, content_id)`; no card-name string matching. Legacy IDs remain absent/placeholder until cutover.
- **One source descriptor per asset** under `data/assets/source/.../<id>.yaml` (merge-friendly for parallel agents). A deterministic compiler merges sorted descriptors into `data/assets/asset-manifest.json` (checked in, `--check` in CI). Agents never hand-edit the merged manifest.
- **Provenance per asset** lives in the source descriptor and is copied into the manifest: source kind (`ai_generated`/`hand_made`/`procedural`/`hybrid`), tool/provider/model/version, prompt path, seed/params, reference assets + rights, master location, human edits, upscaler, license, terms URL/snapshot date, approver/date/batch, alt text.
- **Masters stay outside the repo:** `art-source/masters/`, `art-source/candidates/`, `art-source/blender/` are local/external working storage, ignored by Git and protected from Godot scanning with a `.gdignore` file inside (implementation phase). Provenance points to the master path but does not ship it. If archival is needed, use a separate designer archive/release asset, not regular Git.
- **Site copies** live only under `site/assets/` and are generated from the same build, checked by `asset_lint.py`. Do not point `site/` pages at `../assets/` or duplicate full-res files.

### 3.5 3D model / standee pipeline (contingent on designer approval)

**Recommended authoring options, in order for this repo:**

1. **Baked standees from a small 3D kit (best alpha cost/benefit):** author low-poly standees in Blender (manual or `bpy` Python scripts) or generate a concept/base mesh and retopologize, export GLB, then render a high-quality static PNG/WebP and optionally a tiny idle flipbook for the board. The game still ships 2D textures and stays in Compatibility without live viewport cost.
2. **Procedural kitbash with Blender Python (`bpy`) and Godot-side palette variants:** reusable head/torso/limb/gear components and 5 faction kits; agent-friendly, deterministic source scripts, small GLBs; cheap to iterate and restyle. Blender is a dev-time tool, not a player/CI dependency.
3. **AI text/image-to-3D generation (free/local options only for this pipeline):** TripoSR (MIT) or TRELLIS (MIT, with a separate NVIDIA dependency check) can produce rough blockouts, but expect cleanup/retopo/UV/texture work; validate commercial terms and record provider/model. Avoid non-permissive or territory-restricted models (e.g., Hunyuan3D Community License) unless the designer accepts the restrictions, and do not ship raw high-poly generated meshes directly. See §4.8.5.

**Authoring/export conventions:**

- Use one source `.blend` per model in ignored `art-source/blender/` (optional versioned under external archive); export **`.glb`** (binary glTF, embedded or shared textures) to `assets/units3d/<model_id>.glb`; commit `.glb` and `.import`; never commit `.blend` or generated `.scn`.
- Apply transforms; consistent units/orientation (+Y up, forward axis documented in manifest); origin at feet/ground; consistent scale across models; normals checked; single mesh or one skinned mesh where possible; 1 material (max 2) with shared texture/vertex colors/palette tint; power-of-two textures (256² standard, 512² Leaders), VRAM-compressed.
- Rig/animate only where it earns its cost: rigid or 4–8 bones for idle/attack/hit, 12–24 fps, clip length 1–2 s; short clips only. Export animation clips with clear names (`idle`, `attack`, `hit`) mapped in manifest. If a standee is baked to sprites, record the source model and bake settings; no runtime animation file needed.
- **Model variants / reuse:** manifest maps each content ID to `{model_id, variant, scale, palette, clips, preview_kind}`. One base faction model can serve multiple cards via tint/prop variants. Tokens can map to shared Citizen/Conscript models. Dual-faction/coalition cards use primary-faction visual identity with a secondary accent in palette; do not duplicate a second model unless approved.
- **Placeholder standees:** no approved model → current 2D card art/emblem; optionally a simple procedural billboard/standee silhouette in the 3D preview. The board must remain fully playable and readable with zero 3D models.
- **Metadata:** included in the same asset manifest with `kind: "unit3d"`, model path, triangle count, texture bytes, clips, preview/baked sprite paths, content mappings, source/license/review.
- **Budget guardrails:** never model all 65/150 cards uniquely by default. Approve a 10-model pilot (e.g., 5 Leaders + 5 signature Units) and measure before committing to 55/100. If live 3D is ever enabled, render to one shared `SubViewport` or at most a few, and test on integrated GPUs; GL Compatibility is the default mode.

### 3.6 Animation / VFX asset pipeline

The existing `UiMotion`/`UiArenaFeedback` foundation is the right base: pure `plan_feedback(events)` maps engine events to descriptors; execution tweens/pulses/floats/beams asynchronously; no rules code; headless-safe. Extend it rather than building a parallel animation system.

**Decision rules — raster vs procedural:**

| Need | Preferred implementation | Why |
| --- | --- | --- |
| Card spawn, move, hover, selection, playable glow, panel pulse, life/resource float, damage number/shake, phase highlight | **Code/Tween/StyleBox/procedural draw** (existing `UiMotion`) | Resolution-independent, tiny/zero asset bytes, easy to theme, diffable, no atlas switching. Headless tests stay trivial. |
| Beams/lines/link trails, soft glows, tint flashes, color emphasis | **2D procedural `Line2D`/draw or a reusable 2D shader** with code fallback | No per-card assets; scales with `ui_scale`. |
| Impact bursts, smoke, embers, organic magic/steam where particles/tweens look cheap | **Shared flipbook/particle texture** (4–8 reusable sheets) | Reuse across cards; bounded file/VRAM; authored look where procedural quality is insufficient. |
| 3D standee idle/attack/hit | **`AnimationPlayer` clips on the standee** if live; or baked flipbook if rendered to sprites | `AnimationPlayer` is right for skeletal/multi-track clips; code still triggers clips from engine events. |
| Screen-filling cutscenes, video, per-card unique animations | **Avoid in alpha** | Size/performance/maintenance risk; E-27 scope discipline. |

**Rules for VFX assets:**

- Map effects by **reusable VFX preset ID** (e.g., `impact.generic`, `impact.shadow`, `buff.accent`, `damage.fire`, `token.spawn`) not per-card code. The card/content data should not name raw asset paths or shader internals; a UI presentation mapping chooses preset + tint by event/faction/type if needed. Cards can share all VFX.
- Additive-only integration: new effects subscribe to existing engine events/feedback descriptors after state is already committed; they never block input, action submission, phase progression, or timers. Auto-advance delays remain UI-only and must not be lengthened for animation.
- Cosmetic randomness (flipbook start frame, particle scatter, tiny timing jitter) uses a dedicated UI RNG seeded from a stable UI/event value, never the engine's `DeterministicRng` or gameplay seed; it never feeds rules/state/hash.
- Headless/no-display safety: every visual effect must be skippable/no-op when there is no scene tree or in headless tests. Pure `plan_feedback` tests cover descriptors; any visual-only helper stays `RefCounted`/pure where possible.
- Respect `Reduce motion` (later user setting): non-essential shakes, flashes, particles, and idle loops are disabled; state changes remain legible through text/badges.
- **Budgets:** 4–8 shared flipbook sheets (512×512 4×4, ≤ 200 KB each, ≤ 1.6 MB total; VRAM cap 4 resident = 4 MiB); particle counts ≤ 256 active, ≤ 4 simultaneous bursts; no per-card unique sheet in alpha; 3D clips included in GLB budgets. If audio is ever added: mono short SFX OGG/WAV ≤ 80 KB, music OGG loops ≤ 2 MB, total ≤ 5 MB.

### 3.7 Emblem / icon / font / UI texture pipeline

**Emblems and icons**

- Current `UiEmblem` and `UiCardDecor.draw_type_icon` are code-drawn vectors. For alpha, keep them as fallback and only replace/refine if spike 01 wants specific marks: author **SVG** (24/48/96 viewBox) for five faction emblems, five card types, optional 13 keyword icons/counters, and simple UI glyphs. No text/fonts embedded in SVG; use flat fills/simple strokes compatible with Godot's SVG rasterizer. If an SVG uses unsupported filters/gradients, export a 2×/4× PNG instead.
- Import via Godot as `.svg` with a per-file `svg/scale` high enough for target display (e.g., render to 96–128 px); keep files ≤ 10 KB each. Do not ship both an unused SVG and a duplicate PNG unless both are referenced.
- Tokens are small RGBA art (256×256, lossless WebP/PNG); they may also be generated procedurally (current ring/glyph/flag) until approved art exists.

**Fonts**

- No fonts are shipped today; UI falls back to `ThemeDB.fallback_font` and `Theme` defaults. A dark-industrial game identity likely needs one display/heading face plus one highly readable body face. Select **open-license (OFL or equivalent)** families after art direction; do not assume a system font can be redistributed. Free candidates evaluated in §4.8.3 (e.g., Barlow / Barlow Condensed + IBM Plex Sans, with Cinzel/Rajdhani/Inter/JetBrains Mono as alternatives).
- Ship `assets/fonts/<family>-<weight>.ttf` (or WOFF2 if Godot import/toolchain handles it; validate) plus the full license text (e.g., `OFL-<family>.txt`) beside the font and record it in the manifest. Subset to needed Latin glyph sets using a pinned tool if file size matters (target ≤ 120 KB per file, ≤ 400 KB total).
- Wire fonts in **two places**: `UiTheme.make_theme()` (`theme.default_font`/font variations for Labels/Buttons/RichTextLabel) and custom-draw call sites that currently hardcode `ThemeDB.fallback_font` (`card_widget.gd`, `card_type_decor.gd`, and any other `_draw` text). Use a single `UiFonts`/theme helper to avoid drift. Verify text fit in the existing fit/truncate helpers with the new metrics at 1280×720 and 2560×1440; do not shrink rules text below readability.
- Site typography may use WOFF2 subsets in `site/assets/fonts/` if adopted; include the same license notice on the site; fonts must remain readable and not depend on Segoe UI for core UI if brand consistency matters (current site CSS uses a system stack, which is fine as a fallback).

**Palette / theme tokens**

- Move the duplicated palette (currently `theme.gd` constants, `build_site_cards.py` CSS, `site/index.html` CSS) to `data/assets/style/palette.json` (or `data/ui/palette.json`) as the source of truth in the implementation phase. Generate `src/ui/generated_palette.gd` constants and the site CSS variables from it with a checked script, or load it at runtime; typed GDScript constants + generated site CSS preserve current static usage and CI `--check` catches drift.
- Palette tokens should cover faction accents, surfaces/borders/text, warning/success/danger, rarity/tier cues (if any), and glow values. Art uses palette anchors for grading/briefs, not hard-coded color names.

**Buttons, frames, and 9-patch art**

- Keep `StyleBoxFlat` as the default/fallback. If textured chrome is approved, deliver a single `assets/ui/atlas/ui_core.webp` (or `.png`) with 9-patch frames and state slices, imported losslessly; define `StyleBoxTexture` margins/content margins in `UiTheme` and map button states (`normal`, `hover`, `pressed`, `disabled`, `focus`) to atlas regions. No baked labels in button textures; text stays dynamic.
- Card frames (optional): one neutral frame overlay with tintable faction accents is cheaper than six faction frames for alpha (one 512×716 RGBA file, 1.4 MiB VRAM/file, ≤ 150 KB file). If faction frames are desired, cap at six files ≤ 900 KB total and keep the neutral fallback. Frame overlays sit above the clipped art texture and below live text/pips/status badges.
- Keep an art fallback for every lookup (`ResourceLoader.exists`/manifest status) so missing, placeholder, or unapproved assets never produce pink textures or errors. The UI must build and tests must pass with the `assets/` art files absent.

### 3.8 Generated-file, provenance, licensing, and optimization policy

| Item | Commit? | Rule |
| --- | --- | --- |
| Approved runtime art (WebP), site thumbs, icons, fonts, GLBs | **Yes** | Optimized derivatives only; stable snake_case paths; hashes in manifest. |
| `.import` sidecars | **Yes** | Generated by Godot 4.8; commit with each source asset (matches existing icon policy); do not hand-edit UIDs. |
| `.godot/imported/*.ctex`, `.godot/` cache | **No** | Ignored, regenerated by `--import`. |
| Per-asset source descriptors and prompts | **Yes** | Diffable provenance; one file per asset to reduce merge conflicts. |
| Compiled `data/assets/asset-manifest.json` | **Yes** | Generated deterministically; `--check` in CI; agents never hand-edit. |
| `site/assets/...` and regenerated `site/cards.html` | **Yes** | Generated deterministically; checked in; `--check` in CI; Pages deploys only `site/`. |
| Contact sheets, candidates, perf JSON, screenshots, review notes | **No** (`reports/`) | Ignored working/report artifacts; not part of the PR diff unless a human attaches a summary image outside the repo. |
| Masters (PNG/TIFF/PSD/Blend), raw AI candidates | **No** | Live in external/ignored `art-source/`; never ship; provenance records master path/seed/tool. |
| API keys, provider tokens, local paths | **No** | Environment variables only; lint rejects patterns/absolute user paths in manifests. |

**Provenance/license minimum fields per asset (enforced for `approved`):**

- `source.kind` (`ai_generated`, `hand_made`, `procedural`, `hybrid`), `tool`/model/provider/version, `prompt_file`, `seed`/params where available, `generated_on` date. Seeds are recorded for reproducibility *attempts*, but providers may change behavior; the committed derivative + hash is the authoritative output.
- `source.references` list with source/license for any reference images; `source.human_edits` (description/bool), `source.upscaler` if used.
- `source.license` (e.g., project-original, CC0, OFL, commissioned work-for-hire, etc.), `source.terms_snapshot` for AI/third-party tools, `source.attribution` if required.
- `review.status`, `approved_by`, `approved_on`, `batch`; `alt_text` for web accessibility (short description of the image, not rules text).
- Until **U-01** is resolved, use an explicit `license: pending-U-01` and treat committed art as provisional; designer must confirm whether project art is under the repo license or all-rights-reserved and whether AI-generated assets are acceptable for public/commercial distribution. This report is not legal advice; flag for designer review.

**Image optimization checklist in `asset_build.py`:**

1. Start from approved master; apply recorded crop/focal point to target aspect.
2. Resize with high-quality resampling to exact 640×432 (runtime) and 320×216 (web); no runtime upscaling beyond master.
3. Optional shared grade (documented in source descriptor); verify no text/watermark; strip all metadata (EXIF/XMP/IPTC/C2PA if not explicitly wanted) to avoid leaking local paths/tool data and save bytes.
4. Encode WebP lossy q85 (runtime) / q80 (web), method 6, no alpha; verify decoded dimensions/format and hard byte caps; compute SHA-256 and byte count.
5. For PNG/alpha assets: optimize losslessly (`oxipng`/Pillow optimize) and enforce per-file cap; do not quantize painted gradients without review.
6. Run asset lint; run Godot `--import` to refresh `.import` and cache; verify fallback path and UI smoke.
7. Commit only the derivative files listed in the manifest and site outputs; never commit temp/encoded candidates.

---

## 4. Workflow and tooling roadmap for an AI-agent + designer team

### 4.1 Proposed tooling inventory

Keep scripts small, stdlib-first, deterministic, with `--check` support, mirroring `tools/card_new.py` / `tools/content_compile.py` patterns. All proposed scripts can be built from the **free libraries** in §4.8.1 (Pillow for image work, optional oxipng/libwebp/fonttools, glTF-Transform/glTF-Validator for 3D, plain HTML/CSS for review). Pin new Python dependencies (likely **Pillow**, plus **fonttools** only if font subsetting is added) in `tools/requirements-dev.txt`, installed in CI alongside gdtoolkit/jsonschema/PyYAML; Godot import remains the only Godot step. No API secrets in scripts/repo, and no paid asset-management/DAM service is required.

| Tool (proposed) | Responsibility | Key modes/flags |
| --- | --- | --- |
| `tools/asset_new.py` | Read content definitions (reset source/compiled dev first, legacy optional); scaffold per-asset source YAML + generated prompt/brief; refuse unknown IDs/kinds; batch by faction. | `--kind card_art --content-id gov_u_tax_assessor`; `--batch card_art --faction government` |
| `tools/asset_build.py` | Read approved source descriptors + masters; crop/resize/encode WebP; write runtime + site derivatives; compile `data/assets/asset-manifest.json`; copy web files; optionally update site HTML via `build_site_cards.py`. No network calls. | `--id ...`, `--batch ...`, `--all` |
| `tools/asset_build.py --check` (or `asset_lint.py --check`) | Fail if manifest/site outputs are stale, hashes/sizes don't match, or a deterministic rebuild would differ. | CI step. |
| `tools/asset_lint.py` | Schema + semantic validation: content ID mapping, status/license/review completeness, paths/hash/dims/aspect/per-file caps/coverage/orphans/duplicate hashes, repo/site/per-kind budgets, no masters/candidates/temp, site assets parity, legacy/reset boundary. | `--check`; `--stats` (print table); `--json` |
| `tools/asset_review.py` | Generate static HTML contact sheet from descriptors/candidates/current fallback; filter by faction/batch/status; show brief/prompt/provenance/budget warnings. Writes only under `reports/asset-review/` (ignored). | `--batch`, `--all`, `--include-candidates` |
| `tools/perf_smoke.gd` (optional, later) | GUI-only perf/screenshot harness for §2.6; writes JSON/PNGs under ignored `reports/perf/`. | `--scenario boot|arena|hover|combat`, `--out ...` |
| `tools/blender/` (optional, later) | Headless Blender kitbash/export scripts; never required at runtime/CI. | `blender --background --python ...` |
| Extend `tools/build_site_cards.py` | Render approved thumbs in `site/cards.html` (`<img loading="lazy" width height alt>`), placeholder CSS for missing, keep `--check` deterministic. Only after cutover or with a pure legacy mapping. | `--check` |
| Extend `tools/ci.py` | Add `asset_lint.py --check` (and `asset_build.py --check`) after site-cards check, before Godot import. Keep job name `quality-gate`. | local + CI. |
| Extend `tools/build_installer.ps1` | Only when icon changes: regenerate ICO from master and rebuild setup stub; commit via script. No pipeline dependency on art otherwise. | manual. |

Do not build a Godot editor plugin or a database for the MVP; YAML/JSON + Python + generated HTML is enough and is easy for agents to edit and review. A future `docs/asset-pipeline.md` should document the contract once implemented.

### 4.2 Request → generate → review → approve → integrate workflow

```
content definition (reset source/compiled dev)
  └─ asset_new.py ─► data/assets/source/<kind>/<id>.yaml + prompt
          └─ agent generates N candidates ─► art-source/candidates/<id>/<run>/
                  └─ asset_review.py ─► reports/asset-review/contact-sheet.html
                          └─ designer review (approve/revise/reject)
                                  └─ asset_build.py ─► assets/...webp + site/assets/...webp
                                          ├─ data/assets/asset-manifest.json (compiled)
                                          ├─ godot --headless --path . --import (.import sidecars)
                                          └─ site/cards.html (only approved art)
                                                  └─ asset_lint.py --check + quality-gate + PR
```

- Work in **batches by faction** with a single integrating agent/PR per batch; parallel agents can generate candidates for different cards independently because each has its own source/prompt files. Regeneration of the compiled manifest and `site/cards.html` is the only shared-file step—do it serially or let the integration agent do it, never resolve merge conflicts by hand-editing generated JSON/HTML.
- The designer's approval surface is the generated contact sheet (plus the PR summary); approval is recorded in the descriptor only after explicit sign-off. Style lock happens after the pilot; later batches should need only exception review, not re-litigating style.
- PR descriptions (per AGENTS.md) should list: batch IDs, approved count, placeholder count, `asset_lint --stats` before/after (repo/site bytes), Godot import/test results, and any license/decision flags. Never attach generated reports to the repo; paste key numbers in the PR/milestone report.

### 4.3 Prompt templates and style consistency review

- Keep **one locked template** in `data/assets/style/prompt-template.md`; per-asset prompt files are outputs of the template + subject. Version the style guide (e.g., `style_version: 1`) and record it in every descriptor; changing the template starts a new style version and requires a new pilot review.
- Template sections (in order): global style/medium/lighting; palette anchors/faction visual language; subject/action (one clear narrative moment); composition/crop/safe area (center focal point, readable silhouette, no text); negative prompt; tool parameters.
- Review process: automatic lint/format gates first; then style review against the QA checklist (§3.3); then designer visual review on contact sheet; then technical review (dimensions/bytes/fallback/perf). Approval status only after all three.
- Optional automated warnings (not gates): dominant-color palette distance vs style tokens, tiny-thumbnail legibility heuristic, duplicate/near-duplicate hash/perceptual hash check, missing provenance fields, image byte outlier. Keep thresholds conservative and always allow designer override.

### 4.4 Integration tests and CI rules

**Python tests (`tools/tests/test_asset_pipeline.py` proposed):**

- Manifest schema validity; compiled manifest deterministic (`--check`); source descriptor parsing; content-ID resolution for reset compiled dev IDs; reject unknown IDs/kinds, missing required provenance on `approved`, `approved` without reviewer/date, invalid paths/traversal, absolute local paths, duplicate asset IDs.
- File checks: path exists, file format matches kind, dimensions/aspect exact, byte caps, SHA-256 matches, no masters/candidates/orphan files under `assets/`/`site/assets/`.
- Coverage/status matrix: every content ID either `placeholder` or has a valid approved runtime path; counts reported; no placeholder silently ships as approved; site only exposes approved art.
- Budgets: tracked asset bytes, developed repo payload (if measurable from `git ls-files`), site bytes, per-kind totals, max file size; failure messages name the offending asset and limit.
- Site parity: `site/assets/...` hash/dims match manifest web derivatives; `build_site_cards.py --check` picks them up after cutover; no reset/legacy boundary violation before cutover.
- Build determinism: run conversion from fixture master twice in temp dir → byte-identical output/manifest (within same Pillow/libwebp versions pinned; record tool versions in manifest only if drift matters—prefer pinning in requirements and no volatile timestamps).

**Godot headless tests (`tests/unit/ui/asset_library_test.gd` + architecture):**

- Pure `UiAssetCatalog` (or `UiArtLibrary`) loads/parses `data/assets/asset-manifest.json`, resolves `(kind, content_id)` → runtime path/placeholder flag, handles unknown IDs/missing manifest/empty manifest, returns deterministic fallback. No `Control`/renderer needed; tests run in `tests/run_tests.gd`.
- Architecture test: `src/core/` and `src/content/` contain no `res://assets/`, `Texture2D`, `load("res://assets`, or `ImageTexture` references; asset catalog sits in `src/ui/` (or a dedicated presentation-only helper); no rules computations added to art helpers.
- UI smoke/fallback: existing headless UI-boundary tests must pass; optionally instantiate `UiCardWidget` in a headless-safe way only if the test framework already permits it—otherwise test draw-decisions via pure helpers (texture path resolution/fallback) rather than rendering.
- No new rules tests or gameplay changes are needed; determinism/replay hashes must remain untouched (cosmetic RNG never enters core).

**CI steps (Proposed addition to `tools/ci.py`):**

1. existing content/manifest/site checks,
2. **`python tools/asset_build.py --check`** (manifest/site assets up to date) and **`python tools/asset_lint.py --check --stats`** (schema/coverage/budgets),
3. `godot --headless --path . --import` (now also compiles the new textures),
4. existing Python tests, format/lint, headless Godot tests, smoke.

Keep `quality-gate` as the required check name, timeout 15 min. Do not add rendered screenshots, interactivity, or performance benchmarks to required CI; run those locally/optionally per §2.6. `balanced-gate`/Pages workflows are unaffected except that Pages deploys the larger `site/`; monitor Pages deploy time/size after art integration.

### 4.5 Git, Pages, installer, and caching impacts

- **No Git LFS now.** Current consumer paths are plain Git and GitHub source zip: `Installer.cs` clones/downloads archive, `install.ps1` does not run `git lfs install/pull`, `actions/checkout` has no `lfs: true`, and Pages uploads only `site/`. Introducing LFS would require changing all of those plus documentation, and would add a new failure mode for players. Keep optimized derivatives as normal Git blobs. Revisit only if designers require versioned masters in-repo (prefer external archive) or total assets exceed the hard budgets.
- **Tracked payload is a player download and update cost.** Every added asset is downloaded by new installs and pulled on updates; the game has no binary patch/delta asset channel. Keep alpha art payload small; show repo/site byte deltas in batch PRs.
- **Pages size/caching.** The site artifact is currently 981 KB; with 85 thumbs it grows by ~1–1.5 MB plus `cards.html` markup, still ~2.5–3 MB. Keep full-res out of `site/`. For cache invalidation on Pages, either include a short content hash in site thumb filenames (e.g., `assets/cards/gov_u_tax_assessor.<sha8>.webp`, recorded in manifest) or rely on Pages invalidation; content-hashed web filenames are safest and the generator can clean old files with `--check` detecting strays. Runtime paths can stay stable (updated with git pull).
- **Installer/update:** `install.ps1` runs `--import` on first launch only when class cache is missing; updates that add assets will trigger Godot to import new files on the next launch. Keep cold import ≤ 15 s target and verify updates from an older checkout. `tools/build_installer.ps1` need not run for normal art additions; only icon changes require rebuilding `site/IronCharter-Setup.exe` (track which asset/master produced `icon.ico` and keep `.ico`/installer in sync manually or with a future check).
- **`.gitignore`/`.gitattributes` updates in implementation phase:** add `art-source/` (plus `.gdignore` inside if local) and any temp export folders; ensure `reports/` has `.gdignore` (or keep contact sheets out of Godot's scan) so generated previews don't bloat `.godot/`; mark `*.glb`, `*.bin`, `*.ico`, `*.woff2`, `*.ktx` binary in `.gitattributes`; keep `site/.gdignore`. These are implementation changes after acceptance, not made by this report.
- **Multi-agent scale:** 85 source YAML + 85 prompt files are small text files and merge cleanly; generated manifest/site outputs are the only contention points. Batch by faction keeps PRs reviewable and lets candidate generation run in parallel.

### 4.6 Phased MVP vs later production, and rough cost/time estimates

**Phasing (Proposed; effort in focused agent sessions, rough):**

| Phase | Scope | Effort | Exit criteria |
| --- | --- | --- | --- |
| **P0 — Contract + pilot** | Lock art direction/aspect/license/AI tool/3D scope; add layout, schema, budget file, `.gitignore`/`.gitattributes` updates, asset tooling + tests, runtime fallback/catalog hook, contact sheet, 10-image pilot, perf baseline + measurements. | ~5–8 agent sessions + designer review (2–4 h) across 1–2 weeks | Pilot approved by designer; budgets/perf measured and re-baselined if needed; CI asset gate green with 0 risks. |
| **P1 — Alpha art batch** | 65 cards + 10 Leaders + 10 Doctrines (85) in faction batches; tokens + 5 SVG emblems (+ optional type/keyword icons); site thumbs + `cards.html` integration (at cutover or mapped); optional fonts/neutral frame; update docs; low-end/perf pass. | ~6–10 agent sessions + designer batch reviews (2–4 h total) | All 85 approved or explicit placeholders; tracked repo ≤ 25 MB, site ≤ 5 MB; perf budgets met; no headless regressions. |
| **P2 — Later production** | 3D standee pilot (10 baked/live models), optional VFX sheets/shaders, optional board background/audio, 3D/standee batch (reuse 20–30 base models), launch pool to 100–120 + dual-faction art, export/PCK evaluation. | ~8–16 agent sessions depending on 3D/VFX scope; designer gates at each sub-phase | 3D/VFX scoped by designer; budgets/spikes validated; launch content has approved art or intentional placeholders. |

**Rough cost/time comparison (planning ranges, not quotes; verify current provider pricing and contractor rates):**

| Approach | Marginal cost | Time | Fit / caveats |
| --- | --- | --- | --- |
| AI-generated illustration batch (4 candidates/card, ~1MP drafts) | **Free/local stack (§4.8.4): $0 API/model cost** + electricity/agent time. Optional hosted/premium provider: roughly **$20–$150** for 85 cards depending on terms/retries (verify current pricing; free tiers may have non-commercial/data-use limits). | Generation minutes/batch; agent curation/crop/export ~1–3 min/card once tooled; designer review 2–4 h total | Best cost/speed; non-deterministic, style drift/artifacts risk; requires model license/terms decision and human/designer selection. Local 4 GB GPU favors SD1.5/SDXL or quantized models. |
| Hand-painted/commissioned illustration | Roughly **$75–$300+ per card** for entry/mid indie artists; **$6k–$25k+** for 85 cards (pro rates higher) | 2–8 h per card; 170–680+ artist hours | Highest bespoke quality/ownership clarity; too slow/expensive for full alpha at current scale; could be used selectively for Leaders/hero cards or key brand pieces. |
| Procedural SVG/code icons, emblems, UI, fallback art | Near zero cash cost (agent time) | ~15–60 min per icon/set; 2–4 sessions for icons/emblems/frames | Best for icons/emblems/UI chrome; no license risk if original; keep procedural fallback. |
| 3D standee kitbash/procedural by agent in Blender | Near zero cash cost (tool is free); agent time | ~20–60 min per base model once kit exists; 10-model pilot ~1–3 sessions, plus review/bake | Best 3D cost path; needs Blender skill/scripts and retopo discipline; bake to 2D for board. |
| AI image-to-3D + cleanup | **Free/local TripoSR/TRELLIS: $0 model cost** + electricity/time; optional hosted service ~$0.10–$2+ per generation (terms/credits vary) | Cleanup/retopo 15–45 min/model; 10 models ~2–4 sessions including review | Useful for concepts/blockouts; raw outputs often too heavy/rough; check code + weight/dependency licenses (TRELLIS `nvdiffrast`, avoid territory-restricted models). |
| Human low-poly 3D contractor | Roughly **$50–$150+ per simple standee** | 2–6 h each | Selective use only for hero Leaders/brand pieces; not for full pool at alpha. |
| Open-license fonts | $0 (OFL), plus integration time | ~0.5–1.5 sessions for selection, subsetting, theme wiring, tests | Must ship license notices and verify small-size readability. |

### 4.7 Licensing/commercial risks and designer decisions needed

| ID | Decision needed | Why / impact | Recommended default (Proposed) |
| --- | --- | --- | --- |
| **V-D1** | **Asset/repo license & public-release policy** (ties **U-01**; no LICENSE currently) | Public repo exposes every committed asset; unclear whether art is under a permissive repo license or all-rights-reserved; third-party/AI terms. Blocks committing/publishing new art. | Before committing new art: confirm code/content/asset licensing and AI-commercial-use policy; until then use `license: pending-U-01` and avoid third-party/reference art. Prefer project-original/hand-made/CC0/OFL with recorded provenance; decide if art is all-rights-reserved while code is open. |
| **V-D2** | **Art direction, card art-window layout, aspect, safe crop** (spike 01 + **U-10**) | Drives every master/composition and whether current 20%-height band grows to 3:2/4:3; changes budgets/batch count. | Wait for spike 01/designer lock; provisional 3:2 landscape (640×432 runtime) with center safe area; run 10-image pilot before batch. |
| **V-D3** | **Approved image-generation tool(s), model versions, terms & attribution** | Provider terms/copyright/commercial use vary; mixing models causes style drift; reference-image rights. | Use a free/local stack from §4.8.4: InvokeAI (Apache-2.0) or ComfyUI (GPL-3.0, tool only) with Apache-2.0 checkpoints (FLUX.1 `[schnell]`, FLUX.2 `[klein]` 4B, Qwen-Image original) or OpenRAIL SD1.5/SDXL base; avoid FLUX `[dev]`/non-commercial weights and verify every checkpoint/LoRA license. Pin model revision/license snapshot, no artist-name prompts, no third-party reference art, no secrets in repo. |
| **V-D4** | **3D standees in alpha? Baked sprites vs live SubViewport?** (spike 02 + **E-27**) | 3D is the largest cost/performance/repo risk; full 3D conflicts with 2D-first Compatibility default. | Keep 2D-first. Approve only a 10-model baked-standee pilot (or one shared hover SubViewport) after 2D alpha art; decide based on pilot perf/cost; defer full 3D board. |
| **V-D5** | **Master/original file retention** | Masters/candidates are large and not needed at runtime; public repo should not carry them; backups matter for future edits. | Keep masters in external/designer-controlled archive; repo ships only optimized derivatives + provenance; no Git LFS now. |
| **V-D6** | **Font choice & web typography** | Licensing, brand identity, readability at card/UI sizes; custom draw font wiring. | Choose OFL/redistributable display + body pair with spike 01; subset; ship license files; verify 10–14 px readability and both Theme/custom-draw paths. |
| **V-D7** | **Legacy live vs reset cutover art visibility** | Reset IDs (target) differ from legacy IDs currently shown by game/site; art keyed to reset IDs won't appear in live legacy UI until cutover. | Key all art to reset IDs; keep placeholders for legacy; if designer wants art visible before RESET-50, approve a small explicit legacy→reset alias map as a separate change (no duplicate assets). |
| **V-D8** | **Audio scope and VFX ambition** (ties **E-27**) | Sound/music assets add repo/installer/VRAM and licensing; "unnecessary visual effects" are a non-goal. | Defer audio unless explicitly scoped; alpha VFX = reusable code/tween + at most 4–8 flipbooks; no per-card effects. |
| **V-D9** | **Third-party free/CC asset policy and attribution surface** | CC-BY is permissive with attribution; CC-BY-SA/GPL/NC assets conflict with an open-ended U-01 license or commercial plans; attribution must be visible to users. | Allow CC0/CC-BY/OFL/ISC/MIT/Apache/BSD with a `data/assets/LICENSES.json` + `THIRD_PARTY_NOTICES.md` + site colophon; ban CC-BY-NC/SA/GPL/unknown-license art by default; designer confirms whether third-party art is acceptable at all in the public repo (custom/procedural art remains the lowest-risk default). |

Also note the existing **U-10** scope wording ("text-first UI with placeholder art") predates this visual push; the designer should update/close U-10 (or record a new decision) before treating art as accepted scope. This report does not modify `DECISIONS.md`.

---

## 4.8 Free / open-source tooling, libraries, and asset options (designer clarification)

The designer clarified that external libraries, Godot addons/plugins, shaders, fonts, icons, image/3D/animation tooling, AI generation tools/models, build/asset utilities, CSS/JS libraries, and free asset packs are all allowed **as long as they are free (no paid or required-license-cost dependency)**. Treat "free" as no-cost usable tools/assets, prefer permissive open-source licenses (MIT/Apache/BSD/ISC/CC0/OFL/CC-BY with attribution), and explicitly flag license/attribution/redistribution terms and non-free traps. The repo license is **not chosen yet (U-01)**, so the safe default is:

- **Allowed without designer review:** original/procedural work, CC0, CC-BY (with recorded attribution), OFL fonts (with license text), MIT/ISC/Apache-2.0/BSD tooling and small code/asset snippets (with notices).
- **Avoid for committed art/code unless designer explicitly accepts:** CC-BY-NC, CC-BY-SA, GPL/AGPL/LGPL art or code copied into the game, "free for non-commercial use" packs, unclear/custom licenses, anything requiring an account/subscription to keep using, and any asset whose terms depend on revenue thresholds or territory.
- **Tools with GPL/AGPL licenses are fine as local dev tools** (Blender, Inkscape, GIMP, Krita, ComfyUI, Upscayl): running them to make outputs does not make those outputs GPL in the ordinary case. Do not copy their source/code into the game; if we commit our own scripts that link `bpy` or other GPL libraries, mark them GPL-compatible/separate and get U-01 settled first (not legal advice; treat as a licensing review flag).

### 4.8.1 Build / asset pipeline libraries (Python + CLI, all free)

| Tool | License (SPDX) | Link | Why / how it integrates | Free / CI notes |
| --- | --- | --- | --- | --- |
| **Pillow** | HPND (historical permissive, OSI-approved) | <https://python-pillow.org/> · <https://github.com/python-pillow/Pillow> | Crop, resize (Lanczos), palette/grade, WebP encode/decode, PNG optimize, metadata stripping, dims/byte checks in `asset_build.py`/`asset_lint.py`. Wheels bundle libwebp. | Pin in `tools/requirements-dev.txt`; CI already installs that file. No paid tier. Do not vendor wheels in repo. |
| **libwebp / cwebp** | BSD-3-Clause | <https://developers.google.com/speed/webp> · <https://chromium.googlesource.com/webm/libwebp> | Optional CLI encoder for precise WebP quality/method flags if Pillow's encoder is insufficient. Pillow covers the MVP. | Free; if used, keep optional so CI still works with Pillow alone. |
| **oxipng** | MIT | <https://github.com/oxipng/oxipng> | Additional lossless PNG optimization for alpha assets/icons/frames if PNG is chosen over WebP. | Free CLI; optional fallback to Pillow `optimize=True` if binary unavailable. Don't commit binaries. |
| **fonttools (+ brotli)** | MIT | <https://github.com/fonttools/fonttools> | `pyftsubset` Unicode subsetting and WOFF2 generation for fonts/site webfonts; inspect names/metrics. | Dev-time or CI; pin version; check OFL Reserved Font Name (RFN) before redistributing a modified subset. |
| **glTF-Transform** | MIT | <https://gltf-transform.dev/> · <https://github.com/donmccurdy/glTF-Transform> | Prune/dedup/weld, resize/compress textures, inspect GLB stats (`inspect`), strip unused data. Plain glTF optimizations are safer than meshopt extensions; test any `EXT_meshopt_compression` in Godot 4.8 first. | Node CLI dev-time; optional CI if GLBs are committed. No paid tier. |
| **Khronos glTF Validator** | Apache-2.0 | <https://github.com/KhronosGroup/glTF-Validator> | Validate `.glb` against the glTF spec before commit; catch invalid rigs/materials/extensions. | Free; dev/optional CI. |
| **resvg** | MPL-2.0 (older releases; check current LICENSE) | <https://github.com/linebender/resvg> | Optional SVG → PNG rasterization for previews/thumbs if Godot/browser rendering is not enough. Godot imports SVG directly for runtime; browser renders SVG for contact sheets. | Not required; avoid adding a Rust toolchain to CI. MPL-2.0 file-level copyleft applies to resvg itself, not to our SVG output. |
| **Python stdlib (`json`, `hashlib`, `html`, `pathlib`, `shutil`)** | PSF-2.0 | <https://www.python.org/> | Contact-sheet HTML, hashing, manifest compile, path and budget checks; no JS/Python web framework needed. | Zero new dependency; keeps `asset_lint` fast and offline. |
| **Pillow-only contact sheets + local HTML/CSS** | original code / project license | n/a | Review galleries are generated static HTML with CSS grid/filter; optional `PhotoSwipe` (§4.8.6) only if zoom/lightbox is needed. | No paid design/DAM service, no cloud upload of unreleased art. |

### 4.8.2 Authoring / design tools (free desktop/open source)

| Tool | License | Link | Use in Iron Charter | Integration / traps |
| --- | --- | --- | --- | --- |
| **Blender** | GPL-2.0-or-later (application; outputs are yours) | <https://www.blender.org/> | Low-poly standees, kitbash models, baking, glTF 2.0 export, optional `bpy` automation (`--background --python`). | No Blender in runtime/CI; commit only `.glb` + `.import`. Keep `.blend` in ignored/external `art-source/`. Our distributed `tools/blender/*.py` scripts link `bpy`; mark them GPL-compatible or keep dev-only until U-01. Avoid paid add-ons; built-in glTF exporter is enough. |
| **Material Maker** | MIT (tool; check individual community library assets) | <https://www.materialmaker.org/> · <https://github.com/RodZill4/material-maker> | Procedural UI textures, metal/paper/grunge overlays, 3D material bakes; Godot-native ecosystem. | Free; exports PNG/WebP. Community library items may carry their own licenses—record per item. |
| **Krita** | GPL-3.0-or-later | <https://krita.org/> | Paint-over/cleanup of AI/rendered card art, frames, icons, concept sketches; supports Python scripting. | Free. PSD/KRA masters stay in `art-source/`; commit only WebP derivatives. Krita AI Diffusion plugin is GPL-3.0 (separate, models licensed separately). |
| **Inkscape** | GPL-2.0-or-later | <https://inkscape.org/> | Faction emblems, type/keyword icons, card frame vectors, clean SVG export for Godot. | Free. Use plain SVG paths/gradients; strip editor metadata and embedded fonts/images; avoid SVG features Godot's rasterizer lacks. |
| **GIMP** | GPL-3.0-or-later | <https://www.gimp.org/> | Optional raster cleanup/compositing/grade; batch via Script-Fu/Python if desired. | Free; Krita often fits art cleanup better; no paid plugin required. |
| **Penpot** | MPL-2.0 (open source; optional paid hosted plans) | <https://penpot.app/> | Free design-token/UI board/component design, SVG export; useful if board/card chrome grows beyond Excalidraw. | Self-host is free; hosted free tier has limits/paid plans—export SVGs/tokens to repo so the pipeline never depends on the service. |
| **Excalidraw** | MIT | <https://excalidraw.com/> | Quick wireframes/concept sketches for card layout and art briefs. | Free web/self-host; sketch output is reference only, not shipped art unless cleaned/licensed. |
| **Pixelorama** | MIT | <https://github.com/Orama-Interactive/Pixelorama> | Free pixel-art editor for pixel icons, token art, small VFX flipbooks if pixel style is chosen. | Free/open source; Aseprite is paid and not required. |
| **LibreSprite** | GPL (check current repo; v2/v3) | <https://libresprite.github.io/> | Alternative free pixel-art/animation editor. | Free fork of Aseprite; same pixel-art-only caveat. |
| **Godot 4.8 editor + built-in CLI** | MIT | <https://godotengine.org/> · <https://docs.godotengine.org/> | `.import`, `.import` sidecar generation, `--headless --import`, `--write-movie` for deterministic capture/perf movies, `--rendering-method` A/B, `--export-release` when exports are scoped. | Already pinned; no addon needed. `--write-movie` (Movie Maker mode) is helpful for screenshot/perf captures without external capture software. |

### 4.8.3 Fonts (OFL 1.1, free for desktop/embedding/web; self-host and ship license text)

All candidates below are on Google Fonts / their official repos under **SIL Open Font License 1.1** (free commercial use, embedding, and redistribution; keep the copyright/license notice; if a font declares a Reserved Font Name, modified/subset redistributions may need renaming—check the license file and prefer unmodified files or compliant subset names). Verify the exact license file in the chosen family's repo; don't ship "free for personal use" fonts.

| Font | Role / feel | Why it fits Iron Charter | Link |
| --- | --- | --- | --- |
| **Barlow** + **Barlow Condensed** | Body/UI + headings/card names/numbers | Utilitarian, slightly industrial grotesque; wide weight range; condensed faces make long card names and stat badges fit; cohesive family pairing with no style clash. **Recommended default pairing.** | <https://fonts.google.com/specimen/Barlow> · <https://fonts.google.com/specimen/Barlow+Condensed> |
| **IBM Plex Sans** (+ **IBM Plex Mono/Serif**) | Body/UI + mono for IDs | Institutional, technical, highly readable at 10–14 px; excellent for rules text and long labels; Plex family covers body/mono if consistency matters. | <https://fonts.google.com/specimen/IBM+Plex+Sans> · <https://github.com/IBM/plex> |
| **Rajdhani** | Display/headings | Squared, industrial/technical display face; strong dark-industrial vibe for UI headers but less suited to dense rules text. | <https://fonts.google.com/specimen/Rajdhani> |
| **Cinzel** | Display/logo/Leader names only | Classical carved-inscription serif evokes charters/law; too decorative for body or small rules; use sparingly (title screen, Leader names, site hero). | <https://fonts.google.com/specimen/Cinzel> |
| **Inter** | Body/UI fallback | Neutral, excellent screen legibility, variable weight; good safe fallback if Barlow/Plex feels too stylized. | <https://fonts.google.com/specimen/Inter> |
| **Source Serif 4** | Flavor/lore serif | Readable serif for flavor text, card list lore, site long-form; pairs with Barlow/Plex. | <https://fonts.google.com/specimen/Source+Serif+4> |
| **JetBrains Mono** | Mono for IDs/tags | Free OFL monospace for debug/admin/ID text; optional (system mono is fine for internal-only debug). | <https://fonts.google.com/specimen/JetBrains+Mono> |

**Practical font plan:** pick **Barlow Condensed (SemiBold/Bold)** for card names/headers + **Barlow (Regular/Medium/SemiBold)** for body/UI (or **IBM Plex Sans** if the art-direction spike wants a more institutional tone); use **Cinzel** only if a charter/classical title treatment is desired. Subset to Latin + punctuation via `pyftsubset` (target ≤ 120 KB per file, ≤ 400 KB total) and commit the full license text alongside. Site: self-host WOFF2 subsets under `site/assets/fonts/` with the same license text; avoid Google Fonts CDN as a hard dependency (privacy/offline/Pages simplicity). Note: site `index.html`/`cards.html` currently use a system stack (`Segoe UI`, etc.) which is fine as a fallback and costs zero bytes; only switch if brand consistency is worth the added bytes.

### 4.8.4 AI image generation tools and models (free/local path)

**Local open-source UIs (free; model weights licensed separately):**

| Tool | License | Link | Notes |
| --- | --- | --- | --- |
| **InvokeAI** | Apache-2.0 | <https://github.com/invoke-ai/InvokeAI> | **Recommended local UI** for a permissive-tool pipeline: canvas/inpainting, model management, workflow API; Windows/Linux. Tool license is permissive; checkpoints still carry their own licenses. |
| **ComfyUI** | GPL-3.0 | <https://github.com/comfyanonymous/ComfyUI> | Node-graph workflows, newest models/quantization; strong for repeatable prompt/style pipelines. GPL applies to ComfyUI distribution, not to images generated with it. Custom nodes/third-party workflows have separate licenses—avoid unknown nodes. |
| **SwarmUI** | MIT | <https://github.com/mcmonkeyprojects/SwarmUI> | Friendly UI over ComfyUI backends; good multi-user/batch interface. Check bundled components' licenses. |
| **AUTOMATIC1111 stable-diffusion-webui** | AGPL-3.0 | <https://github.com/AUTOMATIC1111/stable-diffusion-webui> | Wide ecosystem/Extras (upscaling); older UI, AGPL tool. Fine as local dev tool; avoid copying its code/extensions into the game. |
| **Krita AI Diffusion** | GPL-3.0 (plugin; check current release) | <https://github.com/Acly/krita-ai-diffusion> | Inpainting/cleanup directly inside Krita; good for manual art fixes if compatible with the dev GPU. Model downloads have separate licenses. |

**Model checkpoints (pin exact checkpoint revision and license file; do not assume family-wide terms):**

| Model | License / commercial status | Link | Notes / trap |
| --- | --- | --- | --- |
| **FLUX.1 [schnell]** | **Apache-2.0** — commercial use permitted | <https://huggingface.co/black-forest-labs/FLUX.1-schnell> | Strong permissive option; 4-step distilled; 12B params, needs a reasonably large GPU or quantized/offloaded setup. |
| **FLUX.2 [klein] 4B** | **Apache-2.0** (per BFL help, Dec 2026; verify exact checkpoint card) | <https://help.bfl.ai/> (license table) · <https://huggingface.co/black-forest-labs> | Smaller Apache option if available in tooling; pin revision and re-check license at download. |
| **FLUX.1 [dev] / FLUX.2 [dev]** | **Non-commercial** (FLUX Non-Commercial License; commercial license costs money) | <https://bfl.ai/legal/non-commercial-license-terms> | **Do not use for a commercial-release pipeline** unless designer buys a license; even if outputs are described as usable, model use/derivatives are non-commercial/limited. Avoid as default. |
| **Qwen-Image (original)** | **Apache-2.0** | <https://huggingface.co/Qwen/Qwen-Image> | Permissive image model with strong text/composition; note **Qwen-Image-2.1 license changed** toward commercial licensing (per model card discussions, late 2026) — pin the original model revision/license or avoid 2.1 unless reviewed. |
| **Stable Diffusion 1.5** | **CreativeML OpenRAIL-M** (commercial allowed; use-based restrictions; pass-through if redistributing model/derivatives) | <https://huggingface.co/stable-diffusion-v1-5/stable-diffusion-v1-5> | Lightest local option (good for GTX 1070 Ti 4 GB); older quality; still needs human cleanup. |
| **SDXL 1.0 base** | **CreativeML OpenRAIL++-M** (commercial allowed; use restrictions; no revenue cap found in license) | <https://huggingface.co/stabilityai/stable-diffusion-xl-base-1.0> | Better quality/coherence than SD1.5; heavier on 4 GB VRAM (offload/quantize); check the exact checkpoint license—not all SDXL fine-tunes share it. |
| **SDXL Turbo, SD 3.5 suite, newer Stability Core Models** | **Stability AI Community License**: free for individuals/organizations under **US$1M annual revenue**; registration/Enterprise license above; AUP/use restrictions | <https://stability.ai/license> | **Revenue-cap trap:** free today but not an unconditional permissive license; requires tracking company revenue/registration for commercial use. Check exact model; older SDXL base/SD1.5 are OpenRAIL. |
| Community fine-tunes / LoRAs (Civitai, Hugging Face, etc.) | Usually **custom or inherited**; many non-commercial/no-sale/no-merge | Verify each model card | Do not assume a fine-tune is Apache/OpenRAIL because the base model is. Prefer official base checkpoints for low-risk provenance; record checkpoint URL + license text snapshot. |

**Hosted free tiers / non-free traps:** hosted generators (Google AI Studio/Imagen, Adobe Firefly, Playground, Leonardo, Midjourney, Canva, Microsoft Designer, etc.) may offer free credits, but quotas change, outputs may be watermarked or non-commercial, inputs/outputs may be retained or used for training, and terms differ by plan. Treat them as evaluation-only unless the designer reviews the specific terms and records them; **never make the asset pipeline depend on a hosted free tier or API key**. The dev machine's GTX 1070 Ti 4 GB should run SD1.5 comfortably and SDXL/quantized FLUX only with patience/offload; a free Colab/cloud GPU is not a reliable dependency (session limits, data handling, paid upgrades). Local inference costs only electricity.

**Upscaling/cleanup:** Pillow Lanczos first (free, deterministic); if a learned upscaler is needed, **Real-ESRGAN** is BSD-3-Clause code (<https://github.com/xinntao/Real-ESRGAN>) — verify its model weight cards; **Upscayl** is a free/open-source GUI (AGPL-3.0, <https://github.com/upscayl/upscayl>) — fine as a local tool, don't bundle it. Record upscaler version/model in the asset's provenance; prefer generating at sufficient native resolution so upscaling is rarely needed. Avoid paid upscalers (Topaz, Magnific, etc.) as dependencies.

### 4.8.5 Free 3D, animation, VFX, and audio options

**3D asset sources and generation (optional P2):**

- **CC0 packs (permissive, no attribution required, record provenance anyway):** **Kenney** (<https://kenney.nl/assets>), **KayKit** (<https://github.com/KayKit-Game-Assets>; pack LICENSE files are CC0), **Quaternius** (<https://quaternius.com/>; verify each pack's license file), **Poly Haven** (<https://polyhaven.com/license>), **ambientCG** (<https://ambientcg.com/>). Use only as blockout/kitbash/reference or modular base parts; don't let them dictate art direction, and verify no third-party trademarks/logos are embedded.
- **Godot Asset Store** (<https://store.godotengine.org/>): mixed free/paid/CC0 packs; verify the exact license page and compatibility with Godot 4.8; don't auto-import binary packs.
- **AI image-to-3D:** **TripoSR** (MIT, <https://github.com/VAST-AI-Research/TripoSR>) and **TRELLIS** (MIT code, <https://github.com/microsoft/TRELLIS>) — **flag:** TRELLIS's rendering dependency `nvdiffrast`/`nvdiffrec` carries separate NVIDIA license terms; check them before commercial use, and treat raw outputs as blockout only (retopo/UV/rig/texture cleanup required). **Hunyuan3D** (<https://github.com/Tencent-Hunyuan/Hunyuan3D-2>) uses a Tencent Community License with territory exclusions (e.g., EU/UK/South Korea reported for 2.x) and is **not** OSI/permissive — avoid or get legal review. Hosted Meshy/Tripo/Rodin free tiers have limited credits and separate commercial terms; evaluation only.
- **Animation/VFX:** Godot built-in `Tween`, `AnimationPlayer`, `AtlasTexture`, `SpriteFrames`, `CPUParticles2D`/`GPUParticles2D`, 2D shaders, `Line2D`, and `--write-movie` cover the approved pipeline; no paid animation software is needed. Optional Godot addons: **Phantom Camera** (MIT, <https://github.com/ramokz/phantom-camera>) if a 3D preview camera needs smooth framing; **Gut** (MIT, <https://github.com/bitwes/Gut>) if the project ever wants a richer test runner (the in-repo runner is sufficient today and already wired into CI). Do **not** add addons that are paid/asset-store-only, unmaintained for 4.8, or require editor-only editing flows that agents can't diff/test.
- **Sprite/contact-sheet/atlas tools:** custom Pillow atlas/frame slicing or Godot's built-in `AtlasTexture`; **TexturePacker** is paid (free tier limited) and **Aseprite** is paid—avoid both as dependencies; use **Pixelorama** (MIT) / **LibreSprite** (GPL) / Pillow instead.
- **Audio (only if scoped):** **jsfxr** (MIT, <https://sfxr.me/>) or **Kenney audio packs** (CC0, <https://kenney.nl/assets?q=audio>) for prototype UI/impact SFX; **Freesound** (<https://freesound.org/>) is mixed CC0/CC-BY/CC-BY-NC (filter out NC and record attribution); **OpenGameArt** mixed licenses; **Sonniss GDC bundles** are royalty-free under their own license (not CC0; record terms). **Avoid** NC samples, "free for YouTube only" packs, and paid sample libraries. Audio remains out of alpha scope unless the designer adds it.

### 4.8.6 Website / contact-sheet CSS and JS (keep Pages tiny and self-contained)

The current site is deliberately dependency-free static HTML with inline CSS/JS (`site/index.html`, generated `site/cards.html`), which is ideal for Pages and offline/agent review. Do not add a framework/build chain unless a concrete need appears. If a richer preview is wanted, vendor a **single small open-source library** under `site/vendor/` with its license file, self-hosted (no CDN dependency, no remote fonts/scripts):

- **PhotoSwipe** (MIT, <https://photoswipe.com/>) or **GLightbox** (MIT, <https://github.com/biati-digital/glightbox>) — optional lightbox/zoom for the card gallery or artist contact sheet.
- **Fuse.js** (Apache-2.0, <https://www.fusejs.io/>) — optional fuzzy client-side search if the card-list filters outgrow the current inline JS.
- **Alpine.js** (MIT, <https://alpinejs.dev/>) — optional tiny declarative interactivity for filters/compare tray; not needed for current static list.
- **Pagefind** (MIT, <https://pagefind.app/>) — optional static search index for a larger site; overkill for two pages.
- **Pico CSS** (MIT, <https://picocss.com/>) — optional classless baseline if the hand-written CSS becomes unwieldy; current custom CSS is small and matches the brand better.
- **No paid analytics/tracking/CDN/website builders**; GitHub Pages serves `site/` directly and is free for public repos. Keep `site/.gdignore`; any vendored CSS/JS needs a license header/notice in `site/vendor/` and is **not** imported by Godot.

### 4.8.7 Attribution, license ledger, and U-01 compatibility

Because the repo is public and **U-01** is open, create a simple license ledger as part of the asset contract (implementation phase; do not backfill silently):

- `data/assets/LICENSES.json` (or `THIRD_PARTY_NOTICES.md` + a machine-readable companion): one entry per third-party item with `asset_id`, `title`, `author`, `source_url`, `license_spdx` (e.g., `CC0-1.0`, `CC-BY-3.0`, `CC-BY-4.0`, `OFL-1.1`, `MIT`, `ISC`, `Apache-2.0`, `BSD-3-Clause`, `HPND`), `license_url`, `license_text_file`, `modifications` (e.g., recolored/cropped), `attribution_text`, `used_in` (repo paths/site page), `obtained_on`, and `terms_snapshot` for AI models/services.
- **Attribution surfaces:** `assets/fonts/<FAMILY>-OFL.txt` next to fonts; a `THIRD_PARTY_NOTICES.md` at repo root (or `docs/`) and a `site/credits.html`/footer link for CC-BY icons/art/fonts; CC-BY 3.0/4.0 requires attribution and an indication of changes; MIT/ISC/Apache/BSD require preserving copyright/license notices (Apache-2.0 NOTICE if present); CC0 needs no attribution but record provenance anyway.
- **AI provenance and license compatibility:** AI outputs are not automatically unencumbered; the model checkpoint/tool terms and uploaded reference rights matter. Prefer Apache-2.0 checkpoints (FLUX schnell/klein, Qwen-Image original) or OpenRAIL models with recorded use restrictions; avoid non-commercial/Community/revenue-capped models unless the designer accepts the obligations and tracks them. Keep `license: pending-U-01` until the designer records the repo/asset license decision.
- **Public domain vs public repo:** CC0/CC-BY assets can coexist with a future proprietary game license if notices/attribution are honored; CC-BY-SA/GPL/AGPL art would force share-alike obligations and should be excluded from shipped art by default. Code snippets from MIT/ISC/Apache/BSD tools can be used with notices; do not copy GPL/AGPL application code (ComfyUI, Blender, Krita, A1111, etc.) into `src/`/`tools/` unless the project deliberately adopts a compatible license for that file.
- **No paid data/compute lock-in:** keep masters and approved derivatives in local/designer-controlled storage and regular Git; don't let cloud-only design tools, asset stores, or AI providers become the only copy or a required build step.

### 4.8.8 Recommended all-free stack for this repo

| Need | Recommended (free) | Fallback / alternative |
| --- | --- | --- |
| Image crop/convert/check | **Pillow** (HPND) + Python stdlib; libwebp via Pillow | `cwebp` (BSD-3), `oxipng` (MIT) for tuning |
| Fonts | **Barlow / Barlow Condensed** (+ **IBM Plex Sans** if a more institutional body face wins) — OFL 1.1; subset with **fonttools** (MIT) | Inter, Rajdhani, Cinzel, Source Serif 4, JetBrains Mono (all OFL) |
| UI icons | **Lucide** (ISC), **Tabler Icons** (MIT), **Phosphor** (MIT), **Material Symbols** (Apache-2.0) | Hand-authored SVG (project-original) |
| Game/keyword icons | **Game-icons.net** (CC BY 3.0; attribution + author/source recorded) plus custom Inkscape SVG emblems | **Kenney** (CC0) placeholders; Lucide/Tabler for generic glyphs |
| Card art generation | **InvokeAI** (Apache-2.0) or **ComfyUI** (GPL-3.0) local + **FLUX.1 [schnell]** / **FLUX.2 [klein] 4B** (Apache-2.0) or **Qwen-Image original** (Apache-2.0); for the 4 GB dev GPU, **SD1.5** (OpenRAIL-M) / **SDXL 1.0 base** (OpenRAIL++-M) with offload | Designer-provided original/hand art; avoid FLUX `[dev]` and revenue-capped models unless accepted |
| Cleanup/upscale | **Krita** (GPL-3.0-or-later) + **Real-ESRGAN** (BSD-3-Clause code; verify weights) or Pillow Lanczos | Upscayl (AGPL-3.0 local tool), GIMP |
| 3D/standees | **Blender** (GPL-2.0-or-later app) + **Material Maker** (MIT) + CC0 kits (**Kenney/KayKit/Quaternius/Poly Haven/ambientCG**); optional **TripoSR** (MIT)/**TRELLIS** (MIT code; check nvdiffrast) for blockouts | Hand/scripted low-poly; skip AI 3D |
| VFX/animation | **Godot built-ins** (`Tween`, `AnimationPlayer`, `AtlasTexture`, particles, shaders, `--write-movie`) | Pixelorama (MIT) for pixel flipbooks |
| Web/gallery | **Current static HTML/CSS** generated by Python; optional **PhotoSwipe** (MIT) / **Fuse.js** (Apache-2.0) vendored | GitHub Pages free for public repos; no paid builder/CDN |
| CI/build | **GitHub Actions + Pages** (free public repo), pinned Godot 4.8 (MIT), Python 3.13, Pillow/fonttools; **glTF-Transform**/glTF-Validator dev/optional | Godot export templates (MIT) + `--export-release` when exports are in scope |
| Licensing ledger | **`data/assets/LICENSES.json` + `THIRD_PARTY_NOTICES.md` + site credits** | SPDX identifiers; no paid license-scanning service required |

**Cost of this free stack:** $0 software/model/tool cost; only agent/designer time, electricity for local inference, and optional designer-chosen commissions. Every paid dependency in the lists above is explicitly avoidable; if the designer later chooses a paid tool or non-permissive model, record it as a scoped exception rather than silently adding it to the pipeline.

**Free-tier / non-free traps to keep visible:**

- **GitHub LFS:** free tier includes only ~1 GB storage and ~1 GB/month bandwidth; extra data packs cost money, and the current installer/Pages/checkout flow does not fetch LFS objects. Don't rely on it; keep optimized derivatives in regular Git.
- **GitHub Actions / Pages:** free for public repositories with normal use, but Pages has soft site-size/bandwidth limits (≈1 GB published site, 100 GB/month bandwidth recommended) and private-repo Actions minutes are capped on the free plan; Pages deploy uploads all of `site/`. Keep `site/` small (≤ 5–8 MB) and avoid huge Pages artifacts.
- **Paid tools that look standard:** TexturePacker (free tier limited), Aseprite (paid binaries; LibreSprite/Pixelorama are free alternatives), Mixamo (free but Adobe-account terms, not CC0), Substance/Marmoset/Topaz/Magnific (paid) — none are required by this pipeline.
- **AI model license drift:** "free/open" checkpoints can change license between versions (e.g., Qwen-Image vs Qwen-Image-2.1; FLUX schnell/klein vs FLUX dev; Stability OpenRAIL vs newer Community License). Pin model revision + license text snapshot per batch; don't auto-update.
- **Asset-store/community licenses:** "free" packs may be CC-BY-NC, CC-BY-SA, GPL, custom non-commercial, or require account-bound attribution. CC-BY-NC/SA and GPL art are excluded by default; CC-BY requires visible attribution; CC0 is preferred for placeholders.
- **Free hosted design/AI tiers:** Figma/Canva/Penpot-hosted/Google AI Studio/Firefly/Colab etc. may change quotas, train on inputs, restrict commercial use, or hold files in account-locked cloud storage. Use only as evaluation/optional convenience; keep masters and deployable outputs local/in Git under our control.

---

## 5. Recommended implementation sequence and concrete checklist

### 5.1 Proposed directory layout

```text
assets/
  icon.png / icon.svg / icon.ico / *.import          # existing
  cards/<content_id>.webp                           # 640×432 runtime card illustrations (65)
  leaders/<content_id>.webp                         # 640×432 runtime Leader illustrations (10)
  doctrines/<content_id>.webp                       # 640×432 runtime Doctrine illustrations (10)
  tokens/<token_id>.webp|png                        # 256×256 RGBA tokens
  factions/<faction_id>_emblem.svg                  # 5 faction marks (fallback remains UiEmblem)
  ui/
    atlas/ui_core.webp|png                          # optional 9-patch/button states atlas
    frames/card_frame_neutral.png                   # optional neutral frame overlay
    icons/<name>.svg                                # optional type/keyword/UI glyphs
    backgrounds/<name>.webp                         # optional; procedural backdrop is default
  units3d/<model_id>.glb                            # only if 3D approved; + .import
  vfx/<preset_name>.webp|png                        # shared flipbook sheets only
  fonts/<family>-<weight>.ttf + <LICENSE>.txt       # + .import
  audio/...                                         # later, only if scoped

data/assets/
  asset-schema.json                                 # JSON Schema for compiled manifest
  budgets.json                                      # Proposed caps (repo/site/per-kind/per-file)
  style/
    style-guide.md                                  # owned by spike 01/designer
    palette.json                                    # palette tokens (future single source)
    prompt-template.md                              # locked prompt prefix/suffix template
  source/
    cards/<content_id>.yaml                         # provenance, crop, status, review, source refs
    leaders/<content_id>.yaml
    doctrines/<content_id>.yaml
    tokens/<token_id>.yaml
    factions/<faction_id>.yaml
    ui/<name>.yaml
    units3d/<model_id>.yaml
    vfx/<preset_name>.yaml
    fonts/<family>.yaml
  prompts/
    cards/<content_id>.md                           # rendered prompt + negative + params/refs
    leaders/<content_id>.md
    doctrines/<content_id>.md
    ...                                             # one per generated asset
  asset-manifest.json                               # compiled, committed, --check enforced

art-source/                                         # ignored working storage; never shipped
  .gdignore                                         # prevents Godot scanning if kept under repo root
  masters/ candidates/ blender/ exports/

reports/
  asset-review/                                     # generated contact sheets (ignored)
  perf/                                             # benchmark JSON/screenshots (ignored)

site/
  .gdignore                                         # existing
  index.html                                        # existing
  cards.html                                        # generated; add approved thumbnails at cutover
  assets/
    cards/<content_id>.<sha8>.webp                  # 320×216 web thumbnails, generated/checked
    fonts/...                                       # optional WOFF2 subsets + licenses
  icon.png, gameplay.png, IronCharter-Setup.exe     # existing

tools/
  asset_new.py  asset_build.py  asset_lint.py  asset_review.py
  blender/...                                       # optional; dev-only
```

### 5.2 JSON manifest sketch (compiled)

`data/assets/source/**/*.yaml` is compiled into `data/assets/asset-manifest.json`; the manifest is deterministic (sorted entries, no timestamps), checked in, and validated by `tools/asset_lint.py`. Example shape for one approved card and one placeholder Leader:

```json
{
  "schema_version": 1,
  "scope": "gen-01-reset-alpha",
  "entries": [
    {
      "asset_id": "card_art.gov_u_tax_assessor",
      "kind": "card_art",
      "status": "approved",
      "content": {
        "generation": "gen-01",
        "content_kind": "card",
        "content_id": "gov_u_tax_assessor",
        "primary_faction": "government",
        "factions": ["government"],
        "card_type": "unit",
        "tier": "tier_1",
        "keywords": ["muster", "assess"]
      },
      "runtime": {
        "path": "res://assets/cards/gov_u_tax_assessor.webp",
        "width": 640,
        "height": 432,
        "bytes": 51234,
        "sha256": "0000000000000000000000000000000000000000000000000000000000000000"
      },
      "web": {
        "path": "site/assets/cards/gov_u_tax_assessor.7f3a2c1b.webp",
        "width": 320,
        "height": 216,
        "bytes": 12456,
        "sha256": "1111111111111111111111111111111111111111111111111111111111111111"
      },
      "crop_focus": [0.5, 0.45],
      "alt_text": "A government tax assessor reviewing a ledger while citizens gather outside a civic hall.",
      "source": {
        "kind": "ai_generated",
        "tool": "provider/model/version",
        "prompt_file": "data/assets/prompts/cards/gov_u_tax_assessor.md",
        "seed": 123456789,
        "params": {"aspect": "3:2"},
        "references": [],
        "master_file": "art-source/masters/cards/gov_u_tax_assessor.png",
        "human_edits": "crop and faction grade only",
        "upscaler": null,
        "license": "pending-U-01",
        "terms_snapshot": "provider-terms-vYYYY-MM-DD",
        "attribution": null,
        "operator": "coding-agent"
      },
      "review": {
        "status": "approved",
        "approved_by": "designer",
        "approved_on": "2026-12-28",
        "batch": "pilot-01"
      }
    },
    {
      "asset_id": "leader_art.gov_l_master_of_works",
      "kind": "leader_art",
      "status": "placeholder",
      "content": {
        "generation": "gen-01",
        "content_kind": "leader",
        "content_id": "gov_l_master_of_works",
        "primary_faction": "government",
        "factions": ["government"],
        "card_type": "leader",
        "tier": "leader",
        "keywords": []
      },
      "runtime": null,
      "web": null,
      "fallback": "procedural_faction_emblem",
      "source": {
        "kind": "procedural",
        "license": "pending-U-01"
      },
      "review": {
        "status": "placeholder",
        "approved_by": null,
        "approved_on": null,
        "batch": null
      }
    }
  ]
}
```

**Notes:** the `content` block is derived from content definitions by the build tool and must not be hand-authored. `web.path` may use a content-hash suffix to avoid stale Pages caching; runtime paths stay stable. `status: placeholder` entries have `runtime: null` and the UI resolves the procedural fallback. Every `approved` entry must have a non-null runtime/web record, full provenance, and reviewer/date. A second section (or separate `assets3d` manifest entries) uses the same shape with `kind: "unit3d"`/`"vfx"`/`"font"`/`"ui_texture"`; see `asset-schema.json`.

### 5.3 Godot import/resource conventions (summary)

- Commit source textures (`.webp`/`.png`/`.svg`), fonts (`.ttf`), GLBs (`.glb`), and Godot-generated `.import` sidecars. Never commit `.godot/` or `.ctex`.
- Run `godot --headless --path . --import` after adding/replacing assets; let Godot generate `.import`; do not hand-edit UIDs/remap paths.
- 2D card/UI textures: `compress/mode=0`, `mipmaps/generate=false` (unless a specific asset is strongly minified), sRGB, linear filter, alpha fix border on. Keep full art opaque.
- 3D textures: power-of-two, VRAM compression, mipmaps on; `.glb` only; consistent scale/orientation/materials.
- Fonts: wire into `UiTheme.make_theme()` **and** the custom-draw font helper replacing direct `ThemeDBDB.fallback_font` uses in `card_widget.gd`/`card_type_decor.gd`.
- Lookup: `UiAssetCatalog` (UI-only, pure, headless-testable) reads `res://data/assets/asset-manifest.json` with `FileAccess`; resolves `(kind, content_id)`; never reference `assets/` from `src/core/` or `src/content/`; always fall back to procedural emblem/token when path missing, file absent, status placeholder, or load fails.
- Draw path: in `UiCardWidget._draw_art`, draw the resolved texture inside `art_rect` (center-crop/fill mathematically or via `AtlasTexture`/region), then draw border/overlay/status as today; keep `_draw_pile_face` consistent; keep all text/pips live. Use a small LRU cache in the UI helper; preload deck/Leader art during setup to hide first-hover decode. Do not preload all 85+ textures at boot.
- Headless/fallback: all UI-boundary/architecture tests must pass with the manifest absent or all entries placeholder; no GL/GPU dependency in required tests.

### 5.4 CI and size-budget suggestions

**Proposed `tools/ci.py` additions (keep step order: fast static checks before Godot import):**

```python
# after build_site_cards.py --check and before "Import Godot project headlessly"
("Check asset pipeline artifacts", [sys.executable, "tools/asset_build.py", "--check"]),
("Lint assets and enforce size budgets", [sys.executable, "tools/asset_lint.py", "--check", "--stats"]),
```

- `asset_lint.py --check --stats` prints totals and fails non-zero with the offending asset/limit. It must also work locally on Windows without Godot/display, using only Python + pinned `Pillow` (if added).
- Budget values live in `data/assets/budgets.json`, not scattered constants; changing a cap requires a documented decision/PR note (not silently weakening a gate). Lint failures should distinguish hard failures (schema/missing provenance/over hard file cap/budget exceeded) from warnings (soft target exceeded, placeholder ratio above expected during MVP).
- CI additions should add < 5 s on Linux (no Pillow image decode of huge masters; runtime files are small). Godot `--import` step will import the committed WebPs; keep it deterministic and under the 15-minute job timeout.
- Keep a non-blocking `--stats` summary in the PR/milestone report; do not commit generated stats files.
- Optional local pre-commit/agent checklist: run `python tools/asset_lint.py --check --stats` and `godot --headless --path . --import` after asset builds.

### 5.5 Priority checklist

Effort is rough focused agent time; risk is delivery/quality risk if skipped or done poorly.

| ID | Item | Priority | Effort | Risk | Acceptance / done |
| --- | --- | --- | --- | --- | --- |
| V-01 | Designer locks decisions V-D1..V-D9 (license, aspect/style, AI tool, 3D scope, masters, fonts, legacy visibility, audio/VFX scope, third-party CC asset policy) | **P0** | 0.5 session + designer | High | Decisions recorded in `DECISIONS.md` or an approved addendum; no unresolved license/tool ambiguity before committing art. |
| V-02 | Add asset layout, `asset-schema.json`, `budgets.json`, `LICENSES.json`/`THIRD_PARTY_NOTICES.md` template, gitignore/gitattributes additions (`art-source/`, `.gdignore` for reports/art-source, binary types `glb/bin/ico/woff2`), placeholder status model | **P0** | 1 session | Low | Contract documented; budgets/license ledger parse; no existing file outside doc/contract changes. |
| V-03 | Implement `asset_new.py`, `asset_build.py`, `asset_lint.py`, `asset_review.py` MVP + Python tests using the free stack in §4.8.1 (Pillow; optional oxipng/libwebp/fonttools); pin new Python deps | **P0** | 1–2 sessions | Medium | Tool can scaffold a reset card, ingest a test master, emit WebP runtime/site files + manifest, generate a contact sheet, validate `LICENSES.json`/notices, and fail bad inputs; Python tests cover fixtures. |
| V-04 | Implement pure `UiAssetCatalog` + integrate approved-art lookup/fallback in `UiCardWidget._draw_art`/pile faces; preload/cache design; headless tests + architecture boundary check | **P0** | 1 session | Medium | Card art renders when approved, procedural emblem otherwise; UI tests/headless suite pass with/without assets; no rules changes. |
| V-05 | Style library first cut (`style-guide.md`, `palette.json`, `prompt-template.md`, prompt generation) and single-source palette plan | **P0** | 1 session | Medium | Style docs/prompt template approved with pilot; palette tokens defined; no manual duplicate values introduced downstream. |
| V-06 | 10-image pilot (2/faction, mix Unit/Leader/Doctrine/non-Unit) generated with the free stack in §4.8.4 + designer review + perf baseline + budget calibration | **P0** | 1–2 sessions | High (style) | Contact-sheet approval of pilot; measured repo/site bytes, load times, draw calls, VRAM; budgets confirmed or re-baselined before batch production. |
| V-07 | Produce/approve 65 cards + 10 Leaders + 10 Doctrines in faction batches (17/faction) using approved free-stack tool/model versions | **P1** | 5–8 sessions | High (style drift/throughput) | 85/85 approved (or explicitly accepted placeholders); provenance + third-party notices complete; no batch exceeds per-file/kind budgets. |
| V-08 | Tokens, 5 faction emblems (SVG), optional type/keyword icons, card back/neutral frame, optional OFL fonts | **P1** | 1–2 sessions | Low–Medium | Assets approved; fonts license files present; custom-draw + Theme use the font; fallback intact. |
| V-09 | Site thumbnails + `site/cards.html` integration and legacy/reset cutover coordination; extend `build_site_cards.py`; asset/site `--check` | **P1** | 1 session | Medium | Site thumbs lazy-load, no layout regression, Pages artifact ≤ 5 MB; reset boundary test remains green until cutover. |
| V-10 | Add asset build/lint gates to `tools/ci.py`; update `TESTING.md`/pipeline docs; batch PR summary template | **P1** | 0.5–1 session | Low | `python tools/ci.py` passes locally and in CI; lint fails on seeded bad files/budget overrun; stats reported. |
| V-11 | Performance/low-end/accessibility pass: LRU cache tuning, reduce-motion groundwork, optional background/frames, import/boot timing | **P1** | 1–2 sessions | Medium | Perf smoke meets §2.6 thresholds on dev + integrated hardware; fallback forced test passes; no headless regressions. |
| V-12 | 3D standee pilot (10 models, baked sprites and/or one shared hover SubViewport) + renderer A/B + cost review | **P2** | 2–4 sessions | High | Designer decides 3D path from pilot data; 2D mode unaffected; GL Compatibility remains default unless explicitly changed with hardware evidence. |
| V-13 | Shared VFX library (4–8 flipbooks + reusable shaders/tweens) and event→preset mapping | **P2** | 1–2 sessions | Medium | All VFX additive/headless-safe; reduce motion works; no per-card scripts; budgets met. |
| V-14 | Broader 3D/base-model reuse, launch pool art 100–120 + optional dual-faction, optional board background/audio, export/PCK evaluation | **P2** | 4–8+ sessions | High | Launch budgets ≤ 40 MB tracked / ≤ 8 MB site; perf and licensing verified; explicit designer scope for each addition. |

### 5.6 Open items not resolved by this spike

- **Visual direction inputs:** final art style, card art-window proportion, faction emblem redesign, frame language, background treatment, typography (spikes 01/03/04).
- **3D decision:** whether standees appear in alpha at all; baked sprites vs live SubViewport vs no standees (spike 02 + designer).
- **Legal/licensing:** U-01 repo/asset license, AI provider terms and commercial use, reference-image rights, master archival method, whether art in a public repo is all-rights-reserved or open.
- **Scope:** U-10 wording update; E-27 interpretation for VFX/3D; audio inclusion; whether third-party CC0/CC-BY assets are acceptable alongside custom/procedural art (V-D9), and where attribution appears on the site/app.
- **Content cutover:** when reset IDs become the live game/site; whether any preview of reset art is needed before RESET-50.
- **Actual measurements:** no art-enabled performance baseline exists yet; pilot V-06 must produce the real numbers and adjust budgets (especially VRAM/cache size, boot/import time, and whether 640×432 is sufficient at 1440p/4K).
- **Generated assets in CI:** exact Pillow/libwebp versions to pin, whether contact-sheet generation needs `reports/.gdignore` (recommended), and whether `build_site_cards.py` should be extended in place or replaced by a reset-aware generator at cutover.

---

## Appendix A — Relevant existing references

- Configuration / launch: `project.godot`, `launch.ps1`, `install.ps1`, `tools/installer/Installer.cs`, `tools/build_installer.ps1`.
- UI rendering: `src/ui/theme.gd`, `src/ui/card_widget.gd`, `src/ui/card_type_decor.gd`, `src/ui/emblem.gd`, `src/ui/backdrop.gd`, `src/ui/arena_layout.gd`, `src/ui/card_presentation.gd`, `src/ui/ui_motion.gd`, `src/ui/arena_feedback.gd`.
- CI / site / tests: `tools/ci.py`, `tools/build_site_cards.py`, `.github/workflows/ci.yml`, `.github/workflows/pages.yml`, `.github/workflows/balance-gate.yml`, `tests/unit/architecture/reset31_slice_boundary_test.gd`, `tests/unit/architecture/reset22_ui_boundary_test.gd`, `TESTING.md`.
- Policy / content: `AGENTS.md`, `DECISIONS.md` (E-27, U-01, U-10, I-28, I-36, D-13, repository governance), `ARCHITECTURE.md` §8, `IMPLEMENTATION_PLAN.md` §9, `docs/design-reset/FACTION_VISION_OVERVIEW.md`, `docs/design-reset/reset-alpha-pool.md`, `docs/design-reset/ROADMAP.md`.

## Appendix B — Glossary for the asset manifest

- **Content ID:** canonical content identifier from `data/generations/gen-01/source/...` (reset target, e.g. `gov_u_tax_assessor`) or legacy JSON (`ind_card_01`). Never use card display names as keys.
- **Runtime derivative:** file Godot loads from `res://assets/...` (WebP/SVG/GLB/TTF), committed and optimized.
- **Web derivative:** small copy under `site/assets/...` served by Pages, generated from the same approved master, checked for parity.
- **Master:** highest-quality working file (PNG/TIFF/PSD/Blend), kept outside the repo; referenced by path in provenance for future edits.
- **Placeholder:** no committed image; UI resolves the procedural emblem/token visual. A valid first-class state, not an error.
- **Approved:** explicit designer sign-off + full provenance/license + valid runtime derivative; only approved entries are shipped/showed on Pages.
