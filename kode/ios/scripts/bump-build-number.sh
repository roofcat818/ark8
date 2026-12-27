#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
import re
path = "KODE.xcodeproj/project.pbxproj"
text = open(path).read()
nums = [int(n) for n in re.findall(r"CURRENT_PROJECT_VERSION = (\d+);", text)]
nxt = (max(nums) if nums else 1) + 1
text = re.sub(r"CURRENT_PROJECT_VERSION = \d+;", f"CURRENT_PROJECT_VERSION = {nxt};", text)
open(path, "w").write(text)
print(f"CURRENT_PROJECT_VERSION={nxt}")
PY
