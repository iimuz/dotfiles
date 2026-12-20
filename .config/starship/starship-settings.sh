#!/usr/bin/env bash
#
# starshipの設定ファイル。

# === Guard if command does not exist.
if ! type starship >/dev/null 2>&1; then return 0; fi

if [ -n "$ZSH_VERSION" ]; then
  # promptinit のテーマ (Ubuntu の ~/.zshrc の雛形にある prompt adam1 など) は precmd で PS1 を毎回書き換える
  if type prompt >/dev/null 2>&1; then prompt off; fi
  eval "$(starship init zsh)"
else
  eval "$(starship init bash)"
fi
