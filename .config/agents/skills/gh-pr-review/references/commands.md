# gh の出力の読み方

PR の確認で使う gh の出力のうち、読み違えやすいものを扱う。

## PR と CI

- `gh pr view --json` の `statusCheckRollup` には古い実行が混ざるので、CI は `gh pr checks <PR> --json name,state,bucket,workflow,link` の `bucket` で見る。
- `gh pr checks` は check が 1 つも無いと、JSON を出さずに `no checks reported` を出して 0 以外で終わる。
  これは gh の失敗ではなく、CI が無いことを示す。
  標準出力が JSON の配列なら、終了コードに関わらず `bucket` を読む。
- `mergeable` の `UNKNOWN` は、GitHub がまだ計算していない状態である。
- `reviewDecision` が空なのは、必須の承認が無いリポジトリである。
- `git rev-parse HEAD` が `headRefOid` と同じで、`git status --porcelain --untracked-files=no` が空なら、作業ツリーは PR の head である。

## Issue と、そのリンクが指すファイル

- `gh issue view` は `--json` に `comments` を指定しないとコメントを返さない。
  `--comments` は出力がパイプのときコメントだけを出して本文を出さないので、`gh issue view <N> -R <owner>/<repo> --json title,body,state,comments` で読む。
- closing の Issue のリポジトリは `closingIssuesReferences[].repository` にあり、PR のリポジトリと違うことがある。
- 作業ツリーは PR の head なので、Issue のリンクが指すファイルはリンクの ref から `gh api "repos/<owner>/<repo>/contents/<path>?ref=<ref>" -H "Accept: application/vnd.github.raw"` で読む。

## レビュースレッドとコメント

- スレッドが resolve されたかは REST の API に無いので、`gh api graphql` の `pullRequest.reviewThreads` (`isResolved`、`isOutdated`、`path`、`line`、`originalLine`、`comments`) で読む。
  レビュー本文 (`reviews`) と会話欄のコメント (`comments`) も同じクエリで取れる。
- `gh api graphql` では owner と repo を `-f` で渡す。
  `-F` は数字や `true` に見える値の型を変えるので、PR 番号だけに使う。
- `pageInfo.hasNextPage` が `true` のものがあれば、続きを読んでいないことを「人に確かめたいこと」に書く。
- outdated のスレッドは `line` が null なので、場所は `originalLine` で示す。
  outdated は指摘の行が後の commit で変わった手がかりで、指摘に応えたかは変更を読んで決める。

## bot と人の確認の署名

`author.__typename` が `Bot` のものを bot とする。
GraphQL の bot の login には `[bot]` が付かないので、login の末尾では見分けない。
スレッドが bot のものかは、スレッドを始めた書き込みで決める。

本文の最後の行が人の確認の署名であるものは、`Bot` でも bot とせず、人の書き込みとして扱う。
この署名は bot の名義で投稿するセッションが、人が会話で確かめた書き込みの最後に付ける。
本文の末尾の空白と改行を除き、最後の行が次のどちらかの文と一致するときだけを署名とする。
署名をコードブロックや引用の中にコピーした書き込みは、最後の行が署名にならないので数えない。

今の署名:

```text
<sub>👤 Checked by a human · drafted by an AI agent</sub>
```

旧い署名。新しくは出さないが、投稿済みの書き込みに残っているので読む:

```text
<sub>👤 Checked by a human · drafted by Claude Code</sub>
```
