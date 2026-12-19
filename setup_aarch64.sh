#!/usr/bin/env bash
# Setup script.

set -eu
set -o pipefail

# === 共通パスの設定
SCRIPT_DIR=
SCRIPT_DIR=$(
  cd "$(dirname "${BASH_SOURCE:-0}")"
  pwd
)
readonly SCRIPT_DIR
readonly CONFIG_PATH=$SCRIPT_DIR/.config

# Load shared helper functions
. "$SCRIPT_DIR/lib/setup-common.sh"
refuse_linked_worktree "$SCRIPT_DIR" || exit 1

# Installが確認できていないツール
# - eza
# apt でインストールするとバージョンが古い場合があるので mise でツール類は管理する
sudo apt-get install -y --no-install-recommends \
  build-essential \
  rsync \
  vim \
  unzip \
  zsh
# プロセス監視 (mise になく github で pre-build binary も配布していない)
sudo apt-get install -y --no-install-recommends htop
# ファイラー (github で aarch64 linux 向けの pre-build binary を配布していない)
sudo apt-get install -y --no-install-recommends vifm
# ssh agent の管理
sudo apt-get install -y --no-install-recommends keychain
# password manager
sudo apt-get install -y --no-install-recommends gnupg pass
# mise から tree sitter cli の cargo build でパッケージが不足するため
sudo apt-get install -y --no-install-recommends libclang-dev
# claude code で sandbox 機能を利用するための前提条件
sudo apt-get install -y --no-install-recommends bubblewrap socat
# qmd で cpu only の環境で vulkan でビルドしようとして失敗するのでビルドだけ成功させる
sudo apt-get install -y --no-install-recommends libvulkan-dev glslc vulkan-tools

# 各種設定ファイルの配置もしくは読み込み設定
set_bashrc "$CONFIG_PATH/rc-settings.sh"

# === [mise](https://github.com/jdx/mise)
# インストーラーは mise を ~/.local/bin に置くが、新しい環境ではまだ PATH に無い
if ! type mise >/dev/null 2>&1; then
  curl https://mise.run | sh
  export PATH="$HOME/.local/bin:$PATH"
fi
if type mise >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/mise/config-common.toml" "$HOME/.config/mise/config.toml"
  create_symlink "$SCRIPT_DIR/.config/mise/config-linux.toml" "$HOME/.config/mise/config.local.toml"
  # create_symlink は既存のリンクを張り替えないので、リンクが共通のファイル以外を指していると共通のツールが読み込まれない
  if [ "$(readlink "$HOME/.config/mise/config.toml")" != "$SCRIPT_DIR/.config/mise/config-common.toml" ]; then
    echo "WARNING: ~/.config/mise/config.toml does not link to config-common.toml; remove it and rerun" >&2
  fi
  # 呼び出し元のディレクトリにある未信頼の mise.toml を読ませず、グローバルの設定だけでツールを解決する
  mise -C "$HOME" install
fi
# === safe-chain
if type mise >/dev/null 2>&1; then setup_safe_chain; fi

# === agents
create_symlink "$SCRIPT_DIR/.config/agents" "$HOME/.config/agents"
link_agent_skills "$SCRIPT_DIR"

# === claude
if type claude >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/agents/AGENTS.md" "$HOME/.claude/CLAUDE.md"
  apply_claude_settings "$SCRIPT_DIR/.config/claude/settings.json" "$HOME/.claude/settings.json"
  create_symlink "$SCRIPT_DIR/.config/claude/statusline.py" "$HOME/.claude/statusline.py"
  create_symlink "$SCRIPT_DIR/.config/sandbox-runtime/.srt-settings.json" "$HOME/.srt-settings.json"

  # Setup MCP
  # qmd の rerank を使う検索は HTTP の MCP の既定の 60 秒を超えるので timeout を延ばす
  add_claude_mcp qmd '{"type":"http","url":"http://localhost:8181/mcp","timeout":180000}'
  # AWS MCP Server はドキュメントを引くためだけに使う。アカウントは aws-config.sh の read-only プロファイルで
  # Bash の aws から読むので、--read-only で run_script を隠す。--skip-auth は資格情報の無い端末でも起動させる
  add_claude_mcp aws-mcp '{"type":"stdio","command":"mcp-proxy-for-aws-cli","args":["https://aws-mcp.us-east-1.api.aws/mcp","--read-only","--skip-auth"]}'

  # Setup Plugins
  claude plugins install --scope user gopls-lsp
  claude plugins install --scope user lua-lsp
  claude plugins install --scope user pyright-lsp
  claude plugins install --scope user rust-analyzer-lsp
  claude plugins install --scope user typescript-lsp
  claude plugins install --scope user superpowers@claude-plugins-official

  claude plugin marketplace add "cursor/plugins"
  claude plugin install "pstack@cursor-plugins"
  # marketplace のパスは端末ごとに違うので、settings.json では宣言せず setup で登録する
  claude plugin marketplace add "$SCRIPT_DIR/.config/claude/marketplace"
  claude plugin install "dotfiles-hooks@iimuz-dotfiles"

  # Setup playwright-cli skills
  # 同梱スキルは CLI のバージョンに連動するため、リポジトリで管理せず毎回生成する
  if type playwright-cli >/dev/null 2>&1; then
    playwright-cli install --skills --global
    # Linux には Google Chrome がないので playwright 管理の chromium を使う
    playwright-cli install-browser chromium --with-deps
  fi
