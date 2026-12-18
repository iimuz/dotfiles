#!/usr/bin/env bats

# Tests for .config/bash/xdg-base.sh.

SCRIPT="$BATS_TEST_DIRNAME/../.config/bash/xdg-base.sh"

@test "xdg-base.sh: keeps XDG_CONFIG_DIRS set by the system" {
  run env XDG_CONFIG_DIRS=/custom/xdg bash -c ". '$SCRIPT'; printf %s \"\$XDG_CONFIG_DIRS\""
  [ "$output" = "/custom/xdg" ]
}

@test "xdg-base.sh: falls back to the XDG default when XDG_CONFIG_DIRS is unset" {
  run env -u XDG_CONFIG_DIRS bash -c ". '$SCRIPT'; printf %s \"\$XDG_CONFIG_DIRS\""
  [ "$output" = "/etc/xdg" ]
}

@test "xdg-base.sh: does not grow XDG_DATA_DIRS when sourced twice" {
  run env XDG_DATA_DIRS=/custom/share bash -c ". '$SCRIPT'; a=\$XDG_DATA_DIRS; . '$SCRIPT'; [ \"\$a\" = \"\$XDG_DATA_DIRS\" ] && printf %s \"\$a\""
  [ "$output" = "/usr/local/share:/usr/share:/custom/share" ]
}

@test "xdg-base.sh: adds only the missing standard dirs to XDG_DATA_DIRS" {
  run env XDG_DATA_DIRS=/usr/share:/custom/share bash -c ". '$SCRIPT'; printf %s \"\$XDG_DATA_DIRS\""
  [ "$output" = "/usr/local/share:/usr/share:/custom/share" ]
}

@test "xdg-base.sh: falls back to the XDG default when XDG_DATA_DIRS is unset" {
  run env -u XDG_DATA_DIRS bash -c ". '$SCRIPT'; printf %s \"\$XDG_DATA_DIRS\""
  [ "$output" = "/usr/local/share:/usr/share" ]
}

@test "xdg-base.sh: does not add ~/.local/share to LD_LIBRARY_PATH" {
  run env HOME="$BATS_TEST_TMPDIR" LD_LIBRARY_PATH= bash -c "mkdir -p \$HOME/.local/share; . '$SCRIPT'; printf %s \"\$LD_LIBRARY_PATH\""
  [[ "$output" != *".local/share"* ]]
}

@test "rc-settings.sh: does not source x11.sh" {
  run grep -q x11 "$BATS_TEST_DIRNAME/../.config/rc-settings.sh"
  [ "$status" -ne 0 ]
  [ ! -e "$BATS_TEST_DIRNAME/../.config/bash/x11.sh" ]
}

@test "xdg-base.sh: works under nounset when XDG_DATA_DIRS is unset" {
  run env -u XDG_DATA_DIRS HOME="$BATS_TEST_TMPDIR" bash -uc ". '$SCRIPT'; printf %s \"\$XDG_DATA_DIRS\""
  [ "$status" -eq 0 ]
  [ "$output" = "/usr/local/share:/usr/share" ]
}

@test "xdg-base.sh: keeps /usr/local/share ahead of /usr/share when only /usr/local/share is set" {
  run env XDG_DATA_DIRS=/custom/share:/usr/local/share bash -c ". '$SCRIPT'; printf %s \"\$XDG_DATA_DIRS\""
  [ "$output" = "/custom/share:/usr/local/share:/usr/share" ]
}

@test "xdg-base.sh: inserts /usr/local/share ahead of an existing /usr/share" {
  run env XDG_DATA_DIRS=/custom/share:/usr/share bash -c ". '$SCRIPT'; printf %s \"\$XDG_DATA_DIRS\""
  [ "$output" = "/custom/share:/usr/local/share:/usr/share" ]
}

@test "xdg-base.sh: gives the same XDG_DATA_DIRS in zsh" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  run env XDG_DATA_DIRS=/custom/share:/usr/local/share zsh -fc ". '$SCRIPT'; printf %s \"\$XDG_DATA_DIRS\""
  [ "$output" = "/custom/share:/usr/local/share:/usr/share" ]
}

@test "xdg-base.sh: keeps the caller's data_dirs variable" {
  run bash -c "data_dirs=keep; . '$SCRIPT'; printf %s \"\$data_dirs\""
  [ "$output" = "keep" ]
}
