# Industry Faction Spike — Gen-1 Design Reset

Status: **Proposed design spike; analysis only.** Snapshot: `main` at `84c1c0a`.
This report proposes a from-scratch Gen-1 Industry package for the design reset. It is not
implemented content and does not modify existing repository files. **It is not bound by
prior faction-design decisions or the current engine implementation.**

## Reset freedom: kept vs. deliberately discarded

**Kept (high-level framework):**

- The dark-industrial Gen-1 setting and the faction roster (Industry, Military, Commerce,
  Government, Underworld), including the broad Industry fantasy in `docs/design-brief.md`:
  the productive engine of society, combining production, labor organization,
  manufacturing, engineering, innovation, Infrastructure, and scaling, with both aggressive
  and long-term strategies.
- Leader and Doctrine primary-faction-only; mono-faction and ordered two-faction coalitions
  (maximum two factions); Operations as pre-invested traps; Directives as one-shots; tiers
  and format deckbuilding; deterministic, closed-vocabulary, data-driven composable
  mechanics; no canonical owner of the capital.
- The designer's reset goals: **more unit-forward**, **slightly faster pacing**, **Units are
  the most numerous card type in every deck**, and **keywords are generic combinations of
  core mechanics any faction could use**.
- Legacy balance reports and old cards as evidence of failure modes, pacing lessons, and
  loop/cost-model warnings only.

**Deliberately discarded / not treated as binding:**

- Prior faction design decisions (including `DECISIONS.md` I-47, I-45, I-60, I-61, I-25
  and related content/tuning choices), the legacy 15-keyword set and the legacy three
  keywords per faction structure.
- Legacy Industry pillars and content: capacity-ramp identity; Overclock / Retrofit /
  Salvage; old Leaders Foreman Halden and Artificer Prime; old Doctrines Assembly Line and
  Industrial Consolidation; old cards such as Foundry Apprentice, Assembly Worker,
  Fabrication Yard, Automated Turret, Spare Parts, Smelter Automaton, Power Foundry,
  Rolling Overtime, Siege Engine, Mass Production (legacy version), Reclamation Works; old
  Directives/Operations and stat/price tuning. None of those templates or numbers are
  ported. (The name "Mass Production" is reused only as an illustrative working Doctrine
  title with a new, non-aura, token-oriented text.)
- The current engine vocabulary and preliminary primitive menu as a ceiling. The current
  mechanics (processing, capacity, tokens, counters, commit, etc.) are **reference only**;
  §2.3 proposes new primitives, statuses, zones, costs, actions, and triggers regardless of
  current engine support. Any current mechanic named in this report is either part of the
  high-level brief (e.g., processing/Unit cards as capacity) or a deliberate **Proposed**
  starting point that may be replaced by the core-mechanics spike.
- Legacy implementation-specific framework numbers as design constraints: 40-card deck,
  30 life, 5-card opening hand, no mulligan, +2 Leader tax, tier caps, starting capacity 1,
  current pip schedule, and the current cost model are treated as **planning placeholders**
  only. Where this report uses 40 cards or a turn count, it is arithmetic for playtest
  planning; the unit-density and pacing principles survive a different deck size, life
  total, or resource rule.

Classification key:

- **Established** — fixed by the high-level reset framework above and the designer's
  reset clarifications.
- **Proposed** — a recommendation in this report; safe to prototype, needs designer
  approval or playtest evidence before being treated as settled.
- **Unresolved** — a meaningful decision for the designer or a parallel spike; does not
  block writing the spike.

Planning assumptions (not limits):

- The design keeps a primary faction plus an optional secondary faction, the
  Leader/Unit/Infrastructure/Directive/Operation layers, and deterministic public-state
  resolution. Whether processing still grants +1 capacity, whether leaving processing still
  costs capacity, and whether non-processing ramp exists are core-reset questions (§7).
  Overhaul is written against the current processing/capacity-loss rules only because that
  is the simplest concrete expression; if the reset replaces processing, Overhaul's
  composition (convert a public stockpile into cards/upgrades at a real cost) carries over
  with a replacement cost.
- New mechanics proposed here — `+1/+1` and named counters, Upgrade/Augment attachments,
  Build/Charge counters, commit/ready/token/counter/attachment trigger events, commit and
  scrap costs, optional Crewed status and Stockpile zone — are **on the table even if the
  current engine does not support them**. They are generic (not faction-locked) and can be
  adopted selectively by the core spike. Priorities in §2.3 explain dependencies.

---

## Executive summary

**Industry's Gen-1 thesis:** Industry is the faction of **productive conversion**. It wins
by turning one asset into another — cards into units, units into more units, spare units
into tempo, processed stockpiles back into material, and Infrastructure into repeatable
production. It should **not** be the faction of passive capacity ramp, static team auras,
or unattached life-drain variants.

Recommended package (reset-native; see §2.3 for new engine support):

- **Four core keywords, all generic compositions of new/generic primitives:**
  1. **Assemble N** — start-of-turn self-commit cost → create N token Units.
  2. **Refit N** — enter trigger → move up to N `+1/+1` counters between friendly Units.
  3. **Overhaul N** — enter trigger → optionally move up to N processed cards to hand
     (paying the existing capacity loss) → `+1/+1` counter on this Unit for each moved.
  4. **Operate N** — optional additional cost: commit up to N ready friendly Units to
     reduce the card's **generic** cost by 1 each.
  - **Experimental fifth keyword (optional, requires Augments): Rig N** — enter trigger →
    create N Augment tokens attached to target friendly Unit (attachment-system keyword;
    full text in §3.6). Recommended only if the core reset adopts Upgrade/Augment
    attachments.
- **Core mechanics Industry builds around:** token creation and conversion, persistent
  named counters (`+1/+1`, plus Build/Charge variants) and counter movement, commit-as-cost
  / labor, Upgrade/Augment attachments, processed-zone conversion, active Infrastructure
  engines, and new trigger/cost vocabulary. Capacity comes from normal Unit processing,
  not from printed ramp engines.
- **New engine features requested beyond the legacy vocabulary:** named/movable counters
  and typed Build/Charge counters; first-class commit costs and scrape costs; generic
  cost modification; Upgrade/Augment attachment state; trigger events for
  `unit_committed`, `unit_ready`, `token_created`, `counter_added`/`removed`,
  `upgrade_attached`/`detached`, `enters_battlefield`, and `card_processed`; trigger
  filters; counted/up-to-N choices; token profiles; and optional higher-risk extensions
  (Crewed status, public Stockpile/Works zone, Strained/Overbuilt status,
  modal/delayed-trigger support). Priorities and why in §2.3.
- **Leaders (working names):** Foreman Kessa Vane (tokens/wide), Master Artificer Brann
  (counters/tall), Director Maren Holt (processing/reclaim engine).
- **Doctrines (working names):** Mass Production (token output), Artificer Guilds
  (counter growth), Circular Works (processing-zone reclaim).
- **Deck shape (illustrative at 40 cards):** 22–26 Unit cards (target 24), 5–7
  Directives, 5–7 Infrastructure, 3–5 Operations; Units are always the largest type and
  the main processing supply. Preserve these proportions if the reset changes deck size.
- **Pacing target (Proposed, subject to core reset):** 1v1 games around 10–13 total
  player-turns (about 5–6.5 rounds), p90 ≤ 16, minimal deck-outs; Industry should have
  proactive turn 1–2 plays and close by turns 5–7 of its own turns, not sit through a slow
  ramp setup.

Legacy evidence distilled: the old Industry package was historically dominant in
tier-1 simulations (75.4% cross-faction win rate in the pre-rebalance `solo_starter`
baseline, with 15.16 average player-turns; ramp probes showed removing Assembly Line's
capacity refund collapsed Industry to 27.1%) because capacity gains were mana-refunding
and repeatable. Token replacement loops, free token blockers, zero tier-1 interaction,
and Government Shield stalls were separate pacing/loop warnings. This spike **discards
that entire legacy package** — not just its numbers — and replaces it with **unit
conversion, visible upgrades, and interactable board growth**, while keeping only the
high-level framework and Industry's productive-engine fantasy.

---

## 1. Fantasy and identity

### 1.1 Institutional concept

Industry is the capital's **productive engine**: not one guild, but a shifting alliance of
foundries, artificer houses, engineering colleges, labor brotherhoods, chartered works,
and boiler-yard syndicates. Its goal is to make the capital *run* — to build its power,
transit, housing, weapons, goods, and magical machinery — and to make its own works
indispensable to whoever writes the Iron Charter. Industry does not own the capital
canonically; its claim is always **"we built the city, so the city must answer to its
builders."** Other factions contest that claim.

The organization's internal politics give the faction multiple strategies:

- **Labor:** shift crews, guilds, and worker organizations that turn collective effort
  into output and political power.
- **Automation:** self-running lines, clockwork/construct workforces, and engines that
  replicate production without rest.
- **Craft/Artifice:** master engineers and bespoke construction that makes a few
  extraordinary works rather than many ordinary ones.
- **Reclamation:** salvors, rebuilders, and closed-loop works that never let material or
  labor go to waste.

These are **not** separate factions; they are tensions inside Industry and map naturally
to its Leaders, Doctrines, and archetypes.

### 1.2 Emotional tone and visual/verbal motifs

Tone: **pride, momentum, and collective effort**, shadowed by the moral unease of what
must be consumed to keep the line moving. Industry should feel loud, warm, ingenious, and
relentless — not merely grim, and not a real-world industrial-era stereotype. Magic is
prominent in the works: sigil-etched pistons, bound elementals in boilers, alchemical
alloys, speaking engines, rune-stamped assembly lines, aether-lit foundries, constructs
as emergent workers.

Visual motifs: molten orange and aether-blue against soot-black; riveted plates and
pressure gauges; gear-tooth halos and crane silhouettes; blueprint grids, chalk marks,
and stamped serial plates; shift bells and warning stripes; hand tools crossed over
boiler stacks; smokestack forests and clockwork leviathans. Motion/sound: rhythmic
hammers, hissing steam, bells, rolling belts, and the pause when a whole line turns to
look at a new prototype.

### 1.3 Species and role flavor

Species are secondary to institutional identity, as established. Industry's people can
include:

- Dwarven forge-masters, rune-smiths, and guild engineers.
- Goblin boiler crews, line-runners, and improvisational mechanics.
- Human shift workers, labor organizers, surveyors, and factory directors.
- Elven aether-engineers, alchemical metallurgists, or arcane standards-keepers.
- Constructs, clockwork laborers, and awakened engines finding a place in the works.
- Elemental or draconic "living boilers" and other magical industrial partners.

Roles matter more than species: line hand, fitter, shift captain, artificer, surveyor,
carter, boiler-tender, works director, reclaimer. A card's flavor should tell a small
organizational story (a crew jury-rigging a broken engine, a shift bell calling workers,
a reclamation crew stripping a ruined works), while its mechanics stay clean and
composable.

### 1.4 Strengths, weaknesses, and coalition identity

| Dimension | Industry | Notes |
| --- | --- | --- |
| **Core strength** | Force multiplication: more bodies per card, better bodies from existing units, more value from spare units and stockpiled processed cards. | Unit-forward at every layer; visible growth is interactable. |
| **Secondary strengths** | Efficient deployment via Operate; active Infrastructure engines; token/counter conversion; processed-zone recovery; coalition glue for any unit-based plan. | Strong in proactive and midrange games; supports both aggressive go-wide and tall engineering. |
| **Meaningful weaknesses** | Board-dependent; weak native interaction with non-unit/Operation threats; tokens and engine units are fragile to AoE/removal; tall units are vulnerable to exile/bounce/sacrifice; no native evasion or healing; commit costs force work-versus-fight choices. | Industry needs coalition partners for hard removal/protection/reach, or dedicated deck slots. |
| **Risk to avoid** | Passive capacity ramp snowball, static team auras, free repeatable token loops, and stalling behind high-toughness engines. | Addressed by removing ramp/core aura patterns and adding one-shot reach plus guardrails. |

What Industry **offers** coalitions: reliable Units at every point of the curve, token
bodies, `+1/+1` counters and counter transfers, Operate cost reduction for expensive
allied cards, processed-zone recovery of allied Units, and active Infrastructure that
turns deployment/commitment into value.

What Industry **gains** from coalitions: hard removal, reach, and combat planning
(Military/Underworld/Government); card flow, exchange, and value extraction (Commerce/
Underworld); protection, taxation, and Infrastructure synergy (Government); cheap units,
sacrifice outlets, graveyard recovery, and unconventional interaction (Underworld/
Commerce).

### 1.5 Design thesis: four pillars

1. **More from every Unit.** Every Industry Unit should create a decision between at
   least three uses: deploy it, process it for capacity, or use it as material/labor
   (commit, discard, sacrifice, or reclaim). No Industry Unit should be a blank body
   with no second use.
2. **Visible, interactable growth.** Use tokens, counters, and Infrastructure on the
   board rather than invisible capacity arithmetic or static team-wide auras. The
   opponent should be able to see, kill, bounce, exile, or race the engine.
3. **Conversion, not accumulation.** Industry turns one resource into another at a
   visible price: commit a body to make bodies; return processed cards at the cost of
   capacity; move counters between chassis; commit helpers to crew a machine. Industry
   does not just sit on a bigger resource pool.
4. **Proactive from turn one.** Production starts immediately with cheap Units and
   low-cost token/counter enablers; there is no four-turn passive investment phase.

---

