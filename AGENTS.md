# Agent Instructions — Iron Charter

You are working on **Iron Charter**, a dark-industrial strategy card game about competing organizations contesting a capital. Read this file, `README.md`, `IMPLEMENTATION_PLAN.md`, `DECISIONS.md`, and the relevant design/rules sections before changing code.

## Design authority

- The human designer owns the vision, core mechanics, faction identities, strategic constraints, and major gameplay decisions.
- The coding agent owns implementation, individual card design and numbers, initial card pools, AI, simulations, balance iteration, tests, and reasonable technical decisions.
- Gameplay comes first. Do not constrain a faction's mechanics to match real-world institutional stereotypes.
- Never present a **Proposed** or **Unresolved** item as **Established**. Use the classifications in `DECISIONS.md` consistently.
- When a gameplay decision is unresolved: identify it, explain why it matters, recommend an approach, document the temporary assumption, and keep it configurable/replaceable where practical. Flag designer input needed at milestone gates.
- Do not silently redefine established design principles.

## Current stage

Milestone 1 (project foundation) is complete. **Rules Review 1 is accepted (2026-12-25):** P-01..P-10 are the M2 baseline; P-07 is overridden to a **+2 generic** Leader redeployment tax (decision text said "2 colorless"; canonicalized to "generic", see `DECISIONS.md` / `GAME_RULES.md`). Milestone 2 (core rules engine) is in progress.

M2 implementation rules:
- Follow `GAME_RULES.md` v0.1 (Accepted baseline) and `docs/rules-traceability.md`; update both when behavior/rules change.
- A provisional M2 skeleton exists (`65e1c86`) but is **not** acceptance-tested. Do not treat it as complete; bring any reused module under validated actions, deterministic serialization/replay/hash, stable error codes, and rule tests.
- Do not jump ahead to a full card pool or polished UI. Follow milestone order in `IMPLEMENTATION_PLAN.md`; do not start dependent work before its gate.

## Non-negotiable technical rules

- Engine: Godot 4.8 stable, typed GDScript unless a documented technical reason justifies otherwise.
- `src/core/` must stay headless, deterministic, and independent of UI/scenes/networking/AI. No scene-node or autoload dependencies in core rules.
- All state changes go through the validated action protocol. Humans, CPU, simulation, and network clients use the same interface.
- AI receives only `PlayerView`/legal actions, never full state or hidden information. Same for network clients.
- All game randomness uses the engine PRNG seeded from the match seed. No unseeded `randi()`, `Array.shuffle()`, time, or frame-based rules.
- Cards, factions, Leaders, Doctrines, Generations, and formats are data validated by schemas and the content compiler. Effects use the closed, composable effect vocabulary; no arbitrary per-card code or general-purpose scripting language without explicit justification and review.
- The host is authoritative in multiplayer. Clients submit intents only. Never send hidden information to unauthorized clients.
- Rules exist once. Do not implement parallel rules in UI, AI, networking, or simulation code.
- Update `GAME_RULES.md`, `DECISIONS.md`, schemas, and tests whenever behavior or a rule changes. Documentation must match the implementation.

## Testing requirements

- Every new feature or bug fix needs deterministic headless tests. Rules tests must not rely on UI, animations, frame timing, or real time.
- Every engine rule section, card effect, Leader, Doctrine, and deck-validation rule must be exercised by tests.
- Run the full local gate before calling work complete: content validation, format/lint check, headless tests, and the current milestone's required suites (see `TESTING.md`).
- Never weaken assertions or lower quality gates to make a change pass. If a gate is genuinely wrong, document the reason and get designer-visible agreement.
- Every discovered rules bug or exploit gets a permanent regression test.
- Report pass/fail counts, exact commands, assumptions, and what remains incomplete.

## Content rules

- Preserve the distinction between **Established**, **Proposed**, **Unresolved**, and **Implementation choice** in docs and comments.
- Generation 1 is the only Generation in scope. Do not build campaigns, extra Generations, monetization, matchmaking infrastructure, or other non-goals.
- Faction parity matters: all five factions need viable strategies, real weaknesses, and coalition value. Species are secondary to faction identity.
- Card effects must declare machine-readable target scopes. Global effects must state per-player vs per-permanent behavior and be evaluated with player count.
- Dual-faction cards represent integration and are optional; Leader and Doctrine are primary-faction only; primary identity stays dominant.
- Do not invent canonical ownership of the capital.

## Working style

- Make focused changes that match surrounding patterns. Prefer dedicated file/edit tools over shell text manipulation.
- **Never push directly to `main`.** Create a feature branch, run `python tools/ci.py` locally until it passes, push the branch, and open a pull request to `main`.
- The repository `andrewherubin/iron-charter` is owned by the designer's `andrewherubin` account. The agent may create branches/PRs, self-review, and merge on the designer's behalf when checks pass, unless the designer asks otherwise. No external reviewer or code-owner approval is required unless the designer requests one.
- The required CI check is **`quality-gate`**. Do not merge with failing checks. Keep `main` green; if `main` is red, fix CI before new feature work. After merge, verify the post-merge `quality-gate` run on `main` is green, then sync local `main` before the next branch.
- Never force-push `main` or bypass branch protection/checks. Avoid force-push on shared branches; prefer a new commit.
- Do not commit generated artifacts (reports, caches, builds) unless explicitly requested. Keep secrets and local tool paths out of the repo.
- Keep commits coherent and descriptive.
- At each milestone, report: implemented, decisions made, assumptions used, tests added, pass/fail results, what remains incomplete, and what needs designer input.
- If a task is ambiguous, choose the smallest reversible step consistent with the plan, label assumptions, and surface the question rather than inventing new foundational rules.

## Useful references

- `IMPLEMENTATION_PLAN.md` — milestones, acceptance criteria, estimates, risks
- `GAME_DESIGN.md` — canonical design summary
- `GAME_RULES.md` — accepted baseline normative rules (Rules Review 1)
- `ARCHITECTURE.md` — system boundaries and technical approach
- `TESTING.md` — test layers, commands, gates, simulation method
- `DECISIONS.md` — decision register and open questions
- `docs/design-brief.md` — original handoff
