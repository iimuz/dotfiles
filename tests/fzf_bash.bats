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

@test "fzf.bash: skips the integration when fzf lacks the shell option" {
  cat >"$BATS_TEST_TMPDIR/bin/fzf" <<'STUB'
#!/bin/sh
echo "unknown option: $1" >&2
exit 2
STUB
  run bash -c ". '$FZF_BASH' 2>&1; printf 'status=%s' \"\$?\""
  [ "$output" = "status=0" ]
}

@test "fzf.bash: errexit shell keeps going when fzf lacks the shell option" {
  cat >"$BATS_TEST_TMPDIR/bin/fzf" <<'STUB'
#!/bin/sh
echo "unknown option: $1" >&2
exit 2
STUB
  run bash -ec ". '$FZF_BASH' 2>&1; printf 'reached'"
  [ "$status" -eq 0 ]
  [ "$output" = "reached" ]
}

@test "fzf.bash: errexit zsh keeps going when fzf lacks the shell option" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  cat >"$BATS_TEST_TMPDIR/bin/fzf" <<'STUB'
#!/bin/sh
echo "unknown option: $1" >&2
exit 2
STUB
  run zsh -fec ". '$FZF_BASH' 2>&1; printf 'reached'"
  [ "$status" -eq 0 ]
  [ "$output" = "reached" ]
}

@test "fzf.bash: shows other fzf errors instead of hiding them" {
  cat >"$BATS_TEST_TMPDIR/bin/fzf" <<'STUB'
#!/bin/sh
echo "unknown option: --bogus" >&2
exit 2
STUB
  run bash -c ". '$FZF_BASH' 2>&1"
  [ "$output" = "unknown option: --bogus" ]
}
