# Prefer state testing over interaction testing

SKILL.md の「Prefer state testing over interaction testing」で、守る順番を状態で確かめる例を扱う。

stub の呼び出しの記録を見ると、どの順で呼んだかという実装を確かめることになる。
守りたい順番は、それが崩れたときに残る状態で確かめる。

例。
キャッシュを消してから作り直す順番を守りたいとき、キャッシュを作り直すコマンドの stub がディレクトリを作るようにする。
テストは処理の後にディレクトリがあることを確かめる。
削除と作り直しの順番を入れ替えると、作り直したディレクトリが消えてテストが落ちる。

出典: [Software Engineering at Google, Chapter 13: Test Doubles](https://abseil.io/resources/swe-book/html/ch13.html)。
