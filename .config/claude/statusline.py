#!/usr/bin/env python3
"""Claude Code statusLine command: renders the terminal status line (RunCat Neo metrics on macOS).

Invoked by Claude Code as its ``statusLine.command``. On each turn it:

1. reads the statusLine JSON payload from stdin,
2. on macOS, writes a RunCat Neo custom-metrics snapshot to
   ``~/.claude/runcat-usage.json`` (5h / 7d rate-limit usage and the
   current-month API-cost estimate),
3. renders the terminal status line itself and prints it to stdout.

The monthly cost comes from ``ccusage`` and is refreshed lazily in a detached
background process (TTL-cached) so the status line never blocks.

Register the output file in RunCat Neo via
Settings -> Metrics -> Custom Metrics -> Add Custom Metrics Source
and choose ``~/.claude/runcat-usage.json`` (macOS only).

Usage:
    (no args)        statusLine path (default)
    --refresh-cost   recompute the monthly-cost cache, then exit
"""

from __future__ import annotations

import contextlib
import json
import os
import shutil
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

TITLE = "Claude Code"
SYMBOL = "staroflife"
COST_TTL_SECONDS = 600
CCUSAGE_TIMEOUT_SECONDS = 120
# _run_ccusage may run ccusage twice (offline, then online); a lock that expires sooner lets a
# second refresh start while the first is still running.
LOCK_MAX_AGE_SECONDS = CCUSAGE_TIMEOUT_SECONDS * 2 + 60
# Older versions saved the previous month's cost under the current month; a cache without this
# version is ignored so such a cost is never shown.
COST_CACHE_VERSION = 2

ANSI_CYAN = "\x1b[36m"
ANSI_BRIGHT_BLACK = "\x1b[90m"
ANSI_RESET = "\x1b[0m"

CLAUDE_DIR = Path(os.environ.get("CLAUDE_CONFIG_DIR") or (Path.home() / ".claude"))
OUT_FILE = CLAUDE_DIR / "runcat-usage.json"
COST_CACHE_FILE = CLAUDE_DIR / "runcat-cost-cache.json"
COST_LOCK_FILE = CLAUDE_DIR / "runcat-cost-cache.lock"


# --- pure logic ----------------------------------------------------------- #


def _as_float(value: object) -> float | None:
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        return float(value)
    return None


def _clamp01(value: float) -> float:
    return max(0.0, min(1.0, value))


def _window(payload: dict, key: str) -> tuple[float | None, float | None]:
    """Return (used_percentage, resets_at) of a rate-limit window; None for each absent value."""
    limits = payload.get("rate_limits")
    window = limits.get(key) if isinstance(limits, dict) else None
    if not isinstance(window, dict):
        return None, None
    return _as_float(window.get("used_percentage")), _as_float(window.get("resets_at"))


def _metric_row(title: str, pct: float, suffix: str | None = None) -> dict:
    formatted = f"{pct:.1f}%"
    if suffix:
        formatted = f"{formatted} ({suffix})"
    return {
        "title": title,
        "formattedValue": formatted,
        "normalizedValue": round(_clamp01(pct / 100.0), 4),
    }


def format_reset_delta(seconds: float) -> str | None:
    """Format a positive remaining-seconds value as 34m / 1h23m / 2d4h."""
    total = int(seconds)
    if total <= 0:
        return None
    days, rem = divmod(total, 86400)
    hours, rem = divmod(rem, 3600)
    minutes = rem // 60
    if days > 0:
        return f"{days}d{hours}h"
    if hours > 0:
        return f"{hours}h{minutes}m"
    return f"{minutes}m"


def format_reset_datetime(resets_at: float) -> str | None:
    """Format an epoch-seconds reset time as ``MM/DD HH:MM`` in local time."""
    try:
        dt = datetime.fromtimestamp(resets_at, tz=timezone.utc).astimezone()
    except (OverflowError, OSError, ValueError):
        return None
    return dt.strftime("%m/%d %H:%M")


