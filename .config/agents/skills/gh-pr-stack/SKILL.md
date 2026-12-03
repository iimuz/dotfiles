---
name: gh-pr-stack
description: >-
  stacked PR で、parent PR が更新されたとき、マージされたとき、GitHub 上で stack が rebase されたときに、
  自分の PR の branch をそれに合わせて rebase するのに使う。
---

# gh-pr-stack

stacked PR で parent PR が変わったときに、自分の PR の branch を rebase し直す。
parent PR は、head branch が自分の PR の base branch になっている PR を指す。

扱うのは、この worktree で checkout している自分の branch だけである。
parent の branch は、それを checkout している worktree の担当なので触らず、`origin/<parent の branch>` だけを見る。
`gh stack rebase` と `gh stack sync` は stack の全 branch をまとめて rebase するので使わない。

## 流れ

1. parent PR を調べる
2. remote の変更を取り込む
3. new base と old base を決める
4. 重なる行を挙げる
5. rebase する
6. 結果を確かめる
7. push する
8. base branch を確かめる

## parent PR を調べる

1. 自分の PR の base branch と、draft かどうかを確かめる。

   ```bash
   gh pr view <自分の PR> --json baseRefName,isDraft
   ```

2. その base branch を head branch に持つ PR (parent PR) の状態を確かめる。
   マージ済みか (`MERGED`)、parent の base branch、head のコミット、マージのコミットが分かる。

   ```bash
   gh pr list --head <その base branch> --state all --json number,state,baseRefName,headRefOid,mergeCommit
   ```

parent PR のマージの後に GitHub が自分の PR の base branch を付け替えていると、parent PR は見つからない。
そのときはユーザーに parent PR を確かめ、その head branch で `gh pr list` をやり直す。

## remote の変更を取り込む

1. fetch して、`origin/<自分の branch>` のコミットを控える。
   push の lease に使う。

   ```bash
   git fetch
   git rev-parse origin/<自分の branch>
   ```

2. remote にしか無いコミットを、変更の中身と一緒に見る。
   無ければ「new base と old base を決める」へ進む。

   ```bash
   git log -p HEAD..origin/<自分の branch>
   ```

3. コミットの中身を見て分ける。
   ローカルで amend や rebase をする前の自分のコミットなら、取り込まずに push で上書きする。
   それ以外 (suggestion の適用、ほかの人の push、GitHub による rebase) は次で取り込む。
   GitHub による rebase なら、自分のコミットと同じ変更のコミットに加えて、parent のコミット (マージのコミットなど) も並ぶ。
4. remote が変わる前のコミットを探し、ローカルにしか無いコミットだけを remote の上に載せる。
   conflict は「rebase する」と同じに解く。

   ```bash
   git merge-base --fork-point origin/<自分の branch> HEAD
   git rebase --onto origin/<自分の branch> <fork-point の結果>
   ```

   ローカルにしか無いコミットが無ければ、`origin/<自分の branch>` に移るだけになる。
   fork-point が何も返さなければ、止まってユーザーに伝える。

5. 取り込んだ結果を確かめる。
   remote の上に、ローカルにしか無かったコミットだけが並んでいればよい。

   ```bash
   git log origin/<自分の branch>..HEAD
   ```

## new base と old base を決める

1. new base を決める。
   new base は rebase で載せる先で、parent PR がマージ済みなら `origin/<parent の base branch>`、そうでなければ `origin/<parent の branch>` である。
2. rebase が要るかを見る。
   次のどちらかなら要らないので、「push する」へ進む。
   GitHub が rebase 済みのときや、parent の更新がまだ push されていないときがこれに当たる。
   - parent PR がマージ済みで、HEAD がマージのコミットを含む。
   - parent PR がマージされておらず、HEAD が `origin/<parent の branch>` を含む。

   含むかどうかは次で見る。
   終了コードが 0 なら含む。

   ```bash
   git merge-base --is-ancestor <コミット> HEAD
   ```

3. old base を決める。
   old base は、自分の branch がいま載っている parent のコミットである。
   parent PR がマージ済みで、HEAD が parent の head のコミットを含むなら、それが old base になる。
   それ以外は次で探す。

   ```bash
   git merge-base --fork-point origin/<parent の branch> HEAD
   ```

   parent が書き換えられた後に初めて fetch した clone や、reflog が期限切れのときは何も返らない。
   そのときは止まってユーザーに伝える。

4. HEAD を控える。
   「結果を確かめる」で使う。

   ```bash
   git rev-parse HEAD
   ```

## 重なる行を挙げる

1. 次の 2 つの diff を比べ、new base の変更と自分の変更が重なる行をすべて挙げる。
   `-U0` を付けないと、離れた変更が 1 つの hunk にまとまり、重ならない行まで数えてしまう。

   ```bash
   git diff -U0 <old base> <new base>
   git diff -U0 <old base> HEAD
   ```

2. 重なる行ごとに、自分のコードにも同じ修正が要るかを決める。
   要るときは、PR が draft かどうかで入れ方を変える。
   - draft でない: レビュアーが読んだコミットを変えないように、rebase の前に、新しいコミットとしていまの branch の一番上に足す。
   - draft: 「rebase する」で conflict を解くときに、自分のコードへ同じ修正を当てた形にしてよい。
     修正は、その行を入れた既存のコミットに入る。

## rebase する

1. new base の上に、自分のコミットだけを載せ直す。

   ```bash
   git rebase --onto <new base> <old base>
   ```

2. conflict は hunk ごとに解く。
   rebase 中の ours は new base (と載せ直し済みの自分のコミット) の側、theirs はいま載せ直している自分のコミット (`>>>>>>>` の側) である。
   - 基本は両方の変更を残す。
   - hunk の new base 側の変更が、すべて一番上に足したコミットに任せたものなら、theirs を採る。
     どれが new base 側の変更かは、挙げた行と照らして見分ける。
   - `git checkout --theirs <file>` は使わない。
     ファイルごと置き換わり、conflict していない hunk の new base 側の変更まで消える。
3. 解いたファイルを add して、rebase を続ける。
   `GIT_EDITOR=true` は、コミットメッセージの editor を開かずに続けるために付ける。

   ```bash
   git add <file>
   GIT_EDITOR=true git rebase --continue
   ```

## 結果を確かめる

1. 次の 2 つの diff が同じ変更になっているかを見る。
   違ってよいのは、自分のコードに当てた同じ修正の分だけである。

   ```bash
   git diff -U0 <控えた HEAD> HEAD
   git diff -U0 <old base> <new base>
   ```

2. lint とテストがあれば流す。
   lint とテストは new base の変更が落ちていても通ることがあるので、上の比較の代わりにはならない。

## push する

HEAD が `origin/<自分の branch>` と同じなら push は要らない。
それ以外は次で push する。
`<控えた値>` は「remote の変更を取り込む」で控えたコミットである。

```bash
git push --force-with-lease=<自分の branch>:<控えた値> origin <自分の branch>
```

値を省くと、IDE などが裏で fetch したときに、ほかから push されたコミットを上書きする。
lease で拒まれたら、fetch の後に remote が変わっている。
「remote の変更を取り込む」からやり直す。

## base branch を確かめる

parent PR がマージ済みで、自分の PR の base branch が parent の base branch でなければ、次で変えてよいかをユーザーに確かめる。

```bash
gh pr edit <自分の PR> --base <parent の base branch>
```
