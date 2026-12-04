#!/bin/bash
# Usage: create_signing_key.sh <project dir> <repo name> <applicationId>
# Creates a dedicated key, keeps it in <project>/.local/ at once, stores it in 1Password,
# then verifies the restore. Never overwrites an existing key or item. Prints no secrets.
# Certificate name: CERT_DNAME (optional, e.g. "CN=Example, O=Example, C=JP"); default "CN=<repo name>".
# Personal details are not stored in this script.
set -euo pipefail
umask 077
[ $# = 3 ] || { echo "usage: $0 <project dir> <repo name> <applicationId>" >&2; exit 2; }
DIR=$1; NAME=$2; APPID=$3
SCRIPTS=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
VAULT=Developer
export TITLE="$NAME / Android署名 / 現役" ALIAS="$NAME" APPID
ITEM=""
fail() { echo "NG: $*" >&2; exit 1; }
# After the key is on disk, a failure must not delete it: keep it in .local/ and say how to finish.
fail_after_local() {
  echo "NG: $*" >&2
  echo "鍵は $DIR/.local/$NAME.keystore に残しています。削除しないでください。" >&2
  if [ -n "$ITEM" ]; then
    echo "1Passwordの項目は作成済み（id: $ITEM）。鍵を添付するには次を実行:" >&2
    echo "  op item edit $ITEM --vault $VAULT \"keystore[file]=$DIR/.local/$NAME.keystore\"" >&2
  else
    echo "1Passwordの項目は作られていません。原因を直してから、鍵を .local/ から手動で1Passwordへ移してください。" >&2
  fi
  exit 1
}

cd "$DIR"
KEY=".local/$NAME.keystore"
[ ! -e "$KEY" ] && [ ! -e .local/signing.properties ] || fail "signing files already exist in .local/"
git check-ignore -q "$KEY" && git check-ignore -q .local/signing.properties || fail ".local/ is not ignored by git"
. "$SCRIPTS/find_java.sh"
[ -n "$JDK" ] || fail "no working JDK found"
KT="$JDK/bin/keytool"
count=$(op item list --vault "$VAULT" --format=json | jq '[.[]|select(.title==env.TITLE)]|length')
[ "$count" = 0 ] || fail "1Password item already exists: $TITLE"

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
SP=$(openssl rand -hex 24); export SP
"$KT" -genkeypair -keystore "$T/new.keystore" -storetype PKCS12 -storepass:env SP -keypass:env SP \
  -alias "$ALIAS" -keyalg RSA -keysize 4096 -validity 10000 \
  -dname "${CERT_DNAME:-CN=$NAME}" >/dev/null 2>&1 || fail "key generation"
"$KT" -exportcert -keystore "$T/new.keystore" -storepass:env SP -alias "$ALIAS" -file "$T/cert.der" >/dev/null 2>&1 || fail "certificate export"
FP=$(shasum -a 256 "$T/cert.der" | cut -d' ' -f1); export FP

# Put the key and its settings into .local/ before touching 1Password, so no later failure loses it.
mkdir -p .local
cp "$T/new.keystore" "$KEY"
printf 'storePassword=%s\nkeyAlias=%s\nkeyPassword=%s\n' "$SP" "$ALIAS" "$SP" > .local/signing.properties

# The password goes through stdin, never through argv.
ITEM=$(jq -n '{title: env.TITLE, category: "API_CREDENTIAL", fields: [
  {id: "credential", type: "CONCEALED", label: "storePassword (=keyPassword)", value: env.SP},
  {id: "keyAlias", type: "STRING", label: "keyAlias", value: env.ALIAS},
  {id: "applicationId", type: "STRING", label: "applicationId", value: env.APPID},
  {id: "certificateSHA256", type: "STRING", label: "certificateSHA256", value: env.FP}
]}' | op item create --vault "$VAULT" --format=json - | jq -r .id) || fail_after_local "1Password item creation failed"
[ -n "$ITEM" ] && [ "$ITEM" != null ] || fail_after_local "1Password item creation returned no id"
op item edit "$ITEM" --vault "$VAULT" "keystore[file]=$T/new.keystore" >/dev/null || fail_after_local "attaching keystore"

op read "op://$VAULT/$ITEM/keystore" --out-file "$T/restored" >/dev/null || fail_after_local "reading keystore back"
cmp -s "$T/new.keystore" "$T/restored" || fail_after_local "restored keystore differs"
RP=$(op read "op://$VAULT/$ITEM/credential") || fail_after_local "reading password back"
export RP
"$KT" -list -keystore "$T/restored" -storepass:env RP -alias "$ALIAS" >/dev/null 2>&1 || fail_after_local "restored password does not open the key"

echo "OK: item=$TITLE"
echo "certificateSHA256=$FP"
