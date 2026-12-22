#!/usr/bin/env bats

# Tests for _agent_codex_target_dir in .config/codex/codex.sh.

CODEX_SH="$BATS_TEST_DIRNAME/../../.config/codex/codex.sh"

setup() {
  source "$CODEX_SH"
}

@test "target dir: defaults to the given directory" {
  run _agent_codex_target_dir base --model x "do it"
  [ "$output" = base ]
}

@test "target dir: reads every form of -C and --cd" {
  run _agent_codex_target_dir base -C "a dir" hello
  [ "$output" = "a dir" ]
  run _agent_codex_target_dir base -C"a dir" hello
  [ "$output" = "a dir" ]
  run _agent_codex_target_dir base -C="a dir" hello
  [ "$output" = "a dir" ]
  run _agent_codex_target_dir base --cd "a dir" hello
  [ "$output" = "a dir" ]
  run _agent_codex_target_dir base --cd="a dir" hello
  [ "$output" = "a dir" ]
}

@test "target dir: ignores -C and --cd after --" {
  run _agent_codex_target_dir base -C chosen -- --cd=ignored -C ignored
  [ "$output" = chosen ]
}
