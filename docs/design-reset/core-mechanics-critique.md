# Iron Charter — Core Mechanics Critique & Exploration Spike (Reset Alpha)

**Status:** Adversarial critique / exploration report only. **No existing repository file, rule, content, or test was modified; nothing was committed or pushed.** This is a new report alongside the reset design docs.
**Snapshot:** `main` at `46bb52a` (2026-12-28). Read-only inspection of the cutover worktree (`…\Temp\opencode\ic_cutover\GAME_RULES.md`, merged v0.2 baseline) for the merged rules text only; the worktree was not touched.
**Scope:** The current reset-alpha core mechanics and 65-card experimental pool: resource/processing economy, turn pipeline, combat, 13 keywords, counters/statuses/tokens, Doctrines/Leaders, faction identities, guardrails/caps, and the playtest path.

**Classification (per `DECISIONS.md`):** Established direction (E-01..E-27) and Accepted reset scope (D-01..D-16, G-R1..G-R6, P-01..P-10/P-14..P-16, `LEX`) are cited as such. **Everything in this report that recommends a change, cut, swap, reopen, or experiment is a Recommendation (Proposed), not Accepted.** Where I recommend reopening an accepted decision it is explicitly labeled **Proposed reopen**. Where a point is a factual reading of the repo/code/data it is cited to file/section. The designer said they are not tied to the current mechanics; this report takes that seriously.

**Evidence bases (read/inspected):**
- `AGENTS.md`, `GAME_DESIGN.md`, `DECISIONS.md` (E-01..E-27, P-01..P-17, D-01..D-16, G-R1..G-R6), `docs/design-reset/ROADMAP.md` §2.4–2.5, `grounding-review.md`, `CANONICAL_LEXICON.md` (all sections incl. §8 edge-case register), `GAME_RULES_RESET_DELTA.md`, cutover `GAME_RULES.md` v0.2 table of contents, `FACTION_VISION_OVERVIEW.md`, `reset-alpha-pool.md`, `reset-alpha-initial-screen.md`, `slice-verification.md`, `unit-forward-pacing.md` (targeted), `critique-gameplay.md` / `critique-technical.md` (historical context only).
- Current reset YAML source (`data/generations/gen-01/source/**`), compiled dev bundle (`data/generations/gen-01/compiled/dev/**`), `data/formats/*_reset.json`, `tools/content_lint.py` (caps/complexity/pool rules), `src/core/deck_validation.gd`, `src/core/library_hooks/*`, `src/core/combat_modifiers.gd`/`combat_actions.gd`, `src/core/telemetry_tracker.gd` (metric definitions), `src/ai/heuristic_bot.gd`/`heuristic_combat.gd`/`launch_mechanics.gd`, `src/sim/alpha_smoke.gd`.
- Derived pool statistics computed read-only from the compiled dev bundle (65 cards / 10 Leaders / 10 Doctrines) — cited inline.

**Tiny-n warning:** The only gameplay numbers available are the 260-game initial screen (200 starter, 50 standard, 10 FFA), one deterministic heuristic bot, and 22 slice smoke games (`reset-alpha-initial-screen.md` §6; `slice-verification.md` §6). **They are triage signals, not balance evidence.** This critique uses them only where they agree with structural/card-math analysis, and flags bot artifacts where relevant (e.g., the bot declines Assemble on a 2/2 Line Crew, activates Field Discipline once in 200 starter games, and underuses optional/sink lines).

---

## 0. Executive verdict

**The reset backbone is clean, deterministic, teachable, and worth keeping.** The unit-forward processing economy ("every card is also infrastructure"), the attack/block/exert triage, the Debt/Ward/lose-life split, the one-sentence public counters, and the closed-vocabulary data/registry discipline are all real improvements over legacy. Nothing in this report says "start over on the engine."

**The problem is fun density, not rules hygiene.** The current game is at risk of being **a low-decision, low-surprise, token-clogged arithmetic game** in which five factions play the same economy curve with different stat/trigger riders. That is fixable mostly with content, a few format/config levers, and a small number of rule decisions — without adding subsystems.

**Top problems / risks (in priority order):**

1. **Autopilot card pool (low decision density).** 37/65 cards carry a keyword (43 keyword occurrences, 6 two-keyword cards), and almost all keywords are automatic triggers/stat riders. Only **3 ordinary cards** have an optional choice (`Fire Mission`, `Quiet Knock`, `Call in Favors`); the other 12 `may`/`pay_cost` cards get their optionality from keyword templates (Buyout ×4, Assemble ×3, Warrant ×2, Refit ×4; `Line Crew` carries both Assemble and Refit). Only **2 cards** have a conditional effect (`Arrears Adjudicator`, `Receivership Order`), plus two ability-level conditions (`Counting House`, `Cipher Wire`). The rest is auto-resolution plus target picking. Most turns are "draw, process-or-deploy, maybe attack, resolve blocks."
2. **Near-perfect-information, low-surprise interaction.** No stack/priority (P-05/E-12) is the right call for digital pacing, but the compensation — face-down **Operations** — is vestigial in alpha: **2 designs in 65 cards** (`mil_o_killing_ground`, `und_o_quiet_knock`), **74 Operation plays out of ~5,551 card plays in 250 1v1 games (~1.3%)**, and **zero Operations in Government, Industry, or Commerce**. With no instant-speed cards and open hands hidden only for deployment planning, the opponent can do almost nothing during your Development phase except block. The game is played mostly open-book.
3. **Stall engine: free blockers + clear-at-end damage + weak reach.** Citizen tokens can block immediately; damage clears at End Phase (P-06); blockers are unlimited; only 4 cards have Breakthrough and only a handful have life-loss reach. Initial screen: **stalled-turn share after turn 4 = 60.2% starter / 33.3% standard / 34.1% FFA** against a ≤20% target (>35% review); **turns without attack = 64.8% / 46.3% / 43.5%**; combat is 95.4% of damage and non-combat reach 4.6% (0% effect damage). Starter games hit **7.5% deck-outs** (15/200; >5% hard screen), Government mirror mean **44.25 turns**, Commerce starter mirror **36.38 turns** (target mirrors ≤16, hard >18).
4. **Doctrines and token/aura engines are both boring and mechanically responsible for the stalls and win-rate skew.** 8/10 Doctrines are a flat team aura (`+0/+1` or `+1/+0`) plus a once-per-turn activation; 10/10 have that once-per-turn activation, and many are "pay 1 → create a Citizen" (`Civic Ledger`, `Output Quota`) or "pay 1 → +1/+1 counter" (`Foreman Kessler`, `Treadle Mill`) value pumps. Tokens created ≈ **10.4 per game** (2,094/200 starter; 519/50 standard). Along with Muster/Assemble/Fallback all producing the same 1/1 Citizen, the board clogs and Government/Industry run away (74%/78% all-1v1 win rate vs Military 14%).
5. **Factions are "same economy curve, different riders."** The shared backbone is intentional (G-R1) and good, but faction identity currently comes almost entirely from trigger riders on identical unit-stat lines. **6 of 13 keywords have zero off-faction carriers in alpha** (Warrant, Command, Vigil, Assemble, Collect, Fallback), so "ownerless" is theoretical right now. Government and Commerce both run attack→Debt appliers and Debt payoffs. Military carries the most rules (4 flagship keywords + Conscript card text + 2-currency sinks) and the worst results (13.8–15% win rate; Field Discipline activated 1 time vs Harrow 117 in 200 starter games).
6. **Economy flatness and a dead generic pool.** Capacity is 1 + cumulative processed cards (at most +1/turn, and only by feeding Unit cards). In the standard sample that is ≈4.5 processed cards per player-game (0.627/own turn), capacity ≈3–4 mid-game and ≈5 late; turns typically support one card play plus a process, and multiple plays per turn are rare until late. All 65 cards cost 1–5 (12 at MV1, 24 at MV2, 20 at MV3, 8 at MV4, 1 at MV5); **36/65 cost pure colored pips** and **generic capacity is never generated by any card** (0 capacity source; only initiative/processing add primary/faction capacity). The generic pool is effectively decorative in mono-faction play.
7. **The pacing targets contradict each other.** `ROADMAP.md` §2.5 wants processing ≥0.8/own turn **and** Units deployed ≥6/player-game. With a 27-Unit / 40-card deck, 5-card opening, one draw/turn and no extra draw, a player sees ≈0.675 Units per own turn (27/40); processing 0.8/turn consumes more Units than are drawn, so 6 deployed is arithmetically unreachable at those rates. The observed standard numbers (0.627 processed + 3.59 deployed ≈ 8.2 Unit cards seen) are exactly what the deck math predicts. The gate should be restated around the process/deploy split, or it will push designers to add draw/tokens/ramp that other guardrails forbid.
8. **Alpha deckbuilding is nearly non-existent; starter decks are a misleading playtest lens.** 13 cards/faction (9 Unit + 4 non-Unit) and every Standard preset already uses all 13 cards; the 24/40 floor plus 24/16/12 tier ceilings leave almost no flex slots. Solo Starters are 8 copies × 5 designs (3U+1I+1X) and several have no closer or hard interaction (e.g., Government and Commerce starters). Playtesting only starters will make the rules feel more grindy than they are — and partly they are.
9. **Complexity is misallocated.** The pool uses only 3 of 8 launch cost components (`resources`, `commit`/Exert, `spend_counter`; `sacrifice` only inside Buyout). `discard`, `exile`, `lose_life`-as-cost, and `remove_counter` are unused by the 65 cards, and `choose_one` / modal choice appears nowhere. Meanwhile Military alone carries 4 keywords + Conscript text + a banked currency with 6 sinks. There is plenty of **vocabulary** novelty and little **decision** novelty.
10. **Evidence risk.** One bot, tiny n, and the bot systematically declines some optional lines. Do not cut mechanics or tune numbers on these numbers alone; use them to choose which cheap, reversible experiments to run first.

---

## 1. Core loop & economy critique

### 1.1 Where the real decisions are

