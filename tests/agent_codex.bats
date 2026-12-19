#!/usr/bin/env bats

# Tests for the agent-codex function in .config/codex/codex.sh and its launcher (.config/codex/agent-codex.sh).

CODEX_SH="$BATS_TEST_DIRNAME/../.config/codex/codex.sh"
LAUNCHER="$BATS_TEST_DIRNAME/../.config/codex/agent-codex.sh"
AGENTS_SRC="$BATS_TEST_DIRNAME/../.config/agents"

setup() {
  HOME="$BATS_TEST_TMPDIR/home"
  HOOKS="$HOME/.config/agents/hooks"
  mkdir -p "$HOOKS"
  # 名義の判定は gh_identity.bats が守るので、STUB_BOT_DIR を受けたときだけ bot の名義を返す stub にする。
  # aws-config.sh --print はファイルを読まないので本物を使う。
  cat >"$HOOKS/gh-identity.sh" <<'STUB'
#!/bin/sh
[ "$2" = "$STUB_BOT_DIR" ] && echo 'export GH_CONFIG_DIR=bot'
exit 0
STUB
  chmod +x "$HOOKS/gh-identity.sh"
  ln -s "$AGENTS_SRC/hooks/aws-config.sh" "$HOOKS/aws-config.sh"
  WORK="$BATS_TEST_TMPDIR/work dir"
  mkdir -p "$WORK"
  export STUB_BOT_DIR="$WORK"
  source "$CODEX_SH"
  # shellcheck disable=SC2329 # スクリプトが呼ぶ codex の代わりに定義する
  codex() {
    echo "inside=${GH_CONFIG_DIR:-}/${AWS_ACCESS_KEY_ID-unset}/${AWS_CONFIG_FILE:+set}"
    printf 'arg=<%s>\n' "$@"
  }
}

replace_hook() {
  rm "$HOOKS/$1"
  printf '#!/bin/sh\n%s\n' "$2" >"$HOOKS/$1"
  chmod +x "$HOOKS/$1"
}

assert_codex_not_started() {
  run agent-codex -C "$WORK" hello
  [ "$status" -ne 0 ]
  [[ "$output" != *"inside="* ]]
}

@test "target dir: defaults to the given directory" {
  run _agent_codex_target_dir base --model x "do it"
  [ "$output" = base ]
}

@test "target dir: reads every form of -C and --cd" {
  run _agent_codex_target_dir base -C "a dir" hello
  [ "$output" = "a dir" ]
  run _agent_codex_target_dir base -C"a dir" hello
  [ "$output" = "a dir" ]
  run _agent_codex_target_dir base -C="a dir" hello
  [ "$output" = "a dir" ]
  run _agent_codex_target_dir base --cd "a dir" hello
  [ "$output" = "a dir" ]
  run _agent_codex_target_dir base --cd="a dir" hello
  [ "$output" = "a dir" ]
}

@test "target dir: ignores -C and --cd after --" {
  run _agent_codex_target_dir base -C chosen -- --cd=ignored -C ignored
  [ "$output" = chosen ]
}

# bats はテストごとに別のプロセスで動くので、run を使わずに直接呼び、呼び出し元のシェルに残る値をそのまま見る。
@test "agent-codex: runs codex with the hooks applied only inside and the arguments unchanged" {
  export GH_CONFIG_DIR=human AWS_ACCESS_KEY_ID=dummy
  unset AWS_CONFIG_FILE
  cd "$BATS_TEST_TMPDIR"

  agent-codex -C "$WORK" "do it" "" >"$BATS_TEST_TMPDIR/out"

  [ "$(cat "$BATS_TEST_TMPDIR/out")" = "$(
    echo "inside=bot/unset/set"
    printf 'arg=<%s>\n' -C "$WORK" "do it" ""
  )" ]
  [ "$GH_CONFIG_DIR" = human ]
  [ "$AWS_ACCESS_KEY_ID" = dummy ]
  [ -z "${AWS_CONFIG_FILE+set}" ]
}

@test "agent-codex: does not start codex when gh-identity.sh fails" {
  replace_hook gh-identity.sh "echo 'export GH_CONFIG_DIR=bot'; exit 7"
  assert_codex_not_started
}

@test "agent-codex: does not start codex when the gh-identity.sh output fails to apply" {
  replace_hook gh-identity.sh "echo false"
  assert_codex_not_started
}

@test "agent-codex: does not start codex when aws-config.sh fails" {
  replace_hook aws-config.sh "echo 'export AWS_CONFIG_FILE=x'; exit 7"
  assert_codex_not_started
}

@test "agent-codex: does not start codex when the aws-config.sh output fails to apply" {
  replace_hook aws-config.sh "echo false"
  assert_codex_not_started
}

# setup の後の配置に合わせ、ランチャーは本物の codex.sh と hook を読み、PATH の codex に届く
# (チャット形式ではシェルの関数が届かない)。
@test "agent-codex launcher: reaches codex on PATH through the real codex.sh and hooks" {
  rm -r "$HOME/.config/agents"
  mkdir -p "$HOME/.config/codex" "$BATS_TEST_TMPDIR/bin"
  ln -s "$AGENTS_SRC" "$HOME/.config/agents"
  ln -s "$CODEX_SH" "$HOME/.config/codex/codex.sh"
  cat >"$BATS_TEST_TMPDIR/bin/codex" <<'STUB'
#!/bin/sh
echo "inside=${AWS_ACCESS_KEY_ID-unset}/${AWS_CONFIG_FILE:+set}"
printf 'arg=<%s>\n' "$@"
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/codex"
  cd "$WORK"
  run env -u AWS_CONFIG_FILE AWS_ACCESS_KEY_ID=dummy HOME="$HOME" PATH="$BATS_TEST_TMPDIR/bin:$PATH" \
    "$LAUNCHER" "do it" ""
  [ "$status" -eq 0 ]
  [ "$output" = "$(
    echo "inside=unset/set"
    printf 'arg=<%s>\n' "do it" ""
  )" ]
}

@test "agent-codex launcher: stops when codex.sh fails to load" {
  mkdir -p "$HOME/.config/codex"
  printf '%s\n' 'agent-codex() { echo called; }' 'return 7' >"$HOME/.config/codex/codex.sh"
  run env HOME="$HOME" "$LAUNCHER" hello
  [ "$status" -ne 0 ]
  [[ "$output" != *called* ]]
}

@test "agent-codex launcher: stops without calling itself when codex.sh does not define the function" {
  mkdir -p "$HOME/.config/codex" "$BATS_TEST_TMPDIR/sentinel"
  echo ':' >"$HOME/.config/codex/codex.sh"
  printf '#!/bin/sh\necho recursed\n' >"$BATS_TEST_TMPDIR/sentinel/agent-codex"
  chmod +x "$BATS_TEST_TMPDIR/sentinel/agent-codex"
  run env HOME="$HOME" PATH="$BATS_TEST_TMPDIR/sentinel:$PATH" "$LAUNCHER" hello
  [ "$status" -ne 0 ]
  [[ "$output" != *recursed* ]]
}