## 2. Desired core mechanics

### 2.1 What Industry should build around

The table below is **capability-first**: it names what Industry should be able to *do*
and why that creates distinct play, not which legacy cards to recreate.

| Priority | Capability / mechanic | Why Industry should own it | Example expressions |
| --- | --- | --- | --- |
| **Primary** | **Token creation and token conversion (new token profiles)** | Unit-forward, board-visible, supports wide attacks and labor/crew fodder. Tokens are temporary labor/material, not a passive resource. | Assemble; deploy triggers that create a token; sacrifice a token for a counter; token alpha strike. |
| **Primary** | **Persistent named counters and counter movement (new primitive)** | Makes engineering/tall Units tangible and interactable; creates choices about which chassis carries investment; enables "quality" Industry builds distinct from swarm. | `+1/+1` counters for Refit/Overhaul; typed counters (below); counter-generating Infrastructure/Directives; conditional "if it has N counters" payoffs. |
| **Primary** | **Commit-as-cost / labor (new cost type & status)** | Uses the ready/committed combat economy as the faction's central tension: work the line or fight/block with the same bodies. | Assemble (commit self); Operate (commit helpers to crew); activated abilities with commit costs. |
| **Primary** | **Upgrade / Augment attachments (new status & token/card sublayer)** | Gives Industry a visible "fitted equipment" fantasy that is separate from, and can be destroyed/moved independently of, the Unit carrying it. Avoids every upgrade collapsing into an untracked stat modifier. | Augment tokens attached to a Unit (`+1/+1`, keyword, or triggered upgrade profile); Refit-like transfer; destroy/detach an enemy Augment; Rig N (§3.6). |
| **Primary** | **Processed-zone conversion** | Every deck may still use Units to process; Industry masters the stockpile/reuse side of that shared system without printing extra capacity ramp. If the core reset replaces processing, this becomes conversion from whatever public stockpile resource it defines. | Overhaul; reclaim processed cards at capacity loss; payoffs when a card is processed or leaves processing. |
| **Primary** | **Active Infrastructure engines** | Industry's "works" should be machines that convert inputs into output, not static +stat auras. Infrastructure is destroyable and can be played around. | "At start of turn, commit a Unit: create a token"; "when a card leaves processing, create a token"; "pay 1 + commit: deal 1 damage to each opponent". |
| **Secondary** | **Typed counters as progress (Build / Charge counters, new)** | Creates visible "work in progress" that can be added, removed as a cost, or cashed in at a threshold, without extra capacity ramp or hidden state. | "Whenever you deploy a Unit, put a Build counter on this. Remove three: create a 1/1 Worker"; "remove a Charge counter: crew discount". |
| **Secondary** | **New trigger vocabulary (labor and board events)** | Rewards unit-forward sequencing (commit, ready, token creation, counter placement, attachment) using generic events any faction can use. | `unit_committed`, `unit_ready`, `token_created`, `counter_added`/`removed`, `upgrade_attached`/`detached`, `enters_battlefield`, `card_processed`. |
| **Secondary** | **Targeted/one-shot improvement and removal Directives** | Gives Industry agency and interaction; tokens/tall Units need a way to clear blockers without relying on passive evasion. | One-shot counter/augment cantrips; damage/removal Directive; team-power Directive for an alpha turn. |
| **Secondary** | **Scrap conversion (new Scrap cost / action + guarded sacrifice)** | Bridges tokens/old upgrades to counters/effects and creates decisions about which assets to consume; should not become a graveyard engine. | "Scrap a token or Augment: put a `+1/+1` counter on target friendly Unit (once each turn)." |
| **Support** | **Cost variation + new costs (Operate, commit cost, scrap cost)** | Lets spare bodies or spare assets pay for expensive machines; rewards going wide without giving extra mana every turn. | Operate N on large Units and Infrastructure; commit-ready-Unit additional cost; scrap an Augment/token as an additional cost. |
| **Exploratory** | **Crewed / Assigned status; Stockpile/Works zone; Strained/Overbuilt status (new)** | Bold extensions if the reset wants a stronger production identity: persistent crew associations, public face-up in-production storage, or risky overbuilt Units. None is required for the core four keywords, and all add engine/UI cost. | Crewed: assign a ready Unit to an Infrastructure as a persistent crew (alternative to commit-as-cost). Stockpile: face-up cards under construction, completed with labor. Strained: a temporary overbuilt burst Unit that self-sacrifices at end of turn/next turn. See §2.4. |
| **Avoid as core** | **Repeatable non-processing capacity gain; extra processing** | Legacy root cause of snowball and mana-refund loops. If present at all, at most one bounded one-shot card and never as a keyword/Leader/Doctrine engine. | No Overclock/Salvage-style recurring capacity; no "extra processing + draw" repeatable package. |
| **Avoid as core** | **Static team-wide stat auras** | Low agency, stacks with tokens invisibly, and contributed to legacy board stalls/snowballs. Replace with triggered/targeted counters or temporary one-shot payoffs. | No "all friendly units get +1/+1" Leader/Doctrine persistent effect; use triggered counters or one-shot Directives. |
| **Avoid as core** | **Damage/life-drain variants as keywords** | Would blur faction identity into generic burn and fail the "keywords as combinations" requirement. | Industry may have removal/reach *cards*; its keywords are production/conversion patterns. |
| **Avoid as core** | **Shield, Debt, Pin, Exile, graveyard recursion (as identity)** | These belong to other factions' proposed identities; Industry can reference them only sparingly through coalition cards or generic interaction. | Use processed-zone conversion or scrap/Upgrade removal instead of graveyard recursion; use tokens/counters/Augments instead of Shield. |

### 2.2 Capability-first loop

A typical Industry turn should offer this decision tree:

1. **Supply:** Which Unit in hand is least valuable to deploy now? Process it for
   capacity, or keep it for later if holding a production/conversion card.
2. **Deploy:** Spend available resources on Units that either make tokens, improve
   another Unit, or recover processed material. Prefer making board presence over
   holding up reactive mana.
3. **Work vs. fight:** Choose which Units commit as labor (Assemble/Operate/activated
   abilities) and which remain ready to attack or block. Commit costs are real: a
   committed Unit cannot block this turn.
4. **Convert:** Turn spare tokens, processed cards, Build counters, or Augments into
   counters, cards, damage, or a bigger Unit. Every conversion should cost something
   visible (a body, a card, an Augment, a capacity point, or mana).
5. **Attack/close:** Attack with the wide board, push a tall unit through cleared
   blockers, or use Infrastructure reach to finish a stalled board.
6. **Experimental layer (only if adopted):** fit/move Augments, cash Build-counter
   thresholds, scrap spent assets, assign Crew, or complete Stockpile works — never as a
   mandatory extra step for the baseline four-keyword game.

### 2.3 New engine primitives Industry would need (requested from core spike)

Priorities: **P0** = required for the four core keywords to work; **P1** = required for
intended feel/guardrails, Leader/Doctrine package, or second-wave Industry mechanics;
**P2** = useful/stageable for the full card set; **P3** = exploratory, not required for
the initial package. All definitions should be **generic and available to every
faction**; "Industry uses it" indicates the initial demand, not ownership. None of these
are constrained by whether the current engine supports them.

| ID | Priority | New primitive / rule support | What it must cover | Why Industry needs it |
| --- | --- | --- | --- | --- |
| PC-1 | **P0** | **Named permanent counters on permanents** (initially `+1/+1`; extensible to Build/Charge and other named counters) | Battlefield-card state; `add counter`, `remove counter`, `remove as cost`, `move counters (up to N)`, `count counters`; counters are public; counters are removed when the card leaves the battlefield; moving is distinct from putting/addition (a move does not trigger "when a counter is put"); tokens can carry counters. | Refit, Overhaul, tall archetype, Brann, Artificer Guilds, conditional Directives. Without counters, permanent modifiers are untracked and cannot be moved or consumed. |
| PC-2 | **P0** | **Commit-as-cost and ready-state actions / new cost type** | A first-class cost can require committing a chosen friendly Unit (self, or up to N others); committed-by-cost is not attacking/blocking and does not trigger "attacks" or "blocks"; commit clears at start of controller's turn; an already-committed Unit cannot be committed again; **Proposed:** a Unit with summoning sickness cannot be committed as a cost. If the reset drops readiness, define an equivalent "exert/work" status. | Assemble (commit source), Operate (commit helpers), Kessa's activation, Infrastructure labor abilities. |
| PC-3 | **P0/P1** | **Generic entry and processing trigger events** | `enters_battlefield` (covers cards played, Leaders deployed, created tokens, reanimated/blinked permanents; context: token vs card, source zone/reason), `card_processed` (moved into Processing Zone by action or effect; context: card, chosen faction, owner), and `card_left_processing` (leaving Processing Zone; may replace legacy `processing_left`). | Refit/Overhaul ("when this enters"); Director Holt and Circular Works ("first time you process / a card leaves processing"). Current `unit_deployed` does not cover tokens cleanly and has no processed-entry event. |
| PC-4 | **P1** | **Trigger/effect filters and once-per-turn conditions** | Reusable parameter-free conditions/filters: token vs nontoken, card type/subtype, first-time-this-turn (per controller or per source), "you control an Infrastructure", counter-count thresholds, processed-pile size, "another" self-exclusion, "you committed a Unit this turn". | Prevents token loops; supports "first time each turn" payoffs; enables conditional cards without per-card scripting. |
| PC-5 | **P1** | **Counted / up-to-N choices on public zones** | Move up to N chosen cards from own Processing Zone (or new Stockpile zone, if any) to hand (0..N, multi-select); add a counter for each card moved this way; effect-scoped counts with no hidden information. | Overhaul N and Emergency Requisition; makes `N` meaningful and deterministic. |
| PC-6 | **P1** | **Additional-cost / generic-only cost variation** | As a card is played, optionally commit up to N ready Units; reduce **generic** cost by 1 per committed Unit, floored at 0 generic; colored pips unchanged; validate/resolve atomically (failed play = no commits); AI/UI choice prompt. This is a reusable cost-modifier framework, not a one-off keyword hack. | Operate N. Also supports future scrap/overbuild costs and any faction's "crew" cards. |
| PC-7 | **P1** | **Token profile parameterization** | Token definitions reference stats/faction/abilities/keywords by ID; keywords such as `Assemble N` and `Rig N` carry a token-profile parameter; define `create` vs `deploy`: **Proposed:** created tokens trigger "enters" effects but are **not** "deployed" (`unit_deployed` does not fire); tokens leaving the battlefield cease to exist, not Graveyard; tokens cannot be processed. | Allows generic Assemble/Rig to use Industry Workers/Augments or another faction's token profile without hardcoding; prevents accidental deploy-trigger loops. |
| PC-8 | **P1** | **Upgrade / Augment attachment state (new status & sublayer)** | Non-Unit attachment objects (tokens and/or cards) attached to a host Unit/Infrastructure; host modifications via the attached object's profile; move/detach/destroy rules; attached tokens cease to exist when detached or host leaves, attached cards go to Graveyard unless specified; host card leaves -> attachments follow cleanup; attachment selection UI; multiple attachments per host with limits. | Enables Rig N and the gear/upgrade card space; gives Industry upgrades that can be moved, destroyed, or stolen independently of host counters. This is real new state, not just a rename of counters; optional if Rig N is cut. |
| PC-9 | **P1** | **Labor/board trigger events (new)** | Trigger events for `unit_committed` (any reason, not just attack), `unit_ready` (start-of-turn ready step), `token_created`, `counter_added`, `counter_removed`, `upgrade_attached`, `upgrade_detached`. | Enables broad "when you work/ready/make things" payoffs and counter/Upgrade synergies; keeps keywords composable across factions instead of inventing one-off events. |
| PC-10 | **P1/P2** | **Typed Build / Charge counters (new counter semantics)** | Named counter types beyond `+1/+1` that can be placed on Units/Infrastructure; threshold triggers ("when the third Build counter is put"); remove-as-cost ("remove a Charge counter: ..."); counters do not modify P/T unless defined. | Supports progress/charge engines and "work in progress" Infrastructure without passive ramp; gives counters another axis besides vertical stats. |
| PC-11 | **P2** | **Scrap cost / true sacrifice-as-cost (new cost type & optional action)** | An activation or additional cost can require sacrificing/scrapping a chosen friendly token, Augment, or Unit before resolution; scrap is not destruction; tokens/vanish, Augments detach cleanly; optional Development action "Scrap" if a basic action is preferred. | Reclamation Crucible-style "scrap a token/Augment: put a counter" abilities and Scrap costs; clean optional-cost behavior. |
| PC-12 | **P2** | **Dynamic "for each" quantities** | Effect quantities computed from public state (cards in Processing/Stockpile, counters on a unit, tokens created this turn, Upgrades attached) with deterministic caps. | Scaling Directives/Operations and future payoffs; Overhaul only needs PC-5's counted-on-move result initially. |
| PC-13 | **P2** | **Modal choices** | Choose-one / choose-up-to modes on cards and triggers with deterministic prompts; no hidden information. | Flexible Directives/Infrastructure ("choose one: create two Workers or put a counter on each friendly Unit") without card-specific scripts. |
| PC-14 | **P2** | **Crewed / Assigned status + Assign action (new status)** | A ready Unit can be assigned to a friendly Infrastructure/Works, becoming **Crewed**; Crewed Unit cannot attack/block/be committed; Works gains its crewed ability; assignment persists until next start or Works leaves; cleanup if Unit/Works leaves. Could replace or complement commit-as-cost. | Alternative bold expression of Industry's labor fantasy: persistent worker-machine pairing; useful if the reset wants a stronger production pipeline than one-shot commit costs. Not required for core four keywords. |
| PC-15 | **P2/P3** | **Public Stockpile / Works zone (new zone)** | Face-up public zone for "in-production" cards/Upgrades (e.g., placed from hand by Fabricate effects), deployable/completeable by paying remaining cost/labor; cards can be reclaimed/scrapped; elimination cleanup; visibility to all players. | A production pipeline distinct from the Processing Zone: Industry pre-invests cards/Upgrades into visible works. Adds strategic depth and a screenshot-ready board lane, but substantial engine/UI complexity; pilot only if core reset wants a new zone. |
| PC-16 | **P3** | **Strained / Overbuilt status + delayed triggers (new status)** | Mark a Unit Strained/Overbuilt when it receives temporary overbuilt bonuses; delayed trigger at end of turn/next start sacrifices it or removes bonuses if condition fails. | Supports risk/reward "push the machine" Units and one-shot super-constructs; tests well as an aggressive Industry tool, but optional and can be approximated with existing temporary modifiers/sacrifice. |

