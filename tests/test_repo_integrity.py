"""Repository integrity tests.

setup/update スクリプトと Claude Code の設定が参照するパスが実在すること、
mise と codex の設定テンプレートの不変条件、JSON が parse できることを確かめる。
"""

import json
import re
import subprocess
import sys
import tomllib
from collections.abc import Iterator
from pathlib import Path

import pytest

_REPO_ROOT = Path(__file__).resolve().parents[1]


def _git_ls_files(*patterns: str) -> list[str]:
    """Return tracked files matching the given git pathspec patterns."""
    result = subprocess.run(
        ["git", "ls-files", *patterns],
        capture_output=True,
        text=True,
        cwd=_REPO_ROOT,
        check=True,
    )
    return [line for line in result.stdout.splitlines() if line]


_SCRIPT_RE = re.compile(r"""\$SCRIPT_DIR/([a-zA-Z0-9_./-]+)""")
_CONFIG_RE = re.compile(r"""\$CONFIG_PATH/([a-zA-Z0-9_./-]+)""")


def _extract_path_references(script_path: Path) -> list[tuple[str, str]]:
    """Extract ``$SCRIPT_DIR/...`` and ``$CONFIG_PATH/...`` references.

    Returns a list of ``(variable, relative_path)`` tuples where *variable*
    is ``SCRIPT_DIR`` or ``CONFIG_PATH`` and *relative_path* is the path
    portion after the slash.

    Lines that are shell comments (leading ``#`` after whitespace) are
    skipped.  References whose captured path contains a ``$`` character are
    also skipped (they reference other shell variables and cannot be resolved
    statically).
    """
    references: list[tuple[str, str]] = []
    for line in script_path.read_text().splitlines():
        stripped = line.lstrip()
        if stripped.startswith("#"):
            continue
        for match in _SCRIPT_RE.finditer(line):
            path = match.group(1)
            if "$" in path:
                continue
            references.append(("SCRIPT_DIR", path))
        for match in _CONFIG_RE.finditer(line):
            path = match.group(1)
            if "$" in path:
                continue
            references.append(("CONFIG_PATH", path))
    return references


def _resolve_ref(variable: str, relative_path: str) -> Path:
    """Resolve a ``$SCRIPT_DIR`` or ``$CONFIG_PATH`` reference to an absolute path."""
    if variable == "SCRIPT_DIR":
        return _REPO_ROOT / relative_path
    # CONFIG_PATH is always $SCRIPT_DIR/.config
    return _REPO_ROOT / ".config" / relative_path


def _collect_script_refs() -> list[tuple[str, str, str]]:
    """Collect all path references across setup/update scripts.

    Returns tuples of ``(script_name, variable, relative_path)``.
    """
    scripts = _git_ls_files("setup_*.sh", "update_*.sh")
    refs: list[tuple[str, str, str]] = []
    for script in scripts:
        for variable, rel_path in _extract_path_references(_REPO_ROOT / script):
            refs.append((script, variable, rel_path))
    return refs


_SCRIPT_REFS = _collect_script_refs()


@pytest.mark.parametrize(
    "script, variable, relative_path",
    _SCRIPT_REFS,
    ids=[f"{s}::{v}/{p}" for s, v, p in _SCRIPT_REFS],
)
def test_setup_script_references_exist(script: str, variable: str, relative_path: str) -> None:
    """Every ``$SCRIPT_DIR/...`` and ``$CONFIG_PATH/...`` reference resolves to an existing path."""
    resolved = _resolve_ref(variable, relative_path)
    assert resolved.exists(), (
        f"{script} references {variable}/{relative_path} "
        f"which resolves to {resolved} but it does not exist"
    )


_MISE_DIR = _REPO_ROOT / ".config" / "mise"


@pytest.mark.parametrize("platform_file", ["config-mac.toml", "config-linux.toml"])
def test_mise_platform_config_does_not_repeat_common_tools(platform_file: str) -> None:
    """A tool in the platform file would silently replace the common entry, options included."""
    common = tomllib.loads((_MISE_DIR / "config-common.toml").read_text())["tools"]
    platform = tomllib.loads((_MISE_DIR / platform_file).read_text()).get("tools", {})
    assert set(common) & set(platform) == set()


def _leaf_values(node: object) -> Iterator[object]:
    if isinstance(node, dict):
        for value in node.values():
            yield from _leaf_values(value)
    elif isinstance(node, list):
        for item in node:
            yield from _leaf_values(item)
    else:
        yield node


def test_codex_template_has_no_deny_and_no_model() -> None:
    """Any deny keeps approved escalation inside the sandbox; the model is left to Codex."""
    config = tomllib.loads((_REPO_ROOT / ".config/codex/config.toml").read_text())
    assert "model" not in config
    assert "deny" not in _leaf_values(config.get("permissions", {}))


def test_codex_template_has_no_qmd_mcp_server() -> None:
    """The qmd MCP server is registered by setup's add_codex_mcp, the single source of truth."""
    config = tomllib.loads((_REPO_ROOT / ".config/codex/config.toml").read_text())
    assert "qmd" not in config.get("mcp_servers", {})


