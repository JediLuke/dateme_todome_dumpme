# TodoMe Base Prompt

## Project overview

TodoMe is an Elixir/Scenic TODO manager backed by Memelex. Work tickets and architectural contracts live in `PLAN.md`. The application supports a standalone window and a headless embedding mode.

## Local dependency ecosystem

Set `TODOME_LOCAL_DEPS=1` to resolve Scenic, scenic_driver_local, scenic-widget-contrib, spex, scenic_mcp, and Memelex from `TODOME_DEPS_BASE` (default `/home/jedi/Telamon/telamon-home-backup/workbench/flx`). Memelex is always a path dependency because the required revision is not published.

Key dependencies are Scenic for retained graphics, scenic-widget-contrib/Widgex for frames and components, Memelex for persistence, EventBus for external refreshes, Boundary for architecture, ExUnit for pure/backend tests, and SexySpex/scenic_mcp for window acceptance.

## Development philosophy and architecture

Keep domain querying, sorting, Kanban grouping, date parsing, validation, and colors pure in `TodoMe.Core`. All storage goes through `TodoMe.Memex.TODOs`. `TodoStore` owns data plus query; `ViewStore` owns UI chrome. Scenes hydrate from retained Scenic.PubSub snapshots, push once, then subscribe.

| Module | Role |
|---|---|
| `TodoMe.App` | standalone/headless supervision |
| `TodoMe.Memex.Boot` | configured Memelex ownership/readiness |
| `TodoMe.Memex.TODOs` | only read/write facade |
| `TodoMe.RadixCache.TodoStore` | collection/query commit point (lives under `lib/gui/`) |
| `TodoMe.RadixCache.ViewStore` | selection/mode/dialog state |
| `TodoMe.GUI.RootScene` | raw input and root component events |
| `TodoMe.GUI.RootScene.Renderizer` | authoritative layout/z-order |
| `TodoMe.GUI.Components.*` | list, card, details, Kanban views |

TODOs are `%Memelex.TidBit{}` values tagged `#TODO`. Integer priority is canonical (lower is more important); legacy strings render but are never written. Status is canonical on `tidbit.status`; legacy `meta["status"]` is display fallback only. Description is `tidbit.data`. Dates in meta are parsed safely and malformed values behave as missing.

## Features

List filtering/sorting, list/Kanban toggle, new-TODO modal, split details, status and Fibonacci priority changes, description edit/save/cancel, mark complete, soft delete, safe overdue coloring, and external Memelex refresh.

## Configuration and running

- `TODOME_MEMEX_DIR` and `TODOME_MEMEX_NAME`: standalone memex.
- `TODOME_MODE=standalone|headless`: runtime mode.
- `TODOME_LOCAL_DEPS=1`: local constellation checkouts.
- `bin/todome`, `bin/todome -f`, or `bin/todome --rebuild`.

Common checks: `mix compile`, `mix test --no-start`, and `SCENIC_LOCAL_TARGET=glfw MIX_ENV=test mix spex`. Pure unit tests do not start applications; `headless_test.exs` deliberately does.
