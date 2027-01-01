#!/bin/sh
# Docker の bridge ネットワークのコンテナから link-local (169.254.0.0/16) への通信を、DNS を除いて拒否する。
# コンテナが乗っ取られても、クラウドの metadata service からホストの資格情報を取らせないため。
# host、macvlan、ipvlan ネットワークのコンテナの通信は DOCKER-USER を通らないので対象にならない。
# 何度実行してもよい。root で実行する。

set -eu

# Docker は既にある DOCKER-USER をそのまま使うので、Docker の起動前に作ってよい。
iptables -w -n -L DOCKER-USER >/dev/null 2>&1 || iptables -w -N DOCKER-USER

# 宣言した BLOCK-METADATA だけが 1 つの transaction で置き換わり、ほかのチェーンは --noflush で残る。
# DNS の許可が拒否より後ろに来ると、コンテナの名前解決が止まる。
iptables-restore -w --noflush <<'RULES'
*filter
:BLOCK-METADATA - [0:0]
-A BLOCK-METADATA -d 169.254.169.254/32 -p udp --dport 53 -j RETURN
-A BLOCK-METADATA -d 169.254.169.254/32 -p tcp --dport 53 -j RETURN
-A BLOCK-METADATA -d 169.254.0.0/16 -j REJECT
COMMIT
RULES

# 先に ACCEPT や RETURN があると拒否まで届かないので、有無 (-C) ではなく先頭にあるかを見る。
if [ "$(iptables -w -S DOCKER-USER 1)" != "-A DOCKER-USER -j BLOCK-METADATA" ]; then
  iptables -w -I DOCKER-USER -j BLOCK-METADATA
fi
