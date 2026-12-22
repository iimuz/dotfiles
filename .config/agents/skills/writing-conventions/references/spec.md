# spec

ユーザーが承認して実装に渡す設計 (spec) の置き場所、書き方、構成を扱う。
SKILL.md の規則に加えて当てる。

## 置き場所

spec は 1 つの変更のための作業途中の成果物なので、brainstorming の design と同じ `docs/superpowers/specs/YYYY-MM-DD-<topic>-design.md` に置き、コミットしない。

## 原則

### 書く範囲

細部は実装を見るほうが分かるので、違っていたらユーザーが結果を受け入れず、しかも実装やリポジトリからは読み取れないものだけを書く。
今のコードの動きの書き出し、ファイルパスと関数名、コードとスキーマの定義、手順、文書の修正箇所の一覧、ADR の下書き、リポジトリの規約で決まっている確かめ方 (lint やテスト) はこれにあたらない。
外した内容を実装する側に向けた別のファイルに移すと plan と二重になり、人がそれも読むことになるので、移さない。

### Level of abstraction

細かく書くと実装する側の選択を縛り、粗すぎると方向を合意できないので、作り方は構成要素とそのつながりまでの粗さで書く。

出典: [Principles of Shaping](https://basecamp.com/shapeup/1.1-chapter-02) (Shape Up)。

### Alternatives considered

差分は選んだ結果しか見せないので、違っていたらユーザーが承認しない決定には理由と退けた案を添える。

出典: [Design Docs at Google](https://www.industrialempathy.com/posts/design-docs-at-google/) (Malte Ubl)。

### Rabbit holes

推測だけで組んだ方向は実装の段で崩れるので、方向が依る前提はコマンドの実行や調査で確かめてから書き、確かめたコマンドや資料を出所として添える。

出典: [Risks and Rabbit Holes](https://basecamp.com/shapeup/1.4-chapter-05) (Shape Up)。

### Acceptance criteria

実装した後に結果を spec に照らして確かめるので、結果から pass か fail かが決まる条件を、確かめ方とともに書く。

出典: 用語は [Specs](https://kiro.dev/docs/specs/) (Kiro)。
spec を終わりの定義として結果を照らし、pass か fail かで確かめることは [Best practices for Claude Code](https://code.claude.com/docs/en/best-practices) (Anthropic) の Brainstorm with Claude first と Give Claude a check to run。

## 構成

次の形で書き、書くことの無い節は立てない。

```markdown
# <主題>

## Context

<なぜ作るか、今どの場面で困っているか、何を作るか。数文で>

## Non-goals

- <目標にしてもおかしくないが目標にしないもの>

## Design

<作り方。流れか構成を作る、変えるときは作るものと境界の図を添え、承認に要る境界は文章にも書く>

<違っていたらユーザーが承認しない決定を 1 段落に 1 つ。理由、退けた案、依る前提とその出所を添え、自分で決めた決定はそうと分かるように書く>

## Acceptance criteria

- <結果から pass か fail かが決まる条件>。確かめ方: <コマンド、操作、何が見えればよいか>
- <動いても受け入れない結果を「〜にならない」の形で>
- <確かめるべき端のケース>
- <人が見ないと判定できない条件>。人が判定する
```

出典: Context、Non-goals、Design は [Design Docs at Google](https://www.industrialempathy.com/posts/design-docs-at-google/) (Malte Ubl) の Context and scope、Goals and non-goals、The actual design から取った。
