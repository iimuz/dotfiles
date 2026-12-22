# Protection against regressions

SKILL.md の「Protection against regressions」で数える壊す変更と、その確かめ方を扱う。

壊す変更は今ある処理を誤らせる変更に限る。
新しい処理を足したときだけ落ちることは、根拠にしない。
今のコードではどこからも出せない値が出力に無いことを確かめるテストは、どの処理を壊しても通るので残さない。

確かめ方は mutation testing と同じで、テスト対象のコードに壊す変更を手で入れ、テストが落ちるかを見る。

- 条件を逆にする、比較の境界をずらす
- 処理を 1 行消す、同じ処理を 2 回呼ぶ
- 返す値や渡す引数を別の値にする

どの変更を入れても落ちないテストは、何も守っていない。

出典: Vladimir Khorikov, Unit Testing: Principles, Practices, and Patterns, [Chapter 4](https://livebook.manning.com/book/unit-testing/chapter-4)。
