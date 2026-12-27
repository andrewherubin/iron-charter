# Card Library Authoring, Data Pipeline, and Balance/Review Workflow Spike

Status: **Proposed spike report for the Gen-1 design reset** — no implementation, no
existing repository files modified. Only this report was added.

Snapshot: `main` at `84c1c0a` (2026-12-27). Content at snapshot: 56 cards (50 base
+ 6 showcase), 10 Leaders, 10 Doctrines, 15 keywords, 4 tiers, 2 tokens, 2 formats,
10 decks. Content validation, card-cost check, and site check were run read-only and
passed on the snapshot; the full `tools/ci.py` gate was not re-run for this spike.

Classification key used below (matching `DECISIONS.md` conventions):

- **Established** — accepted designer direction or accepted rule; not redefined here.
- **Proposed** — recommendation in this report awaiting designer/engineering acceptance.
- **Unresolved** — decision that needs the designer (or an explicit engineering owner) to decide.
- **Implementation choice** — technical choice the coding agent is authorized to make under `AGENTS.md`; labeled where the design reset would benefit from a decision early.

This report deliberately does not change gameplay rules, card content, schemas, or tests.

---

## 0. Executive summary

The current pipeline is **technically sound at the validation/engine boundary** and
**weak at the authoring/iteration boundary**. The schema and closed-vocabulary effect
system, deterministic cost checker, Godot `ContentRuntime`, scenario probe, and site
generator are good foundations to keep. The reset should not replace them.

What is broken or expensive for a 50–150+ card library:

1. **Hand-authored JSON is the source of truth** for deeply nested ability data and
   display text. Cards repeat derived boilerplate (`schema_version`, generation, tags,
   null/default ability fields, full target specs), duplicate keyword text into
   `rules_text`, and hand-copy cost phrases that `card_cost.py --apply` does not update.
2. **One monolithic cards file** (`cards/cards.json`, ~62 KB, 56 cards) is hardcoded in
   several consumers even though the validator already globs `cards/*.json`. It causes
   merge conflicts and blocks splitting/filtering by faction, set, or status.
3. **Vocabulary knowledge is duplicated** across the JSON schema, cost model, Python
   validator, GDScript content tests, `ScenarioProbe`, and AI scoring, with only partial
   semantic validation in Python. Op-specific parameter requirements and ability-shape
   rules are not enforced in one place; some invalid cards fail only in Godot tests.
4. **Rules text and costs drift** because display copy is hand-authored separately from
   the mechanics and the cost model. Only a few hardcoded assertions check cost-word
   agreement; keyword descriptions and card text are another hand-maintained copy.
5. **Current content is implicitly "live"**: there is no draft/experimental/archived
   status, set manifest, design intent/role metadata, or archive path. The only way to
   try or retire content is to edit or delete live JSON.
6. **Tests, docs, site code, and deck files hardcode the exact previous iteration**
   (card counts, card IDs, starter recipes like `_01.._05` × 8, specific tuning values,
   English substrings, faction-keyword labels). A reset from scratch would break dozens
   of tests and generators even before new design work starts.
7. **Reusable content-generation and batch-tuning tooling lives outside the repo** in
   temporary directories; previous balance passes changed content and reports without
   committed, reusable authoring/analysis tools.

**Recommendation (Proposed):** keep canonical runtime content as schema-validated JSON
and the Godot engine unchanged at the content boundary, but make the **human source of
truth a comment-friendly, declarative YAML card/definition source compiled by a typed
Python compiler** into the existing JSON schemas. The compiler owns defaults, closed
template expansion, keyword expansion, cost application, rules-text generation, design
metadata separation, manifest composition, and content fingerprinting. Add a single
closed-vocabulary registry and semantic validator, a card scaffolder, a library lint
command, generated review artifacts, and fast/slow CI gates. Start the reset with a
small staged pool (recommended 60–75 playable cards, then 100–120 for launch), not 150+
on day one.

**MVP priority order (Proposed):**

| Priority | Deliverable | Why it must come first |
| --- | --- | --- |
| P0.1 | Split card content (per faction or per card) and remove every hardcoded `cards/cards.json` path | Unblocks parallel design work, mergeable diffs, status/set filtering |
| P0.2 | Single closed-vocabulary registry + semantic validator (op parameters, target/scope rules, ability shapes, keyword ownership, pool composition) | Prevents invalid content from reaching Godot; removes Python/GDScript rule drift |
| P0.3 | YAML source schema + deterministic compiler (`compile`, `--check`, `format`), generated rules text/cost phrases, generated manifest + content fingerprint | Eliminates text/cost drift and makes card authoring readable/reviewable |
| P0.4 | Card scaffolder + stable semantic IDs + design metadata/status lifecycle (`draft`/`experimental`/`accepted`/`archived`) | Gives the reset a real ideation-to-acceptance pipeline |
| P0.5 | Content-contract tests derived from manifest/targets; remove brittle per-tuning assertions; generated card catalog/site/PR diff | Makes the reset not fight the previous iteration's hardcoded assertions |
| P1 | Keyword library upgrade (typed parameters, ownership, template-derived pricing, generated descriptions), compile-time macros/archetypes, deck recipes, scenario-test generation, batch cost/outlier report, path-filtered balance smoke | Scales to 100–150+ cards and expansions |
| P2 | Balance dashboard, designer CSV/spreadsheet review export/import, baseline snapshots, starter derivation integration, migration/retirement tooling | Process optimization after the reset stabilizes |

Key decisions needed from the designer are collected in §8.

---

## 1. Audit of the current content pipeline

### 1.1 What exists today (measured)

| Layer | Current artifact(s) | Behavior at snapshot | Assessment |
| --- | --- | --- | --- |
| Card/definition data | `data/generations/gen-01/cards/cards.json`, `leaders.json`, `doctrines.json`, `keywords.json`, `tokens.json`, `tiers.json`, `factions.json`, `generation.json` | Hand-authored JSON arrays; 56 cards / 10 Leaders / 10 Doctrines / 15 keywords / 4 tiers / 2 tokens | Keep runtime format; source ergonomics and structure need replacement |
| Schemas | `data/schemas/{card,leader,doctrine,keyword,tier,token,faction,generation,format,deck}.schema.json`, `common.schema.json` | JSON Schema draft 2020-12, `schema_version` 1; closed enums for scopes/triggers/effects; fixtures for valid/invalid each schema | Good base; `common.schema.json` duplicates ability shapes and lacks op-specific rules |
| Validator | `tools/validate_content.py` (+ `tools/tests/test_validate_content.py`) | Schema + selected cross-file checks: generation/faction match, unique IDs, keyword refs/placement, tiers, tokens, source-zone placement, sacrifice scope, resource ids, pip ownership, format/deck semantics, fixtures | Python is incomplete relative to content rules enforced in Godot tests |
| Cost model | `data/sim/card-cost-model.json`, `tools/card_cost.py` | Deterministic points → mana value → colored pips; `--apply`, `--check`, `--explain`, `--suggest`; CI runs `--check` | Useful consistency rail; not a balance oracle; does not update rules text; fixed to single cards file |
| Keywords | `gen-01/keywords.json` + `ContentRuntime.expand_keyword_ability` | 15 keywords, `{amount}` substitution in a single ability template; cards reference `{id, amount}`; not allowed on Directives/Operations | Good closed reuse idea; linear cost field can diverge from template; no typed params/ownership; hand-authored descriptions |
| Godot content loading | `src/content/content_db.gd`, `src/core/content_runtime.gd`, `src/content/match_setup.gd`, `src/core/deck_validation.gd` | Loads fixed paths; maps schema abilities to runtime; validates decks; builds match config | Works; fixed paths, silent skips, no semantic error reporting/version handshake |
| Coverage/balance tooling | `src/sim/scenario_probe.gd` + `tools/scenario_probe.gd`, `tools/balance_report.py`, `tools/balance_gate.py`, `tools/balance_diff.py`, `balance_stats.py`, `deck_space.py`, `docs/BALANCE_FRAMEWORK.md`, `docs/balance-spikes/*` | Deterministic bot/simulation reports, scenario coverage, deck-space counts/audits, release gate; documented framework (Proposed) | Strong measurement foundation; content authoring not integrated; authoring scripts not in repo |
| Site/docs | `tools/build_site_cards.py`, `site/cards.html`, `docs/CARD_SYSTEM.md` | Site generated from JSON and `--check` in CI; docs hand-maintained with counts/tables | Site sync works; site builder has hardcoded labels; docs tables drift on reset |
| Decks/formats | `data/decks/*.json` (5 starter + 5 standard), `data/formats/{standard,solo_starter}.json` | Hand-authored decks; Python `_validate_deck_semantics` mirrors GDScript `DeckValidation` | Decks hardcode previous IDs/recipes; duplicated validation logic |
| CI | `tools/ci.py`, `.github/workflows/ci.yml` (`quality-gate`), `balance-gate.yml` on release/tags | Content validate + card_cost check + site check + Godot import + Python tests + gdformat/gdlint + Godot tests + smoke | Fast deterministic gate is healthy; no content compile/lint step yet |

### 1.2 Findings and pain points

Severity: **H** = blocks or taxes the reset directly; **M** = scaling/quality risk;
**L** = cleanup.

