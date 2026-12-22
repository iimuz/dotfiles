"""bats のテストに、失敗を見逃す `[ a ] && [ b ]` の形の assert が無いことを確かめる。

bash の errexit は `&&` の並びの最後のコマンド以外の失敗を無視するので、bats が `set -e` で動かす
テストの中では、最後の行でない `[ a ] && [ b ]` は a が偽でも落ちない。
https://www.gnu.org/software/bash/manual/html_node/The-Set-Builtin.html
"""

import re
from pathlib import Path

_REPO_ROOT = Path(__file__).resolve().parents[2]

_TEST_CHAIN = re.compile(r"^\s*\[\[?\s.*\]\]?\s*&&\s*\[\[?\s")
_FAILS_EXPLICITLY = re.compile(r"\|\|\s*false\s*$")


def _shell_code(line: str) -> str:
    code: list[str] = []
    nesting: list[str] = []
    escaped = False
    after_dollar = False
    for char in line:
        context = nesting[-1] if nesting else ""
        was_nested = bool(nesting)
        is_escape = escaped
        if escaped:
            escaped = False
        elif char == "\\" and context != "'":
            escaped = is_escape = True
        elif context == "'":
            if char == "'":
                nesting.pop()
        elif char == "(" and after_dollar:
            nesting.append("(")
        elif context == '"':
            if char == '"':
                nesting.pop()
        elif char in "'\"":
            nesting.append(char)
        elif context == "(" and char == "(":
            nesting.append("(")
        elif context == "(" and char == ")":
            nesting.pop()
        elif not context and char == "#" and (not code or code[-1].isspace()):
            break
        after_dollar = char == "$" and not is_escape
        on_top_level = not was_nested or not nesting
        code.append(char if on_top_level and not is_escape else "_")
    return "".join(code)


def _is_unchecked_test_chain(command: str) -> bool:
    return bool(_TEST_CHAIN.match(command)) and not _FAILS_EXPLICITLY.search(command)


def _unchecked_test_chains(text: str) -> list[str]:
    return [
        line
        for line in text.splitlines()
        if any(_is_unchecked_test_chain(command) for command in _shell_code(line).split(";"))
    ]


def test_bats_files_have_no_unchecked_test_chains() -> None:
    bats_files = sorted((_REPO_ROOT / "tests").rglob("*.bats"))
    assert bats_files
    found = [
        f"{path.relative_to(_REPO_ROOT)}: {line.strip()}"
        for path in bats_files
        for line in _unchecked_test_chains(path.read_text())
    ]
    assert found == [], "split each into one assertion per line, or end it with `|| false`"


def test_unchecked_test_chains_are_detected() -> None:
    text = "\n".join(
        [
            '  [ -d "$d" ] && [ ! -L "$d" ]',
            '  [[ "$a" == x ]] && [[ "$b" == y ]]',
            '  [ -d "$d" ] && [ ! -L "$d" ] || false',
            '  if [ "$1" = mcp ] && [ "$2" = get ]; then',
            '[ "$2" = "$STUB_BOT_DIR" ] && echo bot',
            '  [[ "$a" == x && "$b" == y ]]',
            "  [ 1 -eq 2 ] && [ 2 -eq 2 ] # TODO: add || false",
            '  [ -d "$d" ] && [ ! -L "$d" ] || false # stops on either',
            """  [ "$line" = 'source file # comment' ] && [ -f "$target" ] || false""",
            '  [[ "$output" == *"] && [ "* ]]',
            '  [ "$a" = \'x\' ] && [ "$b" = "# y" ]',
            '  [ "$(grep -cF " # " "$file")" -eq 2 ] && [ -f "$target" ]',
            '  [ "$(echo ")")" = x ] && [ -f "$target" ] || false',
            '  [[ "$output" == *"\\$("* ]] && [ -f "$target" ]',
            '  [ -f "$cfg" ] && [ -r "$cfg" ]; [ -d "$home" ] || false',
        ]
    )
    assert _unchecked_test_chains(text) == [
        '  [ -d "$d" ] && [ ! -L "$d" ]',
        '  [[ "$a" == x ]] && [[ "$b" == y ]]',
        "  [ 1 -eq 2 ] && [ 2 -eq 2 ] # TODO: add || false",
        '  [ "$a" = \'x\' ] && [ "$b" = "# y" ]',
        '  [ "$(grep -cF " # " "$file")" -eq 2 ] && [ -f "$target" ]',
        '  [[ "$output" == *"\\$("* ]] && [ -f "$target" ]',
        '  [ -f "$cfg" ] && [ -r "$cfg" ]; [ -d "$home" ] || false',
    ]
