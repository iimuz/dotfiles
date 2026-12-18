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