| ID | Severity | Finding (evidence) | Impact / failure mode | Direction (Proposed) |
| --- | --- | --- | --- | --- |
| F-01 | H | **Single-file cards + inconsistent consumers.** `validate_content.py` globs `cards/*.json` (`_validate_cards`), but `tools/card_cost.py` (`CARDS_PATH = .../cards/cards.json`), `tools/build_site_cards.py` (`generation_dir / "cards" / "cards.json"`), `src/content/content_db.gd` (`cards/cards.json`), and `tools/tests/test_site_cards.py` read the single file directly. | Splitting cards silently breaks cost/site/Godot loading; parallel edits conflict in one 62 KB file; no way to store draft/experimental cards separately. | Split compiled card output per faction (or per set), update all readers via one shared loader, add a contract test that every consumer reads the same set. |
| F-02 | H | **Display text is a separate hand-maintained representation.** `rules_text` is free-authored on every card/Leader/Doctrine; keyword names + parenthesized keyword descriptions are copied into card text; `card_cost.py --apply` rewrites costs/mana values only (`docs/CARD_SYSTEM.md` §Tuning workflow says rules text is authored copy and must be updated manually). | Costs in text drift after `--apply`/tuning; keyword wording drifts between `keywords.json` description and each card; impossible to review mechanical meaning from the JSON without mentally expanding templates; grammar/typos inconsistent. | Generate rules text deterministically from compiled mechanics + keyword refs + cost object; lint fails on mismatch; no manual rules-text overrides (or rare, reviewed exceptions only). |
| F-03 | H | **Closed vocabulary is duplicated in 5+ places with weak single-source enforcement.** Enums live in `common.schema.json`; effect weights/scopes/triggers in `card-cost-model.json`; Python semantic checks in `validate_content.py`; full vocabulary/shape rules in `tests/unit/core/alpha_content_test.gd`; scenario vocabulary in `src/sim/scenario_probe_vocab.gd`; AI scoring in `src/ai/*`. `effect` schema only requires `op`; `deal_damage` without `amount`, missing target specs, etc. are schema-valid and only sometimes caught later. `custom` op is in the enum without a visible closed handler registry path. | Drift between layers; invalid cards fail late in Godot tests or at runtime; adding one op requires edits in many files and is easy to miss (cost weight, AI, scenario, UI, docs, schema). | One data-driven vocabulary registry (ops, allowed fields/types/ranges/defaults, target requirements/scopes, cost weights, text templates, capability flags) that generates/validates schema fragments, Python checks, Godot constants/tests, scenario coverage, and docs. Add a consistency test across all consumers. |
| F-04 | H | **Python validation and GDScript tests split content rules.** Directive/Operation/Leader/Doctrine shape rules (e.g., Directive has exactly one activated/development ability; Operation triggered; Leader needs ability/keyword; Doctrine activated `once_per_turn`, persistent op whitelist) live primarily in `tests/unit/core/alpha_content_test.gd`, not in `validate_content.py` or schema. Python checks only selected cross-file rules. | Contributors get late/error-message-poor feedback from headless tests rather than schema/validator; two rule implementations can disagree; reset cards fail in surprising places. | Make the Python content compiler/validator authoritative for all static content rules with stable error codes; keep Godot tests as runtime/behavior tests plus fixture parity tests, not a second semantic validator. |
| F-05 | H | **No content lifecycle / design metadata.** Every card in `cards.json` is live and playable; no status, set/expansion membership, archetype/role, design intent, assumptions, balance notes, or retirement field. Freeform `tags` repeat derivable data (`"unit"`, `"industry"`, `"gen01"`, `"tier_1"`). IDs are ordinal slots (`ind_card_01`…`ind_card_12`). | Ideation/experimental cards have nowhere to live; retiring/replacing content means deletion or edit; design rationale only in commit/decision prose; reordering slots renames IDs; no pool composition guarantees. | YAML source with status/set/design metadata, stable semantic IDs, compiled manifest/pool targets, archive path; derive tags rather than author them. |
| F-06 | H | **Tests encode the previous iteration's exact content.** `alpha_content_test.gd` hardcodes 56 cards / 10 Leaders / 10 Doctrines / 15 keywords / 2 tokens and per-faction counts; `content_pipeline_test.gd` hardcodes 56 cards, starter/standard counts, and `expected_leaders`; `content_tuning_test.gd` has 4 test functions full of exact stats/effects/text substrings for specific IDs; `new_mechanics_content_test.gd` binds specific showcase IDs; `test_site_cards.py` asserts literals like `"Overclock"`, `"Rolling Overtime"`, `"State of Emergency"`. | Content reset breaks dozens of tests unrelated to rules; every balance pass accumulates more brittle tuning assertions; agents spend effort updating assertions instead of validating behavior. | Replace count/ID/tuning assertions with manifest-driven contract tests + curated faction/format invariants + permanent regression tests for rules bugs; move balance snapshots to reports/baseline artifacts. |
| F-07 | H | **Cost model is fixed to a single set of paths and has known structural blind spots.** `card_cost.py` hardcodes `gen-01` and `cards/cards.json`; `--apply` rewrites entire files without a dry-run/diff summary; keyword points come from manual `cost_points_per_amount` and can diverge from the expanded template (documented in `docs/BALANCE_FRAMEWORK.md` §6.4); scope fallback, flat `each`, unpriced Doctrine persistent effects, and `ceil` cliffs exist. Our sample probe showed a 2.76-point `tier_2` Directive landing at mana value 1 because the 1.2 tier ratio gives 3 points per mana. | Manual cost text edits; applying model weights causes surprising global reshuffles; model efficiencies can be inverted vs simulated strength; designers may over-trust "model says X". | Keep deterministic model as consistency/transparency rail; add per-card dry-run/explain/diff, automatic keyword template pricing (or documented override), and separate model-efficiency/outlier reporting from power claims. Never hand-edit printed costs. |
| F-08 | M | **Keyword library is under-specified.** `keyword.schema.json` hardcodes a single `ability_template` copy of `ability`; only `{amount}` supported; linear `cost_points_per_amount`; keyword description is authored prose; keyword "faction" exists only as a freeform tag in `keywords.json`; validator checks existence/duplicates but not that a card's faction may use a keyword, nor that every parameter actually appears/valid (beyond `{amount}` substitution). | Faction identity leaks (a Military card can reference an Industry keyword without error); keyword text/cost/implementation drift; cannot express fixed-plus-variable or multi-ability keyword concepts cleanly without engine changes; per-amount linear pricing is wrong for fixed riders. | Add typed keyword parameters, faction ownership, generated description/text, optional fixed components, template-derived pricing with documented override, and keyword-combination coverage tests. |
| F-09 | M | **Decks and formats are hand-authored and tied to slot IDs/recipes.** `industry_starter.json` lists `ind_card_01..05` × 8; `content_pipeline_test.gd` assumes 5 distinct cards × 8 and 10 distinct × 4 for Standard; `data/formats/solo_starter.json`/`standard.json` hand-authored; deck legality is implemented twice (GDScript `DeckValidation` authoritative, Python `_validate_deck_semantics` mirror); `ContentDB.FORMAT_IDS` hardcodes `standard`/`solo_starter`; site builder hardcodes starter/standard filenames and 5 factions/keyword labels. | Pool reset requires rewriting every deck; recipe assumptions break when pool shape changes; duplicate deck rules can drift; adding a format touches multiple constants. | Author deck recipes in source YAML, compile to deck JSON, derive starter/standard where appropriate, define format/set metadata data-driven, and validate engine/Python parity with shared fixtures. |
| F-10 | M | **No design/authoring tooling in repo.** No card scaffolder/template, no `validate one card` fast path, no rules-text renderer/linter, no keyword-combination compiler, no batch cost/diff report, no content-impact preview, no pool-composition check, no generated card-catalog doc. Several balance spikes explicitly record that scripts/probes lived in temp dirs and were not committed (`docs/balance-spikes/economy-and-ramp.md` §6.2, `bot-and-mechanics.md` §2.1/§8, `certification-baseline.md`, `starter-deck-balance-analysis.md` §777, `deck-space-and-sampling.md` §1369). | Every reset/batch pass re-invents scripts; methods are not reproducible from repo; card changes are hard to review mechanically; agents spend tokens on boilerplate. | Build reusable tools under `tools/` with tests: scaffolder, compiler, linter, cost/outlier report, composition/manifest check, generated review artifacts. Keep one-off spike scripts reproducible or document exact commands. |
| F-11 | M | **Schema hygiene gaps.** `target_scope` enum lists `friendly_permanent` twice in `common.schema.json`; `ability` and `keyword_ability` duplicate the whole ability shape; descriptions mention draft evolution; `card.schema.json` partially encodes type-specific constraints while others live only in GDScript; no duplicate-name check, no pool-composition rule, no keyword-faction rule, no check that rules text is non-empty for keyword-only Units. | Copy-paste drift when extending ability shape; invalid data slips past Python; unclear which file owns which rule. | Single-source vocabulary/ability registry; generate schema fragments or test schema against registry; remove duplicate enum entries; move all static content semantics into compiler/validator. |
| F-12 | L | **Godot content loading silently tolerates bad data.** `ContentDB` loads fixed paths and returns generic `CONTENT_LOAD_FAILED`; `ContentRuntime._keyword_raw_abilities` skips unknown keywords; runtime assumes Python CI was the gate. No content version/fingerprint in content or session setup. | Bad merge/edited file may yield partially missing cards in UI/sim; multiplayer clients could disagree about content version. | Godot loader fails fast with file/id/error context using a generated manifest/fingerprint; add optional content fingerprint to match setup/replay metadata (not rules changes). |
| F-13 | L | **Docs and site sync is partial.** Site `--check` works, but `build_site_cards.py` hardcodes `FACTIONS` including one keyword label per faction, starter/standard deck filenames; `docs/CARD_SYSTEM.md` is a hand-maintained catalog with counts/tables; `README`/milestone docs mention counts; site test asserts specific card/keyword names. | Reset causes stale docs/site/test failures even when generators work; counts in prose drift. | Generate card catalog/counts from compiled content/manifest; keep prose docs links/rationale only; remove hardcoded content literals from generators/tests. |
| F-14 | M | **Previous iteration process friction reflected in decisions/reports.** Gen-1 counts moved 75 → 50 → 56; I-47 added 15 keywords + reworked 10 Leaders/Doctrines/10 Directives in one redesign; I-48 added five mechanics marked Proposed; I-51…I-56 added showcase cards and engine/UI extensions in rapid sequence; I-60/I-61 content rebalances changed cards and balance thresholds/weight tuning together; framework §6.4 documents keyword/cost-model divergence and recommends an outlier loop (`balance_outliers.py`, Proposed). | Card/mechanic scope grew faster than calibration; balance work chased new mechanics; "showcase cards" drove vocabulary/rules/UI additions; large changes hard to attribute; Proposed mechanics remain unconfirmed. | Separate mechanism proposals, content design, and numeric tuning into distinct batches/PRs; enforce vocabulary/mechanic acceptance checklist before cards use new ops; stage pool growth; freeze content during measurement windows; record rationale per card/batch. |

### 1.3 Keep / fix / retire snapshot

| Keep (Established / good foundation) | Fix (Proposed) | Retire / stop doing (Proposed) |
| --- | --- | --- |
| Closed-vocabulary effects; no per-card scripts (E-22) | Make vocabulary data-driven and semantically validated in one registry | Hand-copied keyword reminders in card `rules_text` |
| JSON Schema + valid/invalid fixtures | Generate/check schema fragments against vocabulary registry; fix duplicate enum entry; dedupe ability shapes | Hand-authored full target/ability boilerplate in source |
| Deterministic cost model + `--check` gate | Add template-derived keyword pricing, dry-run/diff, batch explain/outlier report; keep as rail | Treating model point gaps as win-rate ranking / manual cost edits |
| `ContentRuntime` keyword expansion and `{amount}` templates | Extend keyword schema (typed params, ownership, generated text, multi-ability if justified) | Unvalidated keyword descriptions and linear-only pricing assumptions |
| Headless Godot tests + scenario probe + balance framework | Generate content-contract tests and per-card scenario coverage; curate real regression tests | Tuning-pass-specific test files/assertions tied to IDs, stats, English substrings |
| Site generator `--check` in CI | Drive all labels/decks/counts from data/manifest; add generated catalog/design gallery | Hardcoded faction-keyword labels, starter file lists, literal card names in tests |
| `AGENTS.md` classification discipline + decision register | Add card-level design metadata/decision links + batch review summaries | Temp-dir-only generation/analysis scripts; monolithic `cards.json` editing |
| Mono-faction Gen-1 scope; 5 factions; tier system | Pool composition targets/manifest, set/status lifecycle, recipes | Hardcoded counts/slot IDs in tests/docs/site; slot-based card IDs |

