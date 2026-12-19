"""Pytest configuration: gh-ops のスクリプトと statusline.py を import できるようにする。"""

import importlib.util
import sys
import types
from pathlib import Path

_PROJECT_ROOT = Path(__file__).resolve().parent


def _load_module(name: str, file_path: Path) -> None:
    """Load a Python file as a module, bypassing dotted-directory import issues."""
    if name in sys.modules:
        return
    spec = importlib.util.spec_from_file_location(name, file_path)
    if spec is None or spec.loader is None:
        msg = f"Cannot load {file_path}"
        raise ImportError(msg)
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)


_gh_ops = types.ModuleType("gh_ops")
sys.modules.setdefault("gh_ops", _gh_ops)

_GH_OPS_SCRIPTS = _PROJECT_ROOT / ".config" / "agents" / "skills" / "gh-ops" / "scripts"
for _name in ("create_review", "append_review", "reply_review"):
    _load_module(f"gh_ops.{_name}", _GH_OPS_SCRIPTS / f"{_name}.py")
    setattr(_gh_ops, _name, sys.modules[f"gh_ops.{_name}"])

_load_module(
    "config.claude.statusline",
    _PROJECT_ROOT / ".config" / "claude" / "statusline.py",
)
