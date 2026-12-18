#!/bin/bash
#
# Claude code settings.

if ! type claude >/dev/null 2>&1; then return 0; fi

function claude_remote_control() {
  local name="${1:-$(basename "$PWD")}"

  # remote control は .claude/worktrees/ の下に worktree を作り、mise は信頼していない場所の mise.toml を読まないため。
  MISE_TRUSTED_CONFIG_PATHS="$PWD/.claude/worktrees/" claude remote-control \
    --name "$name" \
    --spawn worktree \
    --permission-mode auto \
    --no-create-session-in-dir
}

# remote control が作った worktree と bridge ブランチは自動で消えないため、定期的にここで削除する。
function claude_remote_cleanup() {
  echo "Cleaning up Claude Code session artifacts..."

  git worktree list | grep ".claude/worktrees" | awk '{print $1}' | while read -r wt_path; do
    echo "Removing worktree: $wt_path"
    # ここでは、 git lock も正常に開放されていないため強制的に削除
    git worktree remove -f -f "$wt_path"
  done

  git for-each-ref --format='%(refname:short)' 'refs/heads/bridge-*' | xargs -r git branch -D

  git worktree prune
  echo "Cleanup complete."
}
