#!/usr/bin/env bats
# shellcheck disable=SC2016 # 子 shell に渡す script を単引用符で書くため

# Tests for .config/agents/hooks/gh-identity.sh.

HOOK="$BATS_TEST_DIRNAME/../../.config/agents/hooks/gh-identity.sh"

setup() {
  # Under a git hook these point at the outer repository and would redirect `git init` there.
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX
  HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME/.config/gh-agent"
  ENV_FILE="$BATS_TEST_TMPDIR/claude_env"
  REPO="$BATS_TEST_TMPDIR/repo"
}

make_repo() {
  git init -q "$REPO"
  git -C "$REPO" remote add origin "$1"
}

run_hook() {
  run env -u CLAUDE_KEEP_GH_IDENTITY -u GIT_CONFIG_COUNT "$@" \
    HOME="$HOME" XDG_CONFIG_HOME="$HOME/.config" CLAUDE_ENV_FILE="$ENV_FILE" CLAUDE_PROJECT_DIR="$REPO" "$HOOK" </dev/null
}

# Evaluates the exports in a session that inherited the user's gh tokens, git identity, and
# the given VAR=value pairs, and checks that gh, git, and their child processes use the bot.
assert_bot_identity() {
  local exports=$1
  shift
  printf '[user]\n\tname = user\n\temail = user@example.com\n' >"$HOME/.gitconfig"
  run env -u GIT_CONFIG_COUNT -u GH_CONFIG_DIR -u GH_CONFIG_DIR_AGENT -u CLAUDE_GH_APP_SLUG \
    -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL "$@" \
    HOME="$HOME" XDG_CONFIG_HOME="$HOME/.config" GIT_CONFIG_NOSYSTEM=1 \
    GH_TOKEN=user GITHUB_TOKEN=user GH_ENTERPRISE_TOKEN=user GITHUB_ENTERPRISE_TOKEN=user \
    bash -c 'eval "$1" || exit
      printenv GH_CONFIG_DIR || echo unset
      printenv GH_CONFIG_DIR_AGENT || echo unset
      echo "${GH_TOKEN-unset} ${GITHUB_TOKEN-unset} ${GH_ENTERPRISE_TOKEN-unset} ${GITHUB_ENTERPRISE_TOKEN-unset}"
      git -C "$2" ls-remote --get-url git@github.com:iimuz/dotfiles.git
      printenv CLAUDE_GH_APP_SLUG || echo unset
      git -C "$2" var GIT_AUTHOR_IDENT | cut -d ">" -f 1
      git -C "$2" var GIT_COMMITTER_IDENT | cut -d ">" -f 1' _ "$exports" "$REPO"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "$HOME/.config/gh-agent" ]
  [ "${lines[1]}" = "$HOME/.config/gh-agent" ]
  [ "${lines[2]}" = "unset unset unset unset" ]
  [ "${lines[3]}" = "https://github.com/iimuz/dotfiles.git" ]
  local slug=${lines[4]}
  [ "$slug" != unset ]
  # GitHub names an App's bot "<slug>[bot]" with the noreply address "<id>+<slug>[bot]@...".
  [[ "${lines[5]}" == "${slug}[bot] <"*"+${slug}[bot]@users.noreply.github.com" ]]
  [ "${lines[6]}" = "${lines[5]}" ]
}

assert_skipped() {
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ ! -e "$ENV_FILE" ]
}

@test "gh-identity.sh: switches for https origin without .git suffix" {
  make_repo https://github.com/iimuz/dotfiles
  run_hook
  [ "$status" -eq 0 ]
  assert_bot_identity "$(cat "$ENV_FILE")"
}

@test "gh-identity.sh: switches for scp-like ssh origin" {
  make_repo git@github.com:iimuz/dotfiles.git
  run_hook
  [ "$status" -eq 0 ]
  assert_bot_identity "$(cat "$ENV_FILE")"
}

@test "gh-identity.sh: switches for ssh:// origin" {
  make_repo ssh://git@github.com/iimuz/dotfiles.git
  run_hook
  [ "$status" -eq 0 ]
  assert_bot_identity "$(cat "$ENV_FILE")"
}

@test "gh-identity.sh: switches when CLAUDE_KEEP_GH_IDENTITY is not 1" {
  make_repo https://github.com/iimuz/dotfiles.git
  run_hook CLAUDE_KEEP_GH_IDENTITY=0
  [ "$status" -eq 0 ]
  assert_bot_identity "$(cat "$ENV_FILE")"
  rm "$ENV_FILE"
  run_hook CLAUDE_KEEP_GH_IDENTITY=
  [ "$status" -eq 0 ]
  assert_bot_identity "$(cat "$ENV_FILE")"
}

@test "gh-identity.sh: appends without removing existing lines" {
  make_repo https://github.com/iimuz/dotfiles.git
  echo "export FOO=bar" >"$ENV_FILE"
  run_hook
  [ "$status" -eq 0 ]
  [ "$(head -n 1 "$ENV_FILE")" = "export FOO=bar" ]
  assert_bot_identity "$(cat "$ENV_FILE")"
}

