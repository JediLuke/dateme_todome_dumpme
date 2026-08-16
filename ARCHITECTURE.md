# TodoMe Architecture

TodoMe is a Scenic desktop TODO client over Memelex. It deliberately has two runtime modes: `:standalone` owns Memelex and Scenic; `:headless` owns only the two retained-snapshot stores and the Memelex event bridge.

## Runtime topology

```text
raw input
   |
RootScene ---- ViewStore (:radix_todo_view)
   |                    ^
   +-- List/Kanban/Details panes
              |         |
              +---- TodoStore (:radix_todos) ---- TodoMe.Memex.TODOs ---- Memelex SQLite
                               ^                                      |
                               +---- EventListener <---- EventBus <----+
```

The horizontal boundary through `TodoStore` and `ViewStore` is the store line. GUI code may read retained snapshots and send semantic store actions. It never calls Memelex directly, and raw keys/clicks never cross the line.

## Why two stores

`TodoStore` owns the collection and query as one atomic snapshot: `all`, `visible`, `filter`, `sort`, `revision`, and `last_error`. Keeping filter and data together prevents a torn frame where the control shows one query and the rows show another. `ViewStore` owns independent chrome: list/Kanban mode, selected UUID, edit mode, and new-TODO dialog/form state. One store would couple selection keystrokes to data loading; a third pane store would add indirection without another collection. Scroll, turbo, dropdown guard, and description draft have one component consumer and stay local.

| Store | Source | Owns |
|---|---|---|
| `TodoMe.RadixCache.TodoStore` | `:radix_todos` | all/visible TODOs, filter, sort, revision, write error |
| `TodoMe.RadixCache.ViewStore` | `:radix_todo_view` | mode, selection, edit flag, dialog form/error |

## Hot paths

Clicking a card is positional input handled by the process-backed `TodoCard`. It casts the TidBit to its pane; the pane dispatches `ViewStore.open_details(uuid)`. The retained view snapshot reaches RootScene and both panes. RootScene rebuilds the layout into a split, while each pane resolves the selection from `TodoStore.all`.

Changing status starts as a dropdown event in `TodoDetailsPane`, becomes `TodoStore.set_status/2`, crosses the sole Memelex facade, persists, refreshes once, and publishes one new TODO snapshot. The list recolors and Kanban reclassifies from that same commit. External Memelex writes return through EventBus and the listener requests the identical refresh path.

## Invariants

- Subscribe only after the first graph push; otherwise retained snapshots race initialization.
- Match PubSub `:data`, `:registered`, and `:unregistered` explicitly. A broad lifecycle catch-all can swallow data.
- RootScene owns layer order: background, pane(s), details, tools, modal. Tools must remain above cards and the modal last.
- Only `TodoMe.Memex.TODOs` and `Boot` call Memelex application APIs. Breaking this makes embedded ownership and refresh consistency unknowable.
- Stores receive semantic actions, never Scenic input. Components own transient interaction state.
- Kanban derives from `all`, while list derives from `visible`; using `visible` for both silently applies a list filter to the board.

## Embedding

A host that already owns Memelex starts it first, configures `runtime_mode: :headless` and `boot_memelex?: false`, then starts `:todo_me`. It can subscribe to `TodoMe.sources().todos` and `.view`, or reuse the exported `TodoMe.GUI.Components.*` panes in its own Scenic scene. The host remains responsible for viewport and top-level input routing.

## What the plan got wrong

The pinned Memelex SQLite mapping did not persist `TidBit.status`; the one-shot build overlaid a TodoMe-owned sidecar table. On 2026-08-16 the column was added to memelex itself (migration `20260816000001`, backfilled from legacy `meta["status"]`) and the sidecar was deleted — TodoMe owns no tables, and `nil` status means untriaged (`TodoMe.Core.Status`). The pinned BootLoader also ignores the configured environment path, requiring an explicit `Memelex.load_env/1`. Finally, process-backed cards and static `draw/2` are mutually surprising in VerticalList: exporting `draw/2` disables card processes and therefore clicks. See `DEVIATIONS.md` for the complete audit trail.