| Decision point | Real choice? | Frequency in current rules/pool | Verdict |
| --- | --- | --- | --- |
| Process a Unit card vs deploy it (ramp vs board) | **Yes — the best tension in the game.** One card is either +1 permanent capacity or a body. | Once per own Development while Unit cards are in hand; observed 0.44–0.63/turn processed. | Keep the mechanic. It is the identity. But it is usually "process the worst spare Unit," and with one draw/turn it gets repetitive by turn 2–3. |
| Which Unit card to process | Weak-to-moderate: usually the cheapest/worst body or the one whose faction pips you need (dual-faction only). | Every process. | Fine; sharpen with more cards whose value is contextual (e.g., ETB units you already have in hand, cards with deploy triggers). |
| Spend capacity (deploy/play/activate) | Moderate: 1 card play per turn typical; target selection on the handful of removal/pin cards; payment choice only in coalitions. | Every turn; 23 activated abilities across 65 cards. | Thin. The cost curve (MV1–4, 36/65 pure pips, generic unused) removes payment decisions in mono-faction. |
| Attack declaration | Real in principle, but often skipped: stalls dominate; open board arithmetic makes it obvious when to attack. | 35–57% of turns have an attack (observed). | The most important decision in the game that is currently being declined. See §2. |
| Block declaration (and blocker order) | Real: chump vs trade, Vigil placement, which attacker to let through. | Every combat; `combat` prompts are the single largest prompt kind (2,082 of 4,175 in starter). | Healthy, but currently defensive tools overwhelm offensive ones. |
| Exert (Assemble, Treadle Mill, Boiler Tender, Assessment Auditor, High Constable, Master of Works, Miren Holt, Checkpoint Guard) | **Yes — three-way readiness triage: attack vs block vs exert.** | 7 cards/leaders use commit costs + Assemble keyword (3 cards). | Good tension; under-rewarded on 2/2 bodies (bot declines `assemble` on Line Crew: cost 17 vs token 14 in `slice-verification.md` §6). |
| Optional triggers / built-in choices | Real where present. | Only **15/65 cards** have `may`/`pay_cost` (12 via keywords), **3 ordinary cards** (`Fire Mission`, `Quiet Knock`, `Call in Favors`); **2** conditional cards. | **Too rare.** This is the single biggest content gap. |
| Trigger/blocker ordering (`order_items`) | Rarely meaningful; 767 `trigger_order` prompts in starter (mostly trivial). | Multiple simultaneous triggers (e.g., Assess + Collect). | Noise rather than decision; default hint (Assess before Collect) handles the one real case. |
| Doctrine activation | Mostly "pay 1–2 for a token/counter/Debt ping, once per turn." | 10/10 Doctrines have one. | Bookkeeping/repetition, not a strategic choice. See §3.3. |

**Synthesis:** The loop is **not pure solitaire** — blocking, Exert vs attack, and process-vs-deploy are genuine interactions with the opponent and with your own resources. But it is **decision-poor per turn** (one real economic choice, one combat choice, almost no optional card text), and what decisions exist are heavily skewed toward the defender in a stalled board.

### 1.2 Resource model, costs, and the "generic" pool

- **Accepted baseline (keep):** per-faction capacity/available; start 1 primary; refresh at Start S2; no carry-over; generic pays only generic and any faction resource can pay generic; processing once per own Development of a **Unit** card from hand → +1 capacity/+1 available in its faction; tokens never process; leaving Processing removes 1 capacity (`LEX §3.6`, P-01/P-14).
- **What the card data actually does with it (derived from compiled dev bundle):**
  - Cost shapes across the 65 cards: `(generic 0, pips 1)` ×12, `(0, 2)` ×24, `(1, 2)` ×20, `(1, 3)` ×8, `(2, 3)` ×1. **No card costs more than 5; MV distribution 12 / 24 / 20 / 8 / 1 at MV1..5.**
  - **36/65 cards cost 0 generic (pure faction pips); 28 cost 1 generic; 1 card costs 2 generic.** Every card requires at least one colored pip.
  - **Generic capacity is never created** by any card, processing, or initiative (only primary/faction capacity is created). Generic is effectively a "payable from any faction resource" cost portion, which only matters in coalitions. In mono-faction alpha it creates no decision. (Implementation/rules are consistent; the *experience* is that there is one resource color plus a theoretical generic.)
  - In coalition, generic portions are small (0–2), so the "second color" is mostly a pip-eligibility filter rather than a resource-splitting decision.
- **Consequences:**
  - The resource economy is **linear, identical for every faction, and non-interactive** apart from Debt consuming primary resources at S7 and Ward absorbing damage. There is no ramp card, no temporary resource, no cost modifier (all reserved), and no resource choice in mono play.
  - **Capacity growth is same-y by construction.** Every faction's capacity trajectory is 1 + (#processed). Factions cannot express "Industry produces more" through the economy at all (G-R1/D-14 forbid ramp and extra processing); Industry must express production through bodies/counters/Infrastructure instead, which is exactly the "token/counter midrange" trap.
  - **The ramp-vs-board dial is genuinely good** and is the best answer to "is this game just accounting?" — but at one draw/turn, choosing to process is often forced (you cannot deploy what you do not draw). A player who processes every turn for the first 3–4 turns has capacity ≈4–5 and has deployed ~0–2 Units; a player who deploys first has board ≈3 and capacity ≈1–2. The mid-game converges to roughly the same 3–5 capacity for everyone.
- **Starting life 24 / 2-turn second-player initiative / first player skips first draw:** Accepted (D-08). At 1 starting capacity, +1 temporary primary capacity on turns 1–2 is a **large relative swing** (it is 2× starting capacity for two turns; the second player can process and play a 3-cost on turn 1), while first player's only compensation is one skipped draw. Observed first-seat win rate 50.4% (126/250; within band, tiny n) so no evidence of a problem, but it is a big dial and should stay a config test (`second_player_bonus_capacity_turns` 0/1/2; extra draw 0/1). The "Second-player bonus spent events" (400 in 200 starter games = exactly 2 per game) show the bonus is always usable and materially shapes the opening.
- **Phase pipeline S1–S9 / E1–E5:** Clean and deterministic; in digital play most of it is invisible. The only player-visible friction: Start S7 auto-pay Debt is silently taken (no choice), Ward expiry at S6 is easy to misread, and 9 Start steps + 5 End steps is heavy rules surface for a game whose visible loop is draw → develop → combat. No change recommended for alpha; document as "engine order."
- **No mulligan:** Given 24+ Unit decks, the opening-hand brick risk is low (P(no Unit in 5 from a 24/40 deck) ≈ 0.7%, from 27/40 ≈ 0.2%). No-mulligan is not the core problem; keep for alpha (reserved).

### 1.3 Is the loop active/fun or solitaire/accounting/grindy?

**Verdict: tactically thin and currently grindy in starters, with a clean backbone worth keeping.** Evidence and reasoning:

- **Standard sample is close to the pacing band** (mean 14.22 player-turns; target 12–14, hard 10–16) but **starter is not** (mean 18.36; mirrors 27.38; p90 30; max 72; Government starter mirror 44.25; Commerce 36.38). Starter deck-out 7.5%. FFA mean 24.8 player-turns on n=10 (no conclusion).
- **Board and combat signals are weak:** stalled-turn share 60.2%/33.3%/34.1% after turn 4 (target ≤20%); turns without attack 64.8%/46.3%/43.5%; units deployed 5.46/3.59/3.63 per player-game (target ≥6; standard below the <4 screen); processing 0.44/0.627/0.544 (target ≥0.8; standard under 0.65 review line); board at start of own turn 5 mean 3.2–3.8 Units; peak 6.1–8.4.
- **Bot caveat matters here:** the bot declines Assemble on 2/2 bodies, rarely finds multi-piece Command lines, and attacks conservatively. Some of the stall share is bot policy. But the structural causes (token blockers, clear-at-end damage, unlimited blockers, weak reach, no pressure for not attacking, defensive auras/Vigil/Reprisal) are in the rules and cards, so the direction is credible. Human playtest must confirm magnitude.
- **Where the grind comes from (not the backbone):** 10.4 tokens/game, flat team auras on 8/10 Doctrines, "pay 1 → token" activations, clear-at-end damage, scarce reach. Those are content/choice levers.

### 1.4 Does capacity growth via unit processing make every game same-y?

**Yes at the economy layer; no at the card layer.** All five factions have the same 1 + processed capacity curve, same start, same refresh, same process rule, same 24 life, same turn pipeline. Differentiation is in riders. That is what G-R1 asked for, and it is the right foundation for "same game, played differently" — but it means the **only** strategic identity comes from card text and Leader/Doctrine. Right now card text is mostly automatic stat/trigger riders, so the differences are real but shallow. The fix is not faction-specific economies (that would break G-R1 and the grounding-review win); it is giving each faction distinct **decision patterns** through cards (see §4).

### 1.5 Deckbuilding floor / exact deck shape

- **Rules:** exactly 40 cards; max 4 copies (8 in Solo Starter); Units ≥24/40; tier ceilings 24/16/12; coalition primary-only ≥20 / secondary-only ≤12 / dual ≤8; Solo Starter = 3 Unit + 1 Infrastructure + 1 Directive/Operation ×8 (24U/8I/8X), mono, `tier_1` only. Pool floors per faction: ≥8 Unit + ≥4 non-Unit designs, 4/3/2 Units by tier, ≥2 non-Unit types.
- **Alpha reality:** each faction has exactly 13 cards = 9 Units + 4 non-Units (varied type mixes). Every **Standard preset uses all 13 pool cards** (`reset-alpha-pool.md` §4). With 24/40 floor and 13 cards/faction, deckbuilding is choosing which 27-of-36 strong cards to include and 1 of 2 Leaders/Doctrines; it is almost a fixed list. This is a **pool-size artifact**, not necessarily a flaw of the 24/40 floor.
- **Starter recipe is the bigger practical problem for playtesting:** 8 copies × 5 designs amplifies a card's flaws 8-fold and forces odd packages (e.g., Commerce starter: Notice Server / Ledger Runner / Repossession Crew / Counting House / Collection Notice — no removal, no real closer; Government starter has no hard removal or reach; Underworld starter has no Leverage sink payoff besides pin/Quiet Knock; Military starter's Fire Mission/Field Discipline need Command that only 1 unit design and the Leader generate). The observed starter mirror/deck-out outliers are mostly explained by these lists. **Recommendation:** keep 24/40 for Standard; for playtest purposes relax the Solo Starter recipe (curated 40-card lists with 2–4 copies, or allow a tier-2 reach card per starter), and **playtest Standard presets alongside starters.** This needs designer approval (D-06/D-14) but is a small, reversible content/format change.
- **Tier ceilings 24/16/12 + ratios 1.0/1.2/1.4:** With 13 cards/faction the ceilings barely bind (standard presets are 18–20 / 13–14 / 6–8). They are tuning scaffolding, not a current constraint. Revisit ratios with data after RESET-46; do not treat them as a fun blocker.

---

## 2. Combat & interaction critique

### 2.1 What combat currently rewards

