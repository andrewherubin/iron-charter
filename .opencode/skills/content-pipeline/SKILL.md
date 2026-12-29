---
name: content-pipeline
description: How to author, compile, and validate content in Iron Charter.
---

# Content Pipeline

Use when adding or modifying cards, Leaders, Doctrines, keywords, tokens, formats, or decks.

## Authoring source
- Live content is authored as YAML under `data/generations/gen-01/source/`.
- Source entries are `status: accepted`; generation/set status is `active`.
- Never hand-edit compiled JSON or printed costs; the compiler is the single source of truth.

## Compilation
- Compile: `python tools/content_compile.py compile`
- Check staleness/drift: `python tools/content_compile.py --check`
- Canonical format: `python tools/content_compile.py format` (check: `--check`)
- Single card: `python tools/content_compile.py compile --card <id>`
- Scaffold new card: `python tools/card_new.py --faction <faction> --type <type> --name "Name"`

## Validation
- Content + fixtures: `python tools/validate_content.py --fixtures`
- Lint: `python tools/content_lint.py` (single card: `--card <id>`)
- Cost model: `python tools/card_cost.py --check`
- Manifest: `python tools/build_manifest.py --check`
- Site cards: `python tools/build_site_cards.py --check`

## Schema v2 rules
- One uniform `abilities: [AbilitySpec]` array for cards, Leaders, Doctrines, keywords, tokens.
- `AbilitySpec.kind`: `static`, `triggered`, or `activated`; `replacement` is reserved and rejected.
- Effects reference named selector slots (`selectors: {slot: {...}}`); positional `target`/`targets`/`each` rejected.
- Keywords use typed bounded params (`params: {"n": {type: bounded_int, min, max, default}}`).
- Doctrines: at least one passive (`static`/`triggered`), optional at most one bounded `activated`.
- Content ids `snake_case` with faction/type prefix; stable ids never change once published.

## Key references
- `docs/CARD_SYSTEM.md` — pool shape, formats, pipeline, keyword templates, cost model.
- `data/schemas/schema-v2/` — JSON Schema definitions.
- `DECISIONS.md` — established/proposed/unresolved classifications.
