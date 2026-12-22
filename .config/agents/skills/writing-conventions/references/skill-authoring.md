# skill を作る、直す

SKILL.md と references の置き分け、description、仕様の制約、確かめ方を扱う。

- 置き分け: 起動する条件は description に置き、3 ステップ以上の手順と skill が実行する規則を本文に置く。
  SKILL.md には毎回要る内容と目次を置き、場面によってしか要らない詳細は `references/` へ 1 段だけ下げる。
  SKILL.md は 500 行未満、本文は 5000 トークン未満にする (どちらも推奨)。
- description: 起動するかは description と name で決まるので、何をするかと使う場面を、依頼に書かれる語で書く。
  似た skill と取り違えうるときは、使わない場面も書く。
  Codex CLI は既定で description を一覧に載せず name で選ぶので、name は仕事を表す語にする。
  一覧の既定の中身を確かめるときは [agent-differences.md](agent-differences.md) を読む。
- 仕様の制約: Claude Code と Codex の両方が読めるように、frontmatter は Agent Skills の仕様に合わせ、`skills-ref validate <skill のディレクトリ>` が使えれば通す。
  name はディレクトリ名と同じ 1〜64 文字の英小文字、数字、ハイフンにし、ハイフンを先頭と末尾に置かず続けない。
  description は 1〜1024 文字にする (どちらも仕様の制約)。
- 確かめ方: 書いた本人には description の曖昧さが見えないので、具体的な依頼を 2〜3 個想定して書き始め、起動するべき依頼と起動しないべき依頼で確かめる。
- script: 指示は解釈に幅があるので、毎回同じ結果が要る操作だけを script にし、判断が要る部分は指示で書く。

出典: 行数とトークン数、仕様の制約、`skills-ref validate` は [Specification](https://agentskills.io/specification) (Agent Skills)。
