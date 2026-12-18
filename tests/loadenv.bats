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
