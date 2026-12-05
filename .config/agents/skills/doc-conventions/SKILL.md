---
name: doc-conventions
description: >-
  文書や情報の置き場所を決める、既存の文書を整理する、文書の変更を含む PR をレビューするときに使う。
  文書の層ごとの役割、正本、参照の向き、文書を直す手順を扱う。
---

# doc-conventions

## 手順

1. リポジトリ自身の文書規約を探す。あれば、その差分を以下の既定に重ねて従う
2. 場面に合う reference を読む
   - 情報をどこに置くか決めるとき、配置をレビューするときは
     [placement.md](references/placement.md) を読む
   - 既存の文書を置き場所の基準に合わせて直すとき、文書の変更を含む PR をレビューするときは
     [revision.md](references/revision.md) を読む
3. 扱う文書に応じて、ほかの skill も使う
   - 文書の本文を書く、直すときは doc-writing skill
   - ADR を書くべきか判断するとき、ADR を書く、変える、レビューするときは adr skill
   - 指示ファイル、スコープ条件付きのルール、skill の置き場所を決める、中身を書く、直すときは
     agent-instructions skill
