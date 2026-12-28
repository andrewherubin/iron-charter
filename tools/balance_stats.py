"""Pure, deterministic statistical helpers for Iron Charter balance analysis.

This module is analysis-only: it never touches game rules, content, or engine
state. Everything here uses the Python standard library and deterministic
floating-point math so reports, gates, and diff tools can share one
implementation of confidence intervals, sample-size planning, paired tests,
multiple-comparison control, and band decisions.

Conventions:
- Proportions are floats in [0, 1] unless a function says otherwise.
- Wilson intervals default to z = 1.96 (the existing report/gate convention)
  so rendered intervals stay comparable with historical reports.
- ``could``/``sample_size_*`` helpers are planning estimates (normal
  approximation unless explicitly named exact); use ``binomial_power`` when an
  exact power check is needed.
"""

from __future__ import annotations

import math
from typing import Iterable, Sequence

Z_95 = 1.96


def z_for_confidence(confidence: float) -> float:
    """Return the two-sided normal critical value for a confidence level."""
    if not (0.0 < confidence < 1.0):
        raise ValueError("confidence must be strictly between 0 and 1")
    # NormalDist is stdlib and deterministic; avoids scipy dependency.
    from statistics import NormalDist

    return NormalDist().inv_cdf(0.5 + confidence / 2.0)


def wilson_interval(wins: int, n: int, z: float = Z_95) -> tuple[float, float]:
    """Wilson score interval for a binomial proportion.

    Returns (0.0, 1.0) when n <= 0. Clamps to [0, 1].
    """
    if n <= 0:
        return (0.0, 1.0)
    wins = max(0, min(int(wins), int(n)))
    p = wins / n
    denom = 1.0 + z * z / n
    center = (p + z * z / (2.0 * n)) / denom
    half = z * math.sqrt((p * (1.0 - p) + z * z / (4.0 * n)) / n) / denom
    return (max(0.0, center - half), min(1.0, center + half))


def normal_approx_interval(wins: int, n: int, z: float = Z_95) -> tuple[float, float]:
    """Wald (normal approximation) interval; use only for adequate n / non-extreme p."""
    if n <= 0:
        return (0.0, 1.0)
    p = max(0.0, min(1.0, wins / n))
    half = z * math.sqrt(p * (1.0 - p) / n)
    return (max(0.0, p - half), min(1.0, p + half))


def wilson_half_width(wins: int, n: int, z: float = Z_95) -> float:
    """Half-width of the Wilson interval (useful for sample-size planning)."""
    lo, hi = wilson_interval(wins, n, z)
    return (hi - lo) / 2.0


def sample_size_for_margin(margin: float, p: float = 0.5, z: float = Z_95) -> int:
    """n needed so a Wilson/normal CI half-width is at most ``margin`` (p=0.5 worst case)."""
    if margin <= 0:
        raise ValueError("margin must be positive")
    if not (0.0 <= p <= 1.0):
        raise ValueError("p must be in [0, 1]")
    return max(1, math.ceil((z * z * p * (1.0 - p)) / (margin * margin)))


def sample_size_one_proportion(
    baseline: float,
    alternative: float,
    alpha: float = 0.05,
    power: float = 0.8,
    two_sided: bool = True,
) -> int:
    """Planning n for a one-sample binomial test against a fixed baseline.

    Uses the standard normal approximation (with continuity-free form). Exact
    two-sided binomial power is available via ``binomial_power``; note exact
    power is not strictly monotonic in n because of the discrete rejection
    region, so check candidate n values directly when precision matters.
    """
    if not (0.0 < baseline < 1.0) or not (0.0 < alternative < 1.0):
        raise ValueError("proportions must be in (0, 1)")
    delta = abs(alternative - baseline)
    if delta == 0:
        raise ValueError("baseline and alternative must differ")
    z_alpha = z_for_confidence(1.0 - (alpha if two_sided else alpha * 2.0))
    z_beta = _normal_quantile(power)
    num = z_alpha * math.sqrt(baseline * (1.0 - baseline)) + z_beta * math.sqrt(
        alternative * (1.0 - alternative)
    )
    return max(1, math.ceil((num * num) / (delta * delta)))


def _log_binomial_pmf(k: int, n: int, p: float) -> float:
    if p <= 0.0:
        return 0.0 if k == 0 else -math.inf
    if p >= 1.0:
        return 0.0 if k == n else -math.inf
    return (
        math.lgamma(n + 1)
        - math.lgamma(k + 1)
        - math.lgamma(n - k + 1)
        + k * math.log(p)
        + (n - k) * math.log1p(-p)
    )


def _binomial_rejection_region(n: int, p0: float, alpha: float) -> tuple[int, int]:
    """Return inclusive (lo, hi) rejection region for a two-sided exact test.

    Each tail's probability under H0 is <= alpha/2. Returns lo > hi when no
    rejection is possible (e.g., tiny n).
    """
    half_alpha = alpha / 2.0
    pmf = [math.exp(_log_binomial_pmf(k, n, p0)) for k in range(n + 1)]
    # Lower tail: largest lo such that sum_{k<=lo} pmf[k] <= alpha/2.
    cumulative = 0.0
    lo = -1
    for k in range(n + 1):
        cumulative += pmf[k]
        if cumulative <= half_alpha + 1e-15:
            lo = k
        else:
            break
    # Upper tail: smallest hi such that sum_{k>=hi} pmf[k] <= alpha/2.
    cumulative = 0.0
    hi = n + 1
    for k in range(n, -1, -1):
        cumulative += pmf[k]
        if cumulative <= half_alpha + 1e-15:
            hi = k
        else:
            break
    return lo, hi


