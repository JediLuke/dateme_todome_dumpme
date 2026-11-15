# TodoMe Architecture

TodoMe is a Scenic desktop TODO client over Memelex. It has two runtime modes:
`:standalone` owns Memelex, the window and the root scene; `:headless` owns
only the two retained-snapshot stores and the Memelex event bridge.

## Runtime topology

```text
      keyboard                     mouse
         |                           |
   GUI.RootScene                 the pane / widget that owns the primitive
         |                           |
   GUI.Keymap  (pure)               semantic action
         |                           |
         +------------ store actions -+
                        |
        ViewStore  <----+----> TodoStore ---- Memex.TODOs ---- Memelex ---- SQLite
     (:radix_todo_view)      (:radix_todos)                       ^
             |                    |                               |
             +--- retained Scenic.PubSub snapshots ---+           |
                          |                                      |
        RootScene, ToolsBar, StatusBar, panes, dialogs      EventListener
                                                            (external writes)
```

The horizontal line through the two stores is **the store line**. Above it is
the GUI; below it is state and storage. Two kinds of thing cross it: a
*semantic action* going down (always a cast), and a *whole-state snapshot*
coming up (always retained). Raw input never crosses. The `boundary` compiler
enforces the important half of this: `TodoMe.GUI` does not depend on
`TodoMe.Memex`, so GUI code that wants data has to ask a store.

## Why two stores

`TodoStore` owns the TODO collection *and* the query over it as one snapshot:
`all`, `visible`, `rows`, `expanded`, `search_open`, `match_count`, `board`, `waiting`, `filter`, `sort`, `search`,
`cursor`, `revision`, `last_error`, `last_created`, `gone_links`. Keeping them together makes a torn frame impossible — there is
no moment when the filter control shows one query and the rows show another,
because both come from the same published map. (`gone_links` holds the
uuids that descriptions link to but that name no live tidbit, so the pane
can draw a link to a deleted TODO as gone: `all` leaves deleted TODOs out;
QA B-261. `waiting` counts each TODO's open "blocked by" blockers, once per
change, for the board's Blocked column and the "waiting on N" badge; QA
B-275.)

