# TodoMe — Implementation Plan

Repo: `dateme_todome_dumpme` (the repo name is a joke; the app is **TodoMe**:
OTP app `:todo_me`, namespace `TodoMe`, launcher `bin/todome`). This plan was
produced per `FABLE_KICKOFF_PROMPT.md` §13 and is broken down to ticket level
so that an executor **who has not read quillex, flamelex, memelex or todo_app**
can implement it. Everything load-bearing from those repos is quoted inline.

---

## 0. How to execute this plan

- **Work the tickets in order** (T01 → T20). Dependencies are listed on each
  ticket; nothing depends on a later ticket.
- **The reference repos are read-only.** They live under
  `R = /home/jedi/Telamon/telamon-home-backup/workbench/flx` (that shorthand is
  used throughout). Read them freely, copy files where a ticket says to,
  never modify them.
- **Do not invent architecture.** If a ticket and §2 (rules) conflict, §2
  wins; note the conflict in the deviations log.
- **Keep a deviations log**: append to `DEVIATIONS.md` (create at T01) every
  time you do something different from a ticket, with one line of reason.
  This record is part of what the experiment measures.
- **Keep `SCENICDIFF_ASSESSMENT.md` as a running log** (create at T01): every
  time the rendering pattern costs you — a forced delete-all-and-rebuild, a
  hand-plumbed `put_child`, a z-order bug, a component killed and recreated
  when you wanted an update — add a dated bullet. Finalized in T20.
- **`mix format` clean and boundary compiler quiet** after every ticket.
- **Checkpoints** (§16): after T03, T07, T13, T17, T20 stop and verify the
  listed checkpoint criteria before continuing.
- Tests must never use the programmatic API as a fallback for a failed UI
  gesture. If a click doesn't work, the app is broken — fix the app.

---

## 1. Ground truth: paths, repos, dependency pins

### 1a. Where things are

| What | Path |
|---|---|
| This repo (only writable one) | `/home/jedi/workbench/flx/dateme_todome_dumpme` |
| Reference constellation `R` | `/home/jedi/Telamon/telamon-home-backup/workbench/flx` |
| quillex (architecture reference) | `R/quillex` |
| flamelex (feature reference) | `R/flamelex` |
| memelex (data layer, will be a dep) | `R/memelex` |
| scenic-widget-contrib (widgets, will be a dep) | `R/scenic-widget-contrib` |
| scenic fork / scenic_driver_local (deps) | `R/scenic`, `R/scenic_driver_local` |
| spex / scenic_mcp (test deps) | `R/spex`, `R/scenic_mcp_experimental` |
| todo_app (gotcha reference only) | `R/todo_app` |
| IBM Plex Mono font | `/home/jedi/workbench/flx/IBM_Plex_Mono` and `R/quillex/assets/fonts/` |

The live workbench (`/home/jedi/workbench/flx/`) does NOT contain usable
sibling checkouts (there is an empty `flamelex` dir and an `event_bus`
checkout only). **Do not create symlinks or clone anything.**

### 1b. Dependency pins — verified against the checkouts

I verified each backup checkout's HEAD against quillex's pinned git revisions:

| Dep | Git URL | Pinned ref (== backup checkout HEAD) |
|---|---|---|
| `:scenic` | `https://github.com/Jediluke/scenic.git` | `731293499f98ae4364db796468fb8a4ecbd714a2` |
| `:scenic_driver_local` | `https://github.com/JediLuke/scenic_driver_local.git` | `97d241c464ef7aee7a749a839b3e2df63cdf6a82` |
| `:scenic_widget_contrib` | `https://github.com/JediLuke/scenic-widget-contrib.git` | `45ca28eb462faf9597a4bfd6f549ff6c73752e44` |
| `:sexy_spex` | `https://github.com/JediLuke/spex.git` | `fc1c21f74913c9d6899821b8265b1607c505b48b` |
| `:scenic_mcp` | `https://github.com/scenic-contrib/scenic_mcp_experimental.git` | `8ebf0c6a3709fba0beae9a05d4454c60c5acee09` |

**memelex is special.** The backup checkout is on local branch
`agent-runtime-refactor` at commit `48573300ff6a7d8e42c46620dbf62e1a059cc673`
with **uncommitted modifications**, and that commit is **not on GitHub**
(remote HEAD is `3001908c`). The code documented in this plan is the backup
checkout's code. Therefore memelex is a **path dependency on the backup
checkout** (see D10 in §4 and open question Q1 in §14). All other
constellation deps default to the pinned git refs above so a fresh clone of
this repo builds.

memelex has an `optional: true` path dep on `../../quicksilver`; optional
deps of a dependency are not fetched, so this app never needs quicksilver.

---

## 2. The architecture — the store line (non-negotiable)

This is quillex's RadixCache pattern. Source of truth:
`R/quillex/ARCHITECTURE.md`, `R/quillex/AGENTS.md:39-99`. The rules, verbatim
in spirit, applied to this app:

1. **The store line is absolute.** Everything crossing it is either a
   *semantic action* (frontend → backend, always a `GenServer.cast` via a
   store's public action function) or a *state snapshot* (backend → frontend,
   via `Scenic.PubSub` retained publish). **Raw input never crosses.** The
   keymap (which key means what) lives in the GUI; stores never learn which
   keybinding produced an action.
2. **Process tree = pub/sub topology.** One GenServer owns exactly one
   retained source and funnels every mutation through exactly one `publish`
   commit point. The process *is* the topic.
3. **The GUI holds no long-lived state.** Components hydrate from ETS at init
   (`Scenic.PubSub.get/1` is instant; `subscribe/1` re-delivers the retained
   value, so nothing can be missed), self-update on publishes, and may be
   killed at any time.
4. **Source atoms are minted in exactly one module**: `TodoMe.RadixCache.Sources`.
5. **Never add a catch-all `handle_info({{Scenic.PubSub, _}, _}, ...)` clause
   above the specific `:data` clauses.** It silently swallows store updates.
   Known repeated footgun in this codebase family.
6. **Parents message surviving children** (`Scenic.Scene.put_child(scene, :child_id,
   msg)`) rather than delete-and-recreate. Recreation churn was the historical
   source of most test flakiness.
7. **Z-order:** when a layout change requires component recreation, delete
   *all* siblings and rebuild bottom-to-top. From `R/quillex/AGENTS.md:63-99`:

   > **Problem**: Adding/deleting/recreating primitives can corrupt z-order.
   > When a component is deleted and recreated, it ends up at the END of the
   > graph (on top), even if it should be behind other elements.
   >
   > **Solution**: When any component needs recreation that affects layout,
   > delete ALL components and recreate them in the correct z-order (bottom to top).
   >
   > ```elixir
   > # In renderizer:
   > def render(graph, scene, old_state, state) do
   >   needs_reorder = needs_buffer_pane_recreation?(old_state, state)
   >   if needs_reorder do
   >     graph
   >     |> Scenic.Graph.delete(:buffer_pane)   # bottom layer
   >     |> Scenic.Graph.delete(:search_bar)    # middle layer
   >     |> Scenic.Graph.delete(:tab_bar)       # top layer
   >     |> create_buffer_pane(state, frame)    # added first = bottom
   >     |> create_search_bar(state, frame)     # added second = middle
   >     |> create_tab_bar(state, frame)        # added last = top
   >   else
   >     graph |> maybe_update_search_bar(...) |> update_top_bar(...)
   >   end
   > end
   > ```
   >
   > **Note**: Scenic.Graph.modify passes the primitive to its callback, NOT a
   > sub-graph. You cannot add children to groups via modify - groups must be
   > rebuilt entirely.

The canonical store shape — `R/quillex/lib/gui/radix_cache/view_store.ex`
(this exact skeleton is what both our stores copy):

```elixir
def init(:ok) do
  Scenic.PubSub.register(Sources.view())
  view = %{@initial | file_nav_path: File.cwd!()}
  Scenic.PubSub.publish(Sources.view(), view)
  {:ok, %{view: view, status_ref: nil}}
end

# Actions are casts — they never block the GUI:
def toggle_word_wrap, do: GenServer.cast(__MODULE__, :toggle_word_wrap)

# guarded at the action-function boundary:
def set_tab_width(n) when n in [2, 3, 4, 8], do: GenServer.cast(__MODULE__, {:set_tab_width, n})

@doc """
Synchronous heartbeat: returns after all casts queued before this call have
been processed. Lets tests observe a burst of casts deterministically.
"""
def sync, do: GenServer.call(__MODULE__, :sync)
def handle_call(:sync, _from, state), do: {:reply, :ok, state}

# The single commit point: every mutation publishes the full map.
defp publish(state, new_view) do
  Scenic.PubSub.publish(Sources.view(), new_view)
  %{state | view: new_view}
end
```

And the sources module pattern — `R/quillex/lib/gui/radix_cache/sources.ex`
(entire file):

```elixir
defmodule Quillex.RadixCache.Sources do
  @moduledoc """
  The single place RadixCache Scenic.PubSub source ids are minted.
  """
  @doc "Buffer-list store source ..."
  def buffers, do: :radix_buffers
  @doc "UI chrome store source (ViewStore state map)"
  def view, do: :radix_view
  def buffer(uuid) when is_binary(uuid), do: :"radix_buf_#{uuid}"
  def pane(pane_id) when is_atom(pane_id), do: :"radix_pane_#{pane_id}"
end
```

How a scene consumes snapshots — `R/quillex/lib/gui/scenes/root/qlx_root_scene.ex:66-71`
(subscribe AFTER first push so retained snapshots arrive as normal updates
instead of racing init):

```elixir
Process.register(self(), __MODULE__)
# Subscribe to the stores AFTER the first push: the retained snapshots
# arrive as normal updates instead of racing init
Scenic.PubSub.subscribe(Quillex.RadixCache.Sources.buffers())
Scenic.PubSub.subscribe(Quillex.RadixCache.Sources.view())
```

and `qlx_root_scene.ex:903-948` (the snapshot handler + single render path;
note the deliberately specific lifecycle clauses):

```elixir
def handle_info({{Scenic.PubSub, :data}, {:radix_view, view, _ts}}, scene) do
  old_state = scene.assigns.state
  new_state = merge_view(old_state, view)
  ...
  {:noreply, render_snapshot(scene, new_state)}
end

# Scenic.PubSub lifecycle notifications — deliberately specific clauses, a
# catch-all on {{Scenic.PubSub, _}, _} would swallow :data updates.
def handle_info({{Scenic.PubSub, :registered}, _}, scene), do: {:noreply, scene}
def handle_info({{Scenic.PubSub, :unregistered}, _}, scene), do: {:noreply, scene}

# The single render path for store snapshots: diff-render against the
# previous state, preserving component PIDs where the Renderizer allows.
defp render_snapshot(scene, new_state) do
  new_graph =
    QuillEx.RootScene.Renderizer.render(scene.assigns.graph, scene, scene.assigns.state, new_state)
  scene |> assign(state: new_state) |> assign(graph: new_graph) |> push_graph(new_graph)
end
```

**Scenic.PubSub message shape** (as seen above): snapshots arrive as
`{{Scenic.PubSub, :data}, {source_atom, snapshot, timestamp}}`.

---

## 3. The data layer — memelex facts the executor needs

### 3a. TidBit — the TODO struct

`R/memelex/lib/structs/memex_concepts/tidbit.ex:15,24-61`. A TODO is **any
TidBit tagged `"#TODO"`**.

```elixir
@enforce_keys [:uuid, :title, :created, :creator, :modified, :modifier]
defstruct [
  uuid: nil, title: nil,
  data: nil,          # the body text (description)
  modified: nil, modifier: nil, created: nil, creator: nil,
  type: [],           # e.g. ["text"]
  tags: [],           # a TODO has "#TODO" in here
  links: [], backlinks: [],
  status: nil,        # STRING on the struct: "in_progress" | "blocked" | "done" | "cancelled" | nil
  history: [],
  deleted?: false, deleted_at: nil,
  meta: []            # list-wrapped map, e.g. [%{"priority" => 1, "due_date" => ~D[...]}]
]
```

- **Priority** is an integer in `meta`, **lower = more important** (1 is top).
- **Status** is a string on the struct (NOT meta — flamelex's
  `mark_todo_complete` hand-patched `meta["status"]`, which is exactly the
  kind of thing §7 of the kickoff says to leave behind).
- Accessors (`tidbit.ex:660-733`) — **always use these, never pattern-match
  meta yourself**:

```elixir
def priority(%__MODULE__{} = tidbit) do
  case tidbit do
    %{meta: [%{"priority" => p}]} -> p
    _otherwise -> nil
  end
end
def due_date(%__MODULE__{} = t)      # -> %Date{} | %DateTime{} | nil ; also (t, as: String)
def planned_date(%__MODULE__{} = t)  # handles %{"the_week_beginning_on" => d} shape too
# NOTE: both call make_datetype/1 which RAISES ArgumentError on unrecognized
# date strings. See D6: never let these raise inside a store.
```

### 3b. `Memelex.My.TODOs` — the API (`R/memelex/lib/api/my_todos.ex`)

```elixir
Memelex.My.TODOs.new(%{title: t, data: d})   # merges tags: ["#TODO"], returns saved %TidBit{}
Memelex.My.TODOs.all()                        # all TidBits tagged #TODO (soft-deleted excluded by backend)
Memelex.My.TODOs.all(filter: ...)             # :all,:done,:cancelled,:needs_triage,:overdue,:this_week,
                                              # :this_month,{:newest,n},{:oldest,n},{:top_priority,n},{:random,n}
Memelex.My.TODOs.set_status(todo, s)          # s in ["in_progress","blocked","done","cancelled"] (+unguarded fallback clause)
Memelex.My.TODOs.set_priority(todo, p)        # when is_integer(p) and p >= 1
Memelex.My.TODOs.set_due_date(todo, %Date{})
Memelex.My.TODOs.set_description(todo, text)  # replaces tidbit.data
Memelex.My.TODOs.mark_complete(todo)          # = set_status(todo, "done")
Memelex.My.Wiki.get!(%{uuid: uuid})           # -> %TidBit{} or raises
Memelex.My.Wiki.delete(tidbit)                # SOFT delete (sqlite backend sets deleted: true + deleted_at)
Memelex.My.Wiki.available?()                  # true when the Repo process is up (poll this at boot)
```

Known problems (kickoff §5, verified in source):
- `selected/0` / `current/0` return `nil` — selection is GUI state; it lives
  in OUR ViewStore, never in memelex.
- `all/1` filter clauses read priority inconsistently; several date filters
  call `make_datetype/1` which **raises** on malformed strings
  (`my_todos.ex:646-663`). See D5/D6: we do filtering ourselves.
- `set_status/2` has an unguarded second clause that accepts anything —
  guard status values in OUR facade.

### 3c. Change notifications

Every memelex save/update publishes an EventBus event —
`R/memelex/lib/api/my_wiki.ex:86-96`:

```elixir
def save(%Memelex.TidBit{} = t) do
  result = case backend().get(t.uuid) do
    {:ok, _existing} -> backend().update(t)
    {:error, :not_found} -> backend().create(t)
  end
  case result do
    {:ok, saved} -> Memelex.Fluxus.event({:tidbit_saved, saved})
    _ -> :ok
  end
  result
end
```

where `Memelex.Fluxus.event/1` (`R/memelex/lib/utils/fluxus.ex:16-22`) is:

```elixir
def event(e) do
  EventBus.notify(%EventBus.Model.Event{id: UUID.uuid4(), topic: :memelex, data: e})
end
```

The listener pattern to copy — `R/memelex/lib/memelex_event_listener.ex:11-31`:

```elixir
def init(_args) do
  EventBus.subscribe({__MODULE__, ["memelex"]})
  {:ok, %{}}
end

def process({:memelex, _id} = event_shadow) do
  event = EventBus.fetch_event(event_shadow)
  %EventBus.Model.Event{topic: :memelex, data: memelex_event} = event
  case do_process(memelex_event) do
    r when r in [:ok, :ignore] -> EventBus.mark_as_completed({__MODULE__, event_shadow})
    err -> raise "..."
  end
end
```

NOTE: `process/1` is invoked by event_bus on the *module* (in an event_bus
worker process), not on the GenServer — it must only do cheap dispatch
(a cast) and `mark_as_completed`.

### 3d. Booting memelex

memelex is a full OTP app (deps: ecto_sqlite3, nx, openai, event_bus, timex).
Its `start/2` (`R/memelex/lib/app.ex:13-48`) registers the EventBus topic at
runtime and gates its own event listener:

```elixir
:ok = EventBus.register_topic(:memelex)
started_by_flamelex? = Application.get_env(:memelex, :started_by_flamelex?) || false
...
children = if started_by_flamelex?, do: base_children, else: base_children ++ [Memelex.EventListener]
```

The host-boots-it precedent — `R/flamelex/lib/flamelex_app.ex:225-238`:

```elixir
defp start_memelex do
  Application.put_env(:memelex, :started_by_flamelex?, true)
  {:ok, _apps_started} = Application.ensure_all_started(:memelex)
  :ok
end
```

