"""Tests for the orca-board Stop hook."""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import time
from dataclasses import asdict
from datetime import datetime
from pathlib import Path

import pytest
from config.agents.hooks.orca_board import (
    HOOK_COMMAND,
    HOOK_GROUP,
    PROMPT_TEMPLATE,
    WORKER_PREFIX,
    Excerpt,
    build_prompt,
    claim_mark,
    codex_requests,
    codex_title,
    compose_comment,
    debug_delay,
    extract_claude,
    extract_codex,
    mark_is,
    normalize,
    read_records,
    register_stop_hook,
    run_hook,
    run_worker,
    target_agent,
)

ob = sys.modules["config.agents.hooks.orca_board"]

# --- record builders (synthetic) ------------------------------------------ #


def human(text, **kw):
    return {"type": "user", "message": {"content": text}, "turnOrigin": "human", **kw}


def legacy_user(text):
    return {"type": "user", "message": {"content": [{"type": "text", "text": text}]}}


def meta_user(text):
    return {"type": "user", "isMeta": True, "message": {"content": text}}


def sidechain_user(text):
    return {"type": "user", "isSidechain": True, "message": {"content": text}}


def tool_result_user():
    return {
        "type": "user",
        "message": {
            "content": [{"type": "tool_result", "content": "x"}, {"type": "text", "text": "t"}]
        },
    }


def assistant_text(text, **kw):
    return {"type": "assistant", "message": {"content": [{"type": "text", "text": text}]}, **kw}


def ai_title(t):
    return {"type": "ai-title", "aiTitle": t}


def custom_title(t):
    return {"type": "custom-title", "customTitle": t}


def session_meta(**payload):
    base = {
        "originator": "codex-tui",
        "source": "cli",
        "history_mode": "paginated",
        "model_provider": "openai",
    }
    base.update(payload)
    return {"type": "session_meta", "payload": base}


def response_item_message(text):
    return {
        "type": "response_item",
        "payload": {"type": "message", "content": [{"type": "input_text", "text": text}]},
    }


def _item(turn_id, item):
    return {
        "type": "event_msg",
        "payload": {"type": "item_completed", "turn_id": turn_id, "item": item},
    }


def user_item(turn_id, text):
    return _item(turn_id, {"type": "UserMessage", "content": [{"type": "text", "text": text}]})


def user_item_multi(turn_id, texts):
    return _item(
        turn_id, {"type": "UserMessage", "content": [{"type": "text", "text": t} for t in texts]}
    )


def agent_item(turn_id, phase, text):
    return _item(
        turn_id,
        {"type": "AgentMessage", "phase": phase, "content": [{"type": "Text", "text": text}]},
    )


def write_jsonl(path: Path, records) -> Path:
    path.write_text(
        "".join(json.dumps(r, ensure_ascii=False) + "\n" for r in records), encoding="utf-8"
    )
    return path


# --- Task 1 ---------------------------------------------------------------- #


def test_read_records_stops_at_length(tmp_path):
    p = tmp_path / "t.jsonl"
    write_jsonl(p, [{"n": 1}, {"n": 2}])
    two = p.stat().st_size
    with p.open("a") as f:
        f.write('{"n": 3}\n')
    assert [r["n"] for r in read_records(str(p), two)] == [1, 2]


def test_read_records_drops_partial_and_broken_lines(tmp_path):
    p = tmp_path / "t.jsonl"
    first = b'{"n": 1}\n'
    body = first + b"{broken\n" + b"42\n" + '{"n": 2, "t": "あ"}\n'.encode()
    p.write_bytes(body)
    cut = len(first) + len(b"{broken\n") + len(b"42\n") + len(b'{"n": 2, "t": "') + 2
    assert read_records(str(p), cut) == [{"n": 1}]
    assert read_records(str(tmp_path / "missing"), 10) == []


def test_claude_requests_skip_meta_sidechain_tool_results():
    records = [
        human("一つ目"),
        meta_user("挿入"),
        sidechain_user("下請け"),
        tool_result_user(),
        legacy_user("二つ目"),
        assistant_text("返答1"),
        human("三つ目"),
        assistant_text("途中の返答"),
    ]
    assert extract_claude(records, "最新の返答").requests == ("二つ目", "三つ目")


def test_claude_responses_use_last_text_per_turn_and_exclude_current_turn():
    records = [
        human("a"),
        assistant_text("a1"),
        assistant_text("a2"),
        human("b"),
        assistant_text("b1"),
        human("c"),
        assistant_text("c1"),
        assistant_text("c-current"),
    ]
    assert extract_claude(records, "LAST").responses == ("a2", "b1", "LAST")