**Coverage summary by keyword (so synthesis can see dependencies):**

- **Assemble N:** PC-2 (commit-as-cost), PC-7 (token profiles), PC-3/PC-9 (triggers if
  extended), PC-4 (filters).
- **Refit N:** PC-1 (counters + move), PC-3 (`enters_battlefield`), PC-8 if extended to
  move Augments.
- **Overhaul N:** PC-1, PC-3, PC-5 (up-to-N returned cards), plus the reset's processing/
  capacity-loss rule (PC-17 dependency below).
- **Operate N:** PC-2 (commit cost), PC-6 (generic cost variation), PC-4 (ready/not
  summoning sick filter).
- **Rig N (experimental):** PC-7 (token profile), PC-8 (Augment attachment), PC-3
  (`enters_battlefield`), PC-9 (`upgrade_attached`).
- **Card concepts:** PC-9–PC-16 are optional new-mechanic hooks, not keyword dependencies.

**Priority snapshot (quick scan):**

- **P0 (core four keywords need these):** PC-1 named/movable counters, PC-2 commit-as-cost
  + ready-state actions, PC-3 `enters_battlefield` + processing trigger events.
- **P1 (full baseline + second-wave):** PC-4 trigger filters, PC-5 counted up-to-N
  choices, PC-6 generic-only additional-cost variation, PC-7 token profiles; PC-8
  Upgrade/Augment attachment state (for experimental Rig N), PC-9 labor/board trigger
  events, PC-10 typed Build/Charge counters.
- **P2 (stage after baseline):** PC-11 Scrap cost/true sacrifice-as-cost, PC-12 dynamic
  "for each" quantities, PC-13 modal choices, PC-14 Crewed/Assigned status, PC-15
  Stockpile/Works zone (P2/P3).
- **P3 (exploratory):** PC-16 Strained/Overbuilt status + delayed triggers.

**Additional core rules dependency (not a new primitive, but a blocking rule question):**
**PC-17 — processing/resource semantics.** Overhaul and Circular Works are written against
the current convention that processing a Unit grants +1 capacity and returning it removes
that capacity. If the reset replaces processing or capacity, these cards must keep the
*shape* (convert a public stockpile into cards/upgrades at a real, visible cost) using the
new resource. This is **Unresolved** (IND-U5).

**Primitive design cautions for the core spike:**

- **Counter movement vs. counter placement:** Brann and Artificer Guilds trigger on
  **putting** counters, not moving them. If moving counters counts as putting, Refit
  becomes a free trigger engine and loops become likely.
- **Token creation vs. deployment:** Kessa, "when you deploy", and "when a token enters"
  must have distinct events. Legacy token sources did not consistently emit
  `unit_deployed`; the reset should define this once, globally.
- **Commit costs are combat costs:** Committing as a cost must not count as attacking
  (so no attack-trigger abuse), must prevent blocking that turn, and must be impossible
  if summoning sick if the core rules keep that restriction.
- **Overhaul's capacity loss:** Overhaul assumes the established processing/leaving rule
  (a processed card leaving Processing Zone removes its granted capacity). If the core
  reset changes or removes that rule, Overhaul needs a different explicit cost. This is
  **Unresolved** (see §7).

### 2.4 Bold new-mechanic candidates assessed

The reset explicitly allows new mechanics, statuses, zones, costs, actions, and triggers.
The table separates **baseline enablers** (needed for the core package), **second-wave**
(strong value, can follow the core), and **experimental** (pilot only if the core spike has
budget; not required for Industry to function).

| Candidate new mechanic | Category / fit for Industry | Recommendation |
| --- | --- | --- |
| **Named counters (`+1/+1`, plus Build/Charge)** | Baseline for `+1/+1` (Refit/Overhaul/tall); second-wave for typed progress counters. Very high identity fit: visible engineering progress. | Adopt PC-1 + PC-10. Keep counter types few and reusable across factions (e.g., Build/Charge could serve other factions' schemes/rituals). |
| **Commit-as-cost / ready-state as first-class cost** | Baseline for Assemble/Operate/Kessa; turns combat readiness into a dual-use labor resource. | Adopt PC-2. If readiness is redesigned, define an equivalent "exert/work" status with identical semantics. |
| **New trigger events (`unit_committed`, `unit_ready`, `token_created`, counter/upgrade events, `card_processed`)** | Baseline/second-wave: lets Industry payoffs respond to *doing work* and to visible board change, rather than only attack/destroy. | Adopt PC-3 + PC-9 with filters (PC-4); generic event names for all factions. |
| **Upgrade / Augment attachments** | Second-wave: a real new state/layer (gear, rigs, blueprints, mutations) beyond counters; enables Rig N and rich art/UI. Adds memory and removal interactions. | Pilot if the core spike can afford attachment state; otherwise use counters only and cut Rig N. Do not add attachments as a mere duplicate of `+1/+1` without independent interaction. |
| **Cost variation (additional cost, generic discount, scrap cost)** | Baseline for Operate; second-wave for scrap costs. Lets bodies/assets substitute for mana without adding a new mana pool. | Adopt PC-6 (and PC-11 if budget). Keep colored pips untouched; no X-cost/general scripting. |
| **Crewed / Assigned status + Assign action** | Experimental: strongest "labor line" fantasy (worker stays assigned to a machine); overlaps commit-as-cost. | Pilot as an alternative later if commit-as-cost feels too transient; not required now. Needs clear status cleanup and UI. |
| **Public Stockpile / Works zone** | Experimental: unique production pipeline; gives Industry a visible board lane for in-production cards. Risk: second card-storage zone alongside Processing, board clutter, slower play. | Pilot only if the core reset is open to a new zone and Industry needs a slower long-game engine; not baseline. If used, keep it public and small (1–3 cards). |
| **Strained / Overbuilt status + delayed triggers** | Experimental: physical "push it past spec" fantasy; supports burst finishers and risk/reward. Risk: adds delayed cleanup and complexity for effects achievable with one-shot Directives. | Optional P3; try on 1–2 cards, not as a keyword, unless playtest shows it adds real decisions. |
| **Modal choices / dynamic quantities** | Useful utility, not identity-defining. | Adopt later for Directives and scaling cards (PC-12/PC-13); keep one-level choices and deterministic caps. |
| **Scrap cost / true sacrifice-as-cost** | Second-wave: clean cost for converting tokens/Augments into value without abusing destruction triggers. | Adopt PC-11 if tokens/Augments are sacrificed as costs; otherwise approximate with an effect sacrifice and once-per-turn limits. |

---

## 3. Keywords as generic combinations

Keywords in the reset are **reusable composition macros** over the generic primitive
vocabulary (including the new primitives in §2.3): a named trigger/cost/effect pattern
with integer and profile parameters. They are **not faction-locked**. Industry is the
initial primary user of the four core keywords below, plus one optional experimental
fifth that exercises the new Upgrade/Augment attachment layer. All definitions must live
in a shared keyword library and any faction may put a keyword on its cards. Each entry
gives the generic composition, exact working rules text, parameters, decisions created,
and examples of non-Industry reuse.

**Naming note:** These are new working names; they deliberately do **not** reuse the
legacy Overclock/Retrofit/Salvage templates. Names can be changed at synthesis without
changing compositions.

### 3.1 Keyword package at a glance

| Keyword | Generic composition | Parameter | Token/card profile | Primary decision | Generic use by any faction |
| --- | --- | --- | --- | --- | --- |
| **Assemble N** | `turn_started` trigger → optional `commit(self)` cost → `create_token(N, profile)` | N tokens (normally 1–2) | Token profile ID (Industry default: 1/1 Worker); keyword can reference any faction's token profile | Attack/block with this body now, or keep it working to make more bodies | Drill/muster/press-gang/hire: spend a Unit's turn to create N tokens. |
| **Refit N** | `enters_battlefield(self)` trigger → optional `move_counters(up to N, +1/+1, between self and one other friendly Unit)` | N max counters moved | `+1/+1` counters | Which chassis carries the investment? Strip a doomed Unit or load a new one? | Any Unit-centric faction can move counters/upgrades between Units. |
| **Overhaul N** | `enters_battlefield(self)` trigger → optional `move_from_processing(own, up to N → hand)` → `add_counters(self, +1/+1, count moved)` | N max cards returned | Own Processing Zone (or future Stockpile) cards; capacity-loss rule | Trade future capacity for cards now and a bigger body; choose how many to pull | Every deck processes Units; any faction can turn stockpile into cards/tempo at a cost. |
| **Operate N** | Optional additional cost (commit up to N ready friendly Units) → generic cost reduction (`-1` per committed, floor 0) | N max helpers | Ready friendly Units; colored pips unaffected | Crew a big machine with spare bodies or keep them ready to block/attack | Any faction can crew engines/rituals/build works with bodies. |
| **Rig N** *(experimental)* | `enters_battlefield(self)` trigger → `create_attachment_token(N, augment_profile)` → attach to target friendly Unit | N Augments; augment profile | New **Augment** attachment token (default Industry: `+1/+1` Rig); optional new layer | Stack gear on one tall Unit or spread it; opponent can destroy/move attachments | Any faction can fit weapons/tools/rites/mutations to a Unit under shared Augment rules. |

### 3.2 Assemble N

**Composition:** `trigger: turn_started (your turn)` + `optional cost: commit this Unit`
+ `effect: create_token(N, profile)`.

**Working rules text (Industry Worker default):**
> **Assemble N** — At the start of your turn, you may commit this Unit. If you do, create
> N 1/1 Worker tokens.

**Parameters:** `N` (integer ≥ 1; start common at 1, elite at 2); `token_profile` (a
token definition; Industry's default is a vanilla 1/1 Worker; another faction's card may
specify its own token profile). When a card has no explicit profile, its faction's basic
1/1 token is the default.

**Decisions and play:**

- The source's start-of-turn trigger fires when it readies. Committing it shuts off its
  attack/block for that turn; it becomes ready again next turn. A Unit that entered this
  turn is summoning sick but still readies at the start, so it can work on the next turn.
- Tokens enter ready with summoning sickness under normal rules: they can block the turn
  they arrive but cannot attack until the next turn. This makes Assemble a board-building
  engine with a built-in one-turn lag, not a surprise burst.
- The source is killable before the next start phase; the opponent can attack into a
  dedicated token-maker. Low-toughness Assemble bodies are intended.
- This is **not** "free ramp": it converts an existing body's combat turn into bodies.
  It does not add capacity or draw cards by itself.

**Why it is generic (non-Industry examples, not commitments):**

- Military: a drill instructor with "Assemble 1" creating a 1/1 Recruit — training a
  recruit at the cost of the instructor's action.
- Government: a public-works office creating a 1/1 Clerk or Porter token.
- Underworld: a press gang creating a 1/1 Thug token; Commerce: a hiring hall creating a
  1/1 Porter.

**Guardrails / balance levers:** token profile stats and abilities; source P/T and cost;
N; optional rule "tokens enter committed" or "tokens cannot block this turn" if token
generation proves too defensive/stalling; created tokens trigger "enters" effects but
**not** "deploy" effects (PC-7).

### 3.3 Refit N

**Composition:** `trigger: enters_battlefield(self)` + `optional effect: move up to N
+1/+1 counters between self and one other friendly permanent that can carry counters`.

**Working rules text:**
> **Refit N** — When this enters, you may move up to N +1/+1 counters between this Unit
> and one other friendly Unit.

**Parameters:** `N` (integer ≥ 1; common 1, elite 2–3). Only `+1/+1` counters are moved
initially; the composition can later be parameterized by counter type.

**Decisions and play:**

- New Unit can act as a "better chassis": move counters off a small/doomed Unit onto a
  larger or evasive one, or strip a new unit to load an existing champion.
- Moving counters does **not** trigger "when you put a counter" effects (PC-1). This is a
  reallocation tool, not a free counter generator.
- Because it triggers on entering, blink/bounce effects can retrigger Refit; counters
  still leave with the unit when it changes zones. Watch cross-faction blink loops (see
  §6).
- Every counter moved is public; opponent removal/exile can strand investment, which is
  the intended counterplay to tall units.

**Why it is generic:** Any faction with buffed or veteran Units can use "Refit" to pass
upgrades to a fresher body. Military can move training counters to a new recruit;
Government can transfer public-works investment; Underworld can move a "mark" from a
thief to a lieutenant; Commerce can transfer leverage.

**Guardrails / balance levers:** Refit alone does nothing without counters; pair with
counter producers but keep costs/stat lines honest. Define "one other friendly Unit" to
prevent multi-unit sweeping and UI complexity.

### 3.4 Overhaul N

**Composition:** `trigger: enters_battlefield(self)` + `optional effect: move up to N
chosen cards from own Processing Zone to hand` (each movement triggers the existing
capacity-loss/processing-left rule) + `counted effect: add N_moved +1/+1 counters to
self`.

**Working rules text:**
> **Overhaul N** — When this enters, you may move up to N cards from your Processing Zone
> to your hand. Put a +1/+1 counter on this Unit for each card moved this way.

**Parameters:** `N` (integer ≥ 1; common 1, elite 2; use 0–N choices where N is the max).
All cards in Processing Zone are face-up Units under current processing rules; if the
reset allows other card types there, "cards" covers them, but the capacity-loss rule
must still apply.

**Decisions and play:**

- This is Industry's signature **stockpile-conversion** keyword: it turns long-term
  capacity investment into cards now and a taller Unit. Returning one processed card
  loses 1 capacity in that card's processed faction (for dual-faction cards, the faction
  chosen when processed) and gives this Unit +1/+1.
