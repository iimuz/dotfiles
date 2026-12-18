# Mermaid の描画の確かめ方

Mermaid の図をブラウザで描画し、描画が止まらないか、ノードと辺が欠けないかを確かめる手順。
構文の誤りに加えて、画像の読み込みの失敗のように描画の途中で起き、図全体をエラーの図に置き換える失敗も見つかる。

## いつ使うか

- ユーザーが描画を確かめるよう頼んだとき
- この skill に載っていない書き方や設定を図に使ったとき

ブラウザとローカルのサーバーを動かし、CDN から Mermaid を読むので、ほかの図では使わない。

## 用意するもの

- `playwright-cli`。
  コマンドの使い方は同梱の `playwright-cli` の skill にある
- `python3`。
  ローカルのサーバーに使う
- jsDelivr と、図が読む画像のホストに届くネットワーク。
  ページは Mermaid と、Markdown のパーサーの markdown-it を jsDelivr から読む

## 手順

SKILL_DIR はこの skill の SKILL.md があるディレクトリの絶対パスとする。
エージェントが示すこの skill のディレクトリか、SKILL.md のパスから決める。

1. リポジトリの外に一時ディレクトリを作り、確かめる図を含む Markdown ファイルをコピーする。
   ファイル名に `+`、`&`、`#`、`%` を含むときは、ページの URL のクエリに入れるので、それらを含まない名前でコピーする。
   図が相対パスで画像を参照するときは、Markdown ファイルと画像の共通の親から、相対配置を保って両方をコピーする。
   次に、下の「ページ」を Markdown ファイルと同じディレクトリにコピーする。
   図の中の画像はページの URL を基準に読まれるので、ページを Markdown ファイルの隣に置けば元の相対パスで届く

   ```bash
   cp "${SKILL_DIR}/references/render-check.html" <Markdown をコピーしたディレクトリ>
   ```

2. 確かめる Mermaid のバージョンを決める。
   表示先 (GitHub など) で `info` だけを含む Mermaid のコードフェンスを描画させると、その表示先のバージョンが分かる。
   分からないときは `npm view mermaid version` が返す最新のバージョンにする
3. 空いている port でサーバーをバックグラウンドで動かす

   ```bash
   python3 -m http.server <port> --bind 127.0.0.1 --directory <一時ディレクトリ>
   ```

4. ページを開き、`document.title` が `ok` か `error` で始まるまで数秒おきに読む。
   `<Markdown のディレクトリ>` は一時ディレクトリからの相対パスで、一時ディレクトリの直下にコピーしたときは `/<Markdown のディレクトリ>` ごと省く

   ```bash
   playwright-cli -s=render-check open "http://127.0.0.1:<port>/<Markdown のディレクトリ>/render-check.html?src=<Markdown のファイル名>&v=<バージョン>"
   playwright-cli -s=render-check --raw eval "document.title"
   ```

5. 結果を読む
   - `ok N`: N 個の図がすべて描画された
   - `error: <番号>: <メッセージ>`: その番号の図 (ファイルの上から数えた順) が描画されなかった。
     title には最初に失敗した図だけが出る
   - 図ごとの結果は `summary` に出る。
     `flowchart` では `nodes` が定義したノードの数と、`edges` が辺の数 (見えない辺 `~~~` を含む) と合うかを見る。
     ほかの図種では `nodes` と `edges` を見ない

   ```bash
   playwright-cli -s=render-check --raw eval "document.getElementById('summary').textContent"
   ```

6. スクリーンショットを撮って開き、配置を見る

   ```bash
   playwright-cli -s=render-check screenshot --full-page --filename=<一時ディレクトリ>/render.png
   ```

7. 図が外部の画像を読むときは、画像のホストを止めて読み直し、それでも `ok N` になることを確かめる。
   `<画像のホスト>` は図の画像の URL のホストにする (Iconify なら `api.iconify.design`)。
   ホストが複数あるときは、ホストごとに route を足す。
   画像が jsDelivr にあるときは、ページが読む Mermaid と markdown-it まで止めないよう、画像のパスに絞る (例: `https://cdn.jsdelivr.net/npm/simple-icons@*/**`)。
   route を付けると Playwright は http のキャッシュを使わないので、読み直しで画像も取りに行く

   ```bash
   playwright-cli -s=render-check route "https://<画像のホスト>/**" --status=404
   playwright-cli -s=render-check reload
   ```

8. ブラウザを閉じ、サーバーを止め、一時ディレクトリを消す。
   `pkill` には手順 3 と同じ port を入れる

   ```bash
   playwright-cli -s=render-check close
   pkill -f "http.server <port> --bind"
   rm -r <一時ディレクトリ>
   ```

## ページ

[render-check.html](render-check.html) は `src` で Markdown のファイル名を、`v` で Mermaid のバージョンを受け取り、ファイルの中の `mermaid` のコードフェンスを上から順に描画する。
フェンスは CommonMark のパーサーの markdown-it で抜き出すので、字下げしたコードブロックと HTML コメントの中のフェンスは図に数えない。
