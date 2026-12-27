#!/usr/bin/env bash
# Empty the kode-feed R2 bucket. Do not run until deploy is approved.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "${KODE_CONFIRM_EMPTY_FEED:-}" != "yes" ]]; then
  echo "Refusing to empty kode-feed. Re-run with KODE_CONFIRM_EMPTY_FEED=yes after deploy approval."
  exit 1
fi
npx wrangler r2 object list kode-feed --json | python3 -c '
import json, sys
raw = sys.stdin.read().strip() or "[]"
data = json.loads(raw)
items = data if isinstance(data, list) else data.get("objects") or data.get("items") or []
for item in items:
    key = item.get("key") if isinstance(item, dict) else None
    if key:
        print(key)
' | while IFS= read -r key; do
  npx wrangler r2 object delete "kode-feed/${key}"
done
echo "kode-feed emptied"
