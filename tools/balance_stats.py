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
