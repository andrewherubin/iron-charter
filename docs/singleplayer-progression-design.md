# Iron Charter - Single-Player Progression Design (Solo Mode + Unlock Graph)

Status: **DESIGN PROPOSAL; PHASE 1 FORMAT/STARTER-DECK SUBSET IMPLEMENTED PROVISIONALLY.**
The `solo_starter` format, tier_1-only 8x5 starter decks, and 4x10 Standard
presets now exist in `data/formats/solo_starter.json`, `data/decks/`, and
`DeckValidation`/`ContentDB`/`MatchSetup` (see `DECISIONS.md` I-50), with
Underworld using The Crime Lord provisionally (SD-U4). The `solo` format,
progression profile, unlocks, ladder, coalition decks/tracks, and UI remain
**not implemented**; everything below beyond Phase 1 is still a design proposal.
Every item carries an explicit classification.

Date: 2026-12-27
Scope: Generation 1 (`gen-01`) only. Five factions, current 50-card alpha pool,
10 Leaders, 10 Doctrines, 15 keywords, four tiers.

---

## 0. Classification key

Labels follow `DECISIONS.md` §0:

| Label | Meaning in this document |
| --- | --- |
| **Established** | Fixed by the design handoff, accepted rules (`GAME_RULES.md` v0.1, Rules Review 1), or designer directives already recorded in `DECISIONS.md`. Not reopened here. |
| **Designer brief** | A requirement stated by the designer for this feature (2026-12-27). Not yet recorded in `DECISIONS.md`; this document turns each into concrete proposals. |
| **Proposed** | Concrete default recommended by the agent. Safe to implement behind data/format/config where practical, but must stay labeled Proposed until the designer accepts it or playtest/simulation evidence settles it. |
| **Unresolved** | An open question needing a designer decision; local IDs `SP-Q1..SP-Q13` are used until DECISIONS items are assigned. |
| **Implementation choice** | Technical detail the coding agent may decide within accepted design; noted so it is not mistaken for a designer decision. |

Local proposal IDs `SP-P1..SP-P12` are used in this document to avoid colliding
with `DECISIONS.md` P-ids while other agents edit that file. On acceptance these
should become new DECISIONS proposals/entries (and the open questions new U-items).

> Content caveat: `data/generations/gen-01/` was being edited concurrently while
> this design was written (Government keyword/token text and some rules text
> differ between the working tree and `docs/CARD_SYSTEM.md`). This document
> relies on **stable IDs, tier IDs, card types, and file paths**; card/Leader/
> Doctrine display names and rules text are provisional alpha content
> (`DECISIONS.md` I-25, I-43, I-45, I-47, U-13) and may change without changing
> this design.

---

## 1. Established constraints this design must respect

All of the following are **Established** (sources in parentheses) and are not
reopened by solo progression:

1. Generation 1 is the only Generation in scope; five factions: `industry`,
   `military`, `commerce`, `government`, `underworld` (E-03, E-05, E-27,
   `generation.json`, `factions.json`).
2. Current Gen-1 pool: 50 tiered cards (10/faction: 4 Units, 2 Infrastructure,
   2 Operations, 2 Directives; 5 `tier_1`, 3 `tier_2`, 2 `tier_3`), 10 Leaders
   (2/faction), 10 Doctrines (2/faction), 15 keywords (3/faction), 4 tiers
   `tier_1`/`tier_2`/`tier_3`/`leader` (I-45, I-47, `data/generations/gen-01/`).
   The 150-card M4 target is **Proposed** (P-11, U-04), not established.
3. Leaders and Doctrines are separate, primary-faction-only selections outside
   the 40-card deck: exactly one Leader and one Doctrine from the primary
   faction (E-07, E-08, E-09, P-08, `GAME_RULES.md` §2.1, §7, §8).
4. Decks are mono-faction or **ordered** two-faction coalitions; maximum two
   factions; primary identity stays dominant; dual-faction cards represent
   integration and are optional; Leader/Doctrine are primary-only (E-09, E-10,
   `GAME_RULES.md` §2.1-2.2).
5. Standard deck construction (P-03 as amended by P-16): exactly 40 cards, max
   4 copies per card, shared tier copy limits `tier_1` 20 / `tier_2` 12 /
   `tier_3` 8 summed across the whole deck (including both factions in a
   coalition), primary-only ≥ 20, secondary-only ≤ 12, dual-faction ≤ 8,
   mono-faction decks only use their faction's cards (`data/formats/standard.json`).
   Tier names/caps/ratios remain provisional (U-13).
6. Current starter decks (`data/decks/<faction>_starter.json`) are 40 cards of
   4 copies of each of the faction's 10 cards (20 `tier_1` + 12 `tier_2` + 8
   `tier_3`), with Leader `*_leader_1` and Doctrine `*_doctrine_1`. The
   designer's new brief changes the **starter decks** to `tier_1`-only; the
   existing 4x10 lists remain legal Standard lists (repositioned as Standard
   faction decks / late-ladder opponent presets).
7. Engine determinism and boundaries: all game randomness uses the engine PRNG
   seeded from the match seed; `src/core/` is headless, deterministic, and
   independent of UI/scenes/networking/AI; all state changes go through the
   validated action protocol; AI receives only `PlayerView` and legal actions
   (E-20, E-23, E-21, I-06, I-10, `GAME_RULES.md` §11).
8. Victory/elimination rules are unchanged (P-10, `GAME_RULES.md` §1). Solo
   matches are ordinary 1v1 matches between one human and one CPU seat.
9. No canonical owner of the capital. Solo encounters and rewards must not
   assert lore-canonical ownership; they are personal challenge/reward state
   only (E-01/E-04 framing, `GAME_DESIGN.md` §1, AGENTS.md).
10. Non-goals for the first slice (E-27): roguelike campaign, elaborate
    narrative, extra Generations, monetization, trading, ranked matchmaking,
    public server infrastructure. This feature is a **lightweight single-player
    progression loop requested by the designer on 2026-12-27**; see SP-Q8 for
    explicitly confirming it as a scoped exception (no narrative, no currency,
    no run-reset campaign).
11. Content pipeline: schema-validated JSON under `data/generations/gen-01/`,
    formats in `data/formats/`, decklists in `data/decks/`,
    `tools/validate_content.py`, `DeckValidation`, `ContentDB`, `MatchSetup`
    (E-22, I-05, I-15, I-22).

### 1.1 Designer brief inputs for this feature (not yet in DECISIONS)

- **D1:** Each faction has a starter deck built around 1 Leader + 1 Doctrine
  containing **only `tier_1` cards** for that faction.
- **D2:** The player plays single-player as a chosen faction starting with that
  faction's starter deck.
- **D3:** Beating solo unlocks a new card for that faction.
- **D4:** Beating solo as two factions unlocks the coalition starter deck for
  that pair, so coalition cards can be unlocked.
- **D5:** Starter decks must be balanced against each other in strength (a
  separate balance analysis document is being prepared; this document covers
  loop, structure, unlock graph, deck-construction rules, coalition rules,
  balance invariants, and integration).

---

## 2. Core loop (overview)

```text
                 +---------------------------------------------+
                 |  Solo Hub (local profile, gen-01)           |
                 +---------------------------------------------+
                        | pick a faction F (5 choices)
                        v
   Faction Track F: 5 solo encounters, each vs CPU (1v1)
   Uses F's Starter deck (tier_1 only) -> auto-updates with unlocks
                        |
                        | win encounter n (first clear)
                        v
   Unlock reward card F_card_(05+n)   (tier order, then card ID)
   [Proposed] milestone: F_doctrine_2 at step 3, F_leader_2 at step 5
                        |
                        | clear all 5 encounters for F  ("F cleared")
                        v
   When TWO factions A and B are both cleared:
        +--> Coalition deck unlock for pair {A,B} (both orderings)
        +--> Coalition Track for {A,B} becomes playable
                        |
                        | win coalition encounters with a pair deck
                        v
   Unlock pair coalition/dual cards (M4+ content: shared dual, then
   ordered A->B and B->A cards), which enter collection + recommended deck
```

Loop properties: no currency, no packs, no consumables, no duplicates, no loss
penalty, no roguelike run reset, no story branches. Every win is a permanent,
idempotent unlock stored in a local profile. The capital stays contested: solo
progress is a personal checklist of cleared encounters, not a canon outcome.

