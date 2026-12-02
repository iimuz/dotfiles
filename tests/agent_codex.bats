#!/usr/bin/env bats

# Tests for the agent-codex function in .config/codex/codex.sh and its launcher (.config/codex/agent-codex.sh).

CODEX_SH="$BATS_TEST_DIRNAME/../.config/codex/codex.sh"
LAUNCHER="$BATS_TEST_DIRNAME/../.config/codex/agent-codex.sh"

setup() {
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX
  HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME/.config/gh-agent"
  ln -s "$BATS_TEST_DIRNAME/../.config/agents" "$HOME/.config/agents"
  REPO="$BATS_TEST_TMPDIR/repo"
}

make_repo() {
  git init -q "$REPO"
  git -C "$REPO" remote add origin "$1"
}

# Orca がペインのシェルに codex 関数を定義する状況に合わせ、codex は関数で置き換える。
# 呼び出しの後に GH_CONFIG_DIR と AWS の変数を出し、名義と AWS の切り替えが呼んだシェルに残らないことを確かめる。
run_agent_codex() {
  cd "$REPO"
  run env -u AWS_CONFIG_FILE -u GH_CONFIG_DIR -u GIT_AUTHOR_NAME -u GIT_CONFIG_COUNT HOME="$HOME" CODEX_SH="$CODEX_SH" \
    "${AGENT_SHELL:-bash}" -c '
      codex() {
        echo "GH_CONFIG_DIR=${GH_CONFIG_DIR:-}"
        echo "GIT_AUTHOR_NAME=${GIT_AUTHOR_NAME:-}"
        echo "args=$*"
        echo "AWS_CONFIG_FILE=${AWS_CONFIG_FILE:-}"
        echo "AWS_ACCESS_KEY_ID=${AWS_ACCESS_KEY_ID-unset}"
      }
      . "$CODEX_SH"
      agent-codex "$@" || exit
      echo "after=${GH_CONFIG_DIR:-}"
      echo "after_aws=${AWS_CONFIG_FILE:-} ${AWS_ACCESS_KEY_ID-unset}"
    ' agent-codex "$@"
}

# stub の出力から NAME= で始まる行を返す。stub の echo の順に依らず比べるため。
stub_line() {
  printf '%s\n' "${lines[@]}" | grep "^$1=" || true
}

# setup の後の配置に合わせてリンクを張り、codex は実行ファイルの stub にする
# (チャット形式ではシェルの関数が届かない)。引数は 1 行ずつ出し、空白を含む引数の分割を見分ける。
install_launcher() {
  mkdir -p "$HOME/.local/bin" "$HOME/.config/codex" "$BATS_TEST_TMPDIR/bin"
  ln -s "$CODEX_SH" "$HOME/.config/codex/codex.sh"
  ln -s "$LAUNCHER" "$HOME/.local/bin/agent-codex"
  cat >"$BATS_TEST_TMPDIR/bin/codex" <<'STUB'
#!/bin/sh
echo "GH_CONFIG_DIR=${GH_CONFIG_DIR:-}"
echo "GIT_AUTHOR_NAME=${GIT_AUTHOR_NAME:-}"
echo "argc=$#"
printf 'arg=%s\n' "$@"
echo "via=path"
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/codex"
}

run_launcher() {
  cd "$REPO"
  run env -u AWS_CONFIG_FILE -u GH_CONFIG_DIR -u GIT_AUTHOR_NAME -u GIT_CONFIG_COUNT HOME="$HOME" \
    PATH="${SENTINEL_DIR:+$SENTINEL_DIR:}$HOME/.local/bin:$BATS_TEST_TMPDIR/bin:$PATH" \
    "${AGENT_SHELL:-bash}" -c '"$HOME/.local/bin/agent-codex" "$@"' agent-codex "$@"
}

break_codex_sh_unreadable() {
  rm "$HOME/.config/codex/codex.sh"
}

break_codex_sh_without_function() {
  rm "$HOME/.config/codex/codex.sh"
  echo ':' >"$HOME/.config/codex/codex.sh"
  SENTINEL_DIR="$BATS_TEST_TMPDIR/sentinel"
  mkdir -p "$SENTINEL_DIR"
  printf '#!/bin/sh\necho recursed\n' >"$SENTINEL_DIR/agent-codex"
  chmod +x "$SENTINEL_DIR/agent-codex"
}

assert_launcher_stopped() {
  [ "$status" -eq 1 ]
  [[ "$output" != *"via=path"* ]]
  [[ "$output" != *"recursed"* ]]
}

