#!/usr/bin/env bash
# Run the spex suite against a real window.
#
# Spex need GLFW: the cairo-gtk target does not deliver the input events they
# drive the app with. They also need a memex of their own — never the
# developer's — which config/test.exs points at /tmp.
#
# Usage: scripts/run_spex.sh [spex-file-or-dir]
set -euo pipefail
cd "$(dirname "$0")/.."

export PATH="$HOME/.asdf/shims:$HOME/.asdf/bin:$PATH"

if [ -z "${DISPLAY:-}" ]; then
  echo "error: spex need a display; DISPLAY is unset." >&2
  exit 1
fi

# mix.exs defaults to pinned revisions, so with sibling checkouts present but
# the flag unset you would be testing published code rather than the tree you
# are looking at — the same warning quillex prints, for the same reason.
DEPS_BASE="${TODOME_DEPS_BASE:-/home/jedi/Telamon/telamon-home-backup/workbench/flx}"
if [ "${TODOME_LOCAL_DEPS:-}" != 1 ] && [ "${TODOME_LOCAL_DEPS:-}" != true ] &&
  [ -d "$DEPS_BASE/scenic-widget-contrib" ] && [ -d "$DEPS_BASE/scenic" ]; then
  echo "note: sibling forks are checked out under $DEPS_BASE, but TODOME_LOCAL_DEPS"
  echo "      is not set — running against the PINNED revisions in mix.exs."
  echo "      Export TODOME_LOCAL_DEPS=1 to test the checkouts beside this one."
  echo
fi

JSONL="${SPEX_JSONL:-/tmp/todome_spex_failures_$(date +%Y%m%d_%H%M%S).jsonl}"

# One time limit for every spex, here rather than a tag in each file. Each
# `spex` block is one ExUnit test, whose default limit is 60 s, and the slowest
# known (58, nine scenarios in one block) takes about 59 s alone on a quiet
# machine: the night run, sharing the machine, timed it out (T-65). Three
# minutes is three times that. A spex that hangs is still stopped, after
# SPEX_TIMEOUT_MS. The run ends by listing its SPEX_SLOWEST slowest tests with
# their times, so each log says which are nearest the limit (T-66). That list
# comes from TodoMe.TestHelpers.SlowestSpex, not `mix spex --slowest`: ExUnit's
# slowest option turns on trace mode, which lifts every time limit.
export SPEX_SLOWEST="${SPEX_SLOWEST:-15}"
SPEX_TIMEOUT_MS="${SPEX_TIMEOUT_MS:-180000}"

MIX_ENV=test SCENIC_LOCAL_TARGET=glfw mix spex --jsonl="$JSONL" --timeout "$SPEX_TIMEOUT_MS" \
  --formatter ExUnit.CLIFormatter --formatter TodoMe.TestHelpers.SlowestSpex "$@"
