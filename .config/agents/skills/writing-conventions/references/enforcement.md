# 強制に置く規則

SKILL.md の「守らせる力」のうち、強制 (lint、テスト、CI、hook、deny ルール) に置くかの判断を扱う。

強制は判断の余地を残さないので、次をすべて満たす規則だけを置く。

- 例外が無い。
- 守らせたい場面に仕組みが届く。
  エージェントの hook と deny ルールが届くかを確かめるときは [agent-differences.md](agent-differences.md) を読む。
- 仕組みが決定的に判定する。
- 仕組みが失敗したときに止まる。

hook と deny ルールが 40 個ほどに増えたら、多くはエージェントの判断に任せられる好みなので見直す (目安)。

出典: 例外の無い規則に限ることと 40 個の目安は [Best practices for Claude Code](https://code.claude.com/docs/en/best-practices) (Anthropic) の Enforce the rules that can't have exceptions。