def test_claude_title_prefers_custom_title():
    records = [ai_title("自動の題"), custom_title("人の題"), ai_title("後の自動の題"), human("x")]
    assert extract_claude(records, "").title == "人の題"
    assert extract_claude([ai_title("a"), ai_title("b"), human("x")], "").title == "b"


def test_claude_clips_request_head_and_response_tail():
    ex = extract_claude([human("あ" * 1200), assistant_text("x"), human("y")], "い" * 1600 + "末")
    assert ex.requests[0] == "あ" * 1000
    assert ex.responses[-1].endswith("末")
    assert len(ex.responses[-1]) == 1500


def test_codex_reads_item_completed_only():
    records = [
        session_meta(),
        response_item_message("差し込みの指示文"),
        user_item("t1", "依頼1"),
        agent_item("t1", "commentary", "途中"),
        agent_item("t1", "final_answer", "返答1"),
        user_item("t2", "You have 2 orchestration messages waiting"),
        user_item("t2", "依頼2"),
        agent_item("t2", "final_answer", "今の返答"),
    ]
    ex = extract_codex(records, "t2", "LAST", "題")
    assert ex == Excerpt(("依頼1", "依頼2"), ("返答1", "LAST"), "題")


def test_codex_requests_join_text_elements():
    assert codex_requests([user_item_multi("t1", ["前半", "後半"])]) == ["前半後半"]


def test_codex_title_last_matching_line(tmp_path):
    index = write_jsonl(
        tmp_path / "session_index.jsonl",
        [
            {"id": "s1", "thread_name": "古い題"},
            {"id": "s2", "thread_name": "別"},
            {"id": "s1", "thread_name": "新しい題"},
        ],
    )
    assert codex_title(index, "s1") == "新しい題"
    assert codex_title(index, "missing") == ""
    assert codex_title(tmp_path / "none.jsonl", "s1") == ""


def test_normalize_collapses_controls():
    assert normalize("  a\nb\t\tc\x07d\u2028e  ") == "a b c d e"


# --- Task 2 ---------------------------------------------------------------- #

NOW = datetime(2026, 11, 27, 14, 5)


class TestBuildPrompt:
    def test_fills_sections_and_numbers_items(self):
        p = build_prompt(
            "11/26 10:00 済: 設計 / 待ち: 確認", Excerpt(("依頼1", "依頼2"), ("返答1",), "題")
        )
        assert "前のコメント: 11/26 10:00 済: 設計 / 待ち: 確認" in p
        assert "会話の題: 題" in p
        assert "1. 依頼1\n2. 依頼2" in p
        assert "1. 返答1" in p

    def test_empty_values_become_nashi(self):
        p = build_prompt("", Excerpt(("依頼",), (), ""))
        assert "前のコメント: (なし)" in p
        assert "会話の題: (なし)" in p
        assert "長いものは末尾だけ):\n(なし)" in p

    def test_prev_comment_normalized_and_clipped(self):
        p = build_prompt("行1\n行2" + "x" * 300, Excerpt(("依頼",), (), ""))
        line = next(x for x in p.splitlines() if x.startswith("前のコメント: "))
        assert line == "前のコメント: " + ("行1 行2" + "x" * 300)[:200]

    def test_in_review_waiting_rule_does_not_ask_for_continue(self):
        rule = next(x for x in PROMPT_TEMPLATE.splitlines() if x.startswith("- in-review なら"))
        assert "続ける指示を待つとは書かない" in rule

    def test_in_review_yields_to_a_separate_question(self):
        rule = next(x for x in PROMPT_TEMPLATE.splitlines() if x.startswith("- in-review:"))
        assert "別の質問をしていて、人の次の手番がその返事であるときは、こちらに当たらない" in rule


class TestComposeComment:
    def test_formats_line(self):
        result = {"column": "in-review", "done": "設計書を作成", "waiting": "設計書の確認"}
        assert compose_comment(result, NOW) == (
            "in-review",
            "11/27 14:05 済: 設計書を作成 / 待ち: 設計書の確認",
        )

    def test_completed_forces_nashi(self):
        result = {"column": "completed", "done": "マージ済み", "waiting": "最終確認"}
        assert compose_comment(result, NOW)[1].endswith("待ち: なし")

    def test_clips_each_field_to_40(self):
        _, line = compose_comment(
            {"column": "in-progress", "done": "あ" * 50, "waiting": "い" * 50}, NOW
        )
        assert f"済: {'あ' * 40} / 待ち: {'い' * 40}" in line

    def test_newlines_become_single_line(self):
        _, line = compose_comment(
            {"column": "in-progress", "done": "a\nb", "waiting": "c\r\n\td"}, NOW
        )
        assert "\n" not in line
        assert "\r" not in line
        assert line.endswith("済: a b / 待ち: c d")

    @pytest.mark.parametrize(
        "result",
        [
            None,
            "text",
            {"column": "todo", "done": "a", "waiting": "b"},
            {"column": "in-review", "done": " \n ", "waiting": "b"},
            {"column": "in-review", "done": "a", "waiting": "\t"},
            {"column": "completed", "done": "a", "waiting": " \n "},
            {"column": "completed", "done": "", "waiting": "なし"},
            {"column": "in-review", "done": 1, "waiting": "b"},
        ],
    )
    def test_invalid_returns_none(self, result):
        assert compose_comment(result, NOW) is None


