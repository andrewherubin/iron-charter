# Visual Spike 03 — Animation, Feedback & Game Feel

**Status:** Spike / **Proposed** (report only; no existing files were changed).
**Baseline:** `main` at `53f1722` (reset alpha, Godot 4.8, `gl_compatibility`, 1280×720 base viewport).
**Date:** 2026-12-28.
**Scope:** How to make Iron Charter feel alive, readable, and satisfying in play without slowing turns, leaking hidden information, coupling rules to UI, or making headless tests depend on frame timing.

> Classification note: items labeled **Established** are observations about current code/documents. Everything recommended for implementation is **Proposed** until the designer accepts it; purely technical choices the coding agent can own are marked **Implementation choice**. Open designer questions are collected in §6.

---

## 0. Executive summary

### What is good today

- The rules/presentation boundary is already the right shape for animation: the UI receives immutable `PlayerView` snapshots plus an ordered, deterministic engine event batch from `GameEngine.submit_action()`. Events are emitted once, in rule order, with stable `seq` numbers (`src/core/engine.gd:244-256,579-591`).
- `UiMotion` already has pure, headless-safe motion primitives and a pure event→feedback planner (`src/ui/ui_motion.gd`); `UiArenaFeedback` is a separate execution layer (`src/ui/arena_feedback.gd`).
- The visual identity is already dark-industrial and procedural: soot/amber/teal palette, custom-drawn cards, procedural faction emblems, and a subtle machined backdrop (`src/ui/theme.gd`, `src/ui/card_widget.gd`, `src/ui/emblem.gd`, `src/ui/backdrop.gd`).
- There is an FX layer above the board and below zoom/game-over/modals (`src/ui/arena_layout.gd:46-52,534-596`), so overlays can be added without changing rules or re-laying out the board.

### The core diagnosis

Current feedback is **decoration layered on top of an instant, full-board rebuild**, not a timed choreography:

1. `boot._submit_action()` submits synchronously, calls `_refresh_ui()` (which destroys and recreates every arena widget), then fires `UiArenaFeedback.play(events)` without waiting, then immediately continues to `_maybe_take_turn()` (`src/ui/boot.gd:906-933`; `src/ui/arena_view.gd:135-200,990-993`). Players see the final state first; animations are explanatory additions with no before→after control.
2. There is **no sequencer, queue, priority system, cancellation/epoch guard, speed control, skip, or reduced-motion mode**. Every planned event fires simultaneously after a one-frame await (`src/ui/arena_feedback.gd:26-37`).
3. Animation pacing is still driven by two fixed constants: `AI_STEP_DELAY = 0.38` and `AUTO_PHASE_DELAY = 0.24` (`src/ui/boot.gd:24-25,398-410,936-974`). These do not coordinate with animations.
4. Feedback coverage is incomplete for reset mechanics: the planner was written against legacy/bridge event names (`attackers_declared`, `blockers_assigned`, `shield_gained`, `phase_changed`, etc.), while the reset event contract is canonical (`attack_declared`, `unit_attacks`, `unit_blocks`, `counter_added`, `ward_absorbed`, `debt_paid`, `token_created`, `unit_committed`, `unit_ready`, `leader_destroyed`, …). The current bridge events mask some gaps, but Ward gain/absorb/expiry, Command/Leverage, +1/+1 counters, token creation, Debt payment/unpaid, Exert/Ready, Leader tax, and several lifecycle beats currently produce **no feedback at all**.
5. `UiMotion.plan_feedback` and its tests are pure, but they are locked to legacy fixture payloads, so passing tests do not prove reset feedback works.

### Top recommendations (ordered by game-feel lift per unit of risk)

1. **Fix the feed and the map first.** Add seat-projected presentation events, rewrite the planner as a pure canonical-event batch planner, and add a **coverage test over `EventContext.LAUNCH_EVENTS`** so no launch event silently produces nothing. Keep a separate legacy adapter for legacy rules mode.
2. **Add a batch envelope + presentation director with cancellation.** Capture before/after anchor snapshots per action, give every batch an epoch and monotonic id, and run a presentation-local sequencer that can finish instantly, skip, change speed, and be hard-cancelled on new match/reconnect/modal changes. Never gate authoritative state or rule resolution on an animation.
3. **Use a state-first, overlay-first model for the MVP.** State numbers and decisions update immediately and exactly; motion explains the delta. Do not wait for animations before showing a prompt, updating life, or accepting the next committed action. Reserve blocking input only for brief acknowledgement, if at all.
4. **Implement the missing reset beats with restrained, readable motion**: tokens, Ward, Debt collection, Command/Leverage, +1/+1 counters, Exert/Ready, Vigil, Breakthrough, Pin clear, sacrifice vs destruction, Fallback, Leader tax, triggers, elimination. Use a universal three-layer beat (source → transit → target/delta) and the faction vocabulary in §2.
5. **Fix layout identity next.** Add keyed widget reconciliation in `UiArenaView` and visual-only transforms on Controls (`Control.offset_transform_*` in Godot 4.8) so cards can move continuously, tweens survive updates, and real destruction/ghost effects become possible without rebuilding the board. This is the biggest medium-term enabler and the main layout-regression risk.
6. **Ship accessibility and audio settings with the first motion work**: reduced motion, instant/fast/normal playback, flash reduction, shake toggle, sound volume; use Godot 4.8's new **Theme sound items** for UI controls and a small pooled `AudioDirector` for event hooks. Do not use `Engine.time_scale` for hit-stop.
7. **Defer external addons, screen-reading shaders, particle-heavy signatures, and AI-generated art** until the foundation is in place and licenses/provenance are clean (§4.6, §5).

### What not to do

- Do not compute legality, targeting, damage, or costs in UI/animations. Use event payloads and projected view fields only.
- Do not couple rules to frame timing, `await` on animations in rule paths, or tween existence in headless tests.
- Do not put `play_action_feedback()` on the critical path of `submit_action()` → `_refresh_ui()` → decision modal.
- Do not animate every event separately: a token batch, combat volley, or Start pipeline must be compressed into readable beats.
- Do not add global time-scale hit-stop, per-frame full-screen shake, per-card screen-reading shaders, or an autoload plugin without addressing `tools/ci_smoke.gd` (which currently asserts **no autoloads**).
- Do not display opponent hidden information from raw local events in logs, floats, audio, or animations. Event projection is a prerequisite for new feedback.

---

## 1. Current feedback audit

### 1.1 What exists now (Established)

#### Data and event flow

| Piece | Current behavior | Relevant code |
| --- | --- | --- |
| Action submission | `boot._submit_action()` copies the action, adds `action_id`, calls `_engine.submit_action(a)`, then handles success synchronously. | `src/ui/boot.gd:906-933` |
| State refresh | On success, `_refresh_ui()` fetches `engine.get_player_view(human_seat)`, rebuilds `_view_cards`, calls `_arena.update_view(...)`. | `src/ui/boot.gd:342-386` |
| Rebuild | `update_view()` calls `UiArenaFeedback.capture_previous()`, then clears and rebuilds every hand, battlefield, infrastructure, leader, doctrine, resources, operations, pile and center-rail child widget. `_clear()` uses `remove_child()` + `queue_free()`. | `src/ui/arena_view.gd:135-200,338-601,754-775,990-993` |
| Feedback call | After `_refresh_ui()`, `boot` calls `_arena.play_action_feedback(raw_events)` (fire-and-forget coroutine); the plan is built immediately, then it awaits one `process_frame` and executes all specs. | `src/ui/boot.gd:924-927`; `src/ui/arena_feedback.gd:26-37` |
| Player view | `PlayerView.build()` supplies public players, own private hand, public zones/processing/graveyard/exile/leader zone, operations (own known, opponent face-down), counters, Debt projection, turn, pending decisions, and redacted pending decision lists. | `src/core/state/player_view.gd:7-174` |
| Events | `submit_action()` returns `{ok, error, events}`. Events have root `{seq, type, actor, turn_number, phase, payload}`; canonical payload fields are `event_id, type, actor_seat, subject, source, controller, amount, context, turn, phase`, plus legacy keys during dual-mode transition. Engine keeps its own `event_log`. | `src/core/engine.gd:244-256,579-591`; `src/core/event_context.gd:300-391` |
| Reset event contract | `EventContext.LAUNCH_EVENTS` has 53 canonical launch events. Reset events are emitted by `EventEmitters*` and hook modules; legacy raw bridge events are still emitted in some paths (`attackers_declared`, `blockers_assigned`, `directive_played`, `operation_set`, `phase_changed`, `doctrine_activated`, `leader_left_battlefield`, etc.) to keep legacy mode alive. | `src/core/event_context.gd:11-65`; `src/core/combat_actions.gd:112-158,216-240`; `src/core/card_play_actions.gd:116-142,192-203`; `src/core/engine.gd:515-532`; `src/core/turn_flow.gd:282-299` |
| Hidden-info handling | `PlayerView` is redacted, but **raw `res.events` are passed straight into the local UI planner/log path**. Events such as `card_drawn` carry `card_id` in their legacy payload, and `operation_set`/`card_played` can carry hidden identities. No per-seat event projection exists yet (`src/core/` has no event redaction helper; `src/net/` does not exist at this baseline). | `src/ui/boot.gd:924-927`; `src/core/event_emitters.gd:596-617`; `src/core/event_context.gd:300-333` |
| Multiplayer | Architecture §7 defines host-authoritative events/views for M6, but `src/net/` is not present at this baseline. Match UI currently constructs exactly two sides (`_human_seat` and `_opponent` via `other_seat`), and layout is a fixed 2-side board. | `ARCHITECTURE.md` §7; `src/ui/arena_view.gd:194-199`; `src/ui/arena_layout.gd:33-39` |

#### Motion primitives (`UiMotion`)

- **Pure planner:** `UiMotion.plan_feedback(events, _human_seat)` maps legacy event names/payload shapes to dictionaries (`spawn`, `move`, `processed`, `draw`, `attack`, `block`, `damage_unit`, `damage_player`, `destroyed`, `sacrificed`, `leader_left`, `exile`, `return_from_exile`, `exile_on_death`, `reclaimed`, `processing_left`, `resource_capacity_lost`, `token_removed`, `pinned`, `shield`, `debt`, `doctrine`, `ability`, `life`, `resource_capacity`, `phase`). See `src/ui/ui_motion.gd:10-336`.
- **Primitives:** all create Tweens or `Line2D`/`Label` directly on a Control/tree node, with `_can_animate`/inside-tree guards:
  - `pop_in()` — scale 0.78→1 and alpha 0→1, `TRANS_BACK/EASE_OUT`, default 0.24s.
  - `pulse()` — scale to +14% and back, default 0.3s.
  - `flash()` — tween `self_modulate` to a color and back, default 0.3s.
  - `shake()` — rotate ±0.04 rad around center and back, default 0.24s.
  - `float_text()` — new `Label` on the FX layer, rises 32px, fades, frees itself; default 0.85s.
  - `beam()` — two `Line2D` passes (wide translucent + thin bright) fading alpha, default 0.34s; no draw-in and no persistent endpoint.
  - See `src/ui/ui_motion.gd:339-454`.

#### Executor (`UiArenaFeedback`)

- `capture_previous(arena)` records current `_card_widgets` centers into `_prev_widget_centers` and clears widget dictionaries before the rebuild (`src/ui/arena_feedback.gd:10-18`).
- `play(arena, events)` plans from the event array, awaits `process_frame`, then executes every spec concurrently (`src/ui/arena_feedback.gd:26-37`). There is no concept of time, beat, queue, or duration.
- Anchor lookup prefers the new widget's center; if the card is gone, it falls back to the recorded previous center (`_center_or_zero`, lines 525-534). This is why a destroyed unit still shows a float at its old location, and a deployed card can beam from its old hand position.
- Seat lookup assumes a 2-player UI: `_side_for_seat()` returns `arena._player` if `seat == human_seat`, otherwise `arena._opponent` (`src/ui/arena_feedback.gd:537-540`). In a 6-player view this would point every non-human seat at the single opponent side.
- FX layer: `_fx_layer` is a full-rect `Control`, `mouse_filter=IGNORE`, `z_index=50`; zoom is z=60, game-over z=70, boot modal z=80 (`src/ui/arena_layout.gd:46-52,534-596`; `src/ui/boot.gd:202-213`). `reset_for_new_match()` clears it; `update_view()` does not (`src/ui/arena_view.gd:203-215`).

#### Timing and pacing

| Constant / behavior | Value / logic | Issue for choreography |
| --- | --- | --- |
| `AI_STEP_DELAY` | 0.38s before every AI-chosen action (`src/ui/boot.gd:24,936-974`) | Not tied to animation duration; multi-step AI turns fire new batches while previous animations are still playing. |
| `AUTO_PHASE_DELAY` | 0.24s timer before auto-ending a phase when no meaningful legal action exists (`src/ui/boot.gd:25,388-410`) | Can advance phase/Start pipeline while player is still reading feedback; also fires per phase, causing chained batches. |
| `_busy` | Set only while waiting for an AI step (`src/ui/boot.gd:938-954`); human input is not blocked by animations | Overlapping batches and out-of-order anchor snapshots. |
| Decision modals | `_sync_decision_modal()` runs inside `_refresh_ui()` before feedback starts, so prompts appear immediately | Good for input latency; keep this property. However feedback can draw behind/over modal transitions with no coordination. |
| Generation guards | `_maybe_take_turn` and `_schedule_auto_phase` check `_match_generation` and action counters after timers | `UiArenaFeedback.play()` has **no generation/epoch guard**; one-frame await can resume after a new match starts and apply old events to the new arena. |

#### Visual styling present

- `UiTheme`: soot backgrounds, amber/teal/red/green/steel accents, flat panels, `StyleBoxFlat`; no textures, custom fonts, shaders, particles, or audio assets in the repo (only `assets/icon.*`).
- Card faces: custom `_draw()` with faction palette, art placeholder emblem, type ribbon/icons, cost pips, P/T badge, status chips, damage tint. Card art is currently emblem-only for all cards/tokens (`src/ui/card_widget.gd:251-409,584-645`; `src/ui/card_type_decor.gd`; `src/ui/emblem.gd`).
- Counters: reset badges for Debt/Ward/Command/Leverage plus Debt projection and elimination; all text labels with tooltips (`src/ui/counter_badges.gd`, `src/ui/arena_layout.gd:140-173`).
- Combat previews and status are text-first in the center bar and builders (`src/ui/combat_ui.gd`, `src/ui/arena_view.gd:604-742`).

### 1.2 What already works (keep it)

- **Pure, testable planner shape.** Separating planning from execution is the right architecture; build on it rather than adding tween calls throughout `UiArenaView`.
- **Existing coverage for core legacy beats.** In current reset games the transitional raw events still drive: deploy pop + beam, draw beam/pop, process beam/resource float, attack/block pulses + beams, unit damage shake/float + source beam, player damage shake/float, destruction float, sacrifice/leader-left floats, exile/exile-return beams, pin pulse, Debt gain, life gain/loss, resource capacity gain, phase rail pulse. That is a useful baseline and already makes actions visible.
- **Headless safety of primitives.** `_can_animate` and FX guards prevent tween creation outside the tree; existing UI tests instantiate views off-tree; `tools/ci_smoke.gd` loads and instantiates `boot.tscn` headless successfully. Keep this invariant.
- **Anchors from previous centers.** Capturing previous centers before rebuilding already enables source→destination beams even with full rebuilds. Formalizing this as a per-batch snapshot is a small step with large payoff.
- **Layer separation in the board.** FX z=50 sits above the board and below zoom/game-over/modal layers; preserve this layering.

### 1.3 Limitations, defects, and risks

