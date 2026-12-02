"""Tests for the orca-board Stop hook."""

from __future__ import annotations

import io
import json
import os
import re
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path

import pytest
from config.agents.hooks.orca_board import (
    ORCA_WORKER_PROMPT_HEAD,
    Excerpt,
    _build_prompt,
    _codex_title,
    _compose_comment,
    _extract_claude,
    _extract_codex,
    _normalize,
    _read_records,
    _run_hook,
    _run_worker,
    _target_agent,
)

ob = sys.modules["config.agents.hooks.orca_board"]
SCRIPT = Path(__file__).resolve().parent.parent / ".config" / "agents" / "hooks" / "orca-board.py"
NOW = datetime(2026, 11, 27, 14, 5)


def human(text):
    return {"type": "user", "message": {"content": text}, "turnOrigin": "human"}


def system_user(text):
    # 通知、ローカルのコマンドの出力、compact の要約は turnOrigin を持たない
    return {"type": "user", "message": {"content": [{"type": "text", "text": text}]}}


def tool_result_user():
    return {"type": "user", "message": {"content": [{"type": "tool_result", "content": "x"}]}}


def assistant_text(text):
    return {"type": "assistant", "message": {"content": [{"type": "text", "text": text}]}}


def session_meta(**payload):
    return {
        "type": "session_meta",
        "payload": {"originator": "codex-tui", "source": "cli", **payload},
    }


def _item(turn_id, item):
    return {
        "type": "event_msg",
        "payload": {"type": "item_completed", "turn_id": turn_id, "item": item},
    }


def user_item(turn_id, *texts):
    content = [{"type": "text", "text": t} for t in texts]
    return _item(turn_id, {"type": "UserMessage", "content": content})


def agent_item(turn_id, phase, text):
    content = [{"type": "Text", "text": text}]
    return _item(turn_id, {"type": "AgentMessage", "phase": phase, "content": content})


def write_jsonl(path: Path, records) -> Path:
    path.write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in records))
    return path


def codex_transcript(tmp_path, requests=("依頼",), **meta):
    return write_jsonl(
        tmp_path / "codex.jsonl", [session_meta(**meta), *(user_item("t1", r) for r in requests)]
    )


def stop_input(path, **kw):
    return json.dumps({"session_id": "s1", "transcript_path": str(path), **kw})


@pytest.fixture
def env(tmp_path):
    return {
        "HOME": str(tmp_path),
        "XDG_STATE_HOME": str(tmp_path / "state"),
        "ORCA_WORKTREE_ID": "repo-1::/work/wt-a",
        "CLAUDE_CODE_ENTRYPOINT": "cli",
    }


@pytest.fixture
def claude_transcript(tmp_path):
    return write_jsonl(tmp_path / "claude.jsonl", [human("SECRET依頼"), assistant_text("返答")])


@pytest.fixture
def spawned(monkeypatch):
    jobs = []

    class FakePopen:
        def __init__(self, args, **_kw):
            assert args[-1] == "--worker"
            self.stdin = io.BytesIO()
            self.stdin.close = lambda: jobs.append(json.loads(self.stdin.getvalue()))

    monkeypatch.setattr(ob.subprocess, "Popen", FakePopen)
    return jobs


