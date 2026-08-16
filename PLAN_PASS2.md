# TodoMe — Pass 2 plan

Written 2026-08-16 after `DEEP_DIVE.md`. `PLAN.md` is the pass-1 (one-shot)
contract and stays as history; this document supersedes it for all work from
commit `bd9c6ce` onward. It is meant to be executable by someone who has not
read the conversation: module names, file paths, store shapes, the action
vocabulary, the order of work, and what "done" means for each ticket.

Decisions already taken (do not re-litigate):

- **Rendering follows quillex as quillex practises it today**: full
  delete-and-rebuild only on genuine layout change; everything else is a
  message to a surviving component. No scenic_diff in this pass;
  `SCENICDIFF_ASSESSMENT.md` keeps collecting evidence.
- **Status is a memelex column** (done: memelex migration `20260816000001`,
  TodoMe commit `bd9c6ce`). `nil` = untriaged. Vocabulary from
  `Memelex.TidBit.todo_statuses/0` via `TodoMe.Core.Status`.
- **Move as far toward quillex as possible** — topology, boundary style,
  launcher, test layout, theme tokens — because TodoMe and quillex will share
  a window system and styles later.
- **Cards are pure `draw/2` rows**, not process components; the pane owns
  clicks. (Reversal of pass-1's decision; reasons in §3.4.)
- **Board scope for this pass**: set-status-from-card (keys + details
  dropdown). Drag-to-column is pass 3.
- Git is in place; every ticket lands as one or more commits on `main`.

---

## 1. Target topology

```
lib/
  app.ex                         TodoMe.App              (root boundary)
  todo_me.ex                     TodoMe                  (root boundary, exports below)
  core/                          TodoMe.Core.*           pure; no processes
    core.ex query.ex sort.ex kanban.ex dates.ex validate.ex colors.ex status.ex
    cursor.ex                    NEW — cursor arithmetic over an ordered list / grid
  memex/                         TodoMe.Memex.*          the only Memelex callers
    memex.ex boot.ex todos.ex event_listener.ex
  gui/                           TodoMe.GUI.*            everything Scenic
    gui.ex theme.ex assets.ex
    radix_cache/                 TodoMe.RadixCache.*     MOVED here (module names unchanged — see §1.1)
      radix_cache.ex sources.ex supervisor.ex todo_store.ex view_store.ex
    commands.ex                  TodoMe.GUI.Commands     NEW — one table: id, label, chord, scope, action
    keymap.ex                    TodoMe.GUI.Keymap       NEW — pure input → [{store, action}] via Commands
    scenes/root/
      root_scene.ex              TodoMe.GUI.RootScene    RENAMED (was TodoMe.RootScene, root boundary)
      root_scene_renderizer.ex   TodoMe.GUI.RootScene.Renderizer
    components/
      tools_bar.ex               NEW process component (search, filter, sort, view toggle, new)
      status_bar.ex              NEW process component (counts, last_error, key hints)
      new_todo_dialog.ex         NEW process component, owns its draft
      help_overlay.ex            NEW process component (Commands table rendered)
      todo_list_pane.ex          rewritten: pure card rows, cursor, click by primitive id
      kanban_pane.ex             rewritten: same
      todo_details_pane.ex       rewritten: preserved across snapshots, immediate metadata saves
    widgets/                     pure draw fns
      todo_card.ex               MOVED from components/ — draw/2, list & board variants
      rounded_tile.ex priority_badge.ex status_pill.ex tags_row.ex kanban_column.ex
      check_box.ex               NEW — the one-click-complete affordance on a card
test/
  core/                          one file per Core module (fill gaps, add cursor/status)
  gui/                           keymap_test.exs commands_test.exs
  radix_cache/                   todo_store_test.exs view_store_test.exs (headless boot)
  architecture/                  public_boundary_test.exs app_runtime_mode_test.exs
  headless_test.exs
  support/                       spex_boundary.ex test_helpers_boundary.ex
    test_helpers/                memex_case.ex memex_seeder.ex tidbit_factory.ex app_reset.ex
  spex/todo_me/                  01…12 (see §7)
```

### 1.1 Naming
Directory moves mirror quillex's working tree (`lib/gui/radix_cache/`). Module
names stay `TodoMe.RadixCache.*` — quillex kept `Quillex.RadixCache.*` after
its move (`quillex/lib/gui/radix_cache/view_store.ex:1`); directory and
namespace are deliberately decoupled there.
`TodoMe.RootScene` becomes `TodoMe.GUI.RootScene` so the scene lives inside
the GUI boundary and can no longer see `TodoMe.Memex` (DEEP_DIVE D12).

### 1.2 Boundaries (compile-time)

| Boundary | deps | exports | notes |
|---|---|---|---|
| `TodoMe` (top_level) | [] | `RadixCache.Sources`, `RadixCache.TodoStore`, `RadixCache.ViewStore`, `GUI.Components.TodoListPane`, `GUI.Components.KanbanPane`, `GUI.Components.TodoDetailsPane` | Sources so hosts can subscribe; the two stores because they *are* the headless API; the three panes for embedding. Nothing else. `test/architecture/public_boundary_test.exs` asserts this list literally and forbids `Memex.*` and `GUI.RootScene*`. |
| `TodoMe.Core` | [] | Query, Sort, Kanban, Dates, Validate, Colors, Status, Cursor | pure |
| `TodoMe.Memex` | [Core] | Boot, TODOs, EventListener | dirty_xrefs stay as today (Memelex.My.TODOs; TodoStore back-edge from EventListener) |
| `TodoMe.RadixCache` | [Core, Memex] | Sources, Supervisor, TodoStore, ViewStore | |
| `TodoMe.GUI` | [Core, RadixCache] | Theme, Widgets.*, Components.*, RootScene | **not** Memex — the compile-enforced store line |
| `TodoMe.TestHelpers` / `TodoMe.Spex` | as today, under `test/support` | | |

`TodoMe.App` (root) starts `Memex.Boot`, `RadixCache.Supervisor`,
`Memex.EventListener`, Scenic with `GUI.RootScene` — all via exports.

---

## 2. Store inventory (final for this pass)

Two stores; same sources. Snapshots are whole maps. Every mutation goes
through one private `publish/2`; TodoStore keeps its no-op suppression and
ViewStore gains it (both panes and the root pay for spurious publishes).

### 2.1 `TodoMe.RadixCache.TodoStore` — `:radix_todos`

```elixir
%{
  all:       [%Memelex.TidBit{}],   # every #TODO, deleted excluded
  visible:   [%Memelex.TidBit{}],   # filter |> search |> sort (see 2.3)
  board:     [{column_key, title, [%Memelex.TidBit{}]}],  # Core.Kanban.columns(all) — derived here so both panes and the cursor agree
  filter:    filter_term,
  sort:      sort_term,
  search:    "",
  cursor:    uuid | nil,            # keyboard highlight; always resolves into `visible` (list) or `board` (kanban), or nil
  revision:  integer,
  last_error: nil | String.t
}
```

Actions (all guarded casts; `sync/0` call for tests):

| action | notes |
|---|---|
| `refresh/0` | as today; EventListener path. Add coalescing: TodoStore's own writes already refresh, so an event that arrives with an unchanged `all` publishes nothing (no-op suppression covers it). |
| `set_filter/1`, `set_sort/1`, `set_search/1` | as today. Search rule changes — §2.3. |
| `create_todo/1` | form map `%{title, description, priority, status, due_date, planned_date}`; validation is `Core.Validate.new_todo_form/1` and is applied **in the store** too (never trust the dialog); error → `last_error`. |
| `set_status/2`, `set_priority/2`, `set_due_date/2`, `set_planned_date/2` | immediate-save metadata actions (merlinex rule: metadata saves immediately). `set_priority` accepts nil (clear). |
| `toggle_complete/1` | `done` ↔ `nil` — Space on cursor, checkbox on card. |
| `update_todo/2` | title/description (+ optional metadata) — used by the details editor's Save. |
| `delete_todo/1` | soft delete via facade. |
| `set_cursor/1` | uuid or nil (mouse hover/click sets it) |
| `move_cursor/1` | `:up | :down | :first | :last | {:page, :up|:down, rows} | :left | :right` — resolved by `Core.Cursor` against `visible` (list mode) or `board` (kanban mode). The store needs the mode: it reads `mode` from the **argument**, i.e. `move_cursor(dir, mode)`, passed by the caller (RootScene keymap has the view snapshot). Keeps TodoStore from reading ViewStore. |
| `move_cursor_status/1` | `:left | :right` on the board = `set_status(cursor, adjacent column)`. |
| `remove: save_description/2` | subsumed by `update_todo/2`. |

Cursor invariants (unit-tested in `Core.Cursor` and `TodoStore`): after any
recompute the cursor either still points at a visible/board TODO or is moved
to the nearest index (list) / same column nearest index (board) / first / nil
when empty. `open_details` does not move the cursor; the cursor and the open
TODO are different things (vim: cursor vs. window).

### 2.2 `TodoMe.RadixCache.ViewStore` — `:radix_todo_view`

```elixir
%{
  mode:          :list | :kanban,
  selected_uuid: uuid | nil,      # open in details (split layout when non-nil)
  editing?:      boolean,         # details pane in title/description edit mode
  focus:         :list | :search | :details | :dialog | :help,   # who gets keys
  dialog:        nil | :new_todo | :help,
  status_message: nil | %{text, severity, ref}   # two-tier like quillex; auto-clears
}
```

Removed from the snapshot: `new_todo_form`, `form_error` (dialog draft is
component-local, DEEP_DIVE D1 root cause), `edit_description?` (renamed
`editing?`).

Actions: `show_list/0`, `show_kanban/0`, `toggle_mode/0`, `open_details/1`,
`close_details/0`, `set_editing/1`, `set_focus/1`, `open_dialog/1`,
`close_dialog/0`, `show_status/2` (info|warning|error, auto-clear 4 s via a
ref stamped outside the snapshot, quillex `status_ref` idiom).

### 2.3 Search rule
Search applies to **`all`**, not to the filtered subset (DEEP_DIVE D10):
`visible = if search == "", do: all |> filter |> sort, else: all |> search |> sort`.
The count label reads "N match" while searching and "N of M" otherwise.
`{:random, n}` is memoised per (filter, revision-of-all) so it stops
reshuffling on unrelated publishes.

---

## 3. Rendering contract

### 3.1 RootScene (`TodoMe.GUI.RootScene`)
- init: hydrate both sources, build, `push_graph`, `Process.register`,
  **then** subscribe to both `:radix_todos` and `:radix_todo_view` (today it
  ignores todos; the tools bar needs neither now — but the keymap needs the
  cursor and visible list, so root subscribes to both).
- One `render_snapshot/2`; one `request_input(scene, [:viewport, :key])` with
  a comment per type. All positional input is handled by the components that
  own the primitives.
- Keys: `handle_input({:key, ...})` → `Keymap.translate(input, ctx)` →
  dispatch list. Root never interprets keys itself except to forward focus
  changes with `put_child`.
- Button events: match **`:click` only** (release). Never `:btn_pressed`.
- No catch-all `handle_event/3`: unknown events are logged at debug with the
  event, so a renamed widget event is visible instead of swallowed.

### 3.2 Renderizer (`TodoMe.GUI.RootScene.Renderizer`)
Layers bottom → top: `:background`, `:title`, `:main_pane` (list **or**
kanban — one id, whichever pane), `:details_pane`, `:tools_bar`,
`:status_bar`, `:dialog` (a *named group* wrapping the dialog component so
`Graph.delete(:dialog)` actually deletes it), `:help_overlay`.

`layout_changed?/2` is **exactly**:
`old.view.mode != new.view.mode or is_nil(old.view.selected_uuid) != is_nil(new.view.selected_uuid) or old.view.dialog != new.view.dialog or old.frame != new.frame`.

Everything else is incremental:
- selection change within split → nothing at root; details pane subscribes
  and re-renders itself.
- todos snapshot → nothing at root; panes/tools/status subscribe.
- reshape → the frames change but the layer set does not; every layer goes
  through the quillex idiom (`qlx_root_scene_renderizer.ex:165-192, 506-531`):

  ```elixir
  defp update_or_create(graph, scene, id, frame, create_fn, update_msg) do
    case Scenic.Graph.get(graph, id) do
      [] -> create_fn.(graph)
      _  ->
        Scenic.Scene.put_child(scene, id, update_msg)          # e.g. {:update_frame, frame}
        Scenic.Graph.modify(graph, id, &Scenic.Primitive.put_transform(&1, :translate, frame.pin.point))
    end
  end
  ```
  Children implement **`handle_put/2`** for `{:update_frame, frame}` (contrib's
  TabBar does exactly this, `tab_bar.ex:204-236`); the child rebuilds its own
  primitives from the new size while the process — and any focused input
  widget inside it — survives. So `layout_changed?/2` splits into two
  questions: *layer set changed?* → delete-all + rebuild bottom-to-top;
  *only geometry changed?* → `update_or_create` every layer in place.

Frames: computed once from `state.frame` via `Widgex.Frame` splits — title
row (fixed 64 px), tools row (fixed 56 px), content, status row (fixed 28 px);
content `h_split` 50/50 when a TODO is selected. Zero literal pixel offsets in
the tools bar: it lays out inside its own frame.

### 3.3 Components — the preservation rules
| component | owns locally | re-renders on | messages accepted (`handle_put`/`handle_cast`) |
|---|---|---|---|
| `ToolsBar` | dropdown-guard, search text (mirrors store) | todos snapshot (labels/values), view snapshot (toggle label) — `put_child(dropdown_id, item_id)` (LukesDropDown `handle_put/2` sets selection) and `Graph.modify` of labels, **never** a rebuild while a dropdown/field may be focused | `handle_put`: `{:update_frame, f}`, `:focus_search`; `handle_cast`: `{:focus, id}` from LukesDropDown |
| `StatusBar` | — | todos (counts, last_error), view (status_message, focus → hint set) | `handle_put`: `{:update_frame, f}` |
| `TodoListPane` | scroll (via `use Widgex.Scrollable, direction: :vertical`), turbo, hover | todos snapshot (rows), view (selected/cursor highlight) — full graph rebuild is fine because rows are pure primitives (no processes) | `handle_put`: `{:update_frame, f}`, `{:set_turbo, bool}`, `{:ensure_visible, uuid}` |
| `KanbanPane` | per-column scroll (Scrollable) | same | same |
| `TodoDetailsPane` | edit draft (title/description) | view: selected_uuid change → full re-render; editing? toggle → re-render; todos: if not editing, `Graph.modify` the changed tiles + `put_child` dropdown selections; if editing, ignore | `handle_put`: `{:update_frame, f}`, `:focus`, `:blur`; `handle_cast`: `{:focus, id}` from LukesDropDown |
| `NewTodoDialog` | the whole draft + validation error | never from stores; created when `dialog == :new_todo`, destroyed when not; built on `ScenicWidgets.ModalShell.overlay/4` + `panel/4` (centred, dimmed, input-shielded) | `handle_put`: `{:update_frame, f}` |
| `ConfirmDelete` | — | contrib `ScenicWidgets.ConfirmDialog` (`{:confirm_dialog_response, id, action}`) — no custom component | — |
| `HelpOverlay` | — | contrib `ScenicWidgets.PopupModal` with `body: Commands.shortcut_lines()` — exactly what quillex does (`qlx_root_scene.ex:1626`) | — |

Widget choices, so events line up (DEEP_DIVE D4b was a `text_field` vs
`TextField` mismatch): every text input is `ScenicWidgets.TextField`
(`:single_line` for titles/search, `:multi_line` for descriptions; events
`{:text_changed, id, text}`, `{:enter_pressed, id, text}`, `{:escape_pressed, id}`,
`{:save_requested, id, text}`; puts `:focus`/`:blur`/bare text). Dropdowns are
`LukesDropDown` (`{items, initial}` tuple; `{:value_changed, id, item}`;
`put_child(id, item)` to set). Dates are `ScenicWidgets.DatePicker`
(`%{frame, id, selected, placeholder}`; `{:date_selected, id, date}` /
`{:date_cleared, id}`). Scrolling is `Widgex.Scrollable` (`init_scroll/2`,
`handle_scroll/2`, `scroll_to_show/3`, `scrollable_group/5`,
`render_scrollbars/4`) — the hand-rolled window/scrollbar in the pass-1 list
pane goes away (D13). `ScenicWidgets.VerticalList` is *not* used: it hosts
process components per item, which is the shape §3.4 abandons.

Rules written into `AGENTS.md`:
1. A component that owns a Scenic input widget (text field, dropdown, date
   picker) never rebuilds its graph while that widget may be focused.
2. Any parent that hosts a `LukesDropDown` implements `handle_cast({:focus, id}, scene)`.
3. Any child that root talks to implements `handle_put/2`.
4. Match `:click`, never `:btn_pressed`.

### 3.4 Cards (`TodoMe.GUI.Widgets.TodoCard`)
Pure: `draw(graph, %{tidbit, frame, variant: :row | :card, selected?, cursor?, show_checkbox?})`.
The card group carries `id: {:todo_card, uuid}, input: [:cursor_button]`; the
checkbox rect carries `id: {:todo_check, uuid}, input: [:cursor_button]`. The
pane's `handle_input({:cursor_button, {:btn_left, 0, _, _}}, {:todo_card, uuid}, scene)`
sets cursor + opens details; `{:todo_check, uuid}` → `TodoStore.toggle_complete/1`.
Title is ellipsised with `FontMetrics.shorten/4` to the width left of the
badge (D16). This removes ~200 processes on the board, the
draw/2-vs-process ambiguity, and makes the card a contrib candidate. The
`todo_app` moduledoc's double-delivery rule applies: never also
`request_input(:cursor_button)` at the pane.

### 3.5 Theme / assets
`TodoMe.GUI.Theme` takes quillex's shape: `font/1` returning
`%{name: :ibm_plex_mono, size:, metrics:}` (metrics from
`Scenic.Assets.Static.meta/1`), and named tokens (`bg`, `panel`, `card`,
`card_selected`, `card_cursor`, `overdue`, `text`, `muted`, `accent`,
priority and status colours). One font. Every widget gets the font map
explicitly. Palette is chosen to sit next to quillex (slate/white/medium
slate blue accents), replacing the pure-blue gradient.

---

## 4. Keyboard model

`TodoMe.GUI.Commands` — one list of maps in quillex's shape
(`quillex/lib/utils/commands.ex`: `id, label, shortcut, menu, description`,
`all/0`, `fetch!/1`, `menu_label/1`, `shortcut_lines/0`) **plus** two fields
quillex does not have: `keys` (a list of Scenic key patterns, e.g.
`[{:key_j, []}, {:key_down, []}]`) and `scope` (`[:list, :kanban, :details, :search, :dialog, :global]`).
quillex's table is documentation only and its root scene pattern-matches keys
clause by clause; TodoMe goes one step further and dispatches *from* the
table so a shortcut cannot exist without help text and vice versa. If that
works well it is a candidate to feed back into quillex.
`TodoMe.GUI.Keymap.translate(input, ctx)` finds the first command whose
`keys` match and whose `scope` includes `ctx.focus`/`ctx.mode`, and returns
`command.run.(ctx)` — a list of `{store_module, action}`; `[]` if none.
`ctx = %{focus, mode, cursor, selected_uuid, page_rows}` — built by RootScene
from its two snapshots. Pure; unit-tested without Scenic.

| chord | scope | action |
|---|---|---|
| `j` / `↓` | list, kanban | `TodoStore.move_cursor(:down, mode)` |
| `k` / `↑` | list, kanban | `:up` |
| `h` / `←`, `l` / `→` | kanban | `:left` / `:right` (change column) |
| `Home` / `g g`(later) / `End` / `G` | list, kanban | `:first` / `:last` |
| `PgUp` / `PgDn` | list | `{:page, dir, rows}` |
| `Enter` | list, kanban | `ViewStore.open_details(cursor)`; in details already-open → `set_focus(:details)` |
| `Space` | list, kanban | `TodoStore.toggle_complete(cursor)` |
| `<` / `>` | kanban | `TodoStore.move_cursor_status(:left/:right)` |
| `n` | list, kanban | `ViewStore.open_dialog(:new_todo)` |
| `/` | list, kanban | `ViewStore.set_focus(:search)` + `put_child(:tools_bar, {:focus_search})` |
| `Tab` | list, kanban | `ViewStore.toggle_mode` |
| `e` | details (focused) | `ViewStore.set_editing(true)` |
| `x` / `Delete` | list, kanban, details | open `ConfirmDialog` → on confirm `TodoStore.delete_todo(cursor)`. (No `dd`: quillex abandoned multi-key chords because Scenic can't express them cleanly — `qlx_root_scene.ex:100-105`.) |
| `Esc` | anywhere | dialog → close; help → close; editing → cancel edit; search focused → blur to list; details open → close_details |
| `?` | global | `ViewStore.open_dialog(:help)` |
| `Ctrl+S` | details editing | save (from `ScenicWidgets.TextField` `{:save_requested,…}` event) |

Text widgets keep their own capture while focused; the keymap only sees keys
that reach root. `focus` in ViewStore is the *intent*; root enforces it with
`put_child(:focus/:blur)`.

---

## 5. Data-layer work (TodoMe side)
- `TodoMe.Memex.TODOs`: canonical setters throughout — `Memelex.My.TODOs.set_priority/2`, `set_due_date/2`, `set_planned_date/2`, `set_status/2`, `set_description/2` (D11); `create/1` becomes **one** save (`Memelex.My.TODOs.new/1` with `meta` in the params — verify `ConstructorLogic.construct/1` accepts `meta:`; if not, keep two saves and log it). Wrap **reads** in `safely/1` too, and make `fetch_all/0` return `{:ok, list} | {:error, msg}` so a raising `all/0` sets `last_error` instead of crash-looping the store (D9).
- Malformed TidBits: `Core.Dates` never raises (already); `Core.Query.int_priority/1` must not call into memelex at runtime — copy the accessor logic (D5-release note).
- memelex proposals to file separately (not this repo): `:started_by_flamelex?` → `:embedded?`; LLM stack opt-out for embedders; `My.TODOs.set_status/2` second clause; commit `priv/`.

---

## 6. Launcher, release, scripts
- `.tool-versions` copied from quillex (erlang 28.1, elixir 1.20.2-otp-28).
- `mix.exs`: pin exactly what quillex pins today — scenic `7312934…` and driver `97d241c…` (already the same), **`scenic_widget_contrib` → `af27f6f316ae82f40c9aa9c1bb58483cbd3c37e2`** (was `45ca28eb`; brings `ModalShell`, `FloatingPanel`, `Widgex.Scrollable` improvements, ConfirmDialog/PopupModal as used by quillex), sexy_spex `fc1c21f…` and scenic_mcp `8ebf0c6a…` (already the same). `releases: [todo_me: [applications: [memelex: :load], include_executables_for: [:unix], quiet: true]]` so the release contains memelex and its deps but `TodoMe.App` still configures and boots it (flamelex uses `:permanent`; TodoMe needs `:load` because it sets `:memelex, :environment` first).
- `bin/todome`: port `bin/qlx` (`quillex/bin/qlx:142-223`) — symlink-resolved root; `MIX_ENV`≠prod → dev branch (`mix run --no-halt`, port-9995 probe, quiet compile if `_build/$MIX_ENV/lib/todo_me` exists); default → the **prod release** `_build/prod/rel/todo_me/bin/todo_me start`, `build_release` = `MIX_ENV=prod mix deps.get && mix release --overwrite`, offer-to-build only on a tty, and a *warning only* when `lib config assets mix.exs mix.lock` are newer than the release binary; `--foreground` execs, otherwise `launch_detached` to `${XDG_STATE_HOME:-~/.local/state}/todome/todome.log`. `rel/env.sh.eex` = quillex's, `RELEASE_DISTRIBUTION=none` with the why.
- `scripts/run_spex.sh` + `run_spex_quiet.sh`: window pinner if `DISPLAY`, `TODOME_LOCAL_DEPS` warning when siblings exist, JSONL failures.

---

## 7. Tests (definition of done for the pass)

ExUnit (no viewport):
- `test/core/*` fill the gaps listed in DEEP_DIVE §7; `cursor_test.exs`; `status_test.exs`.
- `test/gui/keymap_test.exs` — every chord in §4 maps to the right action list per focus/mode; unknown keys map to `[]`.
- `test/radix_cache/todo_store_test.exs`, `view_store_test.exs` — action vocabulary via `sync/0` + polling (`wait_for/2` helper), booted headless against a temp memex by `TestHelpers.MemexCase`.
- `test/architecture/app_runtime_mode_test.exs` (children lists, invalid mode raises), `public_boundary_test.exs`.
- `test/headless_test.exs` stays as the end-to-end proof.

Spex (numbered, each drives the UI with `ScenicMcp.Probes` — `send_keys/2`,
`send_text/1`, `click_element/1`, `click/2`, `send_scroll`, `mouse_down/up`,
`send_mouse_move/2` — and asserts via `ScenicMcp.Query.rendered_text/0` /
`text_visible?/1` **and** store snapshots (`TodoStore.sync()`, exported);
none may assert only that a label exists). Conventions from quillex: `setup_all`
does `Application.ensure_all_started(:todo_me)` (tolerating already-started),
sleeps, then `TodoMe.TestHelpers.AppReset.reset!/0` — dismiss overlays with two
Escapes, `ViewStore` back to list/no selection via store calls (never via
clicks), `MemexSeeder.reset!/0`, `TodoStore.refresh/0` + `sync/0`. Element
bounds via a `SemanticProbe`-style helper when a click needs coordinates.

| # | scenario |
|---|---|
| 01 | app launches, seeded titles visible, list mode, counts |
| 02 | list scroll (wheel), turbo (Shift+wheel), scrollbar moves |
| 03 | filter dropdown → "Needs triage" shows only the seeded untriaged item; sort dropdown reorders |
| 04 | search: type "leak" → 1 match across all; clear button empties field and restores |
| 05 | create: `n`, type title+description, pick priority & status, Create → appears in list with badge; validation error on blank title; Cancel discards draft; typing 20 chars lands 20 chars |
| 06 | details: click card → split; Esc closes; Enter on cursor opens; content matches |
| 07 | edit: `e`, change title & description, Save → persisted (re-open shows it; `Memelex.My.Wiki.get!` agrees); Cancel discards |
| 08 | metadata immediate save: status dropdown, priority dropdown, due date picker each persist without Save |
| 09 | complete/delete: checkbox on card, Space on cursor (toggle back), Complete button, `dd` and Delete button remove |
| 10 | kanban: Tab toggles; columns show seeded statuses; `<`/`>` moves the cursor card across columns and persists |
| 11 | keyboard nav: j/k/Home/End/PgDn move the highlight; highlight stays visible (auto-scroll) |
| 12 | help overlay `?` lists every command; Esc closes; window reshape keeps everything inside the frame |

Fixture: `MemexSeeder.reset!/0` works while the app is running (delete-all
via facade, re-seed, `TodoStore.refresh` + `sync`); the seed has every status,
a due-yesterday item, a planned-this-week item, three priorities and two tags.

---

## 7b. Feature checklist (what "full functionality" means for this pass)

Every row must be true at Checkpoint D. Sources: kickoff §4, the lineage
matrix in `DEEP_DIVE.md` §3, `merlinex/docs/flamelex-my-todos.md`.

| feature | where in this plan |
|---|---|
| Scrolling list, turbo scroll, scrollbar | §3.3 TodoListPane (Widgex.Scrollable), spex 02 |
| Filters (14) and sorts (7) via dropdowns | ToolsBar, spex 03 |
| Search over title + body, across all TODOs, clear button | §2.3, spex 04 |
| Counts label ("N of M" / "N match") | StatusBar |
| Create dialog: title, description, priority, status, dates; validation; draft survives typing | NewTodoDialog, spex 05 |
| Click / Enter → split details; Esc closes | spex 06 |
| Details: status, priority, due, planned tiles with immediate save | P1.5, spex 08 |
| Details: title + description edit mode with Save/Cancel/Ctrl+S | P1.5, spex 07 |
| **Details: history timeline over real memelex `history` entries** | P1.5 (`TodoMe.Core.History.entries/1` parses both `%{timestamp, log}` and string forms; newest first; capped with "N more") |
| Tags row on cards and details | Widgets.TagsRow |
| Overdue / status colouring, priority badge | Core.Colors, Widgets |
| Title ellipsis on narrow cards | §3.4 |
| One-click complete (checkbox), Space toggles, Complete button | P1.4/P2, spex 09 |
| Delete with confirmation (`x`, Delete, button) | spex 09 |
| Kanban: five columns from `board`, click → details, Tab toggles, `<`/`>` change status | P1.4/P2.3, spex 10 |
| Keyboard navigation j/k/h/l/Home/End/PgUp/PgDn with visible highlight and auto-scroll | P2, spex 11 |
| Help overlay `?` from the Commands table | P2.4, spex 12 |
| **Empty states**: "No TODOs for this filter", "No matches for …", empty board column placeholder, "This TODO no longer exists" in details | P1.4/P1.5, asserted in spex 03/04/06 |
| External refresh when another memex client writes | EventListener (kept), headless test |
| UUID deep-link (`TodoMe.open/1`), headless mode, public API | kept; `test/headless_test.exs` |
| Window reshape keeps layout | §3.2 update_or_create path, spex 12 |
| Launcher, prod release, spex scripts | §6, Checkpoint D |

Explicitly not in this pass: drag-to-column, calendar cross-projection
(merlinex's todos-by-date), multi-select, per-TODO notes/actions beyond the
description.

## 7c. Aesthetics — tokens now, judgement pass after

Two different things, deliberately split:

1. **Design tokens are part of this pass and come first (P0.5)** — the
   `Theme` module in quillex's shape (one font with metrics passed
   explicitly; a spacing scale; a palette; named tokens for bg/panel/card,
   selected, cursor, hover, overdue, muted, accent, per-status and
   per-priority colours). Every component rewritten in P1 is built against
   tokens, so the later polish is token edits, not component surgery.
   **Direction (decided): follow quillex's theme** — the purple/blue
   editor slate for content surfaces and darker chrome around it, with the
   blue highlights the quillex tab bar / side nav use for selection. Concrete
   tokens to start from (all taken from quillex + contrib defaults):
   `Quillex.GUI.Theme.editor_colors/0` → text `:white`, slate
   `:medium_slate_blue`; side-nav (`quillex/lib/utils/sidenav_themes.ex`) →
   background `{35,37,47}`, text `{220,220,230}`, active_bg `{60,80,120}`,
   active_bar / focus_ring `{100,160,220}`, selection_bg `{48,51,62}`,
   hover_bg `{55,58,70}`, chevron `{140,140,150}`; TabBar defaults
   (`scenic-widget-contrib/lib/components/tab_bar/state.ex:51-70`) →
   background `{45,45,45}`, selected `{30,30,30}`, hover `{60,60,60}`, text
   `{180,180,180}` / selected white, selection indicator `{0,150,255}`,
   separator `{60,60,60}`. Map them as: window/chrome `{35,37,47}`, tools and
   status bars `{45,45,45}`, panes/columns `{48,51,62}`, cards
   `:medium_slate_blue` at reduced alpha over the pane with white text,
   cursor row `{60,80,120}` + `{100,160,220}` left bar, selected/open card
   `{0,150,255}` stroke, hover `{55,58,70}`, muted text `{140,140,150}`,
   dialogs on `ModalShell`'s `{45,48,55}` panel. Status/priority/overdue keep
   semantic hues but desaturated to sit on that palette (no pure `:red`,
   `:orange`, `:green`). One font, IBM Plex Mono.
2. **The judgement pass is a separate short pass after Checkpoint C**, run
   on the working app with screenshots as the review medium — hierarchy,
   spacing, hover/selection states, dropdown and dialog polish, colour
   tuning, empty-state copy. It is kept out of this plan on purpose: it can
   only be judged on the running app, and the deeper visual language should
   be decided with quillex side by side, since the two will share a window
   system and styles.

## 8. Documentation
Update as work lands (not at the end): `ARCHITECTURE.md` (new store shapes,
cursor/focus, the rendering contract table), `AGENTS.md` (rules in §3.3),
`TodoMe-BasePrompt.md`, `README.md` (keys), `CHANGELOG.md` (0.2.0),
`DEVIATIONS.md` (from this plan), `SCENICDIFF_ASSESSMENT.md` (add the
D1–D3 numbers and what §3 cost in `put_child` plumbing).

---

## 9. Tickets, order, checkpoints

Each ticket = one commit (or a few), formatted, boundary-clean, tests green.

**P0 — hygiene (no behaviour change)**
- P0.1 `.tool-versions`; re-pin deps; `mix deps.get`; compile.
- P0.2 Topology move: `lib/radix_cache/` → `lib/gui/radix_cache/`; `TodoMe.RootScene` → `TodoMe.GUI.RootScene`; `TodoCard` → `widgets/`; `gui.ex` deps drop `Memex`; root exports shrink to §1.2; `test/architecture/*` added. Boundary compiler quiet.
- P0.3 `Core.Status` (done), `Core.Cursor` + tests; missing Core tests.
- P0.4 Facade: canonical setters, safe reads, single-save create (or logged), `Query.int_priority` decoupled. Headless test extended.
- P0.5 `TodoMe.GUI.Theme` tokens per §7c (no component changes yet beyond reading tokens); `Core.History` + tests.
- **Checkpoint A**: `mix test` green; app launches and looks identical.

**P1 — rendering (the DEEP_DIVE D1–D7, D14–D17 fixes)**
- P1.1 Renderizer rewrite per §3.2 (named `:dialog` group, exact `layout_changed?`, `handle_put` reframe path). RootScene: `:click` only, no catch-all, subscribe to both sources.
- P1.2 `NewTodoDialog` component on `ScenicWidgets.FloatingPanel` (centered — add `:center` placement locally, propose upstream); draft local; store-side validation.
- P1.3 `ToolsBar` component; `StatusBar` component; ViewStore `status_message`; ViewStore no-op suppression; remove form fields from ViewStore.
- P1.4 `TodoCard` draw/2 + `CheckBox`; `TodoListPane`/`KanbanPane` rewritten (pure rows, click by primitive id, hover→cursor, ellipsis, empty states).
- P1.5 `TodoDetailsPane` rewritten: `handle_cast({:focus,_})`, `ScenicWidgets.TextField` for title/description with their events, immediate metadata saves via `TodoStore.set_*`, editor draft preserved across snapshots, Ctrl+S / Esc events handled, history timeline over real entries, "no longer exists" state.
- P1.6 Search over `all`; `{:random,n}` memoised.
- **Checkpoint B**: spex 05, 06, 07, 08, 09 (mouse paths) green; live check: type 20 chars into the dialog, script count stable, no leaked buttons.

**P2 — keyboard**
- P2.1 TodoStore `cursor`, `move_cursor/2`, `set_cursor/1`, `toggle_complete/1`, `move_cursor_status/1`; ViewStore `focus`, `dialog`, `editing?`; store tests.
- P2.2 `Commands` + `Keymap` + tests; RootScene dispatch; `dd` chord state; focus enforcement with `put_child`.
- P2.3 Panes: cursor highlight, `{:ensure_visible, uuid}` auto-scroll; board `<`/`>`.
- P2.4 `HelpOverlay`.
- **Checkpoint C**: spex 10, 11, 12 green; keymap unit tests green.

**P3 — ship**
- P3.1 Frame-relative layout everywhere; reshape spex; any token gaps found while building. (The judgement/aesthetic pass is a separate pass after this plan — §7c.)
- P3.2 `bin/todome`, release apps, `rel/env.sh.eex`, spex scripts.
- P3.3 Docs per §8; CHANGELOG 0.2.0; extraction list for contrib (TodoCard, CheckBox, StatusPill, PriorityBadge, KanbanColumn, FloatingPanel `:center`).
- **Checkpoint D**: `bin/todome --rebuild` boots the prod release against `~/.todome/memex/TodoMeDev`; full spex suite green via `scripts/run_spex_quiet.sh`; `mix test` green ×5.

---

## 10. Open questions / assumptions
1. `LukesDropDown` accepts `nil` as an item id (the pass-1 priority dropdown already relies on it) — verify in P1.3; if not, use a sentinel atom `:none` at the widget edge and map at the store edge.
2. Contrib at `af27f6f` (quillex's pin) compiles against the scenic fork rev both apps pin — quillex proves it daily. If TodoMe wants something from the two commits after it (`1a3d93a`), bump both apps together, not TodoMe alone.
3. `Widgex.Scrollable`'s `use … direction:` must precede any `defstruct` in the pane module (WIDGEX_GUIDE.md:78) — panes here use plain assigns maps, so no conflict.
4. `move_cursor(dir, mode)` passes mode from the caller rather than having TodoStore read ViewStore. Alternative: cursor in ViewStore resolved against a `PubSub.get` of todos. Chosen the former for determinism/testability; revisit only if root ends up needing more of the todos snapshot than cursor + visible.
5. Kanban per-column scroll and drag are pass 3.
