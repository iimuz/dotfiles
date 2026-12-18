#!/usr/bin/env bash
#
# Mise settings
# see: <https://github.com/jdx/mise>

if ! type mise >/dev/null 2>&1; then return 0; fi

if [ "$ZSH_VERSION" != "" ]; then
  eval "$(mise activate zsh)"
else
  eval "$(mise activate bash)"
fi