- **Ready/commit/Exert:** attacking and blocking both commit; Exert commits as a cost (D-05). One action per unit per turn (attack, block, or exert) is a clean, legible **three-way readiness choice** — one of the better mechanics in the set. Summoning sickness blocks attacking/exerting but not blocking. Pinned still may exert. Keep.
- **Exert anti-synergy verdict:** **healthy tension, but currently over-costed in practice.** Assemble/Exert competes with the unit's entire combat turn on a board that averages ~3–4 Units at turn 5; paying a 2/2's combat turn for one 1/1 Citizen is often a bad trade (bot evidence agrees). This is tuning/card choice, not a rule flaw. It does get better with cheaper/non-combat bodies (Shift Bell Crew 1/1, Treadle Mill engine) and with "when you exert" payoffs (`ind_u_crane_overseer`). Verdict: **keep Exert; tune which bodies carry it.**
- **Unlimited blockers + each blocker blocks one attacker + lethal-first + simultaneous damage + damage clears at End (P-06):** clean, familiar, deterministic, bot-friendly. The failure mode is **defender dominance**: any 1/1 token can chump any non-Breakthrough attacker at no card cost, and damage vanishing at End means a blocked attacker made no progress. With no evasion/taunt/first strike (reserved by D-10), the only anti-stall tools are Breakthrough (4 cards: Ramshead Sapper 1, Breach Column 1, Siege Bombard 3, Demolition Frame 1), Vigil (defensive), removal Directives, and life-loss. That balance is wrong in alpha: defense >> offense.
- **Breakthrough N (D-10):** good design (capped, deterministic, no prompt, Ward absorbs) but **too scarce and too weak** to function as the pressure valve. Only 4 cards; N=1 on three of them; requires excess power beyond the blocker's lethal, so a 2-power Breakthrough 1 unit facing a 2-toughness blocker deals 0 to the player. **Recommend keeping and expanding/tuning (content experiment E4).**
- **Vigil N:** good defender agency and a real pre-damage window (D-10), only 2 cards (`mil_u_checkpoint_guard` 1, `mil_u_rampart_captain` 2). It makes blocking better when blocking is already good. Monitor contribution to stalls; keep the keyword, be careful with density/stats.
- **Attacker orders blockers:** only matters with 2+ blockers, marked damage, Breakthrough/Vigil; in practice almost always one blocker. Fine.
- **No evasion/taunt/first strike/deathtouch/extra combat:** **keep out of alpha** (engine/AI/UI cost and readability). The combat math being fully open and computable is a feature for a deterministic digital game, *provided* hidden/reactive information exists elsewhere (Operations). It currently doesn't.

### 2.2 Interaction inventory and the surprise deficit

| Interaction channel | Alpha supply | Observed use | Verdict |
| --- | --- | --- | --- |
| Face-down **Operations** (the designated reactive layer; P-09/E-12) | **2 cards** (`mil_o_killing_ground`, `und_o_quiet_knock`), both triggered by `attacked`; 0 in Gov/Ind/Com | **74 plays in 250 1v1 games (~1.3% of card plays)**; FFA 3 plays in 10 games | **Starved.** The rule exists; the pool ignores it. |
| Attack triggers (Assess, Warrant, Collect, Extort) | Assess 5 cards, Warrant 2, Collect 3, Extort 4 (some cross) | Heavy (attack-declaration value) | Good engine when attacks happen; does not help when attacks are bad. |
| Block triggers (Vigil, Rampart Captain) | 2–3 cards | Some | Fine; defensive. |
| `attacked` card text (Reprisal-style: Ward Constable, High Tribunal) | 2 cards + 2 Operations | Low | Good concept, underused; passive (no decision). |
| Removal / pin Directives & abilities | Enforcement Order, Pressure Release, Fire Mission, Boiler Tender, Treadle Mill, Siege Bombard, Tallyhouse Enforcer, Backroom Ledger, Arrears Adjudicator, Receivership Order | Directives 966 plays; removal modest | Reactive only on your own turn (except Operations). |
| Hidden hand information | Hands hidden; no instants; no discard/peek | Hand only matters for planning opponent's next turn | **Weak bluff/tension.** |
| Face-down Operation bluff | Exists in rules; only 2 designs and both `attacked` traps | 74 plays | Nearly no bluff diversity. |

**Verdict:** The interaction is **not interesting or reactive enough** relative to the game's ambitions ("strategy card game", "institutional plans"). No stack is a good choice, but with only two face-down Operations and no instant-speed cards, the defender's decisions are limited to blocks, the attacker's to arithmetic, and the opponent cannot meaningfully interfere with a Development phase. Games risk feeling like two solitaires trading arithmetic in combat. **Cheapest high-leverage fix: expand Operations within the existing vocabulary (E5).**

### 2.3 Is Ward/defensive play leading to stalls?

**Structurally yes, though Ward itself is only part of the picture.** Ward is a good anti-stall design (temporary, expires at your next S6, bypassed by `lose_life`; replaces persistent Shield per D-03) and only appears on ~6 Government cards plus 1 Reprisal template (`Ward Constable`, `High Tribunal`, `High Constable`, `Assessment Auditor`, `Magistrate Aldous`, `Schedule of Fines`, `Notice of Assessment`? no Notice creates Citizen/Debt; `Enforcement Order` pins). The larger defensive load is: **Citizen token makers** (Muster ×2, Assemble ×3, Fallback ×3, plus `Counting House`, `Cipher Wire`, 3 token Doctrines, `Notice of Assessment`, `Pressure Release`, `Rolling Line`, `Enforcement Order`, `Receivership Order`), **flat team auras** on 8/10 Doctrines and `High Tribunal`, and Vigil. On the other side, offensive reach is 4 Breakthrough cards and ~5 cards with `lose_life`/reach. **The offense/defense supply is lopsided**, which matches 95% combat damage share, 4.6% life-loss share, high stalled-turn shares, and slow mirrors.

### 2.4 Are Operations too limited/ignored?

**Yes.** Two designs out of 65; both defensive (`attacked` trigger); zero in 3 of 5 factions; 74 plays out of ~5,551 card plays (≈1.3%); 0.3 plays per game across 250 1v1 games. The automatic trigger + no-intervention model (P-09, designer clarification 2026-12-26) is fine for digital, keeps timing simple, and avoids stack complexity. But a reactive layer of 2 cards cannot create anticipation, bluffing, or counterplay. Keeping Operations automatic is fine; starving them is not. **Recommendation: 1–2 Operations per faction (6–10 total) in alpha, within the existing `attacked`/`unit_deployed`/`turn_started`/`unit_attacks`/`permanent_entered_battlefield` triggers and existing ops (E5).** Content-only, no new vocabulary, but each design needs bot scoring + probes + tests per G-R3/RESET-18.

### 2.5 Damage vs `lose_life` split

**Clear and worth keeping.** Damage (combat/effect) is absorbed by Ward 1:1; `lose_life` bypasses Ward and cannot be reduced. The content lint enforces text↔op alignment. At 24 life, 1 unpaid Debt = 1 life is modest; Debt was always paid/avoided in the screen (no unpaid-debt life loss occurred). That means Debt is currently a **resource-tax clock** more than a lethality clock. That is acceptable for alpha, but see §3 (Debt's auto-pay removes the victim's choice, so it is accounting rather than a decision).

### 2.6 What would add meaningful decisions without massive scope

Ranked by leverage / effort:

1. **Content-only: use the existing choice vocabulary.** Only 3 ordinary cards have `may`/`pay_cost`; `choose_one` is unused; `discard`, `exile`, `lose_life`, `remove_counter` costs are unused. Add 6–10 cards with real choice nodes (modal Directives "choose one"; "you may pay 1/exert/sacrifice for a bonus"; "when attacked, you may..."). **Zero rules changes**, already in registry/AST/decision protocol (`choose_mode`, `pay_cost`, `may`, `choose_cards`).
2. **Content-only: expand Operations (2 → 6–10)** across all factions with meaningful triggers. Gives the defender/attacker a hidden, reactive layer without stack/priority.
3. **Content-only: reach/anti-stall package** — more Breakthrough carriers or higher N, a few face/life-loss finishers, fewer token/aura engines (E2/E4). Does not add rules; rebalances offense/defense.
4. **Config lever: starter/format tuning** (life 20/22/26, initiative 0/1/2 turns, extra draw 0/1; relaxed starter recipe). Cheap, reversible; tests pacing hypotheses before touching rules.
5. **Rule experiment (small, if content is insufficient): token defense variants** — tokens enter committed (cannot block the turn created; already noted in `LEX §4.8`/E-17 as an approved-path variant) or `citizen_token` gains `cannot_block` in a test bundle. This is the most direct fix for free-blocker stalls. Medium risk: changes what tokens are for; needs designer approval.
6. **Post-alpha / costly:** opponent pay-or-bleed decisions (Demand/Offer, Edicts), attachments/upgrades, reaction windows/instant-speed. High fun potential for institutional fantasy, but each is a real engine/UI/AI module (see §6/§7).

---

## 3. Mechanic / keyword / counter / token audit

### 3.1 The 13 keywords (ownerless; alpha usage counts from compiled dev bundle)

Verdict scale: **Keep** (healthy core) · **Keep + tune** (good but adjust density/numbers) · **Redesign** (concept OK, current shape weak/over-costed) · **Cut candidate** (weak identity/interest, consider swapping out later). All verdicts are Recommendations/Proposed.

