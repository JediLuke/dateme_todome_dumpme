# TodoMe

A keyboard-driven TODO manager for the desktop, written in Elixir and Scenic,
backed by a [memelex](https://github.com/JediLuke/memelex) personal memex. A
TODO is any TidBit tagged `#TODO`, so the same records are visible to every
other memex client.

List and Kanban views over one collection; filtering, sorting and search;
priorities, statuses, due and planned dates; inline editing; a history
timeline; and the whole thing usable without the mouse.

## Run

```sh
bin/todome              # start the packaged release, detached
bin/todome -f           # foreground
bin/todome --rebuild    # rebuild the release first
MIX_ENV=dev bin/todome  # run from source, with dev tooling
```

`TODOME_MEMEX_DIR` and `TODOME_MEMEX_NAME` choose the memex (default
`~/.todome/memex/TodoMeDev`). Logs go to
`${XDG_STATE_HOME:-~/.local/state}/todome/todome.log`.

memelex is a path dependency because the required revision is unpublished;
everything else is a pinned git revision. `TODOME_LOCAL_DEPS=1` builds against
the sibling constellation checkouts instead.

calendex, the calendar component, lives in `/home/jedi/workbench/flx/calendex`.
It has no GitHub remote, so its pinned revision is fetched from that local
repository. `CALENDEX_PATH=<dir>` builds against a working copy instead, and
`TODOME_LOCAL_DEPS=1` uses `/home/jedi/workbench/flx/calendex` as it stands.

## Keys

| | |
|---|---|
| `j` `k` / arrows | move the cursor |
| `h` `l` | change column (Kanban) |
| `←` `→` / `h` `l` | hide or show a parent's subtasks; `←` on a subtask goes to its parent (List) |
| `Home` `End` `PgUp` `PgDn` | jump and page |
| `Enter` | open the TODO under the cursor |
| `Space` | complete it, or reopen it |
| `<` `>` | move it to the previous/next status |
| `e` | edit title and description |
| `x` / `Delete` | delete, after confirming |
| `n` | new TODO |
| `/` | search titles and descriptions |
| `Tab` | switch list ↔ Kanban |
| `c` | switch list ↔ month calendar |
| `Esc` | close the overlay, the editor, or the details pane |

Every shortcut is listed under the menubar's Help (`?` icon) → Keyboard
shortcuts, from the same table that binds them. No key opens it.

Status, priority and dates save the moment they change. Title and description
are edited together and saved with `Ctrl+S` or the Save button.

## Test

```sh
MIX_ENV=test mix test --no-start   # unit tests, no viewport
scripts/run_spex_quiet.sh          # twelve scenarios against a real window
```

The spex need GLFW and a display, and use a throwaway memex under `/tmp`.

## Extraction candidates

`TodoCard`, `CheckBox`, `StatusPill`, `PriorityBadge`, `KanbanColumn` and
`RoundedTile` are pure drawing functions over a frame and a `%TidBit{}`, with
no TodoMe state. They belong in `scenic-widget-contrib` once a second consumer
proves the shapes — a memex card that any memex UI can draw is the thing
flamelex's `NeoHyperCard` should have been.

See `ARCHITECTURE.md` for the store line and the rendering contract, and
`AGENTS.md` for the rules and the Scenic traps behind them.
