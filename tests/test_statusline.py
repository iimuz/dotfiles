"""Tests for the statusLine script (pure logic)."""

import json
import os
import subprocess
import sys
import time
from collections.abc import Iterator
from datetime import datetime, timezone

import pytest
from config.claude.statusline import (
    build_output,
    build_statusline,
    cost_from_cache,
    parse_month_cost,
)

statusline = sys.modules["config.claude.statusline"]

NOW = datetime(2026, 7, 22, 0, 0, 0, tzinfo=timezone.utc)


@pytest.fixture
def jst(monkeypatch: pytest.MonkeyPatch) -> Iterator[None]:
    monkeypatch.setenv("TZ", "Asia/Tokyo")
    time.tzset()
    yield
    monkeypatch.undo()
    time.tzset()


class TestBuildOutput:
    def test_all_three(self) -> None:
        out = build_output(16.4, 1.0, 12.34, NOW)
        assert out["title"] == "Claude Code"
        assert out["symbol"] == "staroflife"
        assert out["metricsBarValue"] == "16.4%"
        assert out["lastUpdatedDate"] == "2026-07-22T00:00:00Z"
        assert out["metrics"] == [
            {"title": "5h", "formattedValue": "16.4%", "normalizedValue": 0.164},
            {"title": "7d", "formattedValue": "1.0%", "normalizedValue": 0.01},
            {"title": "Cost", "formattedValue": "$12.34"},
        ]

    def test_cost_is_rounded_to_cents(self) -> None:
        out = build_output(None, None, 12.3456, NOW)
        assert out["metrics"] == [{"title": "Cost", "formattedValue": "$12.35"}]

    def test_cost_row_has_no_bar(self) -> None:
        out = build_output(None, None, 5.0, NOW)
        assert out["metrics"] == [{"title": "Cost", "formattedValue": "$5.00"}]
        assert out["metricsBarValue"] == ""

    def test_omits_missing_signals(self) -> None:
        out = build_output(None, None, None, NOW)
        assert out["metrics"] == []
        assert out["metricsBarValue"] == ""

    def test_bar_falls_back_to_seven(self) -> None:
        out = build_output(None, 2.5, None, NOW)
        assert out["metricsBarValue"] == "2.5%"

    def test_normalized_is_clamped(self) -> None:
        out = build_output(150.0, -10.0, None, NOW)
        assert out["metrics"][0]["normalizedValue"] == 1.0
        assert out["metrics"][1]["normalizedValue"] == 0.0


FIVE_RESETS_AT = NOW.timestamp() + 1 * 3600 + 23 * 60
SEVEN_RESETS_AT = datetime(2026, 7, 25, 3, 30, tzinfo=timezone.utc).timestamp()


class TestBuildOutputResets:
    def test_five_hour_includes_remaining_time(self) -> None:
        out = build_output(42.0, None, None, NOW, five_resets_at=FIVE_RESETS_AT)
        assert out["metrics"][0]["formattedValue"] == "42.0% (1h23m)"

    def test_seven_day_includes_reset_datetime(self, jst: None) -> None:
        out = build_output(None, 63.0, None, NOW, seven_resets_at=SEVEN_RESETS_AT)
        assert out["metrics"][0]["formattedValue"] == "63.0% (07/25 12:30)"

    def test_falls_back_without_resets_at(self) -> None:
        out = build_output(16.4, 1.0, None, NOW)
        assert out["metrics"][0]["formattedValue"] == "16.4%"
        assert out["metrics"][1]["formattedValue"] == "1.0%"

    def test_falls_back_on_unparseable_resets_at(self) -> None:
        out = build_output(16.4, 1.0, None, NOW, five_resets_at="soon", seven_resets_at=True)
        assert out["metrics"][0]["formattedValue"] == "16.4%"
        assert out["metrics"][1]["formattedValue"] == "1.0%"

    def test_five_hour_falls_back_on_past_resets_at(self) -> None:
        out = build_output(42.0, None, None, NOW, five_resets_at=NOW.timestamp() - 60)
        assert out["metrics"][0]["formattedValue"] == "42.0%"

    def test_normalized_and_bar_unchanged(self) -> None:
        out = build_output(42.0, None, None, NOW, five_resets_at=FIVE_RESETS_AT)
        assert out["metrics"][0]["normalizedValue"] == 0.42
        assert out["metricsBarValue"] == "42.0%"


class TestParseMonthCost:
    def _data(self) -> dict:
        return {
            "monthly": [
                {"period": "2026-06", "totalCost": 100.0},
                {"period": "2026-07", "totalCost": 200.5},
            ]
        }

    def test_matches_period(self) -> None:
        assert parse_month_cost(self._data(), "2026-07") == 200.5

    def test_cost_is_absent_when_current_month_is_missing(self) -> None:
        cost = parse_month_cost(self._data(), "2026-08")
        assert cost is None
        out = build_output(None, None, cost, NOW)
        assert out["metrics"] == []
        assert "$" not in build_statusline(FULL_PAYLOAD, NOW_STATUSLINE)

    def test_empty(self) -> None:
        assert parse_month_cost({"monthly": []}, "2026-07") is None

    def test_not_a_dict(self) -> None:
        assert parse_month_cost([], "2026-07") is None