---

## 2. Authoring source of truth: options and recommendation

### 2.1 Evaluation criteria

1. **Ergonomics for the coding agent and designer**: concise, readable, comments for intent/assumptions, easy to create/edit many cards.
2. **Diffability & reviewability**: small focused files, clean diffs, stable ordering, low merge conflicts.
3. **Validation & closed-vocabulary safety**: typed expansions remain schema-checkable closed JSON; no arbitrary per-card logic/script.
4. **No drift**: costs, rules text, keyword text, manifests, decks generated or linted from one source.
5. **Tooling simplicity**: Python + Godot workflow, minimal new dependencies, deterministic output, works headless/CI/Windows/Linux.
6. **Scalability**: 50–150+ cards, expansions, sets, draft/experimental/archive, batch passes by multiple agents.
7. **Lineage/versioning**: stable IDs, design history, content fingerprint, migration path.

### 2.2 Candidate formats/toolchains compared

Legend: ✅ strong, ⚠️ mixed/needs discipline, ❌ poor. Assessment is for **source of truth**, not runtime storage.

| Candidate | Ergonomics | Diff/review | Validation / closed-vocab safety | Tooling complexity | Drift risk | Scalability / verdict |
| --- | --- | --- | --- | --- | --- | --- |
| **A. Current JSON + Python helpers** (stay as-is, maybe split files) | ❌ verbose nested objects; no comments; full defaults/target specs; manual rules text; tags/schema/version boilerplate | ⚠️ split files improve diffs; JSON formatting stable; still noisy mechanical diffs | ✅ schema direct; but semantic checks incomplete; hand-edited text can lie | ✅ none new | ❌ high: text/cost/keyword copies; no compile-time normalization | Poor source for 150+; keep JSON as compiled/runtime artifact only |
| **B. YAML (structured, comments) → typed Python compiler → canonical JSON** (recommended) | ✅ concise; comments for design notes; defaults inferred; named templates/keywords; readable block structure | ✅ per-card files, meaningful line diffs; comment/status changes visible | ✅ compiler emits only closed vocabulary; source schema + compiled schema + semantic validator; no expressions/scripts allowed | ⚠️ add `PyYAML` pin; compiler + source schema to build/test (~moderate, well-bounded) | ✅ low if compiled output `--check`ed and rules text/cost generated | ✅ scales; supports draft/experimental/accepted in one source tree; **recommended** |
| **C. CSV / spreadsheet → JSON** (designer-facing sheet) | ✅ excellent for bulk tabular fields/designer review; ❌ bad for nested abilities/effects/targets/scopes | ❌ spreadsheet binary/xlsx not MR-friendly; CSV rows become giant hard-to-read cells for mechanics; merges conflict badly | ⚠️ only flat schema; nested fields need a mini-syntax; validation possible only after import | ⚠️ needs import/export + mapping; round-trip lossy without strict rules | ❌ two sources if edited by hand alongside code; formula/format/encoding traps | Good as **review/export/import-for-ideation** layer, not canonical source for full mechanics |
| **D. Python card-definition modules / typed builder DSL** | ⚠️ powerful for engineers; reusable helpers; ❌ designer cannot comfortably read/edit; code hides data in logic | ⚠️ code diffs readable to engineers; risk of opaque loops/functions generating many cards | ⚠️ closed vocabulary only by compiler convention; arbitrary Python is executable per-card code (tension with E-22); validation must inspect generated output | ⚠️ no extra parser; but build/import environment, code review burden | ⚠️ can be low if builder emits JSON, but hidden logic makes provenance hard | Agent-friendly but conflicts with "cards are data"; acceptable as **compiler internals/templates**, not canonical per-card source |
| **E. Custom compact DSL** (e.g., text effect lines) | ✅ potentially very concise; ⚠️ needs learnable grammar; limited editor support | ✅ line diffs | ⚠️ parser must be designed/tested; ambiguity; can drift into a scripting language (violates E-22 spirit) | ❌ grammar/parser/editor/test cost; another language to document | ⚠️ risk of parser gaps | Only if YAML templates prove too heavy; avoid inventing a language |
| **F. Godot Resource / `.tres` custom Resource editor** | ✅ in-editor forms/autocompletion if designer lives in Godot; ❌ not text-friendly for bulk editing | ❌ verbose/opaque resource diffs; merge conflicts | ⚠️ validation via Godot scripts/tool mode; Python tooling disconnected | ❌ Godot dependency for authoring/CI Python, resource class coupling; runtime still maps to JSON/runtime dicts | ⚠️ editor/runtime coupling drifts from Python schemas | Reject for source of truth; Godot can still render/review compiled content |
| **G. Hybrid: YAML source + compiler + generated exports** (recommended concrete form of B) | ✅ agent/designer-readable source; generated Markdown/HTML gallery and CSV sheet for designer review | ✅ small per-card YAML files; generated artifacts checked by `--check` | ✅ single closed registry drives source schema, compiled JSON schema/validation, text renderer | ⚠️ moderate MVP build; each piece testable separately | ✅ lowest: one source, generated text/cost/manifest | ✅ recommended for Gen-1 reset and future sets |

### 2.3 Recommendation (Proposed): declarative YAML source → typed compiler → canonical JSON

**Recommended pipeline:**

```text
data/generations/gen-01/source/**/*.yaml      # human-authored source of truth (data, no code)
        │
        ▼  tools/content_compile.py (typed, deterministic, closed-vocabulary only)
   - source schema validation (authoring-only fields, comments, status)
   - defaults + compile-time named fragment expansion (no conditions/expressions/scripts)
   - keyword references kept as refs (runtime keyword expansion remains)
   - generated rules text, keyword descriptions, cost phrases
   - cost model applied (no hand-edited costs/mana_value)
   - pool/status filtering (only accepted cards enter runtime)
        │
        ├──▶ data/generations/gen-01/*.json, cards/<faction>.json   # compiled runtime content (committed, CI --check)
        ├──▶ data/generations/gen-01/manifest.json                   # sets, status counts, pool targets, fingerprint
        ├──▶ data/design/cards/<id>.json (or merged design index)    # design metadata/notes/assumptions (not runtime)
        ├──▶ data/decks/*.json from deck recipe source
        ├──▶ site/cards.html + docs/cards/... generated catalog/gallery
        └──▶ review exports (Markdown/HTML card diff, optional CSV sheet for designer)
```

**Why this split is the best fit:**

- It preserves **Established** E-22 and all existing runtime/schema/engine/test contracts:
  Godot and simulation still consume validated JSON, not YAML.
- YAML provides comments for design intent/assumptions, block structure for effects, and
  much less punctuation/boilerplate; defaults and named templates remove repetitive
  null/empty target/ability fields.
- The compiler is a **deterministic build step**, not a scripting language: allow
  literals, mappings, lists, keyword refs, typed named fragments only; reject
  expressions, conditionals, arbitrary anchors/functions, and unknown keys. All
  expansion output is closed-vocabulary schema-validated.
- Generated compiled JSON remains committed (same precedent as `site/cards.html`) so
  Godot can load it directly and reviewers can inspect runtime diffs, while
  `content_compile.py --check` in CI prevents hand edits or stale output. (Implementation
  choice; if repo policy prefers generated content not committed, generate at CI/build
  into a temp path and have Godot/tests consume it—but committed compiled content is
  simpler for the current repo.)
- Designer review does not require reading YAML: generated HTML gallery/site, Markdown
  card sheets, and optional CSV export show cards, status, cost breakdown, design notes,
  and diffs. If the designer later wants spreadsheet-first authoring, a constrained
  import path can create/update YAML drafts for selected flat fields without becoming
  canonical (see §8 decision D-1).

**Constraints the compiler must enforce (Implementation choice / Proposed):**

- Source keys closed by source JSON Schema; no arbitrary metadata silently dropped.
- `yaml.safe_load` (pin `PyYAML==6.0.5` in `tools/requirements-dev.txt`; currently installed in
  local `.venv` but not a declared dependency). Reject custom YAML tags, duplicate keys,
  non-string effect params where integers required, booleans-as-numbers, and unknown
  fragments.
- One canonical output ordering (stable field order, stable JSON indent/LF/UTF-8), so
  `--check` diffs are meaningful and deterministic.
- Error messages include source file, card id, JSON path, and stable error code.
- Never emit effects/ops/scopes not in the vocabulary registry; unknown `custom` handler
  must fail unless registered with reviewed handler id.

### 2.4 Proposed repository layout

```text
data/
  schemas/
    common.schema.json, card.schema.json, ...        # runtime schemas (keep; extend minimally)
    source.schema.json or source/*.schema.json       # authoring schema (YAML source validation)
  content/
    effect-vocabulary.json                            # single closed registry: ops/triggers/scopes/params/cost/text metadata
    ability-fragments.json                            # compile-time named closed fragments/macros (typed params only)
  generations/gen-01/
    source/
      set.yaml                                        # gen metadata, sets, pool targets, status policy
      factions.yaml
      tiers.yaml
      keywords/<keyword_id>.yaml
      tokens/<token_id>.yaml
      leaders/<leader_id>.yaml
      doctrines/<doctrine_id>.yaml
      cards/<faction>/<card_id>.yaml                  # status field inside; draft/experimental/accepted/archived
      decks/
        starters/<faction>_starter.yaml
        standard/<faction>_standard.yaml
        champions/<name>.yaml
      archive/                                        # optional: archived source if status field insufficient
    # ---- compiled runtime content (generated; do not hand-edit; CI --check) ----
    generation.json
    factions.json
    keywords.json
    tiers.json
    tokens.json
    leaders.json
    doctrines.json
    cards/
      industry.json
      military.json
      commerce.json
      government.json
      underworld.json
      dual_faction.json                               # future M4; omitted/empty until dual cards exist
    manifest.json                                     # source hash, fingerprint, counts, active sets, status summary
  design/
    cards/<card_id>.json                              # compiled design metadata sidecar (not loaded by Godot)
    design-log.md                                     # optional human design log / batch summaries
  sim/
    card-cost-model.json                              # keep; maybe move cost-model keys into registry references
    ...
  formats/*.json
  decks/*.json                                        # compiled runtime decks (generated)
```

