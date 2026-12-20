"""Repository integrity tests.

setup/update スクリプトと Claude Code の設定が参照するパスが実在すること、
mise と codex の設定テンプレートの不変条件、TOML と JSON が parse できることを確かめる。
"""

import json
import re
import subprocess
import tomllib
from collections.abc import Iterator
from pathlib import Path

import pytest

_REPO_ROOT = Path(__file__).resolve().parents[2]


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


_SCRIPT_REF_RE = re.compile(
    r"""(?:(["'])|(?<!["']))\$\{?SCRIPT_DIR\}?/(?P<path>[a-zA-Z0-9_./-]+)(?(1)\1)(?=[\s;|&)]|$)"""
)
_NEAR_SCRIPT_REF_RE = re.compile(r"""SCRIPT_DIR[}"']*/""")


def _extract_path_references(script_path: Path) -> list[str]:
    """Extract the ``$SCRIPT_DIR/...`` and ``${SCRIPT_DIR}/...`` references.

    Returns the paths after the slash, relative to the repository root.

    Lines that are shell comments (leading ``#`` after whitespace) are skipped.
    A reference is read only when the shell word ends right after the path
    (the quote that opened it, if any, then whitespace, ``;``, ``|``, ``&``, ``)``, or end of line).
    Raises ``ValueError`` for a line with a ``SCRIPT_DIR/`` this function cannot read,
    such as ``"$SCRIPT_DIR"/x``, ``"$SCRIPT_DIR/dir/$name"``, or ``"$SCRIPT_DIR/dir/"*.toml``,
    so the check never skips one silently.
    """
    references: list[str] = []
    for line in script_path.read_text().splitlines():
        if line.lstrip().startswith("#"):
            continue
        if _NEAR_SCRIPT_REF_RE.search(_SCRIPT_REF_RE.sub("", line)):
            raise ValueError(
                f"{script_path.name}: cannot read a SCRIPT_DIR reference: {line.strip()}"
            )
        references += [m["path"] for m in _SCRIPT_REF_RE.finditer(line)]
    return references


def _collect_script_refs() -> list[tuple[str, str]]:
    """Collect all path references across setup/update scripts as ``(script, relative_path)``."""
    scripts = _git_ls_files("setup_*.sh", "update_*.sh")
    return [
        (script, rel_path)
        for script in scripts
        for rel_path in _extract_path_references(_REPO_ROOT / script)
    ]


_SCRIPT_REFS = _collect_script_refs()


@pytest.mark.parametrize(
    "script, relative_path",
    _SCRIPT_REFS,
    ids=[f"{s}::{p}" for s, p in _SCRIPT_REFS],
)
def test_setup_script_references_exist(script: str, relative_path: str) -> None:
    """Every ``$SCRIPT_DIR/...`` reference resolves to an existing path."""
    assert (_REPO_ROOT / relative_path).exists(), (
        f"{script} references SCRIPT_DIR/{relative_path} which does not exist"
    )


@pytest.mark.parametrize(
    "line",
    [
        'cp "${SCRIPT_DIR}/a" "$SCRIPT_DIR"/b',
        'cp "${SCRIPT_DIR}/a" "${SCRIPT_DIR}/.config/$name"',
        'cp "${SCRIPT_DIR}/a" "${SCRIPT_DIR}/.config/""$name"',
        'cp "${SCRIPT_DIR}/a" "${SCRIPT_DIR}/.config/"*.toml',
        'cp "${SCRIPT_DIR}/a" "$SCRIPT_DIR/.config;backup" dst',
        'cp "${SCRIPT_DIR}/a" "$SCRIPT_DIR/.config backup" dst',
    ],
)
def test_extract_path_references_rejects_unreadable_reference(tmp_path: Path, line: str) -> None:
    script = tmp_path / "setup_x.sh"
    script.write_text(f"{line}\n")
    with pytest.raises(ValueError, match=re.escape(line)):
        _extract_path_references(script)


_TOML_FILES = _git_ls_files("*.toml")


# taplo format --check は構文だけを見て、重複したキーのような tomllib が拒む誤りを通す
@pytest.mark.parametrize(
    "toml_file",
    _TOML_FILES,
    ids=[str(Path(p).name) for p in _TOML_FILES],
)
def test_toml_files_parse(toml_file: str) -> None:
    """Every tracked ``*.toml`` file is valid TOML."""
    path = _REPO_ROOT / toml_file
    with path.open("rb") as f:
        tomllib.load(f)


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


def test_codex_template_has_no_deny() -> None:
    """Any deny keeps approved escalation inside the sandbox."""
    config = tomllib.loads((_REPO_ROOT / ".config/codex/config.toml").read_text())
    assert "deny" not in _leaf_values(config.get("permissions", {}))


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


# setup スクリプトの $SCRIPT_DIR と $HOME で書いた呼び出しだけを読む。
# 別の変数や行継続で書くとこの検査が落ちるので、そのときは書き方をここに合わせるか検査を直す
_CREATE_SYMLINK_RE = re.compile(
    r"""^[ \t]*create_symlink[ \t]+"""
    r""""?\$\{?SCRIPT_DIR\}?/([^"\s]+)"?[ \t]+"?(\$\{?HOME\}?/[^"\s]+)"?""",
    re.MULTILINE,
)


def _symlink_pairs(content: str) -> set[tuple[str, str]]:
    """``create_symlink`` のリンク元 (リポジトリの相対パス) とリンク先の組を返す。"""
    return {
        (source, target.replace("${HOME}", "$HOME"))
        for source, target in _CREATE_SYMLINK_RE.findall(content)
    }


@pytest.mark.parametrize("script", ["setup_mac.sh", "setup_aarch64.sh"])
@pytest.mark.parametrize("home_prefix, repo_prefix", list(_HOME_LINKS.items()))
def test_setup_creates_home_links(script: str, home_prefix: str, repo_prefix: str) -> None:
    """The setup scripts that install Claude Code create every link in ``_HOME_LINKS``."""
    content = (_REPO_ROOT / script).read_text(encoding="utf-8")
    expected = (repo_prefix.rstrip("/"), home_prefix.rstrip("/"))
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
