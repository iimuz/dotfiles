# shellcheck shell=bash # bash と zsh の両方から source されるので shebang を持たない
# codex は -C/--cd のディレクトリで作業するので、名義もそのディレクトリの origin で決める。
# Usage: _agent_codex_target_dir <default_dir> <codex args...>
function _agent_codex_target_dir() {
  local target_dir="$1" prev='' arg
  shift
  for arg in "$@"; do
    [ "$arg" = "--" ] && break
    case "$prev" in
      -C | --cd) target_dir="$arg" ;;
    esac
    # codex の引数の解析は -C<dir> と -C=<dir> も受け付ける。
    case "$arg" in
      --cd=*) target_dir="${arg#--cd=}" ;;
      -C=*) target_dir="${arg#-C=}" ;;
      -C?*) target_dir="${arg#-C}" ;;
    esac
    prev="$arg"
  done
  printf '%s\n' "$target_dir"
}

# Codex を GitHub App の bot の名義で起動する。Codex の hook はセッションに環境変数を入れられないので、
# 起動の前に、作業するディレクトリについて gh-identity.sh --print が出す gh と git の名義の export を当て、
# 受け取った引数のまま codex を呼ぶ。AWS の config もエージェント用に切り替える。素の `codex` は人の名義のまま動く。
#
# 関数にするのは、ターミナルのタブで Orca がペインのシェルに定義する codex 関数を通すため。この関数は
# 起動のたびに --no-daemon などを足し、スクリプトの中から codex を呼ぶとそれが付かず、別のリポジトリの
# codex とサーバーを共有して Orca の表示が混ざる。シェルを通らない Orca のチャット形式は関数を
# 見つけられないので、同名のランチャー (agent-codex) がこのファイルを読み込んで関数に入る。シェルでは
# 関数が PATH より優先されるので、ランチャーを通るのはチャット形式だけになる。subshell で当てるのは、
# bot の名義と AWS の切り替えを人のシェルに残さないため。
function agent-codex() {
  local target_dir exports aws_exports
  target_dir="$(_agent_codex_target_dir "$PWD" "$@")"

  # 失敗したときに人の名義で黙って起動しないよう、eval の前に出力を変数で受けて終了コードを見る。
  exports="$("$HOME/.config/agents/hooks/gh-identity.sh" --print "$target_dir")" || {
    echo "agent-codex: failed to run $HOME/.config/agents/hooks/gh-identity.sh" >&2
    return 1
  }
  aws_exports="$("$HOME/.config/agents/hooks/aws-config.sh" --print)" || {
    echo "agent-codex: failed to run $HOME/.config/agents/hooks/aws-config.sh" >&2
    return 1
  }
  (eval "$exports" && eval "$aws_exports" && codex "$@")
}
