---
name: doc-conventions
description: >-
  文書の置き場所を決める、配置をレビューするとき、既存の文書や CLAUDE.md、AGENTS.md などの
  指示ファイルを直すときに使う。文書の層ごとの役割と正本の原則を扱う。
---

# doc-conventions

## 手順

1. リポジトリ自身の文書規約を探す。あれば、その差分を以下の既定に重ねて従う
2. 場面に合う reference を読む
   - 情報をどこに置くか決めるとき、配置をレビューするときは
     [placement.md](references/placement.md) を読む
   - 既存の文書や指示ファイル (CLAUDE.md、AGENTS.md など) を置き場所の基準に合わせて直すとき、
     文書を変える PR をレビューするときは [revision.md](references/revision.md) を読む
3. 扱う文書に応じて、ほかの skill も使う
   - 文書の本文を書く、直すときは doc-writing skill
   - ADR を書くべきか判断するとき、ADR を書く、変えるときは adr skill
