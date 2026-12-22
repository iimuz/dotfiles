# Don't put logic in tests

SKILL.md の「Don't put logic in tests」の期待値の作り方の例を扱う。

実装の計算手順を写した helper で期待値を作ったときも、テスト対象のコードを呼んだときと同じく実装の誤りごと写す。

- 書かない: `expected = build_args(input)` として、`build_args` を使うコードの出力と比べる。
- 書く: 仕様から決めた引数の並びを、テストにそのまま書いて比べる。

出典: [Testing on the Toilet: Don't Put Logic in Tests](https://testing.googleblog.com/2014/07/testing-on-toilet-dont-put-logic-in.html) (Google Testing Blog)。
