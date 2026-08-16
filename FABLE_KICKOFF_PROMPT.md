# Kickoff Prompt — `dateme_todome_dumpme`

You are building a new Elixir + Scenic TODO-list application from an empty
repository. Read this whole document before you touch anything.

## 0. The experiment

This project is a deliberate attempt to **one-shot a whole application**: plan
it completely, then implement it in one continuous pass, and use the result as
a measurement of how well that works. That framing has consequences for how you
work:

- **Plan first, and stop.** Produce a complete implementation plan and get it
  signed off before writing application code. A plan that turns out to be wrong
  halfway through is the failure mode we are measuring; front-load the reading
  and the thinking so the plan is right.
- **The plan is a deliverable, not a warm-up.** It should be specific enough
  that someone else could execute it: module names, file paths, store
  inventory, the source atoms, the action vocabulary, the order of work.
- **Do not discover the architecture as you go.** The architecture already
  exists in a sibling project (quillex). Your job is to apply it, not invent it.
- **Ask rather than guess.** There is a list of open questions at the end.
  Anything ambiguous that would be expensive to unwind — raise it in the plan
  rather than picking silently.

## 1. What this is

A standalone TODO-list desktop app, written in Elixir, rendered with
[Scenic](https://github.com/ScenicFramework/scenic), backed by a personal memex
(memelex) for storage.

**About the name**: the repo is called `dateme_todome_dumpme` as a joke — a riff
on the title of a musical ("Date Me, Do Me, Dump Me"). It does **not** imply
three features. There is no dating feature and no "dump" feature. It is a TODO
list. Do not design for a triad.

**The app is called TodoMe.** OTP application `:todo_me`, module namespace
`TodoMe`, launcher `bin/todome`. The repo directory keeps its silly name; the
application does not inherit it.

The functionality we want is, near enough, what already exists in flamelex's
TODO views (inventoried in §4), plus the option of a **kanban board** view over
the same data.

## 2. The constellation — reference repositories

These repos are **read-only references**. Do not modify them. Read them.

| Path | What it is | Why you care |
|---|---|---|
| `/home/jedi/Telamon/telamon-home-backup/workbench/flx/quillex` | Text editor. **The house architectural pattern.** | This is the shape your app must take. |
| `/home/jedi/Telamon/telamon-home-backup/workbench/flx/flamelex` | Larger IDE-ish app. Contains the existing TODO implementation. | This is the *feature set* you are re-implementing. |
| `/home/jedi/Telamon/telamon-home-backup/workbench/flx/memelex` | The personal memex — TidBits, wiki, sqlite backend. | This is your **data layer**. |
| `/home/jedi/Telamon/telamon-home-backup/workbench/flx/scenic-widget-contrib` | Widget library + Widgex layout (`Frame`, `Scrollable`). See `WIDGEX_GUIDE.md`. | Where generic components belong. |
| `/home/jedi/Telamon/telamon-home-backup/workbench/flx/spex` | SexySpex — BDD test framework driving a live Scenic app. | How this gets tested. |
| `/home/jedi/Telamon/telamon-home-backup/workbench/flx/scenic_mcp_experimental` | MCP bridge for driving/inspecting a running Scenic app. | Test tooling. |
| `/home/jedi/Telamon/telamon-home-backup/workbench/flx/scenic`, `.../scenic_driver_local` | Forked Scenic + window driver. | Path/git deps. |
| `/home/jedi/Telamon/telamon-home-backup/workbench/flx/todo_app` | A **working standalone Scenic todo app** built on `scenic_diff`. Small (~1000 lines) but real: filters, add, toggle, delete. | A second, more recent take on the same problem. Read it (§4c). Do not scaffold from it. |
| `/home/jedi/Telamon/telamon-home-backup/workbench/flx/scenic_diff` | Declarative render layer for Scenic. | Used by `todo_app`; not used by quillex. See §4c. |

Note that these live under a *backup* path. The live workbench
(`/home/jedi/workbench/flx/`) currently contains only this repo — sibling
checkouts are not there. That affects dependency resolution; see §11.

## 3. Read these first, in this order

Do this before writing the plan. Do not skim.

1. `quillex/ARCHITECTURE.md` — the topology, the store line, the hot path.
   This is the single most important document.
2. `quillex/Quillex-BasePrompt.md` — the same picture in prose, plus the
   working conventions across the constellation.
3. `quillex/AGENTS.md` — especially **State Architecture — RadixCache stores**
   and **Scenic Rendering Patterns** (the z-order full-rebuild rule).
4. `quillex/lib/app.ex` — the `:standalone` / `:headless` runtime-mode contract.
5. `quillex/lib/quillex.ex` — the root `Boundary` declaration and how exports
   are reasoned about.
6. `quillex/lib/gui/radix_cache/` — `sources.ex`, `supervisor.ex`,
   `pane_store.ex`, `view_store.ex`. This is the store pattern in the flesh.
7. `quillex/mix.exs` — the `constellation_dep/5` pinned-git-vs-local-path
   scheme, the boundary compiler, the spex compiler.
8. `scenic-widget-contrib/WIDGEX_GUIDE.md` — `Widgex.Frame` layout, splits,
   the `Scrollable` macro.
9. `todo_app/lib/gui/scenes/root/root_scene.ex` — read the **moduledoc** in
   full before the code (§4c).
10. The flamelex TODO implementation and the memex GUI beneath it (§4a–§4d),
    then the memelex API (§5).

## 4. What to port — the feature inventory

**There are two existing todo GUIs.** The advanced one is in flamelex (§4a/§4b)
— that is the feature reference. There is also a smaller standalone one in
`todo_app` (§4c) worth reading for a different reason.

The flamelex implementation is at
`flamelex/lib/gui/components/memex/my_todos/` (~2400 lines), but it does **not
stand alone** — it is built on the wider memex GUI (§4d). Read that section
before you scope the work.

### 4a. `checklist/` — the TODO list view (`Flamelex.GUI.Component.TODOlist`)

State (`todo_list_state.ex`): `list`, `selected`, `scroll`, `turbo_scroll?`,
`filter`, `sort_order`, `creating_new_todo?`, `new_todo_form`.

Behaviour worth carrying across:

- Scrolling list of TODO items, with a **turbo scroll** modifier (hold Shift →
  faster scroll). See the `@left_shift` / `@left_shift_up` handling in
  `todo_list_user_input_handler.ex` and the `:cursor_scroll` cast in
  `todo_list.ex`.
- **Filter dropdown**, backed by `Memelex.My.TODOs.all(filter: ...)`. The
  default filter is `{:top_priority, 25}`.
- **Sort dropdown**: `:default`, `:priority_high`, `:priority_low`,
  `:date_newest`, `:date_oldest`.
- **New TODO dialog**: modal overlay with title / description / priority
  fields, cancel and create buttons; creates via `Memelex.My.TODOs.new/1`.
- **Click a TODO → open details**, which switches the layout to split-screen.
- Mark complete, delete (soft-delete via `deleted?` + `deleted_at`).
- Empty-state rendering when the list is empty.
- Title bar, tools bar, list area — laid out as three `Widgex.Frame`s.
- The scrolling list itself is `ScenicWidgets.VerticalList` (aliased `VList`)
  from scenic-widget-contrib, fed a list of `{Component, args}` tuples plus a
  scroll offset. **This widget already exists — reuse it, do not rebuild it.**
- Each row is **not** bespoke: it is a `NeoHyperCard` component (§4d).

### 4b. `todo_hypercard/` — the TODO detail view (`Flamelex.GUI.Component.TODOdetails`)

State (`todo_details_state.ex`): `tidbit`, `scroll`, `edit_description?`.

Rendering (`todo_details_renderizer.ex`, ~1150 lines) covers:

- **Status** tile, **priority** tile, **due date** tile (rounded tiles).
- A **timeline** rendering.
- The **data section** — the TODO's body text, with a view/edit mode toggle
  (`edit_description?`).
- Escape closes details and returns to full-screen list.

### 4c. `todo_app` — the other existing todo GUI

`/home/jedi/Telamon/telamon-home-backup/workbench/flx/todo_app` is a separate,
more recent, **working** standalone Scenic todo app. It is small (~1000 lines,
one commit: "Initial commit: Todo app using ScenicDiff + function components")
but it is not a skeleton. `lib/gui/scenes/root/root_scene.ex` (373 lines) does:

- All / Active / Done **filter bar** with active-state highlighting.
- **Add a TODO** by typing — a keyboard `input_buffer` committed on Enter,
  with backspace handling.
- **Toggle complete** via a checkbox, **delete** per row, **clear completed**.
- Live re-render on viewport reshape; a `LiveClock` process component.

Read it for **three specific things**, all documented in its root scene's
moduledoc, which is unusually good:

1. **Function components vs process components.** `TodoItem` is a stateless
   function component (`add_to_graph/3`, no process); `LiveClock` is a process
   component. The moduledoc explains when each is correct. This is directly
   relevant to rendering hundreds of todo rows and kanban cards.
2. **The double-input-delivery gotcha.** If you put `input: :cursor_button` on
   a primitive *and also* call `request_input(scene, [:cursor_button])`, every
   click is delivered twice. Use `request_input` only for non-positional input
   (`:key`, `:codepoint`, `:viewport`). This will bite you otherwise.
3. **ScenicDiff.** A declarative render layer: write a pure `render/N` that
   rebuilds the graph from scratch and call `ScenicDiff.push(scene, graph)`
   instead of `push_graph`. It assigns deterministic component names so
   `manage_children` matches processes across renders, meaning components
   survive re-renders rather than being recreated.

**Do not scaffold from it**, and note two caveats. Its data model is local and
simple (`%{todos: [], filter: :all}` with a `completed` boolean) — **not**
TidBit-backed, so its domain logic does not transfer. And its README points at
`docs/RENDERIZER_PATTERN.md`, which does not exist in the repo.

**On ScenicDiff — the decision is already made: do not use it here.** Build on
quillex's pattern (§6). This is not a judgement that ScenicDiff is worse. It
attacks the same recreation-churn problem that quillex handles with `put_child`
on surviving children plus the delete-all-and-rebuild z-order rule (§6.6,
§6.7), and it arguably attacks it better — if every render rebuilds the whole
graph and reconciliation is name-stable, then components survive *and* z-order
is correct by construction, which would dissolve both of quillex's workarounds.

It is excluded for two reasons that are about this project, not about its
merits:

1. **This build is a measurement** (§0). Introducing an unproven-at-scale
   rendering layer runs a second experiment on top of the first. If the
   one-shot goes badly, the result becomes uninterpretable — method failure and
   library failure are indistinguishable.
2. **It has not been exercised at this scale.** `todo_app` is ~1000 lines with
   a flat list. This app has a modal dialog, dropdowns with real z-order
   requirements, a split-screen layout and a kanban board.

**But it is a live candidate for the whole family, so collect evidence.** As
you build, keep a running note of every place quillex's rendering pattern costs
you: each delete-all-and-rebuild you are forced into, each `put_child` you have
to plumb by hand, each z-order bug, each component you kill and recreate when
you would rather have updated it. Deliver that as a short
**`SCENICDIFF_ASSESSMENT.md`** at the end: where the pattern hurt, and your
judgement on whether ScenicDiff would have helped there.

Do **not** build an abstraction layer to keep the two swappable. That is
speculative generality and it will cost more than it saves. Write the friction
down; do not engineer around it.

### 4d. The memex GUI the TODO views sit on

This is the part that makes "just port `my_todos/`" misleading. The whole
`flamelex/lib/gui/components/memex/` tree is **~7300 lines**, and the TODO
views depend on it:

- **`hyper_line/neo_hypercard.ex`** (187) — `NeoHyperCard`. **Every row in the
  TODO list is one of these.** It takes a `%Memelex.TidBit{}` and a
  `Widgex.Frame`, renders title + priority badge + status text, colours the
  card by TidBit state (`calc_fill_color/1`), handles its own click, and
  supports a `selected?` flag. Porting the list means porting this.
- **`hypercard/`** (~1600 incl. a 1058-line renderizer and
  `hypercard_render_fns.ex`) — the general TidBit card. `TODOdetails` lives in
  a directory literally called `todo_hypercard/` because the detail view is a
  specialisation of the hypercard. Note `hypercard_reducer.ex`,
  `hypercard_mutator.ex` and `hypercard_user_input_handler.ex` are **empty
  files** — the logic never got factored out.
- **`tidbit/tidbit_reducer.ex`** (251) — this is where the **real edit
  lifecycle** lives, not in the todo reducers: `:edit_tidbit`, `:open_tidbit`,
  `:set_gui_mode`, `:discard_changes`, `:save_tidbit`, `:close_tidbit`,
  `:delete_tidbit`, `:move_tidbit_focus`, `:move_cursor`. If you want editing
  to work properly, **this is the module to study**, and the
  edit → dirty → save-or-discard state machine in it is the thing to get right.
- **`tag/tag.ex` + `tag/tags_box.ex`** (23 + 83) — tag rendering. TODOs are
  tag-defined (`#TODO`), so tags are not optional decoration.
- **`sidebar/memex_sidebar.ex`** (328) — memex navigation chrome.
- **`rapid_selector/`** (~1900, incl. an 867-line `story_river.ex`, a 367-line
  reducer, a 324-line lens, a 256-line collections mantel) — the browse/select
  machinery for moving through TidBits.

**Scoping call you must make in the plan**: how much of this comes across.
Rows and the edit lifecycle (`NeoHyperCard`, `tidbit_reducer`, tags) look
load-bearing for the feature set in §4a/§4b. `rapid_selector` and the sidebar
look like flamelex's general memex browser rather than todo functionality.
State your line and justify it — do not quietly port everything, and do not
quietly port nothing and discover the list has no rows.

Two directories are **empty** — `lib/fluxus/apps/memex/` and
`lib/gui/components/calendar/` contain no code. Do not go looking for a
calendar implementation there.

### 4e. Plus, new

- A **kanban board view** over the same TODOs, grouped by status (the memelex
  statuses are `in_progress`, `blocked`, `done`, `cancelled` — plus untriaged).
  Design the store so that list / kanban are **two renderings of one store**,
  not two stores. Card drag-to-column can be a later phase; getting the read
  model and the "set status" action right is the phase-1 goal. Note that a
  kanban card and a `NeoHyperCard` are close cousins — one component,
  parameterised, is likely the right answer.

Treat this inventory as *what the app does*, not *how it is written*. You are
re-implementing, not copy-pasting — see §7.

## 5. The data layer — memelex

**Decision already made: depend on memelex directly.** Do not vendor a
memex-lite, do not invent a storage behaviour. `Memelex.TidBit` is the TODO
struct and `Memelex.My.TODOs` is the API.

### `Memelex.TidBit` (`memelex/lib/structs/memex_concepts/tidbit.ex`)

Modelled on TiddlyWiki's tiddler. Enforced keys: `uuid`, `title`, `created`,
`creator`, `modified`, `modifier`. Also: `data` (body text), `type`, `tags`,
`links`, `backlinks`, `status`, `history`, `deleted?`, `deleted_at`, `meta`.

A TODO is **any TidBit tagged `#TODO`**. Priority, due date and planned date
live in `meta` as a list-wrapped map, e.g.
`meta: [%{"priority" => 1, "due_date" => ~D[...]}]`. Priority is an integer
where **lower means more important** (1 is the top). Status is a string on the
struct: `"in_progress"`, `"blocked"`, `"done"`, `"cancelled"`.

### `Memelex.My.TODOs` (`memelex/lib/api/my_todos.ex`)

The API surface you should be building against:

- `new/1`, `new/2`, `add/1` — creation (title-only, or a params map).
- `all/0`, `all/1` with `filter:` — `:all`, `:done`, `:cancelled`,
  `:needs_triage`, `:overdue`, `:this_week`, `:this_month`, `{:newest, n}`,
  `{:oldest, n}`, `{:top_priority, n}`, `{:random, n}`; also `tagged:`/`tags:`.
- `filter/2` — `:in_progress`, `:this_week`, `:this_month`, `:next_month`,
  `:action_date_passed`.
- `set_status/2`, `set_priority/2`, `set_due_date/2`, `set_planned_date/2`,
  `schedule_this_week/1`, `mark_complete/1`.
- `set_description/2`, `append_description/2`, `add_note/2`, `add_action/2`,
  `log/2` (appends to TidBit history).
- `find/1`, `update/2`, `list/0`, `random/0`.

### Known problems in memelex — read before you build on it

- `Memelex.My.TODOs.selected/0` and `current/0` return `nil` with a TODO
  comment: they were reaching into flamelex's GUI radix state. **Selection is
  GUI state and belongs in your app's store**, not in memelex. Do not
  re-establish that back-reference.
- `all/1`'s filter clauses are inconsistent about where they read priority
  from — some pattern-match `meta: [%{"priority" => p}]` directly, some use
  `Memelex.TidBit.priority/1`. Use the accessor.
- Date handling is messy — `make_datetype/1` exists to paper over `Date` vs
  `DateTime` vs ISO8601 strings stored inconsistently. Expect to normalise at
  your app's boundary.
- Some filters `raise` on unrecognised date shapes. Decide deliberately whether
  a malformed TidBit should crash the store process (let-it-crash, supervisor
  restarts) or be filtered out with a log. Say which in the plan.

If a fix genuinely belongs in memelex, propose it — but flag it, do not fold
memelex refactors silently into this build.

### Booting memelex

memelex is a full OTP application with a heavy dependency list (ecto_sqlite3,
nx, openai, event_bus, timex). It has an existing embedding precedent worth
copying: `memelex/lib/app.ex` reads
`Application.get_env(:memelex, :started_by_flamelex?)` and, when set, skips
starting its own event listener because the host handles events. Flamelex takes
memelex as `runtime: false` and boots it explicitly so it can set config first
(see `flamelex/mix.exs` and `flamelex/lib/flamelex_app.ex`).

You will need the same control. Note that the existing flag is
flamelex-specific by name; generalising it (e.g. `:embedded?` / `:started_by`)
is a reasonable change to make.

Also note `EventBus.register_topic(:memelex)` is registered at runtime
precisely because a host may have already started EventBus. Your standalone
boot must not double-register.

## 6. The architecture you must build — the house pattern

Summarised here so you know the target while reading; `quillex/ARCHITECTURE.md`
is authoritative.

**RadixCache**: redux-style GenServer stores, one per *data domain*, each
publishing full state snapshots on a retained `Scenic.PubSub` source.

The rules, non-negotiable:

1. **The store line is absolute.** Everything crossing it is either a
   *semantic action* (frontend → backend, always a `cast`) or a *state
   snapshot* (backend → frontend). **Raw input never crosses.** Keyboard
   handling is a frontend keymap that translates input into actions; the
   backend must never learn which keybinding produced an action.
2. **Process tree = pub/sub topology.** One GenServer owns exactly one retained
   source and funnels every mutation through exactly one `publish` commit
   point. The process *is* the topic.
3. **The GUI holds no long-lived state.** Components hydrate from ETS at init
   (`Scenic.PubSub.get/1` is instant; `subscribe/1` re-delivers the retained
   value, so nothing can be missed), self-update on publishes, and may be
   killed at any time.
4. **Source atoms are minted in exactly one module** (quillex:
   `Quillex.RadixCache.Sources`). Nowhere else.
5. **Never add a catch-all `handle_info({{Scenic.PubSub, _}, _}, ...)` above
   the specific `:data` clauses.** It silently swallows store updates. This is a
   known, repeated footgun in this codebase family.
6. **Parents message surviving children** (`put_child`, e.g. `{:set_tabs, …}`)
   rather than delete-and-recreate. Recreation churn was the historical source
   of most test flakiness.
7. **Z-order**: when a layout change requires component recreation, delete
   *all* siblings and rebuild bottom-to-top. See `quillex/AGENTS.md`. Relevant
   here because of the filter/sort dropdowns and the new-TODO modal.

Naming: quillex calls this `RadixCache`. Use the same name here for
consistency. (The name is under discussion — "fluxusradix", "panestore" have
been floated — so keep it in one namespace so a rename is cheap.)

Your job in the plan is to work out **what the data domains are** for a TODO
app and therefore what the store inventory is. Do that thinking explicitly and
justify it. Things to reason about: the TODO collection and its
filter/sort/query, the selected TODO and its detail/edit state, the view state
(which view is active — list or kanban — plus dialog and dropdown flags), and
where the memex read/write actually happens.

## 7. What to leave behind

flamelex's TODO code is the feature reference, **not** the code reference. It
predates the house pattern. Specifically, do not carry across:

- **The single global `RadixState` god-struct.** flamelex threads one
  `%RadixState{}` through everything and mutates it with
  `put_in(rdx, [:apps, :todo_list, :filter], f)`. Replace with per-domain
  stores and their action functions.
- **`{:radix_state_change, %{apps: %{todo_list: state}}}` broadcasts.** Every
  component receives every state change and pattern-matches out its slice.
  Replace with retained per-source `Scenic.PubSub` subscriptions.
- **The layer system** (`Flamelex.GUI.Layers.Layer01.Mutator.set_layout/2`,
  `set_active_apps/2`). That is flamelex's window manager. This is a standalone
  app; express list-vs-split-vs-kanban as your own view state.
- **Business logic in reducers.** `todo_list_reducer.ex` builds
  `todo_params` maps, calls `Memelex.My.TODOs.new/1`, hand-patches
  `todo.meta` to set status, and calls `Memelex.My.Wiki.save/1` — all inline in
  a reducer clause. Push that behind a clean core module.
- **The 1150-line renderizer.** `todo_details_renderizer.ex` is one module
  doing background, tiles, timeline, status, priority, due date and the data
  section. Decompose it.
- **Validation nihilism.** `todo_list_mutator.ex` has a comment explaining that
  filter validation was removed everywhere so an invalid filter propagates into
  `My.TODOs` and crashes there. Decide a real policy and write it down.
- Commented-out dead code, `IO.puts` debugging, and `Logger.warn` (deprecated —
  it is `Logger.warning`).

## 8. Standalone and embedded

Build **both**, but the **standalone app is what must actually work**. Embedded
is a shape you must not preclude, not a milestone you must hit.

Follow quillex's contract exactly (`quillex/lib/app.ex`):

```elixir
config :your_app, runtime_mode: :standalone   # or :headless
```

- `:standalone` owns the Scenic viewport, the window, the root scene, working
  directory adoption, and decides when the runtime stops.
- `:headless` starts the stores and backend only. The host owns VM lifetime and
  the viewport, and composes your components into its own scene.
- An unknown mode raises `ArgumentError` at boot.
- Resolve `Mix.env()` at *compile* time where needed — Mix does not exist
  inside a release.

The embedded consumer is flamelex, which today embeds quillex, memelex, glyphex
and merlinex this way (`runtime: false` deps, booted explicitly). Design the
public surface so flamelex could do the same with this app. Mirror quillex's
approach of a small public API module with `Ref`/`Snapshot`-style value types
for external consumers, rather than exposing GenServer state.

## 9. Boundaries and extraction

Two related goals, both explicit asks:

**Compile-time boundaries.** Use the `boundary` library, as quillex and memelex
both do: `compilers: [:boundary] ++ Mix.compilers()` in `mix.exs`, a root
`use Boundary, top_level?: true, deps: [], exports: [...]` on the top-level
module, and child boundaries where the internal seams are. Read
`quillex/lib/quillex.ex` for how exports are reasoned about — exports are
*architectural visibility rules between boundaries*, and are not automatically
a promise of a stable public API. Say in the plan what your boundaries are and
why, before the code exists.

**Component extraction.** A live goal of this project is producing reusable
Scenic components. The strongest candidate is already identified: **the TidBit
card** (`NeoHyperCard`, §4d) is a generic "render a TidBit as a clickable card
in a frame" widget that flamelex, this app and any future memex UI all want,
and it is currently trapped in flamelex. A kanban card is the same component
with different props. Beyond that: a scrollable card list (though check
`ScenicWidgets.VerticalList` first — it may already do this), a kanban column,
a status pill, a date tile, a dropdown, a modal form. The default should be
that these belong in `scenic-widget-contrib`, parameterised
against the *pattern* (a source + a dispatch target), not against this app.
`ScenicWidgets.TextField` in `:store_backed` mode is the reference for how that
is done: it takes any `Scenic.PubSub` source publishing conforming snapshots
and any cast target for `{:action, [...]}`.

You cannot commit to those repos in this session unless told otherwise, so:
**identify extraction candidates in the plan**, build them in this repo behind
a clean interface if that is faster, and list what should be upstreamed.

## 10. Deliverables

### Code
- A working standalone Scenic TODO app: launches, reads TODOs from memelex,
  renders the list, filters, sorts, opens details, creates, edits, completes,
  deletes.
- Kanban view over the same store.
- `:headless` mode that starts cleanly with no viewport.
- A launcher script in `bin/` following quillex's `bin/qlx` pattern.

### Documentation — write these as you go, not at the end
Mirroring quillex's set, because that set is what made quillex legible:

- **`ARCHITECTURE.md`** — the topology, with ASCII diagrams in the style of
  `quillex/ARCHITECTURE.md`: the store line, the hot path, a state-change walk-
  through, the store inventory table, and the properties that make it work.
- **`<AppName>-BasePrompt.md`** — the living reference doc fed to every future
  session. Model it on `Quillex-BasePrompt.md`: project overview, the local
  dependency ecosystem, architecture overview, key modules table, state
  ownership, process model, feature list, data format, input flow, testing,
  config, common tasks, and a quick-reference file table.
- **`AGENTS.md`** — repository guidelines: structure, build/test commands,
  style, testing, the state-architecture rules, and the Scenic rendering
  gotchas that bit you.
- **`README.md`** — what it is, how to install and run it.
- **`CHANGELOG.md`**.
- **`SCENICDIFF_ASSESSMENT.md`** — the rendering-friction log described in §4c.
  Short. Evidence for a later, separate decision about the whole family.

Documentation that merely restates the code is worthless. The valuable content
is the *reasoning*: why these stores and not others, what the invariants are,
what breaks if you violate them, and what you tried that did not work.

### The plan
Written before any of the above. See §13.

## 11. Dependencies

Follow quillex's `constellation_dep/5` pattern in `mix.exs`: **pinned git
revisions are the default** so a fresh clone of this repo alone builds, with an
env-var switch (quillex uses `QUILLEX_LOCAL_DEPS=1`) to build against sibling
checkouts when working across repos.

Expected deps: the scenic fork, scenic_driver_local, scenic_widget_contrib,
memelex, `sexy_spex` and `scenic_mcp` (dev/test only), plus the usual
`elixir_uuid`, `font_metrics`, `truetype_metrics`, `struct_access`, `jason`,
`boundary`, `nimble_options`, `elixir_make`.

**Practical problem to solve in the plan**: the sibling repos are not in
`/home/jedi/workbench/flx/` — they are under
`/home/jedi/Telamon/telamon-home-backup/workbench/flx/`. Local-path dep mode
therefore needs either sibling checkouts/symlinks in the live workbench or a
configurable base path. Say how you intend to handle it; do not create
symlinks or clone repos without asking.

## 12. Testing

- **ExUnit** for core logic — filtering, sorting, the TidBit ↔ view-model
  mapping, store reducers. These should be testable with no viewport.
- **SexySpex** for behaviour against a live app, in `test/spex/`, numbered as
  quillex does (`01_app_launch_spex.exs`, `02_...`). Spex drive the running app
  through `scenic_mcp` (`send_keys`, `take_screenshot`, `inspect_viewport`,
  `click_element`, `find_clickable_elements`).
- Spex require `SCENIC_LOCAL_TARGET=glfw` (cairo-gtk is broken for spex).
  quillex wraps this in `scripts/run_spex.sh` / `run_spex_quiet.sh`, which also
  pin windows to the current desktop. Build the equivalent here.
- Tests must not use the programmatic API as a fallback for a failed UI
  gesture — that is how a green suite hides a broken app.
- Memelex-backed tests need an isolated memex environment. Work out how (see
  `memelex/config/`, `flamelex/config/test.exs`) and state it in the plan.

## 13. Process — do this, in this order

1. **Read** everything in §3.
2. **Write the plan** to `PLAN.md` in this repo. It must contain, at minimum:
   - The store inventory: each store, its source atom, what it owns, and the
     justification for the domain split.
   - The action vocabulary crossing the store line.
   - The frontend component tree, and which store each component subscribes to.
   - The boundary layout.
   - The memelex integration points and the boot sequence for both runtime
     modes.
   - The extraction candidates for `scenic-widget-contrib`.
   - The file/directory layout.
   - An ordered work plan with checkpoints.
   - Explicit open questions and the assumptions you are making.
3. **Stop and get the plan reviewed.** Do not start implementing.
4. **Then implement**, in one pass, following the plan, writing the docs as you
   go, keeping `mix format` clean and the boundary compiler quiet.
5. Note deviations from the plan as they happen, with the reason. That record
   is part of what this experiment is measuring.

## 14. Open questions — raise these in the plan, do not guess

1. **How much of the memex GUI comes across?** (§4d.) Your proposed line, with
   justification — specifically on `NeoHyperCard`, `tidbit_reducer`, tags,
   sidebar and `rapid_selector`.
2. **`RadixCache` naming.** Keep it (consistent with quillex) or adopt one of
   the alternatives under discussion?
3. **Priority model.** memelex uses integers where lower = more important, but
   flamelex's new-TODO form uses `:low | :medium | :high` atoms written into
   `meta` as strings — two incompatible schemes over the same field. Which
   wins? This affects sorting, the create dialog, and existing data.
4. **Kanban columns.** Group by `status`? Where do untriaged TODOs (no status)
   and TODOs with a priority but no status go? Is drag-and-drop in phase 1?
5. **Test isolation for memelex** — how to point a test run at a throwaway
   memex rather than the real one.
6. **Local-dep path resolution** (§11).
7. **memelex changes.** If the build needs one (e.g. generalising
   `:started_by_flamelex?`), propose it separately rather than folding it in.

---

**Summary of the ask**: rebuild flamelex's TODO functionality as a standalone
Scenic app in this repo, on quillex's architecture, backed by memelex, with
clean compile-time boundaries and reusable components — planned fully up front,
then implemented in one pass, and documented well enough that the next session
does not have to reconstruct any of it.
