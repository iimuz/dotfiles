#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031 # bats の各 test は別 process で動くので、test をまたいだ変数の変更は起きない

# Tests for the draft function in .config/bash/command.sh.

setup() {
  local stub_bin="$BATS_TEST_TMPDIR/bin"
  ARGS_LOG="$BATS_TEST_TMPDIR/nvim_args.log"
  mkdir -p "$stub_bin"
  cat >"$stub_bin/nvim" <<STUB
#!/bin/bash
printf '%s\n' "\$@" >"$ARGS_LOG"
STUB
  chmod +x "$stub_bin/nvim"
  PATH="$stub_bin:$PATH"
  source "$BATS_TEST_DIRNAME/../../.config/bash/command.sh"
}

@test "draft: falls back to HOME/.local/share when XDG_DATA_HOME is unset" {
  unset XDG_DATA_HOME
  export HOME="$BATS_TEST_TMPDIR/home"
  run draft
  [ "$status" -eq 0 ]
  [ -d "$HOME/.local/share/drafts" ]
  grep -Fqx "$HOME/.local/share/drafts/1.md" "$ARGS_LOG"
}

@test "draft: passes paths containing spaces as single arguments" {
  export XDG_DATA_HOME="$BATS_TEST_TMPDIR/with space"
  run draft
  [ "$status" -eq 0 ]
  grep -Fqx "$XDG_DATA_HOME/drafts/1.md" "$ARGS_LOG"
  grep -Fqx "$XDG_DATA_HOME/drafts/2.md" "$ARGS_LOG"
  grep -Fqx "$XDG_DATA_HOME/drafts/3.md" "$ARGS_LOG"
}

@test "draft: returns without opening nvim when the drafts directory cannot be created" {
  export XDG_DATA_HOME="$BATS_TEST_TMPDIR/data"
  mkdir -p "$XDG_DATA_HOME"
  touch "$XDG_DATA_HOME/drafts"
  run draft
  [ "$status" -ne 0 ]
  [ ! -e "$ARGS_LOG" ]
}
