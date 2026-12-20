#!/usr/bin/env bats

# Tests for .config/starship/starship-settings.sh.

SCRIPT="$BATS_TEST_DIRNAME/../.config/starship/starship-settings.sh"

setup() {
  command -v zsh >/dev/null || skip "zsh is not installed"
  # starship の本物の init は端末や設定に左右されるので、呼ばれたことだけを記録する stub に置き換える
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat >"$BATS_TEST_TMPDIR/bin/starship" <<'EOF'
#!/bin/sh
echo "starship_init_shell=$2"
EOF
  chmod +x "$BATS_TEST_TMPDIR/bin/starship"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  export HOME="$BATS_TEST_TMPDIR"
}

@test "starship-settings.sh: removes the precmd hook of a promptinit theme set before it in zsh" {
  run zsh -fc "autoload -Uz promptinit; promptinit; prompt adam1
    . '$SCRIPT'
    print -r -- \"hooks=\$precmd_functions init=\$starship_init_shell\""
  [ "$status" -eq 0 ]
  [[ "$output" != *prompt_adam1_precmd* ]]
  [[ "$output" == *"init=zsh"* ]]
}
