# unit test と integration test の境目

SKILL.md の「Test scope」のうち、unit test と integration test の境目の基準と例を扱う。

- 外部の状態を stub や仮のものに差し替えても、検査するのがそれとのやり取りなら integration test のままにする。
- テストが作って引数で渡すファイルは入力であり、外部の状態には当たらない。
  テスト対象が自分で見に行く場所 (ホームディレクトリ、カレントディレクトリのリポジトリ) のファイルは外部の状態である。

例。

- unit test: 設定の行を組み立てる関数に値を渡し、出力された行を確かめる。
- unit test: symlink を張る関数に、テストが作ったパスを渡し、symlink が張られたことを確かめる。
- integration test: 組み立てた行をホームディレクトリの下の設定ファイルに書く関数を、仮のホームディレクトリで動かす。
- integration test: スクリプトの入口を、呼ぶ外部のコマンドを stub にして実行する。
