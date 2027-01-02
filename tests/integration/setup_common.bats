#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031 # bats の各 test は別 process で動くので、test をまたいだ変数の変更は起きない

# Tests for lib/setup-common.sh shared helper functions.

bats_require_minimum_version 1.5.0

setup() {
  # git hook の下では、これらが外側のリポジトリを指して一時リポジトリの判定を変える。
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX
  source "$BATS_TEST_DIRNAME/../../lib/setup-common.sh"
}

# --- set_bashrc ---

@test "set_bashrc: appends a line to .bashrc that loads the file when SHELL=/bin/bash" {
  local home_dir="$BATS_TEST_TMPDIR/fakehome"
  local target="$BATS_TEST_TMPDIR/dir with space/file.sh"
  mkdir -p "$home_dir" "$(dirname "$target")"
  echo 'SET_BASHRC_LOADED=yes' >"$target"
  HOME="$home_dir"
  SHELL=/bin/bash

  run set_bashrc "$target"
  [ "$status" -eq 0 ]
  [[ "$output" == *"set load setting"* ]]
  run bash -c '. "$HOME/.bashrc"; printf "%s" "${SET_BASHRC_LOADED-}"'
  [ "$output" = yes ]
}

@test "set_bashrc: appends source line to .zshrc when SHELL=/bin/zsh" {
  local home_dir="$BATS_TEST_TMPDIR/fakehome"
  mkdir -p "$home_dir"
  HOME="$home_dir"
  SHELL=/bin/zsh

  run set_bashrc "/some/file.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"set load setting"* ]]
  grep -qF "/some/file.sh" "$home_dir/.zshrc"
  # .bashrc should NOT exist
  [ ! -f "$home_dir/.bashrc" ]
}

@test "set_bashrc: calling twice does not duplicate the entry" {
  local home_dir="$BATS_TEST_TMPDIR/fakehome"
  mkdir -p "$home_dir"
  HOME="$home_dir"
  SHELL=/bin/bash

  run set_bashrc "/some/file.sh"
  [ "$status" -eq 0 ]

  run set_bashrc "/some/file.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"already setting"* ]]

  # Count occurrences: should be exactly 1
  local count
  count=$(grep -cF "/some/file.sh" "$home_dir/.bashrc")
  [ "$count" -eq 1 ]
}

# --- add_claude_mcp ---

QMD_MCP_JSON='{"type":"http","url":"http://localhost:8181/mcp","timeout":180000}'

@test "add_claude_mcp: adds the server with add-json when claude mcp get fails" {
  local bin_dir="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$bin_dir"
  local add_log="$BATS_TEST_TMPDIR/claude_add_json.log"

  # Exit 1 without any message, so the helper cannot depend on the wording.
  cat >"$bin_dir/claude" <<STUB
#!/bin/bash
if [ "\$1" = "mcp" ] && [ "\$2" = "add-json" ]; then
  printf '%s\n' "\$@" >>"$add_log"
fi
if [ "\$1" = "mcp" ] && [ "\$2" = "get" ]; then
  exit 1
fi
STUB
  chmod +x "$bin_dir/claude"
  PATH="$bin_dir:$PATH"

  # Same shell options as the setup scripts.
  run bash -c 'set -eu -o pipefail; . "$1"; add_claude_mcp "$2" "$3"; echo "after add_claude_mcp"' \
    _ "$BATS_TEST_DIRNAME/../../lib/setup-common.sh" qmd "$QMD_MCP_JSON"
  [ "$status" -eq 0 ]
  [[ "$output" == *"add claude mcp: qmd"* ]]
  [[ "$output" == *"after add_claude_mcp"* ]]

  local expected
  expected=$(printf '%s\n' mcp add-json --scope user qmd "$QMD_MCP_JSON")
  [ "$(cat "$add_log")" = "$expected" ]
}

@test "add_claude_mcp: skips when claude mcp get succeeds even if the server is down" {
  local bin_dir="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$bin_dir"
  local args_log="$BATS_TEST_TMPDIR/claude_args.log"

  cat >"$bin_dir/claude" <<STUB
#!/bin/bash
printf '%s\n' "\$@" >>"$args_log"
if [ "\$1" = "mcp" ] && [ "\$2" = "get" ]; then
  echo "qmd:"
  echo "  Scope: User config (available in all your projects)"
  echo "  Status: ✘ Failed to connect"
  exit 0
fi
STUB
  chmod +x "$bin_dir/claude"
  PATH="$bin_dir:$PATH"

  run add_claude_mcp qmd "$QMD_MCP_JSON"
  [ "$status" -eq 0 ]
  [[ "$output" == *"already exist claude mcp: qmd"* ]]
  ! grep -qx add-json "$args_log" || false
}

# --- add_codex_mcp ---

# stub の codex: mcp get / mcp list は指定の終了コードで、メッセージを出さずに終わる。
make_codex_stub() {
  local -r get_status=$1
  local -r list_status=$2
  local bin_dir="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$bin_dir"
  cat >"$bin_dir/codex" <<STUB
#!/bin/bash
case "\$1 \$2" in
  "mcp get") exit $get_status ;;
  "mcp list") exit $list_status ;;
esac
exit 0
STUB
  chmod +x "$bin_dir/codex"
  PATH="$bin_dir:$PATH"
  HOME="$BATS_TEST_TMPDIR/home"
  cfg="$HOME/.codex/config.toml"
}

# setup と同じ shell option で呼び、後ろの行まで進むことも出力で確かめられるようにする。
run_add_codex_mcp() {
  run --separate-stderr bash -c \
    'set -eu -o pipefail; . "$1"; add_codex_mcp qmd "$2"; echo "after add_codex_mcp"' \
    _ "$BATS_TEST_DIRNAME/../../lib/setup-common.sh" $'url = "http://127.0.0.1:1/mcp"\nk = 1'
}

