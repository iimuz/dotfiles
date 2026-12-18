#!/bin/bash
#
# Copy settings files from https://github.com/junegunn/fzf

# Guard if command does not exist.
if ! type fzf >/dev/null 2>&1; then return 0; fi

# Use fzf completion and keybindings
if [ -n "$ZSH_VERSION" ]; then _fzf_shell=zsh; else _fzf_shell=bash; fi
# The failure is checked in a condition so that a shell running with errexit does not exit.
if _fzf_init_script=$(fzf "--$_fzf_shell" 2>/dev/null); then
  eval "$_fzf_init_script"
else
  # fzf older than 0.48 (e.g. distro packages) has no --bash/--zsh; skip quietly then,
  # but show any other error such as a bad option in FZF_DEFAULT_OPTS.
  _fzf_error=$(fzf "--$_fzf_shell" 2>&1 >/dev/null) || true
  case "$_fzf_error" in
    *"unknown option: --$_fzf_shell"*) ;;
    *) printf '%s\n' "$_fzf_error" >&2 ;;
  esac
fi
unset _fzf_shell _fzf_init_script _fzf_error

# Aliases.
# Find repositories under golang directory structure
alias ffghq='cd $(find ${SOURCE_ROOT:-$HOME/src} -follow  -maxdepth ${FFGHQ_MAXDEPTH:-3} -mindepth ${FFGHQ_MINDEPTH:-3} -type d | fzf)'

# using ripgrep combined with preview
# find-in-file - usage: fif <searchTerm>
# Ref: https://github.com/junegunn/fzf/wiki/examples#searching-file-contents
fif() {
  if [ ! "$#" -gt 0 ]; then
    echo "Need a string to search for!"
    return 1
  fi
  rg --files-with-matches -i --no-messages "$1" | fzf --preview "highlight -O ansi -l {} 2> /dev/null | rg --colors 'match:bg:yellow' --ignore-case --pretty --context 10 '$1' || rg --ignore-case --pretty --context 10 '$1' {}"
}

# find in file with hidden files.
# find-in-file-with-hidden-file - usage: fifh <searchTerm>
fifh() {
  if [ ! "$#" -gt 0 ]; then
    echo "Need a string to search for!"
    return 1
  fi
  rg --hidden --files-with-matches -i --no-messages "$1" | fzf --preview "highlight -O ansi -l {} 2> /dev/null | rg --colors 'match:bg:yellow' --ignore-case --pretty --context 10 '$1' || rg --ignore-case --pretty --context 10 '$1' {}"
}

# Open the selected file with the default editor
fo() {
  local file
  file=$(fif "")
  if [ -n "$file" ]; then ${EDITOR:-vim} $file; fi
}

# Find file with hidden, and open the selected file with the default editor
foh() {
  local file
  file=$(fifh "")
  if [ -n "$file" ]; then ${EDITOR:-vim} $file; fi
}

# combine find in file and file open.
# find-in-file-and-open-it - usage: fog <searchTerm>
fog() {
  if [ ! "$#" -gt 0 ]; then
    echo "Need a string to search for!"
    return 1
  fi

  local file
  file=$(fif $@)
  if [ -n "$file" ]; then ${EDITOR:-vim} $file; fi
}

# combine find in file and file open.
# find-in-file-with-hidden-file-and-open-it - usage: fog <searchTerm>
fogh() {
  if [ ! "$#" -gt 0 ]; then
    echo "Need a string to search for!"
    return 1
  fi

  local file
  file=$(fifh $@)
  if [ -n "$file" ]; then ${EDITOR:-vim} $file; fi
}
