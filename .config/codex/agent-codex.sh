#!/usr/bin/env bash
#
# Orca のチャット形式などシェルを通さない起動から、関数 agent-codex に入る。
source "$HOME/.config/codex/codex.sh" || exit 1
declare -F agent-codex >/dev/null || {
  echo "agent-codex: $HOME/.config/codex/codex.sh does not define agent-codex" >&2
  exit 1
}
agent-codex "$@"