| # | Finding | Evidence | Impact | Severity |
| --- | --- | --- | --- | --- |
| A1 | **Reset event coverage is incomplete and tested against legacy shapes.** The planner handles only some canonical reset events; tests use legacy names (`attackers_declared`, `blockers_assigned`, `directive_played`, `operation_set`, `shield_gained`, `phase_changed`, `leader_left_battlefield`, `card_returned_from_exile`, etc.) that are not the canonical launch event ids. | `src/ui/ui_motion.gd:10-336`; `tests/unit/ui/arena_helpers_test.gd:356-449`; `tests/unit/ui/exile_mechanics_ui_test.gd:340-459`; compare `src/core/event_context.gd:11-65` | Ward gain/expiry/absorb, Command/Leverage counters, +1/+1 counters, token creation, Debt payment/unpaid, Exert/Ready, Pin clear, Leader destruction event, triggers, resource spend, discard, elimination/game end currently have no or only partial feedback. Legacy bridge events can disappear or diverge during cutover. | **High** |
| A2 | **No sequencing or simultaneity control.** All planned specs execute at once; there are no beats, priorities, batching, caps, or queue. | `src/ui/arena_feedback.gd:26-37` | Large event batches (tokens, combat cleanup, Start pipeline, trigger chains) create dozens of simultaneous floats/beams/pulses; visual noise obscures cause/effect; no way to express "block links → Vigil → damage → deaths". | **High** |
| A3 | **Every `update_view()` rebuilds all widgets.** | `src/ui/arena_view.gd:147-200,338-601,754-775,990-993` | No persistent widget identity; tweens on widgets die when children are freed; scroll position/hover reset; card flight cannot move the real card from old rect to new rect; shader dissolve/spin on a destroyed card cannot finish because the node is gone. | **High** |
| A4 | **Overlapping batches corrupt anchors/stale feedback.** `UiArenaFeedback.play` plans immediately but executes after one frame; `_prev_widget_centers` and `_card_widgets` are shared mutable state overwritten by the next update. | `src/ui/arena_feedback.gd:26-37`; `src/ui/arena_view.gd:147` | If two accepted actions occur within a frame/frames, batch 1 executes against batch 2's widgets/centers; feedback can point at wrong cards or miss. | **High** |
| A5 | **No cancellation / epoch safety in feedback.** `play()` awaits a frame without generation check; `reset_for_new_match()` clears the FX layer only. | `src/ui/arena_feedback.gd:26-37`; `src/ui/arena_view.gd:203-215` | Starting a new match immediately after an action can replay old events against the new board. Concede/new match/reconnect can leave orphan FX or callbacks. | **High** |
| A6 | **Pacing timers are disconnected from animation.** AI and auto-phase delays are fixed; animations don't affect `_busy`; there is no speed/skip. | `src/ui/boot.gd:24-25,388-410,936-974` | Feels both sluggish (0.38s per AI click with extra queue) and chaotic (overlapping effects). Cannot tune pace for fast players or accessibility. | **Medium–High** |
| A7 | **Raw event batch goes to UI; no per-seat event projection.** | `src/ui/boot.gd:924-927`; `src/core/event_emitters.gd:596-617`; `src/core/state/player_view.gd` has no events | New visuals/audio/log lines that read `card_id`, `instance_id`, or context from raw events can leak opponent hand/deck/face-down Operation identity. Existing planner happens not to display hidden fields, which is not a durable safeguard. Multiplayer will require projection anyway. | **High (security/fairness)** for future features/multiplayer |
| A8 | **No accessibility controls.** | No settings outside match setup; no reduced motion/flash/speed/volume toggles. | Shake/flash/rapid motion can cause discomfort; no way for players to opt out without disabling all feedback. | **Medium** |
| A9 | **No sound assets or audio architecture.** | Repo has only icon assets; no `AudioStreamPlayer`, bus layout, or theme sounds. | Half of game feel is missing; adding sounds later without projection/throttling risks noise spam and hidden-info audio cues. | **Medium** (biggest cheap lift) |
| A10 | **2-player-only arena assumptions.** | `UiDragDrop.other_seat`; `_side_for_seat`; fixed `_opponent`/`_player`. | FFA/2v2/3v3 (P-13/ARCH §8: up to six seats) cannot be surfaced by a planner/executor keyed to one opponent side. | **Medium** for alpha; **High** for M6 |
| A11 | **Visual state is static text/chips; several important deltas are easy to miss.** | `counter_badges.gd` labels only; no explicit Ward absorption, Debt payment, Breakthrough arc, Vigil power drop, +1/+1 movement, or tax beat. | Mechanically key beats (why life dropped, why an attack was blocked, why Debt persisted) are hard to parse from logs alone. | **Medium–High** |
| A12 | **`StyleBoxFlat`/`Label` churn and no pooling.** `_draw()` creates `StyleBoxFlat` objects on each redraw; `float_text`/`beam` create new nodes per event; no perf test. | `src/ui/card_widget.gd:251-409`; `src/ui/ui_motion.gd:391-444` | With 20+ units and large batches, rebuild + FX allocations may cause frame spikes; currently unmeasured. | **Medium** |
| A13 | **Headless/visual test gap.** Planner test uses handcrafted legacy dictionaries; executor/sequencer path is never exercised in tests; `UiArenaView` tests run off-tree where all motion no-ops. | `tests/unit/ui/arena_helpers_test.gd:356-449`; `tools/ci_smoke.gd` | Green tests can coexist with missing feedback; regressions in playback/cancel logic would be uncaught. | **High** |

### 1.4 Constraints the design must respect

1. **Rules-free UI.** Animations may read `PlayerView`, projected events, and legal-action descriptors; they may not compute outcomes or mutate game objects. State changes only via submitted actions (`AGENTS.md`, `ARCHITECTURE.md` §8).
2. **Deterministic rules, no frame coupling.** Rules tests must not depend on animations or real time. Core must never import UI, and UI must not consume the engine PRNG; visual-only randomness (particle jitter) should use a local hash of `(event seq, clip index)` if determinism matters.
3. **State-first safety.** The authoritative view must always be visible and correct even if animation is skipped, fails, or is disabled mid-flight. The final visual state after any skip/cancel must equal the last `PlayerView`.
4. **Headless mode.** When `DisplayServer.get_name() == "headless"` or in CI/instant mode, animation must be instant/no-op: no Tweens, particles, shaders, audio nodes, or timers. `ci_smoke.gd` also enforces **zero autoloads**; prefer in-tree nodes/services (`UiFeedbackDirector` owned by `boot`) over global autoload addons.
5. **Multiplayer authority.** Host computes events/state; each client gets only its own projected view/events; all animation is presentation-local and never sent as game commands. Reconnect/catch-up must snap safely to the latest view.
6. **Pacing.** The game must stay playable at 2× speed / instant mode and readable at 1×. No per-action click gates. Decision prompts and legal input must not wait for flavor animations.
7. **Six-player readability.** Anchor lookups need seat ids (`seat`, `part`), not "me vs opponent". The current 2-side layout is a separate UI milestone, but do not hard-code new feedback to `arena._opponent`.
8. **Project constraints.** Godot 4.8, typed GDScript, `gl_compatibility` renderer, 1280×720 base with `canvas_items` stretch and expand aspect (`project.godot`), no paid dependencies, repo license not yet chosen (U-01).

---

## 2. Animation & feedback design language

### 2.1 Principles: "heavy, legible, never in the way"

- **The board is a press floor and ledger, not a slot machine.** Materials: soot-black cast iron, aged brass, warm amber gaslight, cold teal signal, cream paper, red wax, violet cipher ink. Motion should feel weighted and mechanical: short anticipation → quick travel → firm settle. Avoid rubbery bounce, long spins, constant idle wobble, and neon arcade particles.
- **Clarity > flair.** Every effect must answer one of: *what happened, to what, from where, and how much?* If an effect does not improve one of those, it is optional flavor and must yield under speed/skip/reduced-motion.
- **Three-layer beat grammar.** Every action beat has, at most:
  1. **Source** — brief pulse/lever pull/commit on the origin card, resource, or player rail (80–140ms).
  2. **Transit** — a readable connector or flight along the shortest path: beam, chain, ledger line, paper slide, coin/rivet arc (120–220ms).
  3. **Landing/delta** — the target badge/zone reacts, and a signed text/icon float states the exact delta (`+1 DEBT`, `WARD 2`, `-3 LIFE`, `BREAKTHROUGH 2`, `PINNED`). This is the most important layer: text, shape, and color together.
  - Optional **aftermath** (embers, steam, paper scrap, dust) is non-informational and droppable.
- **State is immediate; motion explains the delta.** Never animate the authoritative number from old to new (count-ups delay exact information). Keep the new value visible immediately, and float the delta + ghost previous value if helpful. For example: life snaps to 17; a `-3 LIFE` float and a brief red edge make the change legible.
- **One beat per cause.** Group simultaneous or causally identical events:
  - N tokens = one origin stamp + N staggered arrivals (35–50ms apart) + one float `+N CITIZENS`, not N independent beams.
  - A combat volley = block links first, then Vigil weight, then all damage hits together (30–40ms stagger if needed), then all lethal destruction together.
  - Start pipeline (S1–S9) = a compact center-rail checklist that ticks only steps with visible effects; empty steps do not each get a popup.
- **Duration envelope (Proposed, 1× speed):**

  | Beat class | Target duration | Notes |
  | --- | --- | --- |
  | Immediate UI acknowledgement (press/skip/deny) | 60–120ms | Never delayed by state refresh. |
  | Simple action (draw, process, play unit, concede ack) | 160–280ms total | One source pulse + one transit + one landing. |
  | Combat resolution (block + Vigil + damage + deaths) | 550–800ms total | Compress to ≤900ms even with many attackers; simultaneous wave. |
  | Start pipeline S1–S8 | 350–600ms (empty steps skipped); ≤900ms with Debt/Assemble | Only if not instant/speed mode; see §3.4. |
  | Signature moment (Leader destroyed, elimination, match end) | 600–1000ms once | May briefly hold, but never block prompt or concede; skippable. |
  | Batch hard cap (any action) | 1.1s at 1×, 0.55s at 2×, 0 at instant | Director adjusts/compresses above cap. |

- **Weight and easing vocabulary:** `TRANS_QUAD`/`TRANS_CUBIC` with `EASE_OUT` for travel; `TRANS_EXPO`/`EASE_OUT` for damage/stamp slams; small `TRANS_BACK` overshoot only for spawn/arrival of physical objects (cards, tokens, seals), never for damage numbers or life; mechanical anticipation (one or two frames of scale 1.03 or slight lift) before heavy drops; no infinite loops on board cards (except optional, very subtle Leader foil).
- **Motion never hides state:** floats are additive labels, not replacements; do not cover card names/P/T for more than ~0.3s; avoid large center-screen effects during a pending decision; decision modals sit above FX.
- **Non-color encoding:** every mechanic has a label, glyph, and shape direction in addition to color. Debt = ledger tally/brass chain, Ward = teal hexagonal plate/ring, Command = red/brass chevrons, Leverage = violet hollow coin/knotted tally, +1/+1 = green rivet/hex nut, Pin = iron clamp, Breakthrough = square-punched amber arrow, Vigil = teal downward weight, sacrifice = violet ink pull (not red shatter).

### 2.2 Faction voice (established motifs + proposed motion/sound)

| Faction | Motif vocabulary (from reset docs) | Proposed motion / effect voice | Sound palette (placeholder hooks) |
| --- | --- | --- | --- |
| **Industry** | Molten orange + aether-blue on soot; riveted plates, pressure gauges, gear-tooth halos, blueprints, shift bells, steam, hammers, rolling belts, clockwork leviathans | Piston-press thunks; belt/conveyor slides; gear rotation (90°); steam vent puffs; molten glow in counters; blueprint-line reveals; everything lands heavy and stays planted | Hammer/metal thunk, steam hiss, ratchet/gear clicks, shift bell, belt hum |
| **Military** | Banners, signal flags, drums, horns, watch-fires, drill yards, emplacements, requisition ledgers, chain-of-command sigils | Crisp linear "orders": flag snap, stamp "BY ORDER", precisely aligned formation shifts, drum-like hit-stop only on player damage/lethal; teal/steel defensive plate for Vigil | Drum hit, clipped horn/bugle, telegraph click, bolt/clack, low brass swell for Command |
| **Commerce** | Ledgers, wax seals, ribboned contracts, promissory notes, tally-chains, counting frames, coin-scales, contract bells, debtor ledgers | Paper slides, ink stamps, wax-seal presses, coin/scrip taps, scale tilt (Debt), abacus ticks; smooth ledger-line beams (thin ink trails rather than electric beams) | Coin clink, paper slide, stamp thud, ledger tick, small bell/till |
| **Government** | Wax seals, brass stamps, ledgers, writs, iron gates, census banners, gas-arc courtrooms, clock-tower hearts | Authoritative vertical stamps/gavels, seal press, writ unrolling, gate bars closing for Pin/Ward, orderly census tally; minimal lateral flash | Gavel/stamp thud, heavy iron gate, chamber bell/chime, pen scratch/typewriter tick |
| **Underworld** | Long ledger/favors, hollow coin, cipher marks and knotted wire, masks, black wax, dock manifests, gaslight | Smoke wipes, shadow slides, knotted-wire lines for Leverage, hollow-coin flips, match-flick ignitions, quick oblique "cut" for Leverage spends; violet/ink pulls for sacrifice; embers/ash for fallback | Muffled click, coin flip/ring, match strike, low plucked string, whispery paper/shadow swish |

**Shared mechanical colors (Proposed; keep current tokens but make them explicit and never color-only):**

- Damage/lethal: hot red-orange `#F26E5E`/existing `UiTheme.RED`; numbers use dark outline.
- Ward: cold teal `#5FD6D0`/`UiTheme.TEAL`; plate/ring, calm.
- Debt: brass amber `#FFB85C`; ledger/tally stamp.
- Command: signal red-brass `#E88F70`; chevrons/pips.
- Leverage: cipher violet `#C2A3FA`; hollow coin/tally.
- +1/+1 counters: stamped green `#7FEA9E`; rivet hex.
- Invalid/rejected: muted red outline + short horizontal shake; no sound or a single low click.
- Buffs/positive: green/teal; debuffs/penalties: amber/red, except life loss from Debt/effect/cost which uses a white-violet "life-loss" note distinct from damage.

### 2.3 Mechanic-by-mechanic choreography matrix (Proposed)

Priorities: **P0** = immediate/state-critical (prompt, denial, authoritative counters/life sync); **P1** = core readable beat; **P2** = non-informational polish (drop first under reduced motion/speed/low-end). Durations are 1× targets; total beat budget applies. "Clip" names are proposed planner clip kinds, not current code.

#### A. Cards, zones, resources, tokens