Configuration it needs (from `R/memelex/config/test.exs` — this is the whole
required surface; the sqlite backend is the default via
`Application.get_env(:memelex, :wiki_backend, Memelex.WikiBackend.Sqlite)`):

```elixir
config :memelex,
  active?: true,
  environment: %{
    name: "TestMemex",
    memex_directory: "/tmp/memex_test"
  }
```

**The memex directory must exist before boot** — `Memelex.App.BootLoader`
(`R/memelex/lib/supervision_tree/boot_loader.ex:104-135`) probes with
`File.dir?(memex_dir)` and refuses to boot ("Please create it before running
the Memelex... mkdir -p ..."). Boot is **asynchronous** (a `handle_continue`
in BootLoader → EnvironmentSupervisor → `Memelex.Repo.start_for_memex/1`
creates/opens `<memex_dir>` sqlite db). So after
`Application.ensure_all_started(:memelex)` the wiki is NOT immediately
usable; poll `Memelex.My.Wiki.available?/0`.

**Creating a memex = mkdir + config.** Per the user: tests use a fresh
throwaway memex; the app must equally be able to point at an existing real
memex by config alone. Our `TodoMe.Memex.Boot` therefore does
`File.mkdir_p!(memex_dir)` before starting memelex (harmless on an existing
memex, creates fresh ones for tests/dev). A `create_if_missing` flag inside
memelex itself is proposed as a separate memelex improvement (§14 Q2), not
folded into this build.

memelex also logs a warning if `XLA_TARGET` is unset — harmless, ignore it.

---

## 4. Decisions (made now, so nobody re-litigates them mid-build)

- **D1 — Priority model: integers win.** memelex stores integers
  (lower = more important); flamelex's dialog wrote `"high"|"medium"|"low"`
  strings into meta — two incompatible schemes. We standardize on integers
  everywhere: new-TODO dialog offers `{"High",1},{"Medium",3},{"Low",8},{"None",nil}`;
  the details pane offers the Fibonacci ladder (1,2,3,5,8,13,21,34,55,89) via
  `set_priority/2`. We never write string priorities. Rendering tolerates
  legacy string values (display-only), since real memexes may contain them.
- **D2 — Status lives on `tidbit.status`** (string), set only through
  `Memelex.My.TODOs.set_status/2`. Card coloring keys off `tidbit.status`,
  falling back to legacy `meta["status"]` for display only.
- **D3 — Kanban columns**: `Untriaged` (status nil/unknown), `In progress`,
  `Blocked`, `Done`, `Cancelled` — in that order. Untriaged is where
  status-less TODOs go regardless of priority. Drag-and-drop is **out of
  phase 1**; status changes happen via the details pane dropdown (and a
  per-card is a later nicety). List and kanban are two renderings of ONE
  TodoStore.
- **D4 — One data read, filtering/sorting in our Core.** TodoStore loads
  `Memelex.My.TODOs.all()` (one call, no memelex date filters) and applies
  filter + sort itself in pure `TodoMe.Core` functions. Rationale: memelex's
  `all(filter: ...)` clauses raise on malformed dates, read priority
  inconsistently, and aren't unit-testable in isolation; our Core reimplements
  the same filter vocabulary safely (D6) and testably. Mutations still go
  through `Memelex.My.TODOs` setters — we duplicate no write logic.
