#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
"$ROOT_DIR/scripts/run_spex.sh" "$@" 2>&1 | sed -n '/SPEX\|scenario\|passed\|failed\|Failure/p'