@test "add_codex_mcp: appends the block when get fails and list succeeds" {
  make_codex_stub 1 0
  mkdir -p "$HOME/.codex"
  printf 'model_reasoning_effort = "high"\n' >"$cfg"
  run_add_codex_mcp
  [ "$status" -eq 0 ]
  [[ "$output" == *"add codex mcp: qmd"* ]]
  [[ "$output" == *"after add_codex_mcp"* ]]
  [ "$(cat "$cfg")" = $'model_reasoning_effort = "high"\n\n[mcp_servers.qmd]\nurl = "http://127.0.0.1:1/mcp"\nk = 1' ]
}

@test "add_codex_mcp: leaves config.toml unchanged when already registered" {
  make_codex_stub 0 0
  mkdir -p "$HOME/.codex"
  printf 'a = 1\n' >"$cfg"
  run_add_codex_mcp
  [ "$status" -eq 0 ]
  [[ "$output" == *"already exist codex mcp: qmd"* ]]
  [ "$(cat "$cfg")" = 'a = 1' ]
}

@test "add_codex_mcp: does not append when the config cannot be loaded" {
  make_codex_stub 1 1
  mkdir -p "$HOME/.codex"
  printf 'a = 1\n' >"$cfg"
  run_add_codex_mcp
  [ "$status" -eq 0 ]
  [[ "$output" == *"after add_codex_mcp"* ]]
  [ "$(cat "$cfg")" = 'a = 1' ]
  [[ "$stderr" == *"[mcp_servers.qmd]"* ]]
}

@test "add_codex_mcp: does not append after an inline mcp_servers table" {
  make_codex_stub 1 0
  mkdir -p "$HOME/.codex"
  printf 'mcp_servers = {}\n' >"$cfg"
  run_add_codex_mcp
  [ "$status" -eq 0 ]
  [[ "$output" == *"after add_codex_mcp"* ]]
  [ "$(cat "$cfg")" = 'mcp_servers = {}' ]
  [[ "$stderr" == *"[mcp_servers.qmd]"* ]]
}

# --- refuse_linked_worktree ---

make_primary_and_worktree() {
  git init -q "$BATS_TEST_TMPDIR/primary"
  git -C "$BATS_TEST_TMPDIR/primary" -c user.name=t -c user.email=t@example.com \
    commit -q --allow-empty -m init
  git -C "$BATS_TEST_TMPDIR/primary" worktree add -q "$BATS_TEST_TMPDIR/wt"
  PRIMARY_REAL=$(cd "$BATS_TEST_TMPDIR/primary" && pwd -P)
}

@test "refuse_linked_worktree: fails for a linked worktree and names the primary checkout" {
  make_primary_and_worktree
  cd "$BATS_TEST_TMPDIR"
  run refuse_linked_worktree "$BATS_TEST_TMPDIR/wt"
  [ "$status" -ne 0 ]
  [[ "$output" == *"linked worktree"* ]]
  [[ "$output" == *"$PRIMARY_REAL"* ]]
}

@test "refuse_linked_worktree: passes for the primary checkout even when cwd is inside a linked worktree" {
  make_primary_and_worktree
  cd "$BATS_TEST_TMPDIR/wt"
  run refuse_linked_worktree "$BATS_TEST_TMPDIR/primary"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "refuse_linked_worktree: passes for the primary checkout reached through a symlink" {
  make_primary_and_worktree
  ln -s "$BATS_TEST_TMPDIR/primary" "$BATS_TEST_TMPDIR/link"
  run refuse_linked_worktree "$BATS_TEST_TMPDIR/link"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "refuse_linked_worktree: ignores GIT_DIR and GIT_WORK_TREE from the environment" {
  make_primary_and_worktree
  GIT_DIR="$BATS_TEST_TMPDIR/primary/.git" GIT_WORK_TREE="$BATS_TEST_TMPDIR/primary" \
    run refuse_linked_worktree "$BATS_TEST_TMPDIR/wt"
  [ "$status" -ne 0 ]
  [[ "$output" == *"linked worktree"* ]]
}

@test "refuse_linked_worktree: does not trip set -euo pipefail outside a checkout" {
  mkdir "$BATS_TEST_TMPDIR/plain"
  run bash -c 'set -euo pipefail; . "$1"; refuse_linked_worktree "$2"; echo reached' _ \
    "$BATS_TEST_DIRNAME/../../lib/setup-common.sh" "$BATS_TEST_TMPDIR/plain"
  [ "$status" -eq 0 ]
  [[ "$output" == *reached* ]]
}

# --- install_docker_metadata_block ---

@test "install_docker_metadata_block: warns unless Docker reports the iptables firewall backend" {
  sudo() {
    [ "$1" = docker ] || return 0
    [ -n "$DRIVER" ] || return 1
    echo "$DRIVER"
  }
  # run は set -e を切り、docker info の失敗で止まる不具合を隠すので直接呼ぶ
  for DRIVER in iptables iptables+firewalld; do
    install_docker_metadata_block "$BATS_TEST_TMPDIR" 2>"$BATS_TEST_TMPDIR/err"
    run ! grep WARNING "$BATS_TEST_TMPDIR/err"
  done
  for DRIVER in nftables ""; do
    install_docker_metadata_block "$BATS_TEST_TMPDIR" 2>"$BATS_TEST_TMPDIR/err"
    grep WARNING "$BATS_TEST_TMPDIR/err"
  done
}
