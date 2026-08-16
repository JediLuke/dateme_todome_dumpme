#!/usr/bin/env bash
# run_spex.sh with the output captured, printing only failures and the
# summary. A spex run is thousands of lines of Scenic logging; this keeps
# that out of an agent's context while leaving the whole thing on disk.
#
# Usage: scripts/run_spex_quiet.sh [spex files...]
#   SPEX_LOG=/path/to.log scripts/run_spex_quiet.sh
set -u
export PATH="$HOME/.asdf/shims:$HOME/.asdf/bin:$PATH"

LOG="${SPEX_LOG:-/tmp/todome_spex_$(date +%Y%m%d_%H%M%S).log}"
JSONL="${SPEX_JSONL:-${LOG%.log}.failures.jsonl}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

rm -f "$JSONL"
SPEX_JSONL="$JSONL" "$SCRIPT_DIR/run_spex.sh" "$@" > "$LOG" 2>&1
EXIT=$?

echo "exit: $EXIT"
echo "log:  $LOG"
echo "--- failures ---"
grep -nE "^\s+[0-9]+\) " "$LOG" | head -40
echo "--- summary ---"
grep -E "[0-9]+ (doctest|test|spex|scenario)s?,.*[0-9]+ failure" "$LOG" | tail -5
grep -E "Finished in" "$LOG" | tail -2

exit $EXIT