| Mechanic | Event(s) / public data | Primary visual beat | Supporting motion/VFX | Faction / sound hook |
| --- | --- | --- | --- | --- |
| **Draw** | `card_drawn` (`subject` = card, `controller` = drawer; own `card_id` only) | Deck pile lifts/pulses; card back slides/arcs to the drawing player's hand anchor; hand count ticks. Own card pops into hand. Opponent draw shows only deck pulse + hand-count tick (never card face/name). | Thin paper-trail beam (not a laser); 40ms stagger for extra draws; no big center toast. | Paper slip/flick `sfx.card.draw`; Commerce gets a crisp ledger tick. |
| **Process → capacity** | `unit_processed` (`context.faction`, `subject` card) + `resource_capacity_gained` (`context.source_kind`/`source`=`process`/`effect`/`initiative`) | Card leaves hand, stamps `PROCESSED`, slides/travels to Processing pile; faction resource chip gauge rises; `+1 <FACTION>` float over chip. | Press/lever thunk; card gets a brief amber edge; if `Mobilize` follows, affected units pulse power `+N` after the chip lands (not before). | Industry: press + steam `sfx.process.press`; others: stamp + gauge tick. |
| **Deploy Unit** | `unit_deployed` + `card_played` (ignore duplicate `permanent_entered_battlefield[deploy_from_hand]`) | Hand anchor flashes; unit card lands with a short piston drop and settles; playable/sick/fresh state is visible immediately. | Source→slot flight ghost/beam with 60ms transit; dust/steam ring at landing; `SUMMONING SICK` chip ticks on; payment pips stream from resource chips. | Unit-specific stamp (gear/flag/coin/seal/eye); `sfx.card.play_unit`. |
| **Deploy Leader** | `leader_deployed` (public tax in context/legacy `tax_generic` if present) | One-beat larger arrival: banner/name ribbon snaps out; Leader card lifts from Leader lane to Units with a heavier settle and a short faction-colored rim pulse. | If redeployed, show `+2 GENERIC TAX` stamp near the Leader slot/cost before/while it lands; tax badge persists. | Horn + heavy stamp `sfx.leader.deploy`. |
| **Deploy Infrastructure** | `infrastructure_deployed` (+ `card_played`) | Heaviest placement: infrastructure drops onto its lane, bolts/gear teeth lock, foundation line draws under it. | Two-frame weight hold; pressure gauge/steam or girders; persistent built-state chip. | Metal thunk + ratchet `sfx.card.play_infrastructure`. |
| **Play Directive** | `card_played` (`context.to_zone:"graveyard"`, card type `directive`; legacy `directive_played`) | Card rises from hand into a short-lived center ribbon showing its name (≤0.5s), then tears/burns/folds into paper strip traveling to the Graveyard tile. Effect clips follow from the source card. | Ink/paper dissolve ghost (not full photo-real); target beam to each target; source pulse. Do not hold the board for a long name reveal. | Paper rip/ink slash `sfx.card.play_directive`; Government seal-thump, Commerce wax-stamp. |
| **Set Operation** | `card_played` (`to_zone:"operation_zone"`) + own private identity; for opponent only "Operation set" (no card id) | Own: card slides face-down into Operations lane and gets a `SET` latch stamp; opponent: one face-down card back slides in with a lock click; no name animation. | Faint violet/ink rim; on trigger later, flip/reveal and fade to graveyard. Use `operation_triggered` / `operation_resolved`. | Lock click + low telegraph tick `sfx.operation.set` / `sfx.operation.trigger`. |
| **Token creation: Citizen** | `token_created` (`context.token_profile`: `citizen_token`, `count`, `instance_ids`, `source`) + corresponding `permanent_entered_battlefield[token]` (do not double-spawn) | Source pulses; a stamped citizen seal (C-ring, neutral paper grey) lands on the Units lane; N tokens pop in staggered 40ms with one shared `+N CITIZEN` float. | Paper/soot puff; tokens enter with `SUMMONING SICK`; no attack/block motion until legal. If space is tight, aggregate to a stack/badge pulse instead of N full beams. | Seal stamp + paper flutter `sfx.token.citizen`; Muster/Assemble/Fallback share the stamp but differ by source origin. |
| **Token creation: Conscript** | `token_created` (`conscript_token`) | Same batch arrival, but with a clipped red/amber "CONSCRIPT" stamp, a flag-pennant dip, and `CANNOT BLOCK` / `MUST ATTACK` chips ticking on. | More angular, quick march pop (scale/skew subtle); avoid treating them as ordinary Citizens (keeps forced-attack readable). | Sharp conscription stamp + snare tap `sfx.token.conscript`. |
| **Exert / commit** | `unit_committed` (`context.reason`: `exert`, `attack`, `block`, `effect`) | Card dims/desaturates slightly, tilts/locks toward committed state, and gets a `COMMITTED` chip; for `exert`, a lever/steam puff emits from the unit and the costed ability source pulses. For attack/block, the commit rides the attack/block lunge (no double tilt). | For exert cost: 2–3 pips/steam particles; for effect commit: violet/slate pull. Keep card art/text legible (use saturation/overlay, not near-invisible alpha). | Lever clunk `sfx.unit.exert`; attack/block use their own sounds. |
| **Ready** | `unit_ready` (emitted only committed→ready; `context.reason` `start_s5` or effect) | Card rotates/un-dims back upright with a green/teal tick; stagger 25–35ms left-to-right across the row. Do not animate units that were already ready. | At S5, a single "ready sweep" pulse across the row + soft ratchet rather than 20 separate pops. | Soft ratchet/click `sfx.unit.ready`; one sound per group. |
| **Resource spend** | `resource_spent` (or payment in `card_played` context) | Resource chip dims/drains; small pips fly from chip to card/ability source then are absorbed. | Use one trail per color, not one per resource point; pair with `card_played`/`ability_activated` so speed doesn't double-play. | Coin/dial tick `sfx.resource.spend`; generic pool uses neutral grey pips. |
| **Resource capacity / card reclaim** | `resource_capacity_gained`, `processing_left` (capacity lost), `card_entered_graveyard`/`card_played` from processing, etc. | Chip gauge rises (green) or drops (red) + float `±N FACTION`; processed card leaving Processing flips toward destination; capacity loss mark appears on chip. | Optional red ledger scratch. Only use events actually in launch vocabulary; for non-launch reclaim flows use generic zone-move clip via canonical `card_played`/`card_entered_graveyard` if present. | Gauge hiss/ratchet `sfx.resource.gain` / `sfx.resource.loss`. |

#### B. Combat

| Mechanic | Event(s) / data | Primary visual beat | Supporting motion/VFX | Sound |
| --- | --- | --- | --- | --- |
| **Attack declaration** | `attack_declared` (once per declaration), `unit_attacks` (per attacker, `context.defending_player`/`target_seat`), `attacked` | On Confirm Attack: each attacker lunges 10–16px toward its target and settles into committed tilt; arrow/chain lines from each attacker to target's LIFE bar (stagger 40ms, shared target anchor pulse). Float `ATTACK` only once per target, not per attacker. | Conscripts get a forced-march marker; attack-trigger window follows as a separate sub-beat (`unit_attacks` triggers: Assess → Debt stamp; Warrant → Pin clamp; Collect → power bump; Extort → Leverage pip flight). | Horn/telegraph + card scrape `sfx.combat.attack`; trigger sounds follow their mechanic. |
| **Blockers / Vigil block trigger** | `unit_blocks` (per blocker, `context.attacker`), `unit_blocked` (only if used), plus temporary power changes. Note: temporary stat changes currently emit raw `stats_modified` (`target_instance_id`, `power`, `toughness`, `duration`) from `EffectExecutor._modify_stats`; it is not in `LAUNCH_EVENTS`. | Step 1: blocker cards slide/lunge to meet attackers; teal link chains draw blocker→attacker with order pips `1,2,3` when multiple. Step 2 (Vigil window): for each `Vigil N` blocker, a teal weight/press drops onto the blocked attacker; its power badge dips and floats `VIGIL -N` before damage numbers. | Prefer a canonical power-change event (or add `stats_modified` to the contract/registry with tests) or infer the displayed modifier only from the `unit_blocks` trigger + projected card `base_power` vs `power`; **do not recompute rules in UI**. Prefer additive event context if available. | Chain rattle + dull weight `sfx.combat.block`, `sfx.combat.vigil`. |
| **Combat damage to units** | `damage_dealt` with `context.target_kind:"card"`, `context.kind:"combat"`, `target_instance_id`, `source_instance_id`, `amount` | All damage in the volley lands in one beat (stagger 0–35ms if unreadable otherwise): target card flashes warm white/orange (1–2 frame hit-flash), recoils 3–5px, and slams a bold `-N` float onto the P/T badge; remaining toughness updates immediately. | Local hit-stop 25–45ms only for multi-hit/lethal/player damage (presentation clock, not `Engine.time_scale`); spark/ember burst P2; no full-screen flash. | Heavy impact `sfx.damage.unit` (rate-limited per volley). |
| **Combat damage to player / unblocked** | `damage_dealt` with `context.target_kind:"player"`, `kind:"combat"`, `attacker_instance_id`, `amount`, `life_before/life_after`, `ward_absorbed` | Attacker's line lands on target LIFE bar; LIFE label jolts with `-N LIFE` (actual life delta = `life_before - life_after`); if Ward absorbed, Ward plate animation runs **before** the life hit. | Local or arena-rail shake 2–4px for player damage; brief red edge overlay ≤8% alpha, not full-screen white. | Life-hit thunk + low tick `sfx.damage.player`; Ward chime first if absorbed. |
| **Breakthrough overflow** | Not a separate launch event: emitted as `damage_dealt{target_kind:"player", kind:"combat"}` with `attacker_instance_id` after blocked combat; batch has `unit_blocks` linking that attacker | After blocker hits land, a distinct amber/red square-punch arrow/streak launches from the blocked attacker **past** the blockers into the target LIFE bar; label `BREAKTHROUGH N` (and `WARD ABSORBED M` if applicable). | The blocker hit and player hit are separated by ~80ms so "excess through blocker" reads; if no Breakthrough damage reaches the player, no line is drawn. | Punch-through thud + paper/chain snap `sfx.combat.breakthrough`. |
| **Lethal / destruction (combat cleanup)** | `unit_destroyed`/`permanent_destroyed`/`leader_destroyed` (emitted at cleanup checkpoint), optional `card_entered_graveyard` (skip duplicate for same card) | Lethal targets get a 60–100ms cracked red outline / `LETHAL` stamp at the hit beat; then in a cleanup beat after all damage, destroyed cards shatter/collapse into embers/ash and stream to the Graveyard; `DESTROYED` float, then `Fallback` tokens pop from the dying card's last position with 80ms delay. Tokens vanish cleanly (no graveyard). | Slag/ember burst for Industry/Military; torn paper/wax for Commerce/Government; smoke/ink for Underworld. Keep card readable until hit beat ends. True card-face dissolve needs ghost/keyed widgets (Phase 2); MVP uses impact + ember burst at old rect. | Shatter/steam release `sfx.unit.destroyed`; token fade `sfx.token.vanish`; Fallback stamp follows. |

#### C. Counters, statuses, life, costs

| Mechanic | Event(s) / data | Primary visual beat | Supporting motion/VFX | Sound |
| --- | --- | --- | --- | --- |
| **Ward gain** | `counter_added` with `context.counter_id:"ward"` on player (no dedicated ward_gained event) | Teal hexagonal plate/ring stacks around the player's counter badge/LIFE bar; `WARD +N` float; Ward label updates immediately. | Ring count/layers approximate value without giving false precision; no cap bar (Ward has no cap). | Calm metallic/glass chime `sfx.ward.gain`. |
| **Ward absorbs damage** | `ward_absorbed` (`amount`, `context.kind`, `ward_after`) emitted before `life_lost`/damage result; also generic `counter_removed{ward}` duplicates — **use `ward_absorbed` as primary and suppress the duplicate removal clip** | Teal plate flashes/cracks to intercept the incoming line/number at the LIFE bar; `WARD ABSORBED N` float; if fully absorbed, LIFE number does **not** flash red and shows `0 LIFE LOST` or calm tick; if partially absorbed, plate shatters for the absorbed part, then remaining red life hit follows. | Plate shards (2–4) fall; calm chime if fully absorbed; sharp second hit if life loss. Never show Ward blocking `lose_life`. | Glass/steel clang `sfx.ward.absorb`; if remainder, then `sfx.damage.player`. |
| **Ward expiry** | `ward_expired` (`amount`, S6) + duplicate `counter_removed{ward, reason:"ward_expired"}` — primary `ward_expired` | At Start S6, Ward plate dissolves/cracks into vapor and fades with `WARD EXPIRED`; no damage flash. | Only if Ward > 0; on opponent turns if visible; skip in instant mode. | Soft hiss/fade `sfx.ward.expire`. |
| **Debt added** | `debt_added` (`amount` added, `debt_after`, target seat in `context.target_seat`/`subject`, cause) + duplicate `counter_added{debt}` — demand semantic event | Brass ledger/tally stamp slams onto the target's Debt badge/rail: `+N DEBT` (show `DEBT 2/3` updated instantly); excess over cap gets small muted `CAP 3` tick, no life change. | Ledger paper strip/chain accent; if self-Debt, same but from own icon. Debt projection badge immediately reflects new start-of-turn projection. | Pressed seal/tally `sfx.debt.add`; heavier when reaching cap or projected lethal. |
| **Debt auto-pay / card pay** | `debt_paid` (`paid`/`amount`, cause `start_s7` or card) + possibly `counter_removed{debt}`; use `debt_paid` primary and suppress matching generic counter removal | At Start S7: primary resource chip drains by each paid unit in sequence (~70ms per step, max 3) while Debt tally ticks down in sync; `DEBT PAID N` float; no optional prompt. Card-driven payment uses same coin/ledger flight from source to Debt badge. | If paid fully, Debt badge clears; if partially remains, projection updates. | Coin scrape + ledger tick `sfx.debt.pay` (one sequence, pitch variation per point). |
| **Debt unpaid / life loss** | `debt_unpaid` (`amount`) followed by `life_lost` (`cause:"debt"`, subject seat) | After paid portion, each unpaid Debt point snaps a brass chain/tally; LIFE label flashes with **violet-white** `-N LIFE` float (not red-orange damage color); Debt badge remains (Debt persists!) with remaining count. | Local LIFE jolt; no Ward plate appears; if lethal, show `LETHAL` then elimination beat. | Heavy chain snap + hollow thud `sfx.debt.unpaid`; distinct from damage. |
| **Life loss (non-damage)** | `life_lost` (`cause` in `{effect, cost, debt}`; note damage to players is in `damage_dealt`, not `life_lost`) | LIFE label shiver + violet-white `-N LIFE` float; bypasses Ward visually (no plate); for `cost`, show cost pip/origin pulse then life drain. | Cause-specific icon: chain (debt), blade/ink (effect), blood-drop/ledger (cost). | `sfx.life.lose` or cause hook. |
| **Life gain** | `life_gained` | Soft green/ivory pulse on LIFE; `+N LIFE` float; no flashy heal beam. | Optional ember-warm glow. | Soft bell/tick `sfx.life.gain`. |
| **Command gain/spend** | `counter_added` / `counter_removed` (`counter_id:"command"`, reason; cap 5; overflow is carried as fields on the counter event; only Debt and Leverage have dedicated overflow events) | Gain: red-brass chevron pip arcs from source to Command badge; badge ticks up with a punch; `+N COMMAND` float. Spend: pips leave badge and snap into the ability source; `-N COMMAND`; if capped, small `CAP 5` muted tick. | Chevron/baton-bar shape inside badge; keep chip text `CMD x/5`. | Short brass click/drum tap `sfx.command.gain` / `sfx.command.spend`. |
| **Leverage gain/spend** | `counter_added` / `counter_removed` (`counter_id:"leverage"`, cap 6, overflow `leverage_overflow`) | Gain: violet hollow coin/tally arcs from source to Leverage badge; badge ticks with a tight punch; `+N LEVERAGE`. Spend: hollow coins flip out to source/ability, badge drains; `LEVERAGE` text stays readable. | Knotted-wire trail; overflow shows `CAP 6` and discards extra with no gain. | Coin flip/ring `sfx.leverage.gain` / `sfx.leverage.spend`. |
| **+1/+1 counter add/remove** | `counter_added` / `counter_removed` (`counter_id:"+1/+1"`, target card) | Green/brass rivet/hex nut stamps onto the card's P/T corner; P/T badge ticks green (`+1/+1`) and `P/T` changes instantly; float `+N/+N` or one rivet with `xN`. | For N>1, show one stacked rivet (`xN`) not N separate stamps; overflow no. | Rivet click `sfx.counter.add` / `sfx.counter.remove`. |
| **+1/+1 counter move (Refit)** | `counter_moved` (`from_instance_id`, `to_instance_id`, amount; **no add/remove events** by contract) | Green rivets lift off source, arc across to destination, and seat themselves; both P/T badges update; floats `-N/+N` on source and `+N/+N` on destination. | One arc per group of counters; source pulse green-out, destination green-in. | Rivet slide + click `sfx.counter.move`. |
| **Pin** | `status_added` (`status_id:"pinned"`, target card); clear `status_removed`; never stacks | A heavy iron clamp/U-staple drops onto the card, card dips 1–2px and gets `PINNED` chip; target's attack/block affordances dim (UI computed from legal actions, not inferred). Clear at S5: clamp releases/pulls off with a small dust puff; `UNPINNED`/chip clears. | Pin direct gavel/clamp sound; clear is soft ratchet. If Pin is applied via Warrant, attach to attack-trigger sub-beat. | `sfx.status.pin` / `sfx.status.unpin`. |
| **Sacrifice (cost/effect)** | `unit_sacrificed`/`permanent_sacrificed`/`leader_sacrificed`; tokens still emit then vanish; not destruction | Deliberate **pull** rather than shatter: violet/ink tether drags the card/piece toward Graveyard (or off-board for token) with `SACRIFICED` stamp; for Buyout, green rivets fly from the sacrificed unit into the buyer **before** it leaves; no destroy explosion. | Softer, quicker than destruction (180–260ms); source/cost pulse. | Vacuum/ink pull + ledger line `sfx.sacrifice`; Buyout adds counter stamp. |
| **Fallback trigger** | `unit_destroyed` + subsequent `token_created{citizen_token}` (same batch) | After the destroyed card's ember burst, tokens pop from its last location with `FALLBACK N` curly-brace ribbon and `+N CITIZEN` float. | Share source anchor; 80ms offset; do not animate before destruction; reduced motion shows immediate token pop + float. | Destruction sound tail resolves into citizen seal stamp. |
| **Discard / exile** | `card_discarded`, `card_exiled`, `card_revealed` | Discard: hand card flips/tumbles to Graveyard with paper flick; Exile: violet vacuum/writ tear from source to Exile tile, `EXILED` stamp; reveal: card lifts and turns face-up briefly with `REVEALED` label. Token exile = token fizzles/vanish, not Exile pile. | Public vs hidden projection governs whether face is shown; for opponent random discard from hand, show card back unless the rules event reveals it. | `sfx.card.discard`, `sfx.card.exile`, `sfx.card.reveal`. |

#### D. Lifecycle, turn structure, decisions

