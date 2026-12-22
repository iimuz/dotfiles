---
name: superpowers-conventions
description: >-
  superpowers の skill (brainstorming、writing-plans、subagent-driven-development、
  executing-plans) を動かすとき、それらが作る design と plan のファイルを保存する、扱うとき、
  plan に ADR や設計文書を作る task を書くときに使う。
---

# superpowers-conventions

## 目的

作業の順序は superpowers に従う。
この skill は superpowers が作る design と plan のファイルの扱いのうち、superpowers の既定に無いものだけを決める。

## 保存先

design と plan の保存先は brainstorming と writing-plans の既定に従う。
リポジトリの文書規約が作業途中の成果物の置き場所を別に定めていても、そこへ移さない。

## design の書き方

design は writing-conventions の spec として書き、節と書き方はそちらに従う。

## 文書を作る task

plan に ADR や設計文書を作る task があるときは、writing-plans の既定どおり、plan にその文書の完成文を入れる。
承認後に実装する側は plan の文をコピーするので、文書の内容を規約に照らす場は plan を書く時点になる。
plan を書く側は完成文を書く前に writing-conventions を読む。
ユーザーにレビューを頼む前に、完成文をその skill で照合する。
照合の観点はその skill に従い、ここには書かない。

## 作業場所と統合

plan の task、step、全体の制約、合否の基準のどこにも、作業ブランチや worktree を作る、選ぶ、切り替える指示を書かない。
作業する checkout を指定する制約 (「primary checkout で作業する」など) と、この作業のブランチの push、PR の作成、merge も書かない。

作業場所は plan を実行する skill が using-git-worktrees で用意し、統合は finishing-a-development-branch が扱う。
plan にも書くと同じ作業を二重に指示することになる。
作業場所と統合を自分で決める無人の実行環境に plan を渡したときは、plan の指示がその契約とぶつかる。

PR の本文に必ず入れる事柄があるときは、task ではない節 (「PR に書くこと」など) に書く。

## コミットしない

`docs/superpowers/` と `.superpowers/` の下のファイルはコミットしない。
gitignore されていないリポジトリでは `git add -A` のような一括の stage でも含めない。