fi
# === codex
if type codex >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/codex/codex.sh" "$HOME/.config/codex/codex.sh"
  create_symlink "$SCRIPT_DIR/.config/codex/agent-codex.sh" "$HOME/.local/bin/agent-codex"
  create_symlink "$SCRIPT_DIR/.config/agents/AGENTS.md" "$HOME/.codex/AGENTS.md"
  create_copy "$SCRIPT_DIR/.config/codex/config.toml" "$HOME/.codex/config.toml"
  add_codex_mcp qmd "$CODEX_QMD_MCP_TOML"
  # symlink の .rules は Codex が読まないので写す
  create_copy "$SCRIPT_DIR/.config/codex/rules/dotfiles.rules" "$HOME/.codex/rules/dotfiles.rules"
fi
# === docker
if ! type docker >/dev/null 2>&1; then
  curl -fsSL https://get.docker.com | sudo sh
  sudo usermod -aG docker "$(whoami)"
fi
# === gh
if type gh >/dev/null 2>&1; then
  gh extension install github/gh-stack
fi
# === git
if type git >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.gitconfig" "$HOME/.gitconfig"
  create_symlink "$SCRIPT_DIR/.config/git/ignore" "$HOME/.config/git/ignore"
  create_symlink "$SCRIPT_DIR/.config/git/credential-gh-helper" "$HOME/.local/bin/credential-gh-helper"
fi
# === gpg
if type gpg >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/gnupg/gpg-agent.conf" "$HOME/.gnupg/gpg-agent.conf"
fi
# === herdr
if type herdr >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/herdr/config.toml" "$HOME/.config/herdr/config.toml"
fi
# === lazygit
if type lazygit >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/lazygit/config.yml" "$HOME/.config/lazygit/config.yml"
fi
# === neovim
if type nvim >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/nvim" "$HOME/.config/nvim"
fi
# === orca
# mise と apt に無い。headless で使う orca-ide CLI は deb の postinst が /usr/bin に置く
if ! type orca-ide >/dev/null 2>&1 && type gh >/dev/null 2>&1; then
  orca_deb=$(mktemp --suffix=.deb)
  gh release download -R stablyai/orca -p 'orca-ide_*_arm64.deb' -O "$orca_deb" --clobber
  sudo apt-get install -y "$orca_deb"
  rm -f "$orca_deb"
fi
if type orca-ide >/dev/null 2>&1; then
  # ペアリング用リンクにはこのポートがそのまま入り、mac は同じ番号で ssh の LocalForward を張る。
  # mac の orca アプリが既定の 6768 を使うとぶつかるので別の番号にする。
  # bind は指定しない。loopback で始まり、`orca-ide pair --mobile` か、ネットワーク越しにつながった
  # 端末があると全 interface で待ち受ける。tailscale の IP に絞ると `orca-ide pair` が失敗する。
  # 公開 IP を持つ VM なので、公開アドレスからの接続はどんな場合も断る
  orca-ide serve service install --port 6790 --refuse-public
  # ログアウトしても service を止めない
  loginctl enable-linger "$(whoami)"
  # skill は CLI のバージョンに合わせて生成させる
  orca-ide skills install --skill orca-cli --skill orchestration
fi
# === starship
if ! type starship >/dev/null 2>&1; then curl -sS https://starship.rs/install.sh | sudo sh; fi
# === tailscale
# see: <https://tailscale.com/download/linux>
if ! type tailscale >/dev/null 2>&1; then curl -fsSL https://tailscale.com/install.sh | sh; fi
# === vifm
if type vifm >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/vifm/vifmrc" "$HOME/.config/vifm/vifmrc"
fi
# === vim
if type vim >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/vim/init.vim" "$HOME/.vimrc"
  create_symlink "$SCRIPT_DIR/.config/vim" "$HOME/.config/vim"
fi
# === zsh
if type zsh >/dev/null 2>&1; then
  sudo chsh -s "$(which zsh)" "$(whoami)"
fi