| Mechanic | Event(s) / data | Primary visual beat | Supporting motion/VFX | Sound |
| --- | --- | --- | --- | --- |
| **Phase change / turn banner** | `phase_started`/`phase_ended` (`context.phase` string), `turn_started`/`turn_ended`, legacy `phase_changed` | Center phase rail ticks from old to new phase (90–140ms sweep); on turn change, a slim top-center banner `TURN N — <seat>` slides in/out in ~0.5s and does not cover the board center. Active player rail gets a steady teal edge highlight (no pulsing idle loop). | No full-screen wipe. Phase label in `_step_nodes` should update immediately. | Soft mechanical relay tick `sfx.phase.tick`; turn start low horn/steam release `sfx.turn.start`. |
| **Start pipeline S1–S9** | `phase_started{phase:"start"}` then S2 refresh (no event), S3 `resource_capacity_gained{source:"initiative"}`, S5 `unit_ready`+`status_removed`, S6 `ward_expired`, S7 `debt_paid`/`debt_unpaid`/`life_lost`, S8 `turn_started` + trigger events | Compress into one **Start strip**: small icons S2–S8 light in sequence only for steps that have effects; skip the rest. S2 resource chips glint/fill; S3 initiative chip pops; S5 ready sweep; S6 Ward fades; S7 Debt collection (own dedicated beat, max 3 steps); S8 trigger pulses. Draw phase follows with draw animation. | Total 350–600ms typical, ≤900ms when Debt/Assemble/start triggers fire. No nine modal popups. Avatars/rail show rhythm; banners are compact. | One start relay click, resource fill glint, then Debt/trigger sounds; stop strip sound after one play. |
| **Debt collection (S7, special)** | As above; also pre-turn Debt projection in `PlayerView.debt_projection` | Before collection, if lethal, projection already shows red `LETHAL` on badge (static). At S7: paid portion drains primary chip and Debt count in sync; unpaid portion snaps chain and violet-white life loss; if life ≤ 0, elimination beat follows before S8 triggers. Debt that remains visibly stays on badge. | Do not animate "debt clears" if it persists; clear only paid points. If zero paid, skip coin drain, go straight to unpaid chain. | `sfx.debt.pay` sequence → `sfx.debt.unpaid` → optional elimination tail. |
| **Triggered abilities / Operations** | `ability_activated`, `operation_triggered`, `operation_resolved`, `card_revealed`; trigger-order decisions in pending view | Activating source pulses; a small `TRIGGER`/ability-name ribbon tags the source; a ring/beam links source to target; resolved trigger ticks a check mark on the source card. If a trigger-order prompt is pending, source cards show numbered order chips; modal appears immediately. | Avoid animating every queued trigger at once; resolve in event order as separate 150–220ms beats; batch identical triggers with count `xN`. | Ability stamp/whoosh `sfx.ability.activate`; operation lock-click/flip `sfx.operation.trigger`. |
| **Leader destroyed / return** | `leader_destroyed` / `leader_sacrificed` + `leader_left_battlefield` (public reason/tax), `leader_deployed` later with tax context | Card takes hit; a brass/red fracture runs across the Leader frame; Leader card leaves Units, streams back to Leader Zone as a distinct `LEADER RETURNED` banner (or `LEADER SACRIFICED` violet for sacrifice); a persistent `+2 GENERIC TAX` stamp lands on the Leader slot. Redeploy later shows the tax stamp in its cost/payment beat. | Larger local impact allowed once per event (≤0.9s); does **not** imply player elimination. Ember/steam depending faction. | Leader crack + low horn `sfx.leader.destroyed`, return stamp; redeploy horn. |
| **Elimination** | `player_eliminated` (`context.reason`), view `status` | Target LIFE bar cracks and desaturates; their mat dims/desaturates to a "closed ledger" grey over 250–400ms; their permanents fade/slide off in one grouped sweep; a `ELIMINATED — <reason>` banner over their side. In 1v1 this leads into victory; in future FFA the remaining seats stay lit. | No celebratory confetti on elimination. Keep board readable for triggers? Elimination already cleaned up by engine; animate from old snapshot. | Heavy ledger close/steam release `sfx.player.eliminated`. |
| **Victory / defeat** | `game_ended`, `player_eliminated`; view `game_over`, `winner_seat`, `is_draw` | After final beat (~0.45s delay), game-over overlay stamps in: `VICTORY`/`DEFEAT`/`DRAW` seal drop, faction-tinted rim light, final life/turn summary. Must be dismissible immediately (`View Board`), and skipping ends delay. | Restrained; no long unskippable intro. Seal/stamp for all factions, color varies. | Short horn hit + low chord `sfx.match.end`; no loop required. |
| **Decision prompts** | `pending_decision`/`pending_decisions` in view; `decision_resolved` internal; UI modals | Prompt/modal appears **immediately** on view refresh: amber border sweep (120ms), title stamp; no queued waiting. Minimize→Open Decision flow unchanged. When answered, modal closes instantly and its action beat plays. | Optional sound; never add a blocking countdown or "click to continue" step. Target-choice lines on board use dashed ink/telegraph line from source to candidates, with hover thickening. | `sfx.ui.prompt` (soft telegraph), `sfx.ui.confirm`, `sfx.ui.deny`. |
| **Costs & payment** | Payment fields in `card_played` context / `ability_activated`; `resource_spent`, `unit_committed{reason:"exert"}`, `unit_sacrificed`, `card_discarded`, `card_exiled`, `counter_removed{command/leverage}`, `counter_moved`? (remove_counter for cost) | On commit (after action accepted), show each cost type in a fast sequence (≤220ms): resource pips fly to the source; Exert lever/steam on the unit; sacrificed unit pulls; discard card flicks; Command/Leverage pips leave badge; life cost violet tick. Then effect beat begins. | For multi-resource payments show colored pips in one stream; no extra prompt. Rejected action = red deny pulse on source/button + log, zero state/board animation. | Cost sounds layer in order; cap to 2 simultaneous layers. |
| **Rejected action / invalid target** | `submit_action` error or drop validation message | Source/button/zone gets a short horizontal deny shake + red outline (120ms); log appends `Rejected: CODE`; no state or board change; no error modal. | Never flash entire screen; no negative sound spam. | Single low UI deny click `sfx.ui.deny`. |

### 2.4 Sound/VFX hooks (visual-first, audio-ready)

- Proposal: the planner emits **hook ids** (`sfx.*`) and optional `vfx.*` tags, not audio/video calls. The executor asks `AudioDirector.play(hook_id, {event_seq, intensity, seat})`. This keeps sound mappable, testable, mutable, and completely optional.
- Representative hook set (placeholder names; create real assets later):
  - UI: `sfx.ui.hover`, `sfx.ui.press`, `sfx.ui.confirm`, `sfx.ui.deny`, `sfx.ui.modal_open`, `sfx.ui.modal_close`.
  - Cards/zones: `sfx.card.draw`, `sfx.card.play_unit`, `sfx.card.play_infrastructure`, `sfx.leader.deploy`, `sfx.card.play_directive`, `sfx.operation.set`, `sfx.operation.trigger`, `sfx.card.discard`, `sfx.card.exile`, `sfx.card.reveal`, `sfx.unit.destroyed`, `sfx.sacrifice`.
  - Resources/tokens: `sfx.process.press`, `sfx.resource.gain`, `sfx.resource.spend`, `sfx.token.citizen`, `sfx.token.conscript`, `sfx.token.vanish`, `sfx.counter.add`, `sfx.counter.remove`, `sfx.counter.move`.
  - Combat: `sfx.combat.attack`, `sfx.combat.block`, `sfx.combat.vigil`, `sfx.damage.unit`, `sfx.damage.player`, `sfx.combat.breakthrough`.
  - Counters/life/status: `sfx.ward.gain`, `sfx.ward.absorb`, `sfx.ward.expire`, `sfx.debt.add`, `sfx.debt.pay`, `sfx.debt.unpaid`, `sfx.command.gain`, `sfx.command.spend`, `sfx.leverage.gain`, `sfx.leverage.spend`, `sfx.life.gain`, `sfx.life.lose`, `sfx.status.pin`, `sfx.status.unpin`.
  - Turn/match: `sfx.phase.tick`, `sfx.turn.start`, `sfx.leader.return`, `sfx.player.eliminated`, `sfx.match.end.victory`, `sfx.match.end.defeat`, `sfx.match.end.draw`.
- **Sound rules:** rate-limit identical hooks (e.g., min 45–60ms; max 2–3 per 150ms), stagger batched events then play **one** aggregate sound (e.g., 3 tokens = one stamp, not three), add pitch/volume randomization (`±4–8%`) via `AudioStreamRandomizer`, cap voices, never play hidden-info sounds (opponent private draw must not reveal card identity by unique sound).
- **VFX hooks:** `vfx.impact_spark`, `vfx.ember_burst`, `vfx.steam_puff`, `vfx.paper_scrap`, `vfx.dust_settle`, `vfx.ink_pull`, `vfx.ward_ring`, `vfx.rivet_arc`, `vfx.chain_snap`, `vfx.seal_stamp`. All optional and droppable by quality tier/reduced motion.

---

## 3. Choreography & timing architecture

### 3.1 Data flow (Proposed target)

```text
Action (human / AI / remote intent)
        │
        ▼
Authoritative engine / host (rules, PRNG, state hash)
        │  returns ordered events + per-seat PlayerView
        ▼
Seat-projected EventBatch  ──►  log / AI / bots (not UI)
  {batch_id, epoch, seq_first, seq_last, viewer_seat,
   events (projected), view_before_summary?, view_after}
        │
        ▼
UiFeedbackDirector (presentation-local Node owned by boot)
  ├─ captures before/after anchor snapshots from UiArenaView
  ├─ calls pure FeedbackPlanner → FeedbackPlan (beats/clips/hook ids)
  ├─ enqueues plan with pacing class
  ├─ UiFeedbackSequencer (pure clock/queue) drives timing & priorities
  └─ EventExecutor / UiArenaFeedback applies clips + FxPool + AudioDirector
        │
        ▼
Board state (already authoritative view) + ephemeral overlays
```

Key rules:

- **The view is truth.** `UiArenaView` always renders the latest `PlayerView` immediately. Motion never owns a game value. If a plan fails, is skipped, or arrives late, the board still shows the correct final state.
- **Planner inputs:** projected event batch, `viewer_seat` (for seat labels), `view_before`/`view_after` *display summaries* (life, counters, zone counts, card positions, pending prompt state), and `rules_mode`. Planner never sees full `GameState`; never reads hidden fields. In single-player local host, project events for the human seat before handing them to UI/log/audio; keep raw engine events only in engine/replay/debug layers. AI receives no presentation events.
- **Event projection** (new, core-level pure helper, e.g. `EventProjection.for_seat(events, viewer_seat, mode)`): allowlist public fields + viewer-owned private fields; strip `card_id`, `instance_id`, hidden-zone names, and operation identities from opponent private events; replace with count/seat/face-down markers. Fail closed for unknown event types. This is the same helper future `src/net/` should use. Tests: leak probes on every launch event, analogous to PlayerView leak tests. **This is the single most important prerequisite before richer feedback/logging.**
- **Anchor snapshots:** `UiArenaView.capture_anchors()` returns a plain dictionary: card id → global rect/center and mode, seat → {life, bar, counters, resources, deck, hand, processed, graveyard, leader, operations, units, infrastructure section centers}, plus pending controls. Director captures `before` *before* the new view is applied, and `after` immediately after. The executor resolves semantic anchors (`card:12`, `seat:1.life`, `seat:0.resource:industry`, `section:0.graveyard`) against the snapshot pair; no shared `_prev_widget_centers` across batches.
- **Epoch/batch identity:** every match gets a monotonically increasing `epoch`; each accepted action gets `batch_id`; the sequencer drops any callback whose epoch/batch is stale. New match/setup/reconnect increments epoch, cancels tweens/timers, clears FX pools, resets state.

### 3.2 Pure planner contract (Proposed)

`FeedbackPlanner.plan_batch(batch, anchors_before, anchors_after, ctx) -> FeedbackPlan` (pure, RefCounted, typed GDScript; no `Node`, no `SceneTree`, no `Time`, no randomness, no rules calls):

```text
FeedbackPlan {
  plan_id, epoch, batch_id,
  priority: int,               # highest urgency in batch (P0..P2)
  input_policy: "none" | "ack" | "modal",
  beats: Array[Beat],          # ordered
  estimated_duration: float,   # computed, capped by director
  audio_hooks: Array[String],  # for tests/dedup, actually emitted per clip
  diagnostics: Array[String]   # e.g. "no_visual_for:event_name" (debug/test only)
}
Beat {
  at: float | "after_prev",    # beat-relative start or sequential
  duration: float,
  priority: int,
  clips: Array[Clip],          # parallel within beat
  collapse_if: "reduced_motion" | "speed_ge_2x" | "never" | ...
}
Clip {
  kind: String,                # spawn, fly, beam, link, stamp, float, pulse,
                               # flash, shake, plate, ring, debris, banner,
                               # phase_tick, deny, prompt, sound, pause ...
  anchor: Anchor,              # semantic target, e.g. card/seat/section/screen
  from: Anchor? , to: Anchor?,
  text: String?, icon: String?, tone: String,   # tone maps to color/shape
  duration: float, delay: float,
  priority: int, tier: int,    # tier 1 essential, 2 polish
  sfx: String?, sfx_throttle_key: String?,
  dedupe_key: String?          # suppress semantic/generic duplicates
}
```

Planner normalization reads the **canonical** fields (`subject`, `source`, `amount`, `context`) and maps event names exactly as in `EventContext.LAUNCH_EVENTS`; a `LegacyFeedbackAdapter` can translate legacy-mode bridge events/aliases into the same normalized events so the core planner stays single-path. Keep payload compatibility in one adapter rather than branching `if legacy` throughout clips.

**Dedupe and simultaneity rules (explicit, testable):**

- `token_created` is the single source for token arrivals; ignore `permanent_entered_battlefield{reason:"token"}` so tokens are not double-spawned.
- Deployment: `unit_deployed` / `leader_deployed` / `infrastructure_deployed` are primary; ignore the preceding `permanent_entered_battlefield` and following `card_played` for arrival (but use `card_played.payment` for cost pips).
- Semantic player-counter events beat generic counter events for the same change:
  - `debt_added` suppresses `counter_added{counter_id:"debt"}` in the same beat window.
  - `debt_paid` suppresses `counter_removed{debt, reason:"debt_paid"|"start_s7"}`; `debt_unpaid` + `life_lost{cause:"debt"}` form one collection beat (do not show two life losses: `debt_unpaid` is the ledger label, `life_lost` is the actual life change).
  - `ward_absorbed` suppresses `counter_removed{ward, reason:"ward_absorbed"}`; `ward_expired` suppresses `counter_removed{ward, reason:"ward_expired"}`.
  - `counter_added{ward}` is the Ward gain visual (no dedicated gain event).
- Destruction/sacrifice: `unit_destroyed`/`permanent_destroyed`/`leader_destroyed` or `*_sacrificed` is the removal beat; suppress the immediately following `card_entered_graveyard` for the same instance in the same cleanup wave to avoid double-destroy floats. `card_entered_graveyard` is used for non-destruction zone changes (e.g., Directive) when no `card_played` beat covers it.
- Combat volley: group contiguous `damage_dealt{kind:"combat"}` events into one beat; card damage and player damage are clips in that beat with staggered landing (blocker hits → breakthrough player hit); group contiguous destruction events that follow into the cleanup beat. If events from a batch are not contiguous due to triggers, preserve rule event order: add trigger beats between damage and further damage as emitted; do not reorder events.
- Life/damage: `damage_dealt{target_kind:"player"}` already includes `life_before`, `life_after`, `amount`, `ward_absorbed`; do not expect a separate `life_lost` for damage. Show absorbed vs life loss from those fields.
- Multiple additions of the same thing: aggregate text per target per beat (`+2 CITIZENS` once), stagger only the visual arrivals.

### 3.3 Sequencer, priorities, batching, pacing

**Pure `UiFeedbackSequencer` (RefCounted; no scene tree):**

- State: `epoch`, `queue` of scheduled plans, `active_plan`, elapsed time, `speed`, `instant`, `skip_requested`, `hold_remaining` (presentation-local hit-stop), `paused`.
- API: `enqueue(plan)`, `tick(delta_seconds) -> Array[DueClip]` (or event callback list), `finish_current()`, `finish_all()`, `skip_to_end()`, `set_speed(x)`, `set_paused(bool)`, `cancel_all()`, `is_idle()`, `pending_count()`, `current_beat_index()`.
- Deterministic tests advance it manually with fixed dt (e.g., `tick(1/60.0)`), no real timers, no awaits, no frame dependency.
- **Playback policy:** process plans FIFO for rule order, but split by input policy:
  - `ack`/`none`: plays non-blocking; new input is always accepted by `boot` immediately; a new batch queued behind starts after current or can interrupt if queue age exceeds threshold (catch-up rule below).
  - `modal`: modal is shown by `boot` immediately, **not** by sequencer; animation continues or is collapsed as needed. Decision input never waits for a plan.
  - **Never block state/legal input on a queued animation.** If a user submits another action while plans are pending, enqueue the new batch and fast-forward older batches if needed (§3.4). This preserves the current fast interaction model.
