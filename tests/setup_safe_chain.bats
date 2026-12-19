#!/usr/bin/env bats

# Tests for setup_safe_chain in lib/setup-common.sh.

INIT_LINE='source ~/.safe-chain/scripts/init-posix.sh # Safe-chain Zsh initialization script'

setup() {
  export HOME="$BATS_TEST_TMPDIR"
  mkdir -p "$HOME/bin"
  # safe-chain と mise は呼ばれた引数を記録する stub にする。本物は .zshrc を書き換え、ネットワークを使う
  printf '#!/bin/sh\necho "$@" >> "$HOME/calls"\n' >"$HOME/bin/stub"
  chmod +x "$HOME/bin/stub"
  # shellcheck source=../lib/setup-common.sh
  . "$BATS_TEST_DIRNAME/../lib/setup-common.sh"
}

@test "setup_safe_chain: skips when safe-chain is missing" {
  PATH="/usr/bin:/bin" run setup_safe_chain
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/calls" ]
}

@test "setup_safe_chain: skips setup when .zshrc already sources the init script" {
  ln -s stub "$HOME/bin/safe-chain"
  printf '%s\n' "$INIT_LINE" >"$HOME/.zshrc"
  PATH="$HOME/bin:/usr/bin:/bin" setup_safe_chain
  [ ! -e "$HOME/calls" ]
}

@test "setup_safe_chain: runs setup when .zshrc has no active init line" {
  ln -s stub "$HOME/bin/safe-chain"
  for zshrc in "" "# $INIT_LINE" 'export PATH="$HOME/.safe-chain/bin:$PATH"'; do
    rm -f "$HOME/calls"
    printf '%s\n' "$zshrc" >"$HOME/.zshrc"
    PATH="$HOME/bin:/usr/bin:/bin" setup_safe_chain
    [ "$(cat "$HOME/calls")" = "setup --include-python" ]
  done
}

@test "setup_safe_chain: runs safe-chain through mise when mise provides it" {
  ln -s stub "$HOME/bin/mise"
  PATH="$HOME/bin:/usr/bin:/bin" setup_safe_chain
  grep -qx "exec -- safe-chain setup --include-python" "$HOME/calls"
}
