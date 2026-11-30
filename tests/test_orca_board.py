"""Tests for the orca-board Stop hook."""

from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path

import pytest
from config.agents.hooks.orca_board import (
    PROMPT_TEMPLATE,
    Excerpt,
    build_prompt,
    codex_requests,
    codex_title,
    compose_comment,
    extract_claude,
    extract_codex,
    normalize,
    read_records,
)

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
