#!/usr/bin/env bats

# Tests for .config/bash/path-post-settings.sh (bash branch).

SCRIPT="$BATS_TEST_DIRNAME/../.config/bash/path-post-settings.sh"

setup() {
  # The script calls awk, so its directory must stay in PATH.
  AWK_DIR="$(dirname "$(command -v awk)")"
}

@test "path-post-settings.sh: removes duplicates without a trailing colon" {
  run env PATH="/a:$AWK_DIR:/b:/a" bash -c ". '$SCRIPT'; printf %s \"\$PATH\""
  [ "$output" = "/a:$AWK_DIR:/b" ]
}

@test "path-post-settings.sh: keeps a PATH without duplicates" {
  run env PATH="/a:$AWK_DIR:/b" bash -c ". '$SCRIPT'; printf %s \"\$PATH\""
  [ "$output" = "/a:$AWK_DIR:/b" ]
}