def binomial_power(
    n: int, p0: float, p1: float, alpha: float = 0.05
) -> float:
    """Exact power of the two-sided binomial test of H0: p=p0 at true p=p1."""
    if n <= 0:
        return 0.0
    if not (0.0 <= p0 <= 1.0) or not (0.0 <= p1 <= 1.0):
        raise ValueError("p0/p1 must be in [0, 1]")
    lo, hi = _binomial_rejection_region(n, p0, alpha)
    total = 0.0
    for k in range(n + 1):
        if k <= lo or k >= hi:
            total += math.exp(_log_binomial_pmf(k, n, p1))
    return min(1.0, max(0.0, total))


def _normal_quantile(p: float) -> float:
    if not (0.0 < p < 1.0):
        raise ValueError("probability must be strictly between 0 and 1")
    from statistics import NormalDist

    return NormalDist().inv_cdf(p)


def sample_size_two_proportions(
    p1: float,
    p2: float,
    alpha: float = 0.05,
    power: float = 0.8,
) -> int:
    """Per-arm planning n for comparing two independent proportions (normal approx)."""
    if not (0.0 < p1 < 1.0) or not (0.0 < p2 < 1.0):
        raise ValueError("proportions must be in (0, 1)")
    if p1 == p2:
        raise ValueError("p1 and p2 must differ")
    z_alpha = z_for_confidence(1.0 - alpha)
    z_beta = _normal_quantile(power)
    p_bar = (p1 + p2) / 2.0
    num = z_alpha * math.sqrt(2.0 * p_bar * (1.0 - p_bar)) + z_beta * math.sqrt(
        p1 * (1.0 - p1) + p2 * (1.0 - p2)
    )
    return max(1, math.ceil((num * num) / ((p1 - p2) ** 2)))


def sample_size_mcnemar(
    delta: float,
    discordance: float,
    alpha: float = 0.05,
    power: float = 0.8,
) -> int:
    """Paired binary (McNemar) planning n (number of pairs).

    ``delta`` is the true paired difference in win rates (signed, abs used) and
    ``discordance`` is q = P(baseline != candidate) = (b + c) / n. Requires
    abs(delta) <= discordance.
    """
    delta = abs(delta)
    if delta <= 0:
        raise ValueError("delta must be nonzero")
    if not (0.0 < discordance <= 1.0):
        raise ValueError("discordance must be in (0, 1]")
    if delta > discordance:
        raise ValueError("abs(delta) cannot exceed discordance q")
    z_alpha = z_for_confidence(1.0 - alpha)
    z_beta = _normal_quantile(power)
    num = z_alpha * math.sqrt(discordance) + z_beta * math.sqrt(discordance - delta * delta)
    return max(1, math.ceil((num * num) / (delta * delta)))


def _two_sided_binomial_p(k: int, n: int, p: float = 0.5) -> float:
    """Exact two-sided binomial p-value (sum of outcomes no more likely than k)."""
    if n <= 0:
        return 1.0
    if k < 0 or k > n:
        raise ValueError("k must be in [0, n]")
    obs_log = _log_binomial_pmf(k, n, p)
    # Compare log-pmf with a small tolerance so symmetric ties count once.
    tolerance = 1e-12
    total = 0.0
    for i in range(n + 1):
        log_p = _log_binomial_pmf(i, n, p)
        if log_p <= obs_log + tolerance:
            total += math.exp(log_p)
    return min(1.0, max(0.0, total))


def mcnemar_exact(b: int, c: int) -> float:
    """Exact two-sided McNemar p-value from discordant counts b and c."""
    if b < 0 or c < 0:
        raise ValueError("discordant counts must be nonnegative")
    n = b + c
    if n == 0:
        return 1.0
    return _two_sided_binomial_p(b, n, 0.5)


def paired_table_from_outcomes(
    before: Sequence[float | int | bool], after: Sequence[float | int | bool]
) -> dict[str, int]:
    """Build paired 2x2 counts from aligned binary outcomes."""
    if len(before) != len(after):
        raise ValueError("before and after must have the same length")
    both_win = baseline_only = candidate_only = neither = 0
    for raw_b, raw_a in zip(before, after):
        b = bool(raw_b)
        a = bool(raw_a)
        if b and a:
            both_win += 1
        elif b and not a:
            baseline_only += 1
        elif a and not b:
            candidate_only += 1
        else:
            neither += 1
    return {
        "n": len(before),
        "both_win": both_win,
        "baseline_only": baseline_only,
        "candidate_only": candidate_only,
        "neither": neither,
        "b": baseline_only,
        "c": candidate_only,
    }