class TestCostFromCache:
    def test_fresh(self) -> None:
        cache = {
            "costUsd": 12.34,
            "month": "2026-07",
            "version": 2,
            "updatedAt": "2026-07-21T23:55:00Z",
        }
        assert cost_from_cache(cache, NOW, 600, "2026-07") == (12.34, True)

    def test_stale(self) -> None:
        cache = {
            "costUsd": 12.34,
            "month": "2026-07",
            "version": 2,
            "updatedAt": "2026-07-21T23:00:00Z",
        }
        assert cost_from_cache(cache, NOW, 600, "2026-07") == (12.34, False)

    def test_missing(self) -> None:
        assert cost_from_cache(None, NOW, 600, "2026-07") == (None, False)

    def test_bad_timestamp(self) -> None:
        cache = {"costUsd": 12.34, "month": "2026-07", "version": 2, "updatedAt": "nonsense"}
        assert cost_from_cache(cache, NOW, 600, "2026-07") == (12.34, False)

    def test_cache_without_version_is_absent_and_stale(self) -> None:
        cache = {"costUsd": 100.0, "month": "2026-07", "updatedAt": "2026-07-21T23:59:00Z"}
        assert cost_from_cache(cache, NOW, 600, "2026-07") == (None, False)

    def test_previous_month_cache_is_absent_and_stale(self) -> None:
        cache = {
            "costUsd": 12.34,
            "month": "2026-07",
            "version": 2,
            "updatedAt": "2026-07-21T23:59:00Z",
        }
        cost, fresh = cost_from_cache(cache, NOW, 600, "2026-08")
        assert (cost, fresh) == (None, False)
        assert build_output(None, None, cost, NOW)["metrics"] == []


class TestBuildOutputResetFormats:
    def test_minutes(self) -> None:
        out = build_output(42.0, None, None, NOW, five_resets_at=NOW.timestamp() + 34 * 60)
        assert out["metrics"][0]["formattedValue"] == "42.0% (34m)"

    def test_days_and_hours(self) -> None:
        resets_at = NOW.timestamp() + 2 * 86400 + 4 * 3600
        out = build_output(42.0, None, None, NOW, five_resets_at=resets_at)
        assert out["metrics"][0]["formattedValue"] == "42.0% (2d4h)"

    def test_under_a_minute(self) -> None:
        out = build_output(42.0, None, None, NOW, five_resets_at=NOW.timestamp() + 30)
        assert out["metrics"][0]["formattedValue"] == "42.0% (0m)"

    def test_exactly_now_is_omitted(self) -> None:
        out = build_output(42.0, None, None, NOW, five_resets_at=NOW.timestamp())
        assert out["metrics"][0]["formattedValue"] == "42.0%"

    def test_bool_and_string_are_omitted(self) -> None:
        out = build_output(42.0, 1.0, None, NOW, five_resets_at=True, seven_resets_at="60")
        assert out["metrics"][0]["formattedValue"] == "42.0%"
        assert out["metrics"][1]["formattedValue"] == "1.0%"

    def test_seven_day_epoch_zero(self, jst: None) -> None:
        out = build_output(None, 1.0, None, NOW, seven_resets_at=0)
        assert out["metrics"][0]["formattedValue"] == "1.0% (01/01 09:00)"


NOW_STATUSLINE = 1_700_000_000.0

FULL_PAYLOAD = {
    "model": {"display_name": "Opus 4.8"},
    "context_window": {"used_percentage": 34.2},
    "rate_limits": {
        "five_hour": {"used_percentage": 42.0, "resets_at": NOW_STATUSLINE + 4980},
        "seven_day": {"used_percentage": 61.0, "resets_at": NOW_STATUSLINE + 2 * 86400 + 4 * 3600},
    },
}


def test_build_statusline_full():
    assert build_statusline(FULL_PAYLOAD, NOW_STATUSLINE) == (
        "\x1b[36mOpus 4.8\x1b[0m | \x1b[90mCtx: 34%\x1b[0m | 5h: 42% (1h23m) | 7d: 61% (2d4h)"
    )


def test_build_statusline_without_rate_limits():
    payload = {
        "model": {"display_name": "Opus 4.8"},
        "context_window": {"used_percentage": 34.2},
    }
    assert build_statusline(payload, NOW_STATUSLINE) == (
        "\x1b[36mOpus 4.8\x1b[0m | \x1b[90mCtx: 34%\x1b[0m"
    )


def test_build_statusline_rate_limit_without_reset():
    payload = {"rate_limits": {"five_hour": {"used_percentage": 42.0}}}
    assert build_statusline(payload, NOW_STATUSLINE) == "5h: 42%"


