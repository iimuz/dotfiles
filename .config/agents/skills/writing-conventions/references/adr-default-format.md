# ADR の既定の書式

リポジトリに ADR の規約が無いときの、ADR の置き場所、ID、テンプレート、ステータス、参照の書き方を扱う。

## 置き場所と ID

- `docs/adr/` に置く。
- ID は `docs/adr/` の最大 ID に 1 を足す。
- ファイル名は `NNNN-slug.md` にする。

## テンプレート

frontmatter のキーは id、status、date、supersedes だけにする。
id はファイル名と同じ 4 桁ゼロ埋めの文字列にする。
見出しは英語、タイトルと本文は日本語で書く。
背景と検討した案は Context に書き、案の節を別に作らない。
決定は Decision、結果は Consequences に書く。
次のテンプレートをコピーして埋める。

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

受け入れ前は Proposed、受け入れ済みは Accepted、置き換え済みは Superseded、廃止は Deprecated と書く。
受け入れられなかった ADR は Rejected にする。
遷移は次のとおりである。

- Proposed から Accepted か Rejected へ
- Accepted から Deprecated か Superseded へ

置き換えるときは、置き換えられる ADR の ID を新しい ADR の supersedes に入れる。

## 参照

- 同じリポジトリの ADR は `ADR-NNNN` と書く。
- 他のリポジトリの ADR は `owner/repo#ADR-NNNN` と書く。
