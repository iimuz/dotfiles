# scope と size の組み合わせ

SKILL.md の「Test size」のうち、scope と size が対応しない場面を扱う。

scope と size は対応せず、置き場所は scope だけで決める。

- 狭い scope で medium: シェルスクリプトは外部のコマンドとファイルを使わずに書けないので、1 つの関数のロジックを確かめる unit test でも medium になることが多い。
  medium の中でも遅さと結果の揺れの主な原因 (ネットワーク、待ち、状態を持つプログラム) を避ければ、small に近い速さと安定を保てる。
- 広い scope で small: 外部とのやり取りを同じプロセスの中の test double に差し替えた integration test は small になる。
