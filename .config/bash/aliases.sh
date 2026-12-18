#!/bin/bash
#
# Aliases for basic command.

alias ls='ls --color=auto'

# .env を読んでコマンドを実行する。subshell で読むので .env の変数は今のシェルに残らない。
loadenv() {
  (
    set -a
    . ./.env || exit
    set +a
    "$@"
  )
}

if type eza >/dev/null 2>&1; then
  alias ll='eza -la'
else
  alias ll='ls -la'
fi