SEP = "\x1f"
MODEL_OUT = {"column": "in-review", "done": "設計書を作成", "waiting": "設計書の確認"}
ORCA_SH = """#!/bin/bash
[ "$1 $2" = "worktree set" ] && [ -f "$FAKE_DIR/orca.set.fail" ] && exit 1
printf '%s\\037' "$@" >> "$FAKE_DIR/calls.log"
echo >> "$FAKE_DIR/calls.log"
if [ "$1 $2" = "worktree show" ]; then
  [ -f "$FAKE_DIR/orca.show.sleep" ] && /bin/sleep "$(/bin/cat "$FAKE_DIR/orca.show.sleep")"
  [ -f "$FAKE_DIR/orca.show.fail" ] && exit 1
  echo '{"result": {"worktree": {"comment": "前の行"}}}'
fi
exit 0
"""
CLAUDE_SH = """#!/bin/bash
/bin/cat > "$FAKE_DIR/prompt.txt"
pwd > "$FAKE_DIR/model.cwd"
[ -f "$FAKE_DIR/claude.sleep" ] && /bin/sleep "$(/bin/cat "$FAKE_DIR/claude.sleep")"
[ -f "$FAKE_DIR/claude.fail" ] && exit 1
/bin/cat "$FAKE_DIR/claude.out"
"""
CODEX_SH = """#!/bin/bash
/bin/cat > "$FAKE_DIR/prompt.txt"
pwd > "$FAKE_DIR/model.cwd"
printf '%s\\n' "$@" > "$FAKE_DIR/codex-args.log"
while [ $# -gt 0 ]; do
  if [ "$1" = "-o" ]; then out="$2"; fi
  shift
done
/bin/cat "$FAKE_DIR/codex.out" > "$out"
"""


@pytest.fixture
def fake_bin(tmp_path, monkeypatch, request):
    orca_name = getattr(request, "param", "orca")
    fake = tmp_path / "fake"
    bin_dir = fake / "bin"
    bin_dir.mkdir(parents=True)
    for name, body in [("claude", CLAUDE_SH), ("codex", CODEX_SH), (orca_name, ORCA_SH)]:
        (bin_dir / name).write_text(body)
        (bin_dir / name).chmod(0o755)
    (fake / "claude.out").write_text(
        json.dumps({"is_error": False, "structured_output": MODEL_OUT})
    )
    (fake / "codex.out").write_text(json.dumps(MODEL_OUT))
    monkeypatch.setenv("FAKE_DIR", str(fake))
    monkeypatch.setenv("PATH", str(bin_dir))
    return fake


def board_writes(fake):
    log = fake / "calls.log"
    calls = (
        [line.rstrip(SEP).split(SEP) for line in log.read_text().splitlines()]
        if log.exists()
        else []
    )
    return [c for c in calls if c[:2] == ["worktree", "set"]]


def job(transcript, agent="claude", **kw):
    return json.dumps(
        {
            "agent": agent,
            "worktree_id": "repo-1::/work/wt-a",
            "transcript_path": str(transcript),
            "length": transcript.stat().st_size,
            "session_id": "s1",
            "turn_id": kw.get("turn_id", ""),
            "stop_ns": kw.get("stop_ns", 1),
            "last_assistant_message": "最新の返答",
        }
    )


def model_cwd_was_temporary(fake):
    cwd = Path((fake / "model.cwd").read_text().strip())
    return cwd != Path.cwd() and not cwd.exists()


class TestReadRecords:
    def test_stops_at_length_and_drops_partial_lines(self, tmp_path):
        p = write_jsonl(tmp_path / "t.jsonl", [{"n": 1}])
        one = p.stat().st_size
        with p.open("a") as f:
            f.write('{broken\n{"n": 2}\n')
        assert _read_records(str(p), one) == [{"n": 1}]
        assert _read_records(str(p), one + 12) == [{"n": 1}]
        assert _read_records(str(tmp_path / "missing"), 10) == []


class TestNormalize:
    def test_collapses_controls(self):
        assert _normalize("  a\nb\t\tc\x07d\u2028e  ") == "a b c d e"