def _rate_limit_segment(
    label: str, pct: float | None, resets_at: float | None, now: float
) -> str | None:
    if pct is None:
        return None
    text = f"{label}: {round(pct)}%"
    delta = format_reset_delta(resets_at - now) if resets_at is not None else None
    return f"{text} ({delta})" if delta else text


def _context_segment(payload: dict) -> str | None:
    context = payload.get("context_window")
    if not isinstance(context, dict):
        return None
    tokens = _as_float(context.get("total_input_tokens"))
    pct = _as_float(context.get("used_percentage"))
    tokens_text = f"{round(tokens / 1000)}k" if tokens is not None and tokens > 0 else None
    pct_text = f"{round(pct)}%" if pct is not None else None
    text = f"{tokens_text} ({pct_text})" if tokens_text and pct_text else tokens_text or pct_text
    return f"{ANSI_BRIGHT_BLACK}Ctx: {text}{ANSI_RESET}" if text else None


def build_statusline(payload: dict, now: float) -> str:
    """Render the terminal status line from the statusLine stdin payload."""
    segments = []
    model = payload.get("model")
    name = model.get("display_name") if isinstance(model, dict) else None
    if isinstance(name, str) and name:
        segments.append(f"{ANSI_CYAN}{name}{ANSI_RESET}")
    context_segment = _context_segment(payload)
    if context_segment:
        segments.append(context_segment)
    for label, key in (("5h", "five_hour"), ("7d", "seven_day")):
        pct, resets_at = _window(payload, key)
        segment = _rate_limit_segment(label, pct, resets_at, now)
        if segment:
            segments.append(segment)
    if not segments:
        return TITLE
    return " | ".join(segments)


def build_output(
    five: float | None,
    seven: float | None,
    cost: float | None,
    now: datetime,
    five_resets_at: object = None,
    seven_resets_at: object = None,
) -> dict:
    """Build the RunCat Neo custom-metrics dict from the usage signals."""
    metrics: list[dict] = []
    if five is not None:
        five_reset = _as_float(five_resets_at)
        suffix = (
            format_reset_delta(five_reset - now.timestamp()) if five_reset is not None else None
        )
        metrics.append(_metric_row("5h", five, suffix))
    if seven is not None:
        seven_reset = _as_float(seven_resets_at)
        suffix = format_reset_datetime(seven_reset) if seven_reset is not None else None
        metrics.append(_metric_row("7d", seven, suffix))
    if cost is not None:
        metrics.append({"title": "Cost", "formattedValue": f"${cost:.2f}"})

    if five is not None:
        bar = f"{five:.1f}%"
    elif seven is not None:
        bar = f"{seven:.1f}%"
    else:
        bar = ""

    return {
        "title": TITLE,
        "symbol": SYMBOL,
        "metricsBarValue": bar,
        "metrics": metrics,
        "lastUpdatedDate": now.strftime("%Y-%m-%dT%H:%M:%SZ"),
    }


def parse_month_cost(monthly: list, month: str) -> float | None:
    """Return totalCost for the ``YYYY-MM`` period; None when that month has no entry."""
    for entry in monthly:
        if isinstance(entry, dict) and entry.get("period") == month:
            return _as_float(entry.get("totalCost"))
    return None


def next_cost_cache(ccusage_data: object, month: str, now: datetime) -> dict | None:
    """Return the cost cache to save from a ccusage result; None keeps the saved cache."""
    if not isinstance(ccusage_data, dict) or not isinstance(ccusage_data.get("monthly"), list):
        return None
    # A month with no entry yet is cached as null so the TTL throttles reruns.
    return {
        "costUsd": parse_month_cost(ccusage_data["monthly"], month),
        "month": month,
        "version": COST_CACHE_VERSION,
        "updatedAt": now.strftime("%Y-%m-%dT%H:%M:%SZ"),
    }


