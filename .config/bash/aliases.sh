#!/bin/bash
#
# Aliases for basic command.

alias ls='ls --color=auto'

if type eza >/dev/null 2>&1; then
  alias ll='eza -la'
else
  alias ll='ls -la'
fi
