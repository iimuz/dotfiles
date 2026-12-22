#!/usr/bin/env bats
# shellcheck disable=SC2119,SC2120 # run_hook の引数は env への追加の環境変数で省略できる

# Tests for .config/agents/hooks/aws-config.sh.

HOOK="$BATS_TEST_DIRNAME/../../.config/agents/hooks/aws-config.sh"

setup() {
  HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  ENV_FILE="$BATS_TEST_TMPDIR/claude_env"
}

run_hook() {
  run env -u AWS_CONFIG_FILE "$@" HOME="$HOME" CLAUDE_ENV_FILE="$ENV_FILE" "$HOOK" </dev/null
}

@test "aws-config.sh: keeps lines already in CLAUDE_ENV_FILE" {
  echo "export FOO='bar'" >"$ENV_FILE"
  run_hook
  [ "$status" -eq 0 ]
  [ "$(head -n 1 "$ENV_FILE")" = "export FOO='bar'" ]
  run bash -c '. "$1"; echo "$AWS_CONFIG_FILE"' _ "$ENV_FILE"
  [ "$output" = "$HOME/.aws/agent/config" ]
}

@test "aws-config.sh: does nothing without CLAUDE_ENV_FILE" {
  run env -u CLAUDE_ENV_FILE HOME="$HOME" "$HOOK" </dev/null
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ ! -e "$ENV_FILE" ]
}

@test "aws-config.sh --print: prints the same exports" {
  run env -u CLAUDE_ENV_FILE HOME="$HOME" "$HOOK" --print </dev/null
  [ "$status" -eq 0 ]
  run env -u AWS_CONFIG_FILE AWS_ACCESS_KEY_ID=dummy AWS_SECRET_ACCESS_KEY=dummy AWS_SESSION_TOKEN=dummy AWS_SECURITY_TOKEN=dummy AWS_CREDENTIAL_EXPIRATION=dummy \
    bash -c 'eval "$1" || exit
    echo "${AWS_ACCESS_KEY_ID-unset} ${AWS_SECRET_ACCESS_KEY-unset} ${AWS_SESSION_TOKEN-unset} ${AWS_SECURITY_TOKEN-unset} ${AWS_CREDENTIAL_EXPIRATION-unset} $(printenv AWS_CONFIG_FILE)"' _ "$output"
  [ "$status" -eq 0 ]
  [ "$output" = "unset unset unset unset unset $HOME/.aws/agent/config" ]
}

@test "aws-config.sh: sourcing the exports clears inherited AWS keys" {
  run_hook
  run env -u AWS_CONFIG_FILE bash -c 'export AWS_ACCESS_KEY_ID=dummy AWS_SECRET_ACCESS_KEY=dummy AWS_SESSION_TOKEN=dummy AWS_SECURITY_TOKEN=dummy AWS_CREDENTIAL_EXPIRATION=dummy
    . "$1"
    echo "${AWS_ACCESS_KEY_ID-unset} ${AWS_SECRET_ACCESS_KEY-unset} ${AWS_SESSION_TOKEN-unset} ${AWS_SECURITY_TOKEN-unset} ${AWS_CREDENTIAL_EXPIRATION-unset} $(printenv AWS_CONFIG_FILE)"' _ "$ENV_FILE"
  [ "$output" = "unset unset unset unset unset $HOME/.aws/agent/config" ]
}

@test "aws-config.sh: quotes a HOME that contains a space" {
  HOME="$BATS_TEST_TMPDIR/my home"
  mkdir -p "$HOME"
  run_hook
  run bash -c '. "$1"; echo "$AWS_CONFIG_FILE"' _ "$ENV_FILE"
  [ "$output" = "$BATS_TEST_TMPDIR/my home/.aws/agent/config" ]
}

@test "aws-config.sh: quotes a HOME that contains a single quote" {
  HOME="$BATS_TEST_TMPDIR/it's home"
  mkdir -p "$HOME"
  run_hook
  run bash -c '. "$1"; echo "$AWS_CONFIG_FILE"' _ "$ENV_FILE"
  [ "$status" -eq 0 ]
  [ "$output" = "$BATS_TEST_TMPDIR/it's home/.aws/agent/config" ]
}
