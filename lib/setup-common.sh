#!/usr/bin/env bash
# Shared helper functions sourced by setup scripts.

# Create symlink if link does not exist.
# A broken symlink (target missing) is replaced; anything that exists is left alone.
function create_symlink() {
  local -r src=$1
  local -r dst=$2

  if [ -L "$dst" ] && [ ! -e "$dst" ]; then
    echo "replace broken symlink $dst"
    rm "$dst"
  fi

  if [ -e "$dst" ]; then
    echo "already exist $dst"
    return 0
  fi

  echo "symlink $src to $dst"
  mkdir -p "$(dirname "$dst")"
  ln -s "$src" "$dst"
}

# dotfiles の settings.json が宣言したキーを Claude Code の settings.json に重ね、ほかのキーは残す。
# Usage: apply_claude_settings <src> <dst>
# Claude Code は一時ファイルと rename で保存し直すので hard link は切れ、symlink だと sandbox の
# bubblewrap が起動できないので、実ファイルに書き戻す。src から消したキーは dst に残る。
# 上書きで端末の値が消えたことに気づけるよう、変わるときは差分を出す。
function apply_claude_settings() {
  local -r src=$1
  local -r dst=$2
  local -a inputs=("$src")
  local tmp

  if [ -s "$dst" ]; then
    inputs=("$dst" "$src")
  fi
  mkdir -p "$(dirname "$dst")"
  tmp=$(mktemp "$dst.XXXXXX")
  if ! jq -s 'reduce .[] as $x ({}; . * $x)' "${inputs[@]}" >"$tmp"; then
    rm "$tmp"
    return 1
  fi
  if [ -e "$dst" ]; then
    diff -u "$dst" "$tmp" || true
  fi
  mv "$tmp" "$dst"
}

# Copy src to dst only if dst does not exist.
# エージェントが書き込む設定の雛形用。link にすると端末ごとの記録が dotfiles に入る。
# -e だけだと指す先の無い symlink を無いものとみなし、その先に書いてしまう。
function create_copy() {
  local -r src=$1
  local -r dst=$2

  if [ -e "$dst" ] || [ -L "$dst" ]; then
    echo "already exist $dst"
    return 0
  fi

  echo "copy $src to $dst"
  mkdir -p "$(dirname "$dst")"
  cp "$src" "$dst"
}

# Add loading file in .bashrc or .zshrc.
function set_bashrc() {
  local -r filename="$1"

  if [[ "$SHELL" == *zsh* ]]; then
    local -r rcfile="$HOME/.zshrc"
  else
    local -r rcfile="$HOME/.bashrc"
  fi

  if grep -qF -- "$filename" "$rcfile" 2>/dev/null; then
    echo "already setting in $rcfile: $filename"
    return 0
  fi

  echo "set load setting in $rcfile: $filename"
  printf 'if [ -f "%s" ]; then . "%s"; fi\n\n' "$filename" "$filename" >>"$rcfile"
}

# Register an MCP server at Claude Code user scope unless it already exists.
# Usage: add_claude_mcp <name> <json>
# User scope definitions live in ~/.claude.json, shared with other state, so they cannot be
# distributed by symlink. Registration is detected by the exit code of `claude mcp get`
# because the not-registered message varies by environment.
function add_claude_mcp() {
  local -r name="$1"
  local -r json="$2"

  if claude mcp get "$name" >/dev/null 2>&1; then
    echo "already exist claude mcp: $name"
    return 0
  fi

  echo "add claude mcp: $name"
  claude mcp add-json --scope user "$name" "$json"
}

# rerank を使う検索は既定の 60 秒を超えるので、Claude と Codex のどちらも timeout を延ばす。
QMD_MCP_URL="http://localhost:8181/mcp"
# source した側が使う定数
# shellcheck disable=SC2034
CLAUDE_QMD_MCP_JSON='{"type":"http","url":"'$QMD_MCP_URL'","timeout":180000}'
# shellcheck disable=SC2034
CODEX_QMD_MCP_TOML=$'url = "'$QMD_MCP_URL$'"\ntool_timeout_sec = 180'

# Codex が知らない MCP サーバーだけを ~/.codex/config.toml に登録する。
# Usage: add_codex_mcp <name> <toml_body>
# `codex mcp add` は tool_timeout_sec を渡せず、登録済みの名前を上書きするので、ブロックを
# ファイルの末尾に書き足す。get は未登録でも設定が読めなくても失敗するので、list で読めることを
# 確かめてから書き足す。安全に書き足せないときは理由を stderr に出し、`set -e` の setup が
# 止まらないよう 0 で返す。
function add_codex_mcp() {
  local -r name="$1"
  local -r body="$2"
  local -r cfg="$HOME/.codex/config.toml"
  local -r heading="[mcp_servers.${name}]"

  if codex mcp get "$name" >/dev/null 2>&1; then
    echo "already exist codex mcp: $name"
    return 0
  fi

  if ! codex mcp list >/dev/null 2>&1; then
    echo "codex config cannot be loaded; add $heading to $cfg by hand" >&2
    return 0
  fi

  # インラインの `mcp_servers = {...}` の後ろに表を足すと、キーの再定義で設定全体が読めなくなる。
  if [ -e "$cfg" ] && grep -qE '^[[:space:]]*mcp_servers[[:space:]]*=' "$cfg"; then
    echo "$cfg has an inline mcp_servers table; add $heading by hand" >&2
    return 0
  fi

  echo "add codex mcp: $name"
  if [ -s "$cfg" ] && [ -n "$(tail -c 1 "$cfg")" ]; then
    printf '\n' >>"$cfg"
  fi
  printf '\n%s\n%s\n' "$heading" "$body" >>"$cfg"
}