- **Priority classes:** `P0` immediate (prompt/deny, authoritative life/counter display sync — these are not sequenced), `P1` core beat, `P2` polish. Within a plan, P2 clips are dropped or shortened first under reduced motion, low quality tier, speed ≥ 2×, or overload. A new P0 prompt does not cancel queued P1 motion; it simply renders immediately above it.
- **Simultaneity batching:** beats express parallel clips; the planner produces at most ~6–8 beats per batch. Executor collects clips due in a beat and applies them in one pass (e.g., one shake per target, one float per target). The sequencer never fires raw events independently of beats.

### 3.4 Pacing, input acknowledgment, skip/fast-forward, catch-up

- **Action acknowledgement latency:** local human action gets an immediate UI ack (≤1 frame): button/card press state, or plan's first pulse begun on the same frame as state update. Do not delay board update or modal for animation. For AI / remote batches, ack isn't local; pacing starts on arrival.
- **Replace fixed delays:** AI step wait and auto-phase wait become `base_wait / speed`, and should be coordinated with director `queue_lag`:
  - Suggested normal: AI action gap ≈ 0.22–0.30s between batches at 1× (plus animation duration is overlapped, not serialized fully), auto-phase no-action delay ≈ 0.18–0.24s; if an auto-phase produces new Start/Draw events, extend only if needed for readability (cap).
  - Simpler **Implementation choice** for Phase 1: `effective_delay = max(0.08, base_delay / speed)`; if `director.is_busy()` and current batch age < 0.45s, defer AI/auto-phase until current batch finishes; then step. This avoids stacking without making every action sum to 1s. At 2×/instant, delays scale down or become 0.
  - **Never use timers for correctness**: all pacing checks re-validate epoch/action count/condition after await, like current generation guards, or better, drive them from sequencer callbacks/tick instead of `await create_timer`.
- **Speed control (Proposed):** visible control in top bar (or settings + hotkey): `Normal`, `Fast (1.5× or 2×)`, `Instant`. Speed scales plan beat durations, pacing waits, and AI delays; it does not alter rules or audio sample pitch (duration scale only delays; audio hooks play at normal pitch, aggregate/trim). Global `Engine.time_scale` is forbidden for this.
- **Skip / fast-forward (Proposed):**
  - Default input action "Skip Playback" (e.g., hold Space when a text field is not focused, plus a small center-bar `Skip` affordance only while `director.busy`). Pressing once finishes the current beat/plan; holding fast-forwards through queued plans. On the end/victory overlay, skip removes the 0.45s delay.
  - Clicking on the board background during playback skips the current plan; clicking an interactive card/button still performs its normal action (no "click to advance" gate, no swallowed clicks). No per-beat click-through mode in normal play.
  - **No undo/rewind.** Accepted actions are irrevocable; animations never imply reversibility. Do not animate a card flying back from a drop or allow rewinding. If an action is rejected (local validation or remote stale), show deny ack on source/button and log; no board animation.
- **Catch-up rule (queue lag):** if the presentation queue is behind the authoritative view by more than `max_lag` (e.g., 2 batches or 1.5s estimated play time, or any `epoch`/full-view resync), the director calls `finish_all()` (instant) and only animates the newest batch with a compressed `minimal` profile. This matters for AI speed toggles, remote opponent turns, reconnect, and tab-out.
- **Interrupts/cancellation:**
  - New match / return to setup: `epoch += 1`; kill active tweens, clear FX/pool nodes, drop queue, reset sequencer, clear per-batch snapshots; no pending callback may run.
  - Reconnect / full view resync: cancel queue and snap UI to latest view; optional small `RECONNECTED` toast; no replay backlog (or only a single summary log entry).
  - Concede/game over: flush lower-priority queued plans; show result after a short skippable beat or immediately if instant/reduced.
  - Modal opens: do not cancel board animations necessarily; modal sits above FX; if a new decision prompt is waiting, any local animation queue may finish/skip in background. The modal's own presentation is immediate.
- **Cleanup safety:** executor resolves anchors at clip start, checks `is_instance_valid`/inside tree, and twens/pools have cancel handles. Clips never `await` nodes across state changes. Shared materials/tweens are released; pools capped. A batch's plans are immutable after creation; executor receives snapshots so it never reads a widget that has been freed.

### 3.5 Multiplayer (future M6, design now)

- Host computes accepted-action events and per-seat views; uses `EventProjection.for_seat()`; sends each client `{batch_id, seq range, projected events, view}`. Clients never receive raw host events or hidden fields; audio/hook names are derived locally from projected events only.
- Client `UiFeedbackDirector` receives the batch, applies view immediately, animates with local anchors/settings/speed. **Animations are never network commands.** Two clients with different speed settings can finish at different times and still converge to the same authoritative view.
- For local host seat, use the same projected batch path (prevents host-only leakage from log/floats).
- Remote action latency: no optimistic rule prediction. Until the host batch arrives, show pending intent state (e.g., "Submitted…" / disabled double-submit) without changing board. On rejection (`STALE_ACTION`, etc.), play deny ack and resync to supplied view.
- New decision prompts arriving from host are shown immediately; local playback queue does not delay them. If host events are producing a queue lag, catch-up snaps to view.
- On reconnect, host sends fresh `PlayerView` (+ missed log summary if available); client increments epoch, cancels playback, draws final state instantly. No simulation of missed actions.

### 3.6 Determinism & headless mode

- Core stays untouched by presentation. `FeedbackPlanner` and `UiFeedbackSequencer` are pure/RefCounted; they receive a synthetic clock in tests. No `Time.get_ticks_msec()`, `randf()`, frame waits, or `get_tree()` in planner/sequencer.
- `FeedbackSettings.instant = true` when `DisplayServer.get_name() == "headless"` or `--instant-feedback` / CI env; director skips plan playback entirely (still returns plan for tests if called directly). Executor in instant mode applies zero visual nodes, zero audio hooks, zero tweens.
- Headless tests must not require a RenderingServer/audio device; plan/sequencer tests stay pure. Executor tests either use a fake host/adapter or the director's `instant` path with zero nodes. `ci_smoke` must remain able to instantiate `boot.tscn` headless with no autoloads and no errors.
- Visual-only randomness (particles, steam jitter) uses `hash(event.seq, clip_index)` or a local `RandomNumberGenerator` seeded from the batch id, **never** the engine PRNG or engine seed. It is cosmetic; replay hash does not include it.

### 3.7 UI test strategy

| Layer | What to test | How |
| --- | --- | --- |
| 1. Pure planner | Every `EventContext.LAUNCH_EVENTS` has an explicit entry (produce clip(s) or documented `ignore` with reason); canonical payload fields are read; semantic dedupe/suppression works; effects never read hidden fields; seat anchoring works for arbitrary seat ids; ordering and simultaneity batching are correct; cost/payment sub-beats; missing/null contexts never crash. | `tests/unit/ui/feedback_planner_test.gd`: call `FeedbackPlanner.plan_batch()` with canonical event fixtures captured from real reset engine matches (not legacy-shaped hand fixtures), plus property/table tests over `LAUNCH_EVENTS`. |
| 2. Pure sequencer | Queue order, beat timing with manual `tick(1/60)`, speed scaling, skip/finish_current/finish_all, catch-up thresholds, epoch cancellation dropping stale plans, queue cap, instant mode, hit-pause shifts timing. | `tests/unit/ui/feedback_sequencer_test.gd` with fixed synthetic clock; no timers, no `await`. |
| 3. Projection | No hidden fields for opponent draw/discard/Operation set/face-down identities; own private fields preserved where needed; unknown event fail-closed; round-trip event order/seq preserved. | `tests/unit/core/event_projection_test.gd` (or under architecture), scanning canonicalized output for opponent hand/deck/operation card ids. |
| 4. Executor (headless/instant) | Instant mode creates no FX/audio/tween nodes; clip execution on a fake host does not mutate view; missing/freed anchors are skipped gracefully; FX pools release; cancellation via epoch frees all FX. | `tests/unit/ui/feedback_executor_test.gd` using a lightweight fake host/arena adapter; no rendering or frame sleeps. |
| 5. Scripted reset scenario | Capture canonical event sequences from scripted reset matches (process → deploy → attack → block with Vigil → Breakthrough → Ward absorb → Debt start S7 → Fallback → Leader destroy/return → game end); snapshot plan kinds/beat names with golden JSON; compare deterministic output. | `tests/unit/ui/feedback_reset_scenarios_test.gd` (engine + planner only; no UI tree required). |
| 6. Visual smoke (not CI-gating for timing) | Real tree instantiates, plays a few clips, skips, resets mid-FX without errors; manual/optional automated preview with screenshots. | Optional dev scene/test; keep out of CI or instant-only assertions so headless/CI stays deterministic. |
| 7. Accessibility | Reduced motion drops P2 + movement/shake/particles; speed=instant yields zero-duration; flash setting caps alpha/FX; sound off calls no AudioDirector. | Pure settings/planner/sequencer assertions. |

Existing tests to update:
- Replace legacy fixture in `tests/unit/ui/arena_helpers_test.gd:356-449` and `tests/unit/ui/exile_mechanics_ui_test.gd:340-459` with canonical `EventContext` events, or keep them pointed at the explicit legacy adapter. Add a gate test that planner coverage matches `LAUNCH_EVENTS`.
- Keep `UiMotion` primitive null/out-of-tree guards; add tests for reduced-motion/instant guards.

### 3.8 Performance guardrails

- **No per-frame work on every card**: no `_process()` on `UiCardWidget`/board for loop animations. Tweens and `AnimationPlayer` only when a clip is active; idle state incurs zero motion CPU.
- **Overlay pooling** in `FxPool`: target pools of ~32 floats, 16 beams/links, 16 stamps/rings, 4 particle emitters; no `Label.new()`/`Line2D.new()` after warm-up. Deduplicate floats per target/beat.
- **Bounds** (Proposed, benchmark and tune): ≤24 concurrent tweens, ≤20 visible floating labels, ≤6 active particle emitters (≤160 live particles total), ≤1 full-screen overlay shader pass, ≤2 cards with animated dissolve at once, ≤2 Leader foil materials. Exceeded budget → drop P2, merge floats, finish oldest.
- **No `SubViewport` per card** and no per-card screen-reading shader. Changing transform/modulate/shader uniform does not trigger `UiCardWidget._draw()`, unlike changing card data; use that.
- **Existing rebuild cost** should be measured in a 40-object stress board; keyed reconciliation (Phase 2) is expected to reduce both cost and visual churn. Cache repeated `StyleBoxFlat` objects inside `card_widget` where mutation-free, and avoid allocating fresh styleboxes on every redraw if profiling shows spikes.
- **Input/audio safety:** rate-limit hooks and voices (e.g., max 8 SFX voices + 2 UI + 1 ambient), drop low-priority sounds when >6 in 100ms, cap audio node count. Audio thread must not be touched from core.

---

## 4. Godot 4.8 implementation specifics

### 4.1 Node/type choices

| Need | Recommended | Why / notes |
| --- | --- | --- |
| Board and persistent widgets | Existing `Control` tree (`UiArenaView`, custom-drawn `UiCardWidget`, containers) with keyed reconciliation | Do not rewrite the board in 3D/Node2D just for motion. Custom `_draw()` card faces are cheap to transform/modulate. |
| Simple event clips (pulse, fly, fade, float, bar tick, stamp) | Built-in `Tween` via `create_tween()` bound to a node/pool node; parallel + chained steps | Fine-grained code-driven timing; easy cancel with `kill()`; set `set_parallel(true)`, `set_trans`, `set_ease`. Use `tween_property` on visual-only properties; avoid tweening layout size/position inside containers. |
| Repeated/complex authored clips (Start strip, stamp+seal+text reveal, elimination banner) | `AnimationPlayer` with library animations, or `Tween` sequences | `AnimationPlayer` gives editor keyframes, markers, discrete/method tracks, easy preview and reuse across instances; use for repeatable authored sequences; `Tween` for per-event procedural beats. Avoid AnimationTree for simple UI; its blending/complexity isn't needed. |
| Card widget visual state | `Control.offset_transform_*` (visual-only) + modulate/overlay material | Godot 4.8 `Control` has `offset_transform_enabled/position/rotation/scale/pivot` and `offset_transform_visual_only` (default true): animate/hit-shake cards visually without changing container layout or shifting input hit rects. Prefer this over changing `position/scale/rotation` directly for transient motion. Check docs for exact behavior when nesting/containers; verify in a spike scene. |
| Overlay FX (floats, beams, stamps, rings, flashes) | A single `FxLayer` Control above board (z between board and modals) with pooled nodes: `Label`/`RichTextLabel`, `Line2D`, `Control` + `_draw` for rings/shapes, `ColorRect` + shader for full-overlay | Current `_fx_layer` is the right location. Pool nodes; use `top_level`/global coords carefully since layer full-rect is stable. |
| Particles | `CPUParticles2D` for small bursts (steam puffs, embers, paper scraps, dust) first; `GPUParticles2D` only after confirming GL Compatibility behavior and profiling | 2D particle counts here are tiny; CPU particles are simple, deterministic enough, and work uniformly in `gl_compatibility`. Use `one_shot`, `explosiveness`, `local_coords=false` (or world-space on FX layer), Gradient/Curve ramps for color/size; use a tiny procedural white-dot texture via `GradientTexture2D` (no external atlas needed). `GPUParticles2D` requires a `ParticleProcessMaterial` and GPU-friendly setup; verify on the GL Compatibility renderer and low-end hardware before adopting. |
| In-engine authored FX / optional library | Built-in first; optional evaluate **Juicee** (MIT) only for signature experiments | See §4.6. |
| Audio | Built-in `AudioStreamPlayer` pool in an in-tree `AudioDirector`; Godot 4.8 `Theme` sound items for Control UI; `AudioStreamRandomizer` for variation; `AudioStreamInteractive`/`AudioStreamPlaylist` if adaptive music is later needed | No autoload required (important for `ci_smoke`). See §4.5. |
| Hit-stop | Presentation-clock hold in `UiFeedbackSequencer` (stop advancing clip timelines for 25–60ms) | Do **not** use `Engine.time_scale = 0` / timers: affects audio, engine timers, input, AI pacing, and can stick if cancelled. |
| Screen shake | Move a dedicated board visual root (`_root_box` or inner "world" Control) via visual-only offset transform with a trauma curve; keep modal/game-over layer in `boot` unaffected | No `Camera2D` exists in this Control UI; adding one just for shake is unnecessary. Cap 2–4px, decay ~0.15–0.25s, disable reduced motion. |
| Screen/viewport effects | One optional `ColorRect` overlay (like a `CanvasLayer`-less `Control` on top of arena, below modal) with a `CanvasItem` shader for vignette/grain/soft edge tint; limited to 1 full-screen pass | Avoid screen-reading (`hint_screen_texture`) unless necessary; if used, only one overlay and only on strong events, disabled in reduced motion/low tier. |

### 4.2 Motion primitives & timing rules (Godot-specific)

- Use `Tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)` for arrivals; `TRANS_BACK/EASE_OUT` only for small stamps/pop-in (current `pop_in` uses `TRANS_BACK`; keep overshoot small, e.g., scale 0.86–0.9 start, not 0.72 for big cards).
- Tween **visual-only** properties: `modulate`, `self_modulate` (prefer not to conflict; use overlay), `offset_transform_scale`, `offset_transform_position`, `offset_transform_rotation`, `material` shader params. Never tween `custom_minimum_size`, container `size`, or `position` inside containers unless you intend layout changes.
- Avoid applying multiple conflicting tweens to the same property on the same node: centralize a `MotionState` per card or route through one tween owner (`FxPool`/executor); kill previous property tween before starting a new one. (The current primitives use `self_modulate`, `scale`, `rotation` directly and can fight each other.)
- `UiCardWidget.configure()` currently rebuilds state and calls `queue_redraw()`; when keyed reconciliation lands, separate "content changed" (redraw) from "visual animation state" (no redraw) and never reset an active transform/tween when only the view's selected/playable flags change.
- `UiMotion` primitives currently accept `Control`; in the new executor prefer anchors + pooled overlay nodes so floats/beams can outlive a rebuilt widget (e.g., card destroyed on update). Keep primitive guards (`is_instance_valid`, `is_inside_tree`) and add `settings.instant/reduced_motion` short-circuits.

