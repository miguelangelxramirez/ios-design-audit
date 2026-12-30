#!/bin/bash
# The Codex plugin lives in ./codex and needs its own copy of the skill. Run after editing skills/.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf codex/skills/ios-design-audit
mkdir -p codex/skills
cp -R skills/ios-design-audit codex/skills/ios-design-audit
echo "codex/skills/ios-design-audit synced"