class TestExtractClaude:
    def test_requests_are_human_turns_only(self):
        records = [
            human("一つ目"),
            assistant_text("返答1"),
            system_user("<task-notification>完了</task-notification>"),
            system_user("<local-command-stdout>x</local-command-stdout>"),
            tool_result_user(),
            human("二つ目"),
            assistant_text("途中の返答"),
        ]
        assert _extract_claude(records, "最新").requests == ("一つ目", "二つ目")

    def test_responses_use_last_text_per_turn_and_exclude_current_turn(self):
        records = [
            human("a"),
            assistant_text("a1"),
            assistant_text("a2"),
            human("b"),
            assistant_text("b1"),
            human("c"),
            assistant_text("c-current"),
        ]
        assert _extract_claude(records, "LAST").responses == ("a2", "b1", "LAST")

    def test_title_prefers_custom_title(self):
        records = [
            {"type": "ai-title", "aiTitle": "自動の題"},
            {"type": "custom-title", "customTitle": "人の題"},
            {"type": "ai-title", "aiTitle": "後の自動の題"},
            human("x"),
        ]
        assert _extract_claude(records, "").title == "人の題"

    def test_clips_request_head_and_response_tail(self):
        records = [human("あ" * 1200), assistant_text("x"), human("y")]
        ex = _extract_claude(records, "い" * 1600 + "末")
        assert ex.requests[0] == "あ" * 1000
        assert len(ex.responses[-1]) == 1500
        assert ex.responses[-1].endswith("末")


class TestExtractCodex:
    def test_reads_item_completed_only(self):
        records = [
            session_meta(),
            {"type": "response_item", "payload": {"type": "message", "content": "差し込み"}},
            user_item("t1", "依頼", "1"),
            agent_item("t1", "commentary", "途中"),
            agent_item("t1", "final_answer", "返答1"),
            user_item("t2", "You have 2 orchestration messages waiting"),
            user_item("t2", "依頼2"),
            agent_item("t2", "final_answer", "今の返答"),
        ]
        assert _extract_codex(records, "t2", "LAST", "題") == Excerpt(
            ("依頼1", "依頼2"), ("返答1", "LAST"), "題"
        )


class TestCodexTitle:
    def test_last_matching_line(self, tmp_path):
        rows = [{"id": "s1", "thread_name": "古い題"}, {"id": "s1", "thread_name": "新しい題"}]
        index = write_jsonl(tmp_path / "session_index.jsonl", rows)
        assert _codex_title(index, "s1") == "新しい題"
        assert _codex_title(index, "missing") == ""
        assert _codex_title(tmp_path / "none.jsonl", "s1") == ""


class TestBuildPrompt:
    def test_fills_slots(self):
        p = _build_prompt("行1\n行2", Excerpt(("依頼1", "依頼2"), ("返答1",), "題X"))
        assert "行1 行2" in p
        assert "題X" in p
        assert "1. 依頼1\n2. 依頼2" in p
        assert "1. 返答1" in p
        # 指示文の中の「(なし)」を数えないよう、全部の欄を埋めた版との差で見る
        empty = _build_prompt("", Excerpt(("依頼1",), (), ""))
        assert empty.count("(なし)") - p.count("(なし)") == 3


class TestComposeComment:
    def test_formats_and_clips(self):
        result = {"column": "in-progress", "done": "a\nb" + "あ" * 50, "waiting": "設計書の確認"}
        column, line = _compose_comment(result, NOW)
        assert column == "in-progress"
        assert line == f"11/27 14:05 済: a b{'あ' * 37} / 待ち: 設計書の確認"

    @pytest.mark.parametrize("waiting", ["最終確認", ""])
    def test_completed_forces_nashi(self, waiting):
        result = {"column": "completed", "done": "マージ済み", "waiting": waiting}
        assert _compose_comment(result, NOW)[1].endswith("待ち: なし")

    @pytest.mark.parametrize(
        "result",
        [
            None,
            {"column": "todo", "done": "a", "waiting": "b"},
            {"column": "in-review", "done": " \n ", "waiting": "b"},
            {"column": "in-progress", "done": "a", "waiting": ""},
            {"column": "in-review", "done": 1, "waiting": "b"},
        ],
    )
    def test_rejects_invalid(self, result):
        assert _compose_comment(result, NOW) is None