def paired_binary_summary(
    b: int,
    c: int,
    n: int,
    both_win: int | None = None,
    neither: int | None = None,
    z: float = Z_95,
) -> dict:
    """Summary of a paired binary comparison.

    ``b`` = baseline wins / candidate loses; ``c`` = baseline loses / candidate
    wins; ``n`` = total pairs. Delta is candidate minus baseline: (c - b) / n.
    """
    if b < 0 or c < 0:
        raise ValueError("discordant counts must be nonnegative")
    if n <= 0:
        raise ValueError("n must be positive")
    if b + c > n:
        raise ValueError("b + c cannot exceed n")
    delta = (c - b) / n
    discordance = (b + c) / n
    variance = max(0.0, (discordance - delta * delta) / n)
    se = math.sqrt(variance)
    margin = z * se
    result = {
        "n": n,
        "b": b,
        "c": c,
        "discordant": b + c,
        "discordance": discordance,
        "delta": delta,
        "se": se,
        "z": z,
        "ci95": [max(-1.0, delta - margin), min(1.0, delta + margin)],
        "p_value": mcnemar_exact(b, c),
        "variance": variance,
    }
    if both_win is not None:
        result["both_win"] = both_win
    if neither is not None:
        result["neither"] = neither
    return result


def difference_ci(
    wins_a: int,
    n_a: int,
    wins_b: int,
    n_b: int,
    z: float = Z_95,
) -> dict:
    """Independent two-proportion difference (b - a) with normal-approx CI."""
    if n_a <= 0 or n_b <= 0:
        raise ValueError("sample sizes must be positive")
    p_a = max(0.0, min(1.0, wins_a / n_a))
    p_b = max(0.0, min(1.0, wins_b / n_b))
    delta = p_b - p_a
    se = math.sqrt((p_a * (1.0 - p_a)) / n_a + (p_b * (1.0 - p_b)) / n_b)
    margin = z * se
    return {
        "a": p_a,
        "b": p_b,
        "n_a": n_a,
        "n_b": n_b,
        "delta": delta,
        "se": se,
        "ci95": [max(-1.0, delta - margin), min(1.0, delta + margin)],
    }


def benjamini_hochberg(
    p_values: Sequence[float], alpha: float = 0.05
) -> dict[str, list]:
    """Benjamini-Hochberg FDR control, preserving input order.

    Returns {"adjusted": [...], "rejected": [bool, ...], "order": [indices sorted by p]}.
    """
    m = len(p_values)
    if m == 0:
        return {"adjusted": [], "rejected": [], "order": []}
    cleaned = []
    for p in p_values:
        if not math.isfinite(p) or p < 0.0 or p > 1.0:
            raise ValueError("p-values must be finite and in [0, 1]")
        cleaned.append(float(p))
    order = sorted(range(m), key=lambda i: (cleaned[i], i))
    adjusted = [1.0] * m
    running = 1.0
    for rank_from_end in range(m - 1, -1, -1):
        idx = order[rank_from_end]
        rank = rank_from_end + 1
        raw = cleaned[idx] * m / rank
        running = min(running, raw)
        adjusted[idx] = min(1.0, max(0.0, running))
    rejected = [adjusted[i] <= alpha for i in range(m)]
    return {"adjusted": adjusted, "rejected": rejected, "order": order}


def standardized_effect(estimate: float, target: float, se: float) -> float:
    """(estimate - target) / se; returns 0 when both are identical/zero."""
    if se <= 0:
        if estimate == target:
            return 0.0
        return math.copysign(math.inf, estimate - target)
    return (estimate - target) / se


def band_side(wins: int, n: int, low: float, high: float) -> str:
    """Return 'high' if rate > high, 'low' if rate < low, else ''."""
    if n <= 0:
        return ""
    rate = wins / n
    if rate > high:
        return "high"
    if rate < low:
        return "low"
    return ""


def band_status(
    wins: int,
    n: int,
    low: float,
    high: float,
    mode: str = "point",
    min_games: int = 0,
    z: float = Z_95,
) -> dict:
    """Evaluate a rate against an inclusive band.

    Modes:
    - point: pass when low <= rate <= high (existing gate behavior).
    - ci_exclusion: fail only when the Wilson 95% CI lies entirely outside the
      band; otherwise pass (not statistically clear evidence of a breach).
    - two_bank: single-bank screen only; callers should pool/confirm separately.
    Returns {"status": "pass"|"fail"|"inconclusive", "side": ..., "rate": ..., "ci95": ...}.
    """
    if n < max(1, int(min_games)):
        lo, hi = wilson_interval(max(0, wins), max(0, n), z) if n > 0 else (0.0, 1.0)
        return {
            "status": "inconclusive",
            "side": "",
            "rate": (wins / n) if n > 0 else 0.0,
            "ci95": [lo, hi],
            "n": n,
        }
    rate = wins / n
    ci = wilson_interval(wins, n, z)
    side = band_side(wins, n, low, high)
    if mode == "point":
        status = "pass" if side == "" else "fail"
    elif mode == "ci_exclusion":
        if ci[0] > high:
            status = "fail"
            side = "high"
        elif ci[1] < low:
            status = "fail"
            side = "low"
        else:
            status = "pass"
            side = ""
    else:
        raise ValueError(f"unknown band mode: {mode}")
    return {"status": status, "side": side, "rate": rate, "ci95": [ci[0], ci[1]], "n": n}


