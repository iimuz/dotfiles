# PR の作成

## 手順

1. base は、ユーザーの指定が無ければ origin の既定ブランチにする。
   worktree には base のローカルブランチが無いことがあるので、`origin/<base>` と比べる
2. `origin/<base>..HEAD` にコミットが無ければ中止する
3. タイトルは Conventional Commits の形 (`<type>: <title>`) で、命令形で簡潔に、末尾にピリオドを付けず、ファイルパスを含めずに書く。
   scope はリポジトリの規約 (CLAUDE.md、AGENTS.md、CONTRIBUTING、commitlint の設定など) に定めがあるときだけ付け、コミットや PR の履歴からは決めない
4. 現在のブランチが origin に push されていなければ、止まってユーザーに伝える。自分では push しない
5. `${CLAUDE_GH_APP_SLUG:-}` が空でなければ、`gh api "apps/${CLAUDE_GH_APP_SLUG}" --jq .owner.login` で App の持ち主を取り、`--reviewer` に付ける。
   取れなければ、共通の約束事の例外として止まらず、エラーを見せて `--reviewer` を付けずに作る。assignee は付けない
6. 下の「本文」に沿って本文を書き、draft PR を作る

```bash
gh pr create --draft [--base <base>] [--reviewer <App の持ち主>] --title '<タイトル>' --body-file - <<'EOF'
<本文>
EOF
```

`gh pr create` が PR の URL を出したうえで `pull request update failed` で失敗したときは、PR は作られているので作り直さず、URL とエラーを見せて止まる。

## 本文

レビュアーは本文で目的と方針をつかんでから差分を読むので、変更を 1 つずつ説明せず、変更点は多くても 5 項にする。
経緯と退けた案の詳細はコミットメッセージに置き、本文にはレビュアーの判断に要る分だけを書く。
マージで Issue が閉じるので、この PR だけで Issue が解決するときは `Closes #N` で示し、ほかの対応も要るときは `#N` で参照するだけにする。
`{...}` を中身に置き換え、同じことを 2 つの節に書かず、中身の無い節は見出しごと消す。

```markdown
## 概要

{何を解決するために、どういう方針で変えたかを 2、3 文で}

## 変更点

{挙動が変わる点と、差分だけでは読み取りにくい変更を、`-` の箇条書きで}

## 確認結果

{CI のほかに確かめたことと、その結果を 1、2 行で}

## レビューの観点

{判断してほしい点、レビュアーが提案しそうな選ばなかった案、既知の制限、別の PR で扱う事項}

関連: {関連する Issue、PR、URL}
```