Why one YAML file per card: clean diffs, trivial parallel faction/agent work, easy
grep/review, easy status transitions without editing a large array. With 100–150 cards
plus leaders/doctrines this is ~200 small files—acceptable and normal for data-driven
games; the compiler/manifest gives whole-set views. If the team prefers fewer files,
per-faction files are the fallback; avoid returning to one giant file.

### 2.5 Concrete data model / schema improvements

#### A. Card identity, metadata, and lifecycle (Proposed)

| Area | Current | Proposed |
| --- | --- | --- |
| ID | `ind_card_01` slot/ordinal, never reused | Stable semantic snake_case id: `<gen-prefix?>_<faction>_<type-letter?>_<slug>`, e.g. `ind_u_rivet_apprentice`, `gov_x_emergency_levy` (type letter optional; slug required). ID assigned once at draft and never reused or renumbered. |
| Status | None (all live) | `status: draft | experimental | accepted | archived` (source). Only `accepted` compiles into runtime card pool; `draft`/`experimental` still validated/linted/costed in source checks. Promotion is an explicit reviewed change. |
| Set/expansion | Implicit `gen-01` directory | `set: core` (or expansion id) in source + `sets` in `manifest.json`; formats can restrict allowed sets (additive schema field) when expansions exist. |
| Design metadata | Freeform `tags` + prose in DECISIONS | Separate `design` block in source → compiled design sidecar: `archetype`/`role` tags, `intent`, `assumptions`, `source_decision` (e.g., `I-*`/`U-*`/reset note id), `balance_notes`, `playtest_status`, `replaced_by` (archive), `notes`. Not loaded by engine. |
| Runtime fields | `schema_version`, generation, tags fabricated in every card | Compiler injects `schema_version`, `generation`, tags derived from type/factions/set/tier; source omits boilerplate. Runtime `tags` retained for compatibility but generated deterministically (or optional structural tags only). |
| Name/flavor | name + optional flavor_text | Keep; add validator checks for duplicate names in a generation (and maybe uniqueness/typo check against archive) and sensible max lengths. Flavor/name are hand copy (exception to generated text; rules text is generated). |
| Card numbers/rarity | None | Defer collection/rarity until designer decides product needs; if needed later, `collector_number` derived from manifest ordering, not embedded in id; keep `id` immutable. |

#### B. Closed vocabulary registry + typed parameters (Implementation choice / Proposed)

`data/content/effect-vocabulary.json` (or Python module if data becomes generated—prefer
data JSON) defines for each op/trigger/scope, at minimum:

```json
{
  "ops": {
    "deal_damage": {
      "params": {
        "amount": {"type": "int", "min": 0, "max": 20, "required": true},
        "target": {"type": "target_spec", "required": true, "scopes": ["opposing_unit","any_unit","friendly_unit", ...]},
        "each": {"type": "bool", "default": false}
      },
      "forbidden": ["faction", "token", "power", "toughness", "duration", "count", "destination", "handler"],
      "cost": {"weight_key": "deal_damage_per_point", "parameter": "amount"},
      "text": {"template": "{amount} damage to {target}"},
      "capabilities": {"scenario_probe": true, "bot_scored": true, "ui_supported": true}
    }
  }
}
```

- Schema can stay hand-maintained short-term, but a test must assert schema enums/sets
  match the registry (and cost model weights cover every op), and Python semantic
  validation must use the registry per op (required/forbidden/type/range/defaults,
  target requirement, valid scopes, `each` legality).
- Generate or derive Godot closed-vocabulary constants (`scenario_probe_vocab.gd` or a
  generated data JSON loaded at startup) and a test comparing GDScript/schema/Python/AI
  coverage; adding an op becomes: registry entry + cost weight + handler/tests + scenario
  + AI/UI capability checklist + docs generated; no silent partial support.
- Remove schema duplication: either generate `$defs/ability`/`keyword_ability` from a
  source template or reduce keyword schema to reference `ability` with placeholder-aware
  effect definitions; at minimum single maintained definition + consistency test.
- Add ability-shape rules (Directive/Operation/Leader/Doctrine/card type constraints)
  to the Python semantic validator with stable codes, mirroring/pointing to current
  GDScript checks; remove duplicated logic from `alpha_content_test.gd` (keep runtime
  behavior tests).

#### C. Keyword library as reusable combinations (Proposed; engine changes only where justified)

- **Typed parameters**: keyword definition declares parameter names/types/defaults/ranges
  (`amount` with min/max, optional additional fixed parameters if needed, e.g. fixed
  cost or fixed rider); template uses `{amount}` placeholders with validation that every
  placeholder is declared and every declared placeholder is used.
- **Fixed + variable pricing**: keep `{amount}` linear scaling but allow a fixed component
  in `cost_points_per_amount` or derive keyword point cost from the expanded template
  using the same effect/ability pricing engine, with an explicit documented multiplier
  override only when reviewed (`cost_model: {mode: "template" | "manual", multiplier?: ...,
  note: "..."}`). Add `python tools/card_cost.py --audit-keywords` report comparing manual
  points vs template-derived points and flagging divergence > threshold.
- **Ownership & placement**: add explicit `faction`/`factions` (or `shared: true`) to
  keyword schema (not just tags); validator rejects keyword refs whose faction(s) are not
  compatible with the card/Leader factions; keep placement rules (Units/Infrastructure/
  Leaders only) in one validator/schema location.
- **Generated description/rules text**: keyword `description`/`rules_text` generated from
  the template + phrase renderer with `{amount}` placeholder; card text renders
  `Keyword N (...)` from keyword refs automatically. Keyword names short; if a designer
  wants flavor description, separate field not used as rules text.
- **Multiple abilities per keyword (only if required)**: current `keyword_ability` is one
  ability. If a keyword needs static + triggered or activated + triggered, add an array
  form and `ContentRuntime` expansion; do not hand-expand it on each card. Decide per
  mechanic proposal; default to single ability to keep runtime simple.
- **Combination coverage**: add a generated keyword-combination matrix test (each
  faction keyword on a representative body / pairs on one card) to catch loops, order
  issues, and cost anomalies before a card ships; keyword combinations become a design
  vocabulary rather than ad hoc one-off cards.

#### D. Compile-time fragments / card templates (Implementation choice)

Add `data/content/ability-fragments.json`: named, parameter-typed, closed effect/ability
fragments, e.g. `team_buff_until_eot(power,toughness)`, `damage_opposing_unit(amount)`,
`draw_then_lose_life(count,life)`. Source YAML can write `use: damage_opposing_unit` with
args; compiler expands to explicit effect JSON. Rules:

- Fragments are data only (no conditions/loops/expressions/functions); parameters typed
  and range-checked; expansion output must pass the same schema/semantic validator.
- Fragments are **compile-time only**; compiled cards are self-contained JSON (no macro
  runtime dependency). Any player-facing named mechanic should be a keyword library
  entry instead (runtime-supported, displayed on cards).
- Card archetype templates are scaffolds for the **scaffolder** (`card_new --template
  unit_keyword_body`) that generate starter YAML for authoring; they are not runtime
  references and do not constrain final cards.

#### E. Rules text and cost consistency (Proposed)