`rows` is the list as a tree of subtasks (`Core.Tree.rows/4` over the
query's matches and `expanded`, the parents the user has opened; QA B-165).
While the search box has text the tree instead opens every parent down to
its matching subtasks, and `search_open` holds the carets pressed during
that search, which draw all their subtasks (Q-036); it empties with the
search, and each such press is mirrored into `expanded`.
Under the Default sort the tree puts siblings at every level blockers first
(`Core.Blockers.sibling_order/1`, creation order breaking a tie; QA B-275);
a stored loop of waits is broken at its oldest member, whose row carries
`wait_loop?` and draws "↻ loop".
The list pane draws `rows`: carets, indent, dimmed ancestors of a match, and
"N subtasks hidden" on an open parent the query thinned. `visible` is the
TidBits of the drawn rows, top to bottom, less the "↻" leaves a stored loop
adds, so the cursor and `j`/`k` walk exactly what is drawn; `match_count` is
how many TODOs the query matched (a subtask behind a shut caret included, a
dimmed ancestor not), which the status bar counts. The open set lives here
rather than in `ViewStore` because the drawn order, and so the cursor,
depend on it. `toggle_expanded/1` opens or shuts one parent (the caret);
`set_expanded/2` says which (→ and ←, so a press that outran the snapshot
can't flip it back); a new subtask, and `reveal/1` of a subtask behind a
caret, open every row above it.

`ViewStore` owns chrome that has nothing to do with the collection: which view
is showing, which TODO is open, who has the keyboard, which overlay is up, and
the transient status message. One store would couple a keystroke to a data
reload; a third would add indirection without a third domain.

| Store | Source | Owns |
|---|---|---|
| `TodoMe.RadixCache.TodoStore` | `:radix_todos` | all/visible/board TODOs, tree rows and opened parents, filter, sort, search, cursor, revision, last write error |
| `TodoMe.RadixCache.ViewStore` | `:radix_todo_view` | mode, selection, editing flag, focus, dialog (and the TODO it asks about), status message |

Both live under `lib/gui/` — RadixCache is *frontend* state, and quillex moved
its own stores there for the same reason. The module namespace stays
`TodoMe.RadixCache.*`; directory and namespace are decoupled on purpose.

### What is deliberately not in a store

* **The new-TODO draft.** It lives in the dialog component. In pass 1 it lived
  in `ViewStore`, so every keystroke published a snapshot, rebuilt the scene,
  and recreated the field being typed into — typing five characters produced
  one. A draft has exactly one consumer and no meaning until it is submitted.
* **The details editor's draft**, for the same reason, and additionally
  because incoming snapshots must not be allowed to rewrite text under the
  cursor.
* **Scroll offset, hover, turbo.** One consumer each, no meaning elsewhere.
* **The status-clear timer's ref.** Bookkeeping, kept beside the snapshot
  rather than in it, so a stale timer cannot erase a newer message.

## The cursor

The keyboard cursor is a **uuid**, in `TodoStore`, and it is not the same
thing as the TODO open in the details pane. Two reasons it is a uuid and not
an index: an index goes stale the moment a filter, a search or an external
write changes the collection, and "the selection jumped somewhere else" is the
bug that stopped flamelex's keyboard plan from shipping. After every recompute
the cursor is re-resolved (`TodoMe.Core.Cursor`): if its TODO is still
visible it stays put, and if it vanished the cursor takes the row that
replaced it, so completing the item under the cursor leaves you on the next
one instead of back at the top.

One exception: while the details pane is open, its TODO and the cursor are
one "current" TODO. The root scene tells `TodoStore` which TODO is open
(`pin/1`, store-internal, never published), and a cursor on it stays there
through any search, filter or write that hides it, with no row highlighted,
until the pane closes or the TODO is deleted (QA Q-027).

A second: the board draws every TODO, not the list's filtered rows, so the
root scene also tells `TodoStore` which view the cursor walks
(`cursor_view/1`, store-internal like `pin/1`). On the board a cursor stays
on its card while the TODO exists, whatever the list's query hides; leaving
the board resolves it into the list again (QA B-238).

## Rendering contract

Scenic has no keyed reconciliation: a primitive added to a graph goes on top.
So after a structural change the only way to guarantee z-order is to delete
the whole stack and rebuild bottom-to-top. quillex states that rule; pass 1
applied it to *every* snapshot, and paid for it with a dialog that leaked a
copy per keystroke and a boot that killed components mid-initialisation.

`GUI.RootScene.Renderizer` splits the question in two:

1. **Did the layer set change?** `{mode, dialog}` — list ↔ kanban, or an
   overlay appearing. Then delete every layer and rebuild in order.
2. **Did only geometry change?** A resize, or the details pane opening and
   taking half the width. Then every layer survives: `put_child(id,
   {:update_frame, frame})` and a translate on the parent's primitive.

Everything else — a new TODO, a changed filter, a moving cursor, a status
message — reaches no layer at all. Components subscribe to the stores
themselves. The root scene is not a broadcast hub; it decides which children
exist.

The details pane is a *permanent* layer that renders an empty graph while
nothing is selected. That keeps opening a TODO in category 2, which matters
because a rebuild would discard the pane's edit draft and kill any child that
was still initialising.

```text
bottom  :background  :title  :main_pane  :details_pane  :tools_bar  :status_bar  :dialog  top
```

## Hot paths

**Clicking a card.** The card's background rectangle carries
`{:todo_card, uuid}` and `input: [:cursor_button]` — on the *rectangle*,
because `Scenic.Primitive.Group` is never hit-tested. The pane matches the
press, sets the cursor and calls `ViewStore.open_details/1`. The view snapshot
reaches RootScene, which reframes two live components, and the details pane
resolves the uuid against `TodoStore.all` itself.

**Pressing `j`.** `RootScene.handle_input` hands the key to `GUI.Keymap`,
which matches it against `GUI.Commands` — one table that also renders the help
overlay — and returns `[{TodoStore, :move_cursor, [:down, :list]}]`. The store
moves the cursor and publishes. The list pane re-renders and scrolls the
cursor into view. Nothing below the store line knows a key was pressed.
With the details pane open the pane follows the cursor: `Commands` works out
where the cursor lands and returns `set_cursor` plus `open_details` for that
TODO, so the highlight and the pane never part (QA Q-033); if the pane holds
unsaved text, `ViewStore` refuses the open with a status line.

**Changing a status.** A dropdown event in the details pane becomes
`TodoStore.set_status/2`, which crosses the single Memelex facade, persists to
`tidbits.status`, refreshes and publishes one snapshot. The list recolours and
the board reclassifies from the same commit. An external write arrives through
EventBus and takes the identical refresh path.

## Invariants

- Subscribe only after the first `push_graph`; otherwise retained snapshots
  race initialisation.
- Match PubSub `:data`, `:registered` and `:unregistered` explicitly. A
  lifecycle catch-all above them swallows store updates.
- Only `TodoMe.Memex.TODOs` and `Memex.Boot` call Memelex. The boundary
  compiler enforces it; widening a `deps` list to silence it is never the fix.
- Stores receive semantic actions, never Scenic input.
- The renderizer alone owns layer order.
- The board derives from `all` and the list from `visible`: a board filtered
  by the list's query is a board with holes in it, and its counts stop
  describing the work.
- Nothing at the Memelex boundary raises. Reads and writes both return
  `{:ok, _}` or `{:error, message}`, because one malformed TidBit in a real
  memex must show up in the status bar, not as a crash loop.

## Storage

TODOs are `%Memelex.TidBit{}` values tagged `#TODO`. Priority is an integer in
`meta` where lower is more urgent (Fibonacci in the UI); legacy string
priorities render as unassigned and are never written. Description is
`tidbit.data`. Dates live in `meta` and are parsed defensively — a malformed
date behaves as missing rather than raising.

Status is canonical on `tidbit.status` and persisted by Memelex itself since
its migration `20260816000001`; `nil` means untriaged. Pass 1 kept a TodoMe-owned
sidecar table because the SQLite port had dropped the column; that table is
gone, and TodoMe owns no tables at all. The vocabulary lives in
`TodoMe.Core.Status`, sourced from `Memelex.TidBit.todo_statuses/0`.

A subtask is a link child → parent with `kind: "subtask_of"`, written in the
child's own create; `TodoMe.Core.Subtasks` reads it (the oldest such link
wins). `meta["parent_uuid"]`, the older spelling, is read only by the
add-only migration `TodoStore` runs once per boot before its first read.

A description links another tidbit as `[Title](memex://<uuid>)`, the memex's
own form; `TodoMe.Core.Links` reads and writes it with memelex's pattern.
Every description write ends with `Memelex.My.Wiki.sync_links/1`, so the
`mentions` links always match the text, and the `subtask_of` links are left
alone.

## Embedding

A host that already owns Memelex starts it first, configures
`runtime_mode: :headless` and `boot_memelex?: false`, then starts `:todo_me`.
It can subscribe to `TodoMe.sources()` and reuse the exported panes in its own
scene. The public boundary is deliberately six modules: the two stores (they
*are* the API), `Sources`, and the three panes. Storage is reached through
store actions, and the host brings its own viewport.
