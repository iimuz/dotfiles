# Single source of truth

SKILL.md の「Single source of truth」の正本の置き方と、重なっても残すものを扱う。
DRY はコードだけでなく、文書を含む知識の重複を対象にする。

- 値、名前、パス、書式の正本は機械可読な形で実装側に置く。
  実装側の正本には lint のルール、script の定数、CI の workflow がある。
  コードの定数で自然に表せない語彙は、実装側に定義ファイルを置いて lint に読ませ、正本にする。
- 指示の防御的な反復もしない。
- 順序や網羅性に意味がある番号付きの手順は、本文と重なっても残す。

出典:

- Andrew Hunt, David Thomas, [The Pragmatic Programmer](https://pragprog.com/titles/tpp20/the-pragmatic-programmer-20th-anniversary-edition/) の DRY。
- 説明は [Orthogonality and the DRY Principle](https://www.artima.com/articles/orthogonality-and-the-dry-principle) (Andy Hunt と Dave Thomas への interview)。