- `render_rules_text(card | leader | doctrine | keyword)` deterministic phrase renderer:
  triggers ("Whenever you attack, ...", "When you are attacked, ..."),
  scopes/each ("each opposing unit", "each opponent"), effects, costs ("Development: Pay
  X Y: ..."), once-per-turn, keyword refs with amount, static/continuous phrasing.
- Cost phrase rendered from the *compiled cost object* (not recomputed separately): e.g.,
  `{generic: 0, pips: {government: 2}}` → "2 Government"; `{generic: 1, pips: {industry: 2}}`
  → "1 generic and 2 Industry". Tests cover every op/scope/trigger/cost pattern.
- Compiler writes `rules_text`/`description` into compiled output. No hand-authored
  `rules_text` on cards/Leaders/Doctrines/keywords unless an explicit, rare
  `rules_note`/override field is reviewed; if allowed, linter flags it and requires a
  reason. Zero overrides is the target.
- `card_cost.py --apply` and the compiler share cost functions; after source/mechanism
  changes, compiler emits costs automatically. `--check` verifies both cost fields and
  rendered text. For rare nonstandard wording, add a phrase pattern or ability metadata
  in the vocabulary registry—not manual prose.

#### F. Manifests, sets, pool composition, and content fingerprint (Proposed)

- `manifest.json` (generated): schema/compiler version, source content hash, canonical
  content fingerprint, sets with status, counts by faction/type/tier/status, active pool
  IDs, archived IDs, deck list, target composition from `set.yaml`, and maybe list of
  generated artifacts.
- `set.yaml` declares pool targets/quotas (e.g., per-faction counts by type/tier, total
  cards, leaders/doctrines) so `content_lint` can fail when the reset pool drifts or
  leaves holes; targets are Proposed/tunable at reset milestones, not embedded in tests.
- Content fingerprint: canonical SHA-256 over normalized gameplay-relevant compiled data
  (sorted card/leader/doctrine/keyword/token/tier/faction/format/deck runtime JSON +
  vocabulary version + cost model locked fields; exclude design notes/flavor unless
  desired). Add `content_fingerprint` to `manifest.json`, balance report provenance
  (alongside existing `content_hash` file-pattern hash in `tools/balance_report.py`), and
  PR review summary. Never use file mtimes/ordering.
- Status/pool rules: only `accepted` cards compile into runtime `cards/*.json`; draft/
  experimental are validated/linted but excluded from deck legality/sim pools; archived
  cards excluded from runtime with a record (`replaced_by`, reason) in design index.

#### G. Deck/format authoring (Proposed)

- Move deck presets into source YAML under `source/decks/` with either explicit card lists
  or declarative recipes:
  - starter: `recipe: {format: solo_starter, leader: ..., doctrine: ..., select: {faction: industry, tier: tier_1}, copies_each: 8}` (or explicit curated 5 cards for design reasons; compiler expands and validates via format engine contract);
  - standard mono: explicit 10-card list or `select`/`include` recipe x4;
  - champion/archetype decks: explicit list + metadata (`archetype`, `primary_faction`, `secondary_faction` for future coalitions, `leader`, `doctrine`, `intent`, `status`, `last_reviewed_fingerprint`, `expected_style`).
- Compiler emits runtime `data/decks/*.json` and `--check` ensures sync; deck legality is
  validated through the same contract tests/fixtures for GDScript `DeckValidation` and
  Python mirror; reduce duplication by generating Python checks from a shared declarative
  rule spec/fixtures or keep parity tests for every error code.
- Format schema: allow format to reference sets (future expansion legality) and keep bans
  in format data; `ContentDB.FORMAT_IDS` becomes dynamic discovery from `data/formats/*.json`
  rather than hardcoded list.

---

## 3. Card library structure and reset targets

### 3.1 Source tree and lifecycle (Proposed)

Use the layout in §2.4. Card folder is by faction (or `dual_faction` for future
dual-faction cards); status is a source field:

| Status | Meaning | In runtime pool? | Required gates |
| --- | --- | --- | --- |
| `draft` | Idea committed in structured form; may be incomplete mechanics? Prefer machine-complete enough to compile with warnings | No | Source/schema check once complete; scaffolder/template allowed; unresolved mechanics questions linked in design notes |
| `experimental` | Complete, compiles, costed, scenario-tested; under balance/playtest evaluation | No (or dedicated dev/sim bundle only) | Compiler + lint + scenario probe + unit test + cost check; design notes/assumptions |
| `accepted` | Approved for canonical Gen pool; included in compiled runtime/decks | Yes | Full PR gate + designer/batch review outcome + balance evidence for batch + docs/site regenerated |
| `archived` | Retired/replaced/abandoned; retained for history, never loaded | No | Retired reason/replaced_by; references cleaned from decks/tests |

If partial draft cards cause too much noise, require drafts to compile with valid closed
vocabulary (allowing placeholder stats/cost generated) rather than allowing free text
mechanics. No free-form effect strings in source.

### 3.2 Pool size and composition targets (Proposed; target size Unresolved)

Current snapshot is 56 cards (≈11 per faction) + 2 Leaders + 2 Doctrines per faction + 15
keywords. `I-25` mentioned a 150-card M4 target; `I-45` shrank the set to 50 cards + 6
showcase to stabilize balance. For the reset, recommend **staged growth with explicit
composition targets**, not 150 cards immediately:

| Stage | Total cards (non-Leader/Doctrine) | Per faction | Leaders/Doctrines | Purpose |
| --- | --- | --- | --- | --- |
| Reset alpha (playtest core) | 60–75 | 12–15 mono cards | 2 Leaders + 1–2 Doctrines | Fast iteration/playtest, validate identity and mechanics with small set; starter decks stable |
| Gen-1 launch baseline | 100–120 mono + optional 10 dual-faction (M4) | 20–24 mono cards | 2 Leaders + 2 Doctrines | Enough deckbuilding variety and coalition support; keeps balance matrix tractable |
| Stretch / later expansion phase | 150+ | as selected | as selected | Only after pipeline/bot/gates stable; expansions via sets, not a single bulk drop |

Recommended per-faction composition at launch (Proposed, to be confirmed):

- ~20–22 cards/faction: 8–9 Units, 4 Infrastructure, 3 Operations, 3 Directives (adjust
  per faction identity, keep total equal across factions for parity).
- Tier mix across card pool roughly **50% tier_1 / 30% tier_2 / 20% tier_3**; ensure
  every faction has at least 5–6 `tier_1` cards valid for `solo_starter` and at least 10
  eligible cards for a 40-card Standard mono preset (4 copies max).
- 2 Leaders and 2 Doctrines per faction for launch (current structure); keep keyword count
  intentional and faction-owned (3 per faction at snapshot; reset may keep or revise
  keyword set—see §8).
- Dual-faction cards: optional/M4 per `AGENTS.md`; do not add during Gen-1 reset unless
  designer explicitly prioritizes coalitions; leave schema/format hooks (`dual_faction.json`)
  ready.

### 3.3 Deck authoring (Proposed)

- **Starter decks**: derive from a recipe (e.g., 8 copies of each selected tier_1 card)
  with explicit IDs captured in generated deck output; names/leaders/doctrines from
  source YAML; compiler verifies `solo_starter` legality and pool availability. Avoid
  hardcoding `ind_card_01..05` in tests; tests assert manifest/format rules instead.
- **Standard presets**: explicit curated 10-card × 4 lists per faction (or recipe) so
  they remain legal if pool composition changes; generated JSON checked in.
- **Champion/canonical decks**: source metadata per deck (archetype/intent/status/owner)
  for balance and starter derivation; used by `deck_space.py`/sims; status `proposed` vs
  `canonical` separate from card status; designer sign-off for canonical decks.
- **Coalition decks/dual cards**: leave `secondary_faction`/`max_dual_faction` fields
  ready; author only when M4 scope begins.

### 3.4 Migrating the current iteration (Proposed)

1. Before authoring reset content, freeze current compiled JSON and snapshot the 56-card
   pool under `source/archive/gen-01-iteration-1/` (or convert current JSON to YAML via
   an automated one-time `content_compile import`/reverse script) with status `archived`
   for reference; do not carry forward brittle test IDs/assertions.
2. Extract reusable mechanics/keywords/templates that survive reset as `experimental`/
   `draft` candidates after reviewing I-47/I-48/I-60/I-61 lessons and designer
   confirmation status (many were Proposed).
3. Start reset cards in `source/cards/<faction>/` as `draft`/`experimental`; compile only
   accepted cards into runtime; rebuild starter/standard decks via recipes; regenerate
   site/catalog/manifest; replace old hardcoded tests with content-contract + behavior
   tests.
4. Archive old showcase cards/mechanics with their decision links; if a mechanic (Shield,
   Debt, Pin, tokens, exile, graveyard triggers, sacrifice, generic) is carried forward,
   require designer confirmation/Proposed tracking and closed-vocab coverage checklist
   before cards use it.

---

## 4. Card creation and review workflow (Proposed)

### 4.1 End-to-end stages and gates

| Stage | Input / artifact | Tooling (proposed) | Exit criteria / gate | Owner |
| --- | --- | --- | --- | --- |
| 1. Ideation | Batch brief per faction/theme/archetype; `design-log.md` idea entries or `status: draft` source cards with `design.intent` | `card_new` scaffold, batch template, design backlog doc | Concept fits faction identity/parity; mechanic expressible in closed vocabulary or has a vocab proposal; no new op without checklist | Agent (delegated card design) + designer for faction/vision/mechanics direction |
| 2. Mechanical spec | YAML card source (faction/type/tier/stats/keywords/fragments/abilities) | YAML/source schema; `content_compile` local; `content_lint --card <id>` | Compiles to closed-vocab JSON; no unknown vocab/params/fragments; keyword ownership/placement valid; ID/name unique | Agent author |
| 3. Cost model | Compiled card + cost model | `content_compile` auto-applies cost; `card_cost --explain <id>`; batch `--suggest/--explain`; `--diff` dry-run | Cost/pips/mana value generated; rules-text cost phrase matches; model breakdown reviewed; ceil-cliff/outlier flags explained | Agent (tuning owner); designer only for cost policy decisions |
| 4. Rules-text consistency | Compiled card | `content_compile --check`; text renderer/linter; snapshot tests per vocab pattern | Generated `rules_text`/keyword description equals compiled output; no manual stale copy; keyword reminders expanded correctly | Automated gate |
| 5. Static validation | Entire source tree | `content_lint` (schema, semantics, pool targets, keyword ownership, composition, manifest); fixtures; deck validation parity | Zero errors; warnings reviewed/explicitly accepted; status valid; only allowed source/vocab used | Automated gate (CI) |
| 6. Scenario/unit tests | Card/ability/op coverage + curated behavior | `scenario_probe` auto-exercises every card/ability/op; generated per-card smoke test spec; hand-written regression tests for discovered bugs; faction/format invariants | Scenario probe covers all abilities/ops (100% ability measured, all ops exercised); new mechanics have deterministic behavior tests incl. multiplayer/`each`/zone edge cases; bugs get permanent regressions | Agent + test gate (CI) |
| 7. Balance simulation / deck-space audit | Batch/card changes compared against baseline; deck candidates | Fast PR smoke sims for changed faction/deck; full quick/profile reports with paired seed banks; `balance_diff`; deck-space census/audit; outlier report (Proposed `balance_outliers.py`); scenario coverage | No new errors/unfinished games; changed content has before/after delta evidence (CI-aware, sample size noted); no hard band regression for release batches; results recorded with content fingerprint/seeds | Agent balance analyst; designer reviews policy/thresholds |
| 8. Playtest / designer review | Generated card gallery/diff + cost breakdown + assumptions + balance evidence + open questions | `site/cards.html` or generated `docs/cards/` gallery with status/diff; optional CSV sheet; PR summary table; `DECISIONS.md` updates | Designer approves mechanics/identity/status changes requiring sign-off; unresolved questions answered or explicitly deferred with Proposed temp assumption; no Proposed item presented as Established | Designer (owner) + Agent facilitator |
| 9. Acceptance | Accepted source cards + compiled artifacts | `content_compile`, full `quality-gate`, docs/site regenerated, manifest/fingerprint updated, baseline snapshot/diff recorded, PR reviewed/merged | All gates pass; batch acceptance note records cards moved to accepted, balance evidence/fingerprint, follow-ups; docs/site sync; permanent regression tests present | Agent implements/merges per `AGENTS.md`; Designer sign-off for acceptance/freeze per policy |

### 4.2 Roles and human gates (Proposed)

- **Designer (human)**: owns vision, faction identities, strategic constraints, major
  mechanics decisions, content freeze, and acceptance policy. Gates: new mechanics/
  keywords direction, any card/mechanic marked Accepted/canonical if policy requires
  sign-off, release/content-freeze, unresolved questions in §8. Not asked to hand-author
  every card or assign numbers unless they choose to.
- **Coding agent**: owns implementation, individual card design/numbers, initial pools,
  authoring pipeline, tests, AI, simulations, balance iteration, tooling. Runs batch
  design passes, scaffolds/edits YAML, executes gates, writes evidence summaries.
- **Recommended specialized subagent passes for batches** (within agent authority):
  - *Faction designer agent* per faction: ideation/spec within identity constraints.
  - *Rules/compiler reviewer*: closed-vocab safety, edge cases, loops/exploits,
    multiplayer scaling, cross-card interactions.
  - *Balance analyst*: cost/outlier report, paired simulations, deck-space audit,
    classification of anomalies (rules bug vs bot artifact vs cost model vs content power).
  - *Test author*: generates scenario/contract tests; writes permanent regressions.
  - *Docs/site integrator*: regenerates catalog/site/manifest, checks docs sync.
- **Decision authority split**: agent may accept provisional/experimental cards under
  delegated design authority (existing I-25/I-43... pattern), but should not silently
  convert Proposed mechanics or designer-owned direction into Established. Define with
  designer which promotion steps require explicit designer sign-off (see D-3).

### 4.3 Batch design passes and reviewable diffs (Proposed)

- One branch per batch (e.g., `content/reset-industry-batch-1`), small enough to review
  (e.g., 5–10 cards/faction batch), with source YAML, generated JSON/site/catalog,
  compiled manifest, tests, and a batch summary in the PR body:
  - card table: id/name/status/type/tier/stats/keywords/ability summary, generated cost
    + breakdown + model flags, design intent/assumptions;
  - diffs vs previous content (new/changed/retired) with cost delta and text delta;
  - validation/test results and commands run;
  - simulation evidence: seeds/banks/fingerprint, before/after deltas, known caveats;
  - designer questions explicitly listed.
- Because cards are separate YAML files, parallel agents/batches touch disjoint files;
  shared files (`set.yaml`, keywords, vocab, formats, decks) are changed deliberately in
  their own PRs or coordinated.
- Avoid mixing mechanism/vocab changes, content design, and numeric tuning in one
  sprawling PR when practical; if a card needs a new op, land the vocabulary/engine/
  test/AI/UI support first (or as clearly labeled first commit) then the cards.
- Freeze content during measurement windows/baseline runs; record content fingerprint
  for every balance report; reruns are reproducible.

### 4.4 Proposed / Unresolved / designer decisions tracking (Proposed)

- Every new mechanic/keyword/faction rule gets a decision record (extend `DECISIONS.md`
  or a reset-specific register `docs/design-reset/decisions.md` cross-linked; don't
  duplicate registers without reason—prefer existing `DECISIONS.md` sections plus
  per-card design metadata referencing IDs).
- Card source `design` metadata carries `assumptions`, `source_decision`, `review_notes`
  so temporary assumptions travel with the card.
- PR/batch template includes a "Designer decisions needed" block mirroring §8
  categories; unresolved items are never shipped as Established silently.
- "Proposed package" mechanics (I-48 etc.) require explicit designer confirmation before
  becoming Established; until then cards using them remain `experimental`/Proposed and
  carry the flag in docs/site/galley.
- Decisions log captures who decided, date, affected card IDs, and whether evidence/report
  links are included; content tests should not encode a Proposed assumption as if
  Established.

### 4.5 Keeping docs/site/card list synced (Proposed)

- Generate from compiled content + manifest: `site/cards.html`, `docs/cards/index.md`
  (or HTML/Markdown catalog with status, filter, cost breakdown, keyword glossary, pool
  composition), and README count snippets if any. CI `--check` on all generated outputs.
- `docs/CARD_SYSTEM.md` keeps design/process narrative and links to generated card
  catalog rather than hand-maintained per-card lists/counts; update milestone/proposal
  sections intentionally via PR.
- Generated artifacts: compiled runtime JSON, `manifest.json`, decks JSON, site/catalog.
  Commit compiled runtime content/site as precedent (`site/cards.html` is already
  committed + checked); design notes/reports/baselines remain source docs or ignored
  artifacts per repo policy.
- Remove content literals from generators/tests (`"Overclock"`, `"Rolling Overtime"`,
  hardcoded faction keyword array): derive from compiled keywords data.

### 4.6 Versioning, migration, and retirement (Proposed)

- **Card IDs immutable**; never reuse a retired ID for a different object. Rename = new
  `name` or new ID with archive `replaced_by` + migration map.
- **Schema version** (`schema_version`) bumps on breaking JSON shape changes; include
  migration script + fixtures + docs note; compiled output carries compiler version.
- **Content revisions** tracked by git history + content fingerprint; no manual revision
  counters needed; balance baselines include fingerprint + seed bank + engine/bot hash.
- **Retirement**: archive status + reason + replacement; validator errors if decks/formats/
  tests reference archived IDs (format `banned_cards` for temporary suspension of an
  otherwise accepted card).
- **Deck/format migration**: if card IDs retire/change, update source deck recipes and
  compiler-derived decks; fail build on unknown IDs.
- **Release/content freeze**: tag manifest fingerprint as release baseline; any change
  after freeze requires explicit unfreeze/re-review; generated catalog/site match.

---

## 5. Tooling roadmap

### 5.1 MVP (P0) — do first for the reset

| # | Tool / artifact | Repo location (proposed) | Shape / behavior | Acceptance / tests |
| --- | --- | --- | --- | --- |
| P0.1 | Shared content loader + split cards | `tools/content_io.py` (or fold into `validate_content.py`/compiler), update `card_cost.py`, `build_site_cards.py`, `src/content/content_db.gd`, tests | Load `cards/*.json` (per faction) consistently; reject duplicate IDs across files; deterministic ordering; optional `--include-status` for source validation | Python tests for multi-file loading/failure cases; Godot `content_db` test; CI green |
| P0.2 | Closed-vocabulary registry + semantic validator | `data/content/effect-vocabulary.json` + `tools/validate_content.py` + contract tests | Op-specific param types/required/forbidden/ranges/defaults; target/scope compatibility; `each` rules; ability/card/leader/doctrine shape checks; keyword ownership/placement; duplicate name/ID; pool targets; stable error codes | Registry-schema-cost-model-GDScript consistency test; invalid fixtures for each semantic rule; validator rejects with clear path |
| P0.3 | YAML source + compiler | `data/schemas/source*.json`, `tools/content_compile.py` | `compile`, `--check`, `format`, single-card compile; deterministic canonical JSON; defaults/boilerplate injection; compile-time fragments; status filtering; manifest + fingerprint; generated rules text and cost phrases; `PyYAML` pinned | Golden/round-trip tests; `--check` detects edited JSON/stale text; source schema valid/invalid fixtures; deterministic output test; compile existing/archived content via import |
| P0.4 | Card scaffolder + lifecycle | `tools/card_new.py` (or `content_compile new`), source schema fields, `set.yaml` | Allocate stable semantic ID, create YAML from template/archetype with design notes/assumptions/status draft; `card_archive`/status promotion helper; never renumber | Scaffold → compile → lint test; ID validation/duplicate rejection; archive reference cleanup check |
| P0.5 | Content-contract tests + generated summaries | `tools/tests/test_content_contracts.py`, replace brittle sections in `tests/unit/core/*_test.gd`, `docs/cards/` generator | Tests read manifest/format/pool targets instead of hardcoded counts/IDs/English; keep/generated curated invariants + regression tests; generated PR card summary/catalog; site label data-driven | Reset pool can change without rewriting unrelated tests; CI checks generated catalog/site |
| P0.6 | Content lint + CI integration | `tools/content_lint.py` (or compiler `lint`), update `tools/ci.py`/`TESTING.md`/`CARD_SYSTEM.md` | One command runs compile check + source/compiled schemas + semantic validation + cost check + text lint + pool targets + deck/format sync + site/catalog check; `quality-gate` adds compile/lint steps | CI fails on drift; docs updated; full local gate passes |

### 5.2 Next (P1) — scaling to 100–150+ cards, batches, expansions

| Tool / improvement | Repo location | Shape |
| --- | --- | --- |
| Keyword library upgrade | `keywords/*.yaml`, schema, compiler, `ContentRuntime` if multi-ability; `card_cost.py --audit-keywords` | Typed params, faction ownership, generated descriptions, template-derived pricing/override audit; keyword combination matrix tests |
| Batch cost/outlier report | `tools/card_cost.py` extensions or `tools/card_outliers.py` | Whole-library cost table + CSV/Markdown, per-card explain, dry-run `--apply --diff`, model-vs-sim residuals if report provided; flags keyword/cost divergence, MV cliffs, scope fallback, unpriced effects (builds on `BALANCE_FRAMEWORK` §6.4) |
| Deck recipes + generator | `source/decks/`, `tools/content_compile.py` deck section, format schema set fields | Compile starters/standard/champions from recipes; derive/verify deck legality through engine contract fixtures; remove hardcoded deck filenames/IDs |
| Scenario/behavior test generator | `tools/content_testgen.py` / compiler `--emit-tests`, scenario probe | Auto-generate smoke scenarios for every card/ability/trigger/target scope; curated specs for special cases; maintain permanent regression suite separate from content values |
| Designer review artifacts | `tools/card_review.py`, generated `docs/cards/`/CSV export/import for drafts | Gallery with status/cost breakdown/design notes/keyword tooltips; PR card diff table; optional CSV flat export for designer comments + import-to-YAML-draft for selected fields |
| Path-filtered balance & deck-space smoke | `tools/balance_report.py` flags, `.github/workflows/` | PR smoke for content paths using deterministic small game count/baseline diff; nightly/manual full quick report + deck-space census; baseline snapshot could be committed after policy decision |

### 5.3 Later (P2) — process optimization

| Tool / improvement | Shape |
| --- | --- |
| `tools/balance_outliers.py` + dashboard | Consume report JSON/JSONL + cost model + content + scenario probe: per-card/Leader/Doctrine/mechanic outlier flags (never played, skewed WR with CI, efficient/underperforming, cost-model coherence), Markdown/HTML/JSON summary; classification triage checklist; integrates Proposed framework phases |
| Baseline snapshots & trend tracking | Compact baseline JSON keyed by content fingerprint/seed bank/bot version; `balance_diff` reports content changes vs win-rate deltas; designer-approved update policy |
| Starter derivation integration | Run deck-space/starter selection on new pool; compare candidate decks vs curated starter recipes; audit unfair/degenerate decks from reset content |
| Spreadsheet review round-trip (if designer wants) | CSV/XLSX export of flat card design sheet; optional import creating/updating draft YAML fields only (never bypassing compiler/schema); clear non-canonical status |
| Migration & release tooling | One-time JSON→YAML importer, schema migration helpers, archive tag tooling, expansion/set scaffolding, generated release card catalog |

### 5.4 CI integration and fast/slow gates (Proposed)

**Fast required `quality-gate` (keep job name/required check stable):**

1. `python tools/content_compile.py --check` (source schema + compile determinism + generated outputs current + manifest/fingerprint).
2. `python tools/content_lint.py` (or compile lint) — semantic validation, pool targets, keyword ownership, rules-text lint, opt-in full library including draft/experimental.
3. `python tools/validate_content.py --fixtures` (compiled runtime schemas + fixtures; keep).
4. `python tools/card_cost.py --check` (or compiler-embedded check; keep command compatibility).
5. `python tools/build_site_cards.py --check` + generated catalog check.
6. Python unit tests (including vocab consistency, compiler, contracts, deck parity fixtures).
7. Godot import, headless tests (behavior + scenario probe coverage; no redundant static validator), smoke.
8. gdformat/gdlint.

**Slow/nightly/manual (not required on every doc/card PR unless content-impacting):**

- PR path-filtered content-impact smoke: deterministic scenario probe + small paired balance smoke for changed faction/deck + `balance_diff` vs baseline; artifact comment with content fingerprint.
- Nightly/manual: full quick balance report (paired seed banks), `balance_diff`, deck-space counts/audit, outlier report; artifacts uploaded (not committed).
- Release/tags: existing `balance-gate.yml` release requirements unchanged; include `content_fingerprint` in report metadata; content freeze check.

**CI pitfalls to avoid:** don't add a new required check name without designer/repo config coordination (`quality-gate` is the protected required check); keep CI under existing timeout by keeping simulations out of PR gate; keep reports/out-of-repo artifacts uncommitted per `AGENTS.md`.

---

## 6. Concrete sample: three cards end-to-end

All sample definitions below were prototyped in a temp directory
(`C:\Users\Andrew\AppData\Local\Temp\opencode\card_library_spike`) and checked against the
existing schema validator and `tools/card_cost.py` at snapshot `84c1c0a`. Cost numbers
below are real outputs of the current model (not hand-computed); no repo files changed.

### 6.1 Authoring source (proposed YAML)

Example 1 — keyword-only unit, `source/cards/industry/ind_u_rivet_apprentice.yaml`:

```yaml
id: ind_u_rivet_apprentice
name: Rivet Apprentice
set: core
status: experimental
faction: industry
type: unit
tier: tier_1
stats: { power: 1, toughness: 2 }
keywords:
  - id: overclock
    amount: 1
flavor: Small hands, tight bolts, long shifts.
design:
  intent: Cheap Industry ramp body; tests Overclock 1 on a defensive stat line.
  role: [ramp, enabler]
  assumptions: []
  source_decision: reset-batch-industry-1
  balance_notes: Model points 6.85 -> MV3 (1 generic + 2 Industry); watch for O1/O5 impact.
```

Example 2 — keyword + custom triggered ability, `source/cards/military/mil_u_drill_instructor.yaml`:

```yaml
id: mil_u_drill_instructor
name: Drill Instructor
set: core
status: experimental
faction: military
type: unit
tier: tier_2
stats: { power: 2, toughness: 3 }
keywords:
  - id: formation
    amount: 1
abilities:
  - kind: triggered
    name: Fall In
    trigger: attacked            # defaults: condition null, cost null, targets []
    effects:
      - op: create_token
        token: mil_recruit_token
        count: 1
        target: { scope: self }
        # compiler fills min/max/optional/restrictions defaults
flavor: Every hesitation is a lesson.
design:
  intent: Formation attacker that creates a blocker/token when punished.
  role: [payoff, defense]
  assumptions: ["token trigger uses attacked timing; verify multi-attacker trigger counts"]
  source_decision: reset-batch-military-1
```

Example 3 — Directive with targeted/each effect, `source/cards/government/gov_x_emergency_levy.yaml`:

```yaml
id: gov_x_emergency_levy
name: Emergency Levy
set: core
status: experimental
faction: government
type: directive
tier: tier_3
abilities:
  - kind: activated
    name: Emergency Levy
    timing: development
    cost: null                   # Directive cost is the card cost
    effects:
      - op: deal_damage_to_player
        amount: 3
        target: { scope: any_opponent }
        each: true
      - op: gain_shield
        amount: 3
design:
  intent: Elite Government reach + defensive buffer; scales with opponent count.
  role: [reach, defense]
  assumptions: ["each opponent scaling checked in 2v2/FFA"]
```

Example 4 — activated ability whose cost is derived by the model,
`source/cards/underworld/und_i_fence_house.yaml`:

```yaml
id: und_i_fence_house
name: Fence House
set: core
status: experimental
faction: underworld
type: infrastructure
tier: tier_2
abilities:
  - kind: activated
    name: Move the Goods
    timing: development
    once_per_turn: true
    # cost omitted: compiler derives ability cost from effect points
    effects:
      - op: draw_cards
        count: 2
design:
  intent: Repeatable card advantage engine with colored-pip tax.
  role: [engine, card_flow]
```

Source-level defaults the compiler would inject: `schema_version`, `generation`,
`tags` (`unit`/`directive`/`infrastructure`, faction, `gen-01`, tier tag),
`rules_text`, `mana_value`, `cost`, ability `trigger`/`condition`/`cost`/`targets`/
`once_per_turn`/`timing` defaults, target `min`/`max`/`optional`/`restrictions` defaults,
`flavor` stays hand-authored copy. Keywords remain references in compiled JSON (runtime
expands via `keywords.json`), so no duplicated keyword ability/text in card JSON; the
renderer produces the `Keyword N (reminder)` text including the keyword description.

### 6.2 Compiled JSON output (illustrative excerpt)

`cards/industry.json` excerpt for Example 1 (matches existing runtime schema; all four
prototypes passed existing `ContentValidator.validate_schema("card", …)` with no errors):

```json
{
  "schema_version": 1,
  "id": "ind_u_rivet_apprentice",
  "name": "Rivet Apprentice",
  "generation": "gen-01",
  "factions": ["industry"],
  "tier": "tier_1",
  "type": "unit",
  "cost": { "generic": 1, "pips": { "industry": 2 } },
  "stats": { "power": 1, "toughness": 2 },
  "rules_text": "Overclock 1 (At the start of your turn, gain 1 generic capacity.)",
  "flavor_text": "Small hands, tight bolts, long shifts.",
  "abilities": [],
  "keywords": [{ "id": "overclock", "amount": 1 }],
  "tags": ["unit", "industry", "gen01", "tier_1"],
  "mana_value": 3
}
```

Illustrative generated `rules_text` (proposed renderer conventions):

- Example 2: `Formation 1 (Whenever you attack, friendly units get +1/+1 until end of turn.)\nWhen you are attacked, create a 1/1 Recruit token.`
- Example 3 (tier_3): `Each opponent loses 3 life. Gain 3 Shield.`
- Example 4: `Development: Pay 2 Underworld: Draw 2 cards (once each turn).` (ability cost phrase rendered from derived cost `{generic: 0, pips: {underworld: 2}}`)

### 6.3 Cost-model results (measured with current `tools/card_cost.py`)

| Card | Tier / faction | Base | Stats | Keywords | Abilities | Total points | Suggested MV | Derived cost | Ability plan (if activated non-Directive) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- | --- |
| Rivet Apprentice (1/2, Overclock 1) | tier_1 industry | 1.00 | 3.00 | 2.85 | 0.00 | 6.85 | 3 | 1 generic + 2 Industry | — |
| Drill Instructor (2/3, Formation 1 + attacked token) | tier_2 military | 1.00 | 5.00 | 3.50 | 0.96 | 10.46 | 4 | 1 generic + 3 Military | — |
| Emergency Levy (drain 3 each + Shield 3) | tier_3 government | 1.00 | 0.00 | 0.00 | 2.642 | 3.642 | 2 | 0 generic + 2 Government | — (Directive ability cost null) |
| Fence House (activated draw 2, once/turn) | tier_2 underworld | 1.00 | 0.00 | 0.00 | 0.50 (min clamp) | 1.50 | 1 | 0 generic + 1 Underworld | Effect points 3.08 → ability MV2, cost 0 generic + 2 Underworld |

Notes from these samples (why this is a good test of the workflow):

- The model/card pipeline cleanly handles keyword-only, keyword + triggered, Directive
  with `each`, and derived activated-ability cost.
- **Model caveat demonstrated:** Emergency Levy (3-player-scaled 3 drain + 3 Shield on an
  elite tier_3 card) prices at MV2 because Directive ability value is multiplied by 0.65
  and tier_3 ratio 1.4; Fence House's ability cost is automatically 2 Underworld while its
  card MV is 1 due to ability cost credit/clamp. These are exactly the "cost model is a
  consistency rail, not a balance oracle" cases from `BALANCE_FRAMEWORK` §6.4. The workflow
  must show the breakdown to the reviewer and allow a **reviewed model exception** (or
  model calibration) rather than manual cost text.
- Overclock keyword point total includes `generic_capacity_multiplier` 0.95 (3.0 × 0.95 =
  2.85), as current model does.

### 6.4 Validation, testing, and tracking demonstration (proposed commands)

```bash
# scaffold / author
python tools/card_new.py --faction industry --type unit --template keyword_body --id ind_u_rivet_apprentice
# edit YAML source ...

# fast local loop
python tools/content_compile.py --card ind_u_rivet_apprentice   # emits compiled JSON + design sidecar
python tools/content_lint.py --card ind_u_rivet_apprentice      # schema + semantics + generated text/cost phrases + ownership
python tools/card_cost.py --explain ind_u_rivet_apprentice      # breakdown table (read-only)
python tools/scenario_probe.gd ...                               # or compile-emitted test spec + Godot test (every ability/op)

# batch / CI
python tools/content_compile.py --check
python tools/content_lint.py --all-statuses
python tools/validate_content.py --fixtures
python tools/card_cost.py --check
python tools/build_site_cards.py --check
python tools/ci.py

# review artifacts (generated, not hand-edited)
python tools/card_review.py --batch reset-industry-1 --out reports/review/...   # PR summary + HTML gallery/diff
```

**Generated/curated tests per example (proposed):**

| Card | Generated smoke coverage | Curated behavior tests (written once, permanent) |
| --- | --- | --- |
| Rivet Apprentice | Scenario probe measures keyword ability + `gain_resource_capacity` op; compile contract checks keyword ownership/placement and text renders `Overclock 1 (...)` | Unit test: turn start grants 1 generic capacity; cost/deploy payment includes 2 Industry pips + 1 generic. |
| Drill Instructor | Scenario probe measures Formation trigger + `create_token`; schema/text/ownership checks; target/default expansion checks | Unit test: attacked trigger creates 1/1 Recruit under controller; token removed on leaving battlefield; Formation buff applies each attack; verify trigger behavior in 2v2/attacked timing. |
| Emergency Levy | Scenario probe measures `deal_damage_to_player` each + `gain_shield`; Directive shape check (exactly one activated/development ability, null ability cost); text/cost phrase check | Unit test: in 1v1 drains 3 from opponent and gains 3 Shield; in 2v2/FFA drains each opponent and scales correctly; Shield absorbs incoming damage; lose_life bypasses Shield. |
| Fence House | Scenario probe measures `draw_cards`; activated-ability cost derivation check; generated cost phrase check | Unit test: activation costs 2 Underworld, draws 2, once-per-turn flag blocks repeat; text matches derived cost; ability cost changes if model weight changes (test derives expectation from model/plan, not hardcoded string). |

**Tracking example (`manifest.json` excerpt concept):**

```json
{
  "generation": "gen-01",
  "schema_version": 1,
  "compiler_version": "1",
  "source_hash": "sha256:…",
  "content_fingerprint": "sha256:…",
  "sets": { "core": { "status": "draft", "card_count": 63, "targets": { "per_faction_cards": 15 } } },
  "status_counts": { "draft": 18, "experimental": 12, "accepted": 0, "archived": 56 },
  "counts": { "cards": 0, "leaders": 0, "doctrines": 0, "keywords": 15, "tiers": 4, "tokens": 2, "formats": 2, "decks": 0 }
}
```

(Numbers illustrative; accepted count is 0 until reset cards pass review.) When a card
moves `experimental → accepted`, the compiler regenerates runtime JSON/decks/manifest/
site/catalog, the fingerprint changes, and the batch summary records the review outcome
and evidence.

---

## 7. Pitfalls to avoid from the previous iteration

1. **Don't grow scope in a single redesign batch.** I-47 added 15 keywords + reworked
   every Leader/Doctrine/Directive at once; I-48 added five core mechanics still marked
   Proposed; I-51…I-56 followed with showcase cards and engine/UI extensions. Keep
   mechanism proposals, vocabulary additions, content batches, and numeric tuning
   separate and small enough to attribute and revert.
2. **Don't let individual cards force new engine ops/mechanics without process.** Every
   new op/keyword needs a vocabulary/mechanics checklist (closed schema/semantics, cost
   weight, scenario coverage, AI behavior, UI presentation, deterministic tests,
   multiplayer scaling, designer status). Showcase cards are fine only with that
   support; avoid a tail of one-off mechanics.
3. **Don't change card counts/IDs repeatedly or renumber slots.** 75 → 50 → 56 with
   ordinal IDs caused churn across tests/docs/site/decks. Use stable semantic IDs and
   manifest-driven counts; never reuse IDs.
4. **Don't write tests that assert the current tuning state.** `content_tuning_test.gd`
   accumulated per-pass stats/effect/text substring assertions; every balance pass edits
   tests. Keep generated contracts + curated design invariants + permanent regression
   tests for bugs; balance values belong in reports/baselines/evidence.
5. **Don't hand-edit printed costs or copy rules text.** Run cost generation and text
   rendering through one compiler; `--check` must fail if either drifts. Only generated
   cost phrases should appear in rules text.
6. **Don't over-trust the deterministic cost model.** Known keyword/manual divergence,
   scope fallback, flat `each`/player-count blindness, unpriced Doctrine persistent
   effects, and `ceil`/tier-ratio cliffs (sample: 2.76 points → tier_2 MV1) mean the model
   is a transparency/consistency tool. Calibrate and validate with bot coverage +
   simulation + reviewer judgment; record exceptions rather than fudging hidden weights.
7. **Don't duplicate rules/vocabulary across Python and GDScript.** Schema, cost model,
   Python validator, GDScript content tests, ScenarioProbe, and AI drifted apart. One
   registry + generated/checked consumers; Godot loader should fail fast with context
   instead of silently skipping.
8. **Don't keep batch generation/analysis scripts in temp dirs.** Previous spikes
   documented temp-only scripts and probes; repeatable authoring, review, and balance
   workflow commands must live in `tools/` with tests and docs. One-off exploration is
   fine, but leave a reproducible command/artifact next to the report.
9. **Don't make decks/tests assume slot recipes** (`_01.._05` × 8, 10 cards × 4, 5
   starter files, 2 Leaders, etc.). Use source recipes, manifest targets, and deck
   validation contract tests so pool changes only touch content/decks intentionally.
