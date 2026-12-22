# 守るものとテストしないもの

SKILL.md の「テストしないもの」のうち、当てはめに迷いやすい項目の例外と例を扱う。

## Change-detector test

一般には、実装の写しになっていて意図した変更のたびに落ちるテストを指す。
ここではそれに加えて、定数や設定値をそのまま写したテストも含める。

次のものは写しに見えても利用者に見える振る舞いなので、守る。

- ラッパーが受け取った引数を、分けたり落としたりせずに外部コマンドに渡すこと
- 入れ替えると誤った結果のまま正常に終わる順番。
  たとえば、キャッシュを消した後にそれを作り直すコマンドが動く順番は、逆にするとキャッシュが消えたまま正常に終わる。
  確かめ方は [testable-code.md](testable-code.md#prefer-state-testing-over-interaction-testing) の Prefer state testing over interaction testing に従う。
- 前の処理が失敗したら次を実行しないこと。
  確かめ方は [testable-code.md](testable-code.md#controllers) の Controllers に従う。

例。

- 書かない: スクリプトがパッケージをインストールした後に設定のコマンドを呼ぶことを、stub の呼び出しの記録の行の順番で確かめるテスト。
  順番を入れ替えて黙って壊れるのでなければ、並びの写しにしかならない。
- 書かない: `--force` のような、コードに書いたまま渡すフラグがコマンドに渡ることを確かめるテスト。
- 守る: 利用者が渡した `--dry-run` が、ラッパーから外部コマンドまで届くことを確かめるテスト。

出典: [Testing on the Toilet: Change-Detector Tests Considered Harmful](https://testing.googleblog.com/2015/01/testing-on-toilet-change-detector-tests.html) (Google Testing Blog)。

## Don't test the framework

コードが言語やシェルの動きに頼っていて、書き換えると黙って壊れるものは、言語の保証ではなくコードの振る舞いとして守る。

- 守る: 環境変数を `VAR=x cmd` や subshell で渡し、呼び出し元のシェルに残さないこと。
  `export VAR=x` に書き換えると、後に続く処理が黙って影響を受ける。
- 書かない: `set -e` を書いたスクリプトが、失敗したコマンドで止まること。
  シェルが保証する動きで、自分のコードの誤りを拾わない。