@test "gh-identity.sh: indexes git config after the inherited GIT_CONFIG_COUNT" {
  make_repo https://github.com/iimuz/dotfiles.git
  local inherited=(GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=user.name GIT_CONFIG_VALUE_0=inherited)
  run_hook "${inherited[@]}"
  [ "$status" -eq 0 ]
  assert_bot_identity "$(cat "$ENV_FILE")" "${inherited[@]}"
  run env "${inherited[@]}" HOME="$HOME" GIT_CONFIG_NOSYSTEM=1 \
    bash -c '. "$1"; git -C "$2" config --get user.name' _ "$ENV_FILE" "$REPO"
  [ "$output" = "inherited" ]
}

@test "gh-identity.sh: restarts git config index on a non-numeric GIT_CONFIG_COUNT" {
  make_repo https://github.com/iimuz/dotfiles.git
  run_hook GIT_CONFIG_COUNT=abc
  [ "$status" -eq 0 ]
  assert_bot_identity "$(cat "$ENV_FILE")" GIT_CONFIG_COUNT=abc
}

rewritten_url() {
  run env HOME="$HOME" XDG_CONFIG_HOME="$HOME/.config" GIT_CONFIG_NOSYSTEM=1 \
    bash -c '. "$1"; git ls-remote --get-url "$2"' _ "$ENV_FILE" "$1"
}

@test "gh-identity.sh: rewrites personal ssh urls to https" {
  make_repo https://github.com/iimuz/dotfiles.git
  run_hook
  rewritten_url git@github.com:iimuz/dotfiles.git
  [ "$output" = "https://github.com/iimuz/dotfiles.git" ]
  rewritten_url ssh://git@github.com/iimuz/dotfiles.git
  [ "$output" = "https://github.com/iimuz/dotfiles.git" ]
}

@test "gh-identity.sh: leaves other owners' ssh urls" {
  make_repo https://github.com/iimuz/dotfiles.git
  run_hook
  rewritten_url git@github.com:someone/repo.git
  [ "$output" = "git@github.com:someone/repo.git" ]
}

@test "gh-identity.sh: skips when CLAUDE_KEEP_GH_IDENTITY=1" {
  make_repo https://github.com/iimuz/dotfiles.git
  run_hook CLAUDE_KEEP_GH_IDENTITY=1
  assert_skipped
}

@test "gh-identity.sh: skips when the agent gh config dir is missing" {
  make_repo https://github.com/iimuz/dotfiles.git
  rm -r "$HOME/.config/gh-agent"
  run_hook
  assert_skipped
}

@test "gh-identity.sh: skips for another owner" {
  make_repo https://github.com/someone/repo.git
  run_hook
  assert_skipped
}

@test "gh-identity.sh: skips for an owner sharing the prefix" {
  make_repo https://github.com/iimuz-other/repo.git
  run_hook
  assert_skipped
}

@test "gh-identity.sh: skips ssh origin of another owner" {
  make_repo git@github.com:someone/repo.git
  run_hook
  assert_skipped
}

@test "gh-identity.sh: skips outside a git repository" {
  mkdir -p "$REPO"
  run_hook
  assert_skipped
}

@test "gh-identity.sh: does nothing without CLAUDE_ENV_FILE" {
  make_repo https://github.com/iimuz/dotfiles.git
  run env -u CLAUDE_ENV_FILE -u CLAUDE_KEEP_GH_IDENTITY HOME="$HOME" \
    CLAUDE_PROJECT_DIR="$REPO" "$HOOK" </dev/null
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ ! -e "$ENV_FILE" ]
}

run_print() {
  run env -u CLAUDE_KEEP_GH_IDENTITY -u GIT_CONFIG_COUNT -u CLAUDE_ENV_FILE "$@" \
    HOME="$HOME" XDG_CONFIG_HOME="$HOME/.config" "$HOOK" --print "$REPO" </dev/null
}

@test "gh-identity.sh --print: prints exports for an origin under iimuz" {
  make_repo https://github.com/iimuz/dotfiles.git
  run_print
  [ "$status" -eq 0 ]
  assert_bot_identity "$output"
}

@test "gh-identity.sh --print: prints even when CLAUDE_KEEP_GH_IDENTITY=1" {
  make_repo https://github.com/iimuz/dotfiles.git
  run_print CLAUDE_KEEP_GH_IDENTITY=1
  [ "$status" -eq 0 ]
  assert_bot_identity "$output"
}

@test "gh-identity.sh --print: does not write CLAUDE_ENV_FILE" {
  make_repo https://github.com/iimuz/dotfiles.git
  run env -u CLAUDE_KEEP_GH_IDENTITY HOME="$HOME" CLAUDE_ENV_FILE="$ENV_FILE" "$HOOK" --print "$REPO" </dev/null
  [ "$status" -eq 0 ]
  [ ! -e "$ENV_FILE" ]
}

@test "gh-identity.sh --print: prints nothing for another owner" {
  make_repo https://github.com/other/dotfiles.git
  run_print
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "gh-identity.sh --print: fails without a directory" {
  run env HOME="$HOME" "$HOOK" --print </dev/null
  [ "$status" -ne 0 ]
}
