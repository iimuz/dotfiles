# エージェントごとの違い

Claude Code と Codex の指示ファイルと skill の読み込みを扱う。

## Claude Code

- 指示ファイルは CLAUDE.md である。
  既定では作業ディレクトリとその上に CLAUDE.md、CLAUDE.local.md、`.claude/CLAUDE.md` のどれも無いときだけ、代わりに AGENTS.md を読む。
- `@path` で取り込んだファイルは取り込む側の指示ファイルと一緒に読み込まれるので、整理にはなるが読み込む量は減らない。
- 作業ディレクトリより下の指示ファイルは起動時には読まれず、そのディレクトリのファイルを読んだときに読み込まれる。
- スコープ条件付きのルールは `.claude/rules/` に置き、paths frontmatter を付ける。
  対象のファイルを扱うときに読み込まれる。
  paths の無いファイルは起動時に無条件で読み込まれる。
- CLAUDE.md が `@AGENTS.md` で AGENTS.md を取り込むと、AGENTS.md に置いた Codex 向けの案内 (スコープ条件付きのルールと、下のディレクトリの AGENTS.md への案内) も読み込まれ、Claude Code 自身の読み込みと重なる。
  案内は 1 行なので、重なっても残す。
- skill は `.claude/skills/` に置く。

## Codex

- 指示ファイルは AGENTS.md である。
- 起動時にリポジトリのルートから作業ディレクトリまでの指示ファイルだけを読み込む。
  それより下の AGENTS.md は読み込まれないことがあるので、読ませたいディレクトリはルートの AGENTS.md から「このディレクトリのファイルを触るときは、このファイルを読む」という 1 行で案内する。
- paths で読み分ける仕組みは無い。
- skill は `.agents/skills/` に置く。
