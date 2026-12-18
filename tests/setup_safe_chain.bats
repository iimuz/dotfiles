#!/usr/bin/env bats

@test "npm.sh: does not run safe-chain setup at shell startup" {
  run grep -q "safe-chain" "$BATS_TEST_DIRNAME/../.config/node/npm.sh"
  [ "$status" -ne 0 ]
}

@test "setup scripts run safe-chain setup" {
  for f in setup_mac.sh setup_aarch64.sh; do
    grep -q "setup_safe_chain" "$BATS_TEST_DIRNAME/../$f"
  done
}

@test "setup_safe_chain: skips when safe-chain is missing" {
  run env PATH="/usr/bin:/bin" HOME="$BATS_TEST_TMPDIR" bash -c ". '$BATS_TEST_DIRNAME/../lib/setup-common.sh'; setup_safe_chain"
  [ "$status" -eq 0 ]
}

@test "setup_safe_chain: runs setup only when .zshrc has no safe-chain entry" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\necho "$@" >> "$HOME/calls"\n' >"$BATS_TEST_TMPDIR/bin/safe-chain"
  chmod +x "$BATS_TEST_TMPDIR/bin/safe-chain"
  run env PATH="$BATS_TEST_TMPDIR/bin:/usr/bin:/bin" HOME="$BATS_TEST_TMPDIR" bash -c ". '$BATS_TEST_DIRNAME/../lib/setup-common.sh'; setup_safe_chain; echo safe-chain >> \$HOME/.zshrc; setup_safe_chain"
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "setup --include-python" ]
}

@test "setup_safe_chain: runs safe-chain through mise when mise provides it" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\necho "$@" >> "$HOME/calls"\n' >"$BATS_TEST_TMPDIR/bin/mise"
  chmod +x "$BATS_TEST_TMPDIR/bin/mise"
  run env PATH="$BATS_TEST_TMPDIR/bin:/usr/bin:/bin" HOME="$BATS_TEST_TMPDIR" bash -c ". '$BATS_TEST_DIRNAME/../lib/setup-common.sh'; setup_safe_chain"
  [ "$status" -eq 0 ]
  grep -qx "exec -- safe-chain setup --include-python" "$BATS_TEST_TMPDIR/calls"
}

@test "setup scripts install mise tools before safe-chain setup" {
  for f in setup_mac.sh setup_aarch64.sh; do
    install_line=$(grep -n "^ *mise install$" "$BATS_TEST_DIRNAME/../$f" | cut -d: -f1)
    setup_line=$(grep -n "setup_safe_chain" "$BATS_TEST_DIRNAME/../$f" | cut -d: -f1)
    [ -n "$install_line" ]
    [ "$install_line" -lt "$setup_line" ]
  done
}

@test "setup scripts run mise install and safe-chain setup outside the caller's directory" {
  for f in setup_mac.sh setup_aarch64.sh; do
    grep -B1 -E "^ +mise install$" "$BATS_TEST_DIRNAME/../$f" | grep -qE '^ +cd "\$HOME"$'
  done
}

@test "setup_aarch64.sh: puts the mise installer's bin dir on PATH" {
  grep -A1 "curl https://mise.run | sh" "$BATS_TEST_DIRNAME/../setup_aarch64.sh" | grep -qF 'export PATH="$HOME/.local/bin:$PATH"'
}

@test "setup_safe_chain: runs setup when .zshrc has only a commented-out safe-chain entry" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\necho "$@" >> "$HOME/calls"\n' >"$BATS_TEST_TMPDIR/bin/safe-chain"
  chmod +x "$BATS_TEST_TMPDIR/bin/safe-chain"
  printf '  # source ~/.safe-chain/scripts/init-posix.sh\n' >"$BATS_TEST_TMPDIR/.zshrc"
  run env PATH="$BATS_TEST_TMPDIR/bin:/usr/bin:/bin" HOME="$BATS_TEST_TMPDIR" bash -c ". '$BATS_TEST_DIRNAME/../lib/setup-common.sh'; setup_safe_chain"
  [ "$(cat "$BATS_TEST_TMPDIR/calls")" = "setup --include-python" ]
}
