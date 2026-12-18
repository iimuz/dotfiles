# dotfiles

各種設定ファイルを保存しています。

## 環境構築

各環境での構築はインストールスクリプトを利用して下記のように実行します。
Mac と aarch64 では、構築した環境の更新に `update_*.sh` を使います。
aarch64 では、再取得や再生成ができるキャッシュを `cleanup_aarch64.sh` で sudo なしに掃除します。

- Mac: `bash setup_mac.sh`, `bash update_mac.sh`
- Linux
  - aarch64: `bash setup_aarch64.sh`, `bash update_aarch64.sh`, `bash cleanup_aarch64.sh`
    - Orca のクライアントは、service を止めずに `orca-ide pair` でペアリングします。
      Android は `orca-ide pair --mobile --address "$(tailscale ip -4)"`、
      Mac は ssh で LocalForward を張ってから `orca-ide pair --address 127.0.0.1` です。
- Android/Termux: `bash setup_termux.sh`

### Claude Code 用 playwright-cli

Claude Code の同梱スキル `playwright-cli` は `setup_*.sh` 実行時に
`playwright-cli install --skills --global` で生成し、リポジトリには置きません。
CLI は同梱スキルが古くなっても警告しません。renovate が `@playwright/cli` の
minor 更新を自動マージするため、0.x 系のバージョンアップは気づかないうちに適用されます。
バージョンが上がったら `setup_mac.sh` (Linux は `setup_aarch64.sh` または
`update_aarch64.sh`) を再実行して同梱スキルを追従させてください。

Linux の setup では playwright 管理の chromium を新規に導入するため、
数百 MB のダウンロードが発生します。

## Development

このリポジトリを修正するコントリビューター向けの情報です。

### Setup

mise が必要です。

```bash
mise install
mise run setup
```

`mise install` は `mise.toml` に書いた開発ツール (lint、format、test に使うもの) を入れます。
`mise run setup` は、通常のチェックアウトでは `lefthook install` で git hook を入れ、git worktree では何もしません。

### コマンド

- Lint: `mise run lint`
- Format: `mise run format` (検査だけなら `mise run format:check`)
- Test: `mise run test` (pytest と bats)

### コミット時の自動実行

コミット時に lefthook が、ステージしたファイルのうち `lefthook.yml` の各ジョブの glob に一致するものに対して format と lint を実行します。
一致する Python、Bats、シェルのファイルがあるときは、`mise run test` で全テストも実行します。
glob は `**/*.sh` の形で、ディレクトリを含むパスにだけ一致します。
`setup_mac.sh` のようなルート直下のファイルだけのコミットでは、整形、lint、テストのどれも実行しません。
整形はファイルを書き換えて再ステージし、lint と test が失敗するとコミットを止めます。
対象のジョブは `lefthook.yml` を見てください。