### 4.3 Shaders (proposed small set, hand-written `canvas_item` `.gdshader` files)

All shaders are optional polish; cards/state must read without them. Target GLSL `canvas_item`; no noise textures needed (use hash functions or tiny generated gradient). Set `ShaderMaterial` per effect/overlay, not per card permanently.

| Shader | Use | Inputs | Integration notes |
| --- | --- | --- | --- |
| `hit_flash.gdshader` | 1–2 frame warm/white impact tint on a card rect or overlay | `flash_color`, `amount` (0–1) | Apply to an overlay ColorRect aligned to card rect, or as a temporary CanvasItem material; animate `amount` with a short Tween; never full-screen. Keeps card text readable by using `mix` ≤0.55 or additive rim. |
| `ward_plate.gdshader` | Teal hex/ring plate around LIFE bar/Ward counter; absorbs/bursts | `strength`, `crack`, `dissolve`, `tint` | Draw on a dedicated pooled Control; pulse on gain, crack/fade on absorb/expire. Not screen-reading. |
| `ember_dissolve.gdshader` | Optional card ghost dissolve for destruction/Leader return (Phase 2, requires ghost/keyed widget) | `progress`, `edge_color`, `noise_scale` | Use hash/noise in shader; glowing edge; pair with `CPUParticles2D`; fallback to ember burst if ghost unavailable. |
| `foil_sweep.gdshader` | Subtle diagonal sheen sweep for Leader cards/rare highlights (idle only) | `sweep` (0–1+), `tint`, `opacity` | Overlay clipped to card art rect; one/two active at a time; respect reduced motion; no continuous high-cost loop if queue busy. |
| `vignette_scanline.gdshader` | Static/dynamic subtle full-screen vignette + scanline/grain (arena-level overlay) | `vignette`, `grain`, `scanline_alpha`, `time` (optional) | Single full-rect ColorRect below modal, `mouse_filter=IGNORE`; static by default; optional slow grain animation; disable in reduced motion if animated. Do not obscure small text; keep alpha ≤0.04–0.06. |
| `ink_stamp.gdshader` or CanvasItem draw | Rough-edged wax/brass stamp impression | `seed`, `progress` | Could be procedural polygon/mask; optional. No external textures required. |

- **Do not** apply a screen-reading blur/distortion shader to the board: it adds a full-screen backbuffer copy each frame and risks unreadable cards. Save any such effect for a short, explicit victory moment or skip it.
- Shader warm-up: first draw of a shader can hitch; pre-warm by rendering hidden samples during match loading/setup (`await` in loading screen only), or keep the number of unique shaders tiny. Test on target hardware.
- Shaders and materials belong under `src/ui/shaders/` (or `assets/shaders/`); keep source and license notes.

### 4.4 Particles & asset requirements

- **MVP/Phase 1:** no external art. Use existing procedural emblems, custom drawing, pooled `Label` floats, `Line2D` links/beams, `ColorRect` overlay shader. Optional small CC0/OFL fonts and icon SVGs (§4.6). Sound can start with CC0 Kenney placeholders + generated `jsfxr` UI ticks (with clear provenance).
- **Phase 2:** add 12–20 SVG glyphs (counters/keywords/status) from a compatible icon set (game-icons.net CC BY 3.0 with credits, or Lucide/ISC for generic UI), 2–3 OFL fonts, pooled CPUParticles2D bursts using a small procedural/CC0 white-dot texture, stamp/ink masks if needed. No large sprite sheets required.
- **Phase 3 (signature):** optional flipbooks/spritesheets for faction stamps/steam/ink, 4–8 frames at 128–256px per frame or procedural equivalents; audio one-shots OGG (mono, 44.1/48kHz, 50–200KB each; decode/import settings in Godot; avoid long WAVs). Keep total new assets small (<10MB Phase 1–2; <30MB for signature pack).
- **Texture/import notes:** Godot imports SVG as vectors rasterized at scale; for tiny 10–14px icons, verify crispness at 1×/1.5×/2×; use `TextureRect`/`AtlasTexture` only if pooling textures. Particle textures need mipmaps/filter set appropriately; `GradientTexture2D` is texture-free source. Use nearest or linear filtering consistently; current UI is vector-ish flat shapes, so linear.

### 4.5 Audio integration specifics (Godot 4.8)

- **Built-in 4.8 theme sound items:** `Theme.set_sound(name, type, stream)` / `Control.add_theme_sound_override` and `Control.play_theme_sound()` are available; sounds route through `audio/buses/gui_theme_bus` (set to a dedicated `UI` bus). Use for button hover/press/focus/tab/switch. This is ideal for Setup, match modal, speed/skip controls, top bar; it avoids wiring every button. Audit which controls actually emit sounds in 4.8 docs/editor before shipping; add overrides only where wanted. Do not use this for gameplay event sounds.
- **Event sounds:** in-tree `AudioDirector` (Node owned by `boot`, no autoload) with 8–12 `AudioStreamPlayer` children, `SFX`/`UI` buses, a dictionary `hook_id -> AudioStream`, optional `AudioStreamRandomizer` per hook for pitch/volume variation. `play(hook, opts)` chooses a free/oldest voice, checks cooldown/voice cap, applies volume/pitch, and returns a light handle (optional ducking). Hooks are requested only by `FeedbackExecutor` from plan clips (or by `boot` for UI actions), never by rules/core.
- **Buses:** add `default_bus_layout.tres` with `Master` → `Music`, `Ambient`, `SFX`, `UI` (and optional `Voice`/duck bus later); set `audio/buses/gui_theme_bus="UI"`. Persist volumes/mute in `FeedbackSettings` (`user://settings.cfg` via `ConfigFile`, no core dependency).
- **Aggregate/throttle:** play one sound per beat group; e.g., token batch → one stamp + small stagger if needed; damage volley → one consolidated impact with slight pitch variation; life loss from Debt → chain + thud sequence. Never let five sounds stack in the same 50ms.
- **Silence in headless/reduced/tests:** `AudioDirector.play()` no-ops when `settings.sfx_enabled == false`, instant/headless, or no driver. Tests inject a fake recorder instead of touching real audio. Engine audio driver headless is dummy; still avoid creating streams/nodes in instant mode.

### 4.6 Free external options, addons, fonts, icons, shaders, audio, AI tooling (license-aware)

> **License ground rules (as of 2026-12-28; verify at download):**
> - Repo license is **unchosen (U-01)**. Prefer **CC0 / MIT / ISC / BSD / Apache-2.0 / OFL-1.1**; avoid GPL/AGPL code in shipped runtime unless the repository is deliberately GPL-compatible; avoid **CC BY-NC / CC BY-NC-SA / "free for non-commercial"** assets entirely if commercial release is possible.
> - **CC BY** (e.g., CC BY 3.0/4.0) is commercially usable but requires clear attribution; **CC BY-SA** imposes share-alike on adaptations; **NC** forbids commercial use; **ND** forbids derivatives. "Free" on an asset store is not the same as open source.
> - Keep a `THIRD_PARTY_NOTICES.md`/`docs/credits.md` with asset name, author, source URL, license, modifications, and where used; bundle license texts (OFL, MIT, CC BY notice) in repo/export. For OFL fonts, keep the OFL text with the font files; do not sell fonts by themselves; do not reuse Reserved Font Names for modified font files.
> - **Autoload conflict:** `tools/ci_smoke.gd` fails if any autoload is configured. Many "one-line" addons register autoloads; either instantiate as in-tree nodes or avoid adopting them.
> - **Not legal advice;** confirm terms for your jurisdiction/release before shipping.

#### A. Godot addons / libraries (optional; built-in first)

| Option | Link | License / status | Evaluation and integration |
| --- | --- | --- | --- |
| **Built-in Tween, AnimationPlayer, CPUParticles2D/GPUParticles2D, Theme sounds, AudioStreamRandomizer, AudioStreamInteractive/Playlist** | Godot 4.8 docs: https://docs.godotengine.org/en/4.8/ | MIT (engine) | **Recommended default.** Zero addon risk, no autoloads, works with headless tests and `gl_compatibility`. 4.8 adds Theme sound items + `Control.play_theme_sound()` and visual-only `offset_transform_*`; use these. |
| **Juicee** | https://github.com/Kelpekk/Juicee · https://store.godotengine.org/asset/kelpekk/juicee/ | **MIT**; free/commercial; Godot 4.3+; README says tested on 4.3/4.4/4.6/4.7 and all renderers (verify 4.8); actively developed (212 stars at retrieval) | Large game-feel toolkit (117 effects: shake, flash, damage numbers, particles, shader screen effects, graph editor; built-in reduced motion/flash/shake/chromatic toggles and quality tier). **Not needed for Phase 1.** If evaluated, use only signature beats, test against 4.8 and `gl_compatibility`, and check its singleton/autoload setup against the no-autoload smoke gate; don't let it own gameplay timing or hit-stop (`Engine.time_scale` concerns). |
| **tweens.gd** | https://github.com/outfox/tweens.gd | **MIT**; 38 stars at retrieval; GDScript + C#; docs at https://tweens.gd | Cleaner tween authoring/easings for code-heavy UI; optional. Built-in Tween + our pure sequencer is sufficient for Phase 1; adding it is low license risk but one more dependency to track. Verify Godot 4.8. |
| **Anima (Godot 4 port)** | https://github.com/ceceppa/anima-godot-4 · https://anima.ceceppa.me/ | **MIT**; port README says still in development; 89 presets | CSS-like UI animation presets; not recommended as a foundation given built-in Tween and WIP port status. Revisit only if authoring volume becomes a bottleneck. |
| **TweenFX** | https://github.com/EvilBunnyMan/TweenFX | **MIT**; new/small (~190 stars but ~10 commits at retrieval) | Simple shake/pop/float library; fine to read for reference, not worth a dependency versus ~100 lines of in-project code. Verify compatibility. |
| **Saltmire Juice** | https://github.com/saltmire/saltmire-juice | **MIT**; Godot 4.6+; small/new (11 commits at retrieval) | Trauma shake, pooled damage numbers, hitstop via `Engine.time_scale`, registers `Juice` autoload; Camera2D-oriented. **Avoid as a dependency for this Control-based UI**; borrow concepts (pooled numbers, trauma decay) only. |
| **Saltmire Fx / Spark / Transitions** (same family) | https://github.com/saltmire/saltmire-fx · https://github.com/saltmire/saltmire-spark | MIT (per repositories), very new | One-line sprite shaders / procedural bursts / scene transitions. Optional reference; verify maturity/license. Scene transitions are not core gameplay feedback. |
| **GDQuest Godot 4 VFX assets** | https://github.com/gdquest-demos/godot-4-VFX-assets | **Split license:** code/shaders **MIT**; art/textures/models **CC BY-NC-SA 4.0** (non-commercial + share-alike) | **Trap:** "free and open-source" repo, but art assets are NC. Use only the MIT code/shaders with attribution if desired; do not copy textures/models into a commercial release. Prefer writing the few shaders we need. |
| **Juicee / addon policy** | — | — | Pin any addon to a commit/tag, vendor into `addons/` only after review, record license in notices, add an upgrade note, and keep planner/sequencer independent of it. Do not add paid addons/assets or require Asset Store purchases. |

#### B. Shaders

| Option | Link | License / notes | Use |
| --- | --- | --- | --- |
| **Godot Shaders** | https://godotshaders.com/ · license: https://godotshaders.com/license/ | Per-post **CC0 / MIT / GPLv3**. Shadertoy-ported posts default to original Shadertoy terms, commonly **CC BY-NC-SA 3.0** unless changed. Featured images/screenshots/videos are not covered by the shader license. | Search/filter **CC0** or **MIT** only; avoid GPLv3 if repo may be non-GPL; avoid Shadertoy ports defaulting to NC. Entries seen at retrieval include Dissolve (Godot 4), Hit Flash (2D), freeze frames, Combat Hit Flash/Dissolve. Use as reference, copy only with license notice, and hand-tune for UI readability. |
| **Stumasondev — "2D Shaders for Godot 4"** | https://stumasondev.itch.io/godot-4-2d-shaders | Itch page snippet lists **CC0** ("free, CC0, commercial included, no credit needed") — verify page/license file at download | 12 sprite/screen effects (outline, hit flash, dissolve, etc.). Reference only; confirm each file's header/license before use. |
| **Our own small shader set** | This report §4.3 | Project-owned (license follows repo once U-01 chosen) | **Recommended primary path:** 4–6 small `canvas_item` shaders written in-repo, with no screen-reading passes. Lower license risk and tuned to the board. |

#### C. Fonts (all SIL OFL 1.1; free for commercial use; bundle OFL text; attribution in credits; do not sell fonts standalone)

| Font | Source | Why / how to use |
| --- | --- | --- |
| **Barlow Condensed** (+ Barlow) | https://github.com/jpt/barlow · Google Fonts https://fonts.google.com/specimen/Barlow+Condensed | OFL 1.1. Squared-off, industrial signage feel; ideal for all-caps labels, buttons, phase rail, stamps; pair with a readable body face. Recommended for labels. |
| **IBM Plex Sans / IBM Plex Mono / IBM Plex Sans Condensed** | https://github.com/IBM/plex | OFL 1.1. Clean institutional/technical voice; Mono is excellent for ledger numbers, costs, counters, logs. Good safe body/mono pairing. |
| **Big Shoulders** (Display/Text) | https://github.com/xotypeco/big_shoulders | OFL 1.1. Chicago-industrial signage display face; use sparingly for titles/VICTORY stamp, not body text. |
| **Source Serif 4** | https://github.com/adobe-fonts/source-serif | OFL 1.1. Readable editorial serif for card rules/flavor if we want a "charter/ledger" paper feel; pair with IBM Plex Sans Condensed UI. |
| **JetBrains Mono** | https://github.com/JetBrains/JetBrainsMono | OFL 1.1. Alternative to IBM Plex Mono for numeric/log readability. |

**Practical font plan:** start with **Barlow Condensed** (UI labels/titles) + **IBM Plex Sans** (body) + **IBM Plex Mono** (numbers/log) or keep the current fallback font for Phase 1 and add fonts in Phase 2. Import as dynamic `.ttf` files in `assets/fonts/<family>/` with OFL.txt and a `README.md` source/version; update `UiTheme`/`Theme` default fonts and font overrides. Avoid paid/for-fonts-only licenses (many "free for personal use" fonts). Verify glyph coverage for bullets/arrows/`×`/`−`/`▾` or replace with icons; Godot fallback fonts can mix if needed.

#### D. Icons

| Set | Link | License | Use |
| --- | --- | --- | --- |
| **game-icons.net** | https://game-icons.net/ (FAQ: https://game-icons.net/faq.html) | **CC BY 3.0** (some CC0); attribution required, e.g., "Icons made by {author} available on game-icons.net (CC BY 3.0)" | 4k+ single-color vector SVGs, ideal for keyword/counter/status glyphs (gear, shield, scales, seal, eye, coin, brand, hex nut, etc.). Pick a small consistent subset, record author per icon (authors vary: Lorc, Delapouite, etc.) and modifications (recolor/SVG cleanup) in `docs/credits.md`. CC BY is compatible with any repo license if attributed. |
| **Lucide** | https://lucide.dev/ · https://github.com/lucide-icons/lucide | **ISC** (permissive; keep license notice) | Generic UI glyphs (settings, volume, skip, eye, chevrons) in uniform stroke style; avoid mixing it with game-icons in the same visual role. |
| **Phosphor Icons** | https://phosphoricons.com/ · https://github.com/phosphor-icons/core | **MIT** | Alternative generic UI icon set; pick one of Lucide/Phosphor, not both. |
| **Font Awesome Free** | https://fontawesome.com/license/free | Icons **CC BY 4.0**, fonts **OFL 1.1**, code **MIT** | Optional; attribution required for icons; larger ecosystem than needed. Prefer SVG subsets over webfont icon fonts for a game UI. |
| **Kenney Game Icons** | https://kenney.nl/assets | **CC0** | CC0 alternative if attribution-free icons are preferred; check style consistency with dark-industrial look. |

For tiny 10–14px inline chips, pre-render selected SVGs at 2×/3× to PNG or import SVG and verify antialiasing; for larger stamps, keep vector and tint via `modulate`. Add icons to `ui_theme`/`UiCardPresentation` tables rather than ad hoc paths.

#### E. Audio assets & tools