# --- Task 3 ---------------------------------------------------------------- #


@pytest.fixture
def env(tmp_path):
    return {
        "HOME": str(tmp_path),
        "XDG_STATE_HOME": str(tmp_path / "state"),
        "ORCA_WORKTREE_ID": "repo-1::/work/wt-a",
        "CLAUDE_CODE_ENTRYPOINT": "cli",
    }


@pytest.fixture
def state(env):
    d = Path(env["XDG_STATE_HOME"]) / "orca-board"
    d.mkdir(parents=True)
    return d


@pytest.fixture
def claude_transcript(tmp_path):
    return write_jsonl(tmp_path / "claude.jsonl", [human("依頼"), assistant_text("返答")])


@pytest.fixture
def write_codex(tmp_path):
    def _write(meta=None, requests=("依頼",)):
        records = [session_meta(**(meta or {}))]
        records += [user_item("t1", r) for r in requests]
        return write_jsonl(tmp_path / "codex.jsonl", records)

    return _write


@pytest.fixture
def spawned(monkeypatch):
    jobs = []
    monkeypatch.setattr(ob, "spawn_worker", lambda _state, job: jobs.append(job))
    return jobs


def stop_input(path, **kw):
    return json.dumps({"session_id": "s1", "transcript_path": str(path), **kw})


class TestTargetAgent:
    def test_claude_cli_is_target(self, env, claude_transcript):
        assert target_agent({"transcript_path": str(claude_transcript)}, env) == (
            "claude",
            "target",
        )

    @pytest.mark.parametrize("entry", ["sdk-cli", "orca", "claude-desktop", ""])
    def test_claude_non_cli_is_not_target(self, env, claude_transcript, entry):
        env["CLAUDE_CODE_ENTRYPOINT"] = entry
        assert target_agent({"transcript_path": str(claude_transcript)}, env) == (
            None,
            "claude-entrypoint",
        )

    def test_claude_background_tasks_block(self, env, claude_transcript):
        payload = {"transcript_path": str(claude_transcript), "background_tasks": [{"id": "x"}]}
        assert target_agent(payload, env) == (None, "claude-background-tasks")
        payload["background_tasks"] = []
        assert target_agent(payload, env) == ("claude", "target")

    def test_missing_worktree_id(self, env, claude_transcript):
        del env["ORCA_WORKTREE_ID"]
        assert target_agent({"transcript_path": str(claude_transcript)}, env) == (
            None,
            "no-worktree-id",
        )

    def test_missing_or_empty_transcript(self, env, tmp_path):
        assert target_agent({"transcript_path": ""}, env) == (None, "no-transcript-path")
        assert target_agent({}, env) == (None, "no-transcript-path")
        assert target_agent({"transcript_path": str(tmp_path / "nope")}, env) == (
            None,
            "transcript-missing",
        )

    def test_codex_tui_cli_and_vscode(self, env, write_codex):
        for source in ("cli", "vscode"):
            p = write_codex({"source": source})
            assert target_agent({"transcript_path": str(p)}, env) == ("codex", "target")

    @pytest.mark.parametrize(
        ("meta", "reason"),
        [
            ({"originator": "codex_exec", "source": "exec"}, "codex-originator"),
            ({"source": {"subagent": "review"}}, "codex-source"),
            ({"originator": "orca_desktop"}, "codex-originator"),
            ({"history_mode": "legacy"}, "codex-history-mode"),
            ({"model_provider": "azure"}, "codex-provider"),
        ],
    )
    def test_codex_non_target(self, env, write_codex, meta, reason):
        p = write_codex(meta)
        assert target_agent({"transcript_path": str(p)}, env) == (None, reason)

    def test_codex_orca_worker_is_not_target(self, env, write_codex):
        p = write_codex(requests=("You have 1 orchestration message", WORKER_PREFIX + " Task ..."))
        assert target_agent({"transcript_path": str(p)}, env) == (None, "codex-worker")

    def test_codex_ignores_claude_entrypoint(self, env, write_codex):
        env["CLAUDE_CODE_ENTRYPOINT"] = "sdk-cli"
        assert target_agent({"transcript_path": str(write_codex())}, env) == ("codex", "target")


