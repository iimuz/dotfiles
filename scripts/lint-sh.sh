#!/usr/bin/env bash
# lint:sh の task が引数なしで呼ばれたときに、リポジトリのシェルスクリプトを選んで shellcheck に渡す。

# 追跡済みか ignore されていないシェルスクリプトのパスを NUL 区切りで出す。
# 拡張子の無いファイルは、shebang が bash か sh のものだけを選ぶ。
list_shell_files() {
  local f first
  local shebang='^#!.*[[:space:]/](ba)?sh([[:space:]]|$)'
  # 改行や " を含むパスも元の名前のまま扱うため、NUL 区切りで受け取る
  git ls-files -z -co --exclude-standard --deduplicate |
    while IFS= read -r -d '' f; do
      # 削除をステージする前の追跡済みファイルも一覧に残る
      [[ -f $f ]] || continue
      case "${f##*/}" in
        *.sh | *.bash | *.bats) ;;
        # .bashrc のように先頭のドットは拡張子とみなさない
        ?*.?*) continue ;;
        *)
          # 改行で終わらない 1 行だけのファイルでは、read は行を読んだうえで失敗を返す
          IFS= read -r first <"$f" || [[ -n $first ]] || continue
          [[ $first =~ $shebang ]] || continue
          ;;
      esac
      printf '%s\0' "$f"
    done
}

[[ ${BASH_SOURCE[0]} == "$0" ]] || return 0

set -euo pipefail
list_shell_files | xargs -0 -r shellcheck --
