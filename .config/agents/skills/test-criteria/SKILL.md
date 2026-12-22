---
name: test-criteria
description: >-
  テストに関わる作業をするときに使う。
  何をテストし何をテストしないか、テストを残すかの判定、テストしやすいコードの書き方を扱う。
---

# test-criteria

テストで何を守り、何を書かないかの基準である。
壊れたときの損が大きく、実行しても気付きにくい振る舞いだけを守る。

リポジトリの規約と食い違う点はそちらに従う。
何をテストするかはこの skill で決め、テストを書く順番はテストを先に書く手順の skill (test-driven-development など) に従う。
bats でシェルスクリプトをテストするときは [bats.md](references/bats.md) も読む。

各項目は「用語: 理由と方針」の形で書く。
用語がリンクになっている項目は、当てはまるか迷うときと例が要るときにリンク先を読む。
規則を当てはめるのに要る内容は skill の中に書いてあるので、「出典:」で始まる行の外部リンクは出典そのものを確かめるときだけ読む。
出典の行が無い用語は、この skill 独自の規則か、決まった出典の無い一般的な言い方である。

## 守るもの

- Domain model and algorithms: 誤りが入りやすく結果に直結するので、入力の解析、条件による分岐、値の計算 (入力から組み立てて外部に渡す引数やリクエストを含む) を守る。
- 元に戻せない操作: 誤ると取り返せないので、削除のような操作で対象を選ぶ部分を守る。
- Silent failure: 実行しても気付けないので、壊れてもエラーにならず誤った結果のまま正常に終わる部分を守る。
- リポジトリの整合性: 誤りがそのファイルを使うときまで表に出ないので、設定ファイルが読めること、スクリプトが参照するファイルがあることを守る。

