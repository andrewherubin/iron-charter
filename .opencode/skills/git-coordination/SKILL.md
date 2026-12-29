---
name: git-coordination
description: Git workflow and merge rules for Iron Charter.
---

# Git Coordination

Use when work might touch git or when coordinating multiple agents.

## Rules
- **Parent owns git.** Subagents must not perform git writes.
- Never push directly to `main`. Create a feature branch, run `python tools/ci.py` locally until it passes, push the branch, and open a PR to `main`.
- Branch prefixes: `docs/`, `core/`, `content/`, `fix/`, `ci/`, `sim/`, `net/`, `ui/`.
- Required CI check: `quality-gate` (aggregate of content, python, lint-format, godot jobs). Do not merge with failing checks.
- Keep `main` green; if `main` is red, fix CI before new feature work.
- After merge, verify post-merge `quality-gate` on `main` is green, then sync local `main`.
- Never force-push `main` or bypass branch protection. Avoid force-push on shared branches; prefer a new commit.
- Do not commit generated artifacts (reports, caches, builds) or secrets.

## Subagent sign-off
- Before any git write action, get explicit user approval naming the action.
- Prefer showing `git status`/diff summary when asking for sign-off.
- Read-only inspection (`status`, `diff`, `log --oneline`) is fine without approval.

## Key references
- `CONTRIBUTING.md` — full development workflow, PR requirements, definition of done.
- `AGENTS.md` — rules of engagement.
