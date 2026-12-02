#!/usr/bin/env bash
# git の pre-push フック（ci-standard の標準。テストを push 前にローカルで毎回回す）。
#
# 入れ方（リポジトリ直下で）:
#   mkdir -p .githooks && cp <skill-dir>/templates/pre-push.sh .githooks/pre-push
#   chmod +x .githooks/pre-push && git config core.hooksPath .githooks
#   （clone し直すたびに core.hooksPath の設定が要る。README に書いておく）
#
# 実行するコマンドの決め方（上から先に見つかったもの）:
#   1. 環境変数 PREPUSH_CMD
#   2. scripts/prepush-test.sh（実行できるファイル）
#   3. package.json に test script → npm test / pyproject.toml・pytest.ini → pytest / go.mod → go test ./...
# どれも見つからないときは、黙って通さず警告を出して通す（検査が走っていないことが見えるように）。
#
# 飛ばすとき: SKIP_PREPUSH=1 git push（飛ばしたことを標準エラーに出す。常用しない）。
set -uo pipefail

root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "[pre-push] git リポジトリ外で実行されたため何もしない" >&2; exit 0; }
cd "$root" || exit 0

# ブランチ・タグの削除だけの push は検査しない（push 対象の行が 1 本以上あり、すべて削除のとき）。
lines=0; pushing=0
zero=0000000000000000000000000000000000000000
while read -r _lref lsha _rref _rsha; do
  lines=$((lines + 1))
  [ "$lsha" != "$zero" ] && pushing=1
done
if [ "$lines" -gt 0 ] && [ "$pushing" = 0 ]; then
  exit 0
fi

if [ "${SKIP_PREPUSH:-}" = 1 ]; then
  echo "[pre-push] 警告: SKIP_PREPUSH=1 のためテストを飛ばして push します" >&2
  exit 0
fi

if [ -n "${PREPUSH_CMD:-}" ]; then
  cmd=$PREPUSH_CMD
elif [ -x scripts/prepush-test.sh ]; then
  cmd=./scripts/prepush-test.sh
elif [ -f package.json ] && grep -q '"test"[[:space:]]*:' package.json; then
  cmd="npm test"
elif [ -f pytest.ini ] || [ -f pyproject.toml ]; then
  cmd="pytest"
elif [ -f go.mod ]; then
  cmd="go test ./..."
else
  echo "[pre-push] 警告: 実行するテストコマンドが見つからないため、検査せずに通します。PREPUSH_CMD か scripts/prepush-test.sh を用意してください" >&2
  exit 0
fi

echo "[pre-push] テストを実行します: $cmd" >&2
if bash -c "$cmd" >&2; then
  exit 0
fi
echo "[pre-push] テストが失敗したため push を止めました（急ぎで飛ばすときだけ SKIP_PREPUSH=1）" >&2
exit 1