---

## 3. Formats and rules: what changes (and what does not)

**No engine rule changes are required.** Solo matches are normal seeded 1v1
matches using `HeuristicBot` over `PlayerView` and the existing validated action
protocol. Only **deck-construction validation** needs two new format
definitions; match rules (30 life, 5-card opening hand, no mulligan, first
player skips first draw, turn/combat/processing/Doctrine/Operation rules) stay
as in `data/formats/standard.json` and `GAME_RULES.md`.

### 3.1 Three formats (SP-P1) - **Proposed**

| Format id | Where used | Deck size | Copies | Allowed cards | Tier caps | Leader / Doctrine |
| --- | --- | --- | --- | --- | --- | --- |
| `standard` (existing) | Skirmish/Setup, multiplayer, M4+ coalition decks, late solo opponent presets | 40 | max 4/card | mono primary OR ordered coalition rules (primary ≥20, secondary ≤12, dual ≤8) | `tier_1` 20, `tier_2` 12, `tier_3` 8 | 1 primary Leader + 1 primary Doctrine |
| `solo_starter` (new) | The 5 faction starter decks; early faction-track encounters | 40 | max 8/card for `tier_1` | mono primary, `tier_1` cards only | `tier_1` 40 (the only allowed tier) | 1 primary Leader + 1 primary Doctrine (starter defaults) |
| `solo` (new) | Player/default decks in solo tracks after unlocks; auto-built deck | 40 | `tier_1` max 8/card; `tier_2`/`tier_3` max 4/card | mono primary (faction tracks) OR ordered coalition (coalition tracks); only cards unlocked in the profile may be used (checked by progression layer, not `DeckValidation`) | `tier_1` 40, `tier_2` 12, `tier_3` 8 | 1 primary Leader + 1 primary Doctrine from unlocked set |

Notes:

- **Why a new format:** Standard's `tier_1` shared cap is 20 and per-card max is
  4, so five `tier_1` cards cannot produce a 40-card Standard deck. Rather than
  breaking Standard, P-03/P-16 stay untouched for Standard and the starter
  exception lives in its own format definition (SP-P1). Formats are content
  (`data/formats/*.json`); all other rules stay identical.
- `solo_starter` and `solo` inherit `standard.json`'s `starting_life: 30`,
  `opening_hand: 5`, `mulligan: "none"`, `first_player_skips_first_draw: true`.
- `standard` remains the normative competitive/deckbuilding format. Solo formats
  are **not** legal in Skirmish/Setup/multiplayer (SP-Q12).
- Format-schema support needed (Proposed schema extension, implementation
  detail): optional `allowed_tiers` (list of tier ids) and per-format
  `tier_shared_copy_limits` / per-tier `max_copies` overrides. Current
  `DeckValidation._validate_cards` reads tier caps only from `tiers.json` and
  one `max_copies` from the format; `ContentDB.load_content` loads only
  `data/formats/standard.json` as `"format"`, so `ContentDB` needs a format
  registry/loader (`load_format(id)` / `"formats"` map) and `MatchSetup` needs to
  accept a format id/definition per player/match.
- New stable validation error codes (Proposed): `CARD_TIER_NOT_ALLOWED`,
  `CARD_NOT_UNLOCKED` (progression-layer check, not engine `DeckValidation`).
- `tools/validate_content.py`, `tools/tests/`, `tests/unit/core/content_pipeline_test.gd`,
  `alpha_content_test.gd`, and `tools/build_site_cards.py` reference starter
  decks and Standard assumptions; they will need updating when formats and
  starter files change (Phase 1 below).

---

## 4. Starter deck composition rules (D1)

### 4.1 Rules (SP-P2) - **Proposed**

1. One starter deck per faction, stored at `data/decks/<faction>_starter.json`
   (same paths as today): 40 cards, mono-faction, **only `tier_1` cards of that
   faction**.
2. Each faction has exactly five `tier_1` cards (`*_card_01`..`*_card_05`),
   so the starter deck is **8 copies of each of those five cards** (5 × 8 = 40).
   This is the unique 40-card list using all `tier_1` cards at equal copies with
   max 8. It mirrors today's "4 copies of each faction card" rule one tier down.
3. Leader and Doctrine: the starter Leader is `<faction>_leader_1` and the
   starter Doctrine is `<faction>_doctrine_1`, matching the current
   `data/decks/*_starter.json` files. They are part of the starter preset and
   are legal for the faction (`DeckValidation` already enforces faction match).
4. Type mix implied by current content (same for every faction): each starter
   has 16 Units (2 cards × 8), 8 Infrastructure (1 × 8), 16 Operations (2 × 8),
   0 Directives (Directives are all `tier_2`/`tier_3`).
5. Starter decks are validated under the new `solo_starter` format, not
   `standard`. The old 4×10 lists move to `data/decks/<faction>_standard.json`
   and remain legal under `standard` (used as late-ladder opponent presets and
   as the auto-deck result after a faction track is cleared, §5.4).
6. Balance requirement (D5): all five starter decks use the identical recipe
   (same size, tier, copy, type curve, Leader/Doctrine slot); any deviation is a
   designer-visible exception. Balance targets in §10.

### 4.2 Concrete starter lists (current content)

`data/decks/industry_starter.json` - "Forge Starter" - Leader `ind_leader_1`
(Foreman Halden), Doctrine `ind_doctrine_1` (Assembly Line):

- 8 × `ind_card_01` Foundry Apprentice (`tier_1` Unit, Overclock 1)
- 8 × `ind_card_02` Assembly Worker (`tier_1` Unit)
- 8 × `ind_card_03` Fabrication Yard (`tier_1` Infrastructure, Retrofit 1)
- 8 × `ind_card_04` Automated Turret (`tier_1` Operation)
- 8 × `ind_card_05` Spare Parts (`tier_1` Operation)

`data/decks/military_starter.json` - "Vanguard Starter" - Leader `mil_leader_1`
(Marshal Vance), Doctrine `mil_doctrine_1` (Combined Arms Command):

- 8 × `mil_card_01` Vanguard Scout
- 8 × `mil_card_02` Formation Drummer
- 8 × `mil_card_03` Forward Command Post
- 8 × `mil_card_04` Ambush Volley
- 8 × `mil_card_05` Counterattack

`data/decks/commerce_starter.json` - "Ledger Starter" - Leader `com_leader_1`
(Chief Factor Marlow), Doctrine `com_doctrine_1` (Open Ledger):

- 8 × `com_card_01` Street Peddler
- 8 × `com_card_02` Factor
- 8 × `com_card_03` Merchant Guild
- 8 × `com_card_04` Fine Print
- 8 × `com_card_05` Liquidation

`data/decks/government_starter.json` - "Charter Starter" - Leader
`gov_leader_1` (High Magistrate), Doctrine `gov_doctrine_1` (Civic
Administration):

- 8 × `gov_card_01` Tax Collector
- 8 × `gov_card_02` Clerk of Edicts
- 8 × `gov_card_03` Public Works
- 8 × `gov_card_04` Curfew
- 8 × `gov_card_05` Audit

`data/decks/underworld_starter.json` - "Shadow Starter" - Leader
`und_leader_1` (The Spymaster), Doctrine `und_doctrine_1` (Black Market):

- 8 × `und_card_01` Cutpurse
- 8 × `und_card_02` Gutter Guide
- 8 × `und_card_03` Smuggler's Den
- 8 × `und_card_04` Night Raid
- 8 × `und_card_05` Street Tax

> **Implementation note (I-50):** the implemented Underworld starter currently
> uses **The Crime Lord (`und_leader_2`)** with Black Market (`und_doctrine_1`)
> instead of Spymaster above, as the Proposed SD-U4 balance exception pending
> designer sign-off. The other four starters use their `_leader_1` and
> `_doctrine_1` exactly as listed.

All ten cards `*_card_01`..`*_card_05` per faction are `tier_1` (`data/generations/gen-01/cards/{industry,military,commerce,government,underworld}.json`).
Card names are current alpha names; IDs and tiers are the contract.

### 4.3 Alternatives considered (for SP-Q1)

