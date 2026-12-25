---
name: subagent-model
description: >-
  subagent を起動するときに、Agent tool に渡す model を決めるのに使う。
---

# subagent-model

定義に model を持たない subagent (general-purpose など) を起動するときに、Agent tool の `model` に何を渡すかを扱う。
呼び出しの `model` は定義の model より優先され、渡すと定義の選択を上書きするので、定義に model を持つ subagent (web-fetch、claude-code-guide など) には渡さない。

- 場所を探して挙げるだけの探索と、1 つの文書を読んで要約する作業は、判断が要らず haiku で足りるので、`model: haiku` を渡す。
- 範囲がはっきりした実装、通常の調査、範囲を限ったレビューは sonnet で足り、main の model より安いので、`model: sonnet` を渡す。
- 原因が曖昧な分析、設計判断を伴う実装、リスクの高い差分のレビューは、main の model の力が要るので、`model` を渡さずに引き継がせる。

出典: 呼び出しの `model` が定義の model より優先されることは [Choose a model](https://code.claude.com/docs/en/sub-agents#choose-a-model) (Claude Code)。
