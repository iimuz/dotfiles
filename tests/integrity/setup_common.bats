#!/usr/bin/env bats
# shellcheck disable=SC2016 # 子 shell に渡す script を単引用符で書くため

# Tests for lib/setup-common.sh shared helper functions.

# --- link_agent_skills ---

run_link_agent_skills() {
  local -r shell=$1
  local -r repo="$BATS_TEST_DIRNAME/../.."
  HOME="$BATS_TEST_TMPDIR/home" run "$shell" -c 'set -eu -o pipefail; . "$1"; link_agent_skills "$2"' \
    _ "$repo/lib/setup-common.sh" "$repo"
}

@test "link_agent_skills: every tracked skill is on a list and every listed name exists" {
  local -r repo="$BATS_TEST_DIRNAME/../.."
  run_link_agent_skills bash
  [ "$status" -eq 0 ]
  [[ "$output" != *"skill not found"* ]]
  local h="$BATS_TEST_TMPDIR/home" name link missing="" seen=0
  [ -d "$h/.claude/skills" ]
  [ ! -L "$h/.claude/skills" ]
  [ -d "$h/.agents/skills" ]
  [ ! -L "$h/.agents/skills" ]
  while IFS= read -r name; do
    seen=$((seen + 1))
    if [ ! -L "$h/.claude/skills/$name" ] && [ ! -L "$h/.agents/skills/$name" ]; then
      missing="$missing $name"
    fi
  done < <(git -C "$repo" ls-files .config/agents/skills | awk -F/ 'NF >= 5 { print $4 }' | sort -u)
  # 置き場所のパスを誤ると一覧の照合が空回りして通るので、skill を 1 つ以上見たことを確かめる
  [ "$seen" -gt 0 ]
  if [ -n "$missing" ]; then
    echo "add these skills to a list in link_agent_skills (lib/setup-common.sh):$missing"
    return 1
  fi
  for link in "$h/.claude/skills"/* "$h/.agents/skills"/*; do
    [ -L "$link" ] || continue
    [ -e "$link" ]
  done
}

@test "setup scripts: call refuse_linked_worktree right after sourcing setup-common.sh" {
  local count=0 f next
  for f in "$BATS_TEST_DIRNAME"/../../setup_*.sh; do
    echo "$f"
    next=$(awk 'f && !/^[[:space:]]*(#|$)/ {gsub(/^[[:space:]]+|[[:space:]]+$/, ""); print; exit} /^\. "\$SCRIPT_DIR\/lib\/setup-common.sh"/ {f=1}' "$f")
    [ "$next" = 'refuse_linked_worktree "$SCRIPT_DIR" || exit 1' ]
    count=$((count + 1))
  done
  [ "$count" -ge 3 ]
}

# --- install_docker_metadata_block ---

@test "install_docker_metadata_block: installs the script at the path the unit runs" {
  local -r repo="$BATS_TEST_DIRNAME/../.." root="$BATS_TEST_TMPDIR/root"
  local command
  source "$repo/lib/setup-common.sh"
  sudo() {
    [ "$1" = install ] || return 0
    install -D "${@: -2:1}" "$root${*: -1}"
  }
  install_docker_metadata_block "$repo"
  command=$(sed -n 's/^ExecStart=//p' "$root"/etc/systemd/system/*.service)
  [ -n "$command" ]
  [ -f "$root$command" ]
}