- **Alt A (recommended, above):** 40-card starter, 8 copies of 5 `tier_1`
  cards under a `solo_starter` format. Preserves the established 40-card deck
  size and the current 50-card pool unchanged.
- **Alt B:** 20-card starter (4 copies × 5 `tier_1` cards) under Standard caps.
  Rejected in recommendation because 40-card decks are established (P-03) and a
  20-card deck loses to empty-deck elimination quickly; would require a
  different deck size only for starters anyway.
- **Alt C:** Expand `tier_1` to 10 cards per faction (e.g., re-tier content so a
  4×10 Standard deck is all `tier_1`). Rejected for now because it changes the
  50-card tier distribution and cost model (I-45/I-47, U-13) and the designer
  asked for starters using the existing lowest tier.

---

## 5. Solo mode: what "beating solo" means (D2, D3)

### 5.1 Faction Track structure (SP-P3) - **Proposed**

- Solo mode is per-faction: **Faction Track F** has **5 sequential encounters**
  (`solo_<faction>_01` .. `solo_<faction>_05`), one for each locked card of that
  faction (`*_card_06`..`*_card_10`).
- Encounter n+1 unlocks when encounter n is won; the first encounter is always
  available for every faction from a fresh profile. Completed encounters stay
  replayable (no additional reward) for practice.
- **"Beating solo as faction F"** = clearing all 5 encounters of F's track
  (`faction_cleared:F`). This is the condition used for coalition unlocks (D4).
- Each first win of `solo_<F>_0n` grants exactly one new card reward
  (SP-P4): `F_card_(05+n)`, i.e. encounter 01 → `_06`, 02 → `_07`, 03 → `_08`,
  04 → `_09`, 05 → `_10`. This ordering follows the established tier ranks
  (`tiers.json`: `tier_2` rank 2, `tier_3` rank 3) and then numeric card ID:
  `tier_2` cards `_06` (Unit), `_07` (Infrastructure), `_08` (Directive), then
  `tier_3` cards `_09` (Unit), `_10` (Directive).
- Loss, draw, or concede: no profile change, no penalty, immediate retry
  allowed. No consumables or lives.
- Beat condition (Proposed, implementation-level): the human seat (seat 0) is
  the winner according to the engine's game-over result (`winner`/elimination),
  read from the public match result. Surrender/concede is a loss.
- Optional milestone rewards (SP-P5, **Proposed**, see SP-Q4):
  `solo_<F>_03` additionally unlocks alternate Doctrine `<F>_doctrine_2`;
  `solo_<F>_05` additionally unlocks alternate Leader `<F>_leader_2`. This
  makes all 10 Leaders and 10 Doctrines obtainable in solo play and gives the
  player new build-arounds mid/late track.

### 5.2 Opponent structure and difficulty ladder (SP-P6) - **Proposed**

All faction-track matches are ordinary 1v1 Solo-format matches: human seat 0,
CPU seat 1 via `HeuristicBot` (existing M3 AI), first player chosen by
`MatchSetup` `random_first_player` using the seeded setup RNG, seed visible to
the player for reproducibility. Difficulty escalates via **declared data
knobs** (opponent deck preset, Leader/Doctrine, and in M5 optional bot tier),
never via hidden seed/rigging.

Factions form the ring `industry -> military -> commerce -> government ->
underworld -> industry` (the `generation.json` order). For faction F at ring
index i, step k (1..4) faces the faction at i+k (mod 5); step 5 is a mirror
"Charter Rival". Ladder recipe:

| Step | Encounter node | Opponent faction | Opponent deck | Opponent Leader / Doctrine | Bot (M3 baseline) | Reward on first win |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `solo_<F>_01` | ring +1 | Starter (solo_starter, tier_1 only) | `_leader_1` / `_doctrine_1` | `HeuristicBot` | `F_card_06` (`tier_2` Unit) |
| 2 | `solo_<F>_02` | ring +2 | Starter (solo_starter) | `_leader_2` / `_doctrine_1` (previews alt Leader) | `HeuristicBot` | `F_card_07` (`tier_2` Infrastructure) |
| 3 | `solo_<F>_03` | ring +3 | Standard faction deck (standard, 4× all 10) | `_leader_1` / `_doctrine_1` | `HeuristicBot` | `F_card_08` (`tier_2` Directive); [milestone: `F_doctrine_2`] |
| 4 | `solo_<F>_04` | ring +4 | Standard faction deck (standard) | `_leader_2` / `_doctrine_2` | `HeuristicBot` | `F_card_09` (`tier_3` Unit) |
| 5 | `solo_<F>_05` | mirror F ("Charter Rival") | Standard faction deck (standard) | `F_leader_2` / `F_doctrine_2` | `HeuristicBot`; optional stronger M5 tier when available | `F_card_10` (`tier_3` Directive); [milestone: `F_leader_2`] |

Opponent assignment per faction:

| Player faction | Step 1 | Step 2 | Step 3 | Step 4 | Step 5 (mirror) |
| --- | --- | --- | --- | --- | --- |
| `industry` | `military` | `commerce` | `government` | `underworld` | `industry` |
| `military` | `commerce` | `government` | `underworld` | `industry` | `military` |
| `commerce` | `government` | `underworld` | `industry` | `military` | `commerce` |
| `government` | `underworld` | `industry` | `military` | `commerce` | `government` |
| `underworld` | `industry` | `military` | `commerce` | `government` | `underworld` |

Notes:

- The CPU opponent is **not** restricted by the player's collection; using
  `_leader_2`/`_doctrine_2` or `*_standard.json` lists on the ladder is allowed
  and previews future unlocks.
- The ladder above assumes the current 50-card pool and the existing single
  heuristic bot. When M5 adds bot tiers (`P-13`, `U-09`) each node may also
  specify a bot tier in progression data; base difficulty remains deck-driven
  so the ladder works today.