def cost_from_cache(
    cache: object,
    now: datetime,
    ttl_seconds: int,
    month: str,
) -> tuple[float | None, bool]:
    """Return (cost, is_fresh) from a parsed cache dict; a cache for another month is absent."""
    if (
        not isinstance(cache, dict)
        or cache.get("version") != COST_CACHE_VERSION
        or cache.get("month") != month
    ):
        return None, False
    cost = _as_float(cache.get("costUsd"))
    updated_at = cache.get("updatedAt")
    if not isinstance(updated_at, str):
        return cost, False
    try:
        ts = datetime.strptime(updated_at, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
    except ValueError:
        return cost, False
    return cost, (now - ts).total_seconds() < ttl_seconds


def refresh_due(cache: object, lock_age_seconds: float | None, now: datetime, month: str) -> bool:
    """Return True when the cost cache is stale and no recent refresh holds the lock."""
    _, fresh = cost_from_cache(cache, now, COST_TTL_SECONDS, month)
    if fresh:
        return False
    return lock_age_seconds is None or lock_age_seconds >= LOCK_MAX_AGE_SECONDS


# --- I/O ------------------------------------------------------------------- #


def read_json_file(path: Path) -> object:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def atomic_write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f"{path.name}.tmp.{os.getpid()}")
    tmp.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    os.replace(tmp, path)


def parse_payload(raw: str) -> dict:
    try:
        payload = json.loads(raw)
    except (ValueError, TypeError):
        return {}
    return payload if isinstance(payload, dict) else {}


def _current_month() -> str:
    return time.strftime("%Y-%m", time.localtime())


def maybe_spawn_refresh(now: datetime) -> None:
    """Spawn a detached cost refresh when the cache is stale and none is running."""
    cache = read_json_file(COST_CACHE_FILE)
    try:
        lock_age_seconds = time.time() - COST_LOCK_FILE.stat().st_mtime
    except OSError:
        lock_age_seconds = None
    if not refresh_due(cache, lock_age_seconds, now, _current_month()):
        return
    try:
        COST_LOCK_FILE.parent.mkdir(parents=True, exist_ok=True)
        COST_LOCK_FILE.touch()
        subprocess.Popen(
            [sys.executable, os.path.realpath(__file__), "--refresh-cost"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    except OSError:
        pass


def _run_ccusage(exe: str) -> object:
    for args in (["monthly", "--json", "--offline"], ["monthly", "--json"]):
        try:
            result = subprocess.run(
                [exe, *args],
                capture_output=True,
                text=True,
                timeout=CCUSAGE_TIMEOUT_SECONDS,
                check=False,
            )
        except (OSError, subprocess.SubprocessError):
            continue
        if result.returncode == 0 and result.stdout.strip():
            try:
                return json.loads(result.stdout)
            except ValueError:
                continue
    return None


def refresh_cost(now: datetime) -> None:
    """Recompute the monthly-cost cache from ccusage (background entry point)."""
    try:
        exe = shutil.which("ccusage")
        if not exe:
            return
        cache = next_cost_cache(_run_ccusage(exe), _current_month(), now)
        if cache is not None:
            atomic_write_json(COST_CACHE_FILE, cache)
    finally:
        with contextlib.suppress(OSError):
            COST_LOCK_FILE.unlink()


def main(argv: list[str]) -> None:
    now = datetime.now(timezone.utc)
    if "--refresh-cost" in argv:
        refresh_cost(now)
        return
    try:
        raw = sys.stdin.read()
    except OSError:
        raw = ""
    payload = parse_payload(raw)
    if sys.platform == "darwin":
        with contextlib.suppress(Exception):
            five, five_resets_at = _window(payload, "five_hour")
            seven, seven_resets_at = _window(payload, "seven_day")
            maybe_spawn_refresh(now)
            cost, _ = cost_from_cache(
                read_json_file(COST_CACHE_FILE), now, COST_TTL_SECONDS, _current_month()
            )
            atomic_write_json(
                OUT_FILE,
                build_output(five, seven, cost, now, five_resets_at, seven_resets_at),
            )
    try:
        line = build_statusline(payload, time.time())
    except Exception:
        line = TITLE
    print(line)


if __name__ == "__main__":
    main(sys.argv[1:])
