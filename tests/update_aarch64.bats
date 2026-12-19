#!/usr/bin/env bats

setup() {
  UPDATE="$BATS_TEST_DIRNAME/../update_aarch64.sh"
}

select_snaps() {
  run bash -c 'source "$1" && list_disabled_snaps' _ "$UPDATE"
}

@test "update_aarch64.sh: selects disabled snaps by the Notes column only" {
  select_snaps <<'LIST'
Name             Version   Rev    Tracking       Publisher    Notes
core20           20240111  2182   latest/stable  canonical✓   base,disabled
core20           20240416  2318   latest/stable  canonical✓   base
lxd              5.21.1    28460  5.21/stable    canonical✓   disabled
lxd              5.21.2    29351  5.21/stable    canonical✓   -
disabled-helper  1.0       12     latest/stable  someone      -
snapd            2.63      21759  latest/stable  canonical✓   snapd
LIST
  [ "$status" -eq 0 ]
  [ "$output" = $'core20 2182\nlxd 28460' ]
}

@test "update_aarch64.sh: no disabled snaps selects nothing" {
  select_snaps <<'LIST'
Name   Version  Rev   Tracking     Publisher   Notes
lxd    5.21.2   29351 5.21/stable  canonical✓  -
LIST
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}
