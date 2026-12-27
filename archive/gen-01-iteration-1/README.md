# Iron Charter — Gen-1 Iteration-1 Legacy Archive

**Archive id:** `gen-01-iteration-1`
**Snapshot source commit:** `84c1c0a` (legacy 56-card iteration)
**Snapshot date:** 2026-12-27
**Archived by:** WP RESET-01 (`reset/r01-archive-legacy`), branched from `171a443`
**Classification:** Legacy / Archive — historical snapshot for reference only.

> The files under this directory are a **byte-for-byte, read-only snapshot** of the
> legacy Gen-1 iteration-1 content. They are **not loaded by runtime tooling**,
> loaders, validators, tests, or the site build. See
> [`docs/design-reset/archive-manifest.md`](../../docs/design-reset/archive-manifest.md)
> and [`docs/design-reset/ROADMAP.md`](../../docs/design-reset/ROADMAP.md) §6.

## Why this archive exists

The Gen-1 design reset replaces the legacy 56-card iteration with a new
unit-forward, consolidated launch set (see `docs/design-reset/ROADMAP.md` and
`docs/design-reset/CANONICAL_LEXICON.md`). Before reset work edits live data, the
legacy iteration is frozen here as a read-only historical snapshot so it remains
recoverable and auditable.

Per `ROADMAP.md` §6.1:

- The legacy **56 cards** (22 Units, 12 Infrastructure, 12 Directives, 10
  Operations; tiers 25/19/12), **10 Leaders**, **10 Doctrines**, **15 keywords**,
  **2 tokens**, formats, decks, and generated site snapshot are archived
  read-only and are **not migrated to YAML**. No legacy card id is reused or
  renumbered.
- Legacy keywords (`Overclock`, `Retrofit`, `Salvage`, `Formation`, `Ambush`,
  `Barrage`, `Dividend`, `Brokerage`, `Tariff`, `Levy`, `Garrison`, `Fortify`,
  `Exploit`, `Hit`, `Poison`) and legacy `shield` are retired and their
  names/ids reserved (never printed in reset content).
- Legacy tokens (`ind_worker_token`, `mil_recruit_token`), decks, formats, and
  `site/cards.html` remain as legacy evidence only. Reset content uses new
  formats/decks/site content.
- Legacy rules docs (`GAME_RULES.md` v0.1, `docs/CARD_SYSTEM.md`,
  `docs/rules-traceability.md`) stay normative for the live legacy content
  until the reset cutover; this archive does not change them.

## Counts

| Asset | Count |
| --- | ---: |
| Cards (non-Leader/Doctrine) | 56 |
| Leaders | 10 |
| Doctrines | 10 |
| Keywords | 15 |
| Tokens | 2 |
| Formats | 2 (`standard`, `solo_starter`) |
| Decks | 10 (`<faction>_standard` + `<faction>_starter` for 5 factions) |
| Site snapshot | 1 (`site/cards.html`) |

## Archived files (SHA-256)

Every snapshot payload file below is a byte-identical copy of the live source
path at the repository root. Paths are relative to this directory and mirror
the repository's relative structure.