- The returned card can be deployed later, or reprocessed later if the player needs the
  capacity back. That creates a real planning loop: Overhaul early for tempo, or hold
  processed cards as a reserve to refuel a late-game engine.
- Choosing "up to N" matters: over-reclaiming can gut future turns. Empty Processing Zone
  means the Unit enters with no bonus (still a body).
- Since processed cards are public, the choice is fully deterministic and visible; the
  opponent can anticipate which cards could come back.

**Why it is generic:** Every deck relies on processing Units, so every faction can use
Overhaul's stockpile-to-hand conversion; the counter reward is simply the keyword's
generic payoff. Commerce can recover a processed trade asset; Government can recall a
requisitioned clerk; Underworld can pull a stash card; Military can bring a reserve Unit
back to hand.

**Guardrails / balance levers:**

- Returning cards to hand is card advantage; capacity loss is the intended price, but it
  may be cheap in the late game. Test N=1 vs. N=2 and consider "enters from hand only"
  if blink/bounce loops emerge.
- Ensure "leaving Processing Zone" always removes exactly the capacity that card granted;
  do not allow a card to return without the capacity reduction.
- Overhaul triggers only when the Overhaul Unit enters; returning cards does not
  recursively trigger other Overhaul units.

### 3.5 Operate N

**Composition:** `optional additional cost (as the card is played)` + `commit up to N
ready friendly Units` + `modify generic cost by -1 per committed Unit (floor 0,
colored pips unaffected)`.

**Working rules text:**
> **Operate N** — As an additional cost to play this card, you may commit up to N ready
> friendly Units you control. This card costs 1 less generic for each Unit committed this
> way.

**Parameters:** `N` (integer ≥ 1; typically 1–2, elite 3). Only the generic portion of
the cost can be reduced; colored pips must still be paid. "Ready" excludes Units already
committed and, **Proposed**, Units with summoning sickness (they cannot be committed as a
cost). If a card has no generic cost component, Operate provides no discount. The
decision is announced and validated with the play; a failed play does not commit Units.

**Decisions and play:**

- Spare bodies become deployment acceleration for expensive Units/Infrastructure. A
  wide board of tokens can crew a large machine a turn earlier, but those tokens cannot
  block that turn and did not attack.
- Committing by Operate is not attacking; attack-trigger payoffs do not fire. This
  separates "crew" from "combat" cleanly.
- Works naturally with Assemble: tokens made on an earlier turn can crew next turn's big
  engine; newly created tokens cannot crew immediately.
- Because it only reduces generic costs, colored requirements remain a real check on
  splashing and coalition greed.

**Why it is generic:** "Crew the machine with bodies" is not faction-specific. Other
factions can use it on a heavy weapon, a great ritual, a public monument, or a heist;
names in the shared library can still be keyword `Operate N`.

**Guardrails / balance levers:** Limit N; keep Operate mostly on high-cost Units and
Infrastructure, not cheap cantrips; avoid stacking multiple Operate cards on one turn
abusing tokens unless that is the designed rush turn; test against board clears and
removal (removing the bodies also removes the discount).

### 3.6 Rig N (experimental fifth keyword — uses the new Augment layer)

**Composition:** `trigger: enters_battlefield(self)` + `effect: create N Augment attachment
tokens with a profile` + `attach them to target friendly Unit` (the source or another
friendly Unit). Requires PC-8 (attachment state), PC-7 (token profiles), PC-3, and PC-9
(`upgrade_attached` trigger).

**Working rules text (default Industry `+1/+1` Rig profile):**
> **Rig N** — When this enters, create N Augment tokens attached to target friendly Unit.
> (A default Augment token is a `+1/+1` Rig that modifies its host by +1/+1.)

**Parameters:** `N` (integer ≥ 1; common 1); `augment_profile` (token definition, e.g.,
`+1/+1` Rig, a keyword-granting Rig, or a triggered Rig). An Augment is an attached token
state, not a Unit: it has no power/toughness of its own, is not a legal attack/block/unit
target except as an attachment, and leaves play when its host leaves the battlefield.
Cards may later destroy/move/detach Augments independently. Optional rule for later:
Refit can be extended to move Augments as well as `+1/+1` counters.

**Decisions and play:**

- Concentrate Augments on one tall Unit or spread them across a wide board; because the
  opponent can remove the host or destroy the Augment, concentration is riskier than
  counters and spreading trades ceiling for resilience.
- Rig N can target another Unit, so it acts as a "gear up the champion" enter trigger
  rather than only raw self-buff; this is different from Refit, which **moves existing**
  counters and does not create new ones.
- The default `+1/+1` Rig token is deliberately simple; the value of the new layer comes
  from independent interaction (destroy/detach/steal/move Augments) and future profiles,
  not from duplicating counters.

**Why it is generic:** Any faction can fit gear, tools, weapons, contracts, seals,
poisons, or mutations to a Unit; the attachment rules are generic, and the Augment token
profile carries the theme/stats. Examples: Military "Rig 1" with a weapon Rig; Government
a public-works harness; Underworld a concealed tool; Commerce a contract seal.

**Why experimental / optional:** Attachment state, UI, cleanup, and AI evaluation add
real complexity. The four core keywords work without it; prototype Rig N on 1–2 Industry
cards (and one off-faction card) before committing the whole set. If attachments are cut,
counters + Refit/Overhaul still deliver the tall/engineering plan.

### 3.7 Keywords we did not make (and why)

- **No capacity ramp keyword** (`Overclock`-style): even a "start of turn +1 capacity"
  keyword on Units recreates the snowball and makes every card's baseline mana math
  unstable. If Industry gets any capacity effect, make it a rare one-shot card with a
  real cost, not a keyword or repeatable engine.
- **No counter/damage/life-drain variants** (`Hit`, `Poison`, `Dividend`-style): they
  would be numeric variations that blur faction identity and fail the combination
  requirement.
- **No "static team aura" keyword:** static buffs do not create decisions and make
  token/counter boards snowball invisibly.