class TestMark:
    def test_newer_replaces_older(self, tmp_path):
        assert claim_mark(tmp_path, "w", (1, "a"))
        assert claim_mark(tmp_path, "w", (2, "a"))
        assert mark_is(tmp_path, "w", (2, "a"))

    def test_older_does_not_replace_newer(self, tmp_path):
        assert claim_mark(tmp_path, "w", (5, "a"))
        assert not claim_mark(tmp_path, "w", (4, "z"))
        assert mark_is(tmp_path, "w", (5, "a"))

    def test_same_ns_breaks_tie_by_session_id(self, tmp_path):
        assert claim_mark(tmp_path, "w", (5, "a"))
        assert claim_mark(tmp_path, "w", (5, "b"))
        assert not claim_mark(tmp_path, "w", (5, "a"))

    def test_worktrees_are_independent(self, tmp_path):
        assert claim_mark(tmp_path, "w1", (5, "a"))
        assert claim_mark(tmp_path, "w2", (1, "a"))

    def test_broken_mark_is_replaced(self, tmp_path):
        claim_mark(tmp_path, "w", (5, "a"))
        (tmp_path / f"{ob.worktree_key('w')}.mark").write_text("{broken")
        assert claim_mark(tmp_path, "w", (1, "a"))


def test_state_files_are_safe_for_path_like_ids(tmp_path):
    claim_mark(tmp_path, "repo::/a/b", (1, "s"))
    claim_mark(tmp_path, "repo::/a/c", (1, "s"))
    files = sorted(p.name for p in tmp_path.iterdir() if p.suffix == ".mark")
    assert len(files) == 2
    assert all("/" not in f and ":" not in f for f in files)


class TestRunHook:
    def test_spawns_job_with_snapshot_length(self, env, state, claude_transcript, spawned):
        run_hook(stop_input(claude_transcript, last_assistant_message="L"), env)
        assert len(spawned) == 1
        job = spawned[0]
        assert job.length == claude_transcript.stat().st_size
        assert job.agent == "claude"
        assert job.worktree_id == env["ORCA_WORKTREE_ID"]
        assert job.last_assistant_message == "L"
        assert job.turn_id == ""

    def test_non_target_writes_no_mark(self, env, state, claude_transcript, spawned):
        env["CLAUDE_CODE_ENTRYPOINT"] = "sdk-cli"
        run_hook(stop_input(claude_transcript), env)
        assert spawned == []
        assert not list(state.glob("*.mark"))

    def test_lost_mark_does_not_spawn(self, env, state, claude_transcript, spawned):
        claim_mark(state, env["ORCA_WORKTREE_ID"], (10**30, "z"))
        run_hook(stop_input(claude_transcript), env)
        assert spawned == []

    def test_invalid_stdin_is_ignored(self, env, state, spawned):
        run_hook("not json", env)
        run_hook("[1]", env)
        assert spawned == []


class TestTrace:
    def test_no_trace_file_writes_nothing(self, env, state, claude_transcript, spawned):
        run_hook(stop_input(claude_transcript), env)
        assert not (state / "trace.log").exists()

    def test_trace_records_decision_without_content(self, env, state, tmp_path, spawned):
        (state / "trace").touch()
        p = write_jsonl(
            tmp_path / "SECRET-PATH.jsonl",
            [
                session_meta(originator="codex_exec", source="exec"),
                user_item("t1", "SECRET-REQUEST"),
            ],
        )
        run_hook(
            stop_input(p, session_id="SECRET-SESSION", last_assistant_message="SECRET-REPLY"), env
        )
        log = (state / "trace.log").read_text()
        assert re.fullmatch(
            r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3} hook "
            r"agent=codex transcript=yes decision=codex-originator\n",
            log,
        )
        assert "SECRET" not in log
        assert str(tmp_path) not in log

    def test_trace_records_spawn(self, env, state, claude_transcript, spawned):
        (state / "trace").touch()
        run_hook(stop_input(claude_transcript), env)
        assert (state / "trace.log").read_text().splitlines()[-1].endswith(" hook decision=spawned")


def test_main_prints_nothing_and_returns_zero(monkeypatch, capsys):
    def boom(*_a, **_k):
        raise RuntimeError

    monkeypatch.setattr(ob, "run_hook", boom)
    monkeypatch.setattr("sys.stdin", __import__("io").StringIO("{}"))
    assert ob.main([]) == 0
    assert capsys.readouterr().out == ""


