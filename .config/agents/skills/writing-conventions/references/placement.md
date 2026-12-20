# 置き場所

SKILL.md の「原則」と「置き場所」のうち、置く場所の一覧、正本の置き方、参照の向きの図を扱う。

## 置き場所と役割

- README.md: 人間の入口。
  目的、主なディレクトリの役割、代表的なコマンドを置く。
  値、手順、エージェント向けの指示は置かない。
- ディレクトリ直下の README.md: その構成物を人間が操作する手順。
  セットアップ、実行例、エラーパターン、ロールバック。
- CONTRIBUTING.md: リポジトリを開発する人間の手順。
  開発環境の用意、テストの実行、変更の出し方。
- エージェント向けの指示 (指示ファイル、スコープ条件付きのルール、skill): 次のセッションのエージェントに守らせる規約と手順。
  どれに置くかは SKILL.md の「エージェント向けの指示」で決める。
- `docs/design/`: 1 か所の実装に書けないものだけを置く。
  目的と non-goals と構成要素の境界、複数の実装が共有する概念と語彙、複数の構成要素にまたがり機械が確かめない不変条件、分担の線引き (決定的な検査と LLM の判断の境目など)。
  1 ファイル 1 ドメイン。
- `docs/adr/`: 決定とその却下案。
  ADR にするかは SKILL.md の「ADR にする決定」で決め、書くときは [adr.md](adr.md) に従う。
- `docs/reports/`: 判断や手順が固まるまで調査メモや計画を置く作業台。
  ファイル名に日付と主題を含める (`YYYY-MM-DD-{topic}.md`)。
  固まったら SKILL.md の「既存の文書を整理する」の手順で中身を移し、ファイルを消す。
- `docs/tmp/`: 使い捨てのスクリプトと出力、別のリポジトリに渡すための書き出し。
  コミットしない。
- lint とテスト: 機械が確かめる振る舞いと規則
- hook: 毎回の実行を保証したい処理。
  git の hook と、エージェントの設定に書く hook (Claude Code の settings.json、Codex の hooks.json) がこれにあたる。
- コードと設定: 値、フラグ、流れ、構造。
- PR の説明: 変更ごとの要求 (なぜ、何を変えたいか)、実装の選択とその理由、退けた案、移行の経緯、issue 番号への参照
- コミットメッセージ: その差分に固有の理由と変更履歴

## Single source of truth

正本は実装側に 1 つ置き、文書はそれをコピーせずにリンクする。
コードの定数で自然に表せない語彙は、実装側に定義ファイルを置いて lint に読ませ、正本にする。

## 参照の向き

```mermaid
flowchart LR
  Readme["README.md"]
  Contrib["CONTRIBUTING.md"]
  RootInstr["ルートの指示ファイル"]
  DirInstr["ディレクトリ直下の指示ファイル"]
  Rules["スコープ条件付きのルール"]
  Skills["skill の置き場所"]
  Design["docs/design/"]
  Adr["docs/adr/"]
  Impl["実装と定義ファイル"]

  Readme --> Design
  Contrib --> Design
  RootInstr --> Design
  DirInstr --> Design
  RootInstr --> DirInstr
  RootInstr --> Rules
  Rules --> Design
  Skills --> Design
  Design --> Adr
  Design --> Impl
  Readme --> Impl
  Contrib --> Impl
  RootInstr --> Impl
  DirInstr --> Impl
```

図の矢印と逆向きのリンクは張らない。
