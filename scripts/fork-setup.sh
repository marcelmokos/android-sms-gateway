#!/usr/bin/env bash
# Sets the GitHub Actions secrets that the fork build needs, without printing any secret.
# Run it on your own machine (needs: gh logged in, keytool from a JDK, base64, openssl).
#
# Usage: scripts/fork-setup.sh [path/to/google-services.json]
# Without an argument a placeholder google-services.json is used. That is enough
# for local server mode; Firebase push (cloud mode) needs the real file.
set -euo pipefail

REPO="${REPO:-marcelmokos/android-sms-gateway}"
DIR="${KEYSTORE_DIR:-$HOME/.android-sms-gateway}"
KEYSTORE="$DIR/keystore.jks"
SECRETS_FILE="$DIR/signing.env"
ALIAS="smsgateway"

mkdir -p "$DIR"
chmod 700 "$DIR"

if [[ -f "$KEYSTORE" ]]; then
  echo "Keystore already exists at $KEYSTORE, reusing it."
  # shellcheck disable=SC1090
  source "$SECRETS_FILE"
else
  STORE_PASSWORD="$(openssl rand -hex 24)"
  KEY_PASSWORD="$STORE_PASSWORD"
  keytool -genkeypair -v -keystore "$KEYSTORE" -storetype PKCS12 \
    -alias "$ALIAS" -keyalg RSA -keysize 4096 -validity 36500 \
    -storepass "$STORE_PASSWORD" -keypass "$KEY_PASSWORD" \
    -dname "CN=SMS Gateway fork" >/dev/null
  umask 077
  {
    echo "STORE_PASSWORD=$STORE_PASSWORD"
    echo "KEY_PASSWORD=$KEY_PASSWORD"
  } > "$SECRETS_FILE"
  echo "Created $KEYSTORE and $SECRETS_FILE. Back both up (for example in Bitwarden):"
  echo "without them an installed app can never be updated."
  # shellcheck disable=SC1090
  source "$SECRETS_FILE"
fi

if [[ $# -ge 1 ]]; then
  GOOGLE_SERVICES="$(base64 < "$1" | tr -d '\n')"
else
  GOOGLE_SERVICES="$(base64 <<'JSON' | tr -d '\n'
{
  "project_info": {
    "project_number": "000000000000",
    "project_id": "sms-gateway-fork",
    "storage_bucket": "sms-gateway-fork.appspot.com"
  },
  "client": [
    {
      "client_info": {
        "mobilesdk_app_id": "1:000000000000:android:0000000000000000",
        "android_client_info": { "package_name": "me.capcom.smsgateway" }
      },
      "api_key": [{ "current_key": "placeholder" }],
      "services": { "appinvite_service": { "other_platform_oauth_client": [] } }
    }
  ],
  "configuration_version": "1"
}
JSON
)"
fi

gh secret set GOOGLE_SERVICES_JSON --repo "$REPO" --body "$GOOGLE_SERVICES"
gh secret set SIGNING_KEY_STORE_BASE64 --repo "$REPO" --body "$(base64 < "$KEYSTORE" | tr -d '\n')"
gh secret set SIGNING_KEY_ALIAS --repo "$REPO" --body "$ALIAS"
gh secret set SIGNING_KEY_PASSWORD --repo "$REPO" --body "$KEY_PASSWORD"
gh secret set SIGNING_STORE_PASSWORD --repo "$REPO" --body "$STORE_PASSWORD"

if command -v bws >/dev/null && [[ -n "${BWS_ACCESS_TOKEN:-}" ]]; then
  "$(dirname "$0")/fork-backup.sh" || echo "Bitwarden backup failed, back up $DIR by hand."
else
  echo "bws or BWS_ACCESS_TOKEN missing: run scripts/fork-backup.sh later, or back up $DIR by hand."
fi

echo "Secrets set on $REPO. Run the build: gh workflow run fork-build.yml --repo $REPO"
