---
name: agent-instructions
description: >-
  CLAUDE.md や AGENTS.md などの指示ファイル、スコープ条件付きのルール、skill の置き場所を決める、
  中身を書く、直すときと、毎セッション読み込まれる指示を整理するときに使う。
  エージェントごとの読み込みの時機を扱う。
---

# agent-instructions

リポジトリに指示ファイルの規約があれば、その差分を以下の既定に重ねて従う。
本文の書式、言語、リンクは doc-writing skill に従う。

## 置き場所

- ルートの指示ファイル (Claude Code は CLAUDE.md、Codex は AGENTS.md): エージェント向けのルーティングと、
  環境固有で推論できない落とし穴
- ディレクトリ直下の指示ファイル (Claude Code は CLAUDE.md、Codex は AGENTS.md): そのディレクトリのファイルを
  触るときだけ必要な規約。
  読み込まれる時機はエージェントによる。Claude Code では起動時には読まれず、そのディレクトリのファイルを
  読んだときに読み込まれる。
  Codex は起動時に、リポジトリのルートから作業ディレクトリまでの指示ファイルだけを読み込む。
  ディレクトリ直下の指示ファイルとスコープ条件付きのルールは、コマンドを実行するだけでは読み込まれないので、コマンドの前提はそのコマンドを案内する skill かルートの指示ファイルに置く。
  起動した場所にかかわらず、触る前に、ルートから対象のディレクトリまでの経路で未読の階層があれば
  上位から順に読む。対象のディレクトリの指示ファイルだけでは、中間のディレクトリの規約が抜ける。
  各階層で読むのは、エージェントがその階層で採用するファイル 1 つだけにする
  (Codex は AGENTS.override.md があればそれを採り、同じ階層の AGENTS.md は読まない)
- スコープ条件付きのルール (Claude Code は `.claude/rules/`): ファイル拡張子やファイル名 prefix のように、
  ディレクトリ単位で表せないスコープ条件が要るルールだけ
  - 本文は `.claude/rules/` の 1 ファイルに置き、正本はそれだけにする。paths frontmatter を付ける。
    Claude Code は対象のファイルを扱うときにこれを読み込む。paths の無いファイルは、Claude Code では
    起動時に無条件でロードされる
  - paths で読み分ける仕組みの無いエージェント (Codex など) のために、ルートの指示ファイルに
    「この条件のファイルを扱うときは、このファイルを読む」という 1 行の案内を置く。案内には条件とパスだけを
    書き、ルールの中身を写さない
- skill の置き場所 (Claude Code は `.claude/skills/`、Codex は `.agents/skills/`): 3 ステップ以上の手順と、skill が実行する規則。
  SKILL.md は概要と目次にし、詳細は references/ へ 1 段だけ下げる。SKILL.md は 500 行以下

## 参照の向き

```mermaid
flowchart LR
  RootInstr["ルートの指示ファイル"]
  DirInstr["ディレクトリ直下の指示ファイル"]
  Rules["スコープ条件付きのルール"]
  Skills["skill の置き場所"]
  Design["docs/design/"]
  Impl["実装と定義ファイル"]

  RootInstr --> Design
  DirInstr --> Design
  RootInstr --> Rules
  Rules --> Design
  Skills --> Design
  RootInstr --> Impl
  DirInstr --> Impl
```

逆向きのリンクは張らない。ルートの指示ファイルから README.md へもリンクしない。
スコープ条件付きのルールへの案内はルートの指示ファイルにだけ置き、ディレクトリ直下の指示ファイルには置かない。

## 指示に書かないもの

- 自己検証、二重確認、再確認の指示。既定で自己検証するため過剰になる
- 「保守的に」「重大なものだけ報告する」のような出力を絞る指示。字義どおりに従われ、報告漏れになる

検証の方法と基準は残す。lint や script の実行手順、独立した検証者に渡す rubric がこれにあたる。

## 毎セッション読み込まれるファイル

ルートと祖先の指示ファイル、paths を持たないスコープ条件付きのルール、skill の description を整理するときは、
[startup-files.md](references/startup-files.md) の問いを各行に当てる。
