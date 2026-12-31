# Releasing Iron Charter

This document defines how Iron Charter releases are versioned, tagged, and shipped to player installs.

## Source of truth

- Player updates are **release-based**, not "latest commit on `main`".
- The in-game updater (`update.cmd` / `update.ps1`) and `Check for Updates` compare the local checkout to the **latest Git tag matching `v*`** on `origin`.
- A release is published by creating and pushing a `vMAJOR.MINOR.PATCH` tag on a known-good `main` commit.

## Versioning

- `VERSION` contains the current project version (for example `0.1.0`).
- Release tags use the same version with a `v` prefix: `v0.1.0`.
- Bump `VERSION` in the release PR when the shipped version changes. Use semver-style bumps by judgment:
  - patch: fixes / small safe changes
  - minor: playable content or feature additions
  - major: breaking rules/save/protocol/content-format changes or a major public milestone

## Automatic releases (CI)

Releases are created automatically by the `release` workflow
(`.github/workflows/release.yml`), which runs after a successful `CI` run on
`main` (i.e. `quality-gate` is green). When a release is due it:

1. Computes the next version tag by auto-incrementing the highest existing
   `v*` tag (`tools/release_version.py`, unit-tested in
   `tools/tests/test_release_version.py`).
2. Creates and pushes an annotated `vMAJOR.MINOR.PATCH` tag on `main`.
3. Creates the GitHub Release for that tag (`--generate-notes`).

The increment is inferred from the conventional-commit history since the last
tag, mirroring the semver policy above:

- `fix:` and anything else → **patch** bump (default)
- `feat:` → **minor** bump
- a `!` before the `:` in the subject, or a `BREAKING CHANGE:` footer → **major** bump

No release is created when `main` has not moved past the current tag or the
computed tag already exists. A manual release can be forced from the Actions
tab with the `release` workflow's `bump` input (`auto`/`patch`/`minor`/`major`).

## When to cut a release

Cut a release when:

- The change is meaningful for players (fix, content/rules update, UI improvement, etc.).
- `main` is green (`quality-gate` passing). Do not tag a red `main`.
- The release commit has been merged through a PR (no direct pushes to `main`).
- The exact commands/checks used for confidence are recorded in the PR or release notes.

For balance-sensitive or release-candidate builds, also run the release balance gate (see `TESTING.md` / `README.md`):

```bash
python tools/balance_gate.py --profile release --out-dir reports/balance-release
```

The `balance-gate` workflow also runs on published GitHub releases and on pushed `v*` tags. A failing balance gate means the release needs investigation; do not present it as balance-certified.

## How to cut a release

1. Prepare a PR from a feature branch (not `main`) that includes the release-worthy changes.
   - Update `VERSION` if needed.
   - Update docs that describe player-visible behavior.
   - Run `python tools/ci.py` locally until it passes.
2. Push the branch, open a PR to `main`, and wait for required `quality-gate` to pass.
3. Merge the PR (no force-push/bypass; keep `main` green).
4. Verify the post-merge `quality-gate` run on `main` is green.
5. Tag the merged `main` commit and push the tag, then create a GitHub Release
   (steps 5-6 are handled automatically by the `release` workflow in the normal
   case; use the manual commands below only when tagging by hand):

   ```bash
   git checkout main
   git pull origin main
   git tag -a vX.Y.Z -m "Iron Charter vX.Y.Z"
   git push origin vX.Y.Z
   ```

6. Create a GitHub Release for the tag (recommended). Include a short summary, notable changes, known risks, and verification notes.
7. Confirm the release tag is the commit you intended:

   ```bash
   git fetch --tags origin
   git rev-parse vX.Y.Z^{commit}
   ```

## Player update behavior

- `Check for Updates` fetches tags and reports whether the local checkout is at the latest `v*` release.
- `Update Game` runs `update.cmd` / `update.ps1`, which fetches tags and checks out the latest `v*` release (detached HEAD) after safety checks.
- If no `v*` tags exist, the updater reports that no release has been published yet.
- Dev/agent workspaces should not use the game updater; use normal git branch/PR workflow.

## Hotfixes

- Fix on a normal feature/fix branch from `main`, PR it, merge after `quality-gate` passes.
- Bump `VERSION` (usually patch) and tag the new merged `main` commit.
- Do not move an existing release tag to a different commit; publish a new tag.
