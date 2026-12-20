#!/usr/bin/env bash
#
# パスの重複削除を実行する。

if [ -n "$ZSH_VERSION" ]; then # zshの場合
  # zsh では path が PATH と連動する配列で、typeset -U で重複を削除する
  # shellcheck disable=SC2034
  typeset -U path PATH
else # zshではないのでawkで重複削除
  # PATH の空要素はカレントディレクトリ扱いになるため、増やしも減らしもしない。
  # awk は末尾の区切りの後の空要素を読まないので、入力に ':' を足して読ませ、
  # ORS=: で出力の末尾に付く ':' を 1 つだけ除く
  _dedup_path=$(printf '%s:' "$PATH" | awk -v RS=: -v ORS=: '!arr[$0]++')
  export PATH="${_dedup_path%:}"
  unset _dedup_path
fi
