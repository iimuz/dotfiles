#!/usr/bin/env bats

# Tests for .config/zsh/zsh-settings.sh.

SCRIPT="$BATS_TEST_DIRNAME/../.config/zsh/zsh-settings.sh"

setup() {
  command -v zsh >/dev/null || skip "zsh is not installed"
}

@test "zsh-settings.sh: sets SHARE_HISTORY without the append options" {
  run zsh -c ". '$SCRIPT'; setopt"
  [[ "$output" == *sharehistory* ]]
  [[ "$output" != *incappendhistory* ]]
  [[ "$output" != *appendhistory* ]]
}

@test "zsh-settings.sh: leaves prompt setup to starship" {
  run grep -E "promptinit|prompt walters|starship" "$SCRIPT"
  [ "$status" -ne 0 ]
}
