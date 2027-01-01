#!/bin/sh
# Copies every object in the kode-feed R2 bucket to a local folder.
# Run this before any future relay deploy that might touch feed data.
# This script does not delete anything.
set -eu
OUT="${1:-./kode-feed-backup}"
mkdir -p "$OUT"
npx wrangler r2 object list kode-feed --remote > "$OUT/index.txt"
echo "Listed kode-feed into $OUT/index.txt. Download each key with: npx wrangler r2 object get kode-feed/<key> --file $OUT/<key> --remote"
echo "Nothing was deleted."
