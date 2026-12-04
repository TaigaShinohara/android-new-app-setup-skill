#!/bin/bash
# Usage: check_new_app.sh <project dir> <repo name>   (read-only; Notion is checked separately)
set -uo pipefail
[ $# = 2 ] || { echo "usage: $0 <project dir> <repo name>" >&2; exit 2; }
SCRIPTS=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
cd "$1" || exit 2
NAME=$2; ng=0
check() { local label=$1; shift; if "$@" >/dev/null 2>&1; then echo "OK  $label"; else echo "NG  $label"; ng=$((ng+1)); fi; }

export TITLE="$NAME / Android署名 / 現役"
ITEM_JSON=$(op item get "$TITLE" --vault Developer --format=json) || echo "注意: 1Passwordを読めません（承認待ちや未サインインでも、下の1Password関連はNGになります）"
FP=$(printf '%s' "${ITEM_JSON:-}" | jq -r '.fields[]|select(.label=="certificateSHA256")|.value' 2>/dev/null)
export ITEM_ID=$(printf '%s' "${ITEM_JSON:-}" | jq -r '.id' 2>/dev/null)
check "1Passwordに項目と指紋がある" test ${#FP} = 64
check "1Passwordに鍵ファイルがあり手元と一致" bash -c 'cmp -s <(op read "op://Developer/$ITEM_ID/keystore") ".local/'"$NAME"'.keystore"'
check "鍵と設定がGit対象外" bash -c 'git check-ignore -q ".local/'"$NAME"'.keystore" && git check-ignore -q .local/signing.properties'
check "鍵や秘密の設定が追跡も履歴にもない" bash -c 'out=$(git log --all --name-only --pretty=format:) && ! grep -qE "\.(keystore|jks)$|(^|/)(key|signing)\.properties$|^\.local/" <<<"$out"'
check "ビルド設定に同じ指紋の照合と専用鍵の適用がある" bash -c '[ -n "'"$FP"'" ] && git grep -q "'"$FP"'" -- "*.gradle.kts" && git grep -q "signingConfigs.getByName(\"persistent\")" -- "*.gradle.kts"'
check "未コミットの変更がない" bash -c '[ -z "$(git status --porcelain)" ]'
check "GitHubリポジトリが非公開" bash -c '[ "$(gh repo view --json visibility -q .visibility)" = PRIVATE ]'
check "HEADがpush済み" bash -c 'git fetch -q origin && [ "$(git rev-parse HEAD)" = "$(git rev-parse @{u})" ]'

SDK=${ANDROID_HOME:-$HOME/Library/Android/sdk}
SIGNER=$(ls "$SDK"/build-tools/*/lib/apksigner.jar 2>/dev/null | sort -V | tail -1)
. "$SCRIPTS/find_java.sh"
JAVA="$JDK/bin/java"
HEAD_TS=$(git log -1 --format=%ct 2>/dev/null || echo 0)
for kind in debug release; do
  # 最も新しいAPKを使い、HEADのcommitより新しく、専用鍵で署名されていることを確認する
  apk=$(find . -path '*/build/*' -name "*$kind*.apk" -exec ls -t {} + 2>/dev/null | head -1)
  got=""
  [ -n "$apk" ] && got=$("$JAVA" -jar "$SIGNER" verify --print-certs "$apk" 2>/dev/null | awk -F': ' '/SHA-256/{print $2; exit}')
  ok=0
  if [ -n "$apk" ] && [ -n "$FP" ] && [ "$got" = "$FP" ] && [ "$(stat -f %m "$apk")" -ge "$HEAD_TS" ]; then ok=1; fi
  check "$kind APKが最新のcommitより新しく、専用鍵で署名されている" test "$ok" = 1
done
echo "NG: $ng 件（Notionのプロジェクト行と台帳の行は別途確認）"
[ $ng = 0 ]