# --- Task 4 ---------------------------------------------------------------- #

SCRIPT = Path(__file__).resolve().parent.parent / ".config" / "agents" / "hooks" / "orca-board.py"
SEP = "\x1f"
DEFAULT_MODEL_OUT = {"column": "in-review", "done": "SECRET設計書を作成", "waiting": "設計書の確認"}

ORCA_SH = """#!/bin/bash
printf '%s\\037' "${0##*/}" "$@" >> "$FAKE_DIR/calls.log"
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
[ -f "$FAKE_DIR/claude.sleep" ] && /bin/sleep "$(/bin/cat "$FAKE_DIR/claude.sleep")"
[ -f "$FAKE_DIR/claude.fail" ] && exit 1
/bin/cat "$FAKE_DIR/claude.out"
"""
CODEX_SH = """#!/bin/bash
/bin/cat > "$FAKE_DIR/prompt.txt"
printf '%s\\n' "$@" > "$FAKE_DIR/codex-args.log"
while [ $# -gt 0 ]; do
  if [ "$1" = "-o" ]; then out="$2"; fi
  shift
done
/bin/cat "$FAKE_DIR/codex.out" > "$out"
"""


def _make_bin(tmp_path, monkeypatch, orca_names=("orca",)):
    fake = tmp_path / "fake"
    bin_dir = fake / "bin"
    bin_dir.mkdir(parents=True)
    for name, body in [
        *[(n, ORCA_SH) for n in orca_names],
        ("claude", CLAUDE_SH),
        ("codex", CODEX_SH),
    ]:
        (bin_dir / name).write_text(body)
        (bin_dir / name).chmod(0o755)
    (fake / "claude.out").write_text(
        json.dumps({"is_error": False, "structured_output": DEFAULT_MODEL_OUT})
    )
    (fake / "codex.out").write_text(json.dumps(DEFAULT_MODEL_OUT) + "\n")
    monkeypatch.setenv("FAKE_DIR", str(fake))
    monkeypatch.setenv("PATH", str(bin_dir))
    return fake


@pytest.fixture
def fake_bin(tmp_path, monkeypatch):
    return _make_bin(tmp_path, monkeypatch)


@pytest.fixture
def fake_bin_orca_ide_only(tmp_path, monkeypatch):
    return _make_bin(tmp_path, monkeypatch, ("orca-ide",))


@pytest.fixture
def fake_bin_without_orca(tmp_path, monkeypatch):
    return _make_bin(tmp_path, monkeypatch, ())


def read_calls(fake):
    lines = (fake / "calls.log").read_text().splitlines() if (fake / "calls.log").exists() else []
    return [line.rstrip(SEP).split(SEP)[1:] for line in lines]


def cli_names_logged(fake):
    return {line.split(SEP)[0] for line in (fake / "calls.log").read_text().splitlines()}


def make_job(tmp_path, env, state, agent, transcript, **kw):
    order = (time.time_ns(), "s1")
    claim_mark(state, env["ORCA_WORKTREE_ID"], order)
    job = ob.Job(
        agent=agent,
        worktree_id=env["ORCA_WORKTREE_ID"],
        transcript_path=str(transcript),
        length=transcript.stat().st_size,
        order_ns=order[0],
        session_id="s1",
        turn_id=kw.get("turn_id", ""),
        last_assistant_message=kw.get("last", "最新の返答"),
    )
    path = state / "jobs" / "job.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(asdict(job)))
    return path


@pytest.fixture
def claude_job(tmp_path, env, state):
    t = write_jsonl(tmp_path / "c.jsonl", [human("SECRET依頼"), assistant_text("返答")])
    return make_job(tmp_path, env, state, "claude", t)


@pytest.fixture
def codex_job(tmp_path, env, state):
    t = write_jsonl(
        tmp_path / "x.jsonl", [session_meta(), user_item("t1", "依頼1"), user_item("t2", "依頼2")]
    )
    return make_job(tmp_path, env, state, "codex", t, turn_id="t2")


def prompt_text(fake):
    return (fake / "prompt.txt").read_text()


def test_worker_writes_board_for_claude(fake_bin, claude_job, env):
    run_worker(str(claude_job), env)
    calls = read_calls(fake_bin)
    assert calls[-1][:5] == [
        "worktree",
        "set",
        "--worktree",
        "id:repo-1::/work/wt-a",
        "--workspace-status",
    ]
    assert calls[-1][5] == "in-review"
    assert calls[-1][6] == "--comment"
    assert re.fullmatch(r"\d\d/\d\d \d\d:\d\d 済: .+ / 待ち: .+", calls[-1][7])
    assert "前のコメント: 前の行" in prompt_text(fake_bin)
    assert not claude_job.exists()