@test "agent-codex: switches to the bot and passes arguments through" {
  make_repo https://github.com/iimuz/dotfiles.git
  run_agent_codex --no-daemon -c disable_paste_burst=true "do it"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "GH_CONFIG_DIR=$HOME/.config/gh-agent" ]
  [ "${lines[1]}" = "GIT_AUTHOR_NAME=iimuz-agent[bot]" ]
  [ "${lines[2]}" = "args=--no-daemon -c disable_paste_burst=true do it" ]
  [ "$(stub_line after)" = "after=" ]
}

@test "agent-codex: works the same in zsh" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  make_repo https://github.com/iimuz/dotfiles.git
  AGENT_SHELL=zsh run_agent_codex -C"$REPO" "do it"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "GH_CONFIG_DIR=$HOME/.config/gh-agent" ]
  [ "${lines[2]}" = "args=-C$REPO do it" ]
  [ "$(stub_line AWS_CONFIG_FILE)" = "AWS_CONFIG_FILE=$HOME/.aws/agent/config" ]
  [ "$(stub_line after)" = "after=" ]
}

@test "agent-codex: keeps the environment for another owner" {
  make_repo https://github.com/other/dotfiles.git
  run_agent_codex hello
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "GH_CONFIG_DIR=" ]
  [ "${lines[1]}" = "GIT_AUTHOR_NAME=" ]
  [ "${lines[2]}" = "args=hello" ]
}

@test "agent-codex: fails without starting codex when the hook script is missing" {
  make_repo https://github.com/iimuz/dotfiles.git
  rm "$HOME/.config/agents"
  run_agent_codex hello
  [ "$status" -ne 0 ]
  [[ "$output" != *"args="* ]]
}

@test "agent-codex: judges the identity by the directory given with -C" {
  make_repo https://github.com/iimuz/dotfiles.git
  OTHER="$BATS_TEST_TMPDIR/other"
  git init -q "$OTHER"
  git -C "$OTHER" remote add origin https://github.com/other/dotfiles.git
  run_agent_codex -C "$OTHER" hello
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "GH_CONFIG_DIR=" ]
  [ "${lines[2]}" = "args=-C $OTHER hello" ]
}

@test "agent-codex: judges the identity by the directory given with --cd=" {
  make_repo https://github.com/other/dotfiles.git
  MINE="$BATS_TEST_TMPDIR/mine"
  git init -q "$MINE"
  git -C "$MINE" remote add origin https://github.com/iimuz/dotfiles.git
  run_agent_codex --cd="$MINE" hello
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "GH_CONFIG_DIR=$HOME/.config/gh-agent" ]
  [ "${lines[2]}" = "args=--cd=$MINE hello" ]
}

@test "agent-codex: judges the identity by the directory given with --cd" {
  make_repo https://github.com/other/dotfiles.git
  MINE="$BATS_TEST_TMPDIR/mine"
  git init -q "$MINE"
  git -C "$MINE" remote add origin https://github.com/iimuz/dotfiles.git
  run_agent_codex --cd "$MINE" hello
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "GH_CONFIG_DIR=$HOME/.config/gh-agent" ]
  [ "${lines[2]}" = "args=--cd $MINE hello" ]
}

@test "agent-codex: judges the identity by the directory attached to -C" {
  make_repo https://github.com/iimuz/dotfiles.git
  OTHER="$BATS_TEST_TMPDIR/other"
  git init -q "$OTHER"
  git -C "$OTHER" remote add origin https://github.com/other/dotfiles.git
  run_agent_codex -C"$OTHER" hello
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "GH_CONFIG_DIR=" ]
  [ "${lines[2]}" = "args=-C$OTHER hello" ]
}

@test "agent-codex: judges the identity by the directory given with -C=" {
  make_repo https://github.com/iimuz/dotfiles.git
  OTHER="$BATS_TEST_TMPDIR/other"
  git init -q "$OTHER"
  git -C "$OTHER" remote add origin https://github.com/other/dotfiles.git
  run_agent_codex -C="$OTHER" hello
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "GH_CONFIG_DIR=" ]
  [ "${lines[2]}" = "args=-C=$OTHER hello" ]
}

@test "agent-codex: points AWS at the agent config for any owner" {
  make_repo https://github.com/other/dotfiles.git
  run_agent_codex hello
  [ "$status" -eq 0 ]
  [ "$(stub_line AWS_CONFIG_FILE)" = "AWS_CONFIG_FILE=$HOME/.aws/agent/config" ]
}

