# Legacy Archive Manifest — `gen-01-iteration-1`

**Status:** Reset mobilization record (WP RESET-01). **Proposed** governance per
`ROADMAP.md` D-13(a)/(g).
**Snapshot source commit:** `84c1c0a` (legacy 56-card iteration); archived on
branch `reset/r01-archive-legacy` from `171a443`.
**Snapshot date:** 2026-12-27.

## Location and index

- **Archive directory:** [`archive/gen-01-iteration-1/`](../../archive/gen-01-iteration-1/)
- **Archive README (counts, sha256 table, verification, policy):**
  [`archive/gen-01-iteration-1/README.md`](../../archive/gen-01-iteration-1/README.md)
- **Snapshot payload:** byte-identical copies preserving relative structure:
  - `data/generations/gen-01/cards/cards.json`
  - `data/generations/gen-01/{leaders,doctrines,keywords,tokens,tiers,factions,generation}.json`
  - `data/formats/standard.json`, `data/formats/solo_starter.json`
  - `data/decks/*.json` (10 faction standard/starter decks)
  - `site/cards.html`

## Counts

56 cards (22 Units, 12 Infrastructure, 12 Directives, 10 Operations; tiers
25/19/12), 10 Leaders, 10 Doctrines, 15 keywords, 2 tokens, 2 formats, 10 decks,
1 generated site snapshot.

## Policy

- `archive/**` is **read-only** for all work; only the integration owner may
  change it, and only under explicit designer direction. It is never edited by
  reset content or tooling PRs.
- **Never loaded by loaders/runtime:** no game runtime, content loader,
  validator, schema, CI step, or site build may read `archive/**`. The archive is
  a historical reference only. The sole allowed future exception is dedicated
  archive/opt-in fixture tests that explicitly read archive paths (per
  `ROADMAP.md` §6.1 / D-13), and they must not become part of the default pool.
- The archive is **not migrated to YAML**; legacy ids/names/keywords/tokens are
  reserved and never reused in reset content (`CANONICAL_LEXICON.md` §2.5).
- The live `data/` and `site/` files remain the active legacy content until the
  RESET-50 cutover; after cutover, this archive is the frozen authoritative copy.
- SHA-256 verification and the full per-file hash table live in the archive
  README. At RESET-01 creation, every archived payload hash matched its live
  source file.

## Tag instruction

The maintainer may create an annotated tag `gen1-legacy-56` on the snapshot
source commit (`84c1c0a`) as recommended by D-13(g). **RESET-01 does not create
or push tags.** Suggested maintainer command (not run by agents):

```text
git tag -a gen1-legacy-56 84c1c0a -m "Legacy Gen-1 iteration-1 (56-card snapshot; archived by RESET-01)"
git push origin gen1-legacy-56
```
