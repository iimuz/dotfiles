#!/usr/bin/env bash
#
# Linux (aarch64) のパッケージとツールを更新し、不要なファイルを掃除する。

# 無効な snap の判定は Notes 列だけで行う。名前に disabled を含む snap を消さないため。
list_disabled_snaps() {
  awk 'NR > 1 && $NF ~ /(^|,)disabled(,|$)/ { print $1, $3 }'
}

# テストが source して list_disabled_snaps だけを呼べるよう、ここから先の更新は直接実行したときだけ動かす。
[[ ${BASH_SOURCE[0]} == "$0" ]] || return 0

# source した側のシェルにオプションを残さないよう、ガードの後で設定する。
set -eu
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
. "$SCRIPT_DIR/lib/setup-common.sh"

# mise は今のディレクトリの mise.toml からツールを解決する。
# 呼び出し元に未インストールのバージョンを固定したものや未信頼のものがあると、更新が止まるため。
cd "$HOME"

sudo apt-get update
# apt upgrade と同じく、新しい依存パッケージを要する更新 (カーネルのメタパッケージなど) を保留しないため。
sudo apt-get upgrade -y --with-new-pkgs
sudo apt-get clean
sudo apt-get autoremove -y

if type gh >/dev/null 2>&1; then
  # リポジトリの mise.toml が .env から GH_CONFIG_DIR を個人の gh の設定に解決するよう、リポジトリで実行する。
  mise -C "$SCRIPT_DIR" exec -- gh extension upgrade --all
fi

if type mise >/dev/null 2>&1; then
  mise self-update -y
  mise install
  mise prune -y
  mise cache clear -y
fi

# deb は自動更新されないので最新の release を入れ直す
if type orca-ide >/dev/null 2>&1 && type gh >/dev/null 2>&1; then
  orca_deb=$(mktemp --suffix=.deb)
  mise -C "$SCRIPT_DIR" exec -- gh release download -R stablyai/orca -p 'orca-ide_*_arm64.deb' -O "$orca_deb" --clobber
  sudo apt-get install -y "$orca_deb"
  rm -f "$orca_deb"
  # install 済みの skill だけが更新される
  orca-ide skills update --all
fi

if type claude >/dev/null 2>&1; then
  claude plugin marketplace update cursor-plugins
  claude plugin update pstack@cursor-plugins
  mise -C "$SCRIPT_DIR" run claude:apply
fi

if type claude >/dev/null 2>&1 && type playwright-cli >/dev/null 2>&1; then
  playwright-cli install --skills --global
  playwright-cli install-browser chromium --with-deps
fi

# 失敗するとここで止まるので、ツールの更新の後に置く。
if type docker >/dev/null 2>&1; then install_docker_metadata_block "$SCRIPT_DIR"; fi

# root が要る掃除は更新の後に置く。snapd の自動更新と重なって snap remove が失敗しても、ツールの更新を止めないため。
sudo journalctl --vacuum-size=500M

# 一覧を先に変数へ取り出すのは、snap list を読みながら同じ snap を消さないため。
if type snap >/dev/null 2>&1; then
  disabled_snaps=$(snap list --all | list_disabled_snaps)
  while read -r name rev; do
    if [ -n "$name" ]; then
      sudo snap remove "$name" --revision="$rev"
    fi
  done <<<"$disabled_snaps"
fi
