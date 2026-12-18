#!/bin/bash
#
# Setting for XDG BASE.

export XDG_CACHE_HOME=$HOME/.cache
export XDG_CONFIG_DIRS=${XDG_CONFIG_DIRS:-/etc/xdg}
export XDG_CONFIG_HOME=$HOME/.config
# 足りない標準ディレクトリは、もう一方の標準ディレクトリの隣に置き、/usr/local/share を /usr/share より優先させる
data_dirs=":${XDG_DATA_DIRS:+$XDG_DATA_DIRS:}"
if [[ $data_dirs != *":/usr/share:"* ]]; then
  if [[ $data_dirs == *":/usr/local/share:"* ]]; then
    data_dirs=${data_dirs/:\/usr\/local\/share:/:\/usr\/local\/share:\/usr\/share:}
  else
    data_dirs=":/usr/share$data_dirs"
  fi
fi
if [[ $data_dirs != *":/usr/local/share:"* ]]; then
  data_dirs=${data_dirs/:\/usr\/share:/:\/usr\/local\/share:\/usr\/share:}
fi
data_dirs=${data_dirs#:}
data_dirs=${data_dirs%:}
export XDG_DATA_DIRS=$data_dirs
unset data_dirs
export XDG_DATA_HOME=$HOME/.local/share

local_bin=$HOME/.local/bin
if [ -d $local_bin ]; then
  if [[ ":$PATH:" != *":$local_bin:"* ]]; then
    export PATH=$local_bin:$PATH
  fi
fi

local_lib=$HOME/.local/lib
if [ -d $local_lib ]; then
  if [[ ":$LD_LIBRARY_PATH:" != *":$local_lib:"* ]]; then
    export LD_LIBRARY_PATH=$local_lib:$LD_LIBRARY_PATH
  fi
fi
