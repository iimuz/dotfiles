# Mermaid の描画の確かめ方

Mermaid の図をブラウザで描画し、描画が止まらないか、ノードと辺が欠けないかを確かめる手順。
構文の誤りに加えて、画像の読み込みの失敗のように描画の途中で起き、図全体をエラーの図に置き換える失敗も見つかる。

## いつ使うか

- ユーザーが描画を確かめるよう頼んだとき
- この skill に載っていない書き方や設定を図に使ったとき

ブラウザとローカルのサーバーを動かし、CDN から Mermaid を読むので、ほかの図では使わない。

## 用意するもの

- `playwright-cli`。コマンドの使い方は同梱の `playwright-cli` の skill にある
- `python3`。ローカルのサーバーに使う
- jsDelivr と、図が読む画像のホストに届くネットワーク

## 手順

1. リポジトリの外に一時ディレクトリを作り、確かめる図を含む Markdown ファイルを写す。
   下の「ページ」を Markdown ファイルと同じディレクトリに `render-check.html` として書き出す。
   図が相対パスで画像を参照するときは、Markdown ファイルと画像の共通の親から、相対配置を保って両方を写す。
   図の中の画像はページの URL を基準に読まれるので、ページを Markdown ファイルの隣に置けば元の相対パスで届く
2. 確かめる Mermaid の版を決める。表示先 (GitHub など) で `info` だけを含む Mermaid のコードフェンスを描画させると、
   その表示先の版が分かる。分からないときは `npm view mermaid version` が返す最新版にする
3. 空いている port でサーバーをバックグラウンドで動かす

   ```bash
   python3 -m http.server <port> --bind 127.0.0.1 --directory <一時ディレクトリ>
   ```

4. ページを開き、`document.title` が `ok` か `error` で始まるまで数秒おきに読む。
   `<Markdown のディレクトリ>` は一時ディレクトリからの相対パスで、一時ディレクトリの直下に写したときは `/<Markdown のディレクトリ>` ごと省く

   ```bash
   playwright-cli -s=render-check open "http://127.0.0.1:<port>/<Markdown のディレクトリ>/render-check.html?src=<Markdown のファイル名>&v=<版>"
   playwright-cli -s=render-check --raw eval "document.title"
   ```

5. 結果を読む
   - `ok N`: N 個の図がすべて描画された
   - `error: <番号>: <メッセージ>`: その番号の図 (ファイルの上から数えた順) が描画されなかった。
     title には最初に失敗した図だけが出る
   - 図ごとの結果は `summary` に出る。`flowchart` では、`nodes` が定義したノードの数と、
     `edges` が辺の数 (見えない辺 `~~~` を含む) と合うかを見る。ほかの図種では `nodes` と `edges` を見ない

   ```bash
   playwright-cli -s=render-check --raw eval "document.getElementById('summary').textContent"
   ```

6. スクリーンショットを撮って開き、配置を見る

   ```bash
   playwright-cli -s=render-check screenshot --full-page --filename=<一時ディレクトリ>/render.png
   ```

7. 図が外部の画像を読むときは、画像のホストを止めて読み直し、それでも `ok N` になることを確かめる。
   route を付けると Playwright は http のキャッシュを使わないので、読み直しで画像も取りに行く

   ```bash
   playwright-cli -s=render-check route "https://api.iconify.design/**" --status=404
   playwright-cli -s=render-check reload
   ```

8. ブラウザを閉じ、サーバーを止め、一時ディレクトリを消す

   ```bash
   playwright-cli -s=render-check close
   ```

## ページ

`src` で Markdown のファイル名を、`v` で Mermaid の版を受け取り、ファイルの中の `mermaid` のコードフェンスを上から順に描画する。

```html
<!doctype html>
<html lang="ja">
  <head>
    <meta charset="utf-8" />
    <title>loading</title>
  </head>
  <body>
    <pre id="summary"></pre>
    <script type="module">
      const params = new URLSearchParams(location.search);
      const src = params.get("src");
      const version = params.get("v");
      const summary = document.getElementById("summary");

      // 正規表現で拾うと、info 文字列の後ろの空白や長いフェンスの中のコード例で図を取り違えるので、
      // CommonMark のフェンスの規則で開きと閉じを対にする。
      // 箇条書きの中のフェンスは項目の本文の桁を基準にしないと、閉じを開きと取り違えて後ろの図を飛ばす
      function mermaidBlocks(text) {
        const blocks = [];
        let fence = null;
        // 直前の箇条書きの項目の本文が始まる桁。箇条書きの外では 0
        let listIndent = 0;
        for (const line of text.split(/\r?\n/)) {
          const indent = line.match(/^ */)[0].length;
          if (fence) {
            const close = line.match(/^ *(`{3,}|~{3,})[ \t]*$/);
            if (
              close &&
              indent <= fence.base + 3 &&
              close[1][0] === fence.char &&
              close[1].length >= fence.length
            ) {
              if (fence.mermaid) {
                blocks.push(fence.lines.join("\n"));
              }
              fence = null;
            } else {
              fence.lines.push(line.slice(Math.min(indent, fence.strip)));
            }
            continue;
          }
          const item = line.match(/^ *(?:[-*+]|\d{1,9}[.)])(?: {1,4}|$)/);
          let base;
          if (item) {
            base = item[0].length;
            listIndent = base;
          } else {
            if (line.trim() !== "" && indent < listIndent) {
              listIndent = 0;
            }
            base = listIndent;
          }
          const open = line.slice(base).match(/^( {0,3})(`{3,}|~{3,})(.*)$/);
          if (!open || (open[2][0] === "`" && open[3].includes("`"))) {
            continue;
          }
          fence = {
            char: open[2][0],
            length: open[2].length,
            base,
            strip: base + open[1].length,
            mermaid: open[3].trim().split(/\s+/)[0] === "mermaid",
            lines: [],
          };
        }
        return blocks;
      }

      async function check() {
        if (!src || !version) {
          return "error: src と v を指定する";
        }
        const { default: mermaid } = await import(
          `https://cdn.jsdelivr.net/npm/mermaid@${version}/dist/mermaid.esm.min.mjs`
        );
        mermaid.initialize({ startOnLoad: false });
        const text = await (await fetch(src)).text();
        const blocks = mermaidBlocks(text);
        if (blocks.length === 0) {
          return "error: mermaid のコードフェンスが無い";
        }
        const lines = [];
        let firstError = "";
        for (const [i, code] of blocks.entries()) {
          const n = i + 1;
          const holder = document.createElement("div");
          document.body.append(holder);
          try {
            const { svg, bindFunctions } = await mermaid.render(
              `rc-${n}`,
              code,
            );
            holder.innerHTML = svg;
            bindFunctions?.(holder);
            const el = holder.querySelector("svg");
            // 手描き (look: handDrawn) のノードと icon のノードは g.node を持たない
            const nodes = el.querySelectorAll(
              "g.node, g.rough-node, g.image-shape, g.icon-shape",
            ).length;
            const edges = new Set(
              el.querySelectorAll(".edgePaths path, path.flowchart-link"),
            ).size;
            lines.push(`${n}: ok nodes=${nodes} edges=${edges}`);
          } catch (e) {
            lines.push(`${n}: error ${e.message}`);
            firstError ||= `error: ${n}: ${e.message}`;
          }
        }
        summary.textContent = lines.join("\n");
        return firstError || `ok ${blocks.length}`;
      }

      check()
        .then((title) => (document.title = title))
        .catch((e) => (document.title = `error: ${e.message}`));
    </script>
  </body>
</html>
```
