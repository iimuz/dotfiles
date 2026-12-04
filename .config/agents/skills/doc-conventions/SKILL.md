---
name: doc-conventions
description: >-
  文書を書く、直す、置き場所を決める、配置をレビューするとき、CLAUDE.md や AGENTS.md などの
  指示ファイルを見直すときに使う。Markdown の書式、ADR の作法、文書の層ごとの役割と正本の原則を扱う。
---

# doc-conventions

## 手順

1. リポジトリ自身の文書規約を探す。あれば、その差分を以下の既定に重ねて従う
2. 場面に合う reference を読む
   - 文書、skill、rules、コメントを書くとき、書いた文書をレビューするときは
     [writing.md](references/writing.md) を読む
   - 情報をどこに置くか決めるとき、配置をレビューするときは
     [placement.md](references/placement.md) を読む
   - ADR を書く、更新する、書くべきかを判断するときは
     [adr.md](references/adr.md) を読む
   - 既存の文書や指示ファイル (CLAUDE.md、AGENTS.md など) を置き場所の基準に合わせて直すとき、
     文書を変える PR をレビューするときは [revision.md](references/revision.md) を読む