10. **Don't leave design rationale only in giant decision prose.** Attach
    intent/assumptions/role/balance notes to cards/batches and link decision IDs; keep
    Proposed/Unresolved visible; don't let a Proposed mechanic or tuning value silently
    become Established through tests/docs.
11. **Don't hand-maintain catalogs/counts in docs or hardcode labels in generators.**
    Generate site/catalog/manifest/counts; keep docs prose focused on rationale and links.
12. **Don't add content to runtime without status/lifecycle.** Drafts/experimental cards
    need a home that is validated but not playable; retired cards need an archive/reason
    path; only accepted content enters canonical decks/sims/published pool.
13. **Don't skip evidence when changing content balance.** Previous passes mixed tuning
    and content changes; use paired seed banks/content fingerprints/diffs and separate
    "what changed" from "measured effect"; freeze content during measurement.
14. **Don't build 150+ cards before the pipeline is proven.** Stage the pool and
    validate composition/identity/balance on a smaller core first.

---

## 8. Decisions required (Unresolved) and recommended defaults

Each item is **Unresolved** until the designer/owner decides; the adjacent default is the
temporary assumption this report uses if not decided.

| ID | Decision needed | Why it matters | Recommended default / options |
| --- | --- | --- | --- |
| **D-1** | **Authoring medium preference**: YAML-in-git source + compiler (recommended) vs stay JSON vs spreadsheet-first/CSV workflow vs Python builder modules? Who edits cards day-to-day (agent, designer, both)? | Determines tool investment and review workflow; affects designer involvement and diff ergonomics. | Default Proposed: YAML source + typed compiler, designer reviews generated gallery/CSV export and batch summaries; agent authors/edits YAML under delegated card-design authority. If designer wants spreadsheet-first authoring, add flat CSV export/import for draft fields later; keep compiler/schema as gate. |
| **D-2** | **Reset target size and composition**: starter reset pool size, launch size, per-faction card/type/tier counts, Leaders/Doctrines per faction, whether dual-faction cards appear in Gen-1 reset or wait for M4, whether keyword count/set resets. | Sets roadmap, balance matrix size, deck/starter feasibility, and time to playtest. | Default Proposed: reset alpha 60–75 cards (12–15/faction), launch 100–120 mono + optional 10 dual (M4), 2 Leaders + 2 Doctrines/faction, ~50/30/20 tier_1/2/3, keep/revise keyword library per faction; stage growth, do not jump to 150 immediately. |
| **D-3** | **Content acceptance/review cadence and authority**: how often designer reviews batches; which status/promotion steps require explicit designer sign-off vs delegated agent authority; playtest review cadence; who signs off content freeze/release. | Without this, "accepted" is ambiguous and agent can over- or under-involve designer; content freeze discipline needs an owner. | Default Proposed: agent may manage `draft`/`experimental` under I-25 delegation; batch summary review with designer at each faction/batch milestone before `accepted` promotion and before content freeze. Suggested cadence: per batch + weekly playtest/review; designer sign-off for mechanics/keywords/pool targets and content freeze. |
| **D-4** | **Cost-model authority**: is the deterministic cost model binding (all printed costs exactly model-derived) or advisory with reviewed overrides/calibration? How to price keywords (template-derived vs manual `cost_points_per_amount`)? What balance/simulation evidence bar for acceptance? | Affects whether cards like Emergency Levy/Fence House can be printed at non-model values and how much manual tuning is allowed. | Default Proposed: model is binding for printed cost/pips/MV consistency with a documented, reviewed override list (explicit reason + fields) or model calibration PR; prefer template-derived keyword pricing with documented override; use balance framework profiles/evidence for batch acceptance, not raw model efficiency. |
| **D-5** | **Confirm or revise mechanics/keywords carried into reset**: status of I-48 core mechanics (tokens/Shield/Debt/Pin/graveyard recovery), I-51…I-55 additions (processed reclaim/exile/graveyard triggers/sacrifice/generic), 15-keyword faction set, tier ratios/caps, `solo_starter` exceptions, etc. | Many current mechanics/content are Proposed per decisions; reset should not silently re-establish them as canonical. | Default Proposed: treat all unconfirmed mechanics/keywords as Proposed/`experimental` candidates; designer confirms which are core to reset before accepted cards use them; keep each behind closed vocab/coverage checklist; temporary assumptions documented in decision register/card metadata. |
| **D-6** | **What happens to the current 56-card iteration**: archive only vs convert as draft seed vs discard. | Determines migration/tooling work and whether old IDs/tests/site content remain. | Default Proposed: archive snapshot/source under archive for reference; do not treat old balance tuning/tests as accepted baseline for reset; reuse mechanics only after review (D-5). |
| **D-7** | **Compiled artifacts policy**: may generated compiled runtime JSON/manifest/docs/site be committed (as `site/cards.html` is today), or must only source YAML be committed and compiled in CI? | `AGENTS.md` says don't commit generated artifacts unless explicitly requested; runtime needs content files. Need explicit exception/clarification for compiled content. | Default Proposed: explicitly allow committing deterministic compiled content/manifest/site/catalog (checked by `--check`, marked generated) while reports/caches/sim artifacts stay uncommitted; or generate into build path if policy prefers. |
| **D-8** | **Card metadata/product needs**: do we need rarity/collector numbers/name-uniqueness rules beyond current name/flavor? Any designer-authored lore/notes fields to surface? | Affects schema fields, site/catalog, deckbuilder/collection future; avoid inventing metadata now that conflicts later. | Default Proposed: defer rarity/collector metadata (Generation is the only legality unit; current tier/deck roles sufficient) until designer specifies; include optional `design` metadata and stable IDs only; enforce unique active card names. |
| **D-9** | **Review tooling preference**: is generated `site/cards.html` + Markdown/PR card diff enough for designer review, or is an in-repo HTML gallery/spreadsheet/in-game review mode required? | Determines whether to build richer review UI/export tooling (P1 vs P2). | Default Proposed: build generated gallery/card-diff + CSV export in P1; no new editor UI yet; revisit after first reset batch. |
| **D-10** | **Balance/CI policy additions**: approve fast/slow CI split/path-filtered balance smoke and contract-test replacement of tuning-specific assertions? Approve eventual baseline snapshot location/hash inclusion in reports? | Changes CI minutes/workflows and test suite shape; replacing assertions touches "don't weaken gates" discipline and needs designer-visible agreement. | Default Proposed: contract tests must cover every engine rule/card effect/Leader/Doctrine/deck rule; replace only content-specific value assertions (not behavioral coverage) with manifest-driven + scenario/contract tests + permanent regressions; keep release `balance-gate` unchanged; add path-filtered smoke only after timing/budget check. |

