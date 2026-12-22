"""nvim の <Leader> キーの割り当てが、ファイルをまたいで重ならないことを確かめる。"""

import re
from collections import defaultdict
from pathlib import Path

import pytest

NVIM = Path(__file__).resolve().parents[2] / ".config" / "nvim"
# lhs は <Leader> の部分だけ大小文字を区別しない (ほかのキーは区別する)
KEY = re.compile(r'"(?i:<leader>)([^"]+)"')
LEADER = re.compile(r"(?i)<leader>")
CONCATENATED_KEY = re.compile(r'\.\.\s*"(?i:<leader>)|"(?i:<leader>)[^"]+"\s*\.\.')


def leader_keys(files: dict[str, str]) -> dict[str, set[str]]:
    seen: dict[str, set[str]] = defaultdict(set)
    for name, text in files.items():
        for line in text.splitlines():
            if line.lstrip().startswith("--"):
                continue
            if CONCATENATED_KEY.search(line) or LEADER.search(KEY.sub("", line)):
                raise ValueError(f"{name}: cannot read a <Leader> mapping: {line.strip()}")
            for rest in KEY.findall(line):
                seen["<Leader>" + LEADER.sub("<Leader>", rest)].add(name)
    return seen


def collisions(files: dict[str, str]) -> dict[str, list[str]]:
    # 同じファイル内の重複は、モードだけが違う割り当てなので許す
    return {k: sorted(v) for k, v in leader_keys(files).items() if len(v) > 1}


def test_collisions_match_leader_in_any_case() -> None:
    files = {
        "a.lua": '{ "<leader>wp", desc = "a" }',
        "b.lua": 'vim.keymap.set("n", "<LEADER>wp", f)',
        "c.lua": '{ "<Leader>wP", desc = "c" }',
    }
    assert collisions(files) == {"<Leader>wp": ["a.lua", "b.lua"]}


@pytest.mark.parametrize(
    "line",
    [
        "vim.keymap.set('n', '<leader>wp', f)",
        "vim.keymap.set('n', [[<Leader>wp]], f)",
        "{ \"<leader>wa\" }, { '<leader>wp' }",
        "{ \"<leader><leader>\" }, { '<leader>wp' }",
        '{ "<leader>w" .. "p" }',
        '{ prefix .. "<leader>wp" }',
    ],
)
def test_collisions_rejects_leader_it_cannot_read(line: str) -> None:
    with pytest.raises(ValueError, match=r"^b\.lua:"):
        collisions({"a.lua": '{ "<leader>wp" }', "b.lua": line})


def test_collisions_reads_double_leader() -> None:
    files = {"a.lua": '{ "<leader><leader>" }', "b.lua": '{ "<LEADER><Leader>" }'}
    assert collisions(files) == {"<Leader><Leader>": ["a.lua", "b.lua"]}


def test_leader_keys_are_unique() -> None:
    files = {
        str(path.relative_to(NVIM)): path.read_text() for path in sorted(NVIM.glob("lua/**/*.lua"))
    }
    assert leader_keys(files), f"no <Leader> mappings under {NVIM / 'lua'}"
    assert collisions(files) == {}
