#!/usr/bin/env bats
# shellcheck disable=SC2016 # 子 shell に渡す script を単引用符で書くため

# Tests for lib/setup-common.sh shared helper functions.

setup() {
  source "$BATS_TEST_DIRNAME/../../lib/setup-common.sh"
}

# --- create_symlink ---

@test "create_symlink: creates a symlink from src to dst" {
  local src="$BATS_TEST_TMPDIR/src_file"
  local dst="$BATS_TEST_TMPDIR/dst_link"
  echo "content" >"$src"

  run create_symlink "$src" "$dst"
  [ "$status" -eq 0 ]
  [[ "$output" == *"symlink"* ]]
  [ -L "$dst" ]
  [ "$(readlink "$dst")" = "$src" ]
}

@test "create_symlink: replaces a broken symlink at dst" {
  local src="$BATS_TEST_TMPDIR/src_file"
  local dst="$BATS_TEST_TMPDIR/broken_link"
  echo "content" >"$src"
  ln -s "$BATS_TEST_TMPDIR/missing_target" "$dst"

  run create_symlink "$src" "$dst"
  [ "$status" -eq 0 ]
  [ -L "$dst" ]
  [ "$(readlink "$dst")" = "$src" ]
}

@test "create_symlink: keeps a symlink that points to an existing file" {
  local src="$BATS_TEST_TMPDIR/src_file"
  local other="$BATS_TEST_TMPDIR/other_file"
  local dst="$BATS_TEST_TMPDIR/live_link"
  echo "content" >"$src"
  echo "other" >"$other"
  ln -s "$other" "$dst"

  run create_symlink "$src" "$dst"
  [ "$status" -eq 0 ]
  [[ "$output" == *"already exist"* ]]
  [ "$(readlink "$dst")" = "$other" ]
}

@test "create_symlink: auto-creates missing parent directories of dst" {
  local src="$BATS_TEST_TMPDIR/src_file"
  local dst="$BATS_TEST_TMPDIR/a/b/c/dst_link"
  echo "content" >"$src"

  run create_symlink "$src" "$dst"
  [ "$status" -eq 0 ]
  [ -L "$dst" ]
  [ "$(readlink "$dst")" = "$src" ]
}

@test "create_symlink: returns 0 and does not link into an existing directory at dst" {
  local src="$BATS_TEST_TMPDIR/src_dir"
  local dst="$BATS_TEST_TMPDIR/existing_dir"
  mkdir "$src" "$dst"

  run create_symlink "$src" "$dst"
  [ "$status" -eq 0 ]
  [[ "$output" == *"already exist"* ]]
  [ ! -L "$dst" ]
  [ ! -e "$dst/src_dir" ]
}

@test "create_symlink: returns 0 and keeps an existing regular file at dst" {
  local src="$BATS_TEST_TMPDIR/src_file"
  local dst="$BATS_TEST_TMPDIR/dst_file"
  echo "content" >"$src"
  echo "existing" >"$dst"

  run create_symlink "$src" "$dst"
  [ "$status" -eq 0 ]
  [[ "$output" == *"already exist"* ]]
  [ ! -L "$dst" ]
  [ "$(cat "$dst")" = "existing" ]
}

# --- apply_claude_settings ---

# Reads a file's inode number. Portable across GNU stat (Linux, `-c`) and
# BSD stat (macOS, `-f`).
get_inode() {
  stat -c %i "$1" 2>/dev/null || stat -f %i "$1"
}

@test "apply_claude_settings: creates a missing dst and its parents from src" {
  local src="$BATS_TEST_TMPDIR/src.json"
  local dst="$BATS_TEST_TMPDIR/a/b/settings.json"
  echo '{"model":"opus","env":{"A":"1"}}' >"$src"

  run apply_claude_settings "$src" "$dst"
  [ "$status" -eq 0 ]
  [ "$(jq -cS . "$dst")" = '{"env":{"A":"1"},"model":"opus"}' ]
}

@test "apply_claude_settings: keeps keys and nested keys that only dst has" {
  local src="$BATS_TEST_TMPDIR/src.json"
  local dst="$BATS_TEST_TMPDIR/settings.json"
  echo '{"env":{"R":"repo"}}' >"$src"
  echo '{"remoteControlAtStartup":true,"env":{"L":"local"},"hooks":{"Stop":[{"hooks":[]}]}}' >"$dst"

  run apply_claude_settings "$src" "$dst"
  [ "$status" -eq 0 ]
  [ "$(jq -cS . "$dst")" = '{"env":{"L":"local","R":"repo"},"hooks":{"Stop":[{"hooks":[]}]},"remoteControlAtStartup":true}' ]
}