| Option | Link | License / terms | Use |
| --- | --- | --- | --- |
| **Kenney audio packs** (Interface Sounds, Impact Sounds, UI Audio, etc.) | https://kenney.nl/assets · packaged example: https://github.com/Calinou/kenney-interface-sounds | **CC0 1.0** per pack (verify each pack's License.txt); no attribution required | Safe first-pass placeholders/UI ticks/impacts; layer/pitch-shift to suit dark-industrial before considering custom recording; keep a provenance list even for CC0. |
| **Freesound** | https://freesound.org/ | Mixed per-sound: CC0, CC BY, CC BY-NC, etc. | Use only CC0/CC BY; filter out NC; record sound URL/author/license; avoid uploading identifiable private info; do not bulk-download without checking each license. |
| **OpenGameArt** | https://opengameart.org/ | Mixed per-asset (CC0/CC BY/CC BY-SA/GPL/OGA-BY) | Same filtering; verify license per file, not per collection. |
| **Sonniss GDC game-audio bundles** | https://sonniss.com/gameaudiogdc | Free royalty-free bundle under Sonniss/EULA terms, **not open source**; redistribution/resale restrictions apply | Optional large library; check exact current EULA before use; not necessary for MVP; avoid if license provenance is burdensome. |
| **jsfxr / sfxr** | https://sfxr.me/ · https://github.com/chr15m/jsfxr (Unlicense); original sfxr by DrPetter (MIT) | Unlicense/MIT; generated sounds are yours to use | Generate placeholder UI ticks/denies/count ticks/coin blips; less suited for heavy metal/steam that defines final style. Export WAV, trim/normalize in Audacity, convert to OGG for Godot. |
| **Audacity / LMMS / Ardour / ffmpeg** | https://www.audacityteam.org/ · https://lmms.io/ · https://ardour.org/ · https://ffmpeg.org/ | Free/open-source desktop tools (GPL/LGPL components); license applies to tool, not your exported sounds (verify exceptions); not required dependencies | Editing/layering/normalization, synthesis of placeholder/metal/steam layers, WAV→OGG. Record tool/version for provenance if useful. Avoid paid DAWs as a requirement. |
| **In-project Sound design** | Built-in `AudioStreamGenerator`/procedural GDScript | Project-owned | Fine for subtle telegraph ticks/UI blips, but not necessary; prefer sampled/CC0 materials for steam/hammer/paper/coin for authenticity. |

**Sound asset starting palette:** 6 UI sounds, 10–14 mechanical/paper/coin/impact one-shots, 2–3 stings (turn, victory, defeat), optional 1 ambient bed. Keep loops out of MVP; don't add music until sound design is stable. Use mono OGG for one-shots with peaks normalized (~-3 dBFS) and consistent loudness (~-16 LUFS short-term for UI/one-shots as a starting target; verify in engine).

#### F. Art / animation tooling and AI generation

| Tool / model | Link | License / terms | Recommendation |
| --- | --- | --- | --- |
| **Godot 4.8 editor** | https://godotengine.org/releases/4.8/ | MIT | **Primary tool** for animation authoring, shaders, particles; no addon needed for Phase 1. |
| **Inkscape** | https://inkscape.org/ | GPL-3.0-or-later (free tool; artwork you create is yours) | Create/edit SVG icons/stamps; normalize icon sets; export sizes. |
| **Krita** | https://krita.org/ | GPL-3.0-or-later (free) | Paint stamp/ink/paper textures or flipbooks if going beyond procedural. |
| **Pixelorama / LibreSprite** | https://orama-interactive.itch.io/pixelorama (MIT) · https://libresprite.github.io/ (GPL-2.0 fork) | MIT / GPL-2.0 | Free sprite/flipbook editors. **Aseprite** has paid binaries (source-available under non-OSI EULA); do not require it. |
| **Blender** | https://www.blender.org/ | GPL-3.0-or-later (free; outputs yours) | Only if we later want rendered 2D sequences/3D props; not needed for procedural UI. |
| **ComfyUI** (local AI generation) | https://github.com/comfyanonymous/ComfyUI | **GPL-3.0** (tool); model licenses vary; optional nodes may have own licenses/paid APIs | Optional for moodboards/placeholder textures only; do not ship model weights or rely on paid API nodes. Check every custom node license. |
| **FLUX.1 [schnell]** | Model card on Hugging Face / Black Forest Labs | Model card lists **Apache-2.0** (commercial use allowed; verify at use) | If using local AI for exploration/placeholder art, this is a commercially permissive example. **FLUX.1 [dev]** is non-commercial under its own license; verify family/variant names carefully. |
| **Stable Diffusion / SDXL / SD 3.5 etc.** | Various | Often **OpenRAIL / community licenses**, not OSI; may have use restrictions, revenue thresholds, or non-commercial terms depending on model/version | Avoid as a default for shipped assets unless you read and record the exact model license. Do not assume "open weights" = OSI-open or unrestricted commercial. |
| **Free web AI tools** (image/audio) | Vendor sites | ToS vary; free tiers often non-commercial, attribution, or training/data-use terms; output copyright uncertain | Do not use for shipped assets without checking terms; never upload unreleased design docs or third-party art. Prefer human/commissioned/procedural/CC0 assets for final game; if AI-assisted, keep prompts/outputs provenance and human-edit meaningfully. |
| **AI audio/music tools** | Vendor sites | Usually free tiers non-commercial or attribution; model/training provenance unclear | Avoid for shipped core game feel until licensing is clear; placeholder CC0/Kenney/jsfxr is simpler and safer. |

**AI policy proposal (Implementation choice until designer decides):** AI may be used for internal moodboards/prototyping only; do not commit AI-generated final icons, card art, sound, music, or text without (a) a recorded license permitting commercial use and modification, (b) provenance log (`tool`, `model`, `version`, `prompt`, `date`, `source`), (c) human review for style consistency and originality, and (d) designer sign-off. Prefer procedural/CC0/OFL assets in the alpha; they already match the current procedural card style and avoid U-01 entanglements.

---

## 5. Phased plan & prioritization

Effort is relative for one coding agent: **S** ≈ 0.5–1 day, **M** ≈ 2–4 days, **L** ≈ 1–2 weeks including tests and review. Estimates exclude designer playtest cycles and external asset sourcing.

### Phase 0 — Prerequisites / quick, low-risk fixes (1–2 days; do with Phase 1)

| # | Item | Files (new unless noted) | Effort | Risk | Notes |
| --- | --- | --- | --- | --- | --- |
| 0.1 | Event projection helper + tests (hidden-info safe) | `src/core/state/event_projection.gd`; `tests/unit/core/event_projection_test.gd` | S | Low | Pure whitelist/redaction; reuse in boot now and `src/net` later. Blocks safe richer feedback. |
| 0.2 | Test fixture cleanup + coverage gate | Update `tests/unit/ui/arena_helpers_test.gd`, `exile_mechanics_ui_test.gd`; new `feedback_planner_coverage_test.gd` | S | Low | Ensure reset events drive tests; keep legacy tests only through explicit legacy adapter. |
| 0.3 | Feedback settings model + headless/instant detection | `src/ui/feedback/feedback_settings.gd`; tests | S | Low | `instant=headless`, `reduced_motion`, `flash_scale`, `shake`, `speed`, `sfx_enabled`. No UI panel yet required. |
| 0.4 | Epoch guard in existing `UiArenaFeedback.play()` (hotfix) | `src/ui/arena_feedback.gd`, `src/ui/boot.gd` | S | Low | Pass `_match_generation`; drop stale plans after `process_frame`. Quick safety win. |

### Phase 1 — MVP game-feel foundation (approx. 1.5–2.5 weeks)

**Goal:** all reset mechanics produce clear, ordered, skippable, accessible visual feedback; no hidden-info leak; no stale/anchor bugs; sound starts with UI/CC0 placeholders. This is the maximum game-feel lift before visual-asset and layout work.

| # | Item | Files | Interfaces | Effort | Risk |
| --- | --- | --- | --- | --- | --- |
| 1.1 | Pure canonical batch planner | `src/ui/feedback/feedback_planner.gd`; `src/ui/feedback/motion_tokens.gd` | `plan_batch(batch, anchors_before, anchors_after, ctx) -> FeedbackPlan`; normalized event adapter; semantic dedupe rules; `ignore` table | M–L | Medium: event contract details, dual-mode legacy vs reset; mitigated by real-engine fixtures and coverage gate. |
| 1.2 | Pure sequencer + director | `src/ui/feedback/feedback_sequencer.gd`; `src/ui/feedback/ui_feedback_director.gd` | `enqueue(plan)`, `tick(dt)`, `skip_to_end()`, `finish_current()`, `finish_all()`, `set_speed()`, `cancel_all()`, `is_idle()`; no Node in sequencer; director owns timer/FX hooks | M | Medium: concurrent batches/catch-up; tests with manual clock. |
| 1.3 | Anchor snapshots + boot pipeline refactor | `src/ui/arena_view.gd`; `src/ui/boot.gd` | `UiArenaView.capture_anchors() -> Dictionary`; `update_view()` returns/updates `after` anchors; `boot._present_result(before_view, before_anchors, action, result)`; `director` epoch = match generation | M | Medium: many boot paths (setup, AI, auto-phase, decision, new match). Keep state-first semantics. |
| 1.4 | Executor rewrite (overlay/beat-driven, pooled basics) | `src/ui/arena_feedback.gd`; `src/ui/feedback/fx_pool.gd`; `src/ui/ui_motion.gd` | Clip switch for Phase 1 kinds (`spawn`, `fly`, `beam/link`, `stamp`, `float`, `pulse`, `flash`, `shake`, `deny`, `phase_tick`, `banner`); no `await process_frame`; anchors from batch snapshots; settings gating | M–L | Medium: visual tuning; keep primitives null-safe. |
| 1.5 | Reset mechanic coverage: tokens, Ward, Debt, Command/Leverage, +1/+1, Exert/Ready, Vigil, Breakthrough, sacrifice/Fallback, Leader tax, Pin clear, triggers, elimination | Planner (`1.1`) + executor (`1.4`) + `counter_badges.gd`/layout anchors as needed | Clips per §2.3; maybe additive event context for Vigil/breakthrough display only if batch inference is insufficient | M | Medium: some events lack dedicated fields (Vigil power delta; breakthrough tag); infer from batch/views or add **additive** event context with docs/tests, not rules changes. |
| 1.6 | Pacing integration + speed/skip | `src/ui/boot.gd`; `src/ui/arena_layout.gd`; `src/ui/feedback/ui_feedback_director.gd` | Replace/unify `AI_STEP_DELAY`/`AUTO_PHASE_DELAY` with director-aware pacing; speed selector (`Normal`/`Fast`/`Instant`); skip input action and center-bar affordance while busy; catch-up rule | M | Medium: avoid slowing AI/human; test epoch/cancel; keep decision prompts immediate. |
| 1.7 | Audio foundation (Phase 1 subset) | `src/ui/feedback/audio_director.gd`; `default_bus_layout.tres`; `src/ui/theme.gd` theme sound items; `assets/audio/` (CC0/generated placeholders, license notes) | `AudioDirector.play(hook, opts)`, voice cap/cooldown, aggregate sounds; Theme UI sounds; settings mute/volume | S–M | Low–Medium: asset provenance; avoid noise spam; no autoload. |
| 1.8 | Accessibility & setting persistence | `feedback_settings.gd`; minimal settings UI (top bar/modal); tests | Reduced motion, flash reduction, shake toggle, speed, instant, sfx/music volumes; persistence in `user://settings.cfg` | S | Low: keep defaults sensible; reduced motion removes P2/movement/shake/particles, not informative floats/text. |
| 1.9 | Tests & docs | Planner/sequencer/executor/projection/coverage tests; update `TESTING.md`, `ARCHITECTURE.md` §8, `docs/playtest-guide.md` (later PR) | See §3.7 | M | Medium: must not use frame timing; golden plans. |

**Phase 1 quick wins inside the above (if time-boxed):** 0.1 + 0.3 + 1.1 + minimal 1.2/1.3/1.4 for missing high-salience beats (Ward, Debt pay/unpaid, Command/Leverage, +1/+1, tokens, Exert/Ready, Breakthrough/Vigil) + UI/placeholder sounds + reduced-motion/skip. This delivers most of the "alive" feeling without touching keyed widget layout.

### Phase 2 — Medium polish (approx. 1.5–2.5 weeks after Phase 1)

**Goal:** real continuous card motion, authored sequences, better combat/Start choreography, shader/particle polish, fonts/icons.

| # | Item | Files | Effort | Risk | Value |
| --- | --- | --- | --- | --- | --- |
| 2.1 | Keyed widget reconciliation + `offset_transform_*` motion | `src/ui/arena_view.gd`; `src/ui/card_widget.gd`; `src/ui/arena_layout.gd`; tests (`arena_reconcile_test.gd`) | L | **High** (layout regressions, containers, scroll/hover, drag/drop, zoom, hand, piles) | Enables real card flights, no tween-culling, stable scroll/hover, true destruction ghost/dissolve, easier view updates. Biggest UX upgrade; gate with extensive UI tests and screenshots/manual playtest. |
| 2.2 | Start pipeline strip + turn banner + phase rail polish | `src/ui/start_phase_strip.gd` (new) or center-bar extension; `arena_layout.gd`; planner/executor | M | Medium | Makes S1–S9 understandable in 1–2 glances; prevents per-step noise; strong "turn engine" feel. |
| 2.3 | Combat volley & impact polish (local hit-pause, staggered waves, Ward plate, card hit-flash) | Planner/executor/sequencer; `shaders/hit_flash.gdshader`, `ward_plate.gdshader`; CPUParticles2D pool | M | Medium | Combat is the most mechanically rich moment; readable volleys/lethal/Breakthrough are the signature game-feel moment. |
| 2.4 | Pooled FX + particle bursts + shader pack | `fx_pool.gd`; `src/ui/shaders/*.gdshader`; `src/ui/shaders/README.md`; optional icon set | M | Medium | Smooth 20+ unit boards; stamps/ink/vestiges; cheap polish with no external assets. |
| 2.5 | Fonts + icons + card face refinements | `assets/fonts/` (OFL + notices); `theme.gd`/`card_presentation.gd`/`card_widget.gd`; optional `assets/icons/` (CC BY/ISC + notices) | M | Medium (font metrics/readability, layout fit) | Huge visual identity lift; improves keyword/counter recognition. Validate at 1280×720 and scaled UI. |
| 2.6 | Audio pass 2: real one-shots, faction variations, buses, log captions | `assets/audio/`; `audio_director.gd`; `theme.gd` | M | Medium | Replace placeholders, add mechanical texture; keep aggregate rules. |
| 2.7 | Elimination/victory sequence, reconnect/catch-up tests, lag behavior | Director/boot/sequencer; tests | S–M | Low–Medium | Signature closure; robustness for future multiplayer. |
| 2.8 | Performance pass: 40-object stress benchmark, rebuild/stylebox caching | `card_widget.gd`, `arena_view.gd`, optional `tools/fx_stress.gd` | M | Medium | Lock 60fps on GL Compatibility; data-driven budget decisions. |

### Phase 3 — Signature effects (defer until alpha content/playtest is stable)

| # | Item | Effort | Risk | Notes |
| --- | --- | --- | --- | --- |
| 3.1 | Faction-specific stamp/flipbook/materials (Industry steam/hammer, Government seal/gate, Commerce ledger/wax, Underworld smoke/cipher, Military flags/drums) | L | Medium–High | Requires art/asset license tracking, style review, perf gates; keep universal grammar intact so cohorts stay readable. |
| 3.2 | Signature Leader / elimination / match-end cinematics | M–L | Medium | Only if Phase 1–2 pacing tests pass; always skippable/instant; no gameplay blocking. |
| 3.3 | Optional addon evaluation (Juicee etc.) for one or two signature clips | S–M spike | Medium | Decide only after benchmarking; check 4.8 compatibility and autoload/smoke implications; likely unnecessary if 2.2–2.4 cover needs. |
| 3.4 | Ambient backdrop motion (slow gear/gaslight drift, optional animated grain/scanline) | S–M | Low–Medium | Must be subtle, idle-only, reduced-motion off, and not compete with board; backdrop currently static procedural (`backdrop.gd`). |
| 3.5 | AI-assisted moodboard/texture exploration (not final assets) | S | Low | Follow §4.6 provenance/license rules; do not commit model weights or unclear-license outputs. |

### Deferred / explicit non-goals (for now)