- **Optional shared-library candidate:** a combat reach keyword that lets excess damage
  spill to the defending player (already anticipated by the combat rule "unless the
  attacker has an ability that says so") would help tall Industry Units close games, but
  is a general combat keyword, not an Industry production keyword. It is listed as
  **Unresolved** for core/synthesis; initially use Directives/Infrastructure reach
  instead.

---

## 4. Deck construction, unit-forward fit, and pacing

### 4.1 Typical deck composition

The counts below are **illustrative at 40 cards** using the current copy/tier skeleton as
arithmetic placeholder; they are not a design commitment to that deck size or tier caps.
The reset constraints that must survive are: **Units are the most numerous card type**,
and Unit cards supply enough consistency for processing/capacity. Adjust the counts to the
reset's deck size; preserve the proportions and role coverage. Augments/Rig cards, if
adopted, are optional card-type add-ons outside the core deck proportions and must not
push Units out of first place.

| Card type | Count (target) | Share | Recommended role split |
| --- | ---: | ---: | --- |
| **Units** | **22–26 (target 24)** | **55–65%** | 8–10 low-cost fuel/bodies (cost bands 1–2), 6–8 engine/payoff Units (Assemble/Refit/token or counter payoffs, mid-cost), 4–6 top-end finishers (Overhaul/Operate/tall), 2–4 utility/interaction bodies. |
| **Directives** | 5–7 | 13–17% | 2 removal/blocker-clearing, 1–2 token/counter/alpha payoffs, 1–2 refill/refit/reclaim (including a removal/reach mix in low tiers if starters are drawn from low tiers). |
| **Infrastructure** | 5–7 | 13–17% | 2–3 active production engines (commit/token/counter triggers), 1–2 reach/pressure engines (Infrastructure direct damage), 0–1 utility. Avoid more than one passive aura. |
| **Operations** | 3–5 | 8–12% | 1–2 defensive token/counter traps ("when attacked"), 1–2 attack-punishing/utility traps. Optional; deck must function with zero Operations. |
| **Total** | **40** | 100% | Example: 24 Unit / 6 Directive / 6 Infrastructure / 4 Operation. |

**Why this is unit-forward:** Industry's engines either require Units on the
battlefield (Assemble/Operate/Infrastructure labor) or produce Units/tokens (counters
need a Unit chassis). High Unit density also supplies reliable processing fodder, so
capacity grows without printing ramp. Tokens are generated in play and do **not** count
toward the deck's Unit card count; real Unit cards remain the largest type.

**Low-tier / starter guidance (Proposed):** Do not repeat the legacy tier-1 start with
zero Directives and zero permanent/Operation interaction. The lowest tier should expose
at least one cheap interaction/reach card and at least one token/counter/Overhaul
payoff; starter lists should include 2–3 interaction/reach slots and a real curve rather
than five copies-stacked engines. If the reset changes starter format, preserve that
coverage requirement.

### 4.2 Using Units and processing for consistent capacity

Industry's capacity plan is deliberately ordinary: **make Unit cards the majority of the
deck, then process the least useful Unit each turn while deploying the rest.** Rules of
thumb for deckbuilders and future AI:

1. **Open with 2–3 Unit cards in hand reliably.** With 24 Units in 40 cards, expected
   Unit count in a 5-card opening hand is 3.0; even a Unit-light draw can process one and
   deploy a cheap one.
2. **Classify each Unit in hand every turn:** "engine now" (deploy), "fodder now"
   (process), "material" (keep for discard/sacrifice/Overhaul), or "finisher later."
   Cards with Est/assemble/refit text are deploy-first; overcosted or redundant copies
   are process-first.
3. **Do not process your only engine piece.** But if an Overhaul unit or Circular Works
   is online, a processed engine piece can return to hand later at the cost of 1
   capacity. That is the pressure valve: Industry can reverse a bad process rather than
   being locked out.
4. **Operate converts spare bodies into deployment speed.** When holding a high-cost
   Unit and a wide board, commit the least valuable ready Units (often 1/1 Workers from
   an earlier turn) to pay generic costs; keep blockers if the opponent can attack for
   lethal.
5. **Overhaul is a reserve, not a mandatory every-turn action.** Returning two cards to
   hand for +2/+2 is a strong tempo swing, but it lowers capacity by 2; plan around
   whether the game is ending before that loss matters.
6. **Avoid over-drawing.** Card flow is tied to counters/processing/reclaim, not a raw
   draw engine; Industry should not empty its deck or become a worse Commerce. A small
   amount of selection/cantrip (e.g., a conditional counter cantrip) is enough.

### 4.3 Curve and pacing targets

Cost bands below are relative because the reset cost schedule is being spiked in
parallel. "Own turn" means the player's t-th turn; turn counts in balance reports are
individual player turns (2 player turns = 1 round).

| Band | Share of deck | Industry role |
| --- | ---: | --- |
| Low (playable turns 1–2) | 40–45% | Unit fuel, Assemble/Refit enablers, cheap interaction, operation traps. Industry should not lack a proactive turn-1/2 play. |
| Mid (turns 3–4) | 40–45% | Token/counter engines, Overhaul Units, active Infrastructure, Directives. This is where Industry's board should visibly snowball in *units*, not in unspent mana. |
| High (turn 5+) | 10–15% | Tall finishers, Operate-heavy constructs, game-ending Directives/reach; avoid more than 4–6 cards that cannot be deployed/processed early. |

**Proposed pacing targets (to be calibrated against the parallel core reset):**

| Metric | Proposed target | Legacy reference / intent |
| --- | --- | --- |
| 1v1 game length | **10–13 total player-turns** (~5–6.5 rounds) for Industry-involved games; aggro shells 9–11, tall/engine shells 11–14. | Legacy snapshots averaged ~14–15 total player-turns (15.16 in tier-1 historical baseline); move ~2–3 turns faster without requiring turn-3 goldfish kills. |
| Tail / stall | p90 ≤ 16 total turns; avoid games > 18 turns; mirrors not > 18. | Government Shield mirror was ~28–32 turns with ~22% deck-outs in historical baseline; Industry must not reproduce a defensive stall. |
| Deck-out rate | < 2% of Industry games; no deck-out mirror pattern. | Legacy 40-card decks had low deck-out overall except Shield/long mirrors; over-draw engines risk recurrence. |
| First-player rate | 48–55% target; 40–60% hard screen. | Legacy first-player edge was ~57–59% in historical snapshots; monitor after core reset. |
| Unit presence | Industry should have 2+ Units on board by end of own turn 2 in most games, and a token/counter conversion online by own turn 3–4. | Prevents "draw engine, do nothing" starts; reinforces unit-forward identity. |
| Closing window | Industry games end by own turn 5–7 via combat/direct reach; no pure decking plan. | Legacy games ~7–8 own turns; marginal speedup requested by designer. |

These are **Proposed** planning targets, not balance rules; life total, starting
capacity, draw rules, and combat math from the core reset will shift them.

### 4.4 How Industry closes games

Industry has **no native evasion** in this package, so it must close through board
interaction and conversion:

1. **Wide alpha strike:** tokens + real Units + one-shot team power Directive + Operate
   to crew through blockers. This is the aggressive path: 3–5 attackers by own turn 4–5.
2. **Tall construct + clearing:** load counters onto one Unit via Refit/Overhaul and clear
   blockers with a removal Directive or pin/attack support from a coalition partner.
   Because blockers can chump a tall unit, tall decks must include 2–3 clearing/reach
   slots, not just one giant Unit.
3. **Infrastructure reach:** a repeatable, once-per-turn Infrastructure ability that pays
   mana + commits a Unit to deal direct damage to each opponent (e.g., Pressure Stack).
   This gives Industry a way to finish through board stalls without life-drain keywords
   and without Shield-like defense. Infrastructure can be destroyed, so it is fair
   counterplay.
4. **Resource conversion advantage:** Overhaul and processing rebuilds generate a
   steady stream of cards and counter bodies; grind wins by converting every spare token
   and processed card rather than by ramping into an unanswerable single spell.

### 4.5 Legacy anti-patterns explicitly avoided

- **Passive non-processing ramp snowball:** old Overclock/Halden/Salvage/Rolling Overtime
  packages produced capacity plus available mana, letting Industry out-tempo and out-scale
  every faction. This reset prints no repeatable capacity engine in Industry; capacity is
  earned through Unit processing or temporary generic cost reduction (Operate), which
  costs bodies' combat turns.
- **Net-free "draw + ramp + extra processing" engine activation:** old Assembly Line was
  the measured root cause of Industry dominance. No equivalent repeatable activation.
- **Static team-wide stat auras:** replaced by triggered/targeted counters, temporary
  one-shot pumps, and token bodies that can be interacted with.
- **Unbounded token loops/free blockers:** old token-death replacement and token-only
  Operations could create floods; reset guards are nontoken filters, once-per-turn
  triggers, defined create-vs-deploy events, and no Industry death-trigger engine.
- **Zero-interaction low tier:** low-tier card pools must not consist solely of engines
  with no removal/reach, which caused polarized matchups in historical starters.
- **Defensive Shield-style stalling:** Industry's defense is bodies/blockers and
  finishing reach, not persistent damage prevention; games should end, not deck out.

---

## 5. Leaders, Doctrines, and archetype shells

All names, costs, stats, and amounts below are **Proposed** placeholders for playtest,
not final content. Cost notation is illustrative bands: Low ≈ 1–2 mana value, Mid ≈ 3–4,
High ≈ 5+; exact generic/pip splits await the reset cost model.

### 5.1 Leaders (3 concepts)

Leaders are primary-faction only (Established) and should create distinct strategies,
not stat boosts. Proposed working names and texts:

#### Leader 1 — Foreman Kessa Vane, "The Shift" (wide / token conversion)

- **Cost/stats:** Low–Mid (≈3), 2/3. **Faction:** Industry (primary only).
- **Text:**
  - The first time each turn one or more token Units enter under your control, put a
    `+1/+1` counter on target friendly Unit.
  - **Development:** Pay 1 Industry and commit a friendly Unit you control: create a 1/1
    Worker token. (Once each turn.)
- **Strategy:** Tokens are both bodies and counter engines. Kessa turns Assemble
  triggers and token Directives into permanent counter growth on real attackers;
  committing a Unit (including Kessa or a Worker) trades combat for more bodies.
- **Why not just a stat boost:** She requires token events and commit decisions; opponents
  can kill her, remove the token outlets, or attack into committed workers.
- **Best pairings:** Mass Production; token-heavy Directives; Assemble Units; Overhauled
  token→counter conversion cards. Works in coalition with Military (token + formation)
  and Government (token + Infrastructure engines) — with loop/stall tests.

#### Leader 2 — Master Artificer Brann, "The Blueprint" (tall / counters)

- **Cost/stats:** Mid (≈4), 2/4. **Faction:** Industry (primary only).
- **Text:**
  - The first time each turn you put one or more `+1/+1` counters on a friendly Unit,
    draw a card.
  - **Development:** Commit this Leader: Put a `+1/+1` counter on another friendly Unit.
    (Once each turn.)
- **Strategy:** Brann turns counter placement into card flow and gives a repeatable
  (but combat-costly) counter source. He rewards Refit/Overhaul sequencing and tall
  chassis; the card draw helps find the next chassis or interaction.
- **Why not just a stat boost:** Card draw is gated on putting counters (not moving
  them), once per turn; committing Brann prevents attacking/blocking, so each support
  turn has a cost.
- **Best pairings:** Artificer Guilds; Refit/Overhaul Units; Fitting Floor/Reclamation
  Crucible. In coalition, pair with Underworld sacrifice/recovery or Government
  protection/removal; avoid stacking with partner counters that trivially trigger draw
  multiple times.

#### Leader 3 — Director Maren Holt, "The Works" (processing / stockpile engine)

- **Cost/stats:** Mid (≈4), 2/4. **Faction:** Industry (primary only).
- **Text:**
  - The first time each turn you process one or more Unit cards, create a 1/1 Worker
    token.
  - **Development:** Pay 2 Industry: Move a Unit card from your Processing Zone to your
    hand. (Once each turn.)
- **Strategy:** Holt makes the shared processing action produce a body and lets Industry
  reclaim stockpiled Units at the cost of capacity, either to redeploy them or to feed
  Overhaul/processing-zone payoffs. She is the bridge between unit-forward processing
  and board presence.
- **Why not just a stat boost:** Requires new `card_processed` trigger semantics and
  meaningful choices about when to give up capacity for a card/body; she is a slower
  engine leader that rewards planning but not passive stalling.
- **Best pairings:** Circular Works; Overhaul Units; Reclamation Gantry/Pressure Stack;
  Underworld (reuse recovered/sacrificed bodies) or Government (Infrastructure engines,
  defensive cover). Watch her with token doublers; keep triggers first-time-per-turn.

**Leader design note:** Each Leader maps to one of the three archetype axes (wide,
tall, engine) without being locked to one Doctrine. The 3×3 Leader/Doctrine grid should
be tested for viable combos; Kessa+Mass Production, Brann+Artificer Guilds, and
Holt+Circular Works are intended entry points, not the only viable pairings.

### 5.2 Doctrines (3 concepts)

Each Doctrine combines a persistent strategic effect and a meaningful once-per-turn
activated ability (Established structure), with no static team-wide stat aura.

#### Doctrine 1 — Mass Production (token output)

- **Persistent:** The first time each turn you create one or more token Units, create an
  additional 1/1 Worker token.
- **Activated ability:** **Development:** Pay 1 generic and 1 Industry and commit a
  friendly Unit you control: create two 1/1 Worker tokens. (Once each turn.)
- **Strategic effect:** Converts a committed body + mana into more bodies; extra first
  token rewards any token source, not just Assemble. Strong with Kessa, Weak with none.
- **Tradeoff / risk:** Committed labor can't block; token floods are vulnerable to AoE
  and board-clearing Directives. No passive ramp or team damage.

#### Doctrine 2 — Artificer Guilds (counter growth)

- **Persistent:** The first time each turn you put one or more `+1/+1` counters on a
  friendly Unit, put an additional `+1/+1` counter on that Unit. (If an effect places
  counters on several Units at once, choose one of those Units to receive the extra
  counter; once per turn.)
- **Activated ability:** **Development:** Pay 1 Industry: Put a `+1/+1` counter on target
  friendly Unit. (Once each turn.)
- **Strategic effect:** Slower, visible tall growth; turns every Refit/Overhaul/Fitting
  Floor/Apprentice Fitter into extra value and supports Brann's draw engine.
- **Tradeoff / risk:** No board presence by itself; relies on having Units and keeping
  them alive. Exile/bounce/sacrifice removes all counters invested. Counter movement
  (Refit) is not "putting" counters, so it does not double-trigger this Doctrine.

#### Doctrine 3 — Circular Works (processing-zone reclaim / closed loop)

- **Persistent:** The first time each turn a card leaves your Processing Zone, put a
  `+1/+1` counter on target friendly Unit.
- **Activated ability:** **Development:** Pay 2 Industry: Move a Unit card from your
  Processing Zone to your hand. If you do, create a 1/1 Worker token. (Once each turn.)
- **Strategic effect:** Rewards Overhaul and reclaim effects: each card pulled out of
  processing becomes a counter and, via the activation, a token; the returned card can
  be redeployed or reprocessed later. Enables Holt/Overhaul midrange engines.
- **Tradeoff / risk:** Explicitly trades capacity for cards/tokens/counters; overusing
  it shrinks future turns and can leave the player unable to deploy top-end cards.
  Requires at least one processed card; opponent can pressure by killing Infrastructure
  or racing before the engine comes online.

### 5.3 Example archetypes and card concepts

Card concepts are illustrative only (working names, rough bands, Proposed texts). Each
deck has Units as the largest card type and includes removal/reach so it can actually
close games.

#### Archetype A — "Second Shift" (wide tokens, aggressive-midrange)

- **Leader:** Foreman Kessa Vane. **Doctrine:** Mass Production.
- **Game plan:** Go wide early with cheap Units and Assemble; turn token arrivals into
  counters via Kessa; commit spare tokens/units to Assembly Bell or crew costs; finish
  with Rush Order + team attack or Smokestack Battery reach.

| Card (working name) | Type | Band / stats | Proposed text and combo role |
| --- | --- | --- | --- |
| **Line-Hand** | Unit | Low / 1/1 | **Assemble 1.** Cheap engine; process it if you need capacity, deploy it if you can protect it. |
| **Beltbreaker** | Unit | Mid / 3/2 | **Operate 1.** Turns a spare Worker into a cheaper deployment; attacks well with Kessa counters. |
| **Shift-Captain** | Unit | Mid / 2/3 | When this enters, create a 1/1 Worker token. Value body; triggers Kessa and Mass Production. |
| **Assembly Bell** | Infrastructure | Mid | At the start of your turn, you may commit a friendly Unit you control. If you do, create a 1/1 Worker token. (Production line with a labor cost.) |
| **Smokestack Battery** | Infrastructure | Mid | **Development:** Pay 1 generic and commit a friendly Unit you control: deal 1 damage to each opponent. (Once each turn.) Reach/anti-stall; uses spare Workers. |
| **Rush Order** | Directive | Mid | Create two 1/1 Worker tokens. Friendly Units get +1 power until end of turn. Alpha-strike/one-shot payoff (not a static aura). |
| **Demolition Order** | Directive | Mid | Deal 3 damage to target opposing Unit. Interaction to clear a blocker for the alpha strike. |
| **Rivet Snare** | Operation | Low | When you are attacked, create two 1/1 Worker tokens. Pre-invested defense; tokens can block immediately under default rules. |

- **Play pattern:** Turn 1–2 deploy cheap Units or process + cheap Unit; turn 3 land
  Assembly Bell/Shift-Captain; turn 4+ use Kessa + Mass Production to grow counters while
  making Workers; Rush Order/Demolition Order clears the way; Smokestack Battery turns
  unused Workers into reach.
- **Coalition value:** Military secondary adds formation/removal for token alpha;
  Government secondary adds Infrastructure payoffs/Shield protection (watch stalls);
  Commerce secondary adds value/draw (watch token-draw deck-out); Underworld secondary
  adds sacrifice outlets/removal (watch sacrifice loops).
- **Weakness to watch:** Token flood with Kessa can snowball; keep token counts bounded,
  test AoE availability across factions, and ensure tokens do not trigger deploy-only
  payoffs.

#### Archetype B — "Master Works" (tall counters, midrange)

- **Leader:** Master Artificer Brann. **Doctrine:** Artificer Guilds.
- **Game plan:** Build a few durable Units, stack `+1/+1` counters through ETB and
  Infrastructure, move counters onto the best chassis with Refit, refuel with Overhaul,
  and clear blockers with removal. Brann converts the first counter each turn into cards.

| Card (working name) | Type | Band / stats | Proposed text and combo role |
| --- | --- | --- | --- |
| **Apprentice Fitter** | Unit | Low / 1/2 | When this enters, put a `+1/+1` counter on another target friendly Unit. Early trigger for Brann/Artificer Guilds. |
| **Rivet Golem** | Unit | Mid / 2/3 | **Refit 2.** Moves up to two `+1/+1` counters; can strip a small unit or load a new chassis. |
| **Overhauled Engine** | Unit | High / 3/4 | **Overhaul 2.** Returns up to two processed cards for +2/+2 (trades capacity for cards and height). |
| **Works Colossus** | Unit | High / 5/5 | **Operate 2.** Flagship finisher; crew with spare Workers/Units to deploy ahead of curve. |
| **Fitting Floor** | Infrastructure | Mid | **Development:** Pay 1 Industry: Put a `+1/+1` counter on target friendly Unit. (Once each turn.) Repeatable but mana-costed growth. |
| **Jury-Rig** | Directive | Low–Mid | Put a `+1/+1` counter on target friendly Unit. If it has three or more `+1/+1` counters, draw a card. Rewards tall thresholds; uses counter-count condition. |
| **Counterweight Snare** | Operation | Mid | When you are attacked, put a `+1/+1` counter on target friendly Unit. It gets +2/+2 until end of turn. Defensive trap that also advances tall plans. |

- **Play pattern:** Turn 1–2 Apprentice Fitter/Fitting Floor; turn 3–4 Rivet Golem with a
  loaded chassis; Brann draws on counter placement; overhauls convert late processed
  stock into cards/counters; Operate/removal clears the path for a large attacker.
- **Coalition value:** Military secondary adds attack support/removal; Government
  secondary adds protection/infrastructure (Shield can cover the tall unit but watch
  stall); Commerce secondary adds card flow/value; Underworld secondary adds
  sacrifice/recovery/removal (watch blink/sacrifice loops on Refit/Overhaul).
- **Weakness to watch:** Tall Unit gets chumped or removed/exiled; deck must include
  removal/reach; counter snowball with Brann needs testing; ensure Refit moves don't
  trigger "put" payoffs.

#### Archetype C — "Circular Works" (processing-zone engine, midrange/attrition-to-reach)

- **Leader:** Director Maren Holt. **Doctrine:** Circular Works.
- **Game plan:** Process early and often for capacity; use Overhaul units and
  processing-zone payoffs to turn stockpiled cards into tokens/counters/cards; use
  Reclamation Gantry/Circular Works triggers for incremental advantage; Pressure Stack
  converts spare bodies into direct damage to end stalled games.

| Card (working name) | Type | Band / stats | Proposed text and combo role |
| --- | --- | --- | --- |
| **Reclamation Crew** | Unit | Mid / 2/3 | **Overhaul 1.** Simple stockpile converter; triggers Circular Works when it pulls a card. |
| **Stockpile Runner** | Unit | Low / 1/1 | When this enters, if you own a card in your Processing Zone, put a `+1/+1` counter on target friendly Unit. Rewards keeping (not emptying) processed stock. |
| **Gantry Hulk** | Unit | High / 4/4 | **Overhaul 2.** Payoff body for reclaim engines; turns capacity reserve into cards and height. |
| **Reclamation Gantry** | Infrastructure | Mid | Once each turn, when a card leaves your Processing Zone, create a 1/1 Worker token. Converts Overhaul/reclaim into boards. |
| **Pressure Stack** | Infrastructure | Mid | **Development:** Pay 1 Industry and commit a friendly Unit you control: deal 1 damage to each opponent. (Once each turn.) Reach/inevitability; weak to Infrastructure removal. |
| **Emergency Requisition** | Directive | Mid | Move up to two cards from your Processing Zone to your hand. Put a `+1/+1` counter on target friendly Unit for each card moved this way. Burst reclaim; remember capacity loss. |
| **Demolition Order** | Directive | Mid | Deal 3 damage to target opposing Unit. Clears blockers/tall threats; shared interaction slot. |
| **Standby Shift** | Operation | Mid | When you are attacked, create a 1/1 Worker token and put a `+1/+1` counter on target friendly Unit. Defensive bridge. |

- **Play pattern:** Process a redundant Unit on turn 1–2; deploy Stockpile Runner or
  Reclamation Crew; activate Holt/Doctrine to pull processed cards (trading capacity for
  cards/tokens/counters); layer Overhaul + Circular Works/Gantry for a mid-game engine;
  Pressure Stack turns spare Workers into damage while real Units hold the board.
- **Coalition value:** Government secondary adds Infrastructure support/protection;
  Commerce secondary adds value conversion/draw (watch capacity/ramp overlap); Military
  secondary adds removal/closers; Underworld secondary adds sacrifice/recovery and cheap
  bodies (watch loops). Industry as primary should still be the production engine, not a
  pure control shell.
- **Weakness to watch:** Over-reclaiming shrinks capacity and can leave the deck unable
  to deploy high-cost Units; engine requires multiple pieces (Leader + Doctrine +
  Overhaul/Gantry) and is vulnerable to Infrastructure/Unit removal before it stabilizes.
  Do not let Circular Works + Gantry + Holt become a slow, non-interactive stall; test
  game length and ensure reach closes.

#### New-mechanic card concepts (experimental, one per new layer)

These are not required in the first playtest wave. They show how the bolder §2.3 primitives
would feel on actual cards; each is an optional pilot to validate before adopting the
layer broadly.

| Card (working name) | Type | Band / stats | Proposed text | New primitive exercised |
| --- | --- | --- | --- | --- |
| **Rigging Order** | Directive | Low | Create a `+1/+1` Augment token attached to target friendly Unit. Draw a card. | PC-8 Augment attachment, PC-7 token profile, PC-9 attach trigger; pairs with Rig N. |
| **Foundry Reliquary** | Infrastructure | Mid | Whenever you deploy a non-token Unit, put a Build counter on this. When it has three or more Build counters, remove them and create two 1/1 Worker tokens. | PC-10 typed Build counters, PC-4 filters, threshold trigger. |
| **Overbuilt Prototype** | Unit | Mid / 3/3 | When this enters, put two `+1/+1` counters on it and mark it Strained. At the end of your next turn, sacrifice it. | PC-16 Strained status, PC-1 counters, delayed trigger; risky burst finisher. |
| **Scrap Line** | Directive | Low | As an additional cost to play this, scrap a token Unit or an Augment. Draw two cards and create a 1/1 Worker token. | PC-11 Scrap cost, PC-7 token profile; converts spare assets without graveyard recursion. |

Pairing guidance: **Rigging Order/Rig N** and **Augments** fit Archetype B (tall/gear);
**Foundry Reliquary/Build counters** fit Archetype C (engine) and any token-heavy shell;
**Overbuilt Prototype/Strained** fits Archetype A or B as a burst closer; **Scrap Line**
fits Archetype A/C and can turn excess Workers or unattached Augments into cards. These
pilots should be evaluated only after the baseline four-keyword game is stable, and only
if the core spike adopts the corresponding primitive.

### 5.4 Coalition value matrix (Industry primary and secondary)

Dual-faction cards are optional (Established); the hooks below are identities for
future dual-faction cards, not requirements. Keywords remain generic and may appear on
partner cards as well as dual cards.

| Partner | Industry primary (organization + partner contribution) | Partner primary (partner + Industry contribution) | Integration hook / risk |
| --- | --- | --- | --- |
| **Military** | *Military-industrial combine:* Industry supplies bodies, tokens, counters, and production Infrastructure; Military adds formation/attack coordination, removal, and closing pressure. | *Military-driven industrial development:* Military supplies command/combat structure; Industry adds replacement bodies, Operate discounts for heavy units, Refit upgrades, and processed recovery of fallen units. | **"Field Refit" / "Munitions Works"** dual: transfer counters or crew a military engine. Risk: token/Formation stack snowball; test cross-token triggers and removal density. |
| **Commerce** | *Industrial combine:* Industry produces assets/bodies; Commerce adds contracts, card flow, and value extraction (not raw capacity ramp). | *Commercial enterprise using production:* Commerce supplies capital/relationships; Industry supplies productive assets, bodies, counters, and processed stockpile recovery. | **"Chartered Foundry" / "Piecework Contract"** dual: convert produced tokens/assets into value. Risk: draw + token/ramp snowball and deck-out; keep Commerce's value extraction distinct from Industry's conversion. |
| **Government** | *State-directed industry:* Industry builds productive works; Government adds authority, protection, regulation/removal, and Infrastructure synergy. | *Government with industrial capacity:* Government supplies institutions/defense; Industry adds a proactive unit clock and works that produce bodies/damage. | **"Crown Works" / "Public Works Directorate"** dual: Infrastructure that makes tokens or converts labor. Risk: Shield + token production stalls; avoid Industry defense engines and add reach. |
| **Underworld** | *Shadow industry:* Industry makes bodies/components; Underworld adds cheap labor, sacrifice outlets, graveyard recovery, and sabotage/removal. | *Criminal industrial syndicate:* Underworld supplies illicit networks/cheap units; Industry supplies equipment/counters, crew discounts, and processed-zone stockpiles. | **"Chop Shop" / "Racket Foundry"** dual: sacrifice a token for counters/effects or recover a processed unit. Risk: sacrifice/graveyard/blink loops with Refit/Overhaul; require nontoken/once-per-turn guards and test. |
| **Mono Industry** | Fully playable without a partner; must include 2–3 main-deck interaction/reach cards and direct Infrastructure damage to compensate for weaknesses. | — | Weak to exile/bounce/removal and non-unit threats; no Shield/defense engine; do not assume a splash. |

---

## 6. Weaknesses, counterplay, risks, and guardrails

### 6.1 Meaningful weaknesses and counterplay

| Weakness | How opponents exploit it | What keeps it fair |
| --- | --- | --- |
| **Board dependence** | Remove key engine Units/Infrastructure before they produce value; attack into committed workers; force blocks. | Engines cost mana/cards and have modest toughness; no hexproof/shroud; Assemble requires a start-of-turn window. |
| **Fragile tokens** | AoE/attack-trigger effects, ping effects, multi-blocking, and board clears punish wide token boards. | Tokens are 1/1 vanilla; generated at a rate limited by commit costs/once-per-turn triggers; every faction should have access to some AoE/removal in low tiers. |
| **Counter investment** | Bounce/exile/sacrifice/removal on a loaded Unit erases its counters (Proposed: counters leave with the battlefield card); chump blockers neutralize tall units. | Counters are visible; Industry must spend cards/actions to rebuild; removal and reach stay valuable. |
| **No native evasion/reach identity** | Chump-block tall units indefinitely; ignore defensive boards; race with evasion or direct damage. | Industry spends deck slots on Directives/Infrastructure reach; no life-drain keyword; mono Industry must pay opportunity cost for interaction. |
| **No hard control/defense** | Opponent's engines/Operations go unanswered; Industry cannot easily remove non-unit threats; opponent can race or stall. | Coalition partners supply hard removal/protection; generic removal/Operation-hate exists in core pool; Industry's clock must pressure. |
| **Commit tension** | Pressuring Industry forces it to choose between blocking/attacking and producing tokens/crewing; killing a committed source before it readies is efficient. | Commit costs are public and occur at a clear timing; Industry can diversify across multiple bodies/engines. |
| **Capacity-loss cost of Overhaul** | Returning processed cards can shrink future turns; Debt/tempo attacks can punish greedy reclaim while mana is tight. | Overhaul is optional ("up to N"); players can keep a reserve; capacity is restored if a returned Unit is reprocessed. |
| **Upgrade/Augment vulnerability (if adopted)** | Destroy, detach, steal, or blank attached Augments; kill the host so its attached token Upgrades leave play; strip a fully rigged Unit before it attacks. | Augments are visible, have an explicit host-leaves cleanup, and can be removed by generic interaction; Rig N creates only 1–2 per card; no hidden attachment state. |
| **Progress clocks (Build/Charge counters)** | Destroy the Infrastructure or race before the threshold cashes out; the engine is telegraphed by public counters. | Counters are public and threshold effects are finite (remove counters on trigger); keep counters on a small number of pieces and cap per-turn counter placement. |
| **Experimental status/zone drag** | Strained/Overbuilt burst Units are easy to chump-block or remove before their delayed sacrifice; Stockpile/Crewed engines can become slow and fiddly if overused. | Pilot one or two cards at a time; Strained Units are aggressive closers with a visible expiration; Stockpile stays small and face-up; cut any layer that does not improve decisions within target game length. |

### 6.2 Exploits, loops, and guardrails

| Risk | Scenario | Guardrail / test requirement |
| --- | --- | --- |
| **Token replacement/death loops** | A token dies → card creates another token → repeats; or "when a Unit is destroyed/enters" triggers on tokens. | Tokens are **not** deployed; death payoffs must specify `nontoken` or once per turn; no Industry death-replacement engine by default. Legacy `Spare Parts` needed a nontoken condition; keep that regression test pattern. |
| **Token-draw/entry chain** | Assemble/Mass Production creates tokens that each trigger an enter payoff for cards or counters unboundedly. | First-time-per-turn triggers on Kessa/Mass Production/Leader effects; token entry is "enters," not "deploy"; test with multiple simultaneous token creators. |
| **Overhaul + bounce/blink/reprocess loop** | Repeat ETB on an Overhaul unit via blink/bounce to keep returning processed cards for counters/cards; or reprocess returned cards indefinitely. | Each return loses capacity; counters removed when unit leaves battlefield; test coalition blink/bounce; if needed, specify "when this enters from your hand" or once-per-turn on Overhaul. Do not allow returning cards without capacity loss. |
| **Operate cost cheating** | Tokens/cheap Units crew an expensive card far ahead of curve; summoning-sick tokens crew the turn they are made; committed helpers still somehow block or trigger attack effects. | Only ready, non-summoning-sick Units can be committed as cost (Proposed); generic cost only; floor 0; max N; atomic validation; committed units cannot block/attack that turn; test with Assemble + Operate on the same turn. |
| **Counter "put vs. move" double-dipping** | Refit moves a counter and triggers Brann/Artificer Guilds as if a counter were put. | Distinct events; move counters does not trigger put-counter payoffs; test with multiple Brann/doctrine triggers. |
| **Refit/Overhaul tied to token abuse** | Token copies with Refit/Overhaul enter repeatedly, moving counters or reclaiming for cheap. | Tokens can carry counters but keyword assignment stays on printed cards; created tokens use token profile (initially blank 1/1); no token copies of keyword cards without explicit design; test any copy effects. |
| **Mass Production + Kessa + multiple token sources** | Extra token each turn triggers Kessa counter each turn; too much value for low mana. | Once-per-turn caps; tokens must be commit/mana-gated; simulation against removal; tune N/cost. |
| **Reclamation Gantry + Circular Works + Holt engine** | Multiple "leaves processing" triggers per Overhaul create tokens + counters + cards, potentially stalling out with too much value. | Each trigger once per turn; returning cards costs capacity; test game length and board states; add cost/limit to Gantry or Doctrine activation if it dominates. |
| **Infinite loops** | Generally impossible with finite cards/mandatory capacity loss, but blink/sacrifice/zero-cost recursion in coalitions could create loops. | Closed-vocabulary guardrails: finite once-per-turn triggers, nontoken conditions, no zero-cost repeatable reclaim; engine fuzz/loop tests on all keyword compositions and coalition cards. |
| **Determinism / hidden info** | Player choices from processed pile or commit helpers could leak hidden information or depend on player order. | Processing Zone, battlefield, and counters are public; commit selections public; Overhaul choice is public; no random selection; all choices validated atomically. |
| **Augment loop/cleanup abuse (if adopted)** | Rig N / attachment-moving effects repeatedly create or bounce Augments; host leaves while attachments have delayed triggers; attachment counts become unbounded. | Max attachments per host (suggest 2–3); host-leaves cleanup explicit; attached tokens vanish with host; `upgrade_attached` once-per-turn payoffs; no copying Rig cards/tokens without explicit design; test blink/bounce/stolen-host scenarios. |
| **Build / Charge counter loops** | Deploying tokens repeatedly adds Build counters; removing counters triggers creation of more tokens that re-trigger the same counter engine; cost reduction via Charge counters loops. | Non-token deploy filter (PC-4), counter placement once per turn or per event, threshold removes all counters, no refund loops; test with Assemble/Mass Production token generation. |
| **Scrap cost & token death triggers** | Scrapping tokens/Augments triggers "when a Unit dies/enters" payoffs repeatedly; Underworld sacrifice payoffs chain with Industry spare tokens. | Scrap is not destruction; tokens never enter Graveyard; use once-per-turn triggers, nontoken conditions, and finite costs/targets; cross-faction loop tests. |
| **Strained / delayed-sacrifice edge cases** | Unit leaves play or loses Strained before delayed trigger; blink resets status; delayed trigger tries to sacrifice a token or missing card. | Delayed trigger binds to the specific battlefield instance/card; fizzles if it has left play; Strained travels with the card only while on battlefield; explicit cleanup test. |
| **Stockpile zone leaks (if adopted)** | Cards enter Stockpile and never leave; opponents cannot see what is coming; hidden ordering; eliminated-player cleanup leaks state. | Stockpile is public face-up, ordered/unordered as a public set, capped size, explicit deploy/discard/scrap destinations, eliminated-player cleanup, serialization/hash visibility tests. |
| **Crewed status confusion (if adopted)** | Crewed Unit still blocks/attacks or counts for combat payoffs; Works leaves and crew remains stuck; crew reassignment each turn is ambiguous. | Crewed is distinct from committed/attack state; Assign only in Development; Works leaving returns Unit to ready-or-committed state defined globally; avoid shipping Crewed if commit-as-cost already covers the fantasy. |

### 6.3 Balance and pacing risks

- **Overhaul may be too strong in the late game.** Returning 2 cards for +2/+2 at little
  practical cost could make every Overhaul Unit a must-play. Temporary assumption: keep
  Overhaul at N=1 on common Units, N=2 only on high-cost elite Units; test with two seed
  banks and consider "if you moved one or more cards" flat +1/+1 if N=2 is too swingy.
- **Operate may enable explosive turns with tokens.** It is intended to reward wide
  boards, but token + Operate can jump a turn ahead. Keep Operate on high-cost cards,
  cap N, and test against removal/board clears; do not put Operate on cheap card-draw or
  board-wide payoffs.
- **Assemble may stall games.** If dedicated token-makers sit back and make blockers
  every turn while the opponent cannot break through, games lengthen. Balance levers:
  low toughness on Assemble bodies, tokens enter committed/can't block as an optional
  rule, direct reach cards (Pressure Stack/Smokestack Battery), and mandatory attack
  pressure. Target p90 and mirror length gates catch this.
- **Kessa/Brann/Holt engines may be too resilient or too fragile.** They have no built-in
  protection; test removal-heavy and aggro matchups. If decks must include the Leader to
  function, the reset may need Leader redeploy rules/Doctrine fallback; do not give
  Industry hexproof.
- **Token flood and board complexity.** Many 1/1 tokens plus counters can clutter the
  board and make UI/AI play slow. Keep token generation rates modest (Assemble 1–2,
  Mass Production extra 1, Infrastructure 1/turn) and cap once-per-turn triggers.
- **Interaction gap.** Legacy tier-1 pools had 0 Directives and 0 permanent/Operation
  interaction, which caused extreme matchups (e.g., Industry-Commerce 90.6% in one
  historical baseline) and made stacked Operations unanswerable. The reset must include
  low-tier interaction/reach for Industry and generic answers for all factions;
  Industry's removal should be Directives/Units, not a keyword.
- **Cost model and keyword pricing.** Legacy keyword prices were hand-tuned separately
  from identical ability templates (ratios 1.34×–6.51×) and the model ranked factions
  inversely to observed strength. Price these keywords from their **composed primitive
  effects** (including commit cost, capacity-loss cost, and generic reduction) with a
  single documented multiplier if needed; do not create a second hidden price table.
- **First-player / turn-order edge.** Operate/token starts can amplify a first-player
  advantage; monitor 48–55% target and core reset's first-player compensation. Avoid
  printing free/cheap immediate token bursts on turn 1.

### 6.4 Complexity budget

The reset allows new mechanics, but a five-faction Gen-1 set cannot absorb every new
state at once. Stage the new support in three layers:

- **Baseline layer (ship with core four keywords):** named `+1/+1` counters with
  add/move/count/cleanup; commit-as-cost; generic cost variation; `enters_battlefield`/
  `card_processed`/`card_left_processing` events; trigger filters; counted up-to-N
  processed movement; token profiles (PC-1 to PC-7). These are reusable across factions and
  compact: **four keywords**, each one trigger/cost + one effect, no nested keywords, no
  per-card code.
- **Second-wave layer (pilot concurrently, adopt if UI/engine budget permits):** typed
  Build/Charge counters, Upgrade/Augment attachments (and therefore the optional **Rig N**
  experimental fifth keyword), Scrap cost/action, dynamic quantities, modal choices,
  Crewed/Assigned status, public Stockpile/Works zone, Strained/Overbuilt status, and
  delayed triggers (PC-8 to PC-16). Do **not** ship all of these at once: pick at most
  one or two new layers for the first Gen-1 build and test them behind the shared
  closed-vocabulary schema. Rig N is an optional fifth keyword, not required for the four
  core keywords to work.
- **Cost/rules footprint:** commit-as-cost, an additional-cost generic discount, and a
  single flexible counter system cover most of the identity. Attachments and Stockpile
  are the two largest additions (attachment state/UI vs. a new public zone with cleanup
  and deploy-from-zone rules); treat each as a deliberate engine-spike decision.

Per-card complexity guidance:

- **Overhaul's multi-select** is the heaviest baseline UI/decision point; keep N small
  (1–2) initially and make it optional ("up to"). AI must value each return against
  future capacity/resource loss, not just immediate counters.
- **Operate's prompt** shows only ready eligible Units, caps at N, and explains the
  generic-only discount; no hidden choices.
- **Rig/Augments** need clear host-attached rendering, max attachment count per host, and
  cleanup rules before any broad card set uses them; test with 1–2 cards first.
- **Stockpile/Works zone** must stay small, face-up/public, and single-purpose (in-
  production Items/Units/Upgrades). If it starts competing with the Processing Zone for
  the same cards or needs hidden order, cut it. It is explicitly **not** required for
  Industry to function.
- **Baseline uses no new zones, no hidden information, no random choices, no per-card
  code.** All parameters are data: `N`, `token_profile`, `augment_profile`, counter type,
  filter condition IDs. If the exploratory Stockpile zone is adopted, it must retain
  public visibility and deterministic cleanup so replay/hash testing stays intact.

### 6.5 AI, telemetry, and testing requirements (to carry to implementation)

- **Bot coverage first:** before tuning numbers, the reset bot must score token creation,
  counter placement/movement/consumption, commit-as-cost, Operate discounts,
  processed-pile returns, self-sacrifice/token conversion, and **if adopted** Augment
  attachment/assignment/value, Build-counter thresholds, Strained risk, Stockpile
  contents, and Crewed assignments. Historical bots ignored new-mechanic ops, making
  them look unplayed; do not repeat that. Keep deterministic bot policy IDs in reports.
- **Required telemetry:** tokens created (by source), counters added/moved/removed/consumed
  (by type/source), Units committed as cost (Assemble/Operate/abilities), generic cost
  saved by Operate, processed cards returned and capacity lost, Infrastructure
  activations, Overhaul trigger counts, game end reason, deck-out share, game length
  distribution; if adopted: Augments created/attached/detached/destroyed, Build counter
  thresholds hit, scrap costs paid, Strained units sacrificed, Stockpile cards
  placed/completed, Crewed assignments.
- **Scenario tests:** every keyword composition (including optional Rig N only if
  adopted), parameter boundaries (N=1,2,max; zero targets; empty Processing Zone/no
  stockpile; no ready Units; summoning-sick Units; no generic cost component), every
  Leader/Doctrine trigger, token vs. deploy semantics, counter cleanup on zone change,
  Refit move-vs-put distinction, attachment cleanup/host-leaves, Build-counter
  threshold/reset, Strained delayed sacrifice, Stockpile completion/cleanup, Crewed
  assignment cleanup, and solo/coalition loops.
- **Balance profiles:** at least two seed banks and paired same-seed A/B vs. a baseline
  faction/deck; test mono Industry and each ordered coalition involving Industry; include
  no-Industry control matchups to check matchup spread, not just faction average. Do not
  rely on a single bot policy for conclusions.

---

## 7. Open questions for designer / synthesis

### 7.1 Proposed recommendations to carry into synthesis (all Proposed)

| ID | Proposal | Rationale / note |
| --- | --- | --- |
| IND-P1 | Adopt the four core keywords **Assemble N, Refit N, Overhaul N, Operate N** as generic compositions in the shared keyword library; optionally pilot **Rig N** as a fifth experimental keyword if the Augment attachment layer is adopted. Industry is initial primary user, not owner. | Satisfies keyword-as-combination requirement; covers wide, tall, stockpile, tempo, and optionally visible gear. |
| IND-P2 | Adopt the **baseline new primitives** in §2.3: named permanent counters with add/move/remove/count (PC-1), commit-as-cost/ready-state actions (PC-2), `enters_battlefield`/`card_processed`/`card_left_processing` events (PC-3), trigger filters (PC-4), counted up-to-N processed movement (PC-5), additional-cost/generic-only cost variation (PC-6), and token profile parameters (PC-7). | Core engine dependencies; explicitly new engine support beyond current vocabulary where needed; shared across factions. |
| IND-P3 | **Replace the legacy capacity-ramp pillar** with productive conversion/throughput: use **no repeatable non-processing capacity gain, no extra processing, no static team auras, no life-drain/damage keywords** in Industry's initial package. | Deliberately discards legacy I-47/Industry ramp identity per designer reset; targets measured snowball failure modes. |
| IND-P4 | Adopt the three Leader and three Doctrine concepts (Kessa/Brann/Holt; Mass Production/Artificer Guilds/Circular Works) as the starting playtest package; names/numbers provisional. | Creates three distinct strategies (wide, tall, engine) with real costs; not bound by prior Leaders/Doctrines. |
| IND-P5 | Use the illustrative 24 Unit / 6 Directive / 6 Infrastructure / 4 Operation shell (range 22–26 Units, or proportional equivalent at another deck size) and ensure low-tier/starter interaction and reach. | Units clearly most numerous; supplies processing consistency; avoids zero-interaction low tier. |
| IND-P6 | Adopt Industry pacing targets of ~10–13 total player-turns for Industry 1v1 games, p90 ≤ 16, with Industry closing by own turn 5–7 via combat/reach, not decking. | "Up pacing a little" vs legacy ~14–15 total turns; calibrate after core reset. |
| IND-P7 | Use guardrails: tokens enter but are not deployed; once-per-turn/first-time triggers; nontoken filters for death payoffs; Refit movement ≠ counter placement; Overhaul only on entering; Operate ready/non-summoning-sick Units and generic only; counters removed on zone change; explicit attachment/zone cleanup if adopted. | Prevents the known token/loop/cost-abuse failure modes; test requirements in §6. |
| IND-P8 | Keep Operations optional and non-essential; deck must function with zero Operations; include 2–3 reach/interaction slots in typical lists. | Established Operations baseline; avoids stall/non-interaction. |
| IND-P9 | Price keywords from their closed-vocabulary compositions, including costs and side effects (commit, scrap, capacity loss, generic-only discount), not separate hand-tuned keyword point tables. | Fixes legacy keyword-vs-template pricing inconsistency and applies to any new primitive added. |
| IND-P10 | Stage new layers: keep combat reach keyword, Augment attachments/Rig N, Build counters, Scrap cost, Crewed status, Stockpile zone, and Strained status out of the **first baseline build** unless the core spike has budget; retain them explicitly as **Proposed second-wave/experimental options** in §2.3–§2.4, not rejected ideas. | Keeps the reset shippable while explicitly permitting bold new mechanics; test one new layer at a time. |
| IND-P11 | **Discard prior Industry faction design decisions** (I-47, I-45, I-60, I-61 and related content/tuning): legacy keywords Overclock/Retrofit/Salvage, old Leaders/Doctrines, old cards/Directives/Operations, capacity-ramp/Retrofit/Salvage identity, static auras, token loops, and legacy cost/tier choices. Keep only the high-level framework and lore. | Explicit reset mandate; this report is a new direction, not a balance patch on legacy Industry. |
| IND-P12 | Pilot up to one second-wave new layer in the first Gen-1 playtest if engineering budget allows; preferred candidates are **Augments + Rig N** (visual gear/attachment layer) or **Build counters** (visible production progress), with the experimental card concepts in §5.3 (Rigging Order, Foundry Reliquary, Overbuilt Prototype, Scrap Line). | Gives the reset a bold mechanical signature without committing to every new state at once; evaluate UI, AI, pacing, and fun. |
| IND-P13 | Use new costs/actions as first-class generic vocabulary where adopted: **commit cost**, **scrap cost**, **generic-only cost modifier**, and optional **Assign/Crewed** or **Scrap** action; do not bury them as per-card special cases. | Makes new mechanics composable and shareable across factions and future keywords. |

### 7.2 Unresolved decisions (designer/core-spike/synthesis)

| ID | Unresolved question | Why it matters | Recommended temporary assumption |
| --- | --- | --- | --- |
| IND-U1 | **Does Industry keep any direct capacity-gain card at all?** (The reset removes capacity ramp as Industry's pillar; this asks whether one bounded exception is wanted.) | Determines whether any Industry card/Leader may touch capacity directly; an exception must not recreate the snowball or blur other factions' economies. | Assume **no** Industry capacity-gain cards in the initial package; capacity comes from processing + Operate cost reduction. If desired, allow at most one one-shot card with a real cost, never a keyword/Leader/Doctrine engine. |
| IND-U2 | **Are named permanent counters (`+1/+1`) approved as a core primitive, with counter movement and counters removed on zone change?** | Refit/Overhaul/tall archetype depend on counters; without them, permanent modifiers are untracked and cannot be moved. | Assume yes (P0); if not, redesign tall plan around temporary modifiers/attachments (higher complexity). |
| IND-U3 | **Does commit-as-cost exist, and can summoning-sick Units be committed as a cost?** | Assemble and Operate depend on it; allowing newly created tokens to crew immediately would change pacing and power significantly. | Assume commit-as-cost exists; summoning-sick Units **cannot** be committed as cost (consistent with current rules). |
| IND-U4 | **What are the exact token creation vs. deployment vs. entry trigger rules?** | Kessa, Assemble, Refit, Mass Production and "whenever you deploy" payoffs all depend on this; token loops are a known risk. | Assume created tokens trigger "enters" effects but **not** `unit_deployed`; tokens cannot be processed; tokens leave play instead of Graveyard. |
| IND-U5 | **Will the reset retain processing rules: processed Unit grants +1 capacity; leaving Processing Zone removes 1 capacity and triggers `processing_left`? Will there be a `card_processed` event?** | Overhaul's cost and Circular Works/Holt depend on these; if processing is redefined, Overhaul needs another cost and Holt may need a new trigger. | Assume core retains processing/capacity-loss and adds `card_processed`; treat as blocking dependency for Holt/Circular Works implementation. |
| IND-U6 | **What is the reset's pacing baseline (life total, opening hand, draw, starting capacity, cost curve, deck size)?** | All pacing/curve targets are relative to these; legacy numbers (30 life, 5-card hand, 40 cards) may change. | Use current 30/5/40 and 10–13 total-turn target for planning; re-baseline after core spike lands. |
| IND-U7 | **Are Assemble/Refit/Overhaul/Operate (and optional Rig) the desired working names, and what token/Augment profile names and identities should Industry use?** | Naming/flavor and token data; low mechanical impact. | Use these working names, 1/1 Worker token, and `+1/+1` Rig Augment profile; finalize names with designer/flavor pass. |
| IND-U8 | **How much native interaction/reach should mono Industry have, and should it be Directives, Infrastructure, or a shared combat-reach keyword?** | Mono Industry must be viable, but too much removal/reach erases its weakness and blurs faction identities. | Assume 2–3 reach/interaction slots via Directives/Infrastructure (e.g., Demolition Order, Pressure Stack); no Industry combat-reach keyword initially; ask synthesis if a generic spill-damage keyword should exist. |
| IND-U9 | **Should Assemble tokens enter ready (can block immediately) or enter committed/cannot block, and does that differ by token profile?** | Affects defensive stalling and token power; legacy noted token blockers arriving immediately. | Assume normal ready + summoning sickness (can block, cannot attack); hold "enter committed" as a balance lever for playtest. |
| IND-U10 | **Should Overhaul trigger only when entering from hand (anti-blink/bounce) or whenever entering?** | Coalition blink/bounce can repeatedly trigger card return/counters; capacity loss may not fully check it. | Assume "when this enters" initially; test blink/bounce coalitions; switch to "enters from your hand" or once-per-turn if loops/dominance appear. |
| IND-U11 | **Should Gen-1 include at least one off-faction card per keyword to demonstrate generic reuse, or keep the initial package primarily Industry?** | The reset explicitly wants keywords not to feel faction-locked; exemplars help, but card budget/other spikes may prefer later spread. | Assume shared library entries are generic immediately and add 1 off-faction exemplar per keyword if the initial set has room; do not call them "Industry keywords." |
| IND-U12 | **How should the keyword library store composed templates in data/schema without creating a scripting language, including new cost/attachment/status primitives?** | Synthesis needs a concrete data shape for parameterized compositions across five faction spikes; new primitives must not become per-card scripts. | Represent each keyword as a named template over closed-vocabulary trigger/cost/effect blocks with typed parameters (`amount`, `token_profile`, `augment_profile`, counter type, cost modifier); no arbitrary formulas/scripts. Separate synthesis/architecture spike should settle schema and validate cross-faction reuse. |
| IND-U13 | **Should token keywords/profiles be allowed to carry `+1/+1` counters, and can keywords appear on token definitions?** | Initial tokens are blank 1/1; Refit can move counters onto tokens if they are Units; allowing keyworded tokens later could complicate cost/balance. | Assume tokens can carry counters (they are Units), but initial tokens have no keywords/abilities; keyworded tokens are future/optional. |
| IND-U14 | **What is the exact keyword cost/value policy for commit, scrap, and capacity-loss costs and generic-only discounts?** | If commit/scrap/capacity-loss costs are priced as free upside, Assemble/Operate/Overhaul/Scrap cards will be undercosted; legacy cost model couldn't explain ramp. | Price costs honestly: value committed body's foregone attack/block, capacity loss, sacrificed token/Augment, and generic-only discount; validate across two seed banks before final numbers. |
| IND-U15 | **Which bold new layers beyond the baseline (PC-1..PC-7) should Gen-1 actually adopt?** Candidates: Augment attachments + Rig N (PC-8), Build/Charge counters (PC-10), Scrap cost (PC-11), Crewed/Assigned status (PC-14), Stockpile/Works zone (PC-15), Strained/Overbuilt status + delayed triggers (PC-16), modal/dynamic quantity support (PC-12/13). | Every layer adds engine/UI/AI/testing cost and changes the game's shared vocabulary; but the designer explicitly permits new mechanics beyond the current engine. | Adopt baseline PC-1..PC-7; pilot **at most one or two** second-wave layers in the first Gen-1 build — recommended first choices: **Augments + Rig N** (visible gear identity) or **Build counters** (production progress). Defer Crewed/Stockpile/Strained until baseline is tested. |
| IND-U16 | **If Augments/attachments are adopted: what are the exact rules for host-leaves cleanup, stacking, detaching/stealing, and whether Refit moves Augments?** | Rig N and Rigging Order depend on attachment semantics; ambiguity causes board-state leaks and loops with bounce/blink. | Use defaults in §3.6: Augments are attached tokens, max 2–3 per host, attached tokens vanish when host leaves or Augment is destroyed/detached; cards that move/detach Augments are explicit; Refit initially moves only counters, with an optional extension to move Augments. |
| IND-U17 | **If a Stockpile/Works zone is adopted: what are its entry/exit rules, size cap, visibility, completion cost, and relation to the Processing Zone?** | A second public storage zone can create redundant zones, slow play, or leak cleanup bugs; it is not needed for the baseline package. | Do not add a new zone initially. If piloted, keep it small (1–3 cards), face-up/public, deterministic, with explicit deploy/scrap/return cleanup; ensure cards do not become processing fodder unobviously. |
| IND-U18 | **Should Industry use commit-as-cost or a persistent Crewed/Assigned status (or both)?** | Both express labor but differ in complexity and tactical texture: commit is one-shot and integrates with combat; Crewed is a persistent machine-worker bond. | Baseline uses commit-as-cost; do not add Crewed simultaneously. Pilot Crewed only if playtest says commit-as-cost feels too transient and the engine can handle status cleanup. |
| IND-U19 | **If Strained/Overbuilt status and delayed triggers are adopted: what are the global delayed-trigger binding and cleanup rules?** | Delayed self-sacrifice can leak state, trigger on the wrong instance, or create feels-bad rules if the Unit blinks/leaves; a generic delayed-trigger engine is a shared primitive. | Keep Strained to 1–2 experimental cards; bind delayed triggers to the exact battlefield instance, fizzle if it left play, and adopt a generic delayed-trigger primitive before scaling. |
| IND-U20 | **Are commit cost, scrap cost, and generic cost modification approved as first-class reusable cost types/vocabulary?** | New costs must be schema-validated, priced, AI-scored, and legal-action-validated once, not reimplemented per card; they also enable other factions' crew/scrap/ritual cards. | Adopt commit cost and generic cost modifier as baseline (PC-2/PC-6); adopt scrap cost with PC-11 if tokens/Augments are consumed as costs. Keep atomic legality checks and deterministic prompts. |
| IND-U21 | **Does the reset want Industry to have a strong shared-mechanic footprint (new primitives used by other factions too) or keep new mechanics mostly in Industry's initial set?** | The shared library needs proof of genericity; but rolling out attachments/Build counters across multiple factions multiplies test scope. | Library definitions are generic from day one; add one simple off-faction exemplar for each adopted keyword/new layer when the initial set has room, instead of locking keywords to Industry. |

---

## Appendix A — Legacy evidence distilled (reference only)

These observations are from the pre-reset Gen-1 repository and balance documentation
(`docs/balance-spikes/*`, `docs/CARD_SYSTEM.md`, `DECISIONS.md`); they are not design
constraints, only warnings and calibration evidence.

| Legacy observation | Implication for reset Industry |
| --- | --- |
| Historical tier-1 Industry cross-faction win rate 75.4% (193–63) with 15.16 average player-turns; current provisional tuning later varied by patch. | Avoid reintroducing a dominant ramp/engine package; new Industry must be tested across two seed banks and matchups, not just faction average. |
| Capacity gain also added available mana; Overclock/Salvage/Halden/Assembly Line produced mana-refunding loops. Removing Assembly Line's capacity component collapsed Industry to 27.1% in one probe; removing its `extra_processing` cut several points. | The old identity was load-bearing ramp. The reset's identity should be unit/token/counter conversion, which is less fragile and more interactive. |
| Legacy keywords were hand-priced separately from equivalent abilities (ratios ~1.3×–6.5×); the cost model ranked factions inversely to observed strength. | Price keywords from compositions; use cost model for consistency, not as a balance oracle. |
| Legacy token loops/blocking issues: Spare Parts needed `destroyed_nontoken`; Counterattack tokens could block immediately; a crude token-aware bot patch changed faction rates dramatically. | Define token entry vs. deploy, nontoken filters, once-per-turn triggers, and bot scoring before tuning. |
| Legacy tier-1 pools had 0 Directives and 0 permanent/Operation removal, producing extreme matchup polarization and no answers to stacked Operations. | Provide low-tier interaction/reach for every faction and test Operation-answer rules; do not let Industry's low tier be all engines. |
| Legacy Government Shield mirrors ran ~28–32 turns with ~22% deck-outs; first-player edge was ~57–59% across historical snapshots. | Target faster games, include reach in Industry, avoid defensive Shield-like engines, and monitor first-player rate. |
| Legacy cards: Foundry Apprentice (Overclock), Assembly Worker (static +0/+1), Fabrication Yard/Retrofit, Spare Parts, Smelter Automaton (Salvage), Power Foundry, Rolling Overtime, Siege Engine, Mass Production, Reclamation Works. | Treat as historical reference only; do not port their templates or numbers. The new package uses different names/compositions, with only Mass Production/Artificer Guilds echoing the brief's illustrative Doctrine concepts. |
