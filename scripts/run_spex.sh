#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
JSONL="${SPEX_JSONL:-/tmp/todome_spex_failures_$(date +%Y%m%d_%H%M%S).jsonl}"
MIX_ENV=test SCENIC_LOCAL_TARGET=glfw mix spex --jsonl="$JSONL" "$@"
