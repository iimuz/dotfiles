# テンプレート

Mermaid の `flowchart LR` で AWS の構成図を書くときにコピーするテンプレート。

## アイコンのノードの一般形

アイコンのノードはすべてこの形で定義する。
画像の入れ方の規則は [SKILL.md](../SKILL.md) の「壊れやすい箇所」にある。

```text
nodeID["<img src='<SVG の URL>' height='60'><br><テキストのラベル。改行は <br>>"]
```

| 部分               | 用途                                                                                                    |
| ------------------ | ------------------------------------------------------------------------------------------------------- |
| `src`              | SVG アイコンの URL (Iconify など)。ラベル全体をダブルクォートで囲むので、属性値はシングルクォートで囲む |
| `height`           | アイコンの高さ (px)。アイコンの大きさはこれで決まる                                                     |
| `<img>` と文字の順 | `<img>` を先に書くとラベルはアイコンの下に出る。文字の後に `<br>` と `<img>` を書くと上に出る           |

- `width` は書かない。Mermaid が描画するときに、ラベルの中の画像の幅をラベルの幅 (`100%`) に書き換えるので効かない。
  SVG は縦横比を保ってその幅の中央に描かれるが、PNG などのラスター画像は横に伸びるので使わない
- アイコンが読めなくても図は描画される。アイコンの場所が空白か壊れた画像の枠になり、文字のラベルは残る
- `classDef default fill:none,stroke:none` でノードの枠を消し、アイコンと文字だけに見せる
- 辺はアイコンではなく、アイコンと文字を囲む見えない枠で止まる。ラベルが長いほど辺の端がアイコンから離れるので、
  長いラベルは `<br>` で折る

## 最小の例

```mermaid
---
title: AWS 構成の例
config:
  theme: neutral
  flowchart:
    nodeSpacing: 10
    rankSpacing: 30
---
flowchart LR

browser["<img src='https://api.iconify.design/material-symbols/globe-asia.svg' height='60'><br>ブラウザ"]

subgraph aws["AWS アカウント"]
  cf["<img src='https://api.iconify.design/logos/aws-cloudfront.svg' height='60'><br>CloudFront"]
  s3["<img src='https://api.iconify.design/logos/aws-s3.svg' height='60'><br>S3<br>SPA のバケット"]
  alb["<img src='https://api.iconify.design/logos/aws-elb.svg' height='60'><br>内部 ALB"]
  ecs["<img src='https://api.iconify.design/logos/aws-ecs.svg' height='60'><br>ECS Fargate"]
  rds["<img src='https://api.iconify.design/logos/aws-rds.svg' height='60'><br>Aurora PG"]
end

browser ----|"HTTPS"| cf
cf --- s3
cf --- alb
alb --- ecs
ecs --- rds

classDef default fill:none,stroke:none
style aws fill:#fff,color:#345,stroke:#345
```

## subgraph の入れ子と、見えない配置の補助

アカウント、リージョン、VPC、外部の境界を入れ子の `subgraph` で表し、
ラベルが空の見えない subgraph と見えない辺 `~~~` を組み合わせて配置を整える。

