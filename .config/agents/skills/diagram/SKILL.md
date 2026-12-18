---
name: diagram
description: >-
  描く内容に合った図の種類を選んで図を書く。Mermaid の図、AWS の構成図、
  マインドマップ (markmap。Mermaid ではない) を書く、直す、読み直すときに使う。
---

# diagram

## 目的

描く内容の種類から図種を決める。

## 内容の種類から図種へ

- 手順、依存、構成: `flowchart`。
  ノードは 15 個までに抑える。
  線がまたぐ境界を示したいときだけ `subgraph` を足す
- 構成要素と、そのグループ分け、つなぎ方: `architecture-beta`
- やり取りの順序、呼び出しの往復: `sequenceDiagram`
- 状態の遷移: `stateDiagram-v2`
- 2 軸上の位置づけ、他との相対関係: `quadrantChart`
- 積層、盤面、配置そのものが情報になる格子: `block`。
  どの列にあるか、何列ぶんを占めるかが意味を持つときに使う
- 集合の重なり: `venn-beta`
- 原因の分解: `ishikawa-beta`
- 因果のループ、要素が輪になって互いを強める、または打ち消す関係: `flowchart` に約束事を載せる。
  Mermaid に専用の図種はない
- 時系列上の変化: `timeline`
- マインドマップ: [markmap.md](references/markmap.md) に従う。
  Mermaid の `mindmap` は使わない
- AWS の構成図: [aws-guide.md](references/aws-guide.md) に従う
  - 骨組みや比較図を書くときは [aws-template.md](references/aws-template.md) を読む
  - アイコンの URL やノード ID の付け方を調べるときは [aws-icons.md](references/aws-icons.md) を読む
  - コンソールへの click 行を足すときは [aws-console-urls.md](references/aws-console-urls.md) を読む
- 入れ子や対応を並べるだけ: 図にしない。
  箇条書きで書く

`quadrantChart`、`block`、`architecture-beta`、`venn-beta`、`ishikawa-beta`、`timeline`、因果のループを書く前に [patterns.md](references/patterns.md) を読む。
それ以外の図種はそこに載せていない。

## 壊れやすい箇所

- ノードラベルは常にダブルクォートで囲む。
  `A[foo (bar)]` は構文エラーになり、`A["foo (bar)"]` はならない。
  波括弧を含むラベルも同じ
- 小文字の `end` をノード ID に使わない。
  `flowchart` が壊れる
- `---` の直後に小文字の `o` や `x` で始まるノード ID を置かない。
  矢印が黙って丸や罰の形に変わる。
  ID の先頭を大文字にするか、ノード名を変える
- 図種の開始キーワードは `references/patterns.md` からそのままコピーする。
  `-beta` が付くかどうかは図種ごとに違い、勘で書くと構文エラーになる
- 画像を image node (`id@{img: "<URL>", ...}`) で入れない。
  Mermaid は画像の読み込みの失敗を捕まえず、画像が 1 つでも読めないと図全体を `Syntax error in text` の図に置き換える。
  GitHub のファイル表示のように外部の画像を読まない表示先や、URL の誤りで起きる。
  画像はラベルの中の `<img>` で入れ、書き方は [aws-template.md](references/aws-template.md) に従う

## 描画を確かめる

ユーザーが頼んだときと、この skill に載っていない書き方や設定を使ったときは、[render-check.md](references/render-check.md) の手順で Mermaid の図を描画して確かめる。

## どれも当てはまらないとき

上の一覧に合う図種がなければ、`info` だけを含む Mermaid のコードフェンスを開いて描画側が動かしているバージョンを確かめ、その図種が使えることを確認したうえで、上の一覧に足す。