def two_bank_decision(
    bank_a: tuple[int, int],
    bank_b: tuple[int, int],
    low: float,
    high: float,
    min_games_per_bank: int = 1,
    alpha: float = 0.05,
    z: float = Z_95,
) -> dict:
    """Screen-then-confirm decision for two independent seed banks.

    - inconclusive if either bank has fewer than min_games_per_bank decided.
    - fail if both banks are outside the band on the same side.
    - pass if both banks are inside the band.
    - investigate if banks disagree (one outside, one inside) or fail on
      opposite sides; never auto-fail on a single-bank screen.
    """
    wins_a, n_a = bank_a
    wins_b, n_b = bank_b
    if n_a < min_games_per_bank or n_b < min_games_per_bank:
        return {
            "status": "inconclusive",
            "reason": "insufficient_sample",
            "banks": {
                "a": {"wins": wins_a, "n": n_a, "side": band_side(wins_a, n_a, low, high)},
                "b": {"wins": wins_b, "n": n_b, "side": band_side(wins_b, n_b, low, high)},
            },
        }
    side_a = band_side(wins_a, n_a, low, high)
    side_b = band_side(wins_b, n_b, low, high)
    if side_a == "" and side_b == "":
        status = "pass"
    elif side_a != "" and side_a == side_b:
        status = "fail"
    else:
        status = "investigate"
    return {
        "status": status,
        "reason": "two_bank_same_side" if status == "fail" else ("confirmed_inside" if status == "pass" else "banks_disagree"),
        "banks": {
            "a": {"wins": wins_a, "n": n_a, "side": side_a},
            "b": {"wins": wins_b, "n": n_b, "side": side_b},
        },
    }


