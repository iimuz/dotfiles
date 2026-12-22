# Prefer realism over isolation

SKILL.md の「Prefer realism over isolation」の stub の一覧の位置付けと、近い考え方との違いを扱う。

一般には、実行できる限り本物の依存を使い、test double は本物を使えないときに限る、とされる。
SKILL.md の stub の一覧は、本物を使えないときを具体的に挙げたものである。

"Only mock types you own" とは軸が違う。
"Only mock types you own" は所有を軸にして、自分のものでない型は直接 mock にせず、自分で作ったラッパーを mock にする。
シェルスクリプトは外部コマンドを直接呼ぶのが普通で、テストのためだけのラッパーは層を 1 つ増やすだけになるので、ここでは速さ、状態への依存、失敗を起こせるかを軸にして、`git` のような外部コマンドも、状態で結果が変わるなら直接 stub にする。

一覧の「外部とのやり取りそのものを検査するときの、やり取りの相手」は、外部のシステムから見えるやり取りだけを mock にするという考え方 (unmanaged dependency だけを mock にする) にあたる。

出典:

- [Software Engineering at Google, Chapter 13: Test Doubles](https://abseil.io/resources/swe-book/html/ch13.html)。
- Only mock types you own は Steve Freeman, Nat Pryce, [Growing Object-Oriented Software, Guided by Tests](https://www.informit.com/store/growing-object-oriented-software-guided-by-tests-9780321503626), Chapter 8。
  同じ考え方を [Testing on the Toilet: Don't Mock Types You Don't Own](https://testing.googleblog.com/2020/07/testing-on-toilet-dont-mock-types-you.html) (Google Testing Blog) も書いている。
- unmanaged dependency は [When to Mock](https://enterprisecraftsmanship.com/posts/when-to-mock/) (Vladimir Khorikov)。
