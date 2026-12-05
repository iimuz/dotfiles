---
name: doc-conventions
description: >-
  文書や情報の置き場所を決める、既存の文書 (指示ファイルや skill を含む) を整理する、
  文書の変更を含む PR をレビューするときに使う。置き場所ごとの役割、正本、参照の向き、整理の手順を扱う。
---

# doc-conventions

## 手順

1. リポジトリ自身の文書規約を探す。規約と食い違う点は規約に従う
2. 場面に合う reference を読む
   - 情報をどこに置くか決めるとき、配置をレビューするときは
     [placement.md](references/placement.md) を読む
   - 既存の文書を整理するとき、文書の変更を含む PR をレビューするときは
     [revision.md](references/revision.md) を読む
3. 扱う文書に応じて、ほかの skill も使う
   - 文書の本文を書く、直すときは doc-writing skill
   - ADR は adr skill
   - 指示ファイル、スコープ条件付きのルール、skill は agent-instructions skill
