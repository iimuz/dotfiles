---
name: gh-ops
description: >-
  GitHub に Issue、PR、コメント、レビュー、返信を投稿するとき、受けた PR のレビューコメントに対応するとき、
  stacked PR の親 PR が更新、マージ、rebase されて自分の branch を rebase し直すときに使う。
  状態を見るだけのときと、PR を Approve してよいかを報告するときには使わない。
---

# gh-ops

## 共通の約束事

- script は `bash "${SKILL_DIR}/scripts/<name>"` の形で実行する。
  SKILL_DIR はこの SKILL.md のあるディレクトリの絶対パスで、示されたのが SKILL.md のパスならその親にする
- script や `gh` が失敗したら、エラーをそのまま見せて止まる
- シェルに展開させないように、本文はファイルかクォート付きの heredoc に書いて `--body-file` で渡し、タイトルはシングルクォートで囲む。
  heredoc の本文に行頭が `EOF` だけの行があるときは、区切り文字を変える
- 本文で Issue や PR を参照するときは `#{number}` (他リポジトリは `{owner}/{repository}#{number}`) と書き、URL を使わない
- 本文の文章は writing-conventions skill に従う

## 投稿する文の長さ

読み手は GitHub の画面で、Issue や PR をどう扱うかを決める人で、差分、コミット、コードは別に読める。
長い本文は読まれず要る点が埋もれるので、読み手が決めるのに要ることだけを、最初の数行で結論が分かるように書く。
差分とコミットで分かる実装の細部 (変えたファイル、関数、手順) は書かない。
短くしても、制限と読み手に判断してほしい点は落とさない。

## セッションの見分け方

PR へのレビューとレビュースレッドへの返信は、セッションの gh が bot に切り替わっているかで手順が分かれる。
`GH_CONFIG_DIR` が `$HOME/.config/gh-agent` なら、bot に切り替わったセッションである。

```bash
[ "${GH_CONFIG_DIR:-}" = "$HOME/.config/gh-agent" ] && echo bot || echo human
```

## 人の確認の署名

`create_review.sh` と `reply_review.sh` に `--human-checked` を付けると、ユーザーが会話で確かめたことを示す次の署名の行を、本文の最後に空行を 1 つ挟んで足す。

```text
<sub>👤 Checked by a human · drafted by an AI agent</sub>
```

## 操作ごとの手順

- Issue を作るときと、Issue にコメントするときは [issue-rules.md](references/issue-rules.md) を読む
- PR を作るときは [pr-create-rules.md](references/pr-create-rules.md) を読む
- PR にレビューコメントを付けるときは [pr-review-rules.md](references/pr-review-rules.md) を読む
- PR のレビューコメントに対応するときと、レビュースレッドに返信するときは [pr-reply-rules.md](references/pr-reply-rules.md) を読む
- stacked PR の親 PR が変わり、自分の PR の branch を rebase し直すときは [pr-stack-rules.md](references/pr-stack-rules.md) を読む
