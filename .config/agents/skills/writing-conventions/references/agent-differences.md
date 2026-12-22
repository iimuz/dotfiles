# エージェントごとの違い

Claude Code と Codex の指示ファイルと skill の読み込み、公式の仕組み、強制が届かない場面を扱う。
どれもバージョンで変わる。

## Claude Code

- 指示ファイルは CLAUDE.md で、1 ファイル 200 行未満にする (推奨)。
- 既定では作業ディレクトリとその上に CLAUDE.md、CLAUDE.local.md、`.claude/CLAUDE.md` のどれも無いときだけ、代わりに AGENTS.md を読む。
  両方を読ませるには、CLAUDE.md で `@AGENTS.md` を import するか、`/config` の Project instructions を `claude-md-and-agents-md` にする。
- `@path` で取り込んだファイルは取り込む側の指示ファイルと一緒に読み込まれるので、整理にはなるが読み込む量は減らない。
- 作業ディレクトリより下の指示ファイルは起動時には読まれず、そのディレクトリのファイルを読むか書いたときに読み込まれる。
- スコープ条件付きのルールは `.claude/rules/` に置き、paths frontmatter を付ける。
  対象のファイルを扱うときに読み込まれる。
  paths の無いファイルは起動時に無条件で読み込まれる。
- CLAUDE.md が `@AGENTS.md` で AGENTS.md を取り込むと、AGENTS.md に置いた Codex 向けの案内 (スコープ条件付きのルールと、下のディレクトリの AGENTS.md への案内) も読み込まれ、Claude Code 自身の読み込みと重なる。
  案内は 1 行なので、重なっても残す。
- skill は `.claude/skills/` に置く。
  ユーザーが呼んだときだけ使う skill は frontmatter に `disable-model-invocation: true` を書く。
- 公式の仕組み: CLAUDE.md、`.claude/rules/`、skill、subagent、hook、permissions の allow と deny、sandbox、managed settings、plugin、auto memory、`/doctor prompt-audit` (指示ファイルの監査)。
- 強制が届かない場面:
  - Stop hook は、間に tool の呼び出しが無いまま 8 回続けて block すると次の block が無視される (設定で変えられる既定値、`CLAUDE_CODE_STOP_HOOK_BLOCK_CAP`)。
  - `prompt` と `agent` の hook は別のモデルが判定するので、決定的でない。
  - リポジトリの hook は、各人が workspace trust を承認するまで動かない。
  - cloud の Project thread と、repo が 2 つ以上の cloud session は、repo の `.claude/settings.json` の deny ルールと hook を読まない。
    deny ルールは組み込みの GitHub の tool にも効かないので、merge を止めるのは branch の規則である。
  - sandbox が制限するのは shell コマンドとそこから起動したものだけである。

出典: [Memory](https://code.claude.com/docs/en/memory)、[Best practices for Claude Code](https://code.claude.com/docs/en/best-practices)、[Rethinking Claude Code best practices](https://claude.dev/blog/rethinking-claude-code-best-practices/) (Anthropic)。

## Codex

- 指示ファイルは AGENTS.md である。
- 起動時にリポジトリのルートから作業ディレクトリまでの各ディレクトリで、AGENTS.override.md、AGENTS.md、設定した fallback の名前の順に最初に見つかった 1 つだけを読み、ルートから順に連結する。
  合計が `project_doc_max_bytes` (設定で変えられる既定値、32 KiB) に達するとそれより後のファイルを足さないので、上のディレクトリの指示ファイルほど小さく保つ。
  作業ディレクトリより下の AGENTS.md は読み込まれないことがあるので、読ませたいディレクトリはルートの AGENTS.md から「このディレクトリのファイルを触るときは、このファイルを読む」という 1 行で案内する。
- paths で読み分ける仕組みは無い。
- skill は `.agents/skills/` に置く。
  Codex CLI は skill の一覧に既定で name と場所だけを載せ、description を載せない (0.176.0 以降)。
  `config.toml` の `[features]` で `omit_skill_descriptions = false` にすると載る。
  一覧には context window の 2% までを使う (設定で変えられる既定値、`skills.max_context_tokens`)。
  ユーザーが呼んだときだけ使う skill は `agents/openai.yaml` に `policy.allow_implicit_invocation: false` を書く。
- 公式の仕組み: AGENTS.md、skill、hook (managed なものは `requirements.toml`)、rules (`.rules` ファイルによるコマンドの許可と禁止)、`config.toml` の承認と sandbox の設定。
- 強制が届かない場面: 公式の文書は hook を完全な強制の境界ではなくガードレールとしている。
  - managed でない hook は、定義の hash ごとに trust されるまで動かない。
  - PreToolUse の hook は、hosted tool (WebSearch など) と MCP Apps からの直接の呼び出しには掛からない。
  - MCP の tool の hook のエラーは操作を止めず、PreToolUse の hook のエラー、タイムアウト、不正な応答はツールの実行を止めないことがある。

出典: [AGENTS.md](https://learn.chatgpt.com/docs/agent-configuration/agents-md)、[Build skills](https://learn.chatgpt.com/docs/build-skills)、[Hooks](https://learn.chatgpt.com/docs/hooks) (OpenAI)。
