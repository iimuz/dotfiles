#!/bin/bash
#
# Copy settings files from https://github.com/junegunn/fzf

# Guard if command does not exist.
if ! type fzf >/dev/null 2>&1; then return 0; fi

# Use fzf completion and keybindings
if [ -n "$ZSH_VERSION" ]; then eval "$(fzf --zsh)"; else eval "$(fzf --bash)"; fi

# Aliases.
# Find repositories under golang directory structure
alias ffghq='cd $(find ${SOURCE_ROOT:-$HOME/src} -follow  -maxdepth ${FFGHQ_MAXDEPTH:-3} -mindepth ${FFGHQ_MINDEPTH:-3} -type d | fzf)'
