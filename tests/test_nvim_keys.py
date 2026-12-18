"""nvim の設定を確かめる。"""

import re
import shutil
import subprocess
from collections import defaultdict
from pathlib import Path

import pytest

NVIM = Path(__file__).resolve().parent.parent / ".config" / "nvim"
# lhs は <Leader> の部分だけ大小文字を区別しない (後続のキーは区別する)
KEY = re.compile(r'"(?i:<leader>)([^"]+)"')


def leader_keys(text: str) -> list[str]:
    keys = []
    for line in text.splitlines():
        if line.lstrip().startswith("--"):
            continue
        keys.extend(f"<Leader>{rest}" for rest in KEY.findall(line))
    return keys


def test_leader_keys_ignore_leader_case() -> None:
    assert leader_keys('"<leader>wp", "<LEADER>wp", "<Leader>wp", "<Leader>wP"') == [
        "<Leader>wp",
        "<Leader>wp",
        "<Leader>wp",
        "<Leader>wP",
    ]


def test_leader_keys_are_unique() -> None:
    seen: dict[str, list[str]] = defaultdict(list)
    for path in sorted(NVIM.glob("lua/**/*.lua")):
        for key in leader_keys(path.read_text()):
            seen[key].append(str(path.relative_to(NVIM)))
    # 同じファイル内の重複は、モードだけが違う割り当てなので許す
    dup = {k: v for k, v in seen.items() if len(set(v)) > 1}
    assert not dup, dup


@pytest.mark.skipif(shutil.which("nvim") is None, reason="nvim is not installed")
def test_ideographic_space_highlight_without_colorscheme() -> None:
    result = subprocess.run(
        [
            "nvim",
            "--headless",
            "--clean",
            "-c",
            f"luafile {NVIM / 'lua' / 'base.lua'}",
            "-c",
            'lua io.stdout:write(vim.fn.synIDattr(vim.fn.hlID("IdeographicSpace"), "bg#", "gui"))',
            "-c",
            "qa!",
        ],
        capture_output=True,
        text=True,
        timeout=30,
        check=True,
    )
    assert result.stdout.strip() != ""