def test_worker_writes_board_for_codex(fake_bin, codex_job, env):
    run_worker(str(codex_job), env)
    args = (fake_bin / "codex-args.log").read_text().splitlines()
    for flag in [
        "--disable", "hooks", "--ephemeral", "--ignore-user-config", "--ignore-rules",
        "--skip-git-repo-check", "-c", "project_doc_max_bytes=0",
        "skills.include_instructions=false",
        "-s", "read-only", "-m", "gpt-6-luna", "model_reasoning_effort=low",
        "--output-schema", "-o",
    ]:  # fmt: skip
        assert flag in args
    workdir = Path(args[args.index("-C") + 1])
    assert not workdir.exists()
    assert read_calls(fake_bin)[-1][1] == "set"


def test_worker_excludes_requests_after_snapshot(fake_bin, claude_job, env, tmp_path):
    t = tmp_path / "c.jsonl"
    with t.open("a") as f:
        f.write(json.dumps(human("後から送った依頼")) + "\n")
    run_worker(str(claude_job), env)
    assert "後から送った依頼" not in prompt_text(fake_bin)


def test_worker_skips_when_mark_moved(fake_bin, claude_job, env, state):
    claim_mark(state, env["ORCA_WORKTREE_ID"], (10**30, "later"))
    run_worker(str(claude_job), env)
    assert not any(c[1] == "set" for c in read_calls(fake_bin))


def test_worker_skips_without_human_request(fake_bin, env, state, tmp_path):
    t = write_jsonl(tmp_path / "e.jsonl", [assistant_text("only")])
    run_worker(str(make_job(tmp_path, env, state, "claude", t)), env)
    assert not (fake_bin / "prompt.txt").exists()
    assert not (fake_bin / "calls.log").exists()


def test_worker_skips_invalid_model_output(fake_bin, claude_job, env):
    bad = {"is_error": False, "structured_output": {"column": "todo", "done": "a", "waiting": "b"}}
    (fake_bin / "claude.out").write_text(json.dumps(bad))
    run_worker(str(claude_job), env)
    assert not any(c[1] == "set" for c in read_calls(fake_bin))


def test_worker_skips_when_model_fails(fake_bin, claude_job, env):
    (fake_bin / "claude.fail").touch()
    run_worker(str(claude_job), env)
    assert not any(c[1] == "set" for c in read_calls(fake_bin))


def test_worker_skips_when_model_reports_error(fake_bin, claude_job, env):
    (fake_bin / "claude.out").write_text(
        json.dumps({"is_error": True, "structured_output": DEFAULT_MODEL_OUT})
    )
    run_worker(str(claude_job), env)
    assert not any(c[1] == "set" for c in read_calls(fake_bin))


def test_worker_skips_when_orca_fails(fake_bin, claude_job, env):
    (fake_bin / "orca.show.fail").touch()
    run_worker(str(claude_job), env)
    assert not (fake_bin / "prompt.txt").exists()
    assert not any(c[1] == "set" for c in read_calls(fake_bin))


def test_worker_gives_up_on_hanging_orca(fake_bin, claude_job, env, monkeypatch):
    monkeypatch.setattr(ob, "ORCA_TIMEOUT_SEC", 1)
    (fake_bin / "orca.show.sleep").write_text("30")
    started = time.monotonic()
    run_worker(str(claude_job), env)
    assert time.monotonic() - started < 10
    assert not any(c[1] == "set" for c in read_calls(fake_bin))


def test_worker_uses_orca_ide_when_orca_is_missing(fake_bin_orca_ide_only, claude_job, env):
    calls = read_calls(fake_bin_orca_ide_only)
    assert calls == []
    run_worker(str(claude_job), env)
    calls = read_calls(fake_bin_orca_ide_only)
    assert calls[0][:2] == ["worktree", "show"]
    assert calls[-1][:2] == ["worktree", "set"]
    assert cli_names_logged(fake_bin_orca_ide_only) == {"orca-ide"}


def test_worker_skips_without_orca_cli(fake_bin_without_orca, claude_job, env, state):
    run_worker(str(claude_job), env)
    assert not (fake_bin_without_orca / "prompt.txt").exists()
    assert "no-orca-cli" in (state / "last-error.log").read_text()


def test_worker_waits_debug_delay(fake_bin, claude_job, env, state):
    (state / "delay-sec").write_text("1\n")
    started = time.monotonic()
    run_worker(str(claude_job), env)
    assert time.monotonic() - started >= 1
    assert read_calls(fake_bin)[-1][1] == "set"


