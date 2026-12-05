---
name: adr
description: >-
  ADR を書くべきか判断する、ADR を書く、更新する、レビューするときに使う。
---

# adr

リポジトリの規約と食い違う点はそちらに従う。
ADR の書式 (置き場所、ID、ファイル名、テンプレート、ステータスの値、参照の形) は、リポジトリに ADR の規約があればそれに従い、無ければ [default-format.md](references/default-format.md) に従う。
ADR の本文を書く、直す、レビューするときは [content.md](references/content.md) を読み、文章は doc-writing skill に従う。

## 書く場面

ADR にするのは次の 3 つをすべて満たす決定である。

- 実装を書き直しても成り立つ
- 変わる頻度が低い
- 却下案が再提案されうる

「整理して」と頼まれたエージェントが壊しそうな決定と、過去の障害や失敗から学んだ決定は、却下案が再提案されやすい。

満たさない決定と運用の規則 (書式、手順、命名の規則など) は ADR にしない。
運用の規則は今の仕様として書き、改定は書き換えで済ませる。
Accepted の ADR は凍結されるので、規則を ADR にすると、規則を 1 つ変えるたびに ADR が 1 本増える。

## 作成

1. 既存の ADR をタイトルと本文で検索し、同じか重なる決定を探す
   - 見つからない: 2 へ進む
   - Proposed が見つかった: それを更新して終える
   - Accepted が見つかった: supersede するかをユーザーに尋ねる。
     するなら「ステータスと編集の範囲」の supersede に従い 2 へ進む。
     しないなら終える
2. 新しい ADR を書式に従って作る

## ステータスと編集の範囲

ステータスはユーザーが決める。
新しい ADR はユーザーが受け入れるまで Proposed にする。
supersede するときは、旧 ADR を指す新しい ADR を作り、ユーザーが新しい ADR を受け入れたときに旧 ADR を Superseded にする。
deprecate するときは、旧 ADR を Deprecated にする。

- Accepted な ADR はステータス以外を編集しない。
  Consequences も決定時点の予測として凍結し、現状と食い違っても直さない
- Superseded な ADR は履歴として扱い、書き方の欠陥があっても触らない
- Accepted な ADR の集合が現在有効な決定の全体を表す。
  後の決定が前の決定を一部でも変えるなら、変えた後の決定を新しい ADR に全文書き、前の ADR を supersede する
- 設計文書から ADR へ理由を参照するときは、Accepted か Proposed の ADR に向ける。
  参照先が supersede されたら、supersede した ADR へ張り替える