- 3D models, camera/cinematic scenes, AnimationTree rigs, per-card 3D/particle simulations.
- Full-screen post-processing stacks (blur, chromatic aberration, lens distortion, bloom) and per-card screen-reading shaders.
- Hit-stop via global `Engine.time_scale`, camera shake addon, screen flash per damage, permanent idle bobbing/tilting loops on every card.
- Full FFA 6-seat board redesign (still needed later; keep anchors seat-generic now).
- Paid asset store packs/plugins, non-commercial/SA assets without explicit designer approval, AI-generated final assets without provenance/license review.
- Undo/rewind of actions; per-beat click-to-continue in normal play.
- Audio music/ambient bed before SFX vocabulary is stable (optional one ambient loop later).

### Concrete file/interface change list (summary)

**New (suggested structure; names are Implementation choices):**

- `src/core/state/event_projection.gd` — `EventProjection.for_seat(events, viewer_seat) -> Array`, pure allowlist redaction.
- `src/ui/feedback/motion_tokens.gd` — durations, beats, tone→color/icon/easing tables.
- `src/ui/feedback/feedback_planner.gd` — pure canonical planner + legacy adapter; `FeedbackPlan`/`Beat`/`Clip` dictionaries.
- `src/ui/feedback/feedback_sequencer.gd` — pure queue/clock/speed/skip/cancel/hit-pause.
- `src/ui/feedback/ui_feedback_director.gd` — Node orchestration; epoch, anchor snapshots, settings, timer owns; no autoload.
- `src/ui/feedback/fx_pool.gd` — pooled floats/beams/stamps/particles/overlays.
- `src/ui/feedback/audio_director.gd` — pooled AudioStreamPlayers, hook map, cooldown/voice caps.
- `src/ui/feedback/feedback_settings.gd` — settings + ConfigFile persistence + headless detection.
- `src/ui/feedback/settings_panel.gd` (optional small popup) — accessibility/audio/speed controls.
- `src/ui/start_phase_strip.gd` (Phase 2) — compact S1–S9 turn-start strip.
- `src/ui/shaders/*.gdshader` (Phase 2+) — `hit_flash`, `ward_plate`, optional `ember_dissolve`, `foil_sweep`, `vignette_scanline`.
- `default_bus_layout.tres`; `assets/fonts/`; optional `assets/icons/`; placeholder/final `assets/audio/`; `docs/credits.md` or `THIRD_PARTY_NOTICES.md` (names TBD; required for licenses).
- Tests: `tests/unit/ui/feedback_planner_test.gd`, `feedback_sequencer_test.gd`, `feedback_executor_test.gd`, `feedback_reset_scenarios_test.gd`, `feedback_settings_test.gd`, `arena_reconcile_test.gd` (Phase 2), `tests/unit/core/event_projection_test.gd`; optional `tools/fx_stress.gd` dev benchmark.

**Changed (future PRs; not in this spike):**

- `src/ui/arena_feedback.gd` — becomes thin executor/clip interpreter; no planner, no `await process_frame`.
- `src/ui/ui_motion.gd` — primitives stay, optionally settings/reduced-motion aware; `plan_feedback` becomes legacy adapter or delegates to planner.
- `src/ui/arena_view.gd` — anchor snapshots, remove all-rebuild in Phase 2, phase strip integration, seat-generic anchor keys, FX layer hooks.
- `src/ui/arena_layout.gd` — stable anchor ids/sections, phase rail/strip nodes, visual root for shake; keep FX layer z-order.
- `src/ui/boot.gd` — `before_view`/`before_anchors` capture, event projection, director integration, pacing, speed/skip input, new-match/setup cancel, settings injection; keep prompts immediate.
- `src/ui/card_widget.gd` — persistent visual state / keyed config reuse / `offset_transform_*` / overlay material support (Phase 2).
- `src/ui/theme.gd` — fonts, Theme sound items, token/tone additions, UI settings spacing; maintain headless constructibility.
- Docs when implemented: `ARCHITECTURE.md` §8 (presentation animation/feedback boundary, event projection), `TESTING.md` (feedback tests/strategy), `docs/playtest-guide.md`, `DECISIONS.md` (if designer settles speed/reduced-motion defaults or event projection rules), `GAME_RULES.md`/`docs/rules-traceability.md` only if any **additive event context** is adopted (no rules behavior change).

---

## 6. Open designer decisions & recommendations

| # | Decision | Why it matters | Recommendation | Temporary assumption if deferred |
| --- | --- | --- | --- | --- |
| D-01 | **Default animation aggressiveness/tone**: restrained mechanical (closer to current + counters) vs expressive "juicy" (larger moves, more particles/screen effects) | Sets tuning envelope and how much board legibility is risked; affects faction art assets | Start **restrained, tactile, state-first**; make "Normal" feel mechanical and weighty, not flashy. Add stronger signature only for Leader/elimination/victory. | Implement normal profile with short durations in §2.1; keep intensities in `motion_tokens.gd` for tuning. |
| D-02 | **Pacing defaults**: AI step delay and auto-phase delay at 1×; whether auto-advance should wait for animation end | Directly controls "alive vs slow"; auto-phase can feel like loss of control if too fast or slow | Replace fixed constants with director-aware pacing: ~0.22–0.30s AI gap at 1×, ~0.18–0.24s auto-phase, never stack long queues; add Fast (2×) and Instant. | Keep current delays only until Phase 1.6, but add epoch/skip; then tune with playtest. |
| D-03 | **Skip/fast-forward UX**: default control (hold Space, click background, center-bar button); whether a first-time tutorial tip explains it | Affects discoverability and whether players feel forced to watch | Provide visible `Speed` selector in top bar/settings + `Skip` affordance while playing; also allow click on empty board background to finish the current beat; no per-beat click gating. | Add speed selector + skip input in Phase 1; document in Help. |
| D-04 | **Accessibility defaults**: reduced motion opt-in only vs follow OS; flash reduction default; shake default | Comfort and broad playability; some players won't find settings before first flash | Default motion on with conservative flash/shake caps; offer prominent "Reduced Motion", "Screen Shake", "Flash Reduction", and "Instant Animations" in settings. Consider following OS reduce-motion if Godot exposes it on target platforms; don't assume. | Implement settings + conservative caps in Phase 1; defaults tuned with designer. |
| D-05 | **Audio direction**: level of diegetic/mechanical sound, music/ambient presence, whether placeholders (CC0) are acceptable in alpha | Audio shapes feel as much as visuals; sound assets require budget/licensing | Phase 1: CC0/generated placeholder UI + key one-shots with provenance; Phase 2: custom/curated layered mechanical palette. Defer music/ambient until SFX volume is stable. | Use CC0/Unlicense-generated placeholders with hooks; no music. |
| D-06 | **External asset/tool policy & U-01**: confirm final repo license and whether CC BY / OFL / MIT addons are acceptable; AI-generated assets policy | Determines which fonts/icons/shaders/addons/assets can ship and what notices are needed | Prefer CC0/OFL/MIT/ISC/Apache; allow CC BY with credits; reject NC/ND/SA art unless explicitly approved; keep AI outputs exploratory until provenance/license policy is set. Choose repo license early to simplify notices. | Use built-in/procedural assets + OFL fonts (with license files) + CC0 placeholders; no addons or AI final assets. |
| D-07 | **Six-player/Future multiplayer presentation scope**: should Phase 1 prepare seat-generic anchors/layout for 6 seats now, or only remove hard-coded 2-seat assumptions? | Avoid rework but don't expand alpha scope into full FFA UI | Keep planner/director seat-generic and projector-based now; defer full 6-seat layout to multiplayer milestone. | Planner accepts arbitrary `seat`; executor resolves anchors from snapshot keys; no layout redesign in Phase 1. |
| D-08 | **Optional event contract additions**: is it acceptable to add **display-only** context metadata (e.g., `cause:"breakthrough"` on player damage, `vigil_power_delta`, `leader_tax_generic`, `payment` on card_played) to canonical events, or promote raw `stats_modified`? | Some effects (Breakthrough vs normal combat damage, Vigil power reduction, Leader tax) are not explicitly labeled in current canonical events; temporary stat changes currently emit raw `stats_modified` (not in `LAUNCH_EVENTS`); the planner must infer from batches/views otherwise | Prefer **inference from event batch + projected view** for Phase 1; if ambiguity causes wrong visuals, add additive, deterministic context keys or promote the raw event per the vocabulary registry process (no rules change; event contract/docs + tests). Never compute rule outcomes in UI. | Infer from batch order/fields where reliable; mark uncertain clips as generic damage/return; open follow-up if designer wants explicit ledger-quality labels. |

### Assumptions used in this spike

- Reset mode is the target for new feedback; legacy mode remains supported only through a thin legacy adapter until cutover (`RESET-50`).
- `PlayerView` fields and the canonical event contract (`CANONICAL_LEXICON.md` §3.12 / `EventContext.LAUNCH_EVENTS`) are authoritative; any mismatch found during implementation is a bug/decision to surface, not silently patched in UI.
- External licenses/links are as observed on 2026-12-28; all third-party adoption requires verification at download and records in a third-party notices file.
- No external assets/addons are required to start Phase 1; the report's phased plan assumes implementation in small feature-branch PRs with tests per `AGENTS.md` and `TESTING.md`.

---

## Appendix A — Current planner coverage vs. reset event contract (audit snapshot)

Legend: **Handled** = `UiMotion.plan_feedback` currently maps the name; **Legacy bridge only** = planner handles a non-canonical raw event that current core still emits transitionally; **Missing** = canonical launch event not mapped; **Duplicate/generic** = emitted alongside a more semantic event and should be deduped in the new planner.

| Canonical launch event group | Event(s) | Current `UiMotion` coverage | Proposed primary visual / notes |
| --- | --- | --- | --- |
| Turn/phase | `turn_started`, `turn_ended`, `phase_ended` | Missing (phase only via legacy `phase_changed`) | Turn banner / phase rail tick; Start strip for S1–S9. |
| Turn/phase | `phase_started` | Missing (uses legacy `phase_changed`) | Phase rail step active; context `phase` is a string, not int. |
| Play/zone | `unit_deployed`, `infrastructure_deployed`, `leader_deployed` | Handled (`spawn`) | Keep, refine type-specific arrival; Leader tax. |
| Play/zone | `permanent_entered_battlefield` | Missing | Ignore for deployments/tokens already handled via specific events; use for token arrival only if `token_created` absent (not expected). |
| Play/zone | `token_created` | Missing | Token batch arrival (Citizen/Conscript). |
| Play/zone | `card_played` | Missing (directives/operations only via legacy `directive_played`/`operation_set`) | Use `card_played` context `to_zone`/card_type for Directive/Operation; suppress duplicate raw bridge events in reset. |
| Play/zone | `ability_activated` | Handled (`ability`) | Add trigger ribbon / link. |
| Play/zone | `card_drawn` | Handled (`draw`) | Keep; ensure projected events for opponent hide `card_id`. |
| Play/zone | `card_discarded`, `card_exiled`, `card_revealed`, `deck_shuffled` | `card_exiled` handled; discard/reveal/shuffle missing | Add card-specific zone beats. |
| Play/zone | `card_entered_graveyard` | Missing | Dedupe with destruction; use for non-destroy graveyard moves. |
| Play/zone | `unit_processed` | Handled (`processed`) | Pair with resource capacity gain. |
| Play/zone | `processing_left` | Handled (`processing_left`) | Pair with capacity loss if present. |
| Combat | `attack_declared`, `unit_attacks`, `attacked` | Missing (attack animation currently via legacy `attackers_declared`) | New canonical mapping; `attack_declared` once, `unit_attacks` triggers. |
| Combat | `unit_blocks`, `unit_blocked` | Missing (block animation currently via legacy `blockers_assigned`) | New canonical mapping; Vigil beat. |
| Combat | `damage_dealt` (card) | Handled (`damage_unit`) | Group volley; hit flash; lethal stamp. |
| Combat | `damage_dealt` (player) | Handled (`damage_player`) | Use `amount`, `ward_absorbed`, `life_before/after`; Breakthrough inference. |
| Life/prevention | `life_lost`, `life_gained` | Handled (`life`) | Direct loss distinct from damage; no Ward. |
| Life/prevention | `ward_absorbed`, `ward_expired` | Missing (legacy `shield_gained` handled only) | Implement Ward plate; dedupe with `counter_removed`. |
| Counters/status/readiness | `counter_added`, `counter_removed`, `counter_moved` | Missing | Command, Leverage, +1/+1, Ward gain, generic dedupe; read `counter_id` from `context`/legacy. |
| Counters/status/readiness | `status_added` (pinned) | Handled only if `status_id=="pinned"` (legacy key exists) | Keep; add `status_removed` pin clear. |
| Counters/status/readiness | `unit_committed`, `unit_ready` | Missing | Exert/attack/block commit; ready sweep. |
| Resources | `resource_capacity_gained` | Handled (`resource_capacity`) | Keep; pair process/initiative context. |
| Resources | `resource_spent` | Missing | Chip drain + pip stream. |
| Debt | `debt_added` | Handled (`debt`) | Dedupe generic `counter_added{debt}`. |
| Debt | `debt_paid`, `debt_unpaid`, `debt_overflow`, `leverage_overflow` | Missing | Pay/unpaid collection beat; overflow cap tick. |
| Destruction/sacrifice | `unit_destroyed`, `permanent_destroyed` | Handled (`destroyed`) | Add cleanup grouping/lethal/Fallback awareness. |
| Destruction/sacrifice | `leader_destroyed` | Missing (legacy `leader_left_battlefield` handled) | Leader fracture/return/tax. |
| Destruction/sacrifice | `unit_sacrificed`, `permanent_sacrificed`, `leader_sacrificed` | Handled (`sacrificed`) | Distinct sacrifice pull; Buyout rivets. |
| Operations | `operation_triggered`, `operation_resolved` | Missing | Trigger/reveal/resolved check. |
| Match | `player_eliminated`, `game_ended` | Missing as motion (game-over overlay currently static via view) | Elimination mat dim + delayed result seal. |
| Legacy bridge events still emitted | `attackers_declared`, `blockers_assigned`, `directive_played`, `operation_set`, `phase_changed`, `doctrine_activated`, `leader_left_battlefield`, `card_returned_from_exile`, `exile_on_death_granted`, `card_reclaimed`, `resource_capacity_lost`, `token_removed`, etc. | Partially handled | Confine to `LegacyFeedbackAdapter`; do not build new canonical features on these. |

## Appendix B — Reference timing skeleton for the two hardest beats

**Combat resolution (blocked attack with Vigil and Breakthrough, 1×):**

| t (ms) | Beat | Clips (parallel) |
| --- | --- | --- |
| 0–70 | Confirm ack | Button/decision confirm pulse; prompt closes; board already shows resolved final state. |
| 70–190 | Attack + block links | Attacker lunge (2–3 frames), blocker lunge; teal link lines blocker→attacker with order pips; low chained tick. |
| 190–310 | Vigil | Weight/plate drops on each Vigil-reduced attacker; power badge dips; `VIGIL -N` floats; teal flash. |
| 310–450 | Damage volley | Warm hit-flash + recoil on each damaged card; `-N` P/T floats slam; hit-pause 30–45ms if lethal/player damage; embers optional. |
| 430–570 | Breakthrough + player damage | Amber square-punch arc from attacker past blockers to LIFE; Ward plate first if any (`WARD ABSORBED N`), then `-N LIFE`; local rail shake 2–4px. |
| 570–740 | Cleanup | Lethal cards crack/embers/slide to Graveyard; `DESTROYED` floats; tokens vanish; Fallback tokens pop at +80ms; sounds grouped. |
| ≤900 | End | Queue next batch; if next prompt pending, modal already visible; any further triggers play in order at 150–220ms beats. |

**Start-of-turn pipeline with Debt (1×, non-instant):**

| t (ms) | Beat | Clips |
| --- | --- | --- |
| 0–120 | Turn banner | Active rail highlight updates; `TURN N — seat` slides in; Start strip begins. |
| 120–200 | S2/S3 | Resource chips fill/glint; initiative chip pops only if bonus applied. |
| 200–300 | S5 | Committed cards/units straighten in a left-to-right sweep; pinned clamps release; one ratchet. |
| 300–380 | S6 | Ward plate fades/cracks only if Ward existed. |
| 380–560 | S7 Debt | Primary chip drains in sync with Debt tallies (≤3 steps); `DEBT PAID`; unpaid chain snap + violet `-N LIFE`; debt badge persists with remainder. |
| 560–680 | S8 | `turn_started` banner/trigger pulses (Assemble exert + tokens batched); then flow to Draw card animation. |
| ≤900 | End | Empty/absent steps produce no beat; skip/instant jumps to final state. |

---

*End of report. No existing repository files were modified, committed, or pushed.*