@pytest.mark.parametrize("text", ["0", "31", "x", ""])
def test_debug_delay_ignores_out_of_range(tmp_path, text):
    (tmp_path / "delay-sec").write_text(text)
    assert debug_delay(tmp_path) == 0


def test_worker_trace_has_no_content(fake_bin, claude_job, env, state):
    (state / "trace").touch()
    run_worker(str(claude_job), env)
    log = (state / "trace.log").read_text()
    assert log.splitlines()[-1].endswith(" worker decision=written")
    assert "SECRET" not in log


def test_worker_releases_write_lock(fake_bin, claude_job, env, state):
    run_worker(str(claude_job), env)
    lock = state / f"{ob.worktree_key(env['ORCA_WORKTREE_ID'])}.write.lock"
    code = "import fcntl,sys;f=open(sys.argv[1],'a');fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)"
    assert subprocess.run([sys.executable, "-c", code, str(lock)], check=False).returncode == 0


def test_hook_returns_before_model_and_worker_writes_later(fake_bin, claude_transcript, env, state):
    (fake_bin / "claude.sleep").write_text("2")
    full_env = {**env, "PATH": os.environ["PATH"], "FAKE_DIR": str(fake_bin)}
    python = os.environ.get("ORCA_BOARD_TEST_PYTHON", sys.executable)
    started = time.monotonic()
    result = subprocess.run(
        [python, str(SCRIPT)],
        input=stop_input(claude_transcript),
        env=full_env,
        capture_output=True,
        text=True,
        check=False,
    )
    assert time.monotonic() - started < 1.5
    assert result.stdout == ""
    assert result.returncode == 0
    assert not any(c[1] == "set" for c in read_calls(fake_bin))
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline and not any(c[1] == "set" for c in read_calls(fake_bin)):
        time.sleep(0.2)
    assert any(c[1] == "set" for c in read_calls(fake_bin))
    assert list((state / "jobs").glob("*.json")) == []


# --- Task 5 ---------------------------------------------------------------- #

REPO_ROOT = Path(__file__).resolve().parent.parent
ORCA_GROUP = {
    "hooks": [
        {
            "type": "command",
            "command": ": orca-agent-hook-form=2; /bin/sh agent-hooks/codex-hook.sh",
            "timeout": 10,
            "statusMessage": "Reporting status to Orca",
        }
    ]
}


def write_json(path, data):
    path.write_text(json.dumps(data), encoding="utf-8")
    return path


class TestRegisterStopHook:
    def test_appends_after_existing_groups(self, tmp_path):
        p = write_json(
            tmp_path / "hooks.json", {"hooks": {"SessionStart": [ORCA_GROUP], "Stop": [ORCA_GROUP]}}
        )
        assert register_stop_hook(p, create_missing=True)
        data = json.loads(p.read_text())
        assert data["hooks"]["Stop"] == [ORCA_GROUP, HOOK_GROUP]
        assert data["hooks"]["SessionStart"] == [ORCA_GROUP]
        assert list(data) == ["hooks"]

    def test_idempotent(self, tmp_path):
        p = write_json(tmp_path / "hooks.json", {"hooks": {"Stop": [ORCA_GROUP]}})
        register_stop_hook(p, create_missing=True)
        before = p.read_text()
        assert not register_stop_hook(p, create_missing=True)
        assert p.read_text() == before

    def test_creates_missing_codex_file(self, tmp_path):
        p = tmp_path / "hooks.json"
        assert register_stop_hook(p, create_missing=True)
        assert json.loads(p.read_text()) == {"hooks": {"Stop": [HOOK_GROUP]}}

    def test_missing_claude_file_raises(self, tmp_path):
        with pytest.raises(FileNotFoundError):
            register_stop_hook(tmp_path / "settings.json", create_missing=False)

    @pytest.mark.parametrize("text", ["{broken", "[1]", '{"hooks": 1}'])
    def test_broken_json_is_not_overwritten(self, tmp_path, text):
        p = tmp_path / "hooks.json"
        p.write_text(text)
        with pytest.raises(ValueError):
            register_stop_hook(p, create_missing=True)
        assert p.read_text() == text

    def test_keeps_hardlink(self, tmp_path):
        p = write_json(tmp_path / "settings.json", {"model": "opus", "hooks": {}})
        link = tmp_path / "linked.json"
        os.link(p, link)
        register_stop_hook(p, create_missing=False)
        assert os.stat(p).st_ino == os.stat(link).st_ino
        assert list(json.loads(link.read_text())) == ["model", "hooks"]

    def test_command_has_no_orca_fragments(self):
        assert "agent-hooks/" not in HOOK_COMMAND

    def test_main_register_returns_exit_codes(self, tmp_path, capsys):
        p = tmp_path / "hooks.json"
        assert ob.main(["--register-codex", str(p)]) == 0
        assert ob.main(["--register-claude", str(tmp_path / "none.json")]) == 1
        assert capsys.readouterr().out == ""


