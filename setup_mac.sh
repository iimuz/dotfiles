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

# === Require homebrew
if [ ! -x /opt/homebrew/bin/brew ]; then
  echo "Homebrew is required. Install it first: https://brew.sh/" >&2
  exit 1
fi

# 各種設定ファイルの配置もしくは読み込み設定
set_bashrc "$CONFIG_PATH/rc-settings.sh"

# === bash
if type bash >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.inputrc" "$HOME/.inputrc"
fi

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
# === gh
if type gh >/dev/null 2>&1; then
  gh extension install github/gh-actions-lock
  gh extension install github/gh-stack
fi
# === git
if type git >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.gitconfig" "$HOME/.gitconfig"
  create_symlink "$SCRIPT_DIR/.config/git/ignore" "$HOME/.config/git/ignore"
  create_symlink "$SCRIPT_DIR/.config/git/credential-gh-helper" "$HOME/.local/bin/credential-gh-helper"
fi
# === ghostty
create_symlink "$SCRIPT_DIR/.config/ghostty/config" "$HOME/.config/ghostty/config"
# === herdr
if type herdr >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/herdr/config.toml" "$HOME/.config/herdr/config.toml"
fi
# === lazygit
if type lazygit >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/lazygit/config.yml" "$HOME/.config/lazygit/config.yml"
fi
# === mise
if type mise >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/mise/config-common.toml" "$HOME/.config/mise/config.toml"
  create_symlink "$SCRIPT_DIR/.config/mise/config-mac.toml" "$HOME/.config/mise/config.local.toml"
  # create_symlink は既存のリンクを張り替えないので、リンクが共通のファイル以外を指していると共通のツールが読み込まれない
  if [ "$(readlink "$HOME/.config/mise/config.toml")" != "$SCRIPT_DIR/.config/mise/config-common.toml" ]; then
    echo "WARNING: ~/.config/mise/config.toml does not link to config-common.toml; remove it and rerun" >&2
  fi
  # 呼び出し元のディレクトリにある未信頼の mise.toml を読ませず、グローバルの設定だけでツールを解決する
  mise -C "$HOME" install
fi
# === safe-chain
if type mise >/dev/null 2>&1; then setup_safe_chain; fi
# === neovim
if type nvim >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/nvim" "$HOME/.config/nvim"
  # create_symlink "$SCRIPT_DIR/.config/nvim/mcphub" "$HOME/.config/mcphub"
fi
# === orca
# Brewfile の cask が入れる CLI の名前は、Linux の deb と違って orca である
if type orca >/dev/null 2>&1; then
  # mac には skill の update 手順を置かない。Orca アプリが自身の更新の後とウィンドウを開いたときに、手を入れていない copy を同梱版に置き換える
  orca skills install --skill orca-cli --skill orchestration
fi
# === vifm
if type vifm >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/vifm/vifmrc" "$HOME/.config/vifm/vifmrc"
fi
# === vim
if type vim >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/vim/init.vim" "$HOME/.vimrc"
  create_symlink "$SCRIPT_DIR/.config/vim" "$HOME/.config/vim"
fi
# === vivify
if type vivify-server >/dev/null 2>&1; then
  create_symlink "$SCRIPT_DIR/.config/vivify" "$HOME/.config/vivify"
fi
