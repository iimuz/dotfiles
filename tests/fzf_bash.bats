#!/usr/bin/env bats

# Tests for .config/fzf/fzf.bash shell integration selection.

FZF_BASH="$BATS_TEST_DIRNAME/../.config/fzf/fzf.bash"

setup() {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat >"$BATS_TEST_TMPDIR/bin/fzf" <<'STUB'
#!/bin/sh
case "$1" in
  --bash) echo "FZF_INIT_SHELL=bash" ;;
  --zsh) echo "FZF_INIT_SHELL=zsh" ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/fzf"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "fzf.bash: loads the bash integration under bash" {
  run bash -c ". '$FZF_BASH'; printf %s \"\$FZF_INIT_SHELL\""
  [ "$output" = "bash" ]
}

@test "fzf.bash: loads the zsh integration under zsh" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  run zsh -fc ". '$FZF_BASH'; printf %s \"\$FZF_INIT_SHELL\""
  [ "$output" = "zsh" ]
}
