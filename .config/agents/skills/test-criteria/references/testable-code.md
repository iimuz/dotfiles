# テストしやすい書き方

SKILL.md の「テストしやすい書き方」のうち、当てはめに迷いやすい項目の詳細と例を扱う。

## Functional core, imperative shell

ロジックを I/O の無い関数 (functional core) に集め、I/O は薄い呼び出し側 (imperative shell) に残す。
テストしにくい部分から振る舞いを抜き出して薄くする Humble Object も同じ考え方である。

- 書きにくい: 設定ファイルの行を組み立てながら、1 行ずつファイルに追記する関数
- 書きやすい: 組み立てた行を標準出力に出す関数と、それをファイルにリダイレクトする呼び出し側に分ける。
  テストは関数の出力だけを見る。

出典:

- [Functional Core, Imperative Shell](https://www.destroyallsoftware.com/screencasts/catalog/functional-core-imperative-shell) (Gary Bernhardt, Destroy All Software)。
- Humble Object は Gerard Meszaros, [xUnit Test Patterns](https://www.informit.com/store/xunit-test-patterns-refactoring-test-code-9780131495050), Chapter 26。
  要約は [Humble Object](https://martinfowler.com/bliki/HumbleObject.html) (Martin Fowler)。

## Controllers

ロジックを切り出した後に残る、処理を順につなぐ部分を指す。
一般には、unit test にせず、少数の integration test で確かめるとされる。

- integration test では、協力するもののうち本物で動かせるものは本物を使い、それ以外は stub にする。
  stub にするものは Prefer realism over isolation の基準で選ぶ。
- 正常に最後まで通ることに加えて、つなぐ部分の性質 (前の処理が失敗したら次を実行しない、呼び出し元に環境を残さない) を確かめる。
- 失敗の検査は、協力するものを 1 つずつ失敗させる。
  まとめて失敗させると、片方の失敗を無視する変更を入れても、もう片方で止まって通ってしまう。
- 本物の環境が要って CI で動かせない integration test は、SKILL.md の「CI で実行されないテスト」に従う。

出典: Vladimir Khorikov, Unit Testing: Principles, Practices, and Patterns, [Chapter 7](https://livebook.manning.com/book/unit-testing/chapter-7)。

## Prefer realism over isolation

一般には、実行できる限り本物の依存を使い、test double は本物を使えないときに限る、とされる。
SKILL.md の stub の一覧は、本物を使えないときを具体的に挙げたものである。

"Only mock types you own" とは軸が違う。
"Only mock types you own" は所有を軸にして、自分のものでない型は直接 mock にせず、自分で作ったラッパーを mock にする。
ここでは速さ、状態への依存、失敗を起こせるかを軸にして、`git` のような外部コマンドも、状態で結果が変わるなら直接 stub にする。
シェルスクリプトは外部コマンドを直接呼ぶのが普通で、テストのためだけのラッパーは層を 1 つ増やすだけになるからである。

一覧の「外部とのやり取りそのものを検査するときの、やり取りの相手」は、外部のシステムから見えるやり取りだけを mock にするという考え方 (unmanaged dependency だけを mock にする) にあたる。

出典:

- [Software Engineering at Google, Chapter 13: Test Doubles](https://abseil.io/resources/swe-book/html/ch13.html)。
- Only mock types you own は Steve Freeman, Nat Pryce, [Growing Object-Oriented Software, Guided by Tests](https://www.informit.com/store/growing-object-oriented-software-guided-by-tests-9780321503626), Chapter 8。
  同じ考え方を [Testing on the Toilet: Don't Mock Types You Don't Own](https://testing.googleblog.com/2020/07/testing-on-toilet-dont-mock-types-you.html) (Google Testing Blog) も書いている。
- unmanaged dependency は [When to Mock](https://enterprisecraftsmanship.com/posts/when-to-mock/) (Vladimir Khorikov)。

## Prefer state testing over interaction testing

stub の呼び出しの記録を見ると、どの順で呼んだかという実装を確かめることになる。
守りたい順番は、それが崩れたときに残る状態で確かめる。

例。
キャッシュを消してから作り直す順番を守りたいとき、キャッシュを作り直すコマンドの stub がディレクトリを作るようにする。
テストは処理の後にディレクトリがあることを確かめる。
削除と作り直しの順番を入れ替えると、作り直したディレクトリが消えてテストが落ちる。

出典: [Software Engineering at Google, Chapter 13: Test Doubles](https://abseil.io/resources/swe-book/html/ch13.html)。
