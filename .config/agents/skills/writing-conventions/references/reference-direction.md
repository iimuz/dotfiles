# 参照の向き

SKILL.md の「参照の向き」で、リンクを張ってよい向きを図で示す。
矢印と逆向きのリンクは張らない。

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

README.md、CONTRIBUTING.md とルートの指示ファイルはそれぞれ読み手の違う入口なので、この 3 つの間にはどちらの向きにもリンクを張らない。
