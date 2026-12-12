#!/usr/bin/env bash
# Backs up the fork's signing key and passwords into Bitwarden Secrets Manager (default project "macbook", change with BWS_PROJECT_NAME).
# Needs: bws (Bitwarden Secrets Manager CLI), jq, and the machine account token, taken from
# BWS_ACCESS_TOKEN or, on macOS, from the Keychain (service bws, account access-token). Secrets that already exist are skipped.
# Nothing is printed except key names and status.
set -euo pipefail

DIR="${KEYSTORE_DIR:-$HOME/.android-sms-gateway}"
PROJECT_NAME="${BWS_PROJECT_NAME:-macbook}"
PREFIX="android-sms-gateway"

for cmd in bws jq base64; do
  command -v "$cmd" >/dev/null || { echo "Missing command: $cmd"; exit 1; }
done
# On macOS the machine account token lives in the Keychain (service "bws", account "access-token").
if [[ -z "${BWS_ACCESS_TOKEN:-}" ]] && command -v security >/dev/null; then
  BWS_ACCESS_TOKEN="$(security find-generic-password -s bws -a access-token -w 2>/dev/null || true)"
  export BWS_ACCESS_TOKEN
fi
[[ -n "${BWS_ACCESS_TOKEN:-}" ]] || { echo "No BWS_ACCESS_TOKEN in the environment or in the Keychain (service bws, account access-token)."; exit 1; }
[[ -f "$DIR/keystore.jks" && -f "$DIR/signing.env" ]] || { echo "Nothing to back up in $DIR"; exit 1; }

# shellcheck disable=SC1090
source "$DIR/signing.env"

PROJECT_ID="$(bws project list | jq -r --arg n "$PROJECT_NAME" '.[] | select(.name==$n) | .id' | head -1)"
if [[ -z "$PROJECT_ID" ]]; then
  echo "Bitwarden project '$PROJECT_NAME' not found for this token. Projects it can see:"
  bws project list | jq -r '.[].name'
  echo "Run again with BWS_PROJECT_NAME=<name>."
  exit 1
fi

EXISTING="$(bws secret list "$PROJECT_ID" | jq -r '.[].key')"

put() {
  local key="$1" value="$2"
  if grep -qx "$key" <<<"$EXISTING"; then
    echo "skip   $key (already in $PROJECT_NAME)"
  else
    bws secret create "$key" "$value" "$PROJECT_ID" >/dev/null
    echo "saved  $key"
  fi
}

put "$PREFIX-keystore-b64" "$(base64 < "$DIR/keystore.jks" | tr -d '\n')"
put "$PREFIX-store-password" "$STORE_PASSWORD"
put "$PREFIX-key-password" "$KEY_PASSWORD"
echo "Backup done. Restore: bws secret get <id> | jq -r .value | base64 -d > keystore.jks"
