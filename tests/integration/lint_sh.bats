#!/usr/bin/env bats

# Tests for the file selection of scripts/lint-sh.sh.

setup() {
  source "$BATS_TEST_DIRNAME/../../scripts/lint-sh.sh"
  cd "$BATS_TEST_TMPDIR" || return
  git init -q
}

# 改行を含むパスの区切りを見るため、行ではなく NUL 区切りのまま、順番に依らずに比べる
assert_selected() {
  cmp <(list_shell_files | sort -z) <(printf '%s\0' "$@" | sort -z)
}

@test "list_shell_files: picks extensionless files by a bash or sh shebang" {
  printf '#!/bin/sh' >script
  printf '#!/usr/bin/env\tbash\necho\n' >.bashrc
  printf '#!/bin/zsh\n' >zshrc
  printf '#!/bin/sh\n' >notes.md
  assert_selected script .bashrc
}

@test "list_shell_files: keeps each path whole and picks shell extensions" {
  local name=$'README.md\ndemo case.bats'
  touch README.md "$name" demo.sh demo.bash
  assert_selected "$name" demo.sh demo.bash
}