_JSON_FILES = _git_ls_files("*.json")


@pytest.mark.parametrize(
    "json_file",
    _JSON_FILES,
    ids=[str(Path(p).name) for p in _JSON_FILES],
)
def test_json_files_parse(json_file: str) -> None:
    """Every tracked ``*.json`` file is valid JSON."""
    path = _REPO_ROOT / json_file
    json.loads(path.read_text(encoding="utf-8"))


# setup_*.sh が張る link を通して、settings.json の $HOME 配下のパスをリポジトリのパスに読み替える
_HOME_LINKS = {
    "$HOME/.config/agents/": ".config/agents/",
    "$HOME/.claude/statusline.py": ".config/claude/statusline.py",
}
_HOME_PATH_RE = re.compile(r"""\$HOME/[a-zA-Z0-9_./-]+""")
_PLUGIN_DIR = ".config/claude/marketplace/plugins/dotfiles-hooks"
_PLUGIN_PATH_RE = re.compile(r"""\$\{CLAUDE_PLUGIN_ROOT\}/([a-zA-Z0-9_./-]+)""")


def _settings_commands(settings: dict) -> list[str]:
    commands = [
        hook["command"]
        for groups in settings.get("hooks", {}).values()
        for group in groups
        for hook in group.get("hooks", [])
        if "command" in hook
    ]
    if "command" in settings.get("statusLine", {}):
        commands.append(settings["statusLine"]["command"])
    return commands


def _all_commands() -> list[str]:
    commands = []
    for path in [".config/claude/settings.json", f"{_PLUGIN_DIR}/hooks/hooks.json"]:
        settings = json.loads((_REPO_ROOT / path).read_text(encoding="utf-8"))
        commands += _settings_commands(settings)
    return commands


def _settings_script_references() -> list[str]:
    return [match for command in _all_commands() for match in _HOME_PATH_RE.findall(command)]


def _plugin_script_references() -> list[str]:
    return [match for command in _all_commands() for match in _PLUGIN_PATH_RE.findall(command)]


_ASSIGN_RE = re.compile(r"([A-Za-z_][A-Za-z0-9_]*)=(.*)", re.DOTALL)
_VAR_RE = re.compile(r"\$(?:\{([A-Za-z_][A-Za-z0-9_]*)\}|([A-Za-z_][A-Za-z0-9_]*))")
_WORD_RE = re.compile(r"""'([^']*)'|"([^"]*)"|([^\s'"]+)""")
# 実行時に決まる値は、比較のために記号のまま残す
_RUNTIME_VARS = {"SCRIPT_DIR": "$SCRIPT_DIR", "HOME": "$HOME"}


def _expand(text: str, variables: dict[str, str]) -> str:
    return _VAR_RE.sub(lambda m: variables.get(m[1] or m[2], m[0]), text)


def _bash_words(text: str, variables: dict[str, str]) -> list[str]:
    """引用符を外し、単一引用符の外だけ変数を展開して、bash が渡す引数に近い形にする。"""
    words = []
    for match in re.finditer(r"""(?:'[^']*'|"[^"]*"|[^\s'"]+)+""", text):
        parts = []
        for single, double, bare in _WORD_RE.findall(match[0]):
            # 単一引用符の中の $ は展開されないので、展開後の $HOME などと一致させない
            parts.append(single.replace("$", "\\$") + _expand(double + bare, variables))
        words.append("".join(parts))
    return words


def _symlink_pairs(content: str) -> set[tuple[str, str]]:
    """``create_symlink`` に渡るリンク元とリンク先の組を、変数を展開して返す。

    代入と呼び出しをソースの順に読み、呼び出しの時点で代入済みの変数だけを展開する。
    """
    variables = dict(_RUNTIME_VARS)
    pairs = set()
    for line in content.replace("\\\n", " ").splitlines():
        words = _bash_words(line, variables)
        comment = next((i for i, word in enumerate(words) if word.startswith("#")), len(words))
        words = words[:comment]
        if words and words[0] == "readonly":
            assignment = _ASSIGN_RE.fullmatch(words[1]) if len(words) == 2 else None
        else:
            assignment = _ASSIGN_RE.fullmatch(words[0]) if len(words) == 1 else None
        if assignment and assignment[1] not in _RUNTIME_VARS:
            variables[assignment[1]] = assignment[2]
        elif len(words) == 3 and words[0] == "create_symlink":
            pairs.add((words[1], words[2]))
    return pairs


@pytest.mark.parametrize(
    "line",
    [
        'create_symlink "$SCRIPT_DIR/.config/claude/statusline.py" "$HOME/.claude/statusline.py"',
        'create_symlink "$CONFIG_PATH/claude/statusline.py" "${HOME}/.claude/statusline.py"',
    ],
)
def test_symlink_pairs_expands_variables(line: str) -> None:
    """同じリンクを作る指定は、変数の書き方によらず同じ組に解決する。"""
    content = f"readonly CONFIG_PATH=$SCRIPT_DIR/.config\n  {line}\n"
    assert _symlink_pairs(content) == {
        ("$SCRIPT_DIR/.config/claude/statusline.py", "$HOME/.claude/statusline.py")
    }


