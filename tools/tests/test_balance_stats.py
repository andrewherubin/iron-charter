"""Deterministic tests for tools/balance_stats.py.

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import math
import sys
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import balance_stats as stats  # noqa: E402


class IntervalAndSampleSizeTests(unittest.TestCase):
    def test_wilson_known_values_and_bounds(self) -> None:
        lo, hi = stats.wilson_interval(5, 10)
        self.assertAlmostEqual(lo, 0.2365895936, places=6)
        self.assertAlmostEqual(hi, 0.7634104064, places=6)
        lo0, hi0 = stats.wilson_interval(0, 10)
        self.assertEqual(lo0, 0.0)
        self.assertAlmostEqual(hi0, 0.2775401688, places=6)
        lo1, hi1 = stats.wilson_interval(10, 10)
        self.assertAlmostEqual(lo1, 0.7224598312, places=6)
        self.assertEqual(hi1, 1.0)
        self.assertEqual(stats.wilson_interval(0, 0), (0.0, 1.0))

    def test_wilson_half_width_matches_interval(self) -> None:
        lo, hi = stats.wilson_interval(40, 100)
        self.assertAlmostEqual(stats.wilson_half_width(40, 100), (hi - lo) / 2.0)
        self.assertAlmostEqual(stats.wilson_half_width(40, 100), 0.0945, places=3)

    def test_normal_approx_interval(self) -> None:
        lo, hi = stats.normal_approx_interval(5, 10)
        self.assertAlmostEqual(lo, 0.1900967893, places=5)
        self.assertAlmostEqual(hi, 0.8099032107, places=5)
        self.assertEqual(stats.normal_approx_interval(0, 0), (0.0, 1.0))

    def test_z_for_confidence(self) -> None:
        self.assertAlmostEqual(stats.z_for_confidence(0.95), 1.9599639845, places=6)
        self.assertAlmostEqual(stats.z_for_confidence(0.80), 1.2815515655, places=6)
        with self.assertRaises(ValueError):
            stats.z_for_confidence(1.0)

    def test_sample_size_for_margin(self) -> None:
        self.assertEqual(stats.sample_size_for_margin(0.05), 385)
        self.assertEqual(stats.sample_size_for_margin(0.10), 97)
        self.assertEqual(stats.sample_size_for_margin(0.05, p=0.2), 246)
        with self.assertRaises(ValueError):
            stats.sample_size_for_margin(0.0)

    def test_sample_size_one_proportion_is_planning_estimate(self) -> None:
        n = stats.sample_size_one_proportion(0.5, 0.6)
        self.assertGreater(n, 150)
        self.assertLess(n, 230)
        self.assertLess(stats.sample_size_one_proportion(0.5, 0.65), n)
        self.assertLess(n, stats.sample_size_one_proportion(0.5, 0.55))
        with self.assertRaises(ValueError):
            stats.sample_size_one_proportion(0.5, 0.5)

    def test_sample_size_two_proportions(self) -> None:
        n_ten = stats.sample_size_two_proportions(0.5, 0.6)
        n_five = stats.sample_size_two_proportions(0.5, 0.55)
        self.assertGreater(n_ten, 380)
        self.assertLess(n_ten, 400)
        self.assertAlmostEqual(n_five / n_ten, 4.0, delta=0.2)
        self.assertLess(stats.sample_size_two_proportions(0.5, 0.7), n_ten)
        with self.assertRaises(ValueError):
            stats.sample_size_two_proportions(0.5, 0.5)

    def test_binomial_power_known_and_edge_cases(self) -> None:
        power = stats.binomial_power(199, 0.5, 0.6)
        self.assertAlmostEqual(power, 0.8037, places=3)
        self.assertGreater(stats.binomial_power(400, 0.5, 0.6), power)
        self.assertAlmostEqual(stats.binomial_power(10, 0.5, 0.5, alpha=0.05), 0.05, delta=0.06)
        self.assertEqual(stats.binomial_power(0, 0.5, 0.6), 0.0)

    def test_sample_size_mcnemar(self) -> None:
        self.assertEqual(stats.sample_size_mcnemar(0.10, 0.20), 155)
        self.assertLess(stats.sample_size_mcnemar(0.20, 0.20), 50)
        self.assertGreater(stats.sample_size_mcnemar(0.05, 0.20), 500)
        with self.assertRaises(ValueError):
            stats.sample_size_mcnemar(0.0, 0.2)
        with self.assertRaises(ValueError):
            stats.sample_size_mcnemar(0.3, 0.2)


class PairedComparisonTests(unittest.TestCase):
    def test_mcnemar_exact_matches_spike_example(self) -> None:
        # b=1, c=6 => P(X>=6 or X<=1) = 2*(C(7,0)+C(7,1))/128 = 0.125
        self.assertAlmostEqual(stats.mcnemar_exact(1, 6), 0.125, places=9)
        self.assertAlmostEqual(stats.mcnemar_exact(6, 1), 0.125, places=9)
        self.assertAlmostEqual(stats.mcnemar_exact(0, 0), 1.0, places=9)
        self.assertAlmostEqual(stats.mcnemar_exact(5, 5), 1.0, places=9)
        self.assertLess(stats.mcnemar_exact(0, 10), 0.01)

    def test_paired_binary_summary(self) -> None:
        summary = stats.paired_binary_summary(1, 6, 35)
        self.assertEqual(summary["b"], 1)
        self.assertEqual(summary["c"], 6)
        self.assertEqual(summary["discordant"], 7)
        self.assertAlmostEqual(summary["delta"], 5 / 35)
        self.assertAlmostEqual(summary["p_value"], 0.125, places=9)
        self.assertAlmostEqual(summary["se"], 0.0716323623, places=8)
        self.assertAlmostEqual(summary["ci95"][0], 0.0024577127, places=8)
        self.assertAlmostEqual(summary["ci95"][1], 0.2832565731, places=8)

    def test_paired_table_from_outcomes(self) -> None:
        table = stats.paired_table_from_outcomes([1, 1, 0, 0], [1, 0, 1, 0])
        self.assertEqual(table["n"], 4)
        self.assertEqual(table["both_win"], 1)
        self.assertEqual(table["baseline_only"], 1)
        self.assertEqual(table["candidate_only"], 1)
        self.assertEqual(table["neither"], 1)
        self.assertEqual(table["b"], 1)
        self.assertEqual(table["c"], 1)
        with self.assertRaises(ValueError):
            stats.paired_table_from_outcomes([1], [1, 0])

    def test_difference_ci(self) -> None:
        result = stats.difference_ci(5, 10, 6, 10)
        self.assertAlmostEqual(result["delta"], 0.1)
        self.assertAlmostEqual(result["se"], math.sqrt((0.25 + 0.24) / 10), places=10)
        self.assertLess(result["ci95"][0], 0.1)
        self.assertGreater(result["ci95"][1], 0.1)
        with self.assertRaises(ValueError):
            stats.difference_ci(0, 0, 1, 10)


class BandAndMultipleComparisonTests(unittest.TestCase):
    def test_band_status_modes(self) -> None:
        point = stats.band_status(45, 100, 0.4, 0.6, mode="point", min_games=20)
        self.assertEqual(point["status"], "pass")
        self.assertEqual(point["side"], "")
        fail_point = stats.band_status(70, 100, 0.4, 0.6, mode="point", min_games=20)
        self.assertEqual(fail_point["status"], "fail")
        self.assertEqual(fail_point["side"], "high")
        inconclusive = stats.band_status(10, 10, 0.4, 0.6, mode="point", min_games=20)
        self.assertEqual(inconclusive["status"], "inconclusive")
        ci_fail = stats.band_status(70, 100, 0.4, 0.6, mode="ci_exclusion", min_games=20)
        self.assertEqual(ci_fail["status"], "fail")
        ci_pass = stats.band_status(55, 100, 0.4, 0.6, mode="ci_exclusion", min_games=20)
        self.assertEqual(ci_pass["status"], "pass")
        with self.assertRaises(ValueError):
            stats.band_status(55, 100, 0.4, 0.6, mode="bogus")

    def test_two_bank_decision(self) -> None:
        same_side = stats.two_bank_decision((70, 100), (65, 100), 0.4, 0.6, min_games_per_bank=20)
        self.assertEqual(same_side["status"], "fail")
        mixed = stats.two_bank_decision((70, 100), (50, 100), 0.4, 0.6, min_games_per_bank=20)
        self.assertEqual(mixed["status"], "investigate")
        inside = stats.two_bank_decision((55, 100), (50, 100), 0.4, 0.6, min_games_per_bank=20)
        self.assertEqual(inside["status"], "pass")
        inconclusive = stats.two_bank_decision((10, 10), (70, 100), 0.4, 0.6, min_games_per_bank=20)
        self.assertEqual(inconclusive["status"], "inconclusive")
        opposite = stats.two_bank_decision((70, 100), (30, 100), 0.4, 0.6, min_games_per_bank=20)
        self.assertEqual(opposite["status"], "investigate")

    def test_benjamini_hochberg(self) -> None:
        result = stats.benjamini_hochberg([0.01, 0.04, 0.03, 0.002], alpha=0.05)
        for adjusted, expected in zip(result["adjusted"], [0.02, 0.04, 0.04, 0.008]):
            self.assertAlmostEqual(adjusted, expected)
        self.assertEqual(result["rejected"], [True, True, True, True])
        mixed = stats.benjamini_hochberg([0.01, 0.20, 0.03, 0.50], alpha=0.05)
        self.assertEqual(mixed["rejected"], [True, False, False, False])
        self.assertAlmostEqual(mixed["adjusted"][0], 0.04)
        self.assertAlmostEqual(mixed["adjusted"][2], 0.06)
        empty = stats.benjamini_hochberg([])
        self.assertEqual(empty, {"adjusted": [], "rejected": [], "order": []})
        with self.assertRaises(ValueError):
            stats.benjamini_hochberg([1.2])

    def test_standardized_effect(self) -> None:
        self.assertAlmostEqual(stats.standardized_effect(0.6, 0.5, 0.05), 2.0)
        self.assertEqual(stats.standardized_effect(0.5, 0.5, 0.0), 0.0)
        self.assertEqual(stats.standardized_effect(0.6, 0.5, 0.0), math.inf)
        self.assertEqual(stats.standardized_effect(0.4, 0.5, 0.0), -math.inf)


class DistributionTests(unittest.TestCase):
    def test_summarize_distribution(self) -> None:
        summary = stats.summarize_distribution([4, 1, 3, 2])
        self.assertEqual(summary["count"], 4)
        self.assertAlmostEqual(summary["mean"], 2.5)
        self.assertAlmostEqual(summary["median"], 2.5)
        self.assertEqual(summary["p90"], 4.0)
        self.assertEqual(summary["max"], 4.0)
        self.assertEqual(summary["min"], 1.0)
        self.assertAlmostEqual(summary["stdev"], math.sqrt(1.25))
        self.assertEqual(summary["histogram"], {"1": 1, "2": 1, "3": 1, "4": 1})

    def test_summarize_distribution_median_and_p90(self) -> None:
        summary = stats.summarize_distribution([7, 9, 10, 10, 11, 12, 12, 13, 13, 14])
        self.assertAlmostEqual(summary["median"], 11.5)
        self.assertEqual(summary["p90"], 13.0)
        self.assertEqual(summary["max"], 14.0)
        self.assertEqual(sum(summary["histogram"].values()), 10)
        empty = stats.summarize_distribution([])
        self.assertEqual(empty["count"], 0)
        self.assertEqual(empty["histogram"], {})


if __name__ == "__main__":
    unittest.main()