---

## 9. Assumptions and limitations

- **Assumptions used in this spike (Proposed defaults):** existing engine/runtime JSON
  contract and closed-vocabulary philosophy stay; Python tooling remains the authoring/
  validation side and Godot loads compiled content; card design/numbers remain delegated
  to the coding agent while designer owns vision/faction identities/major mechanics/
  acceptance; reset starts from a small staged pool; repo CI remains `quality-gate`
  required check with release balance gate unchanged.
- **Measured vs proposed:** audit findings cite snapshot files/lines and read-only
  command runs; sample cost numbers are actual outputs of current `tools/card_cost.py`
  and sample cards passed current `ContentValidator` schema validation in a temp probe.
  Workflow/tool designs, YAML format, schema extensions, targets, and priorities are
  proposals, not implemented behavior.
- **Not tested:** full `python tools/ci.py` / Godot test suite, full simulation runs, or
  deck-space audits were not re-run for this spike (not needed for the authoring audit;
  last recorded CI counts in `DECISIONS.md` I-61 were Python 122 / Godot 462).
- **No repo code/content changes** were made; temp probe files live only under
  `C:\Users\Andrew\AppData\Local\Temp\opencode\card_library_spike`.
- **Next action after designer/engineering feedback:** adopt a decision record (IDs for
  D-1…D-10 + implementation choices), then implement P0.1–P0.6 on a feature branch as
  separate coherent PRs (shared loader/split, vocabulary/validator, compiler/YAML schema,
  scaffolder/lifecycle, contract tests/catalog, CI integration), run `python tools/ci.py`,
  and begin reset batches in YAML once P0 is green.
