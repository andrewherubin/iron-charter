"""Read-only cached snapshots of the repository content for session tests.

The live source tree is immutable during a test run, so repository-level
contract tests share one compile bundle and one lint pass per Python process
instead of recompiling the full 65-card pool in every test. Tests that assert
output bytes/determinism still exercise fresh compiles or temp copies.
"""

from __future__ import annotations

from functools import lru_cache
from pathlib import Path

import content_compile
import content_lint

REPO_ROOT = Path(__file__).resolve().parents[2]


@lru_cache(maxsize=1)
def compiled_repo() -> tuple[content_compile.SourceBundle, dict[str, str]]:
    return content_compile.compile_source(REPO_ROOT)


@lru_cache(maxsize=1)
def repo_bundle() -> content_compile.SourceBundle:
    return compiled_repo()[0]


@lru_cache(maxsize=1)
def repo_lint_issues() -> list[content_lint.LintIssue]:
    return content_lint.lint_source(REPO_ROOT, bundle=repo_bundle())