def test_symlink_pairs_keeps_single_quoted_variables_literal() -> None:
    """単一引用符の中の変数は bash が展開しないので、展開したパスと一致させない。"""
    content = "create_symlink \"$SCRIPT_DIR/a\" '$HOME/a'\n"
    assert ("$SCRIPT_DIR/a", "$HOME/a") not in _symlink_pairs(content)


def test_symlink_pairs_ignores_variables_assigned_after_the_call() -> None:
    """呼び出しの後で代入した変数は、set -u の bash では未定義で止まるので展開しない。"""
    content = (
        'create_symlink "$SCRIPT_DIR/a" "$CLAUDE_DIR/a"\nreadonly CLAUDE_DIR="$HOME/.claude"\n'
    )
    assert ("$SCRIPT_DIR/a", "$HOME/.claude/a") not in _symlink_pairs(content)


def test_symlink_pairs_ignores_trailing_comments() -> None:
    """行末のコメントは bash が渡す引数に含まれないので、代入にも呼び出しにも影響させない。"""
    content = (
        'readonly CLAUDE_DIR="$HOME/.claude" # Claude Code の設定\n'
        'create_symlink "$SCRIPT_DIR/a" "$CLAUDE_DIR/a" # statusline\n'
    )
    assert _symlink_pairs(content) == {("$SCRIPT_DIR/a", "$HOME/.claude/a")}


def test_symlink_pairs_expands_lowercase_variables() -> None:
    """bash は小文字の変数名も同じに展開するので、名前の大小で組を変えない。"""
    content = (
        'readonly claude_dir="$HOME/.claude"\ncreate_symlink "$SCRIPT_DIR/a" "$claude_dir/a"\n'
    )
    assert _symlink_pairs(content) == {("$SCRIPT_DIR/a", "$HOME/.claude/a")}


def test_symlink_pairs_joins_line_continuations() -> None:
    """行末のバックスラッシュで折り返しても、bash が渡す引数の組は変わらない。"""
    content = 'create_symlink "$SCRIPT_DIR/a" \\\n  "$HOME/a"\n'
    assert _symlink_pairs(content) == {("$SCRIPT_DIR/a", "$HOME/a")}


def test_symlink_pairs_ignores_readonly_create_symlink() -> None:
    """readonly を付けた行は bash がパスを無効な識別子として止まり、リンクを作らない。"""
    content = 'readonly create_symlink "$SCRIPT_DIR/a" "$HOME/a"\n'
    assert _symlink_pairs(content) == set()


@pytest.mark.parametrize("script", ["setup_mac.sh", "setup_aarch64.sh"])
@pytest.mark.parametrize("home_prefix, repo_prefix", list(_HOME_LINKS.items()))
def test_setup_creates_home_links(script: str, home_prefix: str, repo_prefix: str) -> None:
    """The setup scripts that install Claude Code create every link in ``_HOME_LINKS``."""
    content = (_REPO_ROOT / script).read_text(encoding="utf-8")
    expected = (f"$SCRIPT_DIR/{repo_prefix.rstrip('/')}", home_prefix.rstrip("/"))
    assert expected in _symlink_pairs(content), (
        f"{script} does not link {repo_prefix} to {home_prefix}"
    )


@pytest.mark.parametrize("home_path", _settings_script_references())
def test_settings_command_references_exist(home_path: str) -> None:
    """Every ``$HOME/...`` script in settings.json or the plugin hooks maps to a tracked path."""
    for prefix, repo_prefix in _HOME_LINKS.items():
        if home_path.startswith(prefix):
            repo_path = repo_prefix + home_path[len(prefix) :]
            assert _git_ls_files(repo_path) == [repo_path], (
                f"{home_path} -> {repo_path} is not tracked"
            )
            return
    pytest.fail(f"{home_path} is not under a path that setup_*.sh links into the repository")


@pytest.mark.parametrize("plugin_path", _plugin_script_references())
def test_plugin_command_references_exist(plugin_path: str) -> None:
    """Every ``${CLAUDE_PLUGIN_ROOT}/...`` script in the plugin hooks is tracked in the plugin."""
    repo_path = f"{_PLUGIN_DIR}/{plugin_path}"
    assert _git_ls_files(repo_path) == [repo_path], f"{repo_path} is not tracked"


def test_git_ls_files_raises_when_git_fails(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """git の失敗は空の一覧ではなく例外にし、パラメータ化したテストが skip されないようにする。"""
    monkeypatch.setattr(sys.modules[__name__], "_REPO_ROOT", tmp_path)
    monkeypatch.setenv("GIT_CEILING_DIRECTORIES", str(tmp_path.parent))
    # git の hook 経由で動くと、これらが tmp_path ではなくこのリポジトリを指す
    for name in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE"):
        monkeypatch.delenv(name, raising=False)
    with pytest.raises(subprocess.CalledProcessError):
        _git_ls_files("*.toml")
