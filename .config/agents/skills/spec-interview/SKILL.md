---
name: spec-interview
description: >-
  まだ詰めていない変更について、インタビューを受けて spec を書いてほしいときに使う。
argument-hint: "[やりたいこと]"
disable-model-invocation: true
---

# spec-interview

ユーザーにはやりたいことがあるが、まだ考えきれていない。
spec に要ることが決まるまでユーザーにインタビューし、決まったら spec を書く。

やりたいこと: $ARGUMENTS

- 最初に writing-conventions skill を読み込み、spec の置き場所と書き方はそれに従う。
- 答えが互いに左右しない問いだけを一度に聞く。
- 案が分かれる決定は、2 つか 3 つの案を得失とともに示してから聞く。
- コードを読む、コマンドを実行するなどで確かめられる前提は、聞く前に確かめて spec に書く。
