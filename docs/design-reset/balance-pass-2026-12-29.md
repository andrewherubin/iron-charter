# Balance Pass — 2026-12-29 (final state)

## Scope
1v1 primary tuning on the reset alpha pool (`rules_version: 0.2-reset`), using the
heuristic bot, seed 1, standard game counts (260 games per sim). Multi-format release gates
(2v2/3v3/ffa3-6) were not re-run; their previous baselines remain the reference.

## Iteration 1 (applied and kept)
- Military: `mil_u_checkpoint_guard` exert pump +2/+0 -> +1/+0; `mil_u_standard_bearer` 2/1 -> 1/1
  (Command 1 + attack anthem retained); `mil_x_fire_mission` optional buff +1/+1 -> +1/+0;
  `mil_d_field_discipline` block buff +1/+1 -> +1/+0.
- Government: `gov_u_pound_warden` Warrant 1 -> 2; `gov_u_street_works_crew` 1/2 -> 2/2.
- Underworld: `und_u_wharf_tallyman` 2/1 -> 2/2; `und_i_backroom_ledger` pin cost 2 Leverage -> 1.
- Commerce: `com_d_compound_ledger` dropped the extra +1 Debt (now only loses 1 life).
- Bot: `src/ai/mechanics_scoring.gd` scores an equal-value trade as acceptable (initiates instead
  of stalling), reducing deck-out games.

## Iteration 2 (tested, partially reverted)
A full +1 base-power bump on 9 units across underworld/government/military/industry was sim-tested
and **reverted except for underworld**. The government/industry/military bumps pushed government to
75%, collapsed industry to 15%, and pushed first-player to 54% — all out of band. The underworld
buffs were kept because they helped underworld (35% -> 45% in iter1; 47.5% final).

Kept underworld buffs (all MV-neutral per cost model):
- `und_u_grave_runner` 3/2 -> 4/2
- `und_u_sootline_lookout` 1/1 -> 2/1
- `und_u_dockside_bagman` 2/2 -> 3/2
- `und_u_lantern_row_recruiter` 1/2 -> 2/2

Commerce was deliberately not buffed (already at 62.5%, above band).

## Results (final state = pass 1 + underworld buffs, 1v1 seed 1)

| Metric | Baseline | Final | Band |
|---|---|---|---|
| Mean turns | 25.4 | 22.5 | 8-16 |
| Deck-outs | 13 | 5 | — |
| First-player win% | 49.0% | 47.0% | 45-55% |
| Commerce | 65.0% | 62.5% | 40-60% |
| Government | 37.5% | 35.0% | 40-60% |
| Industry | 42.5% | 52.5% | 40-60% |
| Military | 75.0% | 52.5% | 40-60% |
| Underworld | 30.0% | 47.5% | 40-60% |

## Remaining outliers / recommendations (not applied)
- Game length still 22.5 mean (target 8-16). Starting life 20/22 remains a Proposed lever
  (D-08 accepted at 24); recommend a designer-approved experiment.
- Commerce 62.5% (marginally above 60%): consider trimming Sera Quill's debt-paid life loss
  or raising Compound Ledger's Debt threshold to 3+.
- Government 35.0% (marginally below 40%): consider a small buff if confirmed with a
  second seed.
- Compound Ledger 87.5%, Maren Holt 100%, Marshal Vane 0%, Officer Cadre 100% (n=8,
  noisy): monitor; re-run with a second seed before acting.
- Mirror first-player 35.0% (n=20, noisy): monitor.

## Verification
- `python tools/ci.py --fast`: all quality gates pass.
- Python tests: 386/386 pass.
- Godot tests: 778/778 pass.
- Balance report: `reports/balance-final-1v1/`; gate: `reports/balance-final-1v1-gate/`.