- **D5 — Filter/sort validation policy** (fixing flamelex's "validation
  nihilism"): store action functions carry `when` guards against the closed
  vocabulary (like quillex's `set_tab_width(n) when n in [2,3,4,8]`). An
  invalid value therefore fails **at the call site in the GUI process** with
  a FunctionClauseError — a bug, loudly — and can never reach a store or
  memelex. Since dropdowns are the only producers, this cannot fire in normal
  operation.
- **D6 — Malformed TidBits never crash a store.** All date handling goes
  through `TodoMe.Core.Dates.parse/1` which returns `nil` (and the caller
  logs one `Logger.warning` per offending uuid) instead of raising. A TODO
  with an unparsable date sorts/filters as if it had no date. We do NOT
  let-it-crash here: one bad tidbit in a real memex would otherwise crash-loop
  the store and take the whole list down.
- **D7 — Selection is GUI state, owned by our ViewStore** (`selected_uuid`),
  never by memelex, never by TodoStore. Detail rendering resolves the TidBit
  from the TodoStore snapshot by uuid.
- **D8 — Scroll offsets, turbo flag, dropdown-open state are scene/component
  state**, not store state — the quillex "scene-owned transient interaction
  state" exception (see `QuillEx.RootScene.State` moduledoc: "search-bar and
  dialog flags are scene-owned transient interaction state: single-consumer
  chrome"). Our dialog state DOES live in ViewStore (unlike quillex) because
  the renderizer and the create-flow both need it; scroll/turbo have exactly
  one consumer each and stay scene-owned.
- **D9 — Naming: keep `RadixCache`**, `TodoMe.RadixCache.*`, one namespace so
  a family-wide rename stays cheap (kickoff §6).
- **D10 — memelex is a path dep on the backup checkout** (default), because
  its code is not pushed (§1b). Everything else defaults to pinned git refs.
  `TODOME_LOCAL_DEPS=1` switches every constellation dep to path mode. See
  §14 Q1.
- **D11 — ScenicDiff is not used** (decision made in the kickoff §4c). We
  build on quillex's pattern and keep the friction log (§0).
- **D12 — Process components for cards.** `TodoCard` rows/cards are Scenic
  process components (like flamelex's NeoHyperCard), because click handling
  flows through the existing `VerticalList → cast_parent` path and the
  default list is bounded (25 rows at `{:top_priority, 25}`). todo_app's
  moduledoc argues function components for hundreds of rows; if profiling
  shows churn pain, that's a SCENICDIFF_ASSESSMENT entry, not a mid-build
  redesign.
- **D13 — memelex gets booted with `started_by_flamelex?: true`** so it does
  not start its own event listener (we run our own). The flag's name is
  flamelex-specific; renaming it is proposed separately (§14 Q2), not done here.
- **D14 — Fonts**: ship `ibm_plex_mono` in our assets (copied from
  `R/quillex/assets/fonts/IBMPlexMono-Regular.ttf`) because ported flamelex
  rendering uses it; contrib widgets use `:roboto_mono` which Scenic bundles.

## Scope line on the flamelex memex GUI (kickoff §4d / §14 Q1)

**Ported (re-implemented):**
- `NeoHyperCard` → `TodoMe.GUI.Components.TodoCard` — every list row and
  kanban card. It is load-bearing; without it the list has no rows.
- `TagsBox` → `TodoMe.GUI.Widgets.TagsRow` (pure draw fn) — TODOs are
  tag-defined, tags render on the details pane.
- The TODO-relevant slice of `todo_details_renderizer` — decomposed into
  small widgets (§7 of the kickoff explicitly says decompose the 1150-line
  renderizer).

**Not ported, and why:**
- `rapid_selector/` (~1900 lines) and `memex_sidebar` (328) — flamelex's
  general memex *browser* chrome; nothing in the TODO feature set needs them.
- `hypercard/` general renderizer (1058) — the details pane only needs the
  TODO specialization; the general TidBit card is out of scope.
- `tidbit_reducer`'s edit lifecycle (`:edit_tidbit`/`:set_gui_mode`/stash/
  `:discard_changes`/...) — that machine exists to support full in-place
  title+body editing with cursors inside the memex story river. Our edit
  surface is deliberately smaller: description-only edit in the details pane
  with explicit Save/Cancel (T15), plus field setters (status/priority) that
  save immediately. The edit→dirty→save-or-discard state machine collapses to
  one boolean (`edit_description?`) and one buffered string — state that
  cannot go stale because nothing else writes `data` while the editor is open
  locally. If full tidbit editing ever comes, THAT is when the reducer port
  happens.

---

## 5. Store inventory

| Store | Source atom | Owns | Why its own store |
|---|---|---|---|
| `TodoMe.RadixCache.TodoStore` | `:radix_todos` | The TODO collection **and its query**: `all` (every live TODO), `visible` (filtered+sorted), `filter`, `sort`; all memelex reads/writes | The query defines *which data is loaded*; keeping data+query in one process gives one commit point per data change — no torn state where the filter says X but the list shows Y |
| `TodoMe.RadixCache.ViewStore` | `:radix_todo_view` | UI chrome: `mode` (:list/:kanban), `selected_uuid`, `edit_description?`, new-TODO dialog state + form | Chrome changes (select, open dialog) must not force data re-reads and have different consumers/cadence; mirrors quillex's buffers-vs-view split |

Deliberately NOT stores: scroll offsets, turbo-scroll flag, dropdown-open
state (D8). There is no PaneStore analogue — quillex's PaneStore exists to
switch a stable widget between N buffer sources; we have exactly one
collection, so the indirection would be dead weight. (If "multiple lists over
different queries" ever arrives, that is the PaneStore moment.)

Source atoms minted only in `TodoMe.RadixCache.Sources`:

```elixir
def todos, do: :radix_todos
def view,  do: :radix_todo_view
```

### Snapshot shapes (the store-line contract, frozen here)

`:radix_todos` publishes:

```elixir
%{
  all: [%Memelex.TidBit{}],      # every non-deleted #TODO, unfiltered, unsorted
  visible: [%Memelex.TidBit{}],  # Core.Query.apply(all, filter) |> Core.Sort.apply(sort)
  filter: filter_atom_or_tuple,  # default {:top_priority, 25}
  sort: sort_atom,               # default :default
  revision: non_neg_integer,     # bumped on every publish
  last_error: nil | String.t()   # last failed memelex write (for display); cleared on next success
}
```

`:radix_todo_view` publishes:

```elixir
%{
  mode: :list | :kanban,
  selected_uuid: nil | String.t(),   # non-nil => details pane open (split screen)
  edit_description?: boolean,
  creating_new_todo?: boolean,
  new_todo_form: %{title: String.t(), description: String.t(), priority: nil | pos_integer},
  form_error: nil | String.t()
}

# @initial (T07): %{mode: :list, selected_uuid: nil, edit_description?: false,
#   creating_new_todo?: false,
#   new_todo_form: %{title: "", description: "", priority: nil}, form_error: nil}
```

---

## 6. The action vocabulary (everything that crosses the store line)

All are public functions on the store module wrapping `GenServer.cast`,
guarded per D5. Nothing else crosses the line.

`TodoMe.RadixCache.TodoStore`:

| Action fn | Guard | Effect (inside the store) |
|---|---|---|
| `refresh()` | — | re-read `Memelex.My.TODOs.all()`, recompute `visible`, publish |
| `set_filter(f)` | `f in @filters` (see below) | update filter, recompute visible, publish |
| `set_sort(s)` | `s in [:default, :priority_high, :priority_low, :date_newest, :date_oldest]` | update sort, recompute, publish |
| `create_todo(%{title: t} = form)` | `is_binary(t) and t != ""` | `Memex.TODOs.create(form)` then refresh+publish |
| `set_status(uuid, s)` | `s in ["in_progress","blocked","done","cancelled"]` | fetch, `TODOs.set_status`, refresh+publish |
| `set_priority(uuid, p)` | `is_integer(p) and p >= 1` | fetch, `TODOs.set_priority`, refresh+publish |
| `mark_complete(uuid)` | binary | `TODOs.mark_complete`, refresh+publish |
| `save_description(uuid, text)` | `is_binary(text)` | `TODOs.set_description`, refresh+publish |
| `delete_todo(uuid)` | binary | `Memelex.My.Wiki.delete` (soft), refresh+publish |
| `sync()` | — | GenServer.call heartbeat for tests (quillex pattern) |

`@filters` (the closed filter vocabulary — same menu flamelex offered):
`{:top_priority, 25}`, `:all`, `:this_week`, `:this_month`, `:overdue`,
`{:newest, 20}`, `{:oldest, 20}`, `{:random, 20}`, `:needs_triage`,
`:cancelled`, `:done`. (Guard accepts the tuples by shape:
`{:top_priority, n}` etc. with `is_integer(n) and n > 0`.)

`TodoMe.RadixCache.ViewStore`:

| Action fn | Effect |
|---|---|
| `show_list()` / `show_kanban()` | set `mode`, publish |
| `open_details(uuid)` | set `selected_uuid`, reset `edit_description?: false`, publish |
| `close_details()` | clear `selected_uuid` + `edit_description?`, publish |
| `set_edit_description(bool)` | publish |
| `open_new_todo_dialog()` | `creating_new_todo?: true`, reset form+error, publish |
| `cancel_new_todo_dialog()` | `creating_new_todo?: false`, reset form+error, publish |
| `close_new_todo_dialog()` | `creating_new_todo?: false` (form irrelevant post-create), publish |
| `update_new_todo_form(field, value)` | `field in [:title, :description, :priority]`, publish |
| `set_form_error(msg)` | publish |
| `sync()` | test heartbeat |

Mutation flow for "Create" (who does what): RootScene's button handler reads
the form from its latest `:radix_todo_view` snapshot, calls
`TodoMe.Core.Validate.new_todo_form/1`; on `:ok` →
`TodoStore.create_todo(form)` + `ViewStore.close_new_todo_dialog()`; on
`{:error, msg}` → `ViewStore.set_form_error(msg)`. (Choreography of two
stores is a frontend job — same as quillex's RootScene dialog choreography.)

**External changes:** `TodoMe.Memex.EventListener` (pattern §3c) turns
`{:tidbit_saved, _}` / `{:tidbit_deleted, _}` EventBus events into
`TodoStore.refresh()` casts — so edits made from IEx or another memex client
show up live. Our own writes also trigger these events; the resulting extra
refresh is an idempotent re-read (publish only when the snapshot actually
changed, to avoid render churn).

---

## 7. Frontend component tree & subscriptions

```
TodoMe.RootScene  (thin shell; requests [:viewport, :key]; subscribes :radix_todo_view ONLY)
│    keymap: Esc → close dialog/details ; Shift dn/up → put_child(:todo_list_pane, {:set_turbo, _})
│    renders via TodoMe.RootScene.Renderizer (z-order rule §2.7)
│
├─ background rect + title ("My TODOs", Header1)          [bottom]
├─ :todo_list_pane   TodoMe.GUI.Components.TodoListPane    (mode == :list)
│      subscribes :radix_todos + :radix_todo_view (selected highlight)
│      └─ ScenicWidgets.VerticalList (id VList) → TodoCard × N (process components)
├─ :todo_details_pane TodoMe.GUI.Components.TodoDetailsPane (selected_uuid != nil; right half)
│      subscribes :radix_todos + :radix_todo_view
│      children: LukesDropDown {:status, uuid}, LukesDropDown {:priority, uuid},
│                buttons (:edit_description/:save_description/:cancel_edit/:delete_todo),
│                ScenicWidgets.TextField (:direct mode) while editing
├─ :kanban_pane      TodoMe.GUI.Components.KanbanPane       (mode == :kanban)
│      subscribes :radix_todos (+ :radix_todo_view for selected highlight)
│      └─ KanbanColumn draw × 5 → TodoCard × N per column
├─ tools row (rendered directly into the root graph — these are RootScene's children,
│             so their events arrive at RootScene.handle_event)              [above panes]
│      LukesDropDown :filter_select · LukesDropDown :sort_select ·
│      Scenic.Components.button :view_toggle · button :new_todo
└─ new-TODO modal dialog (primitives + std Scenic components, rendered last)  [top]
```

Event routing (all of these exist in the referenced sources and are quoted in
the tickets):
- `TodoCard` click → `cast_parent({:click, tidbit})` → VerticalList forwards
  `{:click, details}` to ITS parent → TodoListPane → `ViewStore.open_details(uuid)`.
- VerticalList scroll → `cast_parent({:cursor_scroll, id, {delta, coords}})` →
  TodoListPane computes new offset (20 px/tick, 100 in turbo) →
  `cast_children({:set_scroll, offset})` → VerticalList `Graph.modify` translate.
- Dropdown selections → `{:value_changed, id, value}` via `handle_event` at
  the component that owns them (RootScene for tools, DetailsPane for
  status/priority) → store action fn.
- RootScene never sees a raw click on a card and never touches memelex.

---

## 8. Boundary layout (compile-time, `boundary` lib)

```
TodoMe            root boundary, top_level?: true
                  deps: [TodoMe.Core, TodoMe.Memex, TodoMe.RadixCache, TodoMe.GUI]
                  exports: [Core, Core.Query, Core.Sort, Core.Kanban, Core.Dates, Core.Validate,
                            RadixCache.Sources, RadixCache.TodoStore, RadixCache.ViewStore]
                  (contains TodoMe.App + the public TodoMe module itself)

TodoMe.Core       deps: []            exports: [Query, Sort, Kanban, Dates, Validate, Colors]
                  Pure functions over %Memelex.TidBit{} values. No GenServers, no Scenic,
                  no memelex CALLS (matching on the TidBit struct is fine — boundary
                  only polices in-app module deps).

TodoMe.Memex      deps: [TodoMe.Core] exports: [TODOs, Boot, EventListener]
                  The ONLY namespace that calls Memelex.* functions.

TodoMe.RadixCache deps: [TodoMe.Core, TodoMe.Memex]
                  exports: [Sources, TodoStore, ViewStore, Supervisor]

TodoMe.GUI        deps: [TodoMe.Core, TodoMe.RadixCache]   exports: [RootScene, Theme, Assets]
                  ⇒ the GUI CANNOT call TodoMe.Memex or Memelex.* app modules:
                  the store line is compiler-enforced.

TodoMe.Spex       (test/support) deps: [TodoMe, TodoMe.TestHelpers], exports: []
TodoMe.TestHelpers deps: [TodoMe], exports: [MemexSeeder, ...]
```

Exports here are architectural visibility rules, not a stable-API promise
(same stance as `R/quillex/lib/quillex.ex:32-38`). Rationale to record in
ARCHITECTURE.md: the two seams that matter are (a) GUI cannot reach storage,
(b) Core stays pure/testable.

Note on quillex's root declaration (`R/quillex/lib/quillex.ex:44-60`) — ours
differs by having child boundaries; quillex is one flat boundary with
exports. The child split is what makes rule (a) compiler-checkable.

---

## 9. Runtime modes & boot sequence

Contract copied from `R/quillex/lib/app.ex:32-72` (quoted here because every
detail matters):

```elixir
def start(_type, _args) do
  mode = runtime_mode()
  if mode == :standalone, do: QuillEx.CLI.chdir!()   # (TodoMe: no CLI chdir — nothing path-like to adopt)
  Supervisor.start_link(children_for(mode), strategy: :one_for_one)
end

def runtime_mode do
  case Application.get_env(:quillex, :runtime_mode, :standalone) do
    mode when mode in [:standalone, :headless] -> mode
    mode -> raise ArgumentError, "invalid Quillex runtime mode: #{inspect(mode)}"
  end
end

@window_title if Mix.env() == :test, do: "Quillex (test)", else: "Quillex"
# Resolved at compile time, deliberately: Mix does not exist inside a release,
# so asking Mix.env() while the app is booting would crash the packaged app.
@test_env? Mix.env() == :test
```

TodoMe's mapping:

```
config :todo_me, runtime_mode: :standalone | :headless      (unknown → ArgumentError)

:standalone children (in order):
  1. (in start/2, before the supervisor) TodoMe.Memex.Boot.start!()
       — if Application.get_env(:todo_me, :boot_memelex?, true):
         mkdir_p!(memex_directory from :memelex env config),
         Application.put_env(:memelex, :started_by_flamelex?, true),
         {:ok, _} = Application.ensure_all_started(:memelex)
  2. TodoMe.RadixCache.Supervisor      (starts Scenic.PubSub if not running — quillex trick below)
  3. TodoMe.Memex.EventListener
  4. {Scenic, [scenic_config()]}       (viewport :main_viewport, driver :scenic_driver,
                                        default_scene {TodoMe.RootScene, []},
                                        window title "TodoMe"/"TodoMe (test)")

:headless children: 2 and 3 only. boot_memelex? defaults to FALSE in headless —
  the host (flamelex) boots memelex itself and owns the VM/viewport. The host
  composes TodoMe components into its own scene and uses the same stores.
```

The Scenic.PubSub pre-start trick — `R/quillex/lib/gui/radix_cache/supervisor.ex:23-44`:

```elixir
def init(_opts) do
  # Start Scenic.PubSub here so RadixCache stores can register before Scenic
  # boots. The scenic fork's Scenic.init skips its own start when one is
  # already running.
  ensure_scenic_pubsub()
  children = [ {Quillex.RadixCache.ViewStore, []}, {Quillex.RadixCache.PaneStore, []} ]
  Supervisor.init(children, strategy: :one_for_one)
end

defp ensure_scenic_pubsub do
  case GenServer.whereis(Scenic.PubSub) do
    nil -> Scenic.PubSub.start_link([])
    _pid -> :ok
  end
end
```

**TodoStore's first load must not block or crash on memelex's async boot**:
`init` registers its source, publishes the empty snapshot, then sends itself
`:initial_refresh`; that handler polls `Memelex.My.Wiki.available?()` —
if false, `Process.send_after(self(), :initial_refresh, 250)` (give up and
log an error after ~30s, staying on the empty snapshot). The GUI renders the
empty state meanwhile — rule §2.3 ("if data isn't loaded yet, stores publish
nil/empty and components render loading states").

Memex environment selection (per user direction — tests use a throwaway,
and pointing the app at a real memex later is config only):

```
config/config.exs   config :memelex, active?: true   (+ config :scenic, :assets, module: TodoMe.Assets)
config/runtime.exs  memex dir/name from env vars with sensible defaults:
                      TODOME_MEMEX_DIR  (default: "~/.todome/memex/TodoMeDev" expanded)
                      TODOME_MEMEX_NAME (default: "TodoMeDev")
                    — except in :test, where test.exs values win (see below).
config/test.exs     config :memelex, environment: %{name: "TodoMeTest",
                      memex_directory: "/tmp/todome_test_memex"}
```

Loading a real memex = `TODOME_MEMEX_DIR=/path/to/real/memex bin/todome`
(directory already exists → mkdir_p is a no-op → memelex opens it).

---

## 10. Rendering & widget contracts (facts the GUI tickets rely on)

### 10a. Widgex.Frame (layout primitive; `R/scenic-widget-contrib/WIDGEX_GUIDE.md`)

```elixir
%Widgex.Frame{pin: %{x:, y:, point: {x, y}}, size: %{width:, height:, box: {w, h}}}
Frame.new(pin: {x, y}, size: {w, h})
Frame.new(%{pin: {x, y}, size: {w, h}})        # map form used throughout flamelex
Frame.new(%Scenic.ViewPort{})                  # full viewport
[left, right] = Frame.h_split(frame)           # 50/50 — the split-screen layout
[left, right] = Frame.h_split(frame, px: 300)
[top, bottom] = Frame.v_split(frame, px: 60)
columns = Frame.col_split(frame, 4)            # equal columns — kanban
graph |> Frame.draw_guidewires(frame)          # debug
```

`Widgex.Frame.Grid` exists for grid layouts (used by the details tiles —
quoted in T14).

### 10b. ScenicWidgets.VerticalList (REUSE, do not rebuild)

`R/scenic-widget-contrib/lib/layouts/vertical_list.ex`. Contract:

```elixir
# validate (line 6): args map REQUIRES all four keys:
ScenicWidgets.VerticalList.add_to_graph(graph, %{
  id: VList,                    # any term; echoed back in cast_parent msgs
  frame: %Widgex.Frame{},
  items: [{ComponentModule, args_map_with_frame}, ...],   # or {draw_fn/2, args}
  scroll: {0, 0}
})
# Each item's args map must contain frame: %Widgex.Frame{} POSITIONED IN LIST
# SPACE (pin {0, row_index * row_height}); the list scissors to its own frame
# and translates the inner group by `scroll`.

# render_item (lines 109-119): if the module exports draw/2 it is drawn
# statically (no process); otherwise add_to_graph/2 (process component).

# Scroll (lines 135-174): VerticalList requests :cursor_scroll itself and, if
# the event is inside its bounds, forwards it UP:
cast_parent(scene, {:cursor_scroll, scene.assigns.id, {{dx, dy}, coords}})
# The parent decides the new offset and pushes it back DOWN (lines 294-308):
def handle_cast({:set_scroll, {_x, _y} = new_scroll}, scene) do
  new_graph = Scenic.Graph.modify(scene.assigns.graph, :v_list_window,
                &Scenic.Primitives.update_opts(&1, translate: new_scroll))
  ...
end
# Clicks from child components are relayed (lines 310-313):
def handle_cast({:click, details}, scene) do
  cast_parent(scene, {:click, details})
  {:noreply, scene}
end
```

### 10c. ScenicWidgets.SpareParts.LukesDropDown

`R/scenic-widget-contrib/lib/components/spare_parts/lukes_drop_down.ex:27,187`:
init data is `{items, initial_id}` where `items = [{"Label", value}, ...]`;
on selection it sends the parent `{:value_changed, id, selected_item_id}`
(a `handle_event` at the parent). It also casts `{:focus, id}` to its parent
when it drops open — flamelex used that for its "dropdown mode" click-guard
hack (`todo_list.ex:444-452`); implement the same guard in TodoListPane
(quoted in T12).

### 10d. Input gotchas (from `R/todo_app/lib/gui/scenes/root/root_scene.ex:38-46`)

> For positional input (clicks), put `input: :cursor_button` directly on the
> primitive with an `:id`. ... Do NOT also `request_input(scene,
> [:cursor_button])` — this causes every click to be delivered twice (once
> from hit-testing, once from the request). Use `request_input` only for
> non-positional input like keyboard events and viewport changes.

RootScene requests `[:viewport, :key]` only. TodoCard puts
`input: [:cursor_button]` on its group. Never both for the same concern.

### 10e. ScenicWidgets.TextField — used ONLY for the description editor

`R/scenic-widget-contrib/lib/components/text_field/text_field.ex:19-29`:
`:direct` mode ("TextField calls request_input/2 and handles all keyboard
input directly. Use when: TextField is the primary/only text input in your
scene."). While the editor is open it will grab keystrokes — including
Escape? It emits `{:escape_pressed, id}` and `{:save_requested, id, text}`
and `{:text_changed, id, full_text}` events (moduledoc lines 132-139); the
details pane uses those events rather than root-level key handling while
editing. `:store_backed` mode is NOT needed here (our description edit is a
local buffer with explicit save — D14/scope line).

### 10f. Fonts/assets

`R/quillex/lib/gui/assets.ex` + `R/quillex/config/config.exs:3`:

```elixir
defmodule QuillEx.Assets do
  use Scenic.Assets.Static,
    otp_app: :quillex,
    alias: [ibm_plex_mono: "fonts/IBM_Plex_Mono/IBMPlexMono-Regular.ttf", ...]
end
# config.exs:
config :scenic, :assets, module: QuillEx.Assets
```

---

## 11. File / directory layout (what the finished repo contains)

```
mix.exs                        .formatter.exs      .gitignore
config/{config,dev,test,prod,runtime}.exs
assets/fonts/IBMPlexMono-Regular.ttf
bin/todome                     scripts/run_spex.sh scripts/run_spex_quiet.sh
lib/todo_me.ex                 # root Boundary + public API façade
lib/app.ex                     # TodoMe.App
lib/core/query.ex  sort.ex  kanban.ex  dates.ex  validate.ex  colors.ex
lib/memex/boot.ex  todos.ex  event_listener.ex
lib/radix_cache/sources.ex  supervisor.ex  todo_store.ex  view_store.ex
lib/gui/assets.ex  theme.ex
lib/gui/scenes/root/root_scene.ex  root_scene_renderizer.ex
lib/gui/components/todo_card.ex  todo_list_pane.ex  todo_details_pane.ex  kanban_pane.ex
lib/gui/widgets/rounded_tile.ex  priority_badge.ex  status_pill.ex  tags_row.ex  kanban_column.ex
test/test_helper.exs
test/support/spex_boundary.ex  test/support/test_helpers_boundary.ex  test/support/memex_seeder.ex
test/core/{query,sort,kanban,dates,validate}_test.exs
test/spex/todo_me/01_app_launch_spex.exs ... 08_kanban_spex.exs
ARCHITECTURE.md  TodoMe-BasePrompt.md  AGENTS.md  README.md  CHANGELOG.md
SCENICDIFF_ASSESSMENT.md  DEVIATIONS.md  PLAN.md (this file)
```

---

## 12. Testing strategy

- **ExUnit** (`mix test`): `TodoMe.Core.*` is pure — filter vocabulary, sort
  orders, kanban grouping, date normalization (including malformed inputs),
  form validation. No viewport, no memelex boot. TidBit fixtures built as
  plain structs (`%Memelex.TidBit{uuid: "u1", title: "t", created:
  ~U[2026-01-01 00:00:00Z], creator: "test", modified: ..., modifier: ...,
  tags: ["#TODO"], meta: [%{"priority" => 1}]}`) — enforce_keys means every
  fixture supplies the six required keys; write one `TidBitFactory` helper.
- **SexySpex** (`SCENIC_LOCAL_TARGET=glfw MIX_ENV=test mix spex [file]`):
  behaviour against the live app through scenic_mcp (`send_keys`,
  `take_screenshot`, `inspect_viewport`, `click_element`,
  `find_clickable_elements`, `ScenicMcp.Query.rendered_text/0`,
  `Query.text_visible?/1`). Structure copied from
  `R/quillex/test/spex/quillex/01_app_launch_spex.exs` (T10 quotes it).
- **Isolation**: test memex at `/tmp/todome_test_memex` (config §9), created
  fresh by `TodoMe.TestHelpers.MemexSeeder.reset_and_seed!/0` (T10). Seeding
  goes through `Memelex.My.TODOs` — that's setup, not a UI-gesture fallback.
- **Ports**: scenic_mcp dev port **9995**, test port **9985** (quillex uses
  9997/9987, flamelex 9999/9998 — must not collide when several apps run).
- Spex runs need `SCENIC_LOCAL_TARGET=glfw` (cairo-gtk broken for spex);
  wrapped in `scripts/run_spex.sh` (T19 copies quillex's, which also runs the
  X11 window pinner).

---

## 13. Extraction candidates for scenic-widget-contrib (build here, list for upstream)

Built in this repo behind clean interfaces (no flamelex/todome types in their
args beyond `%Memelex.TidBit{}` where noted), listed in README for upstreaming:

1. **TodoCard** (`tidbit + frame [+ selected?] → card`) — the kickoff's named
   candidate ("render a TidBit as a clickable card in a frame"); kanban card
   and list row are the same component parameterised (`variant: :row | :card`).
2. **StatusPill**, **PriorityBadge**, **RoundedTile** (label+value tile),
   **TagsRow** — pure draw fns, trivially generic.
3. **KanbanColumn** (title + [card-item] + frame) — generic against
   "a list of `{module, args}` items", like VerticalList.
4. **ModalForm** — deferred; our dialog is bespoke primitives this round
   (building a generic modal abstraction from one instance is speculative
   generality).

Already reused from contrib (NOT rebuilt): `VerticalList`, `LukesDropDown`,
`Markup.Header1/Header6`, `TextField`, `Widgex.Frame`/`Frame.Grid`.

---

## 14. Open questions — need sign-off before/while implementing

- **Q1 — memelex dependency resolution (BLOCKING for T01).** The memelex code
  this plan was written against exists only in the backup checkout
  (unpushed branch + dirty tree, §1b). Options:
  (a) *Recommended:* path dep on `R/memelex` by default (works today; fresh
  clone of this repo alone won't build until memelex is pushed — accepted,
  documented in README);
  (b) you push memelex `agent-runtime-refactor` (+ commit the working-tree
  changes) and we pin that SHA like the others;
  (c) pin the current GitHub HEAD `3001908c` and accept unknown drift from
  the documented API. Plan assumes (a).
- **Q2 — proposed memelex changes** (flagged separately per kickoff §5/§14.7,
  NOT folded into this build): (i) generalize `:started_by_flamelex?` →
  `:started_by/:embedded?`; (ii) `create_if_missing: true` on the environment
  so hosts don't need the mkdir_p workaround; (iii) `all/1` should use
  `Memelex.TidBit.priority/1` consistently and stop raising on malformed
  dates. This build works without all three.
- **Q3 — kanban "set status" affordance in phase 1**: plan says card click →
  details → status dropdown (D3). A per-card quick-status control or
  drag-and-drop are follow-ups. OK?
- **Q4 — search**: flamelex's tools bar had a "Search....." button with no
  implementation behind it. Omitted entirely (not in the ported feature set).
  OK?
- **Q5 — due-date editing**: details pane *displays* due/planned date tiles;
  phase 1 has no date-picker widget (nothing to port — flamelex had none
  either; `set_due_date` exists in the facade for IEx use). OK?

Assumptions (proceeding on these): priority = integers (D1); statuses =the
four memelex strings + nil=untriaged (D2/D3); test memex under /tmp,
real memex via env var (§9); this machine has the GL/GLFW deps needed by
scenic_driver_local (quillex builds here).

---

## 15. Tickets

Legend: **Build** what to make · **Files** created/changed · **Look at**
source to read first (with the load-bearing bits quoted) · **Done** the
acceptance check · **Deps** ticket dependencies.

---

### T01 — Project scaffold: mix project, deps, config, assets

**Build:** the compiling skeleton of `:todo_me` with all dependencies pinned,
config for all envs, the Scenic assets module, and the two running-log files.

**Files:**
- `mix.exs`, `.formatter.exs`, `.gitignore` (standard Elixir + `/_build /deps /tmp erl_crash.dump`)
- `config/config.exs`, `config/dev.exs`, `config/test.exs`, `config/prod.exs`, `config/runtime.exs`
- `assets/fonts/IBMPlexMono-Regular.ttf` — copy from
  `R/quillex/assets/fonts/IBMPlexMono-Regular.ttf`
- `lib/gui/assets.ex` → `TodoMe.Assets`
- `lib/todo_me.ex` → root `TodoMe` boundary (moduledoc + `use Boundary` per §8;
  child boundary declarations arrive with their namespaces in later tickets)
- `DEVIATIONS.md`, `SCENICDIFF_ASSESSMENT.md` (empty headers + date)
- `git init` + initial commit if the directory is not yet a git repo (it isn't).

**mix.exs — write exactly this** (adapted from `R/quillex/mix.exs`, whose
`constellation_dep` comment block explains the pinned-git-default rationale —
keep a condensed version of that comment):

```elixir
defmodule TodoMe.MixProject do
  use Mix.Project

  def project do
    [
      app: :todo_me,
      version: "0.1.0",
      elixir: "~> 1.17",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: elixirc_paths(Mix.env()),
      compilers: [:boundary] ++ Mix.compilers() ++ spex_compilers(),
      spex: [pattern: "test/spex/**/*_spex.exs", boundary: TodoMe.Spex],
      releases: [todo_me: [include_executables_for: [:unix], quiet: true]],
      deps: deps()
    ]
  end

  def cli, do: [preferred_envs: [spex: :test]]

  # Mix.Tasks.Compile.Spex ships with sexy_spex, a dev/test-only dependency —
  # naming the compiler in :prod asks Mix for a task that isn't there.
  defp spex_compilers do
    if Mix.env() in [:dev, :test], do: [:spex], else: []
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  def application do
    [
      mod: {TodoMe.App, []},
      extra_applications: if(Mix.env() in [:dev, :test], do: [:scenic_mcp], else: [])
    ]
  end

  defp deps do
    [
      constellation_dep(:scenic, "scenic",
        "https://github.com/Jediluke/scenic.git",
        "731293499f98ae4364db796468fb8a4ecbd714a2", override: true),
      constellation_dep(:scenic_driver_local, "scenic_driver_local",
        "https://github.com/JediLuke/scenic_driver_local.git",
        "97d241c464ef7aee7a749a839b3e2df63cdf6a82", override: true),
      constellation_dep(:scenic_widget_contrib, "scenic-widget-contrib",
        "https://github.com/JediLuke/scenic-widget-contrib.git",
        "45ca28eb462faf9597a4bfd6f549ff6c73752e44"),

      # memelex: PATH DEP on the backup checkout — its revision is not pushed
      # to GitHub (see PLAN.md §1b / §14 Q1). runtime: false because TodoMe
      # boots it explicitly after setting config (TodoMe.Memex.Boot).
      {:memelex, path: memelex_path(), runtime: false, override: true},

      {:event_bus, "~> 1.7.0"},
      {:elixir_uuid, "~> 1.2"},
      {:font_metrics, "~> 0.5"},
      {:truetype_metrics, "~> 0.6"},
      {:struct_access, "~> 1.1.2"},
      {:nimble_options, "~> 1.0", override: true},
      {:elixir_make, "~> 0.6", override: true},
      {:boundary, "~> 0.10", runtime: false},
      {:jason, "~> 1.4"},

      constellation_dep(:sexy_spex, "spex",
        "https://github.com/JediLuke/spex.git",
        "fc1c21f74913c9d6899821b8265b1607c505b48b", only: [:test, :dev], override: true),
      constellation_dep(:scenic_mcp, "scenic_mcp_experimental",
        "https://github.com/scenic-contrib/scenic_mcp_experimental.git",
        "8ebf0c6a3709fba0beae9a05d4454c60c5acee09", only: [:dev, :test], override: true)
    ]
  end

  # Pinned git revisions are the DEFAULT so a fresh clone of this repo builds
  # on its own (memelex excepted — see above). TODOME_LOCAL_DEPS=1 switches
  # every constellation dep to sibling-checkout paths under TODOME_DEPS_BASE
  # for cross-repo development.
  @deps_base System.get_env(
               "TODOME_DEPS_BASE",
               "/home/jedi/Telamon/telamon-home-backup/workbench/flx"
             )

  defp memelex_path, do: Path.join(@deps_base, "memelex")

  defp constellation_dep(name, dir, git, ref, opts \\ []) do
    source =
      if System.get_env("TODOME_LOCAL_DEPS") in ["1", "true"] do
        [path: Path.join(@deps_base, dir)]
      else
        [git: git, ref: ref]
      end

    {name, Keyword.merge(source, opts)}
  end
end
```

**config/config.exs:**

```elixir
import Config

config :scenic, :assets, module: TodoMe.Assets

config :memelex, active?: true

config :logger, level: :info
config :elixir, :time_zone_database, Tzdata.TimeZoneDatabase

import_config "#{config_env()}.exs"
```

(If compilation fails on `Tzdata.TimeZoneDatabase` because tzdata isn't a
direct dep, memelex's timex brings tzdata transitively; if the module is
still unavailable at config time, drop that line — memelex's own config sets
it when memelex runs standalone, and timex falls back gracefully. Note in
DEVIATIONS.md either way.)

**config/dev.exs:**

```elixir
import Config
config :logger, level: :debug
# Ports: quillex dev=9997/test=9987, flamelex dev=9999/test=9998. Ours:
config :scenic_mcp, port: 9995, app_name: "TodoMe"
```

**config/test.exs:**

```elixir
import Config
config :logger, level: :warning

config :memelex,
  active?: true,
  environment: %{
    name: "TodoMeTest",
    memex_directory: "/tmp/todome_test_memex"
  }

config :todo_me, test_window_size: {1680, 1005}

config :scenic_mcp, port: 9985, app_name: "TodoMe (test)"
```

**config/prod.exs:** `import Config` only.

**config/runtime.exs** (memex selection per §9 — env vars so pointing the app
at a real memex is config-only; test config must win in :test):

```elixir
import Config

if config_env() != :test do
  memex_dir =
    System.get_env("TODOME_MEMEX_DIR", Path.expand("~/.todome/memex/TodoMeDev"))

  memex_name = System.get_env("TODOME_MEMEX_NAME", "TodoMeDev")

  config :memelex,
    environment: %{name: memex_name, memex_directory: memex_dir}
end

case System.get_env("TODOME_MODE") do
  nil -> :ok
  "standalone" -> config :todo_me, runtime_mode: :standalone
  "headless" -> config :todo_me, runtime_mode: :headless
  other -> raise ArgumentError, "invalid TODOME_MODE: #{inspect(other)}"
end
```

**lib/gui/assets.ex:**

```elixir
defmodule TodoMe.Assets do
  use Scenic.Assets.Static,
    otp_app: :todo_me,
    alias: [ibm_plex_mono: "fonts/IBMPlexMono-Regular.ttf"]
end
```

**lib/todo_me.ex:** root boundary — model the moduledoc stance on
`R/quillex/lib/quillex.ex` (§8 lists deps/exports). Until the child
namespaces exist, start with `use Boundary, top_level?: true, deps: [], exports: []`
and grow it in each ticket that adds a namespace.

**Look at:** `R/quillex/mix.exs` (quoted in §1b and above);
`R/quillex/config/{config,dev,test}.exs` (quoted §10f/§12).

**Done:** `mix deps.get && mix compile` succeeds (expect a long first
compile: memelex pulls ecto_sqlite3/nx/timex/openai). `mix format` then
`git commit`. No boundary warnings.

**Deps:** none.

---

### T02 — TodoMe.App, Sources, RadixCache.Supervisor, placeholder RootScene

**Build:** the runtime-mode contract and enough Scenic wiring that
`iex -S mix` opens a window titled "TodoMe" showing a placeholder title.

**Files:**
- `lib/app.ex` → `TodoMe.App`
- `lib/radix_cache/sources.ex` → `TodoMe.RadixCache.Sources`
- `lib/radix_cache/supervisor.ex` → `TodoMe.RadixCache.Supervisor` (no store children yet)
- `lib/gui/scenes/root/root_scene.ex` → minimal `TodoMe.RootScene`
- `lib/gui/theme.ex` → `TodoMe.GUI.Theme` (color constants: the flamelex TODO
  list background gradient `{:linear, {0, 0, 0, h, :blue, :dark_slate_blue}}`,
  card colors per `TodoMe.Core.Colors` (T04), text colors)
- edit `lib/todo_me.ex` boundary exports

**lib/app.ex — the shape** (contract quoted in §9 from `R/quillex/lib/app.ex`;
follow it exactly, with these TodoMe specifics):

```elixir
defmodule TodoMe.App do
  def start(_type, _args) do
    mode = runtime_mode()
    if boot_memelex?(mode), do: TodoMe.Memex.Boot.start!()   # T03; stub :ok for now
    Supervisor.start_link(children_for(mode), strategy: :one_for_one)
  end

  def runtime_mode do
    case Application.get_env(:todo_me, :runtime_mode, :standalone) do
      mode when mode in [:standalone, :headless] -> mode
      mode -> raise ArgumentError, "invalid TodoMe runtime mode: #{inspect(mode)}"
    end
  end

  # standalone boots memelex by default; a headless host owns memelex itself
  defp boot_memelex?(mode),
    do: Application.get_env(:todo_me, :boot_memelex?, mode == :standalone)

  def children_for(:standalone) do
    [
      {TodoMe.RadixCache.Supervisor, []},
      {TodoMe.Memex.EventListener, []},   # T06; leave out until then
      {Scenic, [scenic_config()]}
    ]
  end

  def children_for(:headless) do
    [
      {TodoMe.RadixCache.Supervisor, []},
      {TodoMe.Memex.EventListener, []}
    ]
  end

  @window_title if Mix.env() == :test, do: "TodoMe (test)", else: "TodoMe"
  # Resolved at compile time: Mix does not exist inside a release.
  @test_env? Mix.env() == :test
  @default_resolution {1680, 1005}

  def scenic_config do
    [
      name: :main_viewport,
      size: window_size(),
      default_scene: {TodoMe.RootScene, []},
      drivers: [
        [
          name: :scenic_driver,
          module: Scenic.Driver.Local,
          window: [title: @window_title, resizeable: true],
          on_close: :stop_system
        ]
      ]
    ]
  end

  defp window_size do
    if @test_env?,
      do: Application.get_env(:todo_me, :test_window_size, @default_resolution),
      else: @default_resolution
  end
end
```

(`on_close: :stop_system` — TodoMe has no unsaved-work close coordinator;
quillex's deferred-close machinery is buffer-editor policy we don't need.)

**Sources** (§5): exactly `todos/0` and `view/0`, moduledoc stating this is
the only place source atoms are minted (pattern quoted in §2).

**Supervisor:** copy the quillex supervisor quoted in §9 including
`ensure_scenic_pubsub/0` and its comment; children `[]` for now.

**RootScene (placeholder):** `use Scenic.Scene`; `init/3` builds
`Widgex.Frame.new(scene.viewport)`, draws the Theme background rect +
`ScenicWidgets.Markup.Header1.draw(%{frame: title_frame, text: "My TODOs"})`,
`push_graph`, requests `[:viewport, :key]`. Replaced wholesale in T10.

**Look at:** §9 quotes (QuillEx.App, ensure_scenic_pubsub); §2 quotes
(subscribe-after-push comes later, not needed yet). Header1 call shape from
`R/flamelex/.../checklist/todo_list.ex:204-227`:

```elixir
graph
|> Scenic.Primitives.group(fn graph ->
  graph |> ScenicWidgets.Markup.Header1.draw(%{frame: frame, text: title})
end)
```

**Done:** `iex -S mix` opens a "TodoMe" window with the gradient background
and "My TODOs" title. `TODOME_MODE=headless iex -S mix` boots with NO window
and `Process.whereis(TodoMe.RadixCache.Supervisor)` is a pid. Setting
`config :todo_me, runtime_mode: :bogus` raises ArgumentError at boot (try
via `TODOME_MODE=bogus`, which raises in runtime.exs — also fine).

**Deps:** T01.

---

### T03 — Boot memelex under TodoMe (`TodoMe.Memex.Boot`)

**Build:** the module that prepares and starts memelex, and a readiness
helper.

**Files:** `lib/memex/boot.ex` → `TodoMe.Memex.Boot`; wire the
`TodoMe.Memex.Boot.start!()` call in `TodoMe.App.start/2` (replace T02 stub);
declare the `TodoMe.Memex` child boundary (`deps: [TodoMe.Core]`, exports
grow per §8) — put the `use Boundary` on a small `lib/memex/memex.ex`
(`TodoMe.Memex` module).

**Behavior of `start!/0`:**
1. Read `Application.get_env(:memelex, :environment)` — raise a clear error
   if missing/nil (means config is broken).
2. `File.mkdir_p!(env.memex_directory)` — memelex's BootLoader refuses to
   boot if the directory does not exist (probe quoted in §3d); mkdir_p is a
   no-op on an existing (real) memex, and is what "create a new memex" means
   for a fresh dir (the sqlite db is created inside by
   `Memelex.Repo.start_for_memex/1`).
3. `Application.put_env(:memelex, :started_by_flamelex?, true)` — quoted in
   §3d; stops memelex starting its own event listener (D13).
4. `{:ok, _} = Application.ensure_all_started(:memelex)`.

**`await_ready!/1`** (`timeout_ms \\ 30_000`): poll
`Memelex.My.Wiki.available?()` every 250ms until true or raise. Used by
tests and IEx; the TodoStore does its own non-blocking polling (T06).

**Look at:** §3d quotes (flamelex `start_memelex`, memelex `App.start`
gating, BootLoader probe, `Memelex.My.Wiki.available?/0` in §3b).

**Done:** in `iex -S mix` (dev env → memex dir auto-created under
`~/.todome/memex/TodoMeDev`):

```elixir
TodoMe.Memex.Boot.await_ready!()
t = Memelex.My.TODOs.new("plan checkpoint todo")
Memelex.My.TODOs.all() |> Enum.map(& &1.title)   # includes it
# restart iex — still there (sqlite persisted)
```

**Deps:** T01, T02.

---

### T04 — Core: pure query/sort/kanban/dates/validation/colors + ExUnit

**Build:** all pure logic, fully unit-tested, no processes.

**Files:**
- `lib/core/core.ex` → `TodoMe.Core` (`use Boundary, deps: [], exports: [...]` §8)
- `lib/core/dates.ex` → `TodoMe.Core.Dates`
- `lib/core/query.ex` → `TodoMe.Core.Query`
- `lib/core/sort.ex` → `TodoMe.Core.Sort`
- `lib/core/kanban.ex` → `TodoMe.Core.Kanban`
- `lib/core/validate.ex` → `TodoMe.Core.Validate`
- `lib/core/colors.ex` → `TodoMe.Core.Colors`
- `test/support/tidbit_factory.ex` (plain struct builder; supplies the six
  `@enforce_keys` — uuid, title, created, creator, modified, modifier)
- `test/core/*_test.exs`

**`Core.Dates`** — D6: never raise.
- `parse(nil) -> nil`; `parse(%Date{}=d) -> d`; `parse(%DateTime{}=dt) -> dt`;
  `parse(bin)` tries `DateTime.from_iso8601` then `Date.from_iso8601`, else
  `nil`. This is memelex's `make_datetype/1`
  (`R/memelex/lib/api/my_todos.ex:643-663`, quoted logic below) minus the
  raise:

  ```elixir
  def make_datetype(%Date{} = d), do: d
  def make_datetype(date) when is_binary(date) do
    case DateTime.from_iso8601(date) do
      {:ok, d_datetime, _offset} -> d_datetime
      {:error, _} ->
        case Date.from_iso8601(date) do
          {:ok, d_date} -> d_date
          {:error, _} -> raise ArgumentError, "Invalid date format"   # <- we return nil instead
        end
    end
  end
  ```
- `to_date/1` (`%DateTime{} -> DateTime.to_date`, `%Date{}` passthrough, nil → nil).
- `week_range(today \\ Date.utc_today())` → `%{start: d, end: d}` with weeks
  **beginning Sunday** (memelex convention — `schedule_this_week` uses
  `Date.beginning_of_week(today, :sunday)`); `month_range/1` similarly.
- `due_date(tidbit)` / `planned_date(tidbit)` — safe versions of the TidBit
  accessors: read `tidbit.meta` with the same patterns as
  `Memelex.TidBit.due_date/planned_date` (§3a; including the
  `%{"planned_date" => %{"the_week_beginning_on" => d}}` shape) but through
  `parse/1`. `action_date(tidbit)` = due_date || planned_date.
- `overdue?(tidbit, today \\ Date.utc_today())` — port of
  `Memelex.My.TODOs.action_date_passed?/1`
  (`R/memelex/lib/api/my_todos.ex:518-544`):

  ```elixir
  case todo do
    %{meta: [%{"due_date" => due_date}]} ->
      Date.compare(make_datetype(due_date), today) == :lt
    %{meta: [%{"planned_date" => %{"the_week_beginning_on" => plnd_date}}]} ->
      Date.compare(make_datetype(plnd_date), this_week.start) == :lt
    %{meta: [%{"planned_date" => plnd_date}]} ->
      Date.compare(make_datetype(plnd_date), today) == :lt
    _otherwise -> false
  end
  ```

  (ours: nil dates → false; DateTime values → `to_date` first so
  `Date.compare` gets Dates).

**`Core.Query`** — `apply(todos, filter)`; the vocabulary of §6, semantics
ported from `R/memelex/lib/api/my_todos.ex` (D4). The reference semantics:

```elixir
def all(filter: {:top_priority, n}) do
  all()
  |> Enum.reject(&is_nil(Memelex.TidBit.priority(&1)))
  |> Enum.sort(fn t1, t2 ->
    # lower number = higher priority; 1 outranks 10
    Memelex.TidBit.priority(t2) >= Memelex.TidBit.priority(t1)
  end)
  |> Enum.reject(& &1.status == "done" or &1.status == "cancelled")
  |> Enum.take(n)
end

def all(filter: :needs_triage) do
  all()
  |> Enum.filter(&is_nil(Memelex.TidBit.priority(&1)))
  |> Enum.reject(& &1.status == "done" or &1.status == "cancelled")
end

def all(filter: :done), do: all() |> Enum.filter(& &1.status == "done")
def all(filter: :cancelled), do: all() |> Enum.filter(& &1.status == "cancelled")

def all(filter: :overdue) do
  all() |> filter(:action_date_passed)
  |> Enum.reject(& &1.status == "done") |> Enum.reject(& &1.status == "cancelled")
end
# {:newest, x} / {:oldest, x}: sort by parsed `created`, take x
# :this_week / :this_month: keep todos whose due_date OR planned_date falls
#   inside Dates.week_range/month_range (memelex my_todos.ex:429-483)
# {:random, x}: Enum.take_random ; :all -> identity
```

Ours differ only in: priority read via a safe accessor that treats
non-integer priorities as nil (D1 — legacy strings), and all date reads via
`Core.Dates` (D6). Integer priority read helper lives here:
`int_priority(t)` → integer | nil.

**`Core.Sort`** — `apply(todos, order)`:
- `:default` → identity (whatever the filter produced).
- `:priority_high` → ascending `int_priority` (1 first), nils last.
- `:priority_low` → descending, nils last.
- `:date_newest`/`:date_oldest` → by `Dates.parse(t.created)` (nil-created
  sorts last in both). flamelex's version
  (`R/flamelex/.../todo_list_mutator.ex:86-98`) used
  `Enum.sort_by(..., {:desc, DateTime})` on raw `.created` — that crashes on
  string-created tidbits; ours parses first (D6).

**`Core.Kanban`** — `columns(todos)` → ordered
`[{:untriaged, "Untriaged", [t]}, {:in_progress, "In progress", [t]}, {:blocked, "Blocked", [t]}, {:done, "Done", [t]}, {:cancelled, "Cancelled", [t]}]`.
Grouping: on `tidbit.status` string; nil or unrecognized → `:untriaged` (D3).
Within a column: ascending `int_priority` (nils last), then newest created.

**`Core.Validate`** — `new_todo_form(%{title: t})`:
`{:error, "Title is required"}` if `String.trim(t) == ""`, else `:ok`.

**`Core.Colors`** — `card_fill(tidbit, today \\ ...)` port of
`NeoHyperCard.calc_fill_color/1`
(`R/flamelex/.../hyper_line/neo_hypercard.ex:167-180`):

```elixir
def calc_fill_color(%Memelex.TidBit{} = t) do
  status = case t.meta do
    [%{"status" => s} | _] -> s
    _ -> t.status
  end
  cond do
    status in [:done, "done"] -> :green
    Memelex.My.TODOs.action_date_passed?(t) -> :red
    status in [:in_progress, "in_progress"] -> :yellow
    true -> :grey
  end
end
```

Ours: **status-first from `t.status`** (D2; keep the legacy meta-status read
as fallback for display), `Core.Dates.overdue?` instead of the raising
memelex call, plus `"blocked"` → `:orange` and `"cancelled"` → `:dark_slate_gray`.
Order: done → overdue → blocked → in_progress → cancelled → grey.

**Tests** (`mix test`, no app boot — add
`ExUnit.start()`-only `test/test_helper.exs`; the app must NOT auto-start in
unit tests: pass `--no-start`? No — simpler: `Application.put_env(:todo_me, :boot_memelex?, false)`
is not enough because Scenic would boot. Instead `test_helper.exs` runs
`ExUnit.start()` and `mix test` is invoked as `mix test --no-start`; document
in AGENTS.md, and have `scripts/` alias if wanted. Spex runs use `mix spex`
which manages app start itself — see T10):
- top_priority: ordering by integer, exclusion of nil/done/cancelled, take-n.
- needs_triage: nil-priority only, done/cancelled excluded; a `"high"` string
  priority counts as nil → needs triage (D1 note: record this consequence in
  the moduledoc).
- overdue: due-date past → true; malformed date string → false, no raise.
- this_week: due_date inside/outside; planned week shape.
- sort stability: nils last both priority directions; created as ISO string
  still sorts.
- kanban: five columns, statuses routed, nil → untriaged, order in column.
- colors: each status; overdue beats in_progress; done beats overdue.
- validate: empty/whitespace title rejected.

**Done:** `mix test --no-start` green; `mix format` clean; boundary quiet.

**Deps:** T01 (compiles against `%Memelex.TidBit{}`, so memelex must be a dep).

---

### T05 — `TodoMe.Memex.TODOs`: the write/read facade

**Build:** the ONLY module that calls memelex (with `TodoMe.Memex.Boot`),
pushing flamelex's inline-in-reducer business logic behind a clean seam
(kickoff §7).

**Files:** `lib/memex/todos.ex` → `TodoMe.Memex.TODOs`; export it from the
`TodoMe.Memex` boundary.

**Functions** (every write returns `{:ok, %Memelex.TidBit{}} | {:error, String.t()}`;
rescue memelex raises into `{:error, Exception.message(e)}` — a failed write
must never crash the TodoStore):

```elixir
fetch_all()                 # Memelex.My.TODOs.all() — one read, no memelex filters (D4)
get(uuid)                   # Memelex.My.Wiki.get!(%{uuid: uuid}) |> {:ok, _} ; rescue -> {:error, _}
create(%{title: t, description: d, priority: p})
  # {:ok, tidbit} = Memelex.My.TODOs.new(%{title: t, data: d})  (new/1 merges tags: ["#TODO"])
  #   NOTE: new/1 returns the saved tidbit directly (not an :ok tuple) — see
  #   R/memelex/lib/api/my_todos.ex:59-63 + my_wiki.ex:29-38; wrap it.
  # if is_integer(p) and p >= 1: Memelex.My.TODOs.set_priority(tidbit, p)
  # NEVER write priority strings into meta (D1). NEVER hand-build meta maps.
set_status(uuid, s) when s in ~w(in_progress blocked done cancelled)
  # get → Memelex.My.TODOs.set_status/2 (memelex's own guard list, §3b)
set_priority(uuid, p) when is_integer(p) and p >= 1
set_due_date(uuid, %Date{} = d)
set_description(uuid, text) when is_binary(text)
mark_complete(uuid)         # Memelex.My.TODOs.mark_complete/1 (= set_status "done")
delete(uuid)                # get → Memelex.My.Wiki.delete(tidbit)  — SOFT delete (§3b)
```

**Look at:** §3b API quotes. What NOT to reproduce — the flamelex reducer
this replaces (`R/flamelex/.../checklist/todo_list_reducer.ex:64-134`):

```elixir
# flamelex built params inline in a reducer clause, wrote priority as a
# STRING and status into meta — all three are wrong here (D1, D2, §7):
todo_params = %{
  title: form.title, data: form.description, tags: [],
  meta: [%{"priority" => Atom.to_string(form.priority), "status" => "pending"}]
}
{:ok, _saved_todo} = Memelex.My.TODOs.new(todo_params)
...
# and mark-complete hand-patched meta:
updated_meta = [Map.put(meta_map, "status", "done") | rest]
{:ok, _saved} = Memelex.My.Wiki.save(updated_todo)
```

**Done:** in `iex -S mix` after `Boot.await_ready!()`: `create/1` round-trips
(`fetch_all` shows it, priority integer in `meta`), `set_status` changes
`t.status`, `delete` makes it disappear from `fetch_all` (soft-deleted),
`set_status("nope")` → FunctionClauseError at the facade (D5). `mix test
--no-start` still green.

**Deps:** T03, T04.

---

### T06 — `TodoMe.RadixCache.TodoStore` + `TodoMe.Memex.EventListener`

**Build:** the data-domain store (snapshot shape §5, actions §6) and the
EventBus listener that keeps it fresh.

**Files:**
- `lib/radix_cache/todo_store.ex` → `TodoMe.RadixCache.TodoStore`
- `lib/memex/event_listener.ex` → `TodoMe.Memex.EventListener`
- add both to supervision: TodoStore under `TodoMe.RadixCache.Supervisor`,
  EventListener into `TodoMe.App.children_for/1` (both modes)
- `lib/radix_cache/radix_cache.ex` → `TodoMe.RadixCache` boundary decl (§8)

**TodoStore skeleton** (the quillex store pattern quoted in §2; every
mutation funnels through one `publish/2`):

```elixir
defmodule TodoMe.RadixCache.TodoStore do
  use GenServer
  require Logger
  alias TodoMe.RadixCache.Sources
  alias TodoMe.{Core, Memex}

  @initial %{all: [], visible: [], filter: {:top_priority, 25}, sort: :default,
             revision: 0, last_error: nil}

  def start_link(_), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  # ── Selectors ──
  def get_state, do: Scenic.PubSub.get(Sources.todos())

  # ── Actions (casts; guards per D5) ──
  def refresh, do: GenServer.cast(__MODULE__, :refresh)
  def set_filter(f) when f in [:all, :this_week, :this_month, :overdue,
                               :needs_triage, :cancelled, :done],
    do: GenServer.cast(__MODULE__, {:set_filter, f})
  def set_filter({tag, n} = f) when tag in [:top_priority, :newest, :oldest, :random]
                              and is_integer(n) and n > 0,
    do: GenServer.cast(__MODULE__, {:set_filter, f})
  def set_sort(s) when s in [:default, :priority_high, :priority_low,
                             :date_newest, :date_oldest],
    do: GenServer.cast(__MODULE__, {:set_sort, s})
  def create_todo(%{title: t} = form) when is_binary(t) and t != "",
    do: GenServer.cast(__MODULE__, {:create_todo, form})
  def set_status(uuid, s) when is_binary(uuid) and
                               s in ["in_progress", "blocked", "done", "cancelled"],
    do: GenServer.cast(__MODULE__, {:set_status, uuid, s})
  def set_priority(uuid, p) when is_binary(uuid) and is_integer(p) and p >= 1,
    do: GenServer.cast(__MODULE__, {:set_priority, uuid, p})
  def mark_complete(uuid) when is_binary(uuid), do: GenServer.cast(__MODULE__, {:mark_complete, uuid})
  def save_description(uuid, text) when is_binary(uuid) and is_binary(text),
    do: GenServer.cast(__MODULE__, {:save_description, uuid, text})
  def delete_todo(uuid) when is_binary(uuid), do: GenServer.cast(__MODULE__, {:delete_todo, uuid})
  def sync, do: GenServer.call(__MODULE__, :sync)

  # ── GenServer ──
  def init(:ok) do
    Scenic.PubSub.register(Sources.todos())
    Scenic.PubSub.publish(Sources.todos(), @initial)
    send(self(), :initial_refresh)                       # never block init (§9)
    {:ok, %{snap: @initial, boot_tries: 0}}
  end

  def handle_call(:sync, _from, state), do: {:reply, :ok, state}

  def handle_info(:initial_refresh, state) do
    cond do
      Memelex.My.Wiki.available?() ->
        {:noreply, do_refresh(state)}
      state.boot_tries > 120 ->
        Logger.error("TodoStore: memelex never became available; staying empty")
        {:noreply, state}
      true ->
        Process.send_after(self(), :initial_refresh, 250)
        {:noreply, %{state | boot_tries: state.boot_tries + 1}}
    end
  end

  def handle_cast(:refresh, state), do: {:noreply, do_refresh(state)}

  def handle_cast({:set_filter, f}, state),
    do: {:noreply, recompute(state, %{state.snap | filter: f})}
  def handle_cast({:set_sort, s}, state),
    do: {:noreply, recompute(state, %{state.snap | sort: s})}

  def handle_cast({:create_todo, form}, state), do: {:noreply, write(state, fn ->
    Memex.TODOs.create(form) end)}
  def handle_cast({:set_status, uuid, s}, state), do: {:noreply, write(state, fn ->
    Memex.TODOs.set_status(uuid, s) end)}
  # ... {:set_priority,..}, {:mark_complete,..}, {:save_description,..}, {:delete_todo,..}
  #     all identical shape: write(state, fn -> Memex.TODOs.xxx(...) end)

  # ── Internals ──
  # every write: perform, record error if any, then re-read the world
  defp write(state, fun) do
    state =
      case fun.() do
        {:ok, _} -> put_in(state.snap.last_error, nil)
        {:error, msg} ->
          Logger.warning("TodoStore write failed: #{msg}")
          put_in(state.snap.last_error, msg)
      end
    do_refresh(state)
  end

  defp do_refresh(state) do
    all = Memex.TODOs.fetch_all()
    recompute(state, %{state.snap | all: all})
  end

  defp recompute(state, snap) do
    visible = snap.all |> Core.Query.apply(snap.filter) |> Core.Sort.apply(snap.sort)
    publish(state, %{snap | visible: visible})
  end

  # The single commit point. Skip no-op publishes (event echo of our own
  # writes would otherwise double-render — §6).
  defp publish(%{snap: old} = state, new_snap) do
    if Map.drop(new_snap, [:revision]) == Map.drop(old, [:revision]) do
      state
    else
      new_snap = %{new_snap | revision: old.revision + 1}
      Scenic.PubSub.publish(TodoMe.RadixCache.Sources.todos(), new_snap)
      %{state | snap: new_snap}
    end
  end
end
```

**EventListener** — copy the memelex listener shape quoted in §3c exactly
(GenServer wrapper whose `init` does `EventBus.subscribe({__MODULE__,
["memelex"]})`; module-level `process/1` fetches the event, dispatches, marks
completed). Dispatch table:

```elixir
defp do_process({:tidbit_saved, _t}),  do: TodoMe.RadixCache.TodoStore.refresh()
defp do_process({:tidbit_deleted, _}), do: TodoMe.RadixCache.TodoStore.refresh()
defp do_process(_other),               do: :ignore   # log at debug, never raise
```

(`process/1` must return after `mark_as_completed` even for unknown events —
unlike memelex's listener we never raise: an unknown event must not kill
event_bus workers.) If TodoStore isn't running yet (headless host race),
`refresh/0` cast to a dead name raises — wrap dispatch in a
`Process.whereis` check.

**Look at:** §2 store skeleton quotes; §3c listener quotes; §5/§6 contracts.

**Done:** in `iex -S mix`:

```elixir
TodoMe.Memex.Boot.await_ready!()
Scenic.PubSub.subscribe(TodoMe.RadixCache.Sources.todos())
Memelex.My.TODOs.new("external write")          # bypasses our facade on purpose
# within ~a second: flush() shows a {{Scenic.PubSub, :data}, {:radix_todos, snap, _}}
# whose snap.all contains "external write"      ← EventListener → refresh path works
TodoMe.RadixCache.TodoStore.set_filter(:needs_triage); TodoMe.RadixCache.TodoStore.sync()
TodoMe.RadixCache.TodoStore.get_state().filter  # :needs_triage, visible recomputed
TodoMe.RadixCache.TodoStore.set_filter(:bogus)  # ** FunctionClauseError (D5)
```

**Deps:** T04, T05.

---

### T07 — `TodoMe.RadixCache.ViewStore`

**Build:** the UI-chrome store (snapshot §5, actions §6). Pure state — no
memelex, no Core calls beyond none at all.

**Files:** `lib/radix_cache/view_store.ex`; add to
`TodoMe.RadixCache.Supervisor` children (before TodoStore or after —
`:one_for_one`, order irrelevant).

Skeleton identical in shape to TodoStore minus the memelex parts: `@initial`
from §5, `register` + publish-initial in `init`, guarded action fns from §6
(`open_details(uuid) when is_binary(uuid)`,
`update_new_todo_form(field, value) when field in [:title, :description, :priority]`
— value guard: binary for title/description, `is_nil or (integer >= 1)` for
priority), one `publish/2` commit point, `sync/0`.

Semantics to get right:
- `open_details/1` also sets `edit_description?: false` (opening a different
  TODO must never carry edit mode over — flamelex reset scroll on tidbit
  change for the same reason, `todo_details.ex:134-135`).
- `open_new_todo_dialog/0` resets `new_todo_form` to
  `%{title: "", description: "", priority: nil}` and `form_error: nil`.
- `close_details/0` clears both `selected_uuid` and `edit_description?`.

**Done:** iex: subscribe to `Sources.view()`, drive every action, observe
snapshots; invalid field → FunctionClauseError. `mix test --no-start` green.

**Deps:** T02 (Sources/Supervisor). Parallel-safe with T06.

---

### T08 — Widget kit: RoundedTile, PriorityBadge, StatusPill, TagsRow, KanbanColumn

**Build:** small pure draw-functions (`draw(graph, args) :: graph` — NO
processes; §13 extraction candidates), plus `TodoMe.GUI.Theme` fleshed out.
Declare the `TodoMe.GUI` boundary (`lib/gui/gui.ex`, §8).

**Files:** `lib/gui/widgets/{rounded_tile,priority_badge,status_pill,tags_row,kanban_column}.ex`
(namespace `TodoMe.GUI.Widgets.*`), `lib/gui/theme.ex`, `lib/gui/gui.ex`.

**RoundedTile** — port of `render_rounded_tile`
(`R/flamelex/.../todo_details_renderizer.ex:655-705`), the exact geometry:

```elixir
margin = params[:margin] || 10 ; radius = params[:radius] || 10
inner_width  = frame.size.width  - margin * 2
inner_height = frame.size.height - margin * 2
inner_x = frame.pin.x + margin ; inner_y = frame.pin.y + margin
text_x = inner_x + inner_width / 2
text_y_line1 = inner_y + inner_height / 2 - font_size / 2
text_y_line2 = inner_y + inner_height / 2 + font_size / 2
graph
|> Scenic.Primitives.rrect({inner_width, inner_height, radius},
     stroke: {3, :black}, translate: {inner_x, inner_y})   # fill only if given
|> Scenic.Primitives.text(line1, font_size: font_size, fill: text_color,
     translate: {text_x, text_y_line1}, text_align: :center)
|> Scenic.Primitives.text(line2, ...text_y_line2..., text_align: :center)
```

API: `draw(graph, %{frame: f, line1: l1, line2: l2} = params)` with optional
`:fill_color, :text_color, :font_size, :margin, :radius`.

**PriorityBadge** — port of `render_priority_badge`
(`R/flamelex/.../neo_hypercard.ex:107-132`); D1: integers are the real
scheme, strings legacy-display-only:

```elixir
{badge_color, label} = case priority do
  p when is_integer(p) and p <= 3 -> {:red, "P#{p}"}
  p when is_integer(p) and p <= 6 -> {:orange, "P#{p}"}
  p when is_integer(p) -> {:green, "P#{p}"}
  "high" -> {:red, "HIGH"} ; "medium" -> {:orange, "MED"} ; "low" -> {:green, "LOW"}
  p when is_binary(p) -> {:grey, String.upcase(p)}
  _ -> {:grey, "?"}
end
# 60x20 rect + centered 12px :ibm_plex_mono text (see source for offsets)
```

API: `draw(graph, %{priority: p, at: {x, y}})`; draws nothing when `p == nil`.

**StatusPill** — `draw(graph, %{status: s, at: {x,y}})`; text
`"Status: #{s}"`, colors from `render_status_text`
(`neo_hypercard.ex:134-149`: done→:dark_green, in_progress→:dark_blue,
else :black; add blocked→:orange, cancelled→:grey); nil → nothing.

**TagsRow** — simplified port of `Memelex.GUI.Components.HyperCard.TagsBox`
(`R/flamelex/.../tag/tags_box.ex`): for each tag string, a rounded rect
`{String.length(tag) * font_size * 0.6 + padding, font_size + padding, 6}`
with the tag text, laid out left-to-right wrapping at `frame.size.width`
(the original wrapped at a hardcoded 600 and mutated loop vars in a way that
doesn't actually carry (`current_x/current_y` rebinding inside `if` — a
latent bug); implement the wrap correctly with `Enum.reduce` carrying
`{graph, x, y}`). API: `draw(graph, %{frame: f, tags: [String.t()]})`.

**KanbanColumn** — new: `draw(graph, %{frame: f, title: t, count: n, items:
[{module, args}]})` → column background rect (Theme color), header
`"#{t} (#{n})"` 20px, then reduces `items` calling `module.add_to_graph(graph, args)`
(cards are process components, D12), all inside a `group` with
`scissor: f.size.box` + `translate: f.pin.point` (scissor pattern: WIDGEX
guide §10a/"Scissor Clipping" — content coords relative to group origin).

**Done:** compiles; a throwaway dev-scene or iex-driven graph renders each
widget (visual smoke via T02's placeholder scene is fine — temporary code,
delete after). Real verification comes with T09-T14 spex.

**Deps:** T02, T04 (Colors).

---

### T09 — `TodoMe.GUI.Components.TodoCard` (the NeoHyperCard port)

**Build:** the clickable TidBit card used for every list row and kanban card
(D12: process component).

**Files:** `lib/gui/components/todo_card.ex`.

**Look at — the original, `R/flamelex/.../hyper_line/neo_hypercard.ex`.**
Key parts to port (validate/init/render/click):

```elixir
def validate(%{frame: %Widgex.Frame{} = _f, tidbit: %Memelex.TidBit{} = _t} = data), do: {:ok, data}

def init(scene, args, opts) do
  init_graph = render(Scenic.Graph.build(), args)
  init_scene = scene |> assign(graph: init_graph) |> assign(frame: args.frame)
               |> assign(tidbit: args.tidbit) |> push_graph(init_graph)
  # Don't request global cursor_button input - let events bubble up naturally
  {:ok, init_scene}
end

def render(graph, %{frame: frame, tidbit: t, selected?: selected?}) do
  header_frame = Widgex.Frame.new(%{pin: {0, 0}, size: frame.size.box})
  fill_color = calc_fill_color(t)
  stroke_style = if selected?, do: {4, :yellow}, else: {2, :blue}
  graph
  |> Scenic.Primitives.group(fn graph ->
      graph
      |> Scenic.Primitives.rect(frame.size.box, fill: fill_color, stroke: stroke_style)
      |> render_todo_content(header_frame, frame, t, priority, status)
    end,
    translate: frame.pin.point,
    id: {:todo_item, t.uuid},
    input: [:cursor_button])          # positional input on the primitive group (§10d)
end

def handle_input({:cursor_button, {:btn_left, 0, [], click_coords}}, _context, scene) do
  bounds = Scenic.Graph.bounds(scene.assigns.graph)
  if click_coords |> ScenicWidgets.Utils.inside?(bounds) do
    cast_parent(scene, {:click, scene.assigns.tidbit})
  end
  {:noreply, scene}
end
def handle_input({:cursor_button, _otherwise}, _context, scene), do: {:noreply, scene}
```

Content row: title via `ScenicWidgets.Markup.Header6.draw(header_frame, t.title)`,
`PriorityBadge` at `{frame.size.width - 70, 5}`, `StatusPill` at `{5, 25}`
(offsets from `render_todo_content`, `neo_hypercard.ex:97-105`).

**Changes vs the original (all deliberate):**
- id `{:todo_card, t.uuid}` (semantic/test hook), args gain optional
  `variant: :row | :card` (kanban `:card` = slightly taller frame is supplied
  by the caller; the component itself doesn't branch except maybe padding)
  and `selected?: boolean` (default false).
- Fill color from `TodoMe.Core.Colors.card_fill/1` (T04) — status read from
  `t.status` first, safe overdue (the original's meta-first read +
  `Memelex.My.TODOs.action_date_passed?` call are exactly what D2/D6 forbid;
  GUI may not call Memelex app functions — boundary enforces it).
- Priority/status for the badges via the safe Core accessors, not inline
  `case t.meta`.
- Keep the `draw/2` static entry (original lines 29-34 delegate to a
  process-less `draw_static/2`) — VerticalList prefers `draw/2` when
  exported (§10b render_item)... **therefore do NOT export `draw/2`** on this
  component: with D12 we want the process (click handling); exporting draw/2
  would make VerticalList silently skip process creation. Put a comment
  saying exactly that. (SCENICDIFF_ASSESSMENT candidate if it hurts.)

**Done:** compiles; unit-render smoke: `TodoCard.render(Graph.build(), %{frame:
Frame.new(%{pin: {0,0}, size: {400, 60}}), tidbit: TidBitFactory.build(),
selected?: true})` returns a graph (call the pure fn from a test). Click
behaviour verified in T11 spex.

**Deps:** T08.

---

### T10 — RootScene + Renderizer (real), spex infrastructure, spex 01

**Build:** the thin-shell root scene per §7, its renderizer implementing the
z-order law, the test memex seeder, the spex boundary, and the first spex.

**Files:**
- `lib/gui/scenes/root/root_scene.ex` (replace T02 placeholder)
- `lib/gui/scenes/root/root_scene_renderizer.ex` → `TodoMe.RootScene.Renderizer`
- `test/support/spex_boundary.ex` → `TodoMe.Spex` boundary
- `test/support/test_helpers_boundary.ex` → `TodoMe.TestHelpers` boundary
- `test/support/memex_seeder.ex` → `TodoMe.TestHelpers.MemexSeeder`
- `test/spex/todo_me/01_app_launch_spex.exs`
- `test/test_helper.exs` (`ExUnit.start()`)

**RootScene** responsibilities (and nothing more — it is a thin shell):
1. `init/3`: build `Widgex.Frame.new(scene.viewport)`; assemble initial
   local state `%{frame: f, view: Scenic.PubSub.get(Sources.view()) || ViewStore-@initial-shape}`;
   first render via Renderizer; `push_graph`; `Process.register(self(), __MODULE__)`;
   **then** subscribe (§2 quote — after first push):
   `Scenic.PubSub.subscribe(Sources.view())`. RootScene does NOT subscribe to
   `:radix_todos` (§7 — panes self-serve; the renderizer reads
   `TodoStore.get_state()` from ETS when it needs filter/sort for dropdown
   initial values).
2. `request_input(scene, [:viewport, :key])` (never `:cursor_button` — §10d).
3. Snapshot handler + lifecycle clauses + `render_snapshot/2` — copy the
   quillex shape quoted in §2 verbatim (source `:radix_todo_view`).
4. Keymap (raw input → actions; keys never cross the line):

```elixir
# Escape: dialog beats details (top-most layer first)
def handle_input({:key, {:key_esc, 1, _}}, _ctx, scene) do
  view = scene.assigns.view
  cond do
    view.creating_new_todo? -> TodoMe.RadixCache.ViewStore.cancel_new_todo_dialog()
    view.selected_uuid != nil -> TodoMe.RadixCache.ViewStore.close_details()
    true -> :ok
  end
  {:noreply, scene}
end
# Shift → turbo scroll (flamelex @left_shift / @left_shift_up handling,
# todo_list_user_input_handler.ex:15-21). Key atom is :key_leftshift; value
# 1=press, 0=release (if no effect at runtime, check
# R/scenic-widget-contrib/lib/utils/scenic_events_definitions.ex for the
# canonical patterns and adjust).
def handle_input({:key, {:key_leftshift, 1, _}}, _ctx, scene) do
  Scenic.Scene.put_child(scene, :todo_list_pane, {:set_turbo, true})
  {:noreply, scene}
end
def handle_input({:key, {:key_leftshift, 0, _}}, _ctx, scene) do
  Scenic.Scene.put_child(scene, :todo_list_pane, {:set_turbo, false})
  {:noreply, scene}
end
def handle_input({:viewport, {:reshape, {w, h}}}, _ctx, scene), do: # rebuild everything at new frame
def handle_input(_input, _ctx, scene), do: {:noreply, scene}
```

5. Tools/dialog `handle_event` clauses arrive in T12/T13.

**Renderizer** — `render(graph, scene, old_state, state)`; on `old_state ==
nil` (init) or when `layout_changed?(old_state, state)` → **full rebuild
bottom-to-top** (§2.7); otherwise return graph unchanged (all data-driven
updates happen inside the panes, which subscribe themselves).

```elixir
defp layout_changed?(nil, _new), do: true
defp layout_changed?(old, new) do
  old.view.mode != new.view.mode or
    (old.view.selected_uuid == nil) != (new.view.selected_uuid == nil) or
    old.view.selected_uuid != new.view.selected_uuid or
    old.view.creating_new_todo? != new.view.creating_new_todo? or
    old.view.edit_description? != new.view.edit_description? or
    old.view.form_error != new.view.form_error or
    old.view.new_todo_form != new.view.new_todo_form or
    old.frame != new.frame
end
```

(Dialog form/error changes redraw because the dialog is plain primitives —
see T13. Everything is in one place so z-order can never rot.)

Full rebuild order (delete ALL these ids first, then add in this order):

```
:background   → gradient rect (Theme), full frame                     [bottom]
:title        → Header1 "My TODOs" in title_frame
:todo_list_pane / :kanban_pane  → the mode's pane in content frame(s)
:todo_details_pane              → right split, only when selected_uuid
:tools        → group: dropdowns + buttons (T12) — above panes so open
                dropdowns overhang the list (flamelex render-order comment,
                todo_list.ex:113: "render tools last because it needs to be
                drawn on top of the app layer due to dropdown menus")
:new_todo_dialog → modal overlay + form (T13), only when creating_new_todo?  [top]
```

Layout frames (flamelex proportions, `todo_list.ex:152-202`: title 10%,
tools 10%, content 80% of height; content splits 50/50 horizontally when
details are open — `Widgex.Frame.h_split/1`):

```elixir
{title_f, tools_f, content_f} = # v_splits at 0.10*h and 0.20*h
content frames:
  mode :list,   no selection → list_pane = content_f
  mode :list,   selection    → [list_f, details_f] = Frame.h_split(content_f)
  mode :kanban, no selection → kanban_pane = content_f
  mode :kanban, selection    → [kanban_f, details_f] = Frame.h_split(content_f)
```

**MemexSeeder** (`TodoMe.TestHelpers.MemexSeeder`):

```elixir
def reset!  # File.rm_rf!("/tmp/todome_test_memex"); File.mkdir_p!(same)
            # MUST run BEFORE Application.ensure_all_started(:todo_me)
def ensure_seeded!  # after boot + Boot.await_ready!(): if fetch-by-title misses, create:
#   "Water the plants"       priority 1, status "in_progress"
#   "Fix the leaking tap"    priority 2, due_date yesterday   (→ overdue/red)
#   "Write TodoMe spex"      priority 3
#   "Read Widgex guide"      priority 8, status "blocked"
#   "Shipped it"             priority 1, status "done"
#   "Old idea"               no priority                       (→ needs_triage/untriaged)
#   "Cancelled thing"        priority 5, status "cancelled"
# via Memelex.My.TODOs.new + TodoMe.Memex.TODOs setters; then TodoStore.refresh() + sync()
```

**Spex boundary** — copy `R/quillex/test/support/spex_boundary.ex` (full file
read; its `use Boundary, deps: [Quillex, Quillex.TestHelpers], exports: []`
becomes `deps: [TodoMe, TodoMe.TestHelpers]`), keep the moduledoc rationale
(spex are deliberately less-privileged consumers; they may only use root
exports + test helpers). `TodoMe.TestHelpers` boundary: `deps: [TodoMe],
exports: [MemexSeeder]`.

**Spex 01 — app launch.** Model on
`R/quillex/test/spex/quillex/01_app_launch_spex.exs` (structure):

```elixir
defmodule TodoMe.AppLaunchSpex do
  use SexySpex
  alias ScenicMcp.Query

  setup_all do
    TodoMe.TestHelpers.MemexSeeder.reset!()
    case Application.ensure_all_started(:todo_me) do
      {:ok, _} -> :ok
      {:error, {:already_started, :todo_me}} -> :ok
    end
    TodoMe.Memex.Boot.await_ready!()
    TodoMe.TestHelpers.MemexSeeder.ensure_seeded!()
    Process.sleep(2000)   # scene settle time (quillex does the same)
    :ok
  end

  spex "App launch", description: "...", tags: [:app_launch] do
    scenario "window renders the list" do
      given_ "the app started with a seeded memex", context do
        {:ok, context}
      end
      then_ "title and a seeded todo are visible" do
        assert Query.text_visible?("My TODOs")
        assert Query.text_visible?("Water the plants")
        :ok
      end
    end
  end
end
```

(Seeder ordering note: because ALL spex files share one BEAM,
`reset!` must no-op if `:todo_me` is already running — guard with
`is_nil(Process.whereis(TodoMe.RadixCache.TodoStore))`, else skip the rm_rf
and just `ensure_seeded!`.)

**Done:** `SCENIC_LOCAL_TARGET=glfw MIX_ENV=test mix spex
test/spex/todo_me/01_app_launch_spex.exs` passes. Manual `iex -S mix` shows
list of dev-memex todos (whatever you created in T03/T05 smoke tests).

**Deps:** T06, T07, T09 (list pane T11 is needed for rows — build T10 and
T11 together if easier; spex 01's "seeded todo visible" assertion lands when
T11 merges. If splitting strictly: spex 01 asserts only the title at T10 and
gains the row assertion in T11. Note it in the spex file.)

---

### T11 — `TodoMe.GUI.Components.TodoListPane`

**Build:** the scrolling list: VerticalList of TodoCards, empty state,
scroll/turbo, click→details.

**Files:** `lib/gui/components/todo_list_pane.ex`; renderizer adds it for
mode :list; extend spex 01 or add `02_list_spex.exs` (rows, empty state).

**Component contract:** `add_to_graph(graph, %{frame: %Widgex.Frame{}},
id: :todo_list_pane)`. On init: read
`Scenic.PubSub.get(Sources.todos())` + `get(Sources.view())`, render, push,
**then** subscribe to both sources (§2). Re-render on either snapshot
(pattern-match the two source atoms in separate `handle_info(...{:data}...)`
clauses; keep the `:registered`/`:unregistered` clauses; NO catch-all above
them — §2.5).

**Rendering** — port of `render_todo_list` (`R/flamelex/.../todo_list.ex:300-354`):

```elixir
# empty state (list == []):
|> Scenic.Primitives.text("No TODOs for this filter",
     font_size: 50, font: :ibm_plex_mono, fill: :white, translate: {72, 172})

# rows (@todo_height 60):
todo_widgets =
  state.list |> Enum.with_index() |> Enum.map(fn {t, index} ->
    {NeoHyperCard, %{tidbit: t,
       frame: Widgex.Frame.new(%{size: {frame.size.width, @todo_height},
                                 pin: {0, @todo_height * index}})}}
  end)
graph
|> Scenic.Primitives.group(fn graph ->
    graph |> ScenicWidgets.VerticalList.add_to_graph(%{
      id: VList, frame: frame, items: todo_widgets, scroll: state.scroll})
  end, translate: frame.pin.point)
```

Ours: `TodoCard` instead of NeoHyperCard, items built from
`todos.visible`, each card's args gain
`selected?: t.uuid == view.selected_uuid`. The pane's own frame for the
VList is `Frame.new(%{pin: {0,0}, size: frame.size.box})` (the group carries
the translate — copy the flamelex structure exactly; nested-frame off-by-one
here is the classic bug).

**Scroll** — port of the VList scroll cast (`todo_list.ex:395-425`):

```elixir
def handle_cast({:cursor_scroll, VList, {{_dx, dy}, _coords}}, scene) do
  scroll_speed = if scene.assigns.turbo?, do: 100, else: 20
  new_scroll = scene.assigns.scroll |> Scenic.Math.Vector2.add({0, scroll_speed * dy})
  cast_children(scene, {:set_scroll, new_scroll})
  {:noreply, scene |> assign(scroll: new_scroll)}
end
def handle_cast({:set_turbo, turbo?}, scene), do: {:noreply, assign(scene, turbo?: turbo?)}
```

(scroll + turbo? are scene-owned per D8; keep scroll across store re-renders
by re-passing `scene.assigns.scroll` into the rebuilt VList args — flamelex
did the same with `put_in(new_state, [:scroll], old_state.scroll)`,
`todo_list.ex:81`. Clamp: `min(y, 0)` so the list can't scroll above the
top.)

**Click** — port of `todo_list.ex:359-366` + the dropdown-mode guard
(`444-452`):

```elixir
def handle_cast({:click, %Memelex.TidBit{}}, %{assigns: %{dropdown_mode: true}} = scene),
  do: {:noreply, assign(scene, dropdown_mode: false)}
def handle_cast({:click, %Memelex.TidBit{} = t}, scene) do
  TodoMe.RadixCache.ViewStore.open_details(t.uuid)
  {:noreply, scene}
end
def handle_cast({:focus, _id}, scene) do
  # a dropdown opened somewhere above us; swallow the next click so
  # selecting a dropdown item can't ALSO click the card underneath
  # (flamelex z-plane workaround — todo_list.ex:444-452)
  {:noreply, assign(scene, dropdown_mode: true)}
end
```

(The `{:focus, id}` reaches whatever parent the dropdown has; the tools
dropdowns are RootScene children (T12) so RootScene must forward
`{:focus, _}` to the pane via `put_child`. Wire that in T12; the clause
lives here now.)

**Done:** spex: seeded rows visible; scroll changes what's visible (send
scroll via scenic_mcp or assert row count > viewport); clicking
"Water the plants" (scenic_mcp `click_element`/coordinates on
`{:todo_card, uuid}`) opens the details split (details pane exists at T14 —
until then assert `ViewStore` snapshot via
`Scenic.PubSub.get(Sources.view()).selected_uuid` from the spex? NO —
black-box rule. Instead: split assertion lands in T14; at T11 assert the
click at least *renders a selection highlight* — selected card stroke
{4, :yellow}. If not assertable via rendered text, defer the click spex to
T14 and note it in the spex file.)

**Deps:** T09, T10.

---

### T12 — Tools row: filter + sort dropdowns, view toggle, New-TODO button

**Build:** the tools group rendered by the Renderizer into the root graph
(RootScene children → its `handle_event` receives selections), wired to
store actions.

**Files:** `root_scene_renderizer.ex` (+ `render_tools/3`),
`root_scene.ex` (handle_event clauses), spex `03_filter_sort_spex.exs`.

**Look at — flamelex's tools** (`R/flamelex/.../todo_list.ex:230-297`),
which ours reproduces minus the dead "Search....." button and the
LukesMultiSelect (status multiselect had no reducer behind it — dropped,
§14 Q4):

```elixir
|> ScenicWidgets.SpareParts.LukesDropDown.add_to_graph(
  {[
     {"Top priority", {:top_priority, 25}},
     {"All", :all},
     {"This week", :this_week},
     {"This month", :this_month},
     {"Overdue", :overdue},
     {"Newest 20", {:newest, 20}},
     {"Oldest 20", {:oldest, 20}},
     {"Random 20", {:random, 20}},
     {"Needs triage", :needs_triage},
     {"cancelled", :cancelled},
     {"done", :done}
   ], default},                       # default = s.filter || {:top_priority, 25}
  id: :filter_select, translate: {20, 20})
|> ScenicWidgets.SpareParts.LukesDropDown.add_to_graph(
  {[
     {"Default", :default},
     {"Priority (High → Low)", :priority_high},
     {"Priority (Low → High)", :priority_low},
     {"Date (Newest → Oldest)", :date_newest},
     {"Date (Oldest → Newest)", :date_oldest}
   ], s.sort_order || :default},
  id: :sort_select, translate: {480, 20})
|> Scenic.Components.button("New TODO", id: :new_todo, t: {900, 21})
```

Ours adds `Scenic.Components.button("Kanban"/"List", id: :view_toggle, t: {700, 21})`
(label = the OTHER mode). Initial dropdown values from
`TodoStore.get_state()` (ETS read in the renderizer).

**RootScene handlers** (flamelex originals at `todo_list.ex:454-470` routed
through Fluxus; ours go straight to store action fns — that IS the store
line):

```elixir
def handle_event({:value_changed, :filter_select, f}, _from, scene) do
  TodoMe.RadixCache.TodoStore.set_filter(f)
  {:noreply, scene}
end
def handle_event({:value_changed, :sort_select, s}, _from, scene) do
  TodoMe.RadixCache.TodoStore.set_sort(s)
  {:noreply, scene}
end
def handle_event({:btn_pressed, :new_todo}, _from, scene) do
  TodoMe.RadixCache.ViewStore.open_new_todo_dialog()
  {:noreply, scene}
end
def handle_event({:btn_pressed, :view_toggle}, _from, scene) do
  case scene.assigns.view.mode do
    :list -> TodoMe.RadixCache.ViewStore.show_kanban()
    :kanban -> TodoMe.RadixCache.ViewStore.show_list()
  end
  {:noreply, scene}
end
```

Plus the dropdown-open guard relay (T11): `handle_cast({:focus, id}, scene)`
→ `Scenic.Scene.put_child(scene, :todo_list_pane, {:focus, id})`;
and a catch-all `handle_event(_e, _f, scene) → {:noreply, scene}` LAST.

Button events: Scenic's standard button sends `{:click, id}` in scenic 0.11+;
flamelex matched `{:btn_pressed, id}` against this scenic fork — if buttons
don't fire, match `{:click, :new_todo}` instead (check
`R/scenic/lib/scenic/component/button.ex` for the event it sends; write the
clause that matches the fork's actual event, note in DEVIATIONS.md which).

**Done:** spex 03: select "Needs triage" in `:filter_select` (scenic_mcp
`click_element` on the dropdown, then the item) → only "Old idea" remains
visible; select sort "Priority (High → Low)" under "All" → "Water the
plants" (P1) renders above "Read Widgex guide" (P8). Dropdown opening above
the list does not open a TODO's details (the `{:focus,_}` guard).

**Deps:** T10, T11.

---

### T13 — New-TODO modal dialog + create flow

**Build:** the modal overlay (plain primitives + standard Scenic components,
rendered LAST in the root graph = topmost), and the two-store create
choreography from §6.

**Files:** `root_scene_renderizer.ex` (+ `render_new_todo_dialog/3`),
`root_scene.ex` (handlers), spex `04_create_todo_spex.exs`.

**Look at — the original** (`R/flamelex/.../todo_list.ex:505-603`). Geometry
and structure to keep:

```elixir
dialog_width = min(600, overlay_width * 0.8) ; dialog_height = 400
dialog_x = (overlay_width - dialog_width) / 2 ; dialog_y = (overlay_height - dialog_height) / 2

graph
|> Scenic.Primitives.rect({overlay_width, overlay_height},
     fill: {:color_rgba, {0, 0, 0, 180}}, translate: frame.pin.point,
     input: [:cursor_button], id: :todo_dialog_overlay)     # click-outside-to-cancel
|> Scenic.Primitives.rect({dialog_width, dialog_height}, fill: :white,
     stroke: {2, :dark_slate_blue}, translate: {dialog_x, dialog_y})
|> Scenic.Primitives.text("Create New TODO", font_size: 24, font: :ibm_plex_mono, ...)
|> Scenic.Components.text_field(state.new_todo_form.title, id: :new_todo_title,
     width: dialog_width - 40, height: 35, hint: "Enter TODO title...",
     translate: {dialog_x + 20, dialog_y + 100})
|> Scenic.Components.text_field(state.new_todo_form.description, id: :new_todo_description, ...)
|> Scenic.Components.dropdown({[...priorities...], state.new_todo_form.priority},
     id: :new_todo_priority, translate: {dialog_x + 20, dialog_y + 240})
|> Scenic.Components.button("Cancel", id: :cancel_new_todo, theme: :secondary, ...)
|> Scenic.Components.button("Create", id: :create_new_todo, theme: :primary, ...)
```

**Changes:** priority dropdown items are
`{[{"None", nil}, {"High", 1}, {"Medium", 3}, {"Low", 8}], form.priority}`
(D1 — flamelex's `{"High", :high}...` atoms are the scheme we're killing);
render `form_error` in red under the title when non-nil.

Overlay click handling: the overlay rect has `input: [:cursor_button]` and an
id; that event arrives at **RootScene.handle_input/3 with the id as
context** (§10d):

```elixir
def handle_input({:cursor_button, {:btn_left, 1, _, _}}, :todo_dialog_overlay, scene) do
  TodoMe.RadixCache.ViewStore.cancel_new_todo_dialog()
  {:noreply, scene}
end
```

(flamelex wrote `handle_event({:click, :todo_dialog_overlay}, ...)` — a
primitive doesn't send component events; the input path above is the one
that fires. If clicks inside the white dialog rect leak through to the
overlay, give the dialog rect its own `input: [:cursor_button]` +
`id: :todo_dialog_bg` no-op handler so it shadows the overlay.)

**Form field/button events** (component events → `handle_event`, flamelex
originals `todo_list.ex:612-635`):

```elixir
def handle_event({:value_changed, :new_todo_title, v}, _f, scene),
  do: (TodoMe.RadixCache.ViewStore.update_new_todo_form(:title, v); {:noreply, scene})
def handle_event({:value_changed, :new_todo_description, v}, _f, scene),
  do: (... :description ...)
def handle_event({:value_changed, :new_todo_priority, v}, _f, scene),
  do: (... :priority ...)
def handle_event({:btn_pressed, :cancel_new_todo}, _f, scene),
  do: (TodoMe.RadixCache.ViewStore.cancel_new_todo_dialog(); {:noreply, scene})
def handle_event({:btn_pressed, :create_new_todo}, _f, scene) do
  form = scene.assigns.view.new_todo_form
  case TodoMe.Core.Validate.new_todo_form(form) do
    :ok ->
      TodoMe.RadixCache.TodoStore.create_todo(form)
      TodoMe.RadixCache.ViewStore.close_new_todo_dialog()
    {:error, msg} ->
      TodoMe.RadixCache.ViewStore.set_form_error(msg)
  end
  {:noreply, scene}
end
```

(Same button-event caveat as T12: match the fork's actual button event.)

Renderizer note: form text changes republish `:radix_todo_view` → full
rebuild per T10's `layout_changed?` — that recreates the text fields each
keystroke, which loses their internal caret state. **Fix inside the
renderizer**: when only `new_todo_form/form_error` changed (dialog stayed
open), do NOT delete/recreate the two text_fields — text_fields hold their
own text; only re-render the error line via `Scenic.Graph.modify` on
`:dialog_error_text`. If that proves fiddly, alternative: don't publish
per-keystroke at all — keep field contents in RootScene assigns (scene-owned
transient state, D8), and only read them out on Create; then
`update_new_todo_form` is dropped from the ViewStore vocabulary. **Take the
alternative if the first costs more than an hour** — record the choice in
DEVIATIONS.md and the friction in SCENICDIFF_ASSESSMENT.md (this is exactly
a name-stable-reconciliation pain point).

**Done:** spex 04: click "New TODO" → dialog visible ("Create New TODO");
Create with empty title → error text visible, dialog still open; type a
title (scenic_mcp `send_keys` after clicking the title field), Create →
dialog gone, new row visible in list (filter "All" first so it shows).
Esc closes the dialog (T10 keymap).

**Deps:** T12.

---

### T14 — `TodoMe.GUI.Components.TodoDetailsPane` (read-only details + status/priority)

**Build:** the details pane: split-screen right half, title, tile grid
(status/priority/dates), tags, description (read-only until T15);
Escape/close returns to full-screen (already wired in T10's keymap —
`close_details`).

**Files:** `lib/gui/components/todo_details_pane.ex`; renderizer places it
when `selected_uuid != nil`; spex `05_details_spex.exs`.

**Component contract:** args `%{frame: f}`; id `:todo_details_pane`. Init:
hydrate both sources (get → render → push → subscribe, §2). Resolve the
tidbit: `Enum.find(todos.all, & &1.uuid == view.selected_uuid)`; when nil
(deleted underneath us) render "This TODO no longer exists". Re-render on
either snapshot; reset scroll on uuid change (flamelex did:
`new_state = %{new_state | scroll: {0, 0}}`, `todo_details.ex:134-135`).

**Layout — port the tile grid** from `draw_tiles_fn`
(`R/flamelex/.../todo_details_renderizer.ex:372-418`), which is the only
part of that 1150-line module worth keeping, decomposed onto our widgets:

```elixir
grid =
  Widgex.Frame.Grid.new(frame)
  |> Widgex.Frame.Grid.rows([1/4, 1/4, 1/4, 1/4])
  |> Widgex.Frame.Grid.columns([2/3, 1/3])
  |> Widgex.Frame.Grid.define_areas(%{
    left_box: {0, 0, 4, 1},            # Entire left column
    right_top: {0, 1, 1, 1},
    right_upper_middle: {1, 1, 1, 1},
    right_lower_middle: {2, 1, 1, 1},
    right_bottom: {3, 1, 1, 1}
  })
cell_frames = Widgex.Frame.Grid.calculate(grid)
left_box_frame = Widgex.Frame.Grid.area_frame(grid, cell_frames, :left_box)
# ... right_* frames likewise

graph
|> render_data_section(left_box_frame, tidbit)         # description body (T15 makes it editable)
|> render_status(right_top_frame, tidbit)              # tile + status dropdown
|> RoundedTile.draw(%{frame: right_upper_middle_frame,
     line1: "Planned date", line2: Core.Dates.planned_date_string(tidbit) || "Unknown"})
|> RoundedTile.draw(%{frame: right_lower_middle_frame,
     line1: "Due date", line2: Core.Dates.due_date_string(tidbit) || "Unknown"})
|> render_priority(right_bottom_frame, tidbit)         # tile + priority dropdown
```

Above the grid: header (Header1, tidbit title) + `TagsRow.draw(%{frame: ...,
tags: tidbit.tags})`. (Add `*_string/1` helpers to Core.Dates — the memelex
`due_date(t, as: String)` accessor raises on bad data, ours must not.)

**Status dropdown** — port of `render_status`
(`todo_details_renderizer.ex:474-486`): a RoundedTile-style rrect + label +

```elixir
|> ScenicWidgets.SpareParts.LukesDropDown.add_to_graph(
  {[
     {"unknown", nil},
     {"in_progress", "in_progress"},
     {"done", "done"},
     {"blocked", "blocked"},
     {"cancelled", "cancelled"}
   ], tidbit.status},
  id: {:status, tidbit.uuid}, translate: {inner_x + 120, inner_y + 20})
```

**Priority dropdown** — port of `render_priority` (`:508-582`): items
`{"Not assigned", :not_assigned}` + the Fibonacci ladder
`1,2,3,5,8,13,21,34,55,89` (the original went to 610 — cap at 89, nobody
scrolls 15 items; DEVIATIONS-log it), initial =
`default_priority(Core.Query.int_priority(tidbit))` where non-integers →
`:not_assigned` (original `default_priority/1` at `:584-597`).

**Events** (flamelex handled these on the details component,
`todo_details.ex:61-77` — but reached into memelex directly; ours cross the
store line):

```elixir
def handle_event({:value_changed, {:status, uuid}, s}, _f, scene) when is_binary(s) do
  TodoMe.RadixCache.TodoStore.set_status(uuid, s)
  {:noreply, scene}
end
def handle_event({:value_changed, {:status, _uuid}, nil}, _f, scene), do: {:noreply, scene}
def handle_event({:value_changed, {:priority, uuid}, p}, _f, scene) when is_integer(p) do
  TodoMe.RadixCache.TodoStore.set_priority(uuid, p)
  {:noreply, scene}
end
def handle_event({:value_changed, {:priority, _}, :not_assigned}, _f, scene), do: {:noreply, scene}
```

**Done:** spex 05: click "Water the plants" → split view, details show
title + "Status" + "Priority" + "Due date" tiles; change status to "done"
via the dropdown → card in the list turns green (done color) after the
store round-trip; Escape → full-screen list again, selection cleared.

**Deps:** T11 (click path), T08 (tiles). Independent of T12/T13.

---

### T15 — Description view/edit in the details pane

**Build:** the `edit_description?` mode: read-only text ↔ TextField editor
with Save/Cancel.

**Files:** `todo_details_pane.ex`; spex `06_edit_description_spex.exs`.

**Read-only state** (port of `render_data_section`,
`todo_details_renderizer.ex:707-767`): rrect + the body text
(`tidbit.data`, "No data" when nil/""), plus an "Edit" button
(`id: :edit_description`).

**Edit state** (when `view.edit_description?`): replace the text with

```elixir
|> ScenicWidgets.TextField.add_to_graph(
     %{frame: inner_frame, initial_text: tidbit.data || "", input_mode: :direct},
     id: :description_editor)
|> Scenic.Components.button("Save", id: :save_description, ...)
|> Scenic.Components.button("Cancel", id: :cancel_edit, ...)
```

TextField `:direct` mode contract (§10e): it grabs keyboard input while
focused and emits `{:text_changed, id, full_text}`, `{:escape_pressed, id}`,
`{:save_requested, id, text}` (Ctrl+S). Track the latest text in pane
assigns (`description_draft`); handlers:

```elixir
def handle_event({:btn_pressed, :edit_description}, _f, scene),
  do: (ViewStore.set_edit_description(true); {:noreply, scene})
def handle_event({:text_changed, :description_editor, text}, _f, scene),
  do: {:noreply, assign(scene, description_draft: text)}
def handle_event({:btn_pressed, :save_description}, _f, scene) do
  TodoStore.save_description(scene.assigns.view.selected_uuid, scene.assigns.description_draft)
  ViewStore.set_edit_description(false)
  {:noreply, scene}
end
def handle_event({:save_requested, :description_editor, text}, _f, scene) do
  TodoStore.save_description(scene.assigns.view.selected_uuid, text)
  ViewStore.set_edit_description(false)
  {:noreply, scene}
end
def handle_event({:btn_pressed, :cancel_edit}, _f, scene),
  do: (ViewStore.set_edit_description(false); {:noreply, scene})
def handle_event({:escape_pressed, :description_editor}, _f, scene),
  do: (ViewStore.set_edit_description(false); {:noreply, scene})
```

This is the deliberate replacement for flamelex's tidbit_reducer edit
lifecycle (scope line, §4): one boolean + one draft string + explicit
save/discard. Cancel loses the draft by design.

Root-keymap interaction: while the editor is focused, Escape is consumed by
the TextField (`{:escape_pressed, ...}` event) — the RootScene Esc handler
also fires only if the root still gets :key input; both paths end in
`set_edit_description(false)`/`close_details` — make the RootScene Esc
handler check `view.edit_description?` FIRST and only
`set_edit_description(false)` in that case (never close details while
editing). Add that cond branch to the T10 keymap.

**Done:** spex 06: open details → Edit → type text → Save → re-open details
(Esc, click the row again) → new text visible (persisted through memelex);
Cancel discards.

**Deps:** T14.

---

### T16 — Complete & delete affordances

**Build:** "Mark complete" and "Delete" buttons on the details pane
(feature inventory §4a: mark complete, delete = soft-delete).

**Files:** `todo_details_pane.ex` (two buttons in the header row),
spex `07_complete_delete_spex.exs`.

```elixir
def handle_event({:btn_pressed, :mark_complete}, _f, scene) do
  TodoMe.RadixCache.TodoStore.mark_complete(scene.assigns.view.selected_uuid)
  {:noreply, scene}
end
def handle_event({:btn_pressed, :delete_todo}, _f, scene) do
  TodoMe.RadixCache.TodoStore.delete_todo(scene.assigns.view.selected_uuid)
  TodoMe.RadixCache.ViewStore.close_details()   # the tidbit is gone; leave split
  {:noreply, scene}
end
```

No confirm dialog in phase 1 (soft delete is recoverable in the memex;
flamelex had no confirm either). DEVIATIONS-log if you add one.

**Done:** spex 07: mark "Fix the leaking tap" complete → its card turns
green and it drops out of the `{:top_priority, 25}` default filter
(done excluded — Core.Query test already proves the logic; the spex proves
the wiring); delete "Old idea" → row gone, split closed;
`Memelex.My.TODOs.all()` in the seeder's next `ensure_seeded!` run must
re-create it — make the seeder tolerant (it already creates-if-missing).

**Deps:** T14.

---

### T17 — Kanban view

**Build:** `KanbanPane` + view toggle end-to-end: five columns over the SAME
TodoStore snapshot (D3), cards clickable → details.

**Files:** `lib/gui/components/kanban_pane.ex`; renderizer places it for
mode :kanban; spex `08_kanban_spex.exs`.

**Component contract:** like TodoListPane: args `%{frame: f}`, id
`:kanban_pane`, hydrate-render-push-subscribe both sources.

**Rendering:**

```elixir
columns = TodoMe.Core.Kanban.columns(todos.all)          # NOT visible — kanban ignores the list filter (D3)
col_frames = Widgex.Frame.col_split(frame, 5)            # §10a
Enum.zip(columns, col_frames) |> Enum.reduce(graph, fn {{_key, title, items}, col_f}, g ->
  cards = Enum.with_index(items) |> Enum.map(fn {t, i} ->
    {TodoMe.GUI.Components.TodoCard,
     %{tidbit: t, variant: :card, selected?: t.uuid == view.selected_uuid,
       frame: Widgex.Frame.new(%{pin: {4, @header_h + i * (@card_h + 4)},
                                 size: {col_f.size.width - 8, @card_h}})}}
  end)
  TodoMe.GUI.Widgets.KanbanColumn.draw(g, %{frame: col_f, title: title,
    count: length(items), items: cards})
end)
```

`@card_h 60`, `@header_h 28`. Column content beyond the frame height is
scissored off (KanbanColumn's scissor, T08) — per-column scrolling is a
follow-up, note the cap in the column header ("(12)") so hidden cards are
at least counted. Card clicks: TodoCard `cast_parent({:click, tidbit})` —
the parent here is the KanbanPane (cards sit inside KanbanColumn's group,
which is drawn into the pane's graph, so the pane is the component owner):

```elixir
def handle_cast({:click, %Memelex.TidBit{} = t}, scene) do
  TodoMe.RadixCache.ViewStore.open_details(t.uuid)
  {:noreply, scene}
end
```

Opening details in kanban mode → renderizer h_splits content (T10 layout
table): kanban shrinks to the left half, details on the right, mode stays
`:kanban`. Set-status affordance in kanban = the details pane's status
dropdown (D3/§14 Q3).

**Done:** spex 08: click "Kanban" toggle → column headers "Untriaged",
"In progress", "Blocked", "Done", "Cancelled" visible; "Old idea" appears
under Untriaged, "Shipped it" under Done; click a card → details split
opens; change its status to "blocked" → card re-appears under Blocked;
toggle "List" → list view returns.

**Deps:** T08, T09, T10; details interplay needs T14.

---

### T18 — Headless mode verification + public API surface

**Build:** prove the `:headless` contract and freeze the embedding surface.

**Files:** `lib/todo_me.ex` (public façade fns + final boundary exports),
`test/headless_test.exs` (plain ExUnit, runs with `mix test` — the ONE
ExUnit file that starts apps: tag it `@moduletag :headless` and have it
`Application.put_env(:todo_me, :runtime_mode, :headless);
Application.put_env(:memelex, :environment, %{name: "HeadlessTest",
memex_directory: "/tmp/todome_headless_test_memex"});
Application.put_env(:todo_me, :boot_memelex?, true) — headless CAN boot
memelex when told to; then ensure_all_started(:todo_me)`).

Public façade on `TodoMe` (thin delegates, for hosts and IEx):

```elixir
TodoMe.todos()        # TodoStore.get_state().visible
TodoMe.refresh()      # TodoStore.refresh()
TodoMe.create(attrs)  # TodoStore.create_todo/1
TodoMe.sources()      # %{todos: Sources.todos(), view: Sources.view()}  — for host GUIs
```

(A host like flamelex composes GUI differently; what it needs is: boot
`:todo_me` in `:headless` with `boot_memelex?: false` after booting memelex
itself, then subscribe to the two sources and reuse
`TodoMe.GUI.Components.*` in its own scene. Write exactly that recipe into
ARCHITECTURE.md §embedding (T20). Keep `TodoMe.GUI` exports covering the
pane components for that purpose.)

**Done:** headless test asserts: no Scenic viewport process
(`Process.whereis(:main_viewport) == nil`... viewport is registered under
the name only when Scenic runs; assert `Scenic` not started), stores up,
`TodoMe.create(%{title: "from headless", description: "", priority: nil})`
then `TodoStore.sync()` then `TodoMe.todos()` contains it. Standalone spex
suite still green afterwards (config leakage check — the put_envs live only
inside the test's setup/on_exit).

**Deps:** T06, T07. (Do after T17 so the export list is final.)

---

### T19 — Launcher `bin/todome`, release, spex scripts

**Build:** the shell entry point and test-runner scripts.

**Files:** `bin/todome`, `scripts/run_spex.sh`, `scripts/run_spex_quiet.sh`,
`rel/env.sh.eex` (+ `releases:` already in mix.exs from T01).

**bin/todome:** copy `R/quillex/bin/qlx` wholesale and adapt — it is 224
lines of carefully-commented bash whose behaviors (detach via
setsid/nohup, log to `~/.local/state/<app>/`, MIX_ENV=dev source-run vs
packaged release, stale-build warning, port-already-running check) are all
wanted. Substitutions:
- `quillex` → `todo_me` (release paths `_build/prod/rel/todo_me/bin/todo_me`),
  `qlx` → `todome`, log dir `.../todome/todome.log`.
- Port check: `/dev/tcp/127.0.0.1/9995` (our dev scenic_mcp port, T01) with
  the same "already running" message.
- Drop the `QLX_TARGET`/`QLX_CWD` file-argument block (lines 78-103) — a
  TODO app takes no path argument; keep `-f/--foreground`, `--rebuild`,
  `--help`.
- Keep the `require_mix` asdf-shim fallback verbatim.

**rel/env.sh.eex:** copy `R/quillex/rel/env.sh.eex` (it switches
distribution off — read its comment; same reasoning applies).

**scripts/run_spex.sh:** copy `R/quillex/scripts/run_spex.sh` (quoted §12 /
read in full at the path). Adaptations: `QUILLEX_LOCAL_DEPS` →
`TODOME_LOCAL_DEPS`; the window-pinner block needs `tools/window_pinner` —
copy `R/quillex/tools/` (window_pinner source + Makefile) too, or if that
tool doesn't copy cleanly, guard it out and note in DEVIATIONS.md. Keep:

```bash
JSONL="${SPEX_JSONL:-/tmp/todome_spex_failures_$(date +%Y%m%d_%H%M%S).jsonl}"
MIX_ENV=test SCENIC_LOCAL_TARGET=glfw mix spex --jsonl="$JSONL" "$@"
```

`run_spex_quiet.sh`: copy quillex's (filters output; read it when copying).

**Done:** `bin/todome --rebuild` builds the prod release and launches the
app detached (window appears; `~/.local/state/todome/todome.log` exists);
`bin/todome` a second time while dev instance runs → refuses politely (only
in dev mode; prod release has no port check — fine, matches qlx).
`scripts/run_spex.sh` runs the whole suite green.

**Deps:** everything GUI (run last with T20).

---

### T20 — Documentation set + assessment finalization

**Build:** the doc deliverables (kickoff §10). The valuable content is
reasoning, not restated code.

**Files:** `ARCHITECTURE.md`, `TodoMe-BasePrompt.md`, `AGENTS.md`,
`README.md`, `CHANGELOG.md`, finalize `SCENICDIFF_ASSESSMENT.md`; review
`DEVIATIONS.md` into a short "what the plan got wrong" appendix inside
ARCHITECTURE.md.

- **ARCHITECTURE.md** — model on `R/quillex/ARCHITECTURE.md` (read it whole;
  its section set: runtime ownership, ASCII topology diagram with the store
  line, the hot path, a state-change walkthrough, the three properties,
  store inventory table, reuse story). Ours must contain: the topology
  diagram (RootScene/panes ↔ TodoStore/ViewStore ↔ memelex + EventBus back
  edge), the "click a card" and "change status" walkthroughs, the store
  inventory table (§5 of this plan, updated to reality), WHY two stores and
  not one/three, the embedding recipe (T18), and the invariants + what
  breaks if violated (§2 rules restated against real module names).
- **TodoMe-BasePrompt.md** — model on `R/quillex/Quillex-BasePrompt.md`
  (section list: Project Overview / Local Dependency Ecosystem + dirs /
  Key Dependencies / Development Philosophy / Architecture Overview / Key
  Modules table / State Ownership / Process Model / Feature list / Data
  Format (TidBit + meta conventions, D1/D2!) / Input Flow / Testing /
  Configuration (env vars TODOME_MEMEX_DIR etc.) / Common Tasks / Quick
  Reference file table / Running).
- **AGENTS.md** — model on `R/quillex/AGENTS.md`: structure, build/test
  commands (`mix compile`, `mix test --no-start`, spex invocation, the glfw
  requirement), style, THE STATE ARCHITECTURE RULES (§2, with our store
  names), the Scenic gotchas that actually bit during the build (harvest
  from DEVIATIONS/SCENICDIFF logs — z-order, double input, catch-all
  handle_info, text-field recreation from T13).
- **README.md** — what it is, install/run (`bin/todome`, env vars for
  pointing at a real memex), test instructions, the memelex path-dep caveat
  (§14 Q1), upstream-extraction candidate list (§13).
- **CHANGELOG.md** — one 0.1.0 entry summarizing the build.
- **SCENICDIFF_ASSESSMENT.md** — finalize per kickoff §4c: for each logged
  friction point, one paragraph: where the quillex pattern cost, whether
  ScenicDiff's rebuild-and-reconcile would have dissolved it, and a closing
  judgement paragraph on adopting ScenicDiff family-wide. Short.

**Done:** docs exist, are accurate against the shipped code (spot-check every
module name and command), CHANGELOG written, `git log` tells a reviewable
story.

**Deps:** all previous (docs are written AS YOU GO per kickoff §10 — this
ticket is the final pass, not the first draft; every earlier ticket that
establishes an invariant should already have dropped a stub note into the
relevant doc).

---

## 16. Order, parallelism, checkpoints

Strict order with the listed deps; safe parallel pairs: (T04‖T03), (T06‖T07),
(T08→T09 while T10 skeleton), (T14‖T12/T13), (T18‖T19).

**Checkpoint A — after T03 (boot):** standalone window opens; headless boots
without viewport; memelex round-trips a TODO in iex; fresh memex dir
auto-created. If memelex fails to compile/boot against this app's dep set,
STOP and resolve (§14 Q1) before building anything on top.

**Checkpoint B — after T07 (backend complete):** the full §6 action
vocabulary drives real memex changes from iex with no GUI; external writes
publish fresh snapshots (EventListener). `mix test --no-start` green.

**Checkpoint C — after T13 (list MVP):** launch → see TODOs → filter → sort →
scroll → create via dialog. Spex 01–04 green. This is the "it is a usable
TODO list" line.

**Checkpoint D — after T17 (feature complete):** details, edit, complete,
delete, kanban all work; spex 01–08 green; `mix format` + boundary clean.

**Checkpoint E — after T20 (deliverable):** run_spex.sh full suite green,
`bin/todome` launches the release, docs accurate, SCENICDIFF_ASSESSMENT and
DEVIATIONS complete. Tag `v0.1.0`.
