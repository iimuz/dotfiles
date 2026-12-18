#!/bin/bash
#
# Common settings for bash.

# Set bash_history setting.
export HISTCONTROL=ignoreboth:erasedups
if [ -z "$ZSH_VERSION" ]; then
  shopt -u histappend
fi
save_history="history -n; history -w; history -c; history -r"
if [[ ";$PROMPT_COMMAND;" != *";$save_history;"* ]]; then
  export PROMPT_COMMAND="$save_history; $PROMPT_COMMAND"
fi
