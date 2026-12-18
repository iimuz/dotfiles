#!/usr/bin/env bats

# Tests for the loadenv function in .config/bash/aliases.sh.

ALIASES="$BATS_TEST_DIRNAME/../.config/bash/aliases.sh"

@test "loadenv: runs the command with a quoted value and comments in .env" {
  cd "$BATS_TEST_TMPDIR"
  printf '%s\n' '# comment' 'A="x y"' >.env
  run bash -c ". '$ALIASES'; loadenv sh -c 'printf %s \"\$A\"'"
  [ "$status" -eq 0 ]
  [ "$output" = "x y" ]
}

@test "loadenv: does not leak .env variables into the current shell" {
  cd "$BATS_TEST_TMPDIR"
  printf '%s\n' 'LOADENV_LEAK=1' >.env
  run bash -c ". '$ALIASES'; loadenv true; printf %s \"\${LOADENV_LEAK-unset}\""
  [ "$output" = "unset" ]
}

@test "loadenv: re-sourcing over the old loadenv alias defines the function" {
  cd "$BATS_TEST_TMPDIR"
  printf '%s\n' 'A=1' >.env
  run bash -c "shopt -s expand_aliases; alias loadenv='env \$(cat .env | xargs)'; . '$ALIASES'; loadenv sh -c 'printf %s \"\$A\"'"
  [ "$status" -eq 0 ]
  [ "$output" = "1" ]
}

@test "loadenv: re-sourcing over the old loadenv alias works in zsh" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  cd "$BATS_TEST_TMPDIR"
  printf '%s\n' 'A=1' >.env
  run zsh -c "alias loadenv='env \$(cat .env | xargs)'; . '$ALIASES'; loadenv sh -c 'printf %s \"\$A\"'"
  [ "$status" -eq 0 ]
  [ "$output" = "1" ]
}

@test "loadenv: runs the command when .env does not exist" {
  cd "$BATS_TEST_TMPDIR"
  run bash -c ". '$ALIASES'; loadenv printf ok"
  [ "$status" -eq 0 ]
  [ "$output" = "ok" ]
}

@test "loadenv: sourcing without the old alias keeps going under errexit in bash" {
  run bash -ec ". '$ALIASES'; type loadenv >/dev/null; printf reached"
  [ "$status" -eq 0 ]
  [ "$output" = "reached" ]
}

@test "loadenv: sourcing without the old alias keeps going under errexit in zsh" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  run zsh -fec ". '$ALIASES'; whence -w loadenv >/dev/null; printf reached"
  [ "$status" -eq 0 ]
  [ "$output" = "reached" ]
}

@test "loadenv: passes leading variable assignments to the command" {
  cd "$BATS_TEST_TMPDIR"
  run bash -c ". '$ALIASES'; loadenv MODE=test printenv MODE"
  [ "$status" -eq 0 ]
  [ "$output" = "test" ]
}

@test "loadenv: runs a command found only in the PATH that .env sets" {
  cd "$BATS_TEST_TMPDIR"
  mkdir bin
  printf '%s\n' '#!/bin/sh' 'printf venv' >bin/onlyhere
  chmod +x bin/onlyhere
  printf 'PATH=%s\n' "$BATS_TEST_TMPDIR/bin" >.env
  run bash -c ". '$ALIASES'; loadenv onlyhere"
  [ "$status" -eq 0 ]
  [ "$output" = "venv" ]
}

@test "loadenv: runs a command found only in the PATH that .env sets in zsh" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  cd "$BATS_TEST_TMPDIR"
  mkdir bin
  printf '%s\n' '#!/bin/sh' 'printf venv' >bin/onlyhere
  chmod +x bin/onlyhere
  printf 'PATH=%s\n' "$BATS_TEST_TMPDIR/bin" >.env
  run zsh -fc ". '$ALIASES'; loadenv onlyhere"
  [ "$status" -eq 0 ]
  [ "$output" = "venv" ]
}