# 1 つの張り先ディレクトリを、一覧の skill だけを skill 単位の symlink で張った状態にする。
# Usage: sync_skill_links <checkout_dir> <src_dir> <dst_dir> [<name>...]
# 片づけで消すのは checkout の中を指す symlink だけで、Orca や playwright-cli など
# ほかの道具が置いたものは消さない。一覧の名前の壊れた link は、指す先を問わず張り直す。
function sync_skill_links() {
  local -r checkout_dir=$1
  local -r src_dir=$2
  local -r dst_dir=$3
  shift 3
  local entry name target

  mkdir -p "$dst_dir"

  for entry in "$dst_dir"/*; do
    [ -L "$entry" ] || continue
    target=$(readlink "$entry")
    [[ "$target" == "$checkout_dir/"* ]] || continue
    name=$(basename "$entry")
    if [ ! -e "$entry" ] || ! _skill_listed "$name" "$@"; then
      echo "remove $entry"
      rm "$entry"
    fi
  done

  for name in "$@"; do
    if [ ! -d "$src_dir/$name" ]; then
      echo "skill not found: $src_dir/$name"
      continue
    fi
    create_symlink "$src_dir/$name" "$dst_dir/$name"
  done
  return 0
}

function _skill_listed() {
  local -r want=$1
  shift
  local n
  for n in "$@"; do
    [ "$n" = "$want" ] && return 0
  done
  return 1
}

# Claude Code と Codex が読む skill を、それぞれの一覧のとおりに張る。
# Usage: link_agent_skills <checkout_dir>
function link_agent_skills() {
  local -r checkout_dir=$1
  local -r src_dir="$checkout_dir/.config/agents/skills"

  # 新しい skill は、見せたい側の一覧に名前を足すまでどちらからも見えない。
  local -r claude_skills=(
    diagram
    gh-ops
    gh-pr-review
    git-commit
    js-page-fetch
    spec-interview
    subagent-model
    superpowers-conventions
    test-criteria
    writing-conventions
  )
  local -r codex_skills=(
    gh-ops
    git-commit
    test-criteria
    writing-conventions
  )

  sync_skill_links "$checkout_dir" "$src_dir" "$HOME/.claude/skills" "${claude_skills[@]}"
  sync_skill_links "$checkout_dir" "$src_dir" "$HOME/.agents/skills" ${codex_skills[@]+"${codex_skills[@]}"}
  return 0
}

# setup は <dir> を指す設定 (rc の source 行や symlink) を $HOME に残す。linked worktree は
# 後で消えるので正本にしてはいけない。
# --path-format=absolute は git 2.31 より前では黙って無視されるため使わず、出力を cd && pwd -P
# で絶対化する。環境の GIT_DIR などは <dir> ではなく別のリポジトリを判定させるので外す。
# Usage: refuse_linked_worktree <dir>
function refuse_linked_worktree() {
  local -r dir="$1"
  local paths git_dir common_dir
  paths=$(
    unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR CDPATH
    cd "$dir" 2>/dev/null || exit 1
    out=$(git rev-parse --git-dir --git-common-dir 2>/dev/null) || exit 1
    [ "$out" != "${out#*$'\n'}" ] || exit 1
    (cd "${out%%$'\n'*}" 2>/dev/null && pwd -P) || exit 1
    (cd "${out#*$'\n'}" 2>/dev/null && pwd -P) || exit 1
  ) || return 0
  git_dir=${paths%%$'\n'*}
  common_dir=${paths#*$'\n'}
  [ "$git_dir" = "$common_dir" ] && return 0

  echo "error: run setup from the primary checkout, not a linked worktree: $dir" >&2
  echo "primary checkout: ${common_dir%/*}" >&2
  return 1
}

# safe-chain の setup が書く初期化スクリプトの source 行が、引数のファイルにあるかを返す。
# コメントアウトした行と、PATH だけを足す行は設定済みと見なさない
function has_safe_chain_init() {
  grep -qE '^[^#]*safe-chain/scripts/' "$1" 2>/dev/null
}

# safe-chain の setup は .zshrc を書き換えるので、シェルの起動時ではなく setup スクリプトから呼ぶ。
# safe-chain は mise が入れ、setup スクリプトは mise を activate しないので mise exec で実行する。
# -C は、呼び出し元のディレクトリにある未信頼の mise.toml を読ませないために付ける
function setup_safe_chain() {
  if has_safe_chain_init "$HOME/.zshrc"; then return 0; fi
  mise -C "$HOME" exec -- safe-chain setup --include-python
}

# コンテナから metadata service への通信を拒否する script と systemd unit を入れて、すぐに適用する。
# Usage: install_docker_metadata_block <checkout_dir>
# root で動くので、一般ユーザーが書き換えられる checkout への symlink にはせず root 所有でコピーする。
function install_docker_metadata_block() {
  local -r src_dir="$1/.config/docker"
  local driver

  sudo install -o root -g root -m 755 "$src_dir/block-metadata.sh" /usr/local/sbin/docker-block-metadata
  sudo install -o root -g root -m 644 "$src_dir/docker-block-metadata.service" /etc/systemd/system/docker-block-metadata.service
  sudo systemctl daemon-reload
  sudo systemctl enable docker-block-metadata.service
  sudo systemctl start docker-block-metadata.service

  # Docker の nftables backend は DOCKER-USER を使わず、エラーも出さずに遮断が外れる。
  # docker グループへの追加は次のログインまで効かないので sudo で聞く。
  driver=$(sudo docker info -f '{{.FirewallBackend.Driver}}') || driver=unknown
  if [[ $driver != iptables* ]]; then
    echo "WARNING: Docker firewall backend is '$driver', not iptables; containers may reach the metadata service" >&2
  fi
}
