# Functional core, imperative shell

SKILL.md の「Functional core, imperative shell」の考え方と分け方の例を扱う。

ロジックを I/O の無い関数 (functional core) に集め、I/O は薄い呼び出し側 (imperative shell) に残す。
テストしにくい部分から振る舞いを抜き出して薄くする Humble Object も同じ考え方である。

- 書きにくい: 設定ファイルの行を組み立てながら、1 行ずつファイルに追記する関数
- 書きやすい: 組み立てた行を標準出力に出す関数と、それをファイルにリダイレクトする呼び出し側に分ける。
  テストは関数の出力だけを見る。

出典:

- [Functional Core, Imperative Shell](https://www.destroyallsoftware.com/screencasts/catalog/functional-core-imperative-shell) (Gary Bernhardt, Destroy All Software)。
- Humble Object は Gerard Meszaros, [xUnit Test Patterns](https://www.informit.com/store/xunit-test-patterns-refactoring-test-code-9780131495050), Chapter 26。
  要約は [Humble Object](https://martinfowler.com/bliki/HumbleObject.html) (Martin Fowler)。
