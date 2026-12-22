# AGENTS.md

## Repository Overview

Personal dotfiles repository for cross-platform shell configuration and tool setup.
Languages: Bash, Zsh, Lua, Python (statusline.py, gh-ops scripts, tests), TOML. No Homebrew on non-macOS environments.

## Development

セットアップとコマンドは README.md の Development を見る。
変更したら `mise run format` と `mise run lint` を実行する。

## Architecture

- `.config/`: Tool configurations organized by tool name (one subdirectory per tool)
  - `.config/mise/`: Global mise configs. `setup_mac.sh` and `setup_aarch64.sh` symlink `config-common.toml`
    (tools, env, and settings shared by every platform) to `~/.config/mise/config.toml`, and
    the matching `config-{platform}.toml` (platform-only tools, settings, and env) to
    `~/.config/mise/config.local.toml`, which mise reads with higher priority
    - Never list the same tool in both files: the platform entry replaces the common one,
      options included
    - Keep the `config-` prefix: a `config.toml`, `config.<env>.toml`, `conf.d/*.toml`, or
      `mise.toml` under `.config/mise/` is loaded as project config inside this repository
    - `mise use -g` writes to `config-common.toml`; add platform-only tools to the platform
      file by hand
  - `.config/agents/`: 複数のコーディングエージェントが共有するファイルを置く。
    ツールごとに 1 ディレクトリとする規則の例外で、1 つのエージェントだけの設定はそのエージェントのディレクトリに置く。
    `AGENTS.md` は全体の指示で、各エージェントが全体の指示を読むパスに `setup_mac.sh` と `setup_aarch64.sh` がこのファイルへの symlink を張る
  - `.config/claude/`: Claude Code user settings managed as dotfiles (settings.json,
    statusline.py); distinct from `.claude/` (runtime directory used by
    the Claude Code process). `statusline.py` の用途と RunCat Neo への登録手順は docstring を見る
    - `settings.json` is not linked: `setup_mac.sh`, `setup_aarch64.sh`, `update_*.sh`, and `mise run claude:apply`
      merge its keys into the real `~/.claude/settings.json` (`apply_claude_settings`), keeping
      keys only the machine has. Keys removed here stay on the machine; `mise run claude:drift`
      shows them, leftover non-Orca hooks, and local values worth copying back
    - Do not add `hooks` to `settings.json`: Orca writes its hooks there. Hooks live in the
      `dotfiles-hooks` plugin under `marketplace/`, which `setup_mac.sh` and `setup_aarch64.sh` register
    - Do not add `theme` to `settings.json`: machines use a custom theme such as `custom:orca`,
      which `claude:apply` would reset on every update
  - Other tool configs follow the same one-directory-per-tool pattern
- `mise.toml`: Tool versions and inline task definitions
  - A machine whose personal gh config directory is not gh's default writes `GH_CONFIG_DIR`
    in each repository's `.env` (see `GH_CONFIG_DIR` in `mise.toml`)
- `docs/`: Design documents and ADRs
- `lib/`: Shared shell libraries sourced by setup scripts (e.g. `setup-common.sh`)
- `scripts/`: Scripts that `mise.toml` tasks run when the logic needs its own tests (e.g. `lint-sh.sh`)
- `tests/`: Test suites, run via `mise run test`, in one subdirectory per level that the test-criteria skill defines: `unit/`, `integration/`, `integrity/`
  - Tests of one target at two levels go in files of the same name under each directory, except Python files: pytest imports test modules by base name, so those names stay unique across directories
  - There is no end-to-end directory: the setup scripts need brew and other tools that CI cannot run
- `lefthook.yml`: Git hook definitions (see the file for the pre-commit and post-checkout jobs)
- `setup_*.sh` / `update_*.sh` / `cleanup_*.sh`: Platform-specific environment setup, update, and cleanup scripts at root

## Platform Setup Scripts

Run `setup_*.sh` from the primary checkout: from a linked worktree they stop at `refuse_linked_worktree`
(`lib/setup-common.sh`), because the `$HOME` config they write would point into the worktree and outlive it.

## CI

The CI workflow (`.github/workflows/ci.yml`) runs `mise run lint`, `mise run test`, and
`mise run format:check` as parallel jobs.
