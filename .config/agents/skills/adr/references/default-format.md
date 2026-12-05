# ADR の既定の書式

リポジトリの規約が ADR の書式を決めていないときに使う。

## 置き場所と ID

- docs/adr/ に置く
- ID は ADR の置き場所にある最大 ID に 1 を足す
- ファイル名は `NNNN-slug.md` にする

## テンプレート

次のテンプレートを写して埋める。frontmatter のキーは id、status、date、supersedes だけにする。
id はファイル名と同じ 4 桁ゼロ埋めの文字列にする。
見出しは英語、タイトルと本文は日本語で書く。
検討した案とその得失は Context の中に書き、案の節を別に作らない。

```markdown
---
id: "0000"
status: Proposed
date: YYYY-MM-DD
supersedes: []
---

# ADR-0000: 短いタイトル

## Context

決定が必要になった背景、制約、検討した案とその得失。

## Decision

選んだものとその理由。

## Consequences

良い結果、悪い結果、リスク。
```

## ステータス

- Proposed から Accepted か Rejected へ
- Accepted から Deprecated か Superseded へ

supersede するときは、旧 ID を新しい ADR の supersedes に入れる。

## 参照

- 同じリポジトリの ADR は `ADR-NNNN` と書く
- 他のリポジトリの ADR は `owner/repo#ADR-NNNN` と書く
