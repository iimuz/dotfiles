"""Integration test of the ccusage runner against a stub executable."""

from pathlib import Path

import pytest
from config.claude.statusline import _run_ccusage

OFFLINE_JSON = '{"monthly": [{"period": "2026-07", "totalCost": 100.0}]}'
ONLINE_JSON = '{"monthly": [{"period": "2026-07", "totalCost": 200.5}]}'


def _stub_ccusage(tmp_path: Path, offline: str, online: str) -> str:
    exe = tmp_path / "ccusage"
    exe.write_text(
        f'#!/bin/sh\ncase " $* " in\n  *" --offline "*) {offline} ;;\n  *) {online} ;;\nesac\n'
    )
    exe.chmod(0o755)
    return str(exe)


@pytest.mark.parametrize(
    "offline",
    [
        pytest.param("echo '{\"monthly\": []}'; exit 1", id="offline-fails"),
        pytest.param("echo 'not json'", id="offline-prints-unparseable-json"),
    ],
)
def test_falls_back_to_the_online_run(tmp_path: Path, offline: str) -> None:
    exe = _stub_ccusage(tmp_path, offline, f"echo '{ONLINE_JSON}'")
    assert _run_ccusage(exe) == {"monthly": [{"period": "2026-07", "totalCost": 200.5}]}


def test_uses_the_offline_run_when_the_online_run_fails(tmp_path: Path) -> None:
    exe = _stub_ccusage(tmp_path, f"echo '{OFFLINE_JSON}'", "exit 1")
    assert _run_ccusage(exe) == {"monthly": [{"period": "2026-07", "totalCost": 100.0}]}
