# Change-detector test

SKILL.md の「Change-detector test」の範囲と、写しに見えても守るものを扱う。

一般には、実装の写しになっていて意図した変更のたびに落ちるテストを指す。
ここではそれに加えて、定数や設定値をそのまま写したテストも含める。

次のものは写しに見えても利用者に見える振る舞いなので、守る。

- ラッパーが受け取った引数を、分けたり落としたりせずに外部コマンドに渡すこと
- 入れ替えると誤った結果のまま正常に終わる順番。
  たとえば、キャッシュを消した後にそれを作り直すコマンドが動く順番は、逆にするとキャッシュが消えたまま正常に終わる。
  確かめ方は [prefer-state-testing.md](prefer-state-testing.md) に従う。
- 前の処理が失敗したら次を実行しないこと。
  確かめ方は [controllers.md](controllers.md) に従う。

例。

- 書かない: スクリプトがパッケージをインストールした後に設定のコマンドを呼ぶことを、stub の呼び出しの記録の行の順番で確かめるテスト。
  順番を入れ替えて黙って壊れるのでなければ、並びの写しにしかならない。
- 書かない: `--force` のような、コードに書いたまま渡すフラグがコマンドに渡ることを確かめるテスト。
- 守る: 利用者が渡した `--dry-run` が、ラッパーから外部コマンドまで届くことを確かめるテスト。

出典: [Testing on the Toilet: Change-Detector Tests Considered Harmful](https://testing.googleblog.com/2015/01/testing-on-toilet-change-detector-tests.html) (Google Testing Blog)。
