#!/bin/bash
# SessionStart hook for Claude Code on the web: install the Swift toolchain
# so `swift test` works in remote sessions. No-op locally (Xcode/toolchain
# assumed) and when Swift is already present (cached container state).
set -euo pipefail

if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then
  exit 0
fi

"$CLAUDE_PROJECT_DIR/scripts/install-swift-linux.sh"
