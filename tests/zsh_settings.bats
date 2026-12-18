#!/usr/bin/env bats

# Tests for .config/zsh/zsh-settings.sh.

SCRIPT="$BATS_TEST_DIRNAME/../.config/zsh/zsh-settings.sh"

setup() {
  command -v zsh >/dev/null || skip "zsh is not installed"
}

# -f と一時的な HOME で、ユーザーの zsh の設定を読まず、本物の .zcompdump を書き換えない
run_zsh() {
  run env HOME="$BATS_TEST_TMPDIR" ZDOTDIR="$BATS_TEST_TMPDIR" zsh -f -c "$1"
}

@test "zsh-settings.sh: sets SHARE_HISTORY without the append options" {
  run_zsh "setopt INC_APPEND_HISTORY; . '$SCRIPT'; for o in sharehistory appendhistory incappendhistory; do [[ -o \$o ]] && echo \"\$o=on\" || echo \"\$o=off\"; done"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "sharehistory=on" ]
  [ "${lines[1]}" = "appendhistory=off" ]
  [ "${lines[2]}" = "incappendhistory=off" ]
}

@test "zsh-settings.sh: skips duplicates when searching history" {
  run_zsh ". '$SCRIPT'; [[ -o histfindnodups ]] && echo on"
  [ "$output" = "on" ]
}

@test "zsh-settings.sh: leaves prompt setup to starship" {
  run grep -E "promptinit|prompt walters|starship" "$SCRIPT"
  [ "$status" -ne 0 ]
}
