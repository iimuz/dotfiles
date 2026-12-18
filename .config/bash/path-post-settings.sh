#!/usr/bin/env bash
#
# パスの重複削除を実行する。

if [ -n "$ZSH_VERSION" ]; then # zshの場合
  typeset -U path PATH
else # zshではないのでawkで重複削除
  # awk の ORS=: で末尾に残る ':' を除く。PATH の空要素はカレントディレクトリ扱いになるため
  _dedup_path=$(printf %s "$PATH" | awk -v RS=: -v ORS=: '!arr[$0]++')
  export PATH="${_dedup_path%:}"
  unset _dedup_path
fi