| SHA-256 | Archived path |
| --- | --- |
| `08cc8b3a4d663cef959341f05296d11322697457ffe3ab05adaec017af4273a3` | `data/generations/gen-01/cards/cards.json` |
| `cbddf16ef0cba09687fe2f690ea772848b19748fd362b8fd36b2f3034be5f9d4` | `data/generations/gen-01/leaders.json` |
| `5379058f9f1be545a72c85e5ea33a7f9f5a7d971879d2b570b57487260238820` | `data/generations/gen-01/doctrines.json` |
| `f099c384a6291352a395a313a0c2aade0b7ab4d9a17f834a7e742a23f71a1afb` | `data/generations/gen-01/keywords.json` |
| `ac35fcfaeee1b65befeff1ae9dea9dc2f06a2ae60679aed7b67c4e6917fbfb46` | `data/generations/gen-01/tokens.json` |
| `e04dd915f2be67e33583b53c91b858124370b7b4eb156270ca6da1082568a411` | `data/generations/gen-01/tiers.json` |
| `79fa9271d13443dd472e228fd0c924bb2eaf4c84fe776f0d84fa0da286fb20ea` | `data/generations/gen-01/factions.json` |
| `1547de2ab7431d2aa235cd32e22f4261320f497f8497af61887f36815be80db3` | `data/generations/gen-01/generation.json` |
| `1ae1a1c684491e49379d0aa6bf27d70725af3122da988736eec61d4f1ea721e1` | `data/formats/standard.json` |
| `330a8f073a4f119d27823656cfaecea5c04c7d1cf6922f78c0377e323a17cd0b` | `data/formats/solo_starter.json` |
| `d271fae2401c24f07f95ee18abb4a603213ca2a40405cc5b3ddfb50f1db28a19` | `data/decks/commerce_standard.json` |
| `ab485638e8a96e2867405611457854c3500381833dfb99a835bc32cfc67f3f32` | `data/decks/commerce_starter.json` |
| `4562797329938007eda7f19c76b86e7a46470fa290f3cd46a8fd82ea06f91009` | `data/decks/government_standard.json` |
| `c84364a44a7a537c2a936941a312228d70675c358fbab7f0e9c7e823ebdccdf4` | `data/decks/government_starter.json` |
| `102839f72bc167332ff6468464c444ae0ec1d4ec16737fab0008ac30ba2ff28b` | `data/decks/industry_standard.json` |
| `3b46234eff2848a9420a4eab14d2c193566298adbf017755c6c4be9a635e4e00` | `data/decks/industry_starter.json` |
| `874d84be74fae3386c9d67c8688f3eefa7857047f1ab379c73bfbc647eba8759` | `data/decks/military_standard.json` |
| `0dce427b7d4d712ef0ab4cf6ff9dba88349c9c80102b563ae9291adfedee9f11` | `data/decks/military_starter.json` |
| `61d6b70d6037898d8023094f4e8eb1cb81b4b6e7527d626a253a77e40f33675f` | `data/decks/underworld_standard.json` |
| `bac472cc4a0884d73170be7293feaafb0b9d44bc2603e9f7731c8902c530d010` | `data/decks/underworld_starter.json` |
| `4ebbda16cc55b77f45045f58c82ce177adae75e3df4000a848bd8ff21f697339` | `site/cards.html` |

Notes:

- This `README.md` is archive metadata, not a snapshot payload, and is not
  listed in the hash table.
- The snapshot content is byte-identical at commits `84c1c0a` and `171a443`
  (the only difference between them is `docs/design-reset/` documentation).
- The snapshot was verified at archive creation time: the SHA-256 of every
  archived file matched its live source file at the repository root.

## Verification (read-only)

From the repository root (PowerShell):

```powershell
$root = 'archive/gen-01-iteration-1'
Get-ChildItem -Recurse -File $root |
  Where-Object { $_.Extension -ne '.md' } |
  ForEach-Object {
    $rel = $_.FullName.Substring((Resolve-Path $root).Path.Length + 1).Replace('\','/')
    $archived = (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLower()
    $source = (Get-FileHash $rel -Algorithm SHA256).Hash.ToLower()
    "{0}  {1}" -f ($archived -eq $source), $archived
  }
```

Every line must read `True` while the legacy files remain live in `data/` and
`site/`. Once the reset cutover replaces the live content, this archive is the
authoritative frozen copy and must not be edited.

## Read-only and not-loaded policy

- This directory is **read-only** for all agents and contributors. Do not edit,
  regenerate, reorganize, or delete files under `archive/**`; corrections land
  as new archive versions only if the designer directs it.
- **No runtime, loader, schema, validator, test, CI, or site-build path may read
  from `archive/**`** except dedicated archive/opt-in fixture tests introduced
  later (see `ROADMAP.md` §5.1, §6.1, and D-13). In particular, the live game
  continues to load `data/` and `site/` until the cutover PR (RESET-50).
- Do not copy legacy card/Leader/Doctrine/keyword/token ids into reset content;
  legacy names and ids are reserved (see `CANONICAL_LEXICON.md` §2.5).
- Do not commit generated artifacts or reports into this archive.

## Tag instruction (maintainer only)

The reset roadmap (D-13 g) recommends an annotated tag `gen1-legacy-56` on the
legacy snapshot commit (`84c1c0a`) to make the iteration recoverable. **Do not
push tags as part of RESET-01.** The maintainer may create and push the
annotated tag manually, for example:

```text
git tag -a gen1-legacy-56 84c1c0a -m "Legacy Gen-1 iteration-1 (56-card snapshot; archived by RESET-01)"
git push origin gen1-legacy-56
```