| Keyword (N range) | What it actually does | Decisions it creates | Feel / risk | Alpha carriers | Verdict |
| --- | --- | --- | --- | --- | --- |
| **Muster N** (1–2) | ETB from hand → N 1/1 Citizen tokens | None at play (deployment timing only; tokens are automatic value) | Boring but clean; tokens = free blockers → stall/clutter; same output as Assemble/Fallback | Gov 2 (`Census Clerk`, `Tax Assessor`), UW 1 (`Lantern Row Recruiter`) | **Keep + tune** (reduce density/raise threshold; lowest-interest keyword) |
| **Assess N** (1–2, elite 3) | On attack → defending player gains N Debt (cap 3) | Attack decision only; Debt pay is automatic (no victim choice) | Cleanest keyword; the obligation clock is visible; but auto-pay makes it a tax, not a dilemma | Gov 3 (`Tax Assessor`, `Assessment Auditor`, `Grand Assessor`), Com 2 (`Notice Server`, `Principal Receiver`) | **Keep** (Debt rule review in §3.2) |
| **Warrant N** (1–3) | On attack → may pin target opposing unit with power ≤ N | **Yes** — choose target/blocker, optional | Good tactical keyword (pre-block pin); narrow thresholds, only 2 cards, no cross-carrier | Gov 2 (`Pound Warden` N1, `Circuit Reeve` N2) | **Keep + expand presence** (good decision keyword; currently too rare/low) |
| **Command N** (1–2) + Command currency | ETB → gain N Command (cap 5); spend on abilities | When to spend banked Command; what to save | Second mana; Military-only in practice; expensive sinks (2 Command + resources) make it a trap; 6 sinks vs 3 `Command N` cards + Harrow/Rampart Captain | Mil 3 (`Standard Bearer`, `Breach Column`, `Field Adjutant`) | **Redesign** (currency shell OK; costs/generation currently failing — see §4 Military) |
| **Vigil N** (1–2) | Blocks → blocked attacker −N power until EOT (pre-damage window) | Which blocker blocks what | Defender agency; makes attacking worse; only 2 cards; stall contributor when stacked with tokens | Mil 2 (`Checkpoint Guard`, `Rampart Captain`) | **Keep + monitor** (good defender keyword; do not expand blindly) |
| **Breakthrough N** (1–2, elite 3) | Blocked → up to N excess beyond lethal to defending player (automatic) | None (automatic); rewards attacking into chumps | Best anti-stall keyword; too scarce/weak right now (4 cards; N=1 on 3) | Mil 3 (`Ramshead Sapper`, `Breach Column`, `Siege Bombard`), Ind 1 (`Demolition Frame`) | **Keep + tune/expand** (the pressure valve) |
| **Mobilize N** (1–2) | Whenever you process → this unit +N/+0 until EOT | Sequencing (process before combat — usually automatic) | Clean glue between processing and combat; passive stat bonus; low drama | Mil 2 (`Ration Runner`, `Supply Sergeant`), Gov 1 (`Street Works Crew`) | **Keep + tune** |
| **Assemble N** (1–2) | Start of turn, may exert this unit → N Citizens | **Yes** — every turn, give up combat readiness for bodies | Strong, distinctive decision; tokens defensive; on 2/2 bodies the trade is often bad (bot declines) | Ind 3 (`Shift Bell Crew`, `Line Crew`, `Charterworks Crew`) | **Keep + tune** (carrier stats/costs; maybe put on non-combat bodies) |
| **Refit N** (1–2) | On enter from hand, may move up to N `+1/+1` counters between this unit and another friendly unit | **Yes** when counters exist and ≥2 Units | Interesting counter-transfer combo, but depends on a thin counter supply (only 3–4 sources); complex for low payoff; `choose` prompts | Ind 3 (`Rivet Fitters`, `Line Crew`, `Cogwork Leviathan`), UW 1 (`Chopshop Fitter`) | **Keep + watch** (could be simplified/swapped if dead in playtest; don't add counters sources blindly) |
| **Collect N** (1–3) | On attack, if defending player has Debt → +N/+0 until EOT | Attack sequencing (with Assess), targeting Debt | Fine payoff; automatic stat rider; condition makes it a "win-more when Debt sticks" | Com 3 (`Ledger Runner`, `Collection Agent`, `Principal Receiver`) | **Keep + tune** |
| **Buyout N** (1–2) | On enter, may sacrifice another friendly unit → N `+1/+1` counters on this unit | **Yes** — sacrifice a body/token for permanent stats | One of the better decisions (width→height; tokens as fodder); requires fodder; uses only `sacrifice` cost in the pool | Com 3 (`Repossession Crew`, `Collection Agent`, `Consolidator`), Ind 1 (`Acquisition Broker`) | **Keep** |
| **Extort N** (1–2) | On attack → gain N Leverage (cap 6) | Attack decision; then spend Leverage decisions at sinks | Simple engine keyword; Leverage is the most distinctive currency; automatic trigger itself is passive | UW 3 (`Wharf Tallyman`, `Grave Runner`, `Harbor Fixer`), Com 1 (`Bond Enforcer`) | **Keep** (tune sink costs) |
| **Fallback N** (1–2) | When destroyed → N Citizens | None at play | Passive resilience; makes removal/trading awkward; tokens again; only Underworld +1 cross (`Grave Runner` dual) | UW 3 (`Sootline Lookout`, `Grave Runner`, `Cinder Row Reckoner`) | **Keep + tune** (or make it 1 cross-carrier; watch token clutter) |

**Across the 13:** 11 of 13 are fully automatic triggers/statics once the card is played; only **Warrant, Assemble, Buyout, Refit** add a real per-use decision (and Refit/Warrant are conditional/rare). Three keywords (Muster, Assemble, Fallback) make the same 1/1 Citizen at different times. Five keywords (Assess, Collect, Extort, Mobilize, Breakthrough) are automatic stat/currency riders on attack/process/block. (Muster, Fallback, and Buyout resolve on entering/destruction and create tokens or counters with no attack interaction.) **No keyword creates a choice for the opponent** (no opponent-seat decision; G-R6 reserved). That is the core "boring/same-y" charge: the keyword set is long on passive value and short on decisions.

### 3.2 Counters, statuses, tokens, and currencies

| Element | Rules (Accepted) | Verdict | Why |
| --- | --- | --- | --- |
| **Debt** (cap 3; S7 auto-pay 1 primary/Debt; unpaid = 1 `lose_life`; persists) | D-02 | **Keep, watch experience; consider optional pay post-alpha** | Clear, visible, unique obligation clock; interacts with Ward (`lose_life` bypass), Foreclosure, Collect. But auto-pay removes the victim's decision; in sample Debt was always paid (no unpaid-debt life loss), so it reads as a silent resource tax. Consider testing an optional pay/bleed choice only if playtest calls it boring. |
| **Ward** (player-only; absorbs damage 1:1; expires at S6 of warded player's next Start; `lose_life` bypasses) | D-03 | **Keep** | Better than Shield; anti-stall expiry; one-sentence rule. Underused outside Government (only ~6 sources). Fine. |
| **Command** (cap 5; persists) | D-04 | **Redesign / possible cut** | Works mechanically; fails as identity/experience in alpha (expensive sinks, narrow generation, 6 sinks vs 3 + leader; Military 14%). Either rework costs/generation or cut to reduce cognitive load (would be D-04 reopen). |
| **Leverage** (cap 6; persists) | D-04 | **Keep** | Distinctive, thematic, usable; 8 sinks (5 non-L/D); Extort engine; Underworld identity is real. Sinks are a bit expensive; tune. |
| **`+1/+1` counter** (only card counter; moves with Refit; cleared on zone change) | D-01 | **Keep** | Clean; pairs with Buyout/Refit/Treadle/Kessler/Artificer; tall-unit play. Removal scarcity makes tall units strong; watch. |
| **Pinned** (only named status; no attack/block; clears at victim's next S5; can still ability/exert) | D-01 | **Keep** | Legible, temporary, creates block decisions; the "clears at victim's next Start" timing is fair. |
| **Citizen** (1/1 vanilla token; can block) | §3.4 | **Keep, but test defense variants** | Root of free-blocker stall; three keyword factories + many engines; ~10.4 tokens/game. Consider tokens-enter-committed or `cannot_block` test. |
| **Conscript** (1/1; `cannot_block`, `must_attack`) | §3.4 | **Keep + use more** | Good anti-stall flag design; only 3 cards generate it (`Field Adjutant`, `Conscription Drive`, `Field Discipline`), and those are weak/expensive in alpha. |
| **Exert** (commit cost; ready, non-sick; pinned may exert) | D-05 | **Keep** | Healthy readiness tension; tune carriers. |
| **Doctrines (10)** | P-08/D-14 | **Redesign posture (designer already exploring)** | 8/10 are flat team auras + 10/10 have once-per-turn activations; 5+ are "pay 1–2 → Citizen/counter/Debt." Boring, same-y, and mechanically drive stalls/win-rate skew. Replace auras/pumps with posture-defining passive/conditional/triggered effects that change how the faction plays (e.g., conditional bonuses, first-time-each-turn triggers, static restrictions/discounts that don't need a new cost-modifier layer, "when you process the first card each turn, ..."). Content-only; no new vocabulary needed. |
| **Leaders (10)** | P-07 | **Keep, tune variety** | Mostly "attack/process/block trigger + pay 1–2 for value"; 3/10 token generators; several are stat-efficient bodies (Vane 2 MV 3/3 with Vigil 1 + Mobilize trigger). Fine as a second axis; avoid turning every Leader into a once-per-turn value engine. |

### 3.3 Redundancy & "same-y" clusters

- **Token factories:** `Muster`, `Assemble`, `Fallback` → all Citizen 1/1; plus `Counting House`, `Cipher Wire`, 3 Doctrines, 3 Directives. That is a lot of the same object; the board fills with 1/1s and combat stalls.
- **Attack-trigger riders:** Assess (Gov/Com), Warrant (Gov), Collect (Com), Extort (UW) — 4 factions reward attack declaration with an automatic rider; Mobilize rewards process; almost no "when attacked" decisions or tricks. Attack is the engine for everyone, yet stalls mean attacks don't happen.
- **Debt identity overlap:** Government and Commerce both have attack→Debt appliers (Gov: Tax Assessor, Assessment Auditor, Grand Assessor, plus Assessment Bureau/Notice/Ward Constable/High Tribunal/Magistrate/Schedule of Fines/High Constable; Com: Notice Server, Principal Receiver, plus Counting House/Collection Office/Collection Notice/Arrears/Receivership/Sera Quill/Compound Ledger/Creditors' Docket). Debt is effectively a two-faction shared mechanic — fine as a rule, but the two factions read as variants of the same tax deck.
- **Stat/currency riders:** Mobilize (+N/+0), Collect (+N/+0 conditional), Assemble (tokens), Breakthrough (damage), Vigil (−N power) — five keywords that adjust the combat arithmetic table rather than create new choices.
- **Counter generation:** `+1/+1` from Buyout (Com/Ind), Treadle Mill, Kessler, Artificer Guilds, Ledger Auditor, Crane Overseer; Refit moves them. Narrow cluster; works but fragile.

### 3.4 What is missing from the mechanic vocabulary (already supported by the engine, unused by alpha)

- `may`/`pay_cost` on ordinary cards (only 3), `choose_one`/modal cards (0), `choose` non-keyword (0), `if` conditions (2), `for_each` (0).
- Cost components `discard`, `exile`, `lose_life`, `remove_counter` (0 uses in the 65 cards); `sacrifice` only inside Buyout; `commit` only on 7 cards + Assemble.
- Recall/leave-processing card text (`reclaim_processed`/`move_from_processing`; LEX allows 1–2 card texts per faction) — unused; a natural source of interesting decisions around processed cards.
- Operation payoffs/interaction beyond the 2 traps (e.g., cards that interact with set Operations).
- Positive design levers for "multi-use": cards with two modes or an optional extra cost are the cheapest fun-per-slot in the current engine.

---

## 4. Faction identity critique

### 4.1 Per-faction reality check

| Faction | Stated identity (`FACTION_VISION_OVERVIEW.md`) | What the 13 alpha cards actually do | Real decision texture | Shallow / narrow / risk | All-1v1 win (starter / standard) | Verdict |
| --- | --- | --- | --- | --- | --- | --- |
| **Government** | Law made real: tax via attacks, pin offenders, Ward/Exert, law Directives | Token swarm (`Tax Assessor`, `Census Clerk`, `Civic Ledger`, `Notice of Assessment`, `Enforcement Order`), Debt attack triggers (Assess/Assessment Bureau/Ward Constable/High Tribunal/Magistrate/Schedule of Fines), pin (Warrant ×2, Enforcement Order, Master of Works), Ward, 1 removal-ish pin | Warrant target choice, Exert (Assessment Auditor/High Constable/Master of Works), combat planning | Strongest in sample but **boring risk**: the deck is "tokens + tax + pin + aura"; stall engine (aura, Reprisal, tokens); Warrant thresholds low; Edicts deferred so "law" is thin; Government starter has no closer | 75.0% / 70.0% | **Real but over-tuned & same-y**; shift from passive value to obligation/control decisions; still most complete identity. |
| **Military** | Organized force: Command officers, disciplined blockers (Vigil), capped Breakthrough, Mobilize, Conscripts | Small bodies (many 2/1 or 1/2), Command generation on 3 cards + Harrow, expensive sinks (2 Command ± 2 resources), Vigil 2 cards, Breakthrough 3 cards, Conscripts 3 cards, Mobilize 2 | Spending Command timing; block/Vigil placement; Conscript forced attacks | **Most at risk: over-limited & keyword soup.** 4 flagship keywords + Conscript text + currency = most rules for least payoff; sinks too expensive; tier-1 bodies lose to tokens; Field Discipline/Cadre nearly never activated; draws/samples show it loses to everyone (11–69 starter). "Fair combat math" has no edge in this ruleset | 13.8% / 15.0% | **Redesign the Military kit (content-first)**; if E6 fails, consider cutting/merging Command (D-04 reopen) and simplifying to 2–3 keywords. |
| **Industry** | Production: bodies from labor, tall `+1/+1` investment, active Infrastructure, no artificial ramp | Token/counter value engine: 3 Assemble units (Shift Bell, Line Crew, Charterworks), Refit units (Rivet Fitters, Leviathan), counters via Treadle Mill (free once/turn exert → counter), Kessler (aura + pay 1 → counter), Artificer Guilds (aura + pay 2 → counter+Citizen), Assembly Jig (pay 1 → draw), Crane Overseer (exert payoff), Boiler Tender ping, Pressure Release/Rolling Line, Holt (process → Citizen, exert → counter), Output Quota (aura + pay 1 → Citizen) | Assemble exert choice; Refit movement; Treadle Mill/exert allocation; Buyout cross | **Boring/solitaire risk:** it is "tokens and +1/+1 counters plus repeatable card draw/counters"; the no-ramp rule means "production" is not economic at all; auras and 1-cost token/counter engines drive stalls & 78–75% win rate; tall units are hard to answer (removal scarce) | 78.8% / 75.0% | **Real but over-tuned value deck**; keep Assemble/Refit/counters, cut passive engines/aura, give counter conversion/reach decisions. |
| **Commerce** | Exchange and obligation: Debt clock, Collect, Buyout growth, Foreclosure | Debt appliers (Notice Server/Principal Receiver Assess + Collection Office/Notice/Counting House), Collect 3 cards, Buyout 4 cards (3 Com + 1 Ind), Ledger Auditor (counter on giving Debt), Arrears Adjudicator/Receivership Order (3+ Debt destroy), Sera Quill/Orla Vey, Compound Ledger/Creditors' Docket | Collect sequencing; Buyout sacrifice choice; Foreclosure setup | **Overlap risk with Government:** both are "attack → Debt + Debt payoffs"; Commerce has less removal, a weak starter with no closer; Counting House is a free token engine (stall); sample mid (45–55%) | 45.3% / 55.0% | **Shallow niche conflict**; differentiate (Commerce = Debt *exploiter*/obligation payoffs/Buyout; Government = Debt *applier*/Ward/pin) or it stays "Government lite." |
| **Underworld** | Favors and leverage: public non-mana Leverage, extort on attack, Fallback resilience, `lose_life` reach | Extort units (Wharf Tallyman, Grave Runner, Harbor Fixer, Bond Enforcer cross) + Dockside Bagman entry Leverage, Leverage sinks (Backroom Ledger pin, Tallyhouse Enforcer 3→deal 3, Cipher Wire start-of-turn token + destroy Infra, Call in Favors, Quiet Knock, Dockboss Sable, Street Network, Long Ledger), Fallback bodies (Sootline Lookout, Grave Runner, Cinder Row Reckoner), Muster/Refit cross | When to attack for Leverage; what to spend it on; Fallback/removal trades | **Identity strong, outcomes weak:** distinctive currency loop; bodies fragile, sinks expensive, Muster cross body (Lantern Row 1/2 for 3) is bad; token/Fallback stalls; Cipher Wire token engine; reach exists but modest; sample 37.5/35% | 37.5% / 35.0% | **Most distinctive mechanical identity**; tune numbers/sinks, reduce token-engine stall, keep Leverage/Extort/Fallback. |

### 4.2 Do the five factions play differently?

**At the tactical keyword level, yes; at the strategic/economy level, not enough.** Everyone processes, everyone deploys 2–4 drops, everyone attacks with riders, everyone chumps with tokens. Differentiators are: Government tax+pin+Ward (overperforming), Industry tokens+counters+value (overperforming), Underworld Leverage reach (underperforming), Military Command/Vigil/Breakthrough (collapsed), Commerce Debt/Buyout (stuck sharing Debt with Government). The sample win rates (Gov 74%, Ind 78%, Mil 14% all-1v1) are tiny-n bot data but align with the card-power/cost analysis (Military sinks/body stats, Gov/Ind token/aura engine density). The 20-pair matrix (starter 16 games/pair) is dominated by one faction per pair; no matchup worse than 35–65 in alpha per P-12 would fail almost everywhere.

### 4.3 Direction shifts & content experiments per faction

| Faction | Home for a currency/mechanic? | Quick content answer (S, within vocabulary) | Rule-level / post-alpha if needed |
| --- | --- | --- | --- |
| **Government** | Debt + Ward + Exert; pin | Cut/soften free token+aura engines (Civic Ledger aura, Schedule of Fines aura, High Tribunal aura); make Warrant matter (more carriers/higher N or higher-power targets); add 1–2 enforcement payoffs for pinned/Debt-3 enemies; give starter a real removal/pressure card | Optional Obligations (Edicts) post-alpha = biggest identity payoff; Demand/Offer primitive |
| **Military** | Command (or cut/merge); Vigil/Breakthrough | E6: halve Command sink costs (e.g., 1 Command for small effects), add Command generation on attack/block card text, better tier-1 bodies, more Conscripts, cheaper Field Discipline; make Breakthrough actually reach | If Command still unused: cut Command (D-04 reopen) → 3 counters; simplify Military to Vigil + Breakthrough + Conscripts; consider "command rank/formation" passive instead of second mana |
| **Industry** | `+1/+1` counters + Exert + Assemble/Refit (no ramp) | Remove flat auras/1-cost token engines from Doctrines (Output Quota, Artificer Guilds); keep Treadle Mill/Assembly Jig as engines but test them tuned; add a counter-conversion/reach payoff (e.g., spend a counter / remove counter as cost — vocabulary already exists); make Assemble meaningful on non-combat bodies | Attachments/upgrades ("Rig/Augments") post-alpha = natural production/fit fantasy; cost-modifier layer only post-alpha |
| **Commerce** | Debt *payoff* + Buyout; not a second Debt applier | E7: replace Assess appliers with Collect/Foreclosure/payment-trigger payoffs ("when opponent pays Debt"; `debt_paid` event exists), more Buyout fodder; remove free token engine Counting House or cost it | Debt-as-resource/obligation-market module (reserved); opponent pay-or-bleed deals |
| **Underworld** | Leverage + Extort + Fallback (ownerless keywords; keep Leverage as signature) | Tune sink costs (2 Leverage for stronger effects), fix weak bodies (Lantern Row Recruiter 1/2 for 3), reduce Fallback/token clog if E2/E3 indicates, maybe 1–2 more `lose_life` reach cards | Covert/hidden-angle mechanics (reserved Case/Slip) post-alpha only if they don't add hidden-info/AI burden; Edict-like extortion or Demand/Offer |

### 4.4 Currency/mechanic ownership

- **Debt** is shared by design (global rule, Gov/Com) — keep the rule global; split *roles* in content (Gov imposes, Com exploits).
- **Leverage** is Underworld's identity; `Extort` has 1 cross carrier (Bond Enforcer). Keep faction-bound by content, ownerless by schema (per G-R3). Don't spread Leverage to every faction.
- **Command** is Military-only in content (0 cross cards). Because it is failing and adds a second currency's worth of UI/AI/balance surface, decide: (a) rework within Military (recommended test first), or (b) cut it and keep only Leverage (3 counters: Debt, Ward, Leverage) — reduces complexity for players and bots.
- If Command is kept, add ≥1 cross-faction card that generates or spends it (G-R3 requires off-faction interaction by launch; alpha has zero for Command).

---

## 5. Guardrails & caps audit

### 5.1 Hard rules, caps, and reserved list

| Guardrail / cap | Where | Assessment | Recommendation |
| --- | --- | --- | --- |
| **Units ≥24/40** (Standard + Solo Starter) | D-06, format `min_type_counts.unit=24` | Useful identity anchor; matches processing/Unit-supply math; not over-limiting at alpha. | **Keep.** Revisit 22–24 only after 100+ card pool/playtest. |
| **Starter recipe 3U+1I+1X ×8** | D-06 | **Over-limiting for playtesting fun.** Forces 5-design 8-of decks; several have no closer/removal; causes starter stalls/deck-outs (7.5%) that distort first impressions. | **Relax for playtest** (curated 40-card lists, 2–4 copies, or allow 1 tier-2 reach card); keep as new-player format later if curated. Designer approval needed. |
| **Tier ceilings 24/16/12 + ratios 1.0/1.2/1.4** | D-07, P-16 | Harmless at alpha pool size (ceilings barely bind); ratios are tuning. | **Keep ceilings; tune ratios with data.** Not a fun blocker. |
| **Pool floors (≥8U/≥4 non-U, tier floors, ≥2 non-U types, Units ≥60% pool, ≥50%/tier, tier mix 50/30/20)** | D-07 | Good for authoring; alpha 65-card shape meets them; contributes to "9U+4 non-U per faction = every card in every deck." | **Keep for launch authoring; allow more Unit designs (10–12) in next pass** to open deckbuilding. |
| **Per-card keyword caps (1 default; 2 approved ≤2 cards/faction; never 3)** | D-01, `content_lint.py` | Sensible complexity guard; 6 two-keyword cards in alpha. | **Keep.** Could allow more 2-keyword cards if the keyword count is trimmed. |
| **Ability-slot cap 2 + ≤2 complex cards/faction; ≤3 selectors/ability** | `content_lint.py` | Sensible; but it pushes cards toward "keyword + 1 rider." | **Keep.** Use `choose_one`/optional text inside the 2 slots for decision richness. |
| **Max 4 copies/card** | D-14 | Standard TCG guard; fine. | **Keep** for Standard; Starter 8 copies only as recipe. |
| **Rank/cost-model constraints** (derived costs via `tools/card_cost.py`; pips curve; no generic above 2; MV 1–5) | D-13/I | Not a player guardrail; it produces a very flat, pip-heavy curve (36/65 pure pips; no card >MV5; generic pool unused). Cost-model artifacts (Cipher Wire, Receivership Order, Collection Agent, Supply Sergeant, Siege Bombard etc., `reset-alpha-pool.md` §5) distort balance. | **Tune in RESET-46; consider allowing more generic in costs and 5–6 drops after playtest.** Not a guardrail to defend. |
| **Keyword params bounded int only** | G-R2/LEX §2.6 | Fine for alpha; keeps templates simple. | **Keep.** |
| **Decision kinds = 6** (`choose_cards`, `choose_mode`, `choose_targets`, `confirm`, `pay_cost`, `order_items`) | LEX §1.6 | Sufficient for alpha; `choose_mode` currently unused; no need for more. | **Keep;** use the existing kinds more (`choose_mode`, `pay_cost`). |
| **No new keywords/counters/statuses/events/subsystems (G-R2)** | G-R2 | Right for alpha velocity; but locks in a passive keyword set. | **Keep freeze; allow 1-for-1 keyword swaps** only after playtest evidence (see D-7). |
| **No stack / priority / instant type (P-05)** | Accepted | Right for digital pacing/AI/UI; direct cause of interaction thinness, mitigated only by Operations. | **Keep**, but expand Operations (E5). |
| **No attachments/upgrades** | G-R6 | Sensible for alpha; attachments are a strong future fun lever for Industry/Military. | **Keep deferred; revisit post-alpha** (first reserved candidate alongside Edicts). |
| **No new zones (8 only)** | G-R6 | Good; keeps cleanup/AI/UI simple. | **Keep.** |
| **No replacement framework / "instead"** | G-R6 | Good for alpha determinism. | **Keep.** |
| **No cost modifiers/discounts/surcharges/alternate costs** | G-R6 | Good for alpha; mild loss of design space ("pay 1 less if you exert" is fun). | **Keep for alpha; post-alpha candidate** (needs payment-layer work). |
| **No temporary resources / Credit / Borrow** | G-R6 | Good; avoids resource-state snowflakes. | **Keep.** |
| **No private top-deck look/search/reorder** | G-R6 | Good for hidden-info/AI; a **public** top-N reveal ("Survey") is bounded and fun later. | **Keep private ban; consider public-reveal post-alpha.** |
| **No opponent-seat decisions** (`Demand`/`Offer`, Edicts Comply/Defy) | G-R6 | **Most fun-limiting cut** in the set: decisions made by the opponent are the most interactive moments in card games. But it is the right alpha scope call. | **Keep for alpha; reopen post-alpha (Edicts / pay-or-bleed) as top candidate.** |
| **Edicts deferred (D-11)** | D-11 | Right for alpha scope; Government's "law" identity is thinner without it, and it was the strongest institutional hook. | **Keep deferred; first post-alpha module to build after evidence.** |
| **No alternate win conditions** | G-R6 | Clean; life-only victory is good. | **Keep.** |
| **No printed net-positive ramp/extra processing** | D-14/LEX §3.6 | Core to "same game"; preserves processing tension. | **Keep.** (Note this is why Industry must express production outside the economy.) |
| **No free repeatable draw >1/turn; token guardrails; non-combat ceiling** | ROADMAP §2.4, D-15 | Right direction; the non-combat 25–30% ceiling is currently far away (4.6%) — no issue. | **Keep**, but see token/stall experiments. |
| **Pacing gate targets: processing ≥0.8/own turn AND Units deployed ≥6/player-game** | ROADMAP §2.5 | **Internally inconsistent.** See §5.2 below. | **Restate the targets** (designer approval needed for gate changes). |
| **No mulligan** | D-14 | Fine at 24+ Units; low brick risk. | **Keep for alpha.** |

### 5.2 The pacing-target arithmetic contradiction (important for gates)

`ROADMAP.md` §2.5 sets **Processing rate ≥0.8 per own turn** (hard review <0.65) and **Units deployed ≥6 per player-game** (hard screen <4). With a 27-Unit / 40-card deck (the Standard preset norm) and one draw/turn (first player skips turn 1):

- Expected **new Unit cards per own turn** ≈ 27/40 = **0.675** (second player slightly more due to turn-1 draw; 24/40 = 0.60, 30/40 = 0.75).
- Every processed Unit and every deployed Unit comes from the same finite supply of drawn Unit cards. At ≥0.8 processed per own turn you consume **more Unit cards per turn than you draw**, so the hand's Unit supply shrinks; 6 deployed Units on top of that is arithmetically unreachable in a 6–8 own-turn game without extra draw effects (guardrail-constrained) or tokens (which do not count as `units_deployed`).
- Observed standard: 0.627 processed/own turn × ~7.1 own turns ≈ 4.5 processed, plus 3.59 deployed ≈ 8.1 Unit cards seen — exactly in line with the deck math (0.675 × ~11–12 cards seen). The "shortfall" against ≥0.8 / ≥6 is not a rules failure; it is the designed one-draw/turn supply.

**Recommendation (Proposed):** restate the pacing telemetry around the **process/deploy split** instead of two independent maxima:
- `unit_cards_seen_per_player_game` (supply sanity),
- `process_rate` target **0.40–0.65** per own turn (or "share of turns where a Unit card is processed when one is in hand"),
- `units_deployed` target **≥5 per player-game** (with 0.4–0.6 process rate),
- **decision metric:** share of own turns with ≥2 legal distinct Development options that are not dominated (harder to compute; a proxy: turns where the player both could process and deploy a Unit),
- keep stalled-turn share, turns-without-attack, deck-outs, mirror length, first-player, prompt/decision load.
This targets the real experience ("players choose between ramp and board, and spend their capacity meaningfully") rather than forcing contradictory maxima. Gate changes need designer sign-off.

### 5.3 Is 13 keywords / 4 counters / 2 tokens + 2L/2D/13 cards per faction the right scope for alpha?

- **Counts as ceilings: yes.** 13 keywords, 4 counters, 2 tokens, 2L/2D is a workable alpha surface, already built/tested, and fits the "same game" guardrail. Do not add keyword #14 in alpha.
- **Composition is the problem, not the count.** 13 keywords where 11 are automatic riders, only 3–4 create per-use decisions, and 3 produce the same token; 2 currencies where one (Command) is failing and one (Leverage) works; 10 Doctrines that are 8 auras + 10 once-per-turn pumps; 65 cards where Military carries 4 keywords + Conscript text + 6 sinks and Commerce/Government share Debt. **Recommendation:** hold the 13/4/2/2L/2D ceilings, allow **1-for-1 swaps** (e.g., if Command is cut → 3 counters and Military gets simpler; if a token keyword like Muster/Fallback/Refit proves dead → swap for a more decision-rich keyword like an optional-cost attack/block trick or "on-attack choose one"), and plan a rapid second content pass rather than expanding counts.
- **13 cards/faction is too thin to judge identity or deckbuilding**, especially with 4 non-Unit slots. Keep 65–70 for the first alpha pass, but expect a content-only expansion to ~75–85 (or a 2nd pass swapping cards) before freeze; do not lock identity from 13 cards.

### 5.4 Accepted decisions (D-01..D-16) — Proposed reopen assessment

| Decision | Status | Recommendation |
| --- | --- | --- |
| **D-01** (13 keywords, counters, 2 tokens, 1 keyword/card) | Accepted | **Keep counts; allow 1-for-1 swaps after playtest.** Reconsider whether all 13 earn their place (Muster/Fallback/Refit/Collect candidates). |
| **D-02** (Debt auto-pay cap 3, 1 life) | Accepted | **Keep for alpha; test experience.** Reopen only if playtest says Debt is passive accounting → test optional pay/bleed or 2-life penalty as experiment. |
| **D-03** (Ward) | Accepted | **Keep.** |
| **D-04** (Command cap 5 + Leverage cap 6) | Accepted | **Proposed reopen for Command only:** run E6; if still dead, cut Command (→ 3 counters) and redesign Military. Keep Leverage. |
| **D-05** (Exert = commit, non-sick) | Accepted | **Keep.** |
| **D-06** (Units ≥24/40; starter 3U+1I+1X) | Accepted | **Keep floor; Proposed reopen for Solo Starter recipe** (curated lists for playtest/new player experience). |
| **D-07** (tier ceilings 24/16/12 + ratios + pool floors) | Accepted | **Keep; tune ratios after data.** |
| **D-08** (24 life; 2-turn second-player initiative) | Accepted | **Keep as config; run config ladder (life 20/22/26; initiative 1/2; extra draw 0/1) if pacing experiments need it.** |
| **D-09** (coalition rules) | Accepted | **Keep; untested by alpha (no dual/coalition content yet).** |
| **D-10** (Breakthrough + Vigil block window) | Accepted | **Keep; expand Breakthrough density/values (content).** |
| **D-11** (Edicts deferred) | Accepted | **Keep deferred for alpha; top post-alpha module candidate.** |
| **D-12** (faction launch/reserve split) | Accepted | **Keep; content swaps within it (e.g., Government Ward/Exert/Debt; Underworld Leverage).** |
| **D-13** (content governance/tooling) | Accepted | **Keep.** |
| **D-14** (pool targets 65–70, 13–14/faction, 2L/2D, 40/5) | Accepted | **Keep alpha counts for now; allow faster content iteration and a second pass; 40/5/no-mulligan keep.** |
| **D-15** (FFA scope/non-combat ceiling) | Accepted | **Keep.** |
| **D-16** (YAML+compiler) | Accepted | **Keep.** |

---

## 6. Design-space opportunities / if starting over

### 6.1 Essential identity vs replaceable (my read)

| Essential identity (keep under any redesign) | Replaceable / negotiable (do not defend as sacred) |
| --- | --- |
| Unit-forward: Units are board, processing fuel, and clock; 24+ Units; processing only Units | The exact 13 keywords and their names; the count 13 |
| Shared "same game" backbone: one economy, one combat base, one turn pipeline, one lexicon; factions differ by emphasis/cards, not subsystems | The exact resource numbers (start 1, +1/process; 24 life; 2-turn initiative) — tuning levers |
| Processing as the central "card = resource or body" tension (P-01/P-14) | Whether Exert is a cost verb (good, but replaceable in name/shape) |
| Deterministic digital play: seeded RNG, headless, validated actions, PlayerView-only AI, closed vocabulary | The exact 4 counters (Command may go) and both currencies |
| Life-total victory + FFA/team support (E-14..E-17) | Two token profiles (could be 1 or 3), Doctrine design (must change), Leader design |
| Dark-industrial institutional fantasy; five institutional factions; Leader/Doctrine/coalition structure | Starter recipe, tier caps/ratios, keyword caps, 6 decision kinds, reserved list details |
| Combat commit triage + opponent-only block window (no stack) | Breakthrough/Vigil as the only combat extensions; the flat-aura Doctrine pattern |

### 6.2 Top 3 keep / top 3 change-or-test immediately / top 3 defer

**Top 3 keep:**
1. **Shared unit-forward processing economy** (ramp-vs-board tension, 24+ Units, Unit-only processing) — the identity and the best decision in the game.
2. **Deterministic, closed-vocabulary digital architecture** (validated actions, PlayerView-only AI, registry/probes, YAML→compiled bundle) — enables cheap experiments and keeps rules single-sourced.
3. **The counter/obligation core that works**: Debt + Ward + `lose_life` bypass + Leverage/Extort, plus the combat base (commit triage, block window, capped Breakthrough).

**Top 3 change/test immediately (cheap, reversible):**
1. **Anti-stall package (content-first, then a token-defense rule variant if needed):** defang passive token/aura engines (especially Doctrines and 1-cost token pumps), expand Breakthrough/life-loss reach, and test `tokens enter committed` (or `citizen_token` cannot block) only if content changes don't move stalled-turn share below ~25–30%.
2. **Decision & interaction injection (content-only, within existing vocabulary):** expand Operations from 2 → 6–10 (1–2 per faction); add 6–10 ordinary cards with `may`/`choose_one`/`if` and unused costs (`discard`, `lose_life`, `remove_counter`) — no new rules, just use the engine's existing decision nodes.
3. **Doctrines & faction rebalance pass:** replace flat-aura + once-per-turn pump Doctrines with posture-defining passives (designer already exploring this); fix Military (Command costs/bodies/Conscripts) and split Debt roles between Government and Commerce.

**Top 3 defer (do not spend alpha time on):**
1. **Any new keyword/counter/status/subsystem** (Edicts, attachments, new zones, cost modifiers, replacement, temp resources, private look, opponent-seat decisions) — G-R2/G-R6 keep these out until playtest evidence.
2. **A rules-level reaction layer** (instant/stack/priority, combat-trick timing windows) — high engine/AI/UI cost; try Operations content first.
3. **Pool expansion to 100–120, coalition/dual content, and long-term balance certification** — validate the 65-card core loop first; iterate content swaps rapidly.

### 6.3 New mechanic candidates (bounded, closed-vocab-friendly, prioritized)

| Candidate | What it adds | Effort / risk | Fit with identity | Verdict |
| --- | --- | --- | --- | --- |
| **A. Operations expansion (same rules, 6–10 designs)** | Hidden, pre-paid reactive layer; bluff; "plans set in motion" institutional fantasy; defender agency | **S–M content** (+ bot scoring/probes) | Excellent — Operations already exist (P-09/E-12) and are the designated reaction layer | **Do now (alpha)** |
| **B. Modal / optional-cost card text (`choose_one`, `may`+`pay_cost`, unused costs)** | Real decisions inside the existing 2-slot complexity budget; non-resource costs (discard/exile/life/counter) | **S content** | Excellent — uses built vocabulary; zero rules risk | **Do now (alpha)** |
| **C. Public top-deck "Survey" / public reveal** (not private look) | Small uncertainty + decision; bounded trigger/filter; public info avoids hidden-info burden | S–M content + small op for top-deck move (reserved primitive `look_top_select`; would need registry PR if truly new op) | Good for Commerce/Government/Underworld | **Post-alpha (needs vocabulary approval)** |
| **D. Opponent pay-or-bleed / Edicts / Demand-Offer** | Opponent-seat decisions — the most interactive moments; Government "law made real"; Commerce contracts | **M–L engine** (decision routing exists for pay_cost on non-active seats via Quiet Knock, but Edicts add status store/Start step/repeal action; G-R2/G-R6) | Excellent thematic fit | **Post-alpha, first module** |
| **E. Attachments / upgrades (Rig/Augments)** | Persistent unit upgrades; Industry/Military production fantasy; more theorycrafting | **M–L engine** (attachment relation, cleanup, UI, AI) | Good for Industry/Military | **Post-alpha** |
| **F. Recall / leave-processing card texts (1–2 per faction, already allowed)** | Decision to trade capacity for a card back; uses existing `processing_left`/ZoneMover | **S content** (already a rule path; check bot) | Good — reinforces processing without ramp | **Test in alpha as 1–2 cards** |
| **G. Cost tradeoffs / Exert-as-alternative-cost ("exert to pay 1 less")** | More readiness triage; makes Exert central | M (cost-modifier/alternate-cost layer is reserved) | Good, but overlaps existing Exert | **Post-alpha** |
| **H. Resource conversion / processing-zone interactions** | Use processed cards as a resource; decision depth | M–L (new ops/semantics; risk of ramp) | Risky: must not become net ramp (violates D-14/LEX §3.6) | **Post-alpha, tightly capped** |
| **I. Positional/lanes/frontline** | Tactical space | L (new zone/position layer; AI/UI; reserved) | Poor fit for current "no board positions" simplicity | **Defer / probably never for Gen-1** |
| **J. Draft/tech/meta** | Replayability | L | Out of scope for alpha (E-27 non-goals) | **Defer** |

**Strongest new mechanic candidates for THIS game:** (1) **Operations expansion**; (2) **modal/optional-cost card text using existing `choose_one`/`may`/unused costs**; (3) **post-alpha opponent pay-or-bleed / Edicts**; (4) **post-alpha attachments/upgrades**; (5) **recall-from-processing card texts** as a quiet processing interaction. Everything else is lower priority for the current game.

---

## 7. Playtest experiment plan

### 7.1 Principles

- **Content before rules; config before engine.** Most fixes are YAML/card/deck changes or format-config toggles that already exist (`second_player_bonus_capacity_turns`, `second_player_first_turn_extra_draw`, `starting_life`); rules experiments only when content/config fails to move metrics.
- **One variable per experiment; two-bank seeds; fixed bot/content hash; compare against the same baseline screen** (existing harness `tools/alpha_smoke.gd`; reuse telemetry metrics; add the new metrics in §7.4).
- **Every content experiment is reversible** (experimental YAML bundles in dev; no live changes) and gets cheap bot coverage/probes for any new optional/Operation line.
- **Treat bot numbers as triage; use human playtest for "fun" questions.** Do not tune final numbers from this bot.

### 7.2 Experiment slate (ordered)

| # | Hypothesis | Exact change (cheap/reversible) | Observe | Effort / risk | Sequence |
| --- | --- | --- | --- | --- | --- |
| **E1** | Much of the "grindy" starter feel is bad starter lists (8×5, no reach/removal/closer), not the core rules. | Playtest **Standard presets** alongside starters. Curate 40-card Solo Starter lists with 2–4 copies, ≥6 designs, and ≥1 proactive reach/removal card per faction (allow one tier-2 card or add tier-1 reach designs). | Starter mirror mean/p90, deck-outs, stalled share, turns; human "was that fun?" | **S**; content/format change needs D-06 approval | 1 (with E2) |
| **E2** | Passive token/aura engines drive stalls and Gov/Industry dominance; Doctrines are boring. | (a) Replace/remove flat team auras and pay-1→token per-turn activations on Doctrines with posture-defining passives (e.g., conditional/first-time-each-turn triggers); (b) double the cost or remove `Counting House`/`Cipher Wire` free start-of-turn tokens; (c) lower token-maker density (e.g., one fewer token card per faction) or raise Muster/Assemble thresholds. | Stalled share, turns without attack, peak board, tokens/game, faction win rates, mirror length, deck-outs; quality: "did Doctrines change how you played?" | **S**; content-only; watch faction balance temporarily distorted | 1 |
| **E3** | Free 1/1 blockers are the main stall mechanism; changing token defense restores attacks. | Variant A (data-only): `citizen_token` gains `cannot_block` in a test bundle (Citizen/Conscript distinction changes; verify if profiles should merge). Variant B (small rule): tokens enter **committed** (cannot block the turn created; `LEX §4.8`/E-17 flagged path; needs engine flag + tests). Variant C (content): cap token makers to 1 per faction. | Stalled share, turns without attack, mean turns, deck-outs, win rate by faction/token density, human feel | **S (A/C) / M (B)**; risk: tokens become weak, Muster/Assemble/Fallback need retune | 2 (A/C first; B only if needed) |
| **E4** | Lack of reach through blockers makes defending dominant; more Breakthrough/life-loss creates inevitability and shortens games. | Add Breakthrough 1 to 2–3 units across Government/Commerce/Underworld; bump one or two N; add 1–2 `lose_life`/reach cards (Commerce/Underworld); optionally raise `Ramshead Sapper`/`Demolition Frame` Breakthrough to 2. | Stalled share, turns, combat share vs life-loss share, deck-outs, matchups | **S**; content-only; risk: aggression snowball | 1–2 |
| **E5** | The game lacks surprise/reactive interaction; Operations are the cheap fix. | Expand Operations 2 → 6–10 (1–2 per faction), using existing triggers (`attacked`, `unit_deployed`, `turn_started`, `unit_attacks`, `permanent_entered_battlefield`) and ops: e.g., Gov "When attacked: attacker +1 Debt, you +1 Ward"; Ind "When attacked: friendly units +1/+1 EOT (or a Citizen)"; Com "When opponent deploys a Unit: they +1 Debt / you draw?" (bounded); keep automatic trigger + optional `pay_cost` where it matters. | Operation plays/game, `pay_cost` prompts, turns-without-attack, win rates, bots' Operation scoring; human "surprise/interaction" ratings | **S–M**; content + AI scoring/probes/tests per G-R3; risk: feels like "gotcha" if too strong; cap at 1–2 per faction | 2 (after E2 baseline) |
| **E6** | Military's 14–15% is a content/cost trap (Command sinks, small bodies, 1 activation of Field Discipline), not a doomed identity. | Cut Command sink costs roughly in half (or make sinks 1 Command), add Command gain on attack/block card text to 1–2 cards, improve tier-1/2 bodies (+1 toughness or power where needed), make `Field Discipline` cheaper (drop 1 Military or 1 Command), add 1–2 Conscript generators/rewards. | Military win rate, Command generated/spent, sink/Doctrine activations, turns, Stalled share | **S**; content-only; risk: Command snowball — tune | 2–3 |
| **E7** | Government and Commerce colliding on Debt makes both duller and Gov dominant. | Shift Commerce from Debt-applier (`Notice Server`, `Principal Receiver` Assess) toward Debt-payoff (`Collect`, Foreclosure, "when opponent pays Debt" using `debt_paid`/`debt_unpaid`) and Buyout fodder; keep Government as the Debt applier/Ward/pin authority. | Matchup matrix, faction win rates, Debt generated/paid per faction, human identity sorting ("which faction was this?") | **S**; content-only | 2–3 |
| **E8** | Low early capacity (1 primary, +1/turn via processing) produces 1-action turns; a small starting bump increases decisions without breaking unit-forward. | Config first: starting life 20/22/26, initiative turns 0/1/2, extra first-turn draw 0/1. Rule only if E1–E7 leave pacing >16 turns or decision density low: test config `starting_capacity: 2` primary (small engine/format hook; no card ramp). | Actions & decisions/player-turn, units deployed, processing, turns, first-player, stalled share; human "did you ever have more than one option?" | **S config / M rule**; risk: accelerates first-player edge | 4 (last; only if needed) |
| **E9** | Bot telemetry misses fun, clarity, and "boring" perception. | Human playtest, 4–6 players, mirror + cross matchups on Standard (and starters separately), 2 content variants A/B (e.g., baseline vs E2/E3); record first-person feedback; blind "which faction is this?" test from logs; measure "would play again" and decision recall. | §7.4 questions; decision recall; surprise/interaction rating; doctrine impact; dead cards | **S**; needs willing humans; run in parallel from day 1 | 0 (start now, all along) |

### 7.3 What NOT to touch yet

- Keyword count/composition (no #14; no rewrites from bot data alone); counters (except reworking Command only after E6 evidence); token profiles (except E3); Doctrines (except E2, content-only).
- Any reserved/subsystem item: Edicts, attachments, new zones, replacement, cost modifiers, temp resources, private top-deck, opponent-seat decisions/`Demand`/`Offer`.
- Stack/priority/instant card type; combat keywords beyond Breakthrough/Vigil; mulligan; 40/24 floor; tier ratio tuning; card numbers as the first lever; starter recipe before E1 decision.
- Don't judge balance from the heuristic bot alone; don't run experiments with multiple rule changes at once; don't cut mechanics on tiny-n win rates without a human read.

### 7.4 Playtest feedback questions (feel, not balance)

Ask after each game; avoid "was X too strong?" for the first pass.

1. **Decision recall:** "Walk me through your most interesting turn. What did you actually choose between? Which turn felt like bookkeeping?"
2. **Processing:** "Did processing feel like a choice or a chore? Tell me about a turn you chose *not* to process, and why."
3. **Attack/stall:** "Was there a turn you wanted to attack but didn't? What stopped you? Was there a turn you attacked only because you felt you had to?"
4. **Interaction/surprise:** "What did the opponent do that surprised you or that you had to react to? Did you ever have to guess what a face-down card was?"
5. **Blocking:** "When you blocked, did you feel clever, or was it automatic? Did Vigil/pin/Exert change what you did?"
6. **Accounting:** "Which counter or resource did you stop tracking or ignore? Which number did you have to ask about?" (Debt/Ward/Command/Leverage/+1/+1/pinned)
7. **Faction identity:** "Describe the last faction you played to a friend in one sentence without naming its cards. Which faction felt most different to play against? Which two felt the same?" (also blind sort game logs by faction)
8. **Doctrines/Leaders:** "Did your Doctrine change how you played, or was it just a stat bonus? Did your Leader feel like a character or a card?"
9. **Dead/overwhelming cards:** "Which card did you never want to draw/play? Which card made you smile or feel clever?" (collect names)
10. **Exert/Assemble/Command:** "Did you ever use Exert or Command? If not, why not — too expensive, forgot, or didn't matter?"
11. **Tokens:** "How did the board feel — cluttered, fine, or exciting? Did 1/1 tokens make attacking feel pointless?"
12. **Agency on loss:** "When you lost, did you lose because of a decision you made or because the deck/board stalled out?"
13. **Replay:** "Would you play again right now? What would you change first?"
14. **Clarity:** "Explain Debt, Ward, and Leverage in one sentence each" (tests the one-sentence counter rule).

### 7.5 Metrics to add (cheap; use existing telemetry hooks)

- Share of own turns where the player had **≥2 distinct legal Development actions** (process vs deploy vs play vs activate) — "decision density".
- **Cards with a choice node** actually played (may/pay_cost/choose) and their accept/decline rates by card.
- **Operations:** set count, trigger count, resolve count by card, and `pay_cost` prompts.
- **Token lifecycle:** tokens created, tokens that blocked, tokens that attacked, tokens that died (measures defensive vs offensive token use).
- **Exert use:** exert events by source (Assemble vs ability), accept/decline rate by card.
- **Debt:** generated/paid/unpaid/lethal by source; unpaid rate.
- **Game pace:** share of own turns with 0, 1, 2+ spells/units played.

### 7.6 Sequencing summary

1. **Now (parallel):** E9 human playtest sessions on Standard + starters (feedback forms); E1 starter curation + Standard-preset playtest; E2 defang token/aura engines; E4 reach expansion.
2. **Next:** E5 Operations expansion; E7 Government/Commerce split; E6 Military Command rescue. Re-measure stalled share, turns, deck-outs, win dispersion, and human decision recall.
3. **Then (only if needed):** E3 token-defense rule variant; E8 config/starting-capacity lever.
4. **After alpha evidence (designer gate):** E10 post-alpha reserved-module selection (Edicts/pay-or-bleed vs attachments vs public top-deck), vocabulary swaps.

---

## 8. Open designer decisions (prioritized, with recommended defaults)

| # | Decision | Why it matters | Recommended default | Reopen? |
| --- | --- | --- | --- | --- |
| **1** | **What is the alpha's job: feel/mechanics test or balance certification?** | Determines whether we run fun experiments (content/format) first or tune numbers toward gates that are currently contradictory. | Treat the next playtest pass as a **core-fun & decision-density test**; freeze numeric "balance" claims; explicitly allow content swaps and reverting experiments. | Process, not D-xx |
| **2** | **Doctrines redesign** (designer already exploring flexible/passive Doctrines) | 8/10 are flat team auras + 10/10 once-per-turn pumps; they are boring, same-y, and drive stalls & Gov/Ind dominance. | Replace flat auras + pay-1→token/counter pumps with **posture-defining passives/conditional or first-time-each-turn triggers**; keep at most one activated ability, bounded, no new vocabulary required (use existing static/triggered/condition vocabulary). Content-only, fast. | **Proposed reopen of Doctrine design pattern** (not P-08 structure) |
| **3** | **Token/stall handling: content only, or pre-approve a token-defense rule variant?** | Free 1/1 blockers + clear-at-end damage + weak reach are the main stall engine (60% starter stalled turns, 7.5% starter deck-outs, 44-turn Gov mirror). | Do **content first** (E2/E4). Pre-approve **E3 Variant B (tokens enter committed)** as the fallback experiment if content doesn't bring stalled share under ~25–30%; also allow testing `citizen_token` `cannot_block` as data-only variant A. If either wins, decide later whether to keep 2 token profiles. | **Proposed pre-approval for experiment** (D-01/token rules) |
| **4** | **Operations expansion to 6–10 cards** | The only reactive/hidden layer; currently 2 cards/1.3% of plays/0 in 3 factions; the game is near-perfect-information without it. | Approve content work for **1–2 Operations per faction** within the existing trigger/op vocabulary; keep automatic trigger/no-intervention (P-09/E-12); budget bot scoring/probes. | **Content within accepted rules; no reopen** (uses D-14 pool budget) |
| **5** | **Command currency: rework or cut?** | Command is the weaker of two banked currencies; Military carries 4 keywords + currency + Conscripts yet wins 14–15%; 6 sinks vs 3 generators + leader; Field Discipline 1 activation/200 starter games. | Run **E6** (cheaper sinks, more generation, better bodies, cheaper Field Discipline). If Military/Command usage doesn't respond, **cut Command** (→ 3 counters: Debt/Ward/Leverage), rebuild Military around Vigil/Breakthrough/Conscripts + 1 keyword, and spend saved complexity on decision-rich cards. | **Proposed reopen of D-04 (Command only); keep Leverage** |
| **6** | **Debt: keep automatic payment?** | Auto-pay removes the victim's choice; sample shows Debt always paid (0 unpaid life loss). Debt is the signature shared clock, so it must not be boring accounting. | Keep auto-pay for alpha (zero prompts, deterministic). If human playtest calls Debt passive/boring, test optional pay-or-bleed at S7 (existing `pay_cost` decision) or 2-life penalty as a controlled experiment; do not change now. | Keep now; reopen only on evidence (D-02) |
| **7** | **Solo Starter recipe / starter playtest decks** | 8×5 lists distort feel (starter 7.5% deck-outs, 44-turn Gov mirror, no closers) and will mislead playtesting. | Keep **24/40 floor**; for playtest (and likely new-player product) **relax 3U+1I+1X×8** to curated 40-card lists (2–4 copies, ≥6 designs, ≥1 reach/removal); or allow one tier-2 card. Run Standard presets in every playtest. | **Proposed reopen of D-06 starter recipe** |
| **8** | **Pacing targets** (processing ≥0.8 + units deployed ≥6) | Mathematically incompatible with 1 draw/turn + 27/40 Units; would drive draw/ramp/token additions that other guardrails forbid. | Restate targets around the process/deploy split and decision density (§5.2); require designer approval for gate changes. | **Proposed gate revision** (ROADMAP §2.5) |
| **9** | **Faction identity fixes: Commerce vs Government Debt overlap; Military kit; Industry engines** | Gov/Com share Debt appliers + payoffs; Military is a keyword/currency trap; Industry is a token/counter/solitaire engine. Identity is the "same game, played differently" promise. | E7 split (Gov imposes Debt/Ward/pin; Com exploits Debt/payment triggers + Buyout); E6 Military rescue; E2 Industry engine/aura trim; give each faction at least one decision-centric card pattern rather than passive value. | **Content within D-12; no reopen** |
| **10** | **Keyword slate: keep 13 or allow swaps?** | 11/13 keywords are automatic riders; Muster/Fallback/Refit/Collect are narrow/duplicative; decision-rich keyword slots are scarce. | **Do not add #14 in alpha.** After first human playtest, allow **1-for-1 swaps** if a keyword proves dead (candidates to evaluate: Muster/Fallback redundancy, Refit/Collect narrowness, Command if cut). Any swap needs registry PR/tests per G-R2. | **Proposed conditional reopen of D-01 composition** |
| **11** | **Which reserved module to build first after alpha?** | Guards against drifting into new subsystems during the fun-fix phase, and sets post-alpha direction. | Priority: **(1) Edicts / opponent pay-or-bleed decisions** (interaction + Government identity), **(2) attachments/upgrades** (Industry/Military), **(3) public top-deck/Survey and cost modifiers**, rest last. Keep all out of alpha. | **Post-alpha decision** (reserved) |
| **12** | **Faction content density / next pass size** | 13 cards/faction makes identity and deckbuilding thin; every Standard deck uses all 13 pool cards. | Keep 65–70 for this pass, then a **content-only second pass** (≈75–85, +1–2 Unit designs & +1 decision-rich non-Unit per faction) before freeze; don't expand counts of keywords/counters. | Process/content |

---

## 9. References (exact files consulted)

- Normative/decision: `DECISIONS.md` (E-01..E-27, P-01..P-17, D-01..D-16, G-R1..G-R6, I-62), `docs/design-reset/CANONICAL_LEXICON.md` (§1–§8), `docs/design-reset/GAME_RULES_RESET_DELTA.md`, cutover `GAME_RULES.md` v0.2 (read-only), `docs/design-reset/grounding-review.md`, `docs/design-reset/ROADMAP.md` §2.1–2.7, `GAME_DESIGN.md`, `AGENTS.md`.
- Content/pool: `docs/design-reset/reset-alpha-pool.md`, `docs/design-reset/FACTION_VISION_OVERVIEW.md`, `data/generations/gen-01/source/**`, `data/generations/gen-01/compiled/dev/**`, `data/formats/standard_reset.json`, `data/formats/solo_starter_reset.json`, `data/sim/card-cost-model.json`.
- Evidence: `docs/design-reset/reset-alpha-initial-screen.md`, `docs/design-reset/slice-verification.md`, `docs/design-reset/unit-forward-pacing.md` (targeted), `docs/design-reset/RESET-18-ai-probes.md`, `docs/design-reset/RESET-17C-combat-extension.md`.
- Code/tooling: `tools/content_lint.py`, `tools/card_cost.py`, `src/core/deck_validation.gd`, `src/core/library_hooks/*`, `src/core/combat_modifiers.gd`, `src/core/combat_actions.gd`, `src/core/telemetry_tracker.gd`, `src/ai/heuristic_bot.gd`, `src/ai/heuristic_combat.gd`, `src/ai/launch_mechanics.gd`, `src/sim/alpha_smoke.gd`.
- Historical context only: `docs/design-reset/critique-gameplay.md`, `critique-technical.md`, `core-mechanics-spike.md`.

*End of report. No existing files were modified; this is the only file created by this spike; nothing was committed or pushed.*
