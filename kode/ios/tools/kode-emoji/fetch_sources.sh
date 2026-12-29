#!/usr/bin/env bash
# KODE EMOJİ kaynaklarını indirir. Kullanım: ./fetch_sources.sh <hedef klasör>
set -euo pipefail
DEST="${1:?hedef klasör gerekli}"
FLUENT_REV=1ffb34c752ecf5d402f04cfb4b392c77f57c54bc
NOTO_REV=3f09871afd5de7289104b2feb6192f5c196af32a
mkdir -p "$DEST"

fetch() { # url dir rev paths...
  local url=$1 dir=$2 rev=$3; shift 3
  if [ ! -d "$dir/.git" ]; then
    git init -q "$dir"
    git -C "$dir" remote add origin "$url"
    git -C "$dir" sparse-checkout init --cone
    git -C "$dir" sparse-checkout set "$@"
  fi
  git -C "$dir" fetch -q --depth 1 --filter=blob:none origin "$rev"
  git -C "$dir" checkout -q FETCH_HEAD
}

fetch https://github.com/microsoft/fluentui-emoji.git "$DEST/fluent" "$FLUENT_REV" assets
fetch https://github.com/googlefonts/noto-emoji.git "$DEST/noto" "$NOTO_REV" 2D/svg third_party/region-flags/waved-svg
curl -fsSL -o "$DEST/emoji-test.txt" https://www.unicode.org/Public/18.0.0/emoji/emoji-test.txt
echo "Kaynaklar hazır: $DEST"
