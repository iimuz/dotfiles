# PR のレビューコメントへの対応と返信

直すことと返信することは別の依頼として扱う。
直すのはユーザーが直すこと (「対応して」を含む) を頼んだときで、そのときも返信はしない。
返信はユーザーが返信を頼んだときだけ出す。

## コメントを分ける

未解決のレビューコメントを、参照先のコードを読んで次のどれかに分ける。
スレッドが resolve されたかは REST の API に無いので、`gh api graphql` で `reviewThreads` の `isResolved` を読む。

- fix: 実際の問題を指し、具体的な変更が出る。問いの形のコメントでも、調べて変更が出るなら fix にする
- answer: 変更が要らない確かな理由がある。質問、確認の依頼、対応済みのコメント、調べて否定される主張がこれにあたる
- skip: fix とも answer とも決められない (曖昧か主観的、レビュアーの意図を特定できない)。迷ったら skip にし、ユーザーに判断を任せる

分けて直すときは次に従う。

- レビュアーが求めた範囲で直し、挙げていない改善を足さない。より良い解決策は代替案として示す
- 指摘と同じパターンの箇所がほかにあれば、合わせて直す箇所として示す
- コメントが規約や原則 (writing-conventions の規則や ADR など) を挙げるときは、その規約で判断する。
  同じパターンがほかの箇所にあることは、そのままにする理由にならない

結果はコメントごとに、分類、comment_id と場所、理由 (fix は変えること) を数行で示す。

## 返信する

返信は submit を待たずにすぐ PR に出る。
レビュアーは返信と差分を見て resolve するかを決めるので、直したときは何を変えたかと commit を、変えないときはその理由を 1〜3 文で書く。
調べた過程と、指摘の言い直しは書かない。
返信で挙げる commit は push 済みのものだけにし、push していなければ返信の前にユーザーに伝える。

### bot に切り替わったセッション

返信が誰の言葉かで、手順が分かれる。

- ユーザーの指摘、指示、判断を伝える返信は、文面を会話で見せ、ユーザーが OK と言ってから `reply_review.sh` に `--human-checked` を付けて実行する
- エージェントが自分の作業を報告する返信 (直した内容、変更しない理由) は、文面を見せずに `reply_review.sh` を `--human-checked` を付けずに実行する

### 切り替わっていないセッション

返信はユーザーのアカウントの名義で出るので、文面を会話で見せ、ユーザーが OK と言ってから `reply_review.sh` を `--human-checked` を付けずに実行する。

### pending review が残っているとき

返信するアカウントの pending review が PR に残っていると、GitHub は返信を拒み、`reply_review.sh` は `http_status` が 422 の `gh_api_failed` を返す。
422 はほかの原因でも返るので、`stderr` を読み、pending review が残っているかを確かめる。
pending review はその持ち主のアカウントにだけ見える。

```bash
gh api "repos/<owner>/<repo>/pulls/<number>/reviews" --paginate \
  --jq '.[] | select(.state == "PENDING") | {id, user: .user.login}'
```

pending review が原因のときは、再実行せず、pending review を submit も削除もせずに、返信の文面とあわせてユーザーに伝えて止まる。

### reply_review.sh

`--comment-id` にはスレッドの最初のコメントの REST の id を渡す。
GraphQL では `comments.nodes.databaseId` がそれにあたり、`id` はノード ID なので渡せない。
GitHub は返信への返信を受け付けない。

```bash
bash "${SKILL_DIR}/scripts/reply_review.sh" --owner "<owner>" --repo "<repo>" --pull-number <number> \
  --comment-id <id> [--human-checked] --body-file - <<'EOF'
<返信の本文>
EOF
```
