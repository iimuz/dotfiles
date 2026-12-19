#!/usr/bin/env bash

# OSC 52 を利用したクリップボードコピー関数
function osc52copy() {
  local DATA
  DATA=$(cat "$@" | base64 | tr -d '\n')
  readonly DATA

  printf "\033]52;c;%s\007" "$DATA"
}

# 送信前の下書きを 3 つ nvim のタブで開く。ファイルは nvim が最初の保存で作る
function draft() {
  local dir="${XDG_DATA_HOME:-$HOME/.local/share}/drafts"
  mkdir -p "$dir" || return
  nvim -p "$dir/1.md" "$dir/2.md" "$dir/3.md"
}