- Standard opponent presets are the existing legal 40-card lists (4 copies of
  each of the faction's 10 cards: 20 `tier_1` + 12 `tier_2` + 8 `tier_3`).
- A per-encounter data record (opponent faction, leader, doctrine, deck preset,
  format, bot policy) keeps the ladder tunable without code changes.

### 5.3 Player deck during a faction track (SP-P7) - **Proposed**

The player starts with the tier_1-only starter deck. To make each newly unlocked
card actually playable in solo before the track is complete, solo matches use
the relaxed `solo` format and a deterministic **auto-deck** (no deckbuilder UI is
required until M7):

- Auto-deck for faction F at k unlocked cards (`k = 0..5`): include **4 copies
  of every unlocked non-`tier_1` card** of F (in unlock order), then fill the
  remaining `40 - 4k` cards with `tier_1` cards of F in card-ID order, using 8
  copies of a card while slots remain (then 4 for the remainder).

| Unlocked non-tier_1 cards k | Non-tier_1 copies | `tier_1` copies (max 8/card) | Tier totals (`tier_1`/`tier_2`/`tier_3`) | Format |
| --- | --- | --- | --- | --- |
| 0 | 0 | 8+8+8+8+8 = 40 | 40 / 0 / 0 | = starter (`solo_starter`) |
| 1 | 4 | 36 (8+8+8+8+4) | 36 / 4 / 0 | `solo` |
| 2 | 8 | 32 (8+8+8+4+4) | 32 / 8 / 0 | `solo` |
| 3 | 12 | 28 (8+8+4+4+4) | 28 / 12 / 0 | `solo` |
| 4 | 16 | 24 (8+4+4+4+4) | 24 / 12 / 4 | `solo` |
| 5 | 20 | 20 (4+4+4+4+4) | 20 / 12 / 8 | = Standard 4×10 deck (`standard` too) |

The sequence is always 40 cards, for `k ≥ 1` satisfies `tier_2` ≤ 12 and
`tier_3` ≤ 8 caps and max 4 copies for non-`tier_1`, and converges exactly to the
existing 4×10 Standard faction deck at k = 5. At k = 0–4 the only relaxation is
`tier_1` (shared cap 40, per-card max 8), which is why `solo` needs the tier
override in §3.1. Leader/Doctrine for the auto-deck: starter `_leader_1` /
`_doctrine_1` until `_2` versions unlock (then default to the `_2` pair, with
optional selection once UI allows). If the player wants a custom deck, M7
deckbuilding can offer any unlocked-card deck legal under `solo`; the auto-deck
remains the no-deckbuilder default. (See SP-Q6.)

### 5.4 After the track: what the unlocks are for

- Faction cards unlocked in the track are available for custom `solo` decks,
  Standard/Skirmish decks (once the full 10-card Standard deck is buildable at
  track completion), and as inputs to coalition starter decks once they exist.
- At track completion the player has the exact card set (all 10 faction cards)
  and both Leader/Doctrine options (if SP-P5 adopted) needed for a complete
  Standard faction deck.

---

## 6. Per-faction unlock track (concrete) (D3)

Encounter IDs are `solo_<faction>_01`..`solo_<faction>_05`; rewards are the
card IDs below in this exact deterministic order (tier rank, then card ID):

| Faction (starter = `_01`..`_05`) | Step 1 → `_06` (`tier_2` Unit) | Step 2 → `_07` (`tier_2` Infrastructure) | Step 3 → `_08` (`tier_2` Directive) | Step 4 → `_09` (`tier_3` Unit) | Step 5 → `_10` (`tier_3` Directive) |
| --- | --- | --- | --- | --- | --- |
| `industry` | `ind_card_06` Smelter Automaton | `ind_card_07` Power Foundry | `ind_card_08` Rolling Overtime | `ind_card_09` Siege Engine | `ind_card_10` Mass Production |
| `military` | `mil_card_06` Assault Sergeant | `mil_card_07` Mortar Battery | `mil_card_08` Tactical Strike | `mil_card_09` Siege Breaker | `mil_card_10` Coordinated Push |
| `commerce` | `com_card_06` Contract Enforcer | `com_card_07` Investment Fund | `com_card_08` Hostile Takeover | `com_card_09` Commission Agent | `com_card_10` Leveraged Buyout |
| `government` | `gov_card_06` Magistrate | `gov_card_07` Tax Office | `gov_card_08` Regulatory Writ | `gov_card_09` High Bailiff | `gov_card_10` State of Emergency |
| `underworld` | `und_card_06` Black Market Dealer | `und_card_07` Informant Ring | `und_card_08` Shakedown | `und_card_09` Assassin | `und_card_10` Extortion |

Per-faction optional milestones (SP-P5, Proposed; SP-Q4):

- After Step 3: unlock `<faction>_doctrine_2` (`ind_doctrine_2` Industrial
  Consolidation; `mil_doctrine_2` Fire Superiority; `com_doctrine_2` Venture
  Capital; `gov_doctrine_2` Civil Defense; `und_doctrine_2` Assassin's Guild).
- After Step 5: unlock `<faction>_leader_2` (`ind_leader_2` Artificer Prime;
  `mil_leader_2` Captain of the Vanguard; `com_leader_2` Trade Magnate;
  `gov_leader_2` Chancellor of Works; `und_leader_2` The Crime Lord).

Completion invariants after all five faction tracks are cleared: all 50 current
cards unlocked (25 `tier_1` in starters + 25 track cards), all 10 Leaders and
all 10 Doctrines unlocked (with SP-P5), and all 10 coalition decks unlocked
(§7). The unlock track is data-driven; if M4 expands the pool (P-11/U-04), new
faction cards append to the track sorted by `(tier rank, card id)` and the track
length equals the number of locked cards.

---

## 7. Coalition unlock: starter deck construction and coalition cards (D4)

### 7.1 Unlock condition and ordering representation (SP-P8) - **Proposed**

- There are `C(5,2) = 10` unordered pairs of factions. Canonical pair keys use
  the `factions.json` order: `industry_military`, `industry_commerce`,
  `industry_government`, `industry_underworld`, `military_commerce`,
  `military_government`, `military_underworld`, `commerce_government`,
  `commerce_underworld`, `government_underworld`.
- **Pair {A, B} unlocks** (event `pair_unlocked`) when both faction tracks are
  cleared (`faction_cleared:A` AND `faction_cleared:B`). No extra match is
  needed for the deck unlock itself; it triggers on the win that clears the
  second track.
- The unlock grants **both ordered presets** for the pair: A primary / B
  secondary and B primary / A secondary (20 ordered playable presets total from
  10 unlocks). This honors E-09 "order matters" and the 20 ordered pairings in
  `GAME_DESIGN.md` §6 without doubling the unlock grid. (SP-Q3 asks whether the
  designer prefers 10 pair nodes or 20 separately earned ordered presets.)
- Leader and Doctrine for any ordered coalition (P primary, S secondary) come
  from the **primary faction only** (E-09, `GAME_RULES.md` §2.1); the secondary
  faction's Leaders/Doctrines can never be selected. Default preset uses
  `P_leader_1` + `P_doctrine_1`; once unlocked, any unlocked primary-faction
  Leader/Doctrine (`P_leader_1`/`_2`, `P_doctrine_1`/`_2`) may be selected.
- Each ordered preset is a separate decklist file, e.g.
  `data/decks/coalitions/industry_military__industry_primary.json` and
  `...__military_primary.json` (exact naming an implementation choice).

### 7.2 Coalition starter deck construction using the current 50-card pool (SP-P9) - **Proposed**

All coalition starter decks must be legal under `standard` (`data/formats/standard.json`):
40 cards, max 4 copies/card, shared tier caps 20/12/8 (which sum to 40, so any
40-card Standard deck with no banned cards must hit all three caps exactly),
primary-only ≥ 20, secondary-only ≤ 12, dual-faction ≤ 8.

**Base coalition starter deck** for ordered pair (P primary, S secondary), using
only already-unlocked mono cards (both tracks cleared ⇒ all 10 cards of each
faction are unlocked):

| Slot | Cards | Copies | Count |
| --- | --- | --- | --- |
| Primary `tier_1` core | P's 5 `tier_1` cards (e.g. `ind_card_01`..`_05`), 4 copies each | 4 each | 20 (`tier_1`) |
| Secondary `tier_2` specialists | S's 3 `tier_2` cards (e.g. `mil_card_06`..`_08`), 4 copies each | 4 each | 12 (`tier_2`) |
| Primary `tier_3` elites | P's 2 `tier_3` cards (e.g. `ind_card_09`..`_10`), 4 copies each | 4 each | 8 (`tier_3`) |
| Dual-faction | 0 (none unlocked yet) | - | 0 |
| **Total** | | | **40** |

Checks: total 40; tier totals 20/12/8 (all caps met); primary-only 28 ≥ 20;
secondary-only 12 ≤ 12; dual 0 ≤ 8; copies 4 ≤ 4; Leader/Doctrine primary-only.
It is order-sensitive: swapping primary/secondary produces a different deck
(primary's Line + Elite shell with the other faction's Specialist tools),
consistent with `GAME_DESIGN.md` §6 ("Industry + Commerce" vs "Commerce +
Industry"). Example: Industry-primary/Military-secondary =
`ind_card_01..05` ×4 + `mil_card_06..08` ×4 + `ind_card_09..10` ×4, Leader
`ind_leader_1`, Doctrine `ind_doctrine_1`. Military-primary/Industry-secondary =
`mil_card_01..05` ×4 + `ind_card_06..08` ×4 + `mil_card_09..10` ×4, Leader
`mil_leader_1`, Doctrine `mil_doctrine_1`.

Notes:

- Secondary `tier_1`/`tier_3` and primary `tier_2` cards stay unlocked in the
  collection for custom decks; the base preset deliberately leaves them out to
  fit the secondary-only ≤ 12 and tier caps.
- No dual-faction or ordered-coalition cards exist in the current 50-card pool
  (they are M4 content; P-11 is Proposed, `docs/CARD_SYSTEM.md` §4). The base
  deck is therefore dual-free, which also honors "dual-faction cards are
  optional, not mandatory" (E-09).
- In solo play the coalition deck uses the `solo` format (or `standard`; the
  base list is Standard-legal either way).

### 7.3 Coalition cards: how they enter the pool and get unlocked (SP-P10) - **Proposed (depends on M4 content, P-11/U-04)**

Under the current **Proposed** P-11 shape, each unordered pair gets 1 shared
dual-faction card and each ordered pairing gets 1 ordered-coalition card:
10 pairs × (1 shared dual + 2 ordered) = 30 dual-faction cards total
(P-11's ~10 shared duals + 20 ordered coalition cards). Proposal:

1. Content adds dual-faction cards with `factions: [A, B]`; ordered cards must
   match the coalition ordering (`[P, S]`), shared duals work in either
   ordering (and in neither mono deck). Every card still has a `tier`
   (P-16 all-card tiering).
2. Unlocking a pair opens a **Coalition Track** for that pair:
   - `coal_<pair>_01` (shared dual): playable with **either** ordering;
     reward = the pair's shared dual-faction card (if content defines one).
   - `coal_<pair>_02` (ordered A→B): must be played with primary A / secondary
     B; reward = the ordered coalition card for `[A, B]`.
   - `coal_<pair>_03` (ordered B→A): must be played with primary B / secondary
     A; reward = the ordered coalition card for `[B, A]`.
   Encounters are sequential within the coalition track (or at minimum gated on
   the pair unlock; see SP-Q5). If content defines a different number of
   coalition cards for a pair, the track is generated from the unlock graph:
   sort that pair's coalition cards by `(tier rank, card id)`; shared duals
   come before ordered cards; each ordered card's encounter requires its
   ordering. (Note: the "shared dual first, then ordered" order deviates from
   pure tier sorting across all cards; it is proposed so the first reward works
   in both orderings.)
3. Opponent presets for coalition track encounters: CPU coalition decks built
   from other unlocked-order pairings / mono Standard decks (chosen in content
   data; tuned in M5). Both seats use the same seeded 1v1 engine rules; no
   2v2/team rules are needed for solo mode.
4. **Recommended coalition deck as cards unlock:** once dual cards exist, the
   "upgraded" coalition preset for ordering (P, S) includes up to 4 copies of
   each unlocked dual card legal for that ordering (shared dual + ordered P→S;
   max 8 dual total), then fills the rest with mono P/S cards so that size 40,
   tier caps 20/12/8, primary-only ≥ 20, secondary-only ≤ 12, and dual ≤ 8
   all hold. Implementation: a deterministic greedy builder (prefer unlocked
   duals, then primary-only, then secondary-only; tie-break by tier rank then
   card id, preferring primary) with every generated list run through
   `DeckValidation`; exact lists authored only if the builder proves unstable.
   Expected end state under P-11 for one ordering: 2 usable dual cards (shared
   + ordered) × 4 = 8 dual, 20 primary-only, 12 secondary-only.
5. Dual-faction cards never enter mono faction starter decks or mono auto-decks;
   they appear only in matching coalition decks. Leader/Doctrine remain
   primary-only always.

If the designer chooses not to add dual-faction cards until later, §7.1-7.2
still work today with the current 50-card pool; §7.3 activates when M4 content
lands.

---

## 8. Unlock graph summary (data model)

Authoring location (Proposed): `data/generations/gen-01/progression/solo.json`
(per-generation content), validated by a new `data/schemas/progression.schema.json`
and `tools/validate_content.py` (Phase 1). Profile stores only which encounter
nodes were won; unlocks are derived by pure functions from the graph + beaten
node set. Sketch (illustrative, not final schema):

```json
{
  "schema_version": 1,
  "generation": "gen-01",
  "starter_format": "solo_starter",
  "solo_format": "solo",
  "faction_tracks": [
    {
      "faction": "industry",
      "starter_deck": "data/decks/industry_starter.json",
      "nodes": [
        {
          "id": "solo_industry_01",
          "opponent": {"faction": "military", "leader": "mil_leader_1", "doctrine": "mil_doctrine_1",
                        "deck": "data/decks/military_starter.json", "format": "solo_starter", "bot": "heuristic"},
          "rewards": [{"type": "card", "id": "ind_card_06"}]
        }
      ]
    }
  ],
  "coalition_decks": [
    {
      "id": "pair_industry_military",
      "requires_factions_cleared": ["industry", "military"],
      "orderings": [
        {"primary": "industry", "secondary": "military",
         "base_deck": "data/decks/coalitions/industry_military__industry_primary.json"},
        {"primary": "military", "secondary": "industry",
         "base_deck": "data/decks/coalitions/military_industry__military_primary.json"}
      ]
    }
  ],
  "coalition_tracks": []
}
```

Graph counts at current content:

| Unlock entity | Count | Source |
| --- | --- | --- |
| Faction track encounters | 25 (5 per faction) | authored progression data |
| Mono card rewards | 25 (`*_card_06`..`_10`, all non-`tier_1` cards) | derived from card `tier` |
| Starter card access (initial) | 25 (`*_card_01`..`_05`) | starter decks, not rewards |
| Alternate Doctrine unlocks (SP-P5) | 5 (`*_doctrine_2` at step 3) | authored milestone |
| Alternate Leader unlocks (SP-P5) | 5 (`*_leader_2` at step 5) | authored milestone |
| Pair unlock nodes | 10 (auto-granted) | `C(5,2)` |
| Ordered coalition starter presets | 20 (2 per pair) | authored decks, Standard-legal |
| Coalition track encounters (future) | up to 30 (3 per pair) | M4 dual/ordered cards (P-11) |

Dependency rules: faction track nodes depend on the previous node in the same
track; pair unlock depends on all nodes in both faction tracks; coalition track
nodes depend on the pair unlock and order-specific nodes require their ordering.
No cycles; every reward is a leaf; rewards are granted at most once
(idempotent). Content validation must fail if a reward is unreferenced, assigned
twice, references an unknown/other-faction card, or if a track length does not
match the number of locked cards of that faction (and the same for coalition
cards per pair).

---

## 9. Unlock state and persistence requirements

### 9.1 Profile model (SP-P11) - **Proposed**

- **Single local profile per installation**: `user://solo_profile.json` (Godot
  user data directory), JSON, UTF-8, versioned `"version": 1`, generation
  `"gen-01"`. No server, no account, no cloud sync, no network calls.
- **Authoritative data = won encounter node IDs** (a set). Everything else
  (cards unlocked, Leaders/Doctrines unlocked, factions cleared, pairs unlocked,
  coalition decks available, next available encounters) is **derived** from
  `completed_encounters` + the progression graph by pure functions. Rewards are
  not duplicated in the file (prevents drift); store optional derived cache only
  if needed for UI and never trust it over derivation.
- Minimal fields: `version`, `generation`, `completed_encounters` (sorted
  array/set of node IDs), optional `settings` (e.g., last selected faction),
  optional `stats` (attempts/wins; non-rules, cosmetic), optional
  `unseen_rewards` (UI toast queue only). No timestamps are used by unlock
  rules.
- **Result update API (pure/deterministic):**
  `record_result(profile, encounter_id, human_won) -> {profile, unlock_events}`.
  - `human_won == false` → unchanged profile, empty events.
  - First win of a valid, currently available encounter → add node ID; derive
    newly granted rewards in deterministic graph order (e.g., card, milestone,
    pair unlock) and return ordered unlock events for the UI.
  - Repeat win → unchanged profile, empty events (no farming).
  - Unknown/not-yet-available encounter → rejected, no mutation (stable error
    code, e.g., `ENCOUNTER_LOCKED` / `UNKNOWN_ENCOUNTER`).
- **Idempotence/monotonicity:** unlocks only increase; no reward can be lost by
  replay or by reordering results; applying the same result twice is a no-op.

### 9.2 Persistence robustness (Implementation choice with required behavior)

- Atomic write: serialize to a temp file then replace/rename the target; keep
  previous file as `.bak` so an interrupted write does not corrupt progress.
- Load behavior: missing file → fresh empty profile (valid state, all 5 starter
  tracks available). Parse/validation failure → try `.bak`; if both fail, start
  fresh with a visible non-blocking notice; never crash and never silently
  overwrite a valid backup.
- Forward compatibility: unknown `completed_encounters` IDs are preserved
  (ignored for derivation) so an older build does not delete newer progress;
  unknown fields ignored; version bump uses a migration function. If content
  later changes a node's rewards, completed nodes automatically derive the new
  rewards (nodes are the source of truth, not reward IDs).
- Explicit "Reset Solo Progress" action with confirmation (deletes/archives
  profile). No multiple profiles in the first pass (SP-Q9).
- Where it may write: profile I/O lives in the UI/meta layer (e.g.
  `src/progression/profile_store.gd`), never in `src/core/`. Unit tests use an
  in-memory/temporary path, never the real `user://` profile.

### 9.3 Determinism, hidden information, and boundaries

- **Engine untouched:** progression state is not part of `GameState`, match
  seed derivation, hash, replay, or `PlayerView`. `src/core/` must not import
  `src/progression/` or profile code; add/extend an architecture test like
  `tests/unit/architecture/core_boundary_test.gd`.
- **No hidden-info or AI impact:** the CPU opponent is configured only with its
  public preset (faction/Leader/Doctrine/deck/bot). The AI still receives only
  `PlayerView` + legal actions. Unlock state never changes shuffle/RNG, life,
  resources, or legal actions.
- **Deterministic matches:** each solo encounter is a normal deterministic match
  (seed + actions → same result). Seed handling: the Solo hub generates a
  visible match seed per attempt (or accepts a typed seed; generation provenance
  is a non-rules UI choice) and passes it plus `random_first_player: true`
  through `MatchSetup`; "Replay same seed" from the existing game-over overlay
  still works. Unlock application is deterministic given (profile, encounter,
  result).
- **Result reading:** the UI reads only the public game-over result fields
  (winner seat / match ended); it never inspects hidden zones or mutates engine
  state. Only seat 0 (human) wins count.
- **Rules exist once:** solo mode adds no combat/turn/resource rules; it only
  selects an opponent config, a deck preset, and a format, and calls the same
  `MatchSetup`/engine/HeuristicBot path as Skirmish.

---

## 10. Balance invariants (D5)

The separate starter-balance analysis (`docs/starter-deck-balance-analysis.md`) owns measurements and tuning
targets; this section defines the invariants this design depends on.

### 10.1 Structural invariants (content/validation tests, must always hold)

1. **Symmetric starter recipe:** every faction starter has 40 cards, mono
   faction, `tier_1` only, 5 distinct cards × 8 copies, identical type curve
   (2 Units, 1 Infrastructure, 0 Directives, 2 Operations per faction in
   current content), 1 primary Leader + 1 primary Doctrine; no per-faction
   exceptions without designer sign-off recorded in DECISIONS.
2. **Starter defaults:** `<faction>_leader_1` + `<faction>_doctrine_1` in every
   starter; both exist, belong to the faction, and are legal under
   `solo_starter`.
3. **Format legality:** every authored deck (5 starters under `solo_starter`,
   5 Standard faction decks and 20 base coalition decks under `standard`) passes
   `DeckValidation` with its declared format in content tests.
4. **Auto-deck legality:** for every faction and every reachable k = 0..5
   (and for every interleaving of multiple factions' progress), the generated
   `solo` auto-deck is 40 cards and legal under `solo`; at k = 5 it equals the
   Standard 4×10 faction deck list and is Standard-legal.
5. **Coalition preset legality:** both orderings of every pair exist, are
   Standard-legal (28 primary-only / 12 secondary-only / 0 dual, tiers
   20/12/8), and use only primary-faction Leader/Doctrine.
6. **Unlock graph integrity:** every non-`tier_1` card is a reward exactly once;
   every `tier_1` card is in its faction starter only; every reward's
   faction/ordering matches its content card (dual cards only in matching pair
   coalition tracks); every card/Leader/Doctrine/tier/faction reference
   resolves; every reward is reachable; starter decks contain no reward-only
   card; graph is acyclic and every encounter node's preset is legal.
7. **Profile invariants:** update is pure and idempotent; losses/draws/concedes
   change nothing; completed encounters never decrease; derived unlocks are
   deterministic functions of the node set; a fresh profile yields exactly the
   5 faction starter tracks and no coalition decks.
8. **Boundary invariants:** no `src/core/` import of progression; no engine
   state/hash/replay change from profile presence; `standard` format limits
   (`data/formats/standard.json`, tier caps in `tiers.json`) unchanged.

### 10.2 Empirical balance invariants (Proposed; thresholds calibrated with the starter analysis + M5)

1. **Starter-vs-starter round robin** (all 5 starters in `solo_starter` with
   default Leaders/Doctrines, seeded `HeuristicBot` both seats, both first-player
   assignments, fixed seed bank; reusable harness in `tools/`):
   - aggregate faction starter win rates within **45-55%** (P-12 band, provisional);
   - no starter matchup outside **35-65%** (P-12, provisional);
   - first-player win rate **48-55%** (P-12, provisional).
   These mirror the existing release guardrails; final starter-specific margins
   and minimum game counts come from the separate analysis document.
2. **Solo ladder winnability:** each faction-track step is beatable with the
   player auto-deck state available at that step (k = n-1 unlocks) and the step's
   opponent preset. Check via seeded heuristic-vs-heuristic simulations (sanity
   band, e.g., player deck win share not collapsing below the lower guardrail on
   any step) and human playtest notes; numbers finalized in the analysis doc.
3. **Escalation sanity:** step 3-5 opponent Standard presets should be
   measurably stronger than step 1-2 Starter presets against the same reference
   deck; first clear rates should trend down across steps (reported, not
   necessarily hard-gated at first).
4. **Coalition balance (when M4 content lands):** all 20 ordered coalition
   presets in the Standard round-robin matrix; each ordered pairing viable in
   its pair; order reversal (A→B vs B→A) produces measurably different play
   (deck list/win-rate/telemetry) without one ordering being degenerate.
5. **Coverage:** every card, Leader, and Doctrine remains exercised by scenario
   probe/tests and is reachable in solo; starter balance changes trigger a
   re-run of the starter round robin and ladder simulation; no starter deck may
   be balanced by hidden difficulty rigging.
6. **Pacing:** starter and ladder matches should end in a reasonable turn count
   (compare existing 1v1 average ~11.5 turns in the 2026-12-27 quick snapshot;
   report, do not hard-gate until the analysis sets a band).

---

## 11. UX / flow outline

Current UI starts at the full-screen Match Setup overlay (`src/ui/boot.gd`,
`setup_screen.gd`) and plays one human vs heuristic CPU 1v1 match with a
game-over overlay ("New Match..." / "Replay Same Seed"). Proposed additions are
UI-only and keep the Arena match screen and rules-free boundaries intact.

1. **Entry / mode select.** Boot opens a small main menu or Solo tab:
   `Solo Progression` vs existing `Skirmish (Match Setup)`. Existing playtest
   path remains reachable; no progression state is required for Skirmish.
2. **Solo Hub.**
   - Top: five faction cards (`Industry`, `Military`, `Commerce`, `Government`,
     `Underworld`), each showing faction emblem/color, starter Leader/Doctrine
     names, starter deck summary ("40 cards · tier_1 only"), track progress
     `n/5`, and next reward preview (card name/tier/type, or "Cleared").
   - Selecting a faction opens its **Faction Track**: 5 encounter nodes in
     order with lock/available/cleared state, opponent faction + Leader/Doctrine
     + deck badge ("Starter" / "Standard" / "Rival"), reward card preview
     (reuse card widget faces), and buttons: available node → **Play
     Encounter**; cleared node → **Replay (no reward)**; locked node → tooltip
     "Win encounter N first".
   - Default player deck shown for the next encounter: auto-deck from §5.3 with
     Leader/Doctrine defaults; once unlocked, a selector for unlocked
     Leader/Doctrine (`_1`/`_2`) [and custom deck hooks at M7].
   - **Coalition section**: 10 pair tiles in a grid; locked tiles show
     "Clear <A> and <B> tracks" with per-faction progress; unlocked tiles show
     "Coalition unlocked" and two ordering buttons (`A leads · A primary / B
     secondary` and `B leads · B primary / A secondary`), the base deck preview
     (primary Leader/Doctrine), and the Coalition Track nodes (if coalition
     cards exist in content; otherwise a note that coalition-card challenges
     arrive with M4 coalition content). If pair deck is unlocked but coalition
     track is empty, allow playing the pair preset in a **Skirmish vs CPU** or
     **Free Solo** match.
   - Collection button/panel: per-faction earned cards/Leaders/Doctrines,
     coalition cards; "Reset Solo Progress" behind confirmation; profile
     save status indicator.
3. **Encounter start.** Clicking Play builds the match config directly
   (bypassing the full setup screen): human seat 0 with the chosen faction/pair
   deck, Leader/Doctrine, `solo`/`solo_starter` format; CPU seat 1 with the
   encounter's preset; seed shown and editable in an "Advanced" field;
   `random_first_player: true`. Start via `MatchSetup`/engine exactly like
   today.
4. **Match.** Unchanged Arena UI (`src/ui/boot.gd`, `arena_view.gd`, etc.).
   Optional header label: "Solo · Industry Track · Encounter 2/5".
5. **Result.**
   - Victory: call progression `record_result(profile, node_id, true)`; save
     profile atomically; game-over overlay lists unlocks in order with card
     faces ("New card unlocked: `ind_card_06` Smelter Automaton"; milestone
     "New Doctrine unlocked: ..."; pair "Coalition starter decks unlocked:
     Industry + Military"). Buttons: **Next Encounter** (if any) / **Back to
     Solo Hub** / **Replay Same Seed**.
   - Defeat/draw/concede: "No unlocks this attempt"; buttons **Retry** (new
     seed) / **Back to Solo Hub**.
   - Replayed cleared encounter: victory shows "Already cleared - no new
     reward" (no profile event spam).
6. **Profile not needed for Skirmish.** Existing Match Setup, headless CLI, and
   simulation flows continue to work without creating/reading a profile.

Minimal first UI slice (Phase 3): one Solo hub screen + result toast + boot
routing; no collection browser, no deck editor; auto-deck and default
Leader/Doctrine only.

---

## 12. Integration map: existing touchpoints and proposed new pieces

Existing code/content this design integrates with (read-only reference; **no
changes made**):

| Area | Existing files / symbols | Integration need (future) |
| --- | --- | --- |
| Formats | `data/formats/standard.json`, `data/schemas/format.schema.json` | Add `solo_starter.json`, `solo.json`; optional schema fields for `allowed_tiers` + per-format tier cap/copy overrides |
| Deck validation | `src/core/deck_validation.gd` (`validate_deck`, `_validate_cards`; reads tier caps from `tiers.json` only) | Format-aware tier allowlist/cap overrides; stable codes (`CARD_TIER_NOT_ALLOWED`); keep `standard` behavior byte-identical |
| Content loading | `src/content/content_db.gd` (`load_content` loads only `standard.json` into `"format"`; `load_starter_deck(faction)`) | Load multiple formats / `load_format(id)`; load progression data; starter paths |
| Match setup | `src/content/match_setup.gd` (`build_player`, `build_match_config`; overrides `leader`/`doctrine`/`secondary_faction`) | Accept per-match format id/def; keep existing behavior default |
| Starter/std decks | `data/decks/<faction>_starter.json` (currently 4×10 Standard) | Rebuild as tier_1-only 8×5 under `solo_starter`; move current lists to `<faction>_standard.json`; add 20 coalition base decks in `data/decks/coalitions/` (Phase 4) |
| Content | `data/generations/gen-01/cards/*.json`, `leaders.json`, `doctrines.json`, `tiers.json`, `factions.json`, `keywords.json` | No rules changes needed; M4 adds dual/coalition cards + M5 balance; progression references them by ID |
| Validation tooling | `tools/validate_content.py`, `tools/tests/test_validate_content.py`, `tools/card_cost.py --check`, `tools/build_site_cards.py` | Validate formats/progression graph/decks/deck-builder output; update starter expectations; optional site solo-track section |
| Engine | `src/core/engine.gd`, `legal_actions.gd`, `player_view.gd`, `src/ai/heuristic_bot.gd` | **No changes required.** Only used through `MatchSetup` + existing action/result path |
| Balance/sim | `src/sim/`, `tools/balance_report.py`, `tools/balance_gate.py`, `data/sim/release-requirements.json` | Add starter round-robin + solo ladder analysis tooling (§10); M5 bot tiers optionally consumed by ladder data |
| UI | `src/ui/boot.gd` (setup overlay, game-over overlay, engine lifecycle), `setup_screen.gd`, `setup_view.gd`, `arena_view.gd`, `card_widget.gd` | Solo hub screen, menu routing, encounter launcher, result hook + unlock presentation; UI helper unit tests under `tests/unit/ui/` |
| Tests | `tests/unit/core/content_pipeline_test.gd`, `alpha_content_test.gd`, `tests/unit/architecture/core_boundary_test.gd`, `tests/unit/ui/*_test.gd` | Update starter assertions; add progression tests + boundary test |

Proposed new pieces (all **not created**):

- `data/formats/solo_starter.json`, `data/formats/solo.json`
- `data/generations/gen-01/progression/solo.json` + `data/schemas/progression.schema.json`
- `data/decks/<faction>_starter.json` (rebuilt tier_1) and `<faction>_standard.json` (current 4×10)
- `data/decks/coalitions/*.json` (20 ordered base decks, Phase 4 or Phase 1 skeleton)
- `src/progression/` (e.g., `unlock_graph.gd`, `progression_rules.gd`, `profile_store.gd`, `solo_deck_builder.gd`) - outside `src/core/`
- `src/ui/solo_hub.gd` (+ scene/helpers), boot wiring
- `tests/unit/progression/*_test.gd` (graph, profile, auto-deck, coalition deck builder, idempotence, persistence), validator tests, optional `tools/solo_balance.py` / sim mode

---

## 13. Phased implementation recommendation (NOT implemented)

This is **not implemented yet**. It is also not currently listed in
`IMPLEMENTATION_PLAN.md` work packages (M4 = factions/coalitions, M5 = AI and
balancing, M6 = multiplayer, M7 = deckbuilder/vertical slice); scheduling
requires designer acceptance and DECISIONS entries. Nothing here should jump
ahead of the current milestone gate (AGENTS.md). Suggested phases:

### Phase 0 - Design acceptance (now; no code)

- Designer reviews this document, resolves SP-Q1..SP-Q13 (or accepts the
  recommended defaults and labels them Proposed), and records the accepted
  requirements in `DECISIONS.md` (new P/U entries) and, if adopted, a short note
  in `GAME_RULES.md` §2 that solo formats are deck-construction formats only
  (no match-rule changes). Update `docs/rules-traceability.md` only if
  `DeckValidation` semantics change.

### Phase 1 - Content/format foundation (align with M4 content work; smallest reversible step)

- Add `solo_starter` and `solo` format definitions + format schema extension
  (`allowed_tiers`, per-format tier caps/per-tier copy limits).
- Extend `DeckValidation` + `ContentDB` + `MatchSetup` for selectable formats;
  tests for Standard unchanged + new format limits (`CARD_TIER_NOT_ALLOWED`,
  `TIER_COPY_LIMIT`, `TOO_MANY_COPIES`, `WRONG_DECK_SIZE`).
- Rebuild `data/decks/<faction>_starter.json` as tier_1-only 40-card lists; add
  `<faction>_standard.json` (existing 4×10 lists). Update `validate_content.py`,
  starter-related tests, and `tools/build_site_cards.py` expectations.
- Author progression data skeleton (`progression/solo.json` with 5 faction
  tracks + 10 pair unlock records + base coalition deck references) and
  progression schema/validator checks (references, coverage, legality).
- Deliverable: content validates; all starters/graph pass headless tests;
  engine rules untouched.

### Phase 2 - Headless progression core (M4/M5 window; pure, no UI)

- Implement `src/progression/`: unlock graph loader, pure `record_result`,
  derived queries (unlocked cards/leaders/doctrines, cleared factions, pair
  unlocks, available encounters), deterministic `solo` auto-deck builder,
  coalition base/upgraded deck builder, `ProfileStore` atomic local JSON with
  backup/migration.
- Deterministic headless tests (in-memory profiles, no real `user://`):
  unlock ordering, idempotence, loss/draw no-op, locked rejection, persistence
  round-trip/corruption fallback, auto-deck legality across all progress
  states, graph validation failures, architecture boundary test.
- Add starter round-robin + ladder simulation harness (Python/Godot) using
  `HeuristicBot` so D5 can be measured; record provisional numbers (separate
  analysis doc owns balance calls).
- Deliverable: CLI/headless proof of the full unlock graph; no UI yet.

### Phase 3 - Solo UI and match flow (after Phase 1-2; likely M4-M5 / M7 window)

- Add Solo hub/faction track/pair tiles/results presentation and menu routing;
  wire match launch through `MatchSetup` with encounter preset; hook victory to
  `record_result`; unlock toasts; retry/next flow; UI helper tests
  (`tests/unit/ui/`).
- Update `docs/playtest-guide.md`; playtest with designer; verify Skirmish path
  and existing headless commands unaffected.
- Deliverable: playable single-player loop for all 5 factions with tier_1
  starters, card unlocks, and pair coalition deck unlocks.

### Phase 4 - Coalition tracks, M4 content, and balance hardening (after M4 dual/coalition cards + M5 tooling)

- Author coalition-tracks in progression data once dual-faction/ordered
  coalition cards exist (P-11/U-04); coalition encounter presets; upgraded
  coalition deck builder; Leader/Doctrine milestone rewards if approved.
- M7 deckbuilder integration: collection filtered by profile unlocks; saved
  decks checked against unlocked cards; format selector (`standard`/`solo`).
- M5 balance: starter round robin + ladder + coalition matrices against
  guardrails; re-tune content via existing `tools/card_cost.py` workflow;
  update `data/sim/release-requirements.json` only if designer agrees.

---

## 14. Open designer questions (Unresolved)

| ID | Question | Why it matters | Recommended default |
| --- | --- | --- | --- |
| SP-Q1 | Starter deck construction: approve 40-card `tier_1`-only starters as 8 copies of 5 `tier_1` cards under a new `solo_starter` format, or prefer another route (20-card starter; expand `tier_1` pool)? | Standard caps (20 `tier_1`, max 4 copies) make a tier_1-only 40-card Standard deck impossible; needs a format exception or content change. | 40-card, 8×5, `solo_starter` format (SP-P1/P2). |
| SP-Q2 | Does "beating solo" mean clearing a 5-encounter faction track (one card per win; track cleared = beat solo as that faction), or a single victory for the first unlock? | Defines D3/D4 trigger and track length; recommended track gives 5 unlocks/faction = all current locked cards. | 5-encounter track; each first win unlocks one card; clear all 5 = faction cleared. |
| SP-Q3 | Are coalition unlocks 10 unordered pairs (each granting both ordered presets), or 20 separately earned ordered coalitions? | Order matters in rules (E-09); 20 nodes doubles solo content requirements. | 10 pair unlocks granting both orderings (SP-P8). |
| SP-Q4 | Should alternate Leaders (`*_leader_2`) and Doctrines (`*_doctrine_2`) unlock via solo milestones, start available, or stay separate? | Otherwise 5 Leaders + 5 Doctrines are unreachable in single-player; also affects deck variety mid-track. | `*_doctrine_2` at track step 3, `*_leader_2` at step 5 (SP-P5). |
| SP-Q5 | Coalition track gating and card order: sequential (shared dual → ordered A→B → ordered B→A) vs all three available once the pair deck unlocks; and must ordered cards be earned by playing that ordering? | Shapes coalition loop; depends on final M4 dual/ordered card count (P-11/U-04). | Sequential as in SP-P10; ordered nodes require that ordering; shared dual first. |
| SP-Q6 | Solo deck freedom: fixed auto-deck only, or may the player bring any legal `solo`-format deck from unlocked cards (and when)? | Affects difficulty (optimized decks trivialize early nodes) and M7 deckbuilder scope. | Auto-deck default for all solo encounters; custom unlocked-card `solo` decks allowed once M7 deckbuilder exists (and optional immediately via presets). |
| SP-Q7 | Is opponent difficulty escalation via deck preset + Leader/Doctrine enough until M5 bot tiers, and should solo use stronger bot tiers when M5 adds them (P-13/U-09)? | Current single `HeuristicBot` limits AI-side difficulty knobs. | Deck-driven ladder now; allow per-encounter bot tier field for M5. |
| SP-Q8 | Confirm this lightweight single-player progression is an accepted scoped exception to E-27's "no campaign/narrative progression" non-goal (Gen-1 only, no currency/store/narrative/run-reset)? | Keeps scope disciplined and DECISIONS consistent. | Accept as solo-mode unlock track; no campaign/story/currency. |
| SP-Q9 | Single local profile with reset only, or multiple profiles/cloud? | Persistence scope; affects UI. | Single local `user://solo_profile.json` + reset; no cloud/multi-profile. |
| SP-Q10 | Are losses/draws/concedes truly penalty-free (retry unlimited)? | Defines "beat" pressure and UX. | Yes: retry freely, no lives/currency/streaks. |
| SP-Q11 | How should saved progress handle future content changes (new cards, re-tiers, renames, removed IDs)? | Prevents corrupted saves and lost/duplicated rewards. | Store won encounter IDs only; derive rewards; append new cards to tracks by `(tier rank, card id)`; preserve unknown IDs. |
| SP-Q12 | Should `solo`/`solo_starter` decks be legal in Skirmish/multiplayer, or is Standard the only non-solo format? | Avoids solo relaxations leaking into competitive formats. | Solo formats are solo-only; Skirmish/multiplayer/Skirmish CPU use `standard`. |
| SP-Q13 | [minor] Display/ID conventions for pair keys, coalition deck file names, and whether "Free Solo" (play any unlocked preset vs CPU outside tracks) ships with Phase 3. | Low-risk defaults; can be Implementation choice unless designer cares. | Pair key = `<factionA>_<factionB>` in `factions.json` order; file naming as in §7.1; Free Solo optional after Phase 3. |

### 14.1 Quick summary of proposed decisions (all **Proposed**, pending approval)

- SP-P1: `solo_starter` + `solo` deck-construction formats; no engine rules changes.
- SP-P2: 40-card tier_1-only starters = 8 copies × 5 `tier_1` cards; `_leader_1` + `_doctrine_1`.
- SP-P3: 5-encounter faction tracks; clear all 5 = "beat solo as faction F".
- SP-P4: deterministic unlock order `_06`..`_10` by tier rank then card ID; one card per first win.
- SP-P5: milestone alternate Doctrine at step 3 and Leader at step 5.
- SP-P6: opponent/difficulty ladder per §5.2 (Starter → Standard → mirror Rival).
- SP-P7: deterministic solo auto-deck that starts as 8×5 `tier_1` and converges to 4×10 Standard.
- SP-P8: 10 pair unlocks on both factions cleared, each granting both ordered presets; Leader/Doctrine primary-only.
- SP-P9: base coalition starter = 4× primary `tier_1` (20) + 4× secondary `tier_2` (12) + 4× primary `tier_3` (8), dual-free, Standard-legal.
- SP-P10: coalition tracks unlock shared dual then ordered coalition cards per pair (M4+ content).
- SP-P11: local `user://solo_profile.json` storing only won encounter IDs; pure deterministic result updates; atomic writes/backup; profile never touches engine/AI/hidden info.
- SP-P12: validation + simulation invariants in §10 (structure, graph, legality, starter round robin, ladder winnability, coverage).

---

## 15. References

- `DECISIONS.md` - E-01..E-27, I-05/I-06/I-10/I-15/I-22/I-25/I-43/I-45/I-47, P-01..P-16, U-03/U-04/U-06/U-09/U-13.
- `GAME_RULES.md` - §1 victory/elimination, §2 decks and pre-match selection, §4 cards/tiers, §11 randomness.
- `GAME_DESIGN.md` - §3 Generations, §4 factions, §5 Leaders/Doctrines, §6 coalitions and 20 ordered pairings, §9 modes, §11 product principles.
- `docs/CARD_SYSTEM.md` - faction pillars, keywords, tiers, deck limits, current 50-card structure.
- `docs/playtest-guide.md` - current alpha scope and M3 limitations.
- `IMPLEMENTATION_PLAN.md` - M3-M7 scope, P-11/P-12/P-13 targets, non-goals.
- `data/formats/standard.json`, `data/generations/gen-01/{cards/*.json,leaders.json,doctrines.json,tiers.json,factions.json,generation.json}`, `data/decks/*_starter.json`, `data/schemas/*.schema.json`.
- `src/core/deck_validation.gd`, `src/content/content_db.gd`, `src/content/match_setup.gd`, `src/ui/boot.gd`, `src/ui/setup_screen.gd`, `tests/unit/core/content_pipeline_test.gd`, `tests/unit/core/alpha_content_test.gd`, `tests/unit/architecture/core_boundary_test.gd`.