def test_build_statusline_empty_payload():
    assert build_statusline({}, NOW_STATUSLINE) == "Claude Code"


def test_build_statusline_rejects_bool_percentage():
    payload = {"context_window": {"used_percentage": True}}
    assert build_statusline(payload, NOW_STATUSLINE) == "Claude Code"


def test_build_statusline_ignores_bool_reset_time():
    payload = {"rate_limits": {"five_hour": {"used_percentage": 42.0, "resets_at": True}}}
    assert build_statusline(payload, NOW_STATUSLINE) == "5h: 42%"


def test_build_statusline_ignores_past_reset_time():
    payload = {
        "rate_limits": {
            "five_hour": {"used_percentage": 42.0, "resets_at": NOW_STATUSLINE - 5},
        }
    }
    assert build_statusline(payload, NOW_STATUSLINE) == "5h: 42%"


def test_build_statusline_ignores_bool_rate_limit_percentage():
    payload = {"rate_limits": {"five_hour": {"used_percentage": False}}}
    assert build_statusline(payload, NOW_STATUSLINE) == "Claude Code"


def test_build_statusline_keeps_seven_day_when_five_hour_is_missing():
    payload = {"rate_limits": {"seven_day": {"used_percentage": 61.0}}}
    assert build_statusline(payload, NOW_STATUSLINE) == "7d: 61%"


CACHE = {"costUsd": 12.34, "month": "2026-07", "version": 2, "updatedAt": "2026-07-21T23:00:00Z"}


class TestRefreshCost:
    @pytest.fixture
    def cache_file(self, tmp_path, monkeypatch: pytest.MonkeyPatch):
        cache = tmp_path / "cost-cache.json"
        monkeypatch.setattr(statusline, "COST_CACHE_FILE", cache)
        monkeypatch.setattr(statusline, "COST_LOCK_FILE", tmp_path / "cost-cache.lock")
        monkeypatch.setattr(statusline.shutil, "which", lambda _: "/usr/bin/ccusage")
        monkeypatch.setattr(statusline, "_current_month", lambda: "2026-07")
        return cache

    def _refresh(self, monkeypatch: pytest.MonkeyPatch, data: dict) -> None:
        monkeypatch.setattr(statusline, "_run_ccusage", lambda _: data)
        statusline.refresh_cost(NOW)

    def test_missing_current_month_is_cached_as_fresh_absence(
        self, cache_file, monkeypatch: pytest.MonkeyPatch
    ) -> None:
        self._refresh(monkeypatch, {"monthly": [{"period": "2026-06", "totalCost": 100.0}]})
        cache = statusline.read_json_file(cache_file)
        assert cost_from_cache(cache, NOW, 600, "2026-07") == (None, True)

    def test_overwrites_a_cache_holding_a_previous_month_cost(
        self, cache_file, monkeypatch: pytest.MonkeyPatch
    ) -> None:
        cache_file.write_text(json.dumps({**CACHE, "costUsd": 100.0}))
        self._refresh(monkeypatch, {"monthly": [{"period": "2026-06", "totalCost": 100.0}]})
        cost, _ = cost_from_cache(statusline.read_json_file(cache_file), NOW, 600, "2026-07")
        assert cost is None

    def test_unreadable_monthly_keeps_the_cached_cost(
        self, cache_file, monkeypatch: pytest.MonkeyPatch
    ) -> None:
        saved = json.dumps(CACHE)
        cache_file.write_text(saved)
        self._refresh(monkeypatch, {"monthly": None})
        assert cache_file.read_text() == saved


def test_command_stdout_has_no_cost_when_ccusage_lacks_current_month(tmp_path) -> None:
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir()
    ccusage = bin_dir / "ccusage"
    ccusage.write_text(
        '#!/bin/sh\necho \'{"monthly": [{"period": "2000-01", "totalCost": 100.0}]}\'\n'
    )
    ccusage.chmod(0o755)
    env = {
        **os.environ,
        "CLAUDE_CONFIG_DIR": str(tmp_path),
        "PATH": f"{bin_dir}{os.pathsep}{os.environ['PATH']}",
    }
    script = statusline.__file__

    subprocess.run([sys.executable, script, "--refresh-cost"], env=env, check=True)
    cache = json.loads((tmp_path / "runcat-cost-cache.json").read_text())
    assert cache["costUsd"] is None

    result = subprocess.run(
        [sys.executable, script],
        input=json.dumps(FULL_PAYLOAD),
        env=env,
        capture_output=True,
        text=True,
        check=True,
    )
    # FULL_PAYLOAD's reset times are in the past at run time, so no remaining time is shown.
    assert result.stdout == (
        "\x1b[36mOpus 4.8\x1b[0m | \x1b[90mCtx: 34%\x1b[0m | 5h: 42% | 7d: 61%\n"
    )
