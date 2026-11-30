"""Tests for the orca-board Stop hook."""

from __future__ import annotations

import json
import re
import sys
from datetime import datetime
from pathlib import Path

import pytest
from config.agents.hooks.orca_board import (
    PROMPT_TEMPLATE,
    WORKER_PREFIX,
    Excerpt,
    build_prompt,
    claim_mark,
    codex_requests,
    codex_title,
    compose_comment,
    extract_claude,
    extract_codex,
    mark_is,
    normalize,
    read_records,
    run_hook,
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
