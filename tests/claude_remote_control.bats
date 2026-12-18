#!/usr/bin/env bats

# Tests for claude_remote_control in .config/claude/claude.sh.

SCRIPT="$BATS_TEST_DIRNAME/../.config/claude/claude.sh"

setup() {
  local stub_bin="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$stub_bin"
  cat >"$stub_bin/claude" <<'STUB'
#!/bin/bash
echo "trusted=$MISE_TRUSTED_CONFIG_PATHS"
printf 'arg=%s\n' "$@"
STUB
  chmod +x "$stub_bin/claude"
  PATH="$stub_bin:$PATH"
  WORK_DIR="$BATS_TEST_TMPDIR/work"
  mkdir -p "$WORK_DIR"
}

@test "passes the worktrees directory as trusted mise config path" {
  cd "$WORK_DIR"
  source "$SCRIPT"
  run claude_remote_control x
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "trusted=$PWD/.claude/worktrees/" ]
}

@test "overrides an existing MISE_TRUSTED_CONFIG_PATHS without changing the calling shell" {
  cd "$WORK_DIR"
  source "$SCRIPT"
  export MISE_TRUSTED_CONFIG_PATHS=/existing
  run claude_remote_control x
  [ "${lines[0]}" = "trusted=$PWD/.claude/worktrees/" ]
  # run はサブシェルで動くので、上書きの漏れはテストのシェルで直接呼んで確かめる
  claude_remote_control x >/dev/null
  [ "$MISE_TRUSTED_CONFIG_PATHS" = "/existing" ]
  unset MISE_TRUSTED_CONFIG_PATHS
  claude_remote_control x >/dev/null
  [ -z "${MISE_TRUSTED_CONFIG_PATHS+set}" ]
}

@test "names the session after the directory by default and passes the fixed flags" {
  cd "$WORK_DIR"
  source "$SCRIPT"
  run claude_remote_control
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "${lines[@]:1}")" = "$(printf '%s\n' \
    arg=remote-control arg=--name arg=work arg=--spawn arg=worktree \
    arg=--permission-mode arg=auto arg=--no-create-session-in-dir)" ]
}
