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

# using ripgrep combined with preview
# find-in-file - usage: fif <searchTerm>
# -e keeps a term starting with a dash (e.g. --help) from being read as an option.
# The term goes to the preview through the environment so that quotes in it cannot break the preview command.
# Ref: https://github.com/junegunn/fzf/wiki/examples#searching-file-contents
fif() {
  if [ ! "$#" -gt 0 ]; then
    echo "Need a string to search for!"
    return 1
  fi
  rg --files-with-matches -i --no-messages -e "$1" | FIF_TERM="$1" fzf --preview 'rg --ignore-case --pretty --context 10 -e "$FIF_TERM" {}'
}

# find in file with hidden files.
# find-in-file-with-hidden-file - usage: fifh <searchTerm>
fifh() {
  if [ ! "$#" -gt 0 ]; then
    echo "Need a string to search for!"
    return 1
  fi
  rg --hidden --files-with-matches -i --no-messages -e "$1" | FIF_TERM="$1" fzf --preview 'rg --ignore-case --pretty --context 10 -e "$FIF_TERM" {}'
}

# Open the selected file with the default editor
fo() {
  local file
  file=$(fif "")
  if [ -n "$file" ]; then ${EDITOR:-vim} "$file"; fi
}

# Find file with hidden, and open the selected file with the default editor
foh() {
  local file
  file=$(fifh "")
  if [ -n "$file" ]; then ${EDITOR:-vim} "$file"; fi
}

# combine find in file and file open.
# find-in-file-and-open-it - usage: fog <searchTerm>
fog() {
  if [ ! "$#" -gt 0 ]; then
    echo "Need a string to search for!"
    return 1
  fi

  local file
  file=$(fif "$@")
  if [ -n "$file" ]; then ${EDITOR:-vim} "$file"; fi
}

# combine find in file and file open.
# find-in-file-with-hidden-file-and-open-it - usage: fog <searchTerm>
fogh() {
  if [ ! "$#" -gt 0 ]; then
    echo "Need a string to search for!"
    return 1
  fi

  local file
  file=$(fifh "$@")
  if [ -n "$file" ]; then ${EDITOR:-vim} "$file"; fi
}
