# Controllers

SKILL.md の「Controllers」の integration test で確かめることを扱う。

ロジックを切り出した後に残る、処理を順につなぐ部分を指す。
一般には、unit test にせず、少数の integration test で確かめるとされる。

- integration test では、協力するもののうち本物で動かせるものは本物を使い、それ以外は stub にする。
  stub にするものは SKILL.md の「Prefer realism over isolation」の基準で選ぶ。
- 正常に最後まで通ることに加えて、つなぐ部分の性質 (前の処理が失敗したら次を実行しない、呼び出し元に環境を残さない) を確かめる。
- 失敗の検査は、協力するものを 1 つずつ失敗させる。
  まとめて失敗させると、片方の失敗を無視する変更を入れても、もう片方で止まって通ってしまう。
- 本物の環境が要って CI で動かせない integration test は、SKILL.md の「CI で実行されないテスト」に従う。

出典: Vladimir Khorikov, Unit Testing: Principles, Practices, and Patterns, [Chapter 7](https://livebook.manning.com/book/unit-testing/chapter-7)。
