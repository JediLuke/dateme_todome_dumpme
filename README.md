# TodoMe

TodoMe is the canonical Scenic TODO manager backed by a Memelex memex. It combines the retained-store architecture and five-column Kanban workflow with the most advanced Merlinex TODO features: live title/content search, active/high-priority/next-30-days filtering, title/date/priority sorting, visible counts and bounded scrolling, tag/date-rich cards, full-record editing, and a compact history timeline. Creation, completion, deletion, UUID navigation, and a headless API remain available to host applications.

The UI never owns the source of truth: `TodoStore` publishes the complete and visible TODO snapshots, while `ViewStore` owns chrome such as selection and edit state. Memelex access stays behind `TodoMe.Memex.TODOs`.

## Run

Install the Elixir/OTP versions expected by the workspace and make the required Memelex checkout available. Then:

```bash
mix deps.get
bin/todome -f
```

Use `TODOME_MEMEX_DIR=/path/to/memex` and `TODOME_MEMEX_NAME=Name` to point at an existing memex. `bin/todome` detaches and logs under `${XDG_STATE_HOME:-~/.local/state}/todome`; `bin/todome --rebuild` creates and launches the production release. Memelex is a path dependency because the pinned required code is not published; `TODOME_LOCAL_DEPS=1` selects all local constellation checkouts.

## Test

```bash
mix test --no-start
SCENIC_LOCAL_TARGET=glfw MIX_ENV=test mix spex
```

The spex require a graphical GLFW environment. `scripts/run_spex.sh` records failures as JSONL.

## Reuse candidates

The pure `RoundedTile`, `PriorityBadge`, `StatusPill`, `TagsRow`, and `KanbanColumn` drawing helpers; safe TidBit date normalization; retained-snapshot pane hydration; and a stable process-card contract are candidates for extraction into scenic-widget-contrib or a shared family library after a second consumer proves their APIs.

See `ARCHITECTURE.md` for runtime ownership and embedding.
