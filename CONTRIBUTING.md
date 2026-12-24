# Contributing to Iron Charter

## Getting started

The repository is at Stage 0 (planning). The project foundation is built in Milestone 1, after which this file will carry verified setup commands.

Planned requirements (pinned in M1):

- Godot **4.8 stable**
- Python **3.13**
- `git`
- `gdtoolkit` (`gdformat`, `gdlint`) and `jsonschema` for local tooling

## Development workflow

1. Read `AGENTS.md`, `IMPLEMENTATION_PLAN.md`, and the relevant sections of `GAME_RULES.md` / `DECISIONS.md`.
2. Pick the next unblocked milestone work package, or a clearly scoped bug fix.
3. Make the smallest coherent change. Prefer data/schema changes over new special-case code.
4. Add or update deterministic headless tests for every behavior change.
5. Update documentation:
   - rules behavior → `GAME_RULES.md`
   - non-obvious design/technical decisions → `DECISIONS.md`
   - commands/test process → `TESTING.md`
   - milestone status → milestone report / plan notes
6. Run the local quality gate (see below).
7. Commit with a clear message and open a PR. PRs should state what changed, why, and how it was verified.

## Local quality gate

The exact commands are implemented in M1. Until then, only documentation and planning files exist.

Target gate:

```bash
python tools/validate_content.py
gdformat --check src tests tools
gdlint src tests tools
godot --headless --path . --script res://tests/run_tests.gd
python tools/ci.py
```

## Conventions

- **Language:** typed GDScript. Use explicit types for state, action payloads, and public APIs. Keep core code free of engine scene/tree assumptions.
- **Formatting:** `.editorconfig` at repo root; LF line endings; `gdformat` for GDScript; 2-space indent for JSON/YAML/Markdown, tabs for GDScript per `.editorconfig`.
- **Naming:** files/directories `snake_case`; GDScript classes `PascalCase`; constants `UPPER_SNAKE_CASE`; content ids `snake_case` with a faction/type prefix where useful. Stable ids never change once content is published; use migrations instead.
- **Actions/events:** stable machine-readable type names and error codes. Never use display text as logic.
- **Docs:** keep Established/Proposed/Unresolved/Implementation labels intact. Mark temporary assumptions and their expiry.
- **Data:** JSON UTF-8, schema-validated, no unknown fields. Text shown to players lives in data, not hardcoded in UI/rules.
- **Tests:** behavior-named test functions; deterministic fixtures; regression tests never deleted.
- **Commits:** imperative, scoped, e.g. `core: implement processing action` or `content: add military alpha cards`.
- **Generated/local files:** do not commit reports, caches, builds, local Godot paths, or secrets.

## Definition of done

A change is done only when:

- the behavior is implemented within the correct system boundary;
- tests cover new behavior, edge cases, and any fixed bug;
- content validates against the schema;
- the relevant docs and `DECISIONS.md` are updated;
- formatting/lint/headless tests pass locally and in CI;
- no new hidden-information leak, nondeterminism, or UI coupling is introduced;
- remaining limitations are stated in the PR/milestone report.

## Questions and proposals

If a rule is genuinely unresolved, do not encode a guess silently. Add or update an entry in `DECISIONS.md` with a recommendation, choose a reversible default where possible, and flag it for the designer at the relevant review gate.

## License

No license has been selected yet (see U-01). Until one is added, treat the repository as private/all-rights-reserved; do not redistribute or add third-party assets without documented permission and compatible licensing.