@test "apply_claude_settings: src wins for the keys it declares and replaces arrays" {
  local src="$BATS_TEST_TMPDIR/src.json"
  local dst="$BATS_TEST_TMPDIR/settings.json"
  echo '{"model":"opus","permissions":{"allow":["c"]}}' >"$src"
  echo '{"model":"sonnet","permissions":{"allow":["a","b"],"defaultMode":"auto"}}' >"$dst"

  run apply_claude_settings "$src" "$dst"
  [ "$status" -eq 0 ]
  [ "$(jq -cS . "$dst")" = '{"model":"opus","permissions":{"allow":["c"],"defaultMode":"auto"}}' ]
}

@test "apply_claude_settings: fails and leaves dst alone when dst is not JSON" {
  local src="$BATS_TEST_TMPDIR/src.json"
  local dst="$BATS_TEST_TMPDIR/dir/settings.json"
  mkdir -p "$BATS_TEST_TMPDIR/dir"
  echo '{"model":"opus"}' >"$src"
  echo '{"model":' >"$dst"

  run apply_claude_settings "$src" "$dst"
  [ "$status" -ne 0 ]
  [ "$(cat "$dst")" = '{"model":' ]
  [ "$(ls "$BATS_TEST_TMPDIR/dir")" = "settings.json" ]
}

# --- create_copy ---

@test "create_copy: copies src to a missing dst and creates its parents" {
  local src="$BATS_TEST_TMPDIR/src_file"
  local dst="$BATS_TEST_TMPDIR/a/b/dst_file"
  echo "content" >"$src"

  run create_copy "$src" "$dst"
  [ "$status" -eq 0 ]
  [ ! -L "$dst" ]
  [ "$(cat "$dst")" = "content" ]
  [ "$(get_inode "$src")" != "$(get_inode "$dst")" ]
}

@test "create_copy: keeps an existing dst" {
  local src="$BATS_TEST_TMPDIR/src_file"
  local dst="$BATS_TEST_TMPDIR/dst_file"
  echo "content" >"$src"
  echo "existing" >"$dst"

  run create_copy "$src" "$dst"
  [ "$status" -eq 0 ]
  [[ "$output" == *"already exist"* ]]
  [ "$(cat "$dst")" = "existing" ]
}

@test "create_copy: does not write through a dangling symlink at dst" {
  local src="$BATS_TEST_TMPDIR/src_file"
  local target="$BATS_TEST_TMPDIR/missing_target"
  local dst="$BATS_TEST_TMPDIR/dst_link"
  echo "content" >"$src"
  ln -s "$target" "$dst"

  run create_copy "$src" "$dst"
  [ "$status" -eq 0 ]
  [[ "$output" == *"already exist"* ]]
  [ ! -e "$target" ]
}

# --- sync_skill_links ---

# fixture: checkout / src (alpha, beta) / dst の変数を作る
make_skill_fixture() {
  checkout="$BATS_TEST_TMPDIR/checkout"
  src="$checkout/.config/agents/skills"
  dst="$BATS_TEST_TMPDIR/home/.claude/skills"
  mkdir -p "$src/alpha" "$src/beta" "$(dirname "$dst")"
  : >"$src/alpha/SKILL.md"
  : >"$src/beta/SKILL.md"
}

run_sync() {
  run bash -c 'set -eu -o pipefail; . "$1"; shift; sync_skill_links "$@"' \
    _ "$BATS_TEST_DIRNAME/../../lib/setup-common.sh" "$checkout" "$src" "$dst" "$@"
}

@test "sync_skill_links: creates dst dir and links only the listed names" {
  make_skill_fixture
  run_sync alpha
  [ "$status" -eq 0 ]
  [ -d "$dst" ]
  [ ! -L "$dst" ]
  [ "$(readlink "$dst/alpha")" = "$src/alpha" ]
  [ ! -e "$dst/beta" ]
}

