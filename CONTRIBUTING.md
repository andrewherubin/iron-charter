# Contributing to Iron Charter

## Getting started

Milestone 1 (project foundation) is implemented. The project uses:

- Godot **4.8 stable** (the `godot` executable, or `GODOT_BIN` pointing to it)
- Python **3.13**
- `git`

Python tooling is pinned in `tools/requirements-dev.txt` (`gdtoolkit==4.8.0`, `jsonschema==4.26.0`).

### Setup

```bash
git clone https://github.com/andrewherubin/iron-charter.git
cd iron-charter
python -m venv .venv
# Windows PowerShell: .\.venv\Scripts\Activate.ps1
# Linux/macOS:       source .venv/bin/activate
python -m pip install -r tools/requirements-dev.txt
```

If Godot is not on `PATH`, set `GODOT_BIN` to the Godot 4.8 executable:

```powershell
# Windows PowerShell
$env:GODOT_BIN = "C:\path\to\Godot_v4.8-stable_win64_console.exe"
```

```bash
# Linux/macOS
export GODOT_BIN=/path/to/Godot_v4.8-stable_linux.x86_64
```

Run `python tools/ci.py` to confirm the setup.

## Development workflow

1. Read `AGENTS.md`, `IMPLEMENTATION_PLAN.md`, and the relevant sections of `GAME_RULES.md` / `DECISIONS.md`.
2. Pick the next unblocked milestone work package, or a clearly scoped bug fix.
3. Make the change on `main` or, for larger/riskier work, on a feature branch with a pull request.
4. Make the smallest coherent change. Prefer data/schema changes over new special-case code.
5. Add or update deterministic headless tests for every behavior change.
6. Update documentation:
   - rules behavior → `GAME_RULES.md`
   - non-obvious design/technical decisions → `DECISIONS.md`
   - commands/test process → `TESTING.md`
   - milestone status → milestone report / plan notes
7. Run the local quality gate (see below).
8. Commit with a clear message and push to `main` (directly on the repo owner's behalf) or open a PR for larger changes. PRs state what changed, why, and how it was verified.

### Checks and merge requirements

- Run `python tools/ci.py` locally before pushing or merging.
- Keep the `quality-gate` CI check green on `main` and on pull requests. Do not merge or push with failing checks.
- The repository is maintained directly by the repo owner/agent on the designer's behalf. No external reviewer or code-owner approval is required unless the designer requests one.
- Never force-push `main` or bypass branch protection.

## Local quality gate

The one-command gate is:

```bash
python tools/ci.py
```

It runs, in order:

1. `python tools/validate_content.py --fixtures`
2. `python -m unittest discover -s tools/tests -v`
3. `gdformat --check src tests tools`
4. `gdlint src tests tools`
5. `godot --headless --path . --import`
6. `godot --headless --path . --script res://tests/run_tests.gd`
7. `godot --headless --path . --script res://tools/ci_smoke.gd`

`gdformat` and `gdlint` are resolved from the running Python environment first, then `PATH`. `GODOT_BIN` selects the Godot executable; otherwise `godot` or `godot4` on `PATH` is used. Godot 4.8 is required.

## Conventions

- **Language:** typed GDScript. Use explicit types for state, action payloads, and public APIs. Keep core code free of engine scene/tree assumptions.
- **Formatting:** `.editorconfig` at repo root; LF line endings; `gdformat` and `gdlint` for GDScript with the committed `.gdformatrc` / `.gdlintrc` configs (120-character code and lint lines); 2-space indent for JSON/YAML/Markdown, tabs for GDScript.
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

No license has been selected yet (see U-01 in `DECISIONS.md`). The repository is public, but no license is granted; do not redistribute or add third-party assets without documented permission and compatible licensing. Do not add a `LICENSE` file without the designer's confirmation.