```mermaid
---
title: AWS 構成 (入れ子の subgraph と見えない配置)
config:
  theme: neutral
  flowchart:
    nodeSpacing: 10
    rankSpacing: 30
---
flowchart LR

browser["<img src='https://api.iconify.design/material-symbols/globe-asia.svg' height='60'><br>ブラウザ"]

subgraph aws["AWS アカウント"]
  subgraph g-cdn[" "]
    cf-spa["<img src='https://api.iconify.design/logos/aws-cloudfront.svg' height='60'><br>CloudFront<br>SPA"]
    cf-img["<img src='https://api.iconify.design/logos/aws-cloudfront.svg' height='60'><br>CloudFront<br>画像"]
  end

  subgraph vpc["VPC (ap-northeast-1)"]
    alb["<img src='https://api.iconify.design/logos/aws-elb.svg' height='60'><br>内部 ALB"]
    ecs["<img src='https://api.iconify.design/logos/aws-ecs.svg' height='60'><br>ECS Fargate"]
    aurora["<img src='https://api.iconify.design/logos/aws-aurora.svg' height='60'><br>Aurora PG"]
  end

  subgraph g-aux[" "]
    dynamodb["<img src='https://api.iconify.design/logos/aws-dynamodb.svg' height='60'><br>DynamoDB"]
    kms["<img src='https://api.iconify.design/logos/aws-kms.svg' height='60'><br>KMS"]
  end
end

browser ----|"HTTPS"| cf-spa
cf-spa --- alb
alb --- ecs
ecs --- aurora
ecs --- dynamodb
ecs --- kms

g-cdn ~~~ vpc ~~~ g-aux

classDef default fill:none,stroke:none
classDef group fill:none,stroke:none
class g-cdn,g-aux group
style aws fill:#fff,color:#345,stroke:#345
style vpc fill:#fff,color:#0a0,stroke:#0a0
```

## 辺の書き方

| 書き方                | 意味            | 使う場面                                                   |
| --------------------- | --------------- | ---------------------------------------------------------- |
| `A --- B`             | 同期の呼び出し  | 既定                                                       |
| `A ----\|"label"\| B` | ラベル付きの辺  | ホスト名、パス、プロトコルを辺に書きたいとき               |
| `A -.-> B`            | 点線 (向きあり) | 非同期、設定の参照、OIDC、帯域外の流れ                     |
| `A ~~~ B`             | 見えない辺      | 配置のためだけに使う (subgraph 同士の縦の並びを決めるなど) |

辺の長さはダッシュの数で決まる。

- `-` 短い
- `---` 中くらい
- `-----` 長い (subgraph の間の辺にラベルを付けるときは、ラベルが収まるよう長い辺にする)

## コンソールへの click

```text
click nodeID href "<URL>" _blank
```

## スタイル

```text
classDef default fill:none,stroke:none
classDef group fill:none,stroke:none
style <subgraphID> fill:#fff,color:#345,stroke:#345
style <subgraphID> fill:#fff,color:#0a0,stroke:#0a0       %% VPC は緑系
style <subgraphID> fill:#fff,color:#888,stroke:#888       %% 外部サービスは灰色
style <subgraphID> fill:#fff8c4,color:#a80,stroke:#a80,stroke-width:2px  %% 差分の強調
class <id1>,<id2> group                                    %% ラベルが空の subgraph の枠を消す
```

## 比較図 (before/after、案 A と案 B)

比較を読みやすくするために、次のようにする。

1. 両方の図で同じノード ID と配置を使い回し、読み手の視線が同じ場所に落ちるようにする
2. 差分のノードだけを `classDef diff` (淡い黄色の塗りとオレンジの枠) で目立たせる
3. 図のすぐ後に比較表を置く

```mermaid
---
title: 案 B (差分を強調)
config:
  theme: neutral
  flowchart:
    nodeSpacing: 10
    rankSpacing: 30
---
flowchart LR

browser["<img src='https://api.iconify.design/material-symbols/globe-asia.svg' height='60'><br>ブラウザ"]

subgraph aws["AWS アカウント"]
  alb["<img src='https://api.iconify.design/logos/aws-elb.svg' height='60'><br>ALB"]
  ecs["<img src='https://api.iconify.design/logos/aws-ecs.svg' height='60'><br>ECS Fargate"]
  subgraph batch["バッチ"]
    ec2["<img src='https://api.iconify.design/logos/aws-ec2.svg' height='60'><br>EC2 ワーカー"]
  end
end

browser ----|"HTTPS"| alb
alb --- ecs
ecs --- ec2

classDef default fill:none,stroke:none
style aws fill:#fff,color:#345,stroke:#345

%% 変えたノード: classDef diff と class
classDef diff fill:#fff8c4,stroke:#a80,stroke-width:2px
class ecs diff
%% 丸ごと足した subgraph: style
style batch fill:#fff8c4,color:#a80,stroke:#a80,stroke-width:2px
```
