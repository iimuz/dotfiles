# PR へのレビューコメント

PR にレビューを作り、行ごとのコメントを付ける。
手順はセッションの gh が bot に切り替わっているか (SKILL.md の「セッションの見分け方」) で分かれる。

## bot に切り替わったセッション

下書きのレビューは作った本人にしか見えず、ユーザーは bot の下書きを見ることも submit することもできないので、下書きを作らずに会話で確かめてから submit する。

1. レビュー全体の要約と、コメントの案 (`path`、`line`、本文) を会話で見せ、直しを求められたら直して見せ直す
2. ユーザーが OK と言ったら、`create_review.sh` に `--event` と `--human-checked` を付けて submit する。
   `--event` はユーザーの指示 (`COMMENT`、`APPROVE`、`REQUEST_CHANGES`) にし、指示が無ければ `COMMENT` にする

GitHub は PR の作成者が自分の PR に出す `APPROVE` と `REQUEST_CHANGES` を拒む。
PR の作成者が bot (`gh pr view <number> --json author` の `author.is_bot` が true) で、ユーザーがそれらを指示したときは、`COMMENT` で出してよいかを案と一緒に確かめる。

`create_review.sh` が `{"error": "pending_review_exists", "review_id": <id>}` を返したら、bot の下書きが PR に残っている。
ほかの作業が使っている下書きかもしれないので、`review_id` をユーザーに伝え、消してよいと言われたら `gh api -X DELETE repos/<owner>/<repo>/pulls/<number>/reviews/<review_id>` で消してから実行し直す。
`append_review.sh` は使わない。

## 切り替わっていないセッション

PR に pending review を作って submit せず、ユーザーが GitHub の画面から submit する。
pending review が無ければ `create_review.sh` を `--event` を付けずに実行し、あれば `append_review.sh` で追記する。
`create_review.sh` が `pending_review_exists` を返したら `append_review.sh` に、`append_review.sh` が `{"error": "no_pending_review"}` を返したら `create_review.sh` に切り替える。

## script

```bash
bash "${SKILL_DIR}/scripts/create_review.sh" --owner "<owner>" --repo "<repo>" --pull-number <number> \
  --summary-body "<review 全体の要約>" --comments-json '<json array>' \
  [--event COMMENT|APPROVE|REQUEST_CHANGES] [--human-checked]

bash "${SKILL_DIR}/scripts/append_review.sh" --owner "<owner>" --repo "<repo>" --pull-number <number> \
  --comments-json '<json array>'
```

`--comments-json` には次の項目を持つオブジェクトの JSON 配列を渡す。

- `path` (必須): リポジトリのルートからのファイルパス
- `line` (必須): コメントを付ける行番号
- `body` (必須): コメントの本文
- `suggestion`: 提案するコード。script が suggestion ブロックで囲むので、3 連バッククォートを含めると script が拒否する
- `start_line`: 複数行にまたがるコメントの開始行
- `side`: diff の側。`LEFT` か `RIGHT`
