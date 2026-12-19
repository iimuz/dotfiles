#!/usr/bin/env bats
# shellcheck disable=SC2016 # 検査させるスクリプトを単引用符でそのまま書くため

# Tests for the file selection of the lint:sh task in mise.toml.

bats_require_minimum_version 1.5.0

setup() {
  local root="$BATS_TEST_DIRNAME/.."
  PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ"
  # mise.toml 全体を写すと [tools] の導入が走るので、lint:sh の task だけを取り出す。
  awk '/^\[tasks\."lint:sh"\]/ { on = 1; print; next } on && /^\[/ { exit } on' \
    "$root/mise.toml" >"$PROJ/mise.toml"
  grep -q 'shellcheck' "$PROJ/mise.toml"
  cp "$root/.shellcheckrc" "$PROJ/.shellcheckrc"
  export MISE_TRUSTED_CONFIG_PATHS="$PROJ"
  # 利用者の state を汚さないよう、mise の state を一時のディレクトリに向ける。
  export MISE_STATE_DIR="$BATS_TEST_TMPDIR/state"
  cd "$PROJ" || return
  git init -q
}

lint() {
  run --separate-stderr mise run lint:sh
}

@test "lint:sh: checks an extensionless sh script as POSIX sh" {
  printf '#!/bin/sh\na=(1 2)\necho "${a[0]}"\n' >script
  lint
  [ "$status" -ne 0 ]
  [[ "$stderr$output" == *SC3030* ]]
}

@test "lint:sh: passes a file name with a space as one argument" {
  printf '#!/usr/bin/env bats\n\n@test "ok" {\n  echo $1\n}\n' >"demo case.bats"
  lint
  [ "$status" -ne 0 ]
  [[ "$stderr$output" == *"demo case.bats"*SC2086* ]]
}

@test "lint:sh: checks a file name that git would quote" {
  printf '#!/usr/bin/env bats\n\n@test "ok" {\n  echo $1\n}\n' >'demo"case.bats'
  lint
  [ "$status" -ne 0 ]
  [[ "$stderr$output" == *'demo"case.bats'*SC2086* ]]
}

@test "lint:sh: keeps a file name with a newline as one path" {
  printf 'plain text\n' >README.md
  printf '#!/usr/bin/env bats\n\n@test "ok" {\n  echo $1\n}\n' >"$(printf 'README.md\nscript.bats')"
  lint
  [ "$status" -ne 0 ]
  [[ "$stderr$output" == *SC2086* ]]
  [[ "$stderr$output" != *SC2148* ]]
}

@test "lint:sh: picks up a shebang that separates env and bash with a tab" {
  printf '#!/usr/bin/env\tbash\necho $1\n' >script
  lint
  [ "$status" -ne 0 ]
  [[ "$stderr$output" == *SC2086* ]]
}

@test "lint:sh: checks an extensionless dotfile by its shebang" {
  printf '#!/bin/bash\necho $1\n' >.bashrc
  lint
  [ "$status" -ne 0 ]
  [[ "$stderr$output" == *SC2086* ]]
}

@test "lint:sh: skips a tracked file deleted from the working tree" {
  printf '#!/usr/bin/env bats\n\n@test "ok" {\n  true\n}\n' >notify.bats
  git add notify.bats
  rm notify.bats
  lint
  [ "$status" -eq 0 ]
}
