#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031 # bats の各 test は別 process で動くので、test をまたいだ変数の変更は起きない

# Tests for .config/bash/xdg-base.sh.

SCRIPT="$BATS_TEST_DIRNAME/../.config/bash/xdg-base.sh"

setup() {
  # 実行ユーザーの ~/.local/bin と ~/.local/lib に左右されないようにする
  export HOME="$BATS_TEST_TMPDIR"
}

@test "xdg-base.sh: keeps XDG_CONFIG_DIRS set by the system" {
  export XDG_CONFIG_DIRS=/custom/xdg
  . "$SCRIPT"
  [ "$XDG_CONFIG_DIRS" = "/custom/xdg" ]
}

@test "xdg-base.sh: falls back to the XDG default when XDG_CONFIG_DIRS is unset" {
  unset XDG_CONFIG_DIRS
  . "$SCRIPT"
  [ "$XDG_CONFIG_DIRS" = "/etc/xdg" ]
}

@test "xdg-base.sh: falls back to the XDG default when XDG_DATA_DIRS is unset" {
  unset XDG_DATA_DIRS
  . "$SCRIPT"
  [ "$XDG_DATA_DIRS" = "/usr/local/share:/usr/share" ]
}

@test "xdg-base.sh: does not grow XDG_DATA_DIRS when sourced twice" {
  export XDG_DATA_DIRS=/custom/share
  . "$SCRIPT"
  . "$SCRIPT"
  [ "$XDG_DATA_DIRS" = "/usr/local/share:/usr/share:/custom/share" ]
}

@test "xdg-base.sh: inserts /usr/local/share ahead of an existing /usr/share" {
  export XDG_DATA_DIRS=/custom/share:/usr/share
  . "$SCRIPT"
  [ "$XDG_DATA_DIRS" = "/custom/share:/usr/local/share:/usr/share" ]
}

@test "xdg-base.sh: keeps /usr/local/share ahead of /usr/share when only /usr/local/share is set" {
  export XDG_DATA_DIRS=/custom/share:/usr/local/share
  . "$SCRIPT"
  [ "$XDG_DATA_DIRS" = "/custom/share:/usr/local/share:/usr/share" ]
}

@test "xdg-base.sh: works under nounset when XDG_DATA_DIRS is unset" {
  # nounset を bats のプロセスに持ち込まないよう、別の bash で確かめる
  run env -u XDG_DATA_DIRS bash -uc ". '$SCRIPT'; printf %s \"\$XDG_DATA_DIRS\""
  [ "$status" -eq 0 ]
  [ "$output" = "/usr/local/share:/usr/share" ]
}

@test "xdg-base.sh: keeps the caller's data_dirs variable" {
  data_dirs=keep
  . "$SCRIPT"
  [ "$data_dirs" = "keep" ]
}
