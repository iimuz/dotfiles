#!/usr/bin/env bats

setup() {
  source "$BATS_TEST_DIRNAME/../../update_mac.sh"
  STAMP_FILE="$BATS_TEST_TMPDIR/stamp"
  # shellcheck disable=SC2329 # スクリプトが呼ぶ date の代わりに定義する
  date() { echo 1700000000; }
}

@test "update_mac.sh: weekly cleanup is due without a stamp" {
  run weekly_cleanup_due
  [ "$status" -eq 0 ]
}

@test "update_mac.sh: weekly cleanup is due with a corrupt stamp" {
  echo not-a-number >"$STAMP_FILE"
  run weekly_cleanup_due
  [ "$status" -eq 0 ]
}

@test "update_mac.sh: weekly cleanup is due with a leading-zero stamp" {
  echo 01699913600 >"$STAMP_FILE"
  run weekly_cleanup_due
  [ "$status" -eq 0 ]
}

@test "update_mac.sh: weekly cleanup is not due 1 second before 7 days" {
  echo 1699395201 >"$STAMP_FILE"
  run weekly_cleanup_due
  [ "$status" -eq 1 ]
}

@test "update_mac.sh: weekly cleanup is due at exactly 7 days" {
  echo 1699395200 >"$STAMP_FILE"
  run weekly_cleanup_due
  [ "$status" -eq 0 ]
}