@test "sync_skill_links: removes only its own links for names not listed and its own broken links" {
  make_skill_fixture
  mkdir -p "$dst" "$BATS_TEST_TMPDIR/elsewhere/orca-cli" "${checkout}2/sib" "$dst/synced" "$dst/playwright-cli"
  ln -s "$src/beta" "$dst/beta"
  ln -s "$checkout/x/gone" "$dst/gone"
  ln -s "$BATS_TEST_TMPDIR/elsewhere/orca-cli" "$dst/orca-cli"
  ln -s "$BATS_TEST_TMPDIR/nowhere" "$dst/ext-broken"
  ln -s "${checkout}2/sib" "$dst/sib"
  ln -s "../rel-target" "$dst/rel"
  : >"$dst/file.txt"
  run_sync alpha
  [ "$status" -eq 0 ]
  [ ! -L "$dst/beta" ]
  [ ! -L "$dst/gone" ]
  [ -f "$src/beta/SKILL.md" ]
  [ "$(readlink "$dst/orca-cli")" = "$BATS_TEST_TMPDIR/elsewhere/orca-cli" ]
  [ "$(readlink "$dst/ext-broken")" = "$BATS_TEST_TMPDIR/nowhere" ]
  [ "$(readlink "$dst/sib")" = "${checkout}2/sib" ]
  [ "$(readlink "$dst/rel")" = "../rel-target" ]
  [ -d "$dst/synced" ]
  [ ! -L "$dst/synced" ]
  [ -d "$dst/playwright-cli" ]
  [ ! -L "$dst/playwright-cli" ]
  [ -f "$dst/file.txt" ]
}

@test "sync_skill_links: keeps an existing directory that has a listed name" {
  make_skill_fixture
  mkdir -p "$dst/alpha"
  : >"$dst/alpha/marker"
  run_sync alpha
  [ "$status" -eq 0 ]
  [ ! -L "$dst/alpha" ]
  [ -f "$dst/alpha/marker" ]
}

@test "sync_skill_links: relinks a same-name broken symlink that points outside the checkout" {
  make_skill_fixture
  mkdir -p "$dst"
  ln -s "$BATS_TEST_TMPDIR/deleted-worktree/.config/agents/skills/alpha" "$dst/alpha"
  run_sync alpha
  [ "$status" -eq 0 ]
  [ "$(readlink "$dst/alpha")" = "$src/alpha" ]
}

@test "sync_skill_links: warns, continues, and removes its own link when a listed skill is missing" {
  make_skill_fixture
  mkdir -p "$dst"
  ln -s "$src/ghost" "$dst/ghost"
  run_sync ghost alpha
  [ "$status" -eq 0 ]
  [[ "$output" == *"skill not found"* ]]
  [ ! -e "$dst/ghost" ]
  [ ! -L "$dst/ghost" ]
  [ -L "$dst/alpha" ]
}

# --- has_safe_chain_init ---

@test "has_safe_chain_init: finds the init line that safe-chain setup writes" {
  printf '%s\n' 'source ~/.safe-chain/scripts/init-posix.sh # Safe-chain Zsh initialization script' >"$BATS_TEST_TMPDIR/zshrc"
  has_safe_chain_init "$BATS_TEST_TMPDIR/zshrc"
}

@test "has_safe_chain_init: rejects a missing file, a commented-out init line, and a PATH-only line" {
  run has_safe_chain_init "$BATS_TEST_TMPDIR/missing"
  [ "$status" -ne 0 ]
  for line in '# source ~/.safe-chain/scripts/init-posix.sh' 'export PATH="$HOME/.safe-chain/bin:$PATH"'; do
    printf '%s\n' "$line" >"$BATS_TEST_TMPDIR/zshrc"
    run has_safe_chain_init "$BATS_TEST_TMPDIR/zshrc"
    [ "$status" -ne 0 ]
  done
}

# --- install_docker_metadata_block ---

@test "install_docker_metadata_block: warns unless Docker reports the iptables firewall backend" {
  sudo() {
    [ "$1" = docker ] || return 0
    [ -n "$DRIVER" ] || return 1
    echo "$DRIVER"
  }
  for DRIVER in iptables iptables+firewalld; do
    run install_docker_metadata_block "$BATS_TEST_TMPDIR"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
  done
  # run は set -e を切り、docker info の失敗で止まる不具合を隠すので直接呼ぶ
  for DRIVER in nftables ""; do
    install_docker_metadata_block "$BATS_TEST_TMPDIR" 2>"$BATS_TEST_TMPDIR/err"
    grep -q WARNING "$BATS_TEST_TMPDIR/err"
  done
}