def test_repo_claude_settings_registers_hook():
    data = json.loads((REPO_ROOT / ".config/claude/settings.json").read_text())
    stop = data["hooks"]["Stop"]
    assert stop[-1] == HOOK_GROUP
    assert sum(h["command"] == HOOK_COMMAND for g in stop for h in g["hooks"]) == 1


@pytest.mark.parametrize("name", ["setup_mac.sh", "setup_aarch64.sh"])
def test_setup_scripts_register_hook(name):
    text = (REPO_ROOT / name).read_text()
    assert '--register-claude "$HOME/.claude/settings.json"' in text
    assert '--register-codex "$HOME/.codex/hooks.json"' in text


# --- Round 10 -------------------------------------------------------------- #


def image_item(turn_id, kind):
    return _item(
        turn_id, {"type": "UserMessage", "content": [{"type": kind, "path": "/SECRET.png"}]}
    )


@pytest.mark.parametrize("kind", ["image", "local_image", "LocalImage"])
def test_codex_image_only_request_is_kept_without_path(kind):
    assert codex_requests([image_item("t1", kind)]) == ["(画像)"]


def test_codex_image_with_text_keeps_text():
    item = _item(
        "t1",
        {
            "type": "UserMessage",
            "content": [
                {"type": "local_image", "path": "/a.png"},
                {"type": "text", "text": "見て"},
            ],
        },
    )
    assert codex_requests([item]) == ["見て"]


def test_stopped_waiting_rule_requires_reason_not_just_continue():
    rule = next(
        x for x in PROMPT_TEMPLATE.splitlines() if x.startswith("- in-progress で人への依頼が無い")
    )
    assert "止まった理由" in rule
    assert "だけで終えない" in rule


def test_spawn_worker_writes_private_job_with_clipped_reply(tmp_path, monkeypatch):
    started = []
    monkeypatch.setattr(ob.subprocess, "Popen", lambda args, **_k: started.append(args))
    old = os.umask(0o022)
    try:
        ob.spawn_worker(
            tmp_path,
            ob.Job("claude", "w", "/t", 1, 1, "s", "", "x" * 5000 + "TAIL"),
        )
    finally:
        os.umask(old)
    (job_path,) = (tmp_path / "jobs").glob("*.json")
    assert job_path.stat().st_mode & 0o777 == 0o600
    saved = json.loads(job_path.read_text())["last_assistant_message"]
    assert len(saved) == ob.RESPONSE_TAIL
    assert saved.endswith("TAIL")
    assert started


def test_codex_summarizer_disables_file_reading_tools(fake_bin, codex_job, env):
    run_worker(str(codex_job), env)
    args = (fake_bin / "codex-args.log").read_text().splitlines()
    disabled = {args[i + 1] for i, a in enumerate(args) if a == "--disable"}
    assert {"hooks", "shell_tool", "unified_exec", "view_image"} <= disabled


@pytest.mark.parametrize(
    ("config", "expected"),
    [
        (
            'model = "x"\ncli_auth_credentials_store = "keyring"\n[tui]\n',
            'cli_auth_credentials_store="keyring"',
        ),
        ('[tui]\ncli_auth_credentials_store = "keyring"\n', None),
        ("", None),
        ('cli_auth_credentials_store = "bad value"\n', None),
    ],
)
def test_codex_summarizer_follows_auth_store(fake_bin, codex_job, env, tmp_path, config, expected):
    (tmp_path / ".codex").mkdir(exist_ok=True)
    (tmp_path / ".codex" / "config.toml").write_text(config)
    run_worker(str(codex_job), env)
    args = (fake_bin / "codex-args.log").read_text().splitlines()
    stores = [a for a in args if a.startswith("cli_auth_credentials_store=")]
    assert stores == ([expected] if expected else [])


def test_codex_auth_store_honors_codex_home(fake_bin, codex_job, env, tmp_path):
    home = tmp_path / "ch"
    home.mkdir()
    (home / "config.toml").write_text('cli_auth_credentials_store = "file"\n')
    run_worker(str(codex_job), {**env, "CODEX_HOME": str(home)})
    args = (fake_bin / "codex-args.log").read_text().splitlines()
    assert 'cli_auth_credentials_store="file"' in args


def test_install_steps_have_measurable_and_failure_checks():
    doc = ob.__doc__
    assert "within 1 second" in " ".join(doc.split())
    assert "Make the board update fail" in doc