class TestTargetAgent:
    def test_claude_cli_is_target(self, env, claude_transcript):
        assert _target_agent({"transcript_path": str(claude_transcript)}, env) == "claude"

    @pytest.mark.parametrize("entry", ["sdk-cli", "orca", "claude-desktop", ""])
    def test_claude_non_cli_is_not_target(self, env, claude_transcript, entry):
        env["CLAUDE_CODE_ENTRYPOINT"] = entry
        assert _target_agent({"transcript_path": str(claude_transcript)}, env) is None

    def test_needs_worktree_id(self, env, claude_transcript):
        del env["ORCA_WORKTREE_ID"]
        assert _target_agent({"transcript_path": str(claude_transcript)}, env) is None

    @pytest.mark.parametrize("source", ["cli", "vscode"])
    def test_codex_tui_is_target_regardless_of_claude_entrypoint(self, env, tmp_path, source):
        env["CLAUDE_CODE_ENTRYPOINT"] = "sdk-cli"
        p = codex_transcript(tmp_path, source=source)
        assert _target_agent({"transcript_path": str(p)}, env) == "codex"

    @pytest.mark.parametrize(
        "meta",
        [
            {"originator": "codex_exec", "source": "exec"},
            {"source": {"subagent": "review"}},
            {"originator": "orca_desktop"},
        ],
    )
    def test_codex_non_interactive_is_not_target(self, env, tmp_path, meta):
        p = codex_transcript(tmp_path, **meta)
        assert _target_agent({"transcript_path": str(p)}, env) is None

    def test_codex_orca_worker_is_not_target(self, env, tmp_path):
        p = codex_transcript(
            tmp_path, ("You have 1 orchestration message", ORCA_WORKER_PROMPT_HEAD + " ...")
        )
        assert _target_agent({"transcript_path": str(p)}, env) is None


class TestRunHook:
    def test_passes_snapshot_on_stdin(self, env, claude_transcript, spawned):
        _run_hook(stop_input(claude_transcript, last_assistant_message="x" * 2000 + "末"), env)
        (job,) = spawned
        assert job["agent"] == "claude"
        assert job["worktree_id"] == env["ORCA_WORKTREE_ID"]
        assert job["length"] == claude_transcript.stat().st_size
        assert len(job["last_assistant_message"]) == 1500
        assert job["last_assistant_message"].endswith("末")

    def test_skips_non_target(self, env, claude_transcript, spawned):
        env["CLAUDE_CODE_ENTRYPOINT"] = "sdk-cli"
        _run_hook(stop_input(claude_transcript), env)
        assert spawned == []


