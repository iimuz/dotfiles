#!/usr/bin/env bash
#
# zshの設定

# Guard if shell does not zsh.
if [ -z "$ZSH_VERSION" ]; then return 0; fi

# === コマンド履歴
HISTFILE=~/.zsh_history
HISTSIZE=10000 # メモリ上の件数
# zsh が読む変数で、このファイルでは参照しない
# shellcheck disable=SC2034
SAVEHIST=10000 # ファイルに保存する件数
# SHARE_HISTORY は INC_APPEND_HISTORY と APPEND_HISTORY の動作を含むので併用しない (zsh のマニュアル)。
# APPEND_HISTORY は zsh の既定で有効なので明示的に外す
setopt SHARE_HISTORY
unsetopt APPEND_HISTORY INC_APPEND_HISTORY
setopt HIST_IGNORE_DUPS
setopt HIST_FIND_NO_DUPS
setopt HIST_IGNORE_SPACE
setopt HIST_REDUCE_BLANKS

# === コマンド補完の有効化
autoload -Uz compinit
compinit
