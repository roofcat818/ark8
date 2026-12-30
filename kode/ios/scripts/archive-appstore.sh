#!/bin/zsh
# Archive and export an App Store Connect build. Does not upload.
# The .p8 is supplied at release time and is never committed.
# Optional env overrides:
#   DEVELOPMENT_TEAM                 default R2LHCCP78B
#   APP_STORE_CONNECT_KEY_PATH       path to AuthKey_3XP2MZZ66G.p8
#   APP_STORE_CONNECT_KEY_ID         default 3XP2MZZ66G
#   APP_STORE_CONNECT_ISSUER_ID      default be80b028-a001-45fa-88e1-569c69b8bce3
set -euo pipefail
cd "$(dirname "$0")/.."

DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-R2LHCCP78B}"
APP_STORE_CONNECT_KEY_ID="${APP_STORE_CONNECT_KEY_ID:-3XP2MZZ66G}"
APP_STORE_CONNECT_ISSUER_ID="${APP_STORE_CONNECT_ISSUER_ID:-be80b028-a001-45fa-88e1-569c69b8bce3}"
: "${APP_STORE_CONNECT_KEY_PATH:?APP_STORE_CONNECT_KEY_PATH is required at release time}"

if [[ ! -f "$APP_STORE_CONNECT_KEY_PATH" ]]; then
  echo "ASC API key not found at $APP_STORE_CONNECT_KEY_PATH" >&2
  exit 1
fi

# An empty KLIPY_API_KEY is valid. The app fetches the key from the relay at runtime.
./scripts/bump-build-number.sh

# Automatic signing + ASC API key lets Xcode create the App IDs,
# Push / App Groups / Associated Domains capabilities, and the
# distribution certificate and profiles.
xcodebuild -project KODE.xcodeproj -scheme KODE -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath /tmp/KODE.xcarchive \
  -xcconfig Config/KODE-Release.xcconfig \
  DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" \
  CODE_SIGN_STYLE=Automatic \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$APP_STORE_CONNECT_KEY_PATH" \
  -authenticationKeyID "$APP_STORE_CONNECT_KEY_ID" \
  -authenticationKeyIssuerID "$APP_STORE_CONNECT_ISSUER_ID" \
  archive

xcodebuild -exportArchive \
  -archivePath /tmp/KODE.xcarchive \
  -exportPath /tmp/KODE-export \
  -exportOptionsPlist ExportOptions.plist \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$APP_STORE_CONNECT_KEY_PATH" \
  -authenticationKeyID "$APP_STORE_CONNECT_KEY_ID" \
  -authenticationKeyIssuerID "$APP_STORE_CONNECT_ISSUER_ID"

echo "Archive exported to /tmp/KODE-export. Upload is deferred until the approved push."