class TestRunWorker:
    def test_writes_board_for_claude(self, fake_bin, claude_transcript, env):
        _run_worker(job(claude_transcript), env)
        assert model_cwd_was_temporary(fake_bin)
        (call,) = board_writes(fake_bin)
        assert call[:6] == [
            "worktree",
            "set",
            "--worktree",
            "id:repo-1::/work/wt-a",
            "--workspace-status",
            "in-review",
        ]
        assert re.fullmatch(r"\d\d/\d\d \d\d:\d\d 済: 設計書を作成 / 待ち: 設計書の確認", call[7])
        assert "前の行" in (fake_bin / "prompt.txt").read_text()

    def test_writes_board_for_codex(self, fake_bin, tmp_path, env):
        _run_worker(job(codex_transcript(tmp_path), "codex", turn_id="t1"), env)
        args = (fake_bin / "codex-args.log").read_text().splitlines()
        for flag in ["--ephemeral", "--ignore-user-config", "-s", "read-only", "-m", "gpt-6-luna"]:
            assert flag in args
        disabled = {args[i + 1] for i, a in enumerate(args) if a == "--disable"}
        assert disabled == {"hooks", "shell_tool", "unified_exec", "view_image"}
        assert model_cwd_was_temporary(fake_bin)
        assert len(board_writes(fake_bin)) == 1

    def test_excludes_requests_after_snapshot(self, fake_bin, claude_transcript, env):
        payload = job(claude_transcript)
        with claude_transcript.open("a") as f:
            f.write(json.dumps(human("後から送った依頼")) + "\n")
        _run_worker(payload, env)
        assert "後から送った依頼" not in (fake_bin / "prompt.txt").read_text()

    def test_older_stop_does_not_overwrite_newer(self, fake_bin, claude_transcript, env):
        _run_worker(job(claude_transcript, stop_ns=2), env)
        _run_worker(job(claude_transcript, stop_ns=1), env)
        assert len(board_writes(fake_bin)) == 1
        _run_worker(job(claude_transcript, stop_ns=3), env)
        assert len(board_writes(fake_bin)) == 2

    @pytest.mark.parametrize("fake_bin", ["orca-ide"], indirect=True)
    def test_uses_orca_ide_when_orca_is_missing(self, fake_bin, claude_transcript, env):
        _run_worker(job(claude_transcript), env)
        assert len(board_writes(fake_bin)) == 1

    @pytest.mark.parametrize(
        ("setup", "reason"),
        [
            ("no-request", "no-request"),
            ("claude.fail", "model-failed"),
            ("is-error", "model-failed"),
            ("bad-column", "invalid-output"),
            ("orca.show.fail", "board-read-failed"),
            ("orca.set.fail", "board-write-failed"),
            ("no-orca-cli", "no-orca-cli"),
        ],
    )
    def test_failure_writes_nothing(
        self, fake_bin, claude_transcript, tmp_path, env, setup, reason
    ):
        transcript = claude_transcript
        if setup == "no-request":
            transcript = write_jsonl(tmp_path / "e.jsonl", [assistant_text("only")])
        elif setup == "is-error":
            (fake_bin / "claude.out").write_text(
                json.dumps({"is_error": True, "structured_output": MODEL_OUT})
            )
        elif setup == "bad-column":
            bad = {**MODEL_OUT, "column": "todo"}
            (fake_bin / "claude.out").write_text(
                json.dumps({"is_error": False, "structured_output": bad})
            )
        elif setup == "no-orca-cli":
            (fake_bin / "bin" / "orca").unlink()
        else:
            (fake_bin / setup).touch()
        _run_worker(job(transcript), env)
        assert board_writes(fake_bin) == []
        log = Path(env["XDG_STATE_HOME"]) / "orca-board" / "last-error.log"
        assert reason in log.read_text()

    def test_gives_up_on_hanging_orca(self, fake_bin, claude_transcript, env, monkeypatch):
        monkeypatch.setattr(ob, "ORCA_TIMEOUT_SEC", 1)
        (fake_bin / "orca.show.sleep").write_text("30")
        started = time.monotonic()
        _run_worker(job(claude_transcript), env)
        assert time.monotonic() - started < 10
        assert board_writes(fake_bin) == []


class TestMain:
    def test_prints_nothing_and_returns_zero(self, monkeypatch, capsys):
        monkeypatch.setattr("sys.stdin", io.StringIO("not json"))
        assert ob.main([]) == 0
        assert capsys.readouterr().out == ""

    def test_hook_returns_before_model_and_worker_writes_later(
        self, fake_bin, claude_transcript, env
    ):
        (fake_bin / "claude.sleep").write_text("2")
        started = time.monotonic()
        result = subprocess.run(
            [sys.executable, str(SCRIPT)],
            input=stop_input(claude_transcript),
            env={**env, "PATH": os.environ["PATH"], "FAKE_DIR": str(fake_bin)},
            capture_output=True,
            text=True,
            check=False,
        )
        assert time.monotonic() - started < 1.5
        assert (result.returncode, result.stdout) == (0, "")
        assert board_writes(fake_bin) == []
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline and not board_writes(fake_bin):
            time.sleep(0.2)
        assert len(board_writes(fake_bin)) == 1
