# stacked PR の rebase

親 PR (head branch が自分の PR の base branch である PR) が更新、マージ、GitHub 上で rebase されたときに、この worktree で checkout している自分の PR の branch だけを載せ直す。
親とほかの branch はそれを checkout している worktree の担当なので触らず、`origin/<親の branch>` だけを見る。
`gh stack rebase` と `gh stack sync` は stack の全 branch を rebase するので使わない。

## 流れ

最後に force push するので、次の順に進め、止まる条件に当たったらユーザーに伝えて止まる。

1. 状態を調べる
2. remote の変更を取り込む
3. new base と old base を決める
4. 重なる行を挙げる
5. rebase する
6. 結果を確かめる
7. push する
8. base branch を確かめる

## 1. 状態を調べる

```bash
gh pr view <自分の PR> --json baseRefName,headRefName,isDraft
gh pr list --head <自分の PR の base branch> --state all --json number,state,baseRefName,headRefOid,mergeCommit
```

`headRefName` が今の branch でなければ止まる。
2 つめのコマンドで、親 PR がマージ済みか、親の base branch、親の head とマージのコミットが分かる。
親のマージの後に GitHub が base branch を付け替えていると親 PR は見つからないので、ユーザーに親 PR を確かめ、その head branch で調べ直す。

## 2. remote の変更を取り込む

`git fetch` し、`git rev-parse origin/<自分の branch>` を「7. push する」の lease の値として控える。

remote にしか無いコミットを `git log -p HEAD..origin/<自分の branch>` で見て分ける。

- amend や rebase をする前の自分のコミットは、取り込まずに push で上書きする
- それ以外 (suggestion の適用、ほかの人の push、GitHub による rebase) は、上書きすると消えるので取り込む

取り込むときは、ローカルにしか無いコミットだけを remote の上に載せる。
fork-point が何も返さなければ止まる。

```bash
git merge-base --fork-point origin/<自分の branch> HEAD
git rebase --onto origin/<自分の branch> <fork-point>
```

載せた後の `git log origin/<自分の branch>..HEAD` には、ローカルにしか無かったコミットだけが並ぶ。

## 3. new base と old base を決める

- new base: 親がマージ済みなら `origin/<親の base branch>`、そうでなければ `origin/<親の branch>`
- rebase が要らないとき: 親がマージ済みで HEAD がマージのコミットを含むか、未マージで HEAD が `origin/<親の branch>` を含むとき (`git merge-base --is-ancestor <commit> HEAD` が 0 で終わる)。「7. push する」へ進む
- old base: 自分の branch がいま載っている親のコミット。
  親がマージ済みで HEAD が親の head のコミットを含めばそれ、それ以外は `git merge-base --fork-point origin/<親の branch> HEAD` で求める。
  親が書き換えられた後に初めて fetch した clone や、reflog が期限切れのときは何も返らないので、止まる

「6. 結果を確かめる」で使うので、`git rev-parse HEAD` を控える。

## 4. 重なる行を挙げる

```bash
git diff -U0 <old base> <new base>
git diff -U0 <old base> HEAD
```

2 つの diff を比べ、親の変更と自分の変更が重なる行を挙げる。
`-U0` が無いと、離れた変更が 1 つの hunk にまとまる。
親が直した行に自分のコードも同じ修正が要るときは、PR が draft かで入れ方を変える。

- draft でない: レビュアーが読んだコミットを変えないように、rebase の前に新しいコミットとして一番上に足す
- draft: 「5. rebase する」で conflict を解くときに、既存のコミットへ当ててよい

## 5. rebase する

```bash
git rebase --onto <new base> <old base>
```

- rebase 中の ours は new base の側、theirs は載せ直している自分のコミットである
- conflict は hunk ごとに両方の変更を残す。
  new base 側の変更が「4. 重なる行を挙げる」で足したコミットに任せたものだけなら、theirs を採る
- `git checkout --theirs <file>` はファイルごと置き換わり、conflict していない new base 側の変更まで消すので使わない
- 解いたら `git add <file>` し、`GIT_EDITOR=true git rebase --continue` で続ける

## 6. 結果を確かめる

`git diff -U0 <控えた HEAD> HEAD` が `git diff -U0 <old base> <new base>` と、「4. 重なる行を挙げる」で足した修正の分を除いて同じ変更かを確かめる。
lint とテストがあれば流すが、new base の変更が落ちても通ることがあるので、この比較の代わりにならない。

## 7. push する

HEAD が `origin/<自分の branch>` と同じなら push は要らない。

```bash
git push --force-with-lease=<自分の branch>:<控えた値> origin <自分の branch>
```

値を省くと、IDE などが裏で fetch したときに、ほかから push されたコミットを上書きする。
lease で拒まれたら remote が変わったので、「2. remote の変更を取り込む」からやり直す。

## 8. base branch を確かめる

親がマージ済みで、自分の PR の base branch が親の base branch でなければ、次で変えてよいかをユーザーに確かめる。

```bash
gh pr edit <自分の PR> --base <親の base branch>
```
