#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -z "${CLOUDFLARE_API_TOKEN:-}" || -z "${CLOUDFLARE_ACCOUNT_ID:-}" ]]; then
  echo "CLOUDFLARE_API_TOKEN and CLOUDFLARE_ACCOUNT_ID must be set." >&2
  exit 1
fi

if [[ ! -d node_modules ]]; then
  npm ci || npm install
fi

npx wrangler deploy
echo "Deployed. Set TURN secrets if needed:"
echo "  npx wrangler secret put TURN_KEY_ID"
echo "  npx wrangler secret put TURN_KEY_API_TOKEN"