def summarize_distribution(values: Iterable[float]) -> dict:
    """Deterministic summary used for game-length/action distributions.

    Matches the GDScript BalanceSuite implementation: mean, median, p90 by
    nearest-rank (ceil(0.9*n)-1 on sorted values), max, population standard
    deviation, and a string-keyed histogram.
    """
    data = sorted(float(v) for v in values)
    n = len(data)
    if n == 0:
        return {
            "count": 0,
            "mean": 0.0,
            "median": 0.0,
            "p90": 0.0,
            "max": 0.0,
            "min": 0.0,
            "stdev": 0.0,
            "histogram": {},
        }
    mean = sum(data) / n
    if n % 2 == 1:
        median = data[n // 2]
    else:
        median = (data[n // 2 - 1] + data[n // 2]) / 2.0
    p90_index = max(0, min(n - 1, math.ceil(0.9 * n) - 1))
    variance = sum((x - mean) ** 2 for x in data) / n
    histogram: dict[str, int] = {}
    for x in data:
        key = str(int(x)) if x == int(x) else str(x)
        histogram[key] = histogram.get(key, 0) + 1
    return {
        "count": n,
        "mean": mean,
        "median": median,
        "p90": data[p90_index],
        "max": data[-1],
        "min": data[0],
        "stdev": math.sqrt(max(0.0, variance)),
        "histogram": {k: histogram[k] for k in sorted(histogram.keys(), key=_histogram_key)},
    }


def _histogram_key(key: str) -> tuple[int, float, str]:
    try:
        return (0, float(key), key)
    except ValueError:
        return (1, 0.0, key)

# --- Reset telemetry helpers (RESET-05) -------------------------------------

TELEMETRY_SCHEMA = "reset-telemetry/v1"
TELEMETRY_CARD_TYPES = ("unit", "infrastructure", "directive", "operation", "leader")
TELEMETRY_NUMERIC_FIELDS = (
    "games",
    "actions_taken",
    "player_turns",
    "prompts",
    "decisions",
    "hidden_info_decisions",
    "triggers_fired",
    "units_deployed",
    "processed_count",
    "combat_damage_to_player",
    "effect_damage_to_player",
    "life_lost",
    "tokens_created",
    "turns_without_attack",
    "stalled_turns",
    "turns_after_turn4",
    "second_player_bonus_spent",
)
TELEMETRY_MAP_FIELDS = (
    "prompts_by_kind",
    "decisions_by_kind",
    "life_lost_by_cause",
    "board_units_by_turn_start",
    "board_unit_histogram",
)
TELEMETRY_STAT_FIELDS = (
    "actions_per_player_turn_stats",
    "prompt_stats",
    "decision_stats",
    "units_on_battlefield_at_turn5_stats",
    "peak_board_units_stats",
    "first_elimination_round_stats",
)
TELEMETRY_RECORD_KEYS = frozenset(TELEMETRY_NUMERIC_FIELDS) | frozenset(
    ("telemetry_schema", "prompts_by_kind", "decisions_by_kind", "cards_played_by_type", "seat_telemetry")
)


def _as_dict(value: object) -> dict:
    return value if isinstance(value, dict) else {}


def _as_int(value: object, default: int = 0) -> int:
    if isinstance(value, bool):
        return int(value)
    if isinstance(value, int):
        return value
    if isinstance(value, float) and math.isfinite(value):
        return int(value)
    try:
        return int(value)  # type: ignore[arg-type]
    except (TypeError, ValueError):
        return default


def _as_float(value: object, default: float = 0.0) -> float:
    if isinstance(value, bool):
        return float(value)
    if isinstance(value, (int, float)) and math.isfinite(float(value)):
        return float(value)
    try:
        parsed = float(value)  # type: ignore[arg-type]
    except (TypeError, ValueError):
        return default
    return parsed if math.isfinite(parsed) else default


def _safe_ratio(numerator: float, denominator: float) -> float:
    if denominator <= 0.0:
        return 0.0
    return numerator / denominator


def _int_map(raw: object) -> dict[str, int]:
    out: dict[str, int] = {}
    for key, value in sorted(_as_dict(raw).items(), key=lambda kv: str(kv[0])):
        out[str(key)] = _as_int(value)
    return out


def _card_map(raw: object) -> dict[str, int]:
    source = _as_dict(raw)
    out = {card_type: _as_int(source.get(card_type, 0)) for card_type in TELEMETRY_CARD_TYPES}
    for key in sorted(str(k) for k in source.keys()):
        if key not in out:
            out[key] = _as_int(source.get(key, 0))
    return out


def _empty_stats() -> dict:
    return {
        "count": 0,
        "mean": 0.0,
        "median": 0.0,
        "p90": 0.0,
        "max": 0.0,
        "min": 0.0,
        "stdev": 0.0,
        "histogram": {},
    }


def _normalize_stats(raw: object) -> dict:
    source = _as_dict(raw)
    if not source:
        return _empty_stats()
    return {
        "count": _as_int(source.get("count", 0)),
        "mean": _as_float(source.get("mean", 0.0)),
        "median": _as_float(source.get("median", 0.0)),
        "p90": _as_float(source.get("p90", 0.0)),
        "max": _as_float(source.get("max", 0.0)),
        "min": _as_float(source.get("min", 0.0)),
        "stdev": _as_float(source.get("stdev", 0.0)),
        "histogram": _int_map(source.get("histogram", {})),
    }


def _normalize_telemetry_bucket(raw: object) -> dict:
    bucket = _as_dict(raw)
    games = _as_int(bucket.get("games", 0))
    player_turns = _as_int(bucket.get("player_turns", 0))
    actions = _as_int(bucket.get("actions_taken", 0))
    prompts = _as_int(bucket.get("prompts", 0))
    decisions = _as_int(bucket.get("decisions", 0))
    units_deployed = _as_int(bucket.get("units_deployed", 0))
    processed = _as_int(bucket.get("processed_count", 0))
    combat = _as_int(bucket.get("combat_damage_to_player", 0))
    effect = _as_int(bucket.get("effect_damage_to_player", 0))
    life_lost = _as_int(bucket.get("life_lost", 0))
    damage_total = combat + effect + life_lost
    turns_without = _as_int(bucket.get("turns_without_attack", 0))
    stalled = _as_int(bucket.get("stalled_turns", 0))
    turns_after4 = _as_int(bucket.get("turns_after_turn4", 0))
    turn5_stats = _normalize_stats(bucket.get("units_on_battlefield_at_turn5_stats"))
    turn5_observed = _as_int(
        bucket.get("units_on_battlefield_at_turn5_observed", turn5_stats.get("count", 0))
    )
    turn5_mean = _as_float(
        bucket.get("units_on_battlefield_at_turn5_mean", turn5_stats.get("mean", 0.0))
    )
    peak_stats = _normalize_stats(bucket.get("peak_board_units_stats"))
    peak_mean = _as_float(bucket.get("peak_board_units_mean", peak_stats.get("mean", 0.0)))
    out = {
        "games": games,
        "player_turns": player_turns,
        "actions_taken": actions,
        "actions_per_player_turn": _safe_ratio(actions, player_turns),
        "prompts": prompts,
        "prompts_by_kind": _int_map(bucket.get("prompts_by_kind", {})),
        "prompts_per_player_turn": _safe_ratio(prompts, player_turns),
        "decisions": decisions,
        "decisions_by_kind": _int_map(bucket.get("decisions_by_kind", {})),
        "decisions_per_player_turn": _safe_ratio(decisions, player_turns),
        "hidden_info_decisions": _as_int(bucket.get("hidden_info_decisions", 0)),
        "triggers_fired": _as_int(bucket.get("triggers_fired", 0)),
        "units_deployed": units_deployed,
        "units_deployed_per_player_game": _safe_ratio(units_deployed, games),
        "processed_count": processed,
        "processed_per_own_turn": _safe_ratio(processed, player_turns),
        "processing_rate_per_own_turn": _safe_ratio(processed, player_turns),
        "cards_played_by_type": _card_map(bucket.get("cards_played_by_type", {})),
        "combat_damage_to_player": combat,
        "effect_damage_to_player": effect,
        "life_lost": life_lost,
        "player_damage_total": damage_total,
        "combat_damage_share": _safe_ratio(combat, damage_total),
        "effect_damage_share": _safe_ratio(effect, damage_total),
        "life_loss_share": _safe_ratio(life_lost, damage_total),
        "life_lost_by_cause": _int_map(bucket.get("life_lost_by_cause", {})),
        "tokens_created": _as_int(bucket.get("tokens_created", 0)),
        "turns_without_attack": turns_without,
        "turns_without_attack_share": _safe_ratio(turns_without, player_turns),
        "stalled_turns": stalled,
        "turns_after_turn4": turns_after4,
        "stalled_turn_share": _safe_ratio(stalled, turns_after4),
        "units_on_battlefield_at_turn5_observed": turn5_observed,
        "units_on_battlefield_at_turn5_mean": turn5_mean,
        "units_on_battlefield_at_turn5_stats": turn5_stats,
        "peak_board_units_mean": peak_mean,
        "peak_board_units_stats": peak_stats,
        "second_player_bonus_spent": _as_int(bucket.get("second_player_bonus_spent", 0)),
    }
    return out


def _normalize_telemetry_block(block: dict) -> dict:
    source = _as_dict(block)
    explicit_available = source.get("_telemetry_available")
    available = bool(explicit_available) if explicit_available is not None else bool(source)
    games = _as_int(source.get("games", 0))
    actions_taken = _as_int(source.get("actions_taken", 0))
    player_turns = _as_int(source.get("player_turns", 0))
    prompts = _as_int(source.get("prompts", 0))
    decisions = _as_int(source.get("decisions", 0))
    units_deployed = _as_int(source.get("units_deployed", 0))
    processed = _as_int(source.get("processed_count", 0))
    combat = _as_int(source.get("combat_damage_to_player", 0))
    effect = _as_int(source.get("effect_damage_to_player", 0))
    life_lost = _as_int(source.get("life_lost", 0))
    damage_total = combat + effect + life_lost
    turns_without = _as_int(source.get("turns_without_attack", 0))
    stalled = _as_int(source.get("stalled_turns", 0))
    turns_after4 = _as_int(source.get("turns_after_turn4", 0))
    by_seat_raw = _as_dict(source.get("by_seat"))
    by_seat = {
        str(key): _normalize_telemetry_bucket(by_seat_raw[key])
        for key in sorted(by_seat_raw.keys(), key=lambda k: (str(k).zfill(8), str(k)))
    }
    by_faction_raw = _as_dict(source.get("by_faction"))
    by_faction = {
        str(key): _normalize_telemetry_bucket(by_faction_raw[key]) for key in sorted(by_faction_raw.keys())
    }
    seat_games_total = sum(bucket["games"] for bucket in by_seat.values())
    if seat_games_total <= 0:
        seat_games_total = _as_int(source.get("seat_games", 0))
    units_per_player_game = (
        _safe_ratio(units_deployed, seat_games_total)
        if seat_games_total > 0
        else _as_float(source.get("units_deployed_per_player_game", 0.0))
    )
    turn5_stats = _normalize_stats(source.get("units_on_battlefield_at_turn5_stats"))
    turn5_mean = _as_float(
        source.get("units_on_battlefield_at_turn5_mean", turn5_stats.get("mean", 0.0))
    )
    if turn5_mean == 0.0 and "units_on_battlefield_at_turn5" in source:
        raw_turn5 = source.get("units_on_battlefield_at_turn5")
        if not isinstance(raw_turn5, dict):
            turn5_mean = _as_float(raw_turn5, 0.0)
    peak_stats = _normalize_stats(source.get("peak_board_units_stats"))
    peak_mean = _as_float(source.get("peak_board_units_mean", peak_stats.get("mean", 0.0)))
    if peak_mean == 0.0 and "peak_board_units" in source:
        peak_mean = _as_float(source.get("peak_board_units"), 0.0)
    first_stats = _normalize_stats(source.get("first_elimination_round_stats"))
    first_mean = _as_float(source.get("first_elimination_round_mean", first_stats.get("mean", 0.0)))
    if first_mean == 0.0 and "first_elimination_round" in source:
        first_mean = _as_float(source.get("first_elimination_round"), 0.0)
    return {
        "available": available,
        "telemetry_schema": str(source.get("telemetry_schema", TELEMETRY_SCHEMA if available else "")),
        "games": games,
        "actions_taken": actions_taken,
        "player_turns": player_turns,
        "actions_per_player_turn": _safe_ratio(actions_taken, player_turns),
        "actions_per_player_turn_stats": _normalize_stats(source.get("actions_per_player_turn_stats")),
        "prompts": prompts,
        "prompts_by_kind": _int_map(source.get("prompts_by_kind", {})),
        "prompt_stats": _normalize_stats(source.get("prompt_stats")),
        "decisions": decisions,
        "decisions_by_kind": _int_map(source.get("decisions_by_kind", {})),
        "decision_stats": _normalize_stats(source.get("decision_stats")),
        "prompt_rate_per_player_turn": _safe_ratio(prompts, player_turns),
        "decision_rate_per_player_turn": _safe_ratio(decisions, player_turns),
        "hidden_info_decisions": _as_int(source.get("hidden_info_decisions", 0)),
        "triggers_fired": _as_int(source.get("triggers_fired", 0)),
        "units_deployed": units_deployed,
        "units_deployed_per_player_game": units_per_player_game,
        "processed_count": processed,
        "processing_rate_per_own_turn": _safe_ratio(processed, player_turns),
        "cards_played_by_type": _card_map(source.get("cards_played_by_type", {})),
        "combat_damage_to_player": combat,
        "effect_damage_to_player": effect,
        "life_lost": life_lost,
        "player_damage_total": damage_total,
        "combat_damage_share": _safe_ratio(combat, damage_total),
        "effect_damage_share": _safe_ratio(effect, damage_total),
        "life_loss_share": _safe_ratio(life_lost, damage_total),
        "life_lost_by_cause": _int_map(source.get("life_lost_by_cause", {})),
        "tokens_created": _as_int(source.get("tokens_created", 0)),
        "turns_without_attack": turns_without,
        "turns_without_attack_share": _safe_ratio(turns_without, player_turns),
        "stalled_turns": stalled,
        "turns_after_turn4": turns_after4,
        "stalled_turn_share": _safe_ratio(stalled, turns_after4),
        "units_on_battlefield_at_turn5": turn5_mean,
        "units_on_battlefield_at_turn5_mean": turn5_mean,
        "units_on_battlefield_at_turn5_observed": _as_int(
            source.get("units_on_battlefield_at_turn5_observed", turn5_stats.get("count", 0))
        ),
        "units_on_battlefield_at_turn5_stats": turn5_stats,
        "board_units_by_turn_start": {
            str(key): _normalize_stats(value)
            for key, value in sorted(
                _as_dict(source.get("board_units_by_turn_start")).items(),
                key=lambda kv: (float(kv[0]) if str(kv[0]).replace(".", "", 1).isdigit() else 0.0, str(kv[0])),
            )
        },
        "board_unit_histogram": _int_map(source.get("board_unit_histogram", {})),
        "peak_board_units": peak_mean,
        "peak_board_units_mean": peak_mean,
        "peak_board_units_stats": peak_stats,
        "first_elimination_round": first_mean,
        "first_elimination_round_mean": first_mean,
        "first_elimination_round_games": _as_int(source.get("first_elimination_round_games", 0)),
        "first_elimination_round_stats": first_stats,
        "second_player_bonus_spent": _as_int(source.get("second_player_bonus_spent", 0)),
        "by_seat": by_seat,
        "by_faction": by_faction,
    }


def _aggregate_record_telemetry(records: Sequence[dict]) -> dict:
    totals = {field: 0 for field in TELEMETRY_NUMERIC_FIELDS if field != "games"}
    prompts_by_kind: dict[str, int] = {}
    decisions_by_kind: dict[str, int] = {}
    cards_played: dict[str, int] = {card_type: 0 for card_type in TELEMETRY_CARD_TYPES}
    life_lost_by_cause: dict[str, int] = {}
    board_histogram: dict[str, int] = {}
    board_by_turn: dict[str, list[float]] = {}
    actions_per_turn_values: list[float] = []
    prompt_values: list[float] = []
    decision_values: list[float] = []
    turn5_values: list[float] = []
    peak_values: list[float] = []
    first_elim_values: list[float] = []
    seat_buckets: dict[str, dict] = {}
    games = 0
    available = False
    for raw_record in records:
        record = _as_dict(raw_record)
        if not record:
            continue
        games += 1
        if any(key in record for key in ("actions_taken", "prompts_by_kind", "seat_telemetry", "stalled_turns")):
            available = True
        for field in totals:
            totals[field] += _as_int(record.get(field, 0))
        for key, value in _int_map(record.get("prompts_by_kind", {})).items():
            prompts_by_kind[key] = prompts_by_kind.get(key, 0) + value
        for key, value in _int_map(record.get("decisions_by_kind", {})).items():
            decisions_by_kind[key] = decisions_by_kind.get(key, 0) + value
        for key, value in _card_map(record.get("cards_played_by_type", {})).items():
            cards_played[key] = cards_played.get(key, 0) + value
        for key, value in _int_map(record.get("life_lost_by_cause", {})).items():
            life_lost_by_cause[key] = life_lost_by_cause.get(key, 0) + value
        for key, value in _int_map(record.get("board_unit_histogram", {})).items():
            board_histogram[key] = board_histogram.get(key, 0) + value
        for key, value in _as_dict(record.get("board_units_by_turn_start")).items():
            board_by_turn.setdefault(str(key), []).append(_as_float(value, 0.0))
        if "actions_per_player_turn" in record:
            actions_per_turn_values.append(_as_float(record.get("actions_per_player_turn", 0.0)))
        if "prompts" in record:
            prompt_values.append(_as_float(record.get("prompts", 0), 0.0))
        if "decisions" in record:
            decision_values.append(_as_float(record.get("decisions", 0), 0.0))
        turn5_map = _as_dict(record.get("units_on_battlefield_at_turn5"))
        for key in sorted(turn5_map.keys()):
            value = _as_int(turn5_map[key], -1)
            if value >= 0:
                turn5_values.append(float(value))
        if "peak_board_units" in record:
            peak_values.append(_as_float(record.get("peak_board_units", 0), 0.0))
        first_elim = _as_int(record.get("first_elimination_round", -1), -1)
        if first_elim >= 0:
            first_elim_values.append(float(first_elim))
        seat_tel = _as_dict(record.get("seat_telemetry"))
        for seat_key, raw_seat in sorted(seat_tel.items(), key=lambda kv: str(kv[0])):
            seat_dict = _as_dict(raw_seat)
            bucket = seat_buckets.setdefault(str(seat_key), {
                "games": 0,
                "player_turns": 0,
                "actions_taken": 0,
                "prompts": 0,
                "prompts_by_kind": {},
                "decisions": 0,
                "decisions_by_kind": {},
                "hidden_info_decisions": 0,
                "triggers_fired": 0,
                "units_deployed": 0,
                "processed_count": 0,
                "cards_played_by_type": {card_type: 0 for card_type in TELEMETRY_CARD_TYPES},
                "combat_damage_to_player": 0,
                "effect_damage_to_player": 0,
                "life_lost": 0,
                "life_lost_by_cause": {},
                "tokens_created": 0,
                "turns_without_attack": 0,
                "stalled_turns": 0,
                "turns_after_turn4": 0,
                "second_player_bonus_spent": 0,
                "units_on_battlefield_at_turn5_values": [],
                "peak_board_units_values": [],
            })
            bucket["games"] += 1
            bucket["player_turns"] += _as_int(seat_dict.get("turns_taken", 0))
            for field in (
                "actions_taken",
                "prompts",
                "decisions",
                "hidden_info_decisions",
                "triggers_fired",
                "units_deployed",
                "processed_count",
                "combat_damage_to_player",
                "effect_damage_to_player",
                "life_lost",
                "tokens_created",
                "turns_without_attack",
                "stalled_turns",
                "turns_after_turn4",
                "second_player_bonus_spent",
            ):
                bucket[field] += _as_int(seat_dict.get(field, 0))
            for key, value in _int_map(seat_dict.get("prompts_by_kind", {})).items():
                bucket["prompts_by_kind"][key] = bucket["prompts_by_kind"].get(key, 0) + value
            for key, value in _int_map(seat_dict.get("decisions_by_kind", {})).items():
                bucket["decisions_by_kind"][key] = bucket["decisions_by_kind"].get(key, 0) + value
            for key, value in _card_map(seat_dict.get("cards_played_by_type", {})).items():
                bucket["cards_played_by_type"][key] = bucket["cards_played_by_type"].get(key, 0) + value
            for key, value in _int_map(seat_dict.get("life_lost_by_cause", {})).items():
                bucket["life_lost_by_cause"][key] = bucket["life_lost_by_cause"].get(key, 0) + value
            t5 = _as_int(seat_dict.get("units_on_battlefield_at_turn5", -1), -1)
            if t5 >= 0:
                bucket["units_on_battlefield_at_turn5_values"].append(float(t5))
            bucket["peak_board_units_values"].append(float(_as_int(seat_dict.get("peak_board_units", 0))))
    by_seat = {}
    for seat_key, bucket in seat_buckets.items():
        t5_stats = summarize_distribution(bucket.pop("units_on_battlefield_at_turn5_values"))
        peak_stats = summarize_distribution(bucket.pop("peak_board_units_values"))
        bucket["units_on_battlefield_at_turn5_stats"] = t5_stats
        bucket["units_on_battlefield_at_turn5_observed"] = int(t5_stats["count"])
        bucket["units_on_battlefield_at_turn5_mean"] = float(t5_stats["mean"])
        bucket["peak_board_units_stats"] = peak_stats
        bucket["peak_board_units_mean"] = float(peak_stats["mean"])
        by_seat[seat_key] = bucket
    aggregate = dict(totals)
    aggregate.update(
        {
            "_telemetry_available": available,
            "games": games,
            "telemetry_schema": TELEMETRY_SCHEMA if available else "",
            "prompts_by_kind": prompts_by_kind,
            "decisions_by_kind": decisions_by_kind,
            "cards_played_by_type": cards_played,
            "life_lost_by_cause": life_lost_by_cause,
            "board_unit_histogram": board_histogram,
            "actions_per_player_turn_stats": summarize_distribution(actions_per_turn_values),
            "prompt_stats": summarize_distribution(prompt_values),
            "decision_stats": summarize_distribution(decision_values),
            "units_on_battlefield_at_turn5_stats": summarize_distribution(turn5_values),
            "units_on_battlefield_at_turn5_observed": len(turn5_values),
            "peak_board_units_stats": summarize_distribution(peak_values),
            "first_elimination_round_stats": summarize_distribution(first_elim_values),
            "first_elimination_round_games": len(first_elim_values),
            "board_units_by_turn_start": {
                turn_key: summarize_distribution(values) for turn_key, values in sorted(board_by_turn.items())
            },
            "by_seat": by_seat,
            "by_faction": {},
        }
    )
    if not available:
        aggregate["telemetry_schema"] = ""
    return aggregate



def telemetry_summary(source: object) -> dict:
    """Return a version-tolerant normalized summary of reset telemetry.

    Accepts a report format matrix (with ``telemetry``), a match result /
    telemetry wrapper, a single game telemetry/record dict, a sequence of game
    records (JSONL rows), or ``None``. Missing fields (e.g. pre-reset reports
    or old game records) default to safe zeros rather than raising.
    """
    if source is None:
        return _normalize_telemetry_block({})
    if isinstance(source, (list, tuple)):
        return _normalize_telemetry_block(_aggregate_record_telemetry(list(source)))
    if not isinstance(source, dict):
        return _normalize_telemetry_block({})
    if isinstance(source.get("telemetry"), dict):
        nested = source["telemetry"]
        if isinstance(nested.get("game_telemetry"), dict):
            return _normalize_telemetry_block(nested["game_telemetry"])
        return _normalize_telemetry_block(nested)
    if isinstance(source.get("game_telemetry"), dict):
        return _normalize_telemetry_block(source["game_telemetry"])
    if isinstance(source.get("faction_matrix"), dict):
        return telemetry_summary(source["faction_matrix"])
    marker_keys = (
        set(TELEMETRY_NUMERIC_FIELDS)
        | set(TELEMETRY_MAP_FIELDS)
        | {
            "cards_played_by_type",
            "by_seat",
            "by_faction",
            "seat_telemetry",
            "prompts_by_kind",
            "decisions_by_kind",
        }
    )
    if any(key in source for key in marker_keys):
        return _normalize_telemetry_block(source)
    return _normalize_telemetry_block({})


def report_telemetry_summary(report: object) -> dict:
    """Per-format telemetry summaries for a balance report (missing safe)."""
    if not isinstance(report, dict):
        return {}
    out: dict[str, dict] = {}
    formats = report.get("formats")
    if isinstance(formats, dict) and formats:
        for format_id in sorted(formats.keys()):
            section = formats.get(format_id)
            if isinstance(section, dict):
                out[str(format_id)] = telemetry_summary(section.get("faction_matrix"))
            else:
                out[str(format_id)] = telemetry_summary(None)
        return out
    if isinstance(report.get("faction_matrix"), dict):
        out["1v1"] = telemetry_summary(report.get("faction_matrix"))
    elif any(key in report for key in ("actions_taken", "prompts_by_kind", "stalled_turns", "by_seat")):
        out["1v1"] = telemetry_summary(report)
    return out
