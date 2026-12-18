#!/bin/bash
#
# Aliases for basic command.

alias ls='ls --color=auto'

# 以前は loadenv が alias だった。alias が残ったシェルで読み直すと関数の定義行が展開されて壊れる。
unalias loadenv 2>/dev/null || true

# .env があれば読んでからコマンドを実行する。subshell で読むので .env の変数は今のシェルに残らない。
# env を通すのは、`loadenv MODE=test cmd` のような先頭の代入をコマンドに渡すため。
loadenv() {
  (
    if [ -f ./.env ]; then
      set -a
      . ./.env || exit
      set +a
    fi
    env "$@"
  )
}

if type eza >/dev/null 2>&1; then
  alias ll='eza -la'
else
  alias ll='ls -la'
fi