@test "agent-codex: clears inherited AWS keys only for codex" {
  make_repo https://github.com/iimuz/dotfiles.git
  export AWS_ACCESS_KEY_ID=dummy
  run_agent_codex hello
  [ "$status" -eq 0 ]
  [ "$(stub_line AWS_ACCESS_KEY_ID)" = "AWS_ACCESS_KEY_ID=unset" ]
  [ "$(stub_line after_aws)" = "after_aws= dummy" ]
}

@test "agent-codex: fails without starting codex when the aws hook fails" {
  make_repo https://github.com/iimuz/dotfiles.git
  rm "$HOME/.config/agents"
  mkdir -p "$HOME/.config/agents/hooks"
  ln -s "$BATS_TEST_DIRNAME/../.config/agents/hooks/gh-identity.sh" "$HOME/.config/agents/hooks/gh-identity.sh"
  run_agent_codex hello
  [ "$status" -ne 0 ]
  [[ "$output" != *"args="* ]]
}

@test "agent-codex launcher: switches to the bot and passes arguments through" {
  make_repo https://github.com/iimuz/dotfiles.git
  install_launcher
  run_launcher --no-daemon "do it"
  [ "$status" -eq 0 ]
  [ "$(stub_line GH_CONFIG_DIR)" = "GH_CONFIG_DIR=$HOME/.config/gh-agent" ]
  [ "$(stub_line GIT_AUTHOR_NAME)" = "GIT_AUTHOR_NAME=iimuz-agent[bot]" ]
  [ "$(stub_line argc)" = "argc=2" ]
  [ "$(stub_line arg)" = $'arg=--no-daemon\narg=do it' ]
}

@test "agent-codex launcher: works the same from zsh" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  make_repo https://github.com/iimuz/dotfiles.git
  install_launcher
  AGENT_SHELL=zsh run_launcher --no-daemon "do it"
  [ "$status" -eq 0 ]
  [ "$(stub_line GH_CONFIG_DIR)" = "GH_CONFIG_DIR=$HOME/.config/gh-agent" ]
  [ "$(stub_line GIT_AUTHOR_NAME)" = "GIT_AUTHOR_NAME=iimuz-agent[bot]" ]
  [ "$(stub_line argc)" = "argc=2" ]
  [ "$(stub_line arg)" = $'arg=--no-daemon\narg=do it' ]
}

@test "agent-codex launcher: fails without starting codex when codex.sh cannot be read" {
  make_repo https://github.com/iimuz/dotfiles.git
  install_launcher
  break_codex_sh_unreadable
  run_launcher hello
  assert_launcher_stopped
}

@test "agent-codex launcher: fails without starting codex when codex.sh cannot be read (zsh)" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  make_repo https://github.com/iimuz/dotfiles.git
  install_launcher
  break_codex_sh_unreadable
  AGENT_SHELL=zsh run_launcher hello
  assert_launcher_stopped
}

@test "agent-codex launcher: fails without calling itself when codex.sh does not define the function" {
  make_repo https://github.com/iimuz/dotfiles.git
  install_launcher
  break_codex_sh_without_function
  run_launcher hello
  assert_launcher_stopped
}

@test "agent-codex launcher: fails without calling itself when codex.sh does not define the function (zsh)" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  make_repo https://github.com/iimuz/dotfiles.git
  install_launcher
  break_codex_sh_without_function
  AGENT_SHELL=zsh run_launcher hello
  assert_launcher_stopped
}

@test "agent-codex: the function takes precedence over the launcher on PATH" {
  make_repo https://github.com/iimuz/dotfiles.git
  install_launcher
  PATH="$HOME/.local/bin:$BATS_TEST_TMPDIR/bin:$PATH" run_agent_codex hello
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "GH_CONFIG_DIR=$HOME/.config/gh-agent" ]
  [ "${lines[2]}" = "args=hello" ]
  [[ "$output" != *"via=path"* ]]
}

@test "agent-codex: the function takes precedence over the launcher on PATH (zsh)" {
  command -v zsh >/dev/null || skip "zsh is not installed"
  make_repo https://github.com/iimuz/dotfiles.git
  install_launcher
  PATH="$HOME/.local/bin:$BATS_TEST_TMPDIR/bin:$PATH" AGENT_SHELL=zsh run_agent_codex hello
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "GH_CONFIG_DIR=$HOME/.config/gh-agent" ]
  [ "${lines[2]}" = "args=hello" ]
  [[ "$output" != *"via=path"* ]]
}