出典: Domain model and algorithms: Vladimir Khorikov, Unit Testing: Principles, Practices, and Patterns, [Chapter 7](https://livebook.manning.com/book/unit-testing/chapter-7)。

## テストしないもの

- [Change-detector test](references/what-to-test.md#change-detector-test): 誤った変更でも意図した変更でも同じように落ちて区別できないので、コードに書いたまま渡す固定の引数、実行の順番、実行場所、定数や設定値をそのまま写したテストは書かない。
- [Don't test the framework](references/what-to-test.md#dont-test-the-framework): 自分のコードの誤りを拾えないので、`set -e` で止まることやライブラリの関数が値を返すことのような、言語、シェル、フレームワークが保証する動きはテストしない。
- テストの helper: 利用者に見える振る舞いが無いので、テストの準備をするだけの helper を確かめるテストは書かない。
- Refactoring: 守る振る舞いが無いので、効いていない設定の削除や重複の整理のような振る舞いを変えない変更には、先に落ちるテストも、消したものが戻らないことを確かめるテストも書かない。
- CI で実行されないテスト: 壊しても CI が通るので、CI に無いツールが要って skip されるテストは書かない。
  守りたいときは、そのツールを CI に入れてからテストを書く。

## 残すかの判定

次の 2 つを両方満たすテストだけを残す。

1. [Protection against regressions](references/keep-or-delete.md#protection-against-regressions): 振る舞いを壊す変更 (誤った値、抜けた処理、重複した処理) を入れると落ちる。
   どの変更で落ちるかを 1 つ挙げられ、疑わしいときは実際に入れて確かめる。
2. Resistance to refactoring: 観測できる結果を変えずに中身だけを変えても、通り続ける。
   満たさないテストは実装を写しているので、コードを直すたびに直すことになる。

2 つを満たすテストでも、次に当てはまるものは書き方を変えるか、消す。

- [Don't put logic in tests](references/keep-or-delete.md#dont-put-logic-in-tests): テスト対象のコードで期待値を計算すると、壊す変更を入れても両辺が同じに変わって通るので、期待値は仕様や手で確かめた値をそのまま書く。
- [起きないことのテスト](references/keep-or-delete.md#起きないことのテスト): 「重複が無い」「エラーが出ない」のようなテストは検出が何も拾わなくなっても通るので、起きる入力を渡すと検出されることを確かめるテストを対にする。
- 対象を選ぶ処理: 消すべきものが消えることだけを見るテストは、対象を広げて消しすぎる変更を入れても通るので、残すべきものが残ることも同じテストで確かめる。
- Redundant test: 保守の手間だけが増えるので、別の入口や別のテストで確かめても同じ不具合しか拾わないテストは 1 つにまとめる。
- [Regression test](references/keep-or-delete.md#regression-test): 戻っても振る舞いが変わらないなら守るものが無いので、消した設定や値が戻らないことを確かめるテストは、戻ると黙って振る舞いが壊れるときだけ残す。
- [文字列で読む整合性の検査](references/keep-or-delete.md#文字列で読む整合性の検査): 実行して確かめられないときの次善の策として、ソースや設定ファイルを文字列として読んで確かめてよい。
  書き方に依存するので、決まった書き方だけを読み、読めない書き方に出会ったら黙って飛ばさずに落とす。

出典: Resistance to refactoring: Vladimir Khorikov, Unit Testing: Principles, Practices, and Patterns, [Chapter 4](https://livebook.manning.com/book/unit-testing/chapter-4)。

## テストの区分

テストは、検査するコードの範囲 (test scope) と、使う資源の大きさ (test size) の 2 つの軸で分ける。
2 つは別の軸で、範囲の広いテストを小さい size で書くこともできる。
unit test と integration test の境目と、scope と size の組み合わせに迷うときは [test-levels.md](references/test-levels.md) を読む。

### Test scope

区分ごとに書く数の目安と置き場所が変わるので、各テストを検査するコードの範囲で次のどれか 1 つに分ける。
区分は検査するコードで決め、テスト対象から呼ばれて実行されるコードでは決めない。
リポジトリが区分ごとの置き場所を決めているときは、それに従って置く。

- Unit test: 速く、落ちたときに原因を絞り込みやすいので、1 つの関数やクラスのロジックを確かめ、テストの大半をこの区分にする。
- Integration test: つなぎ方の誤りは unit test では拾えないので、少数の部品どうしか、部品と外部の状態 (実行環境の設定、リポジトリ、データベース) のやり取りを確かめる。
- End-to-end test: 遅く不安定になりやすいので、システム全体を利用者と同じ入口から確かめるテストは少数に絞る。
- 整合性の検査: 実行せずに確かめるので、「リポジトリの整合性」を守るテストはほかの区分と分け、検査と対にする「起きること」のテストも同じ区分に置く。

出典: Test scope、Unit test、Integration test、End-to-end test: [Software Engineering at Google, Chapter 11: Testing Overview](https://abseil.io/resources/swe-book/html/ch11.html)。

### Test size

size が大きいほど遅く、結果が揺れやすくなるので、どの区分でも次のうちできるだけ小さい size で書く。
小さくするために、遅いものと状態で結果が変わるものは Prefer realism over isolation に従って stub にする。

- Small: テストとテスト対象が 1 つのプロセスで動き、ディスクとネットワークの I/O、待ち、外部のプログラムを使わない。
- Medium: 1 台のマシンの中で、複数のプロセス、ディスク、localhost へのネットワークを使う。
- Large: 複数のマシンやネットワークの先を使う。

出典: [Software Engineering at Google, Chapter 11: Testing Overview](https://abseil.io/resources/swe-book/html/ch11.html)。

## テストしやすい書き方

テストを書きにくいときは、テストを工夫する前にコードの書き方を変える。

- [Functional core, imperative shell](references/testable-code.md#functional-core-imperative-shell): I/O と混ざったロジックは本物の環境が無いと確かめられないので、ロジックを関数に切り出し、引数や標準入力と出力だけで検査する。
  ファイルへの書き込みのような I/O は呼び出し側に残し、切り出した関数は書く内容を返す。
- [Controllers](references/testable-code.md#controllers): 呼び出しの順番を mock で確かめても実装の写しになるので、切り出した後に残る処理をつなぐ部分は、unit test にせず少数の integration test で確かめる。
- 意図をコードで示す: 読むだけで分かり、テストを保守しなくて済むので、実行場所のような意図はテストで確かめる代わりに `git -C "$DIR" ...` のようにコマンドの引数で示す。
- [Prefer realism over isolation](references/testable-code.md#prefer-realism-over-isolation): stub は本物の振る舞いとずれていくので、速く入力だけで結果が決まるものと同じプログラムの中の関数は本物を使い、stub (monkeypatch や mock を含む) にするのは次のものだけにする。
  - 外部とのやり取りそのものを検査するときの、やり取りの相手
  - 遅いもの
  - git のリポジトリや HOME の下のファイルのような、状態で結果が変わるもの
  - 本物では失敗を起こせないもの
- [Prefer state testing over interaction testing](references/testable-code.md#prefer-state-testing-over-interaction-testing): 呼び出しの記録の行の位置を見ると実装の写しになるので、守る順番は結果の状態で確かめる。
  状態に現れるように、stub には本物の副作用を必要な分だけ再現させる。
