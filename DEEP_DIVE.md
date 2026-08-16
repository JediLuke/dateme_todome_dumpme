# TodoMe deep dive — 2026-08-16

Purpose: establish, with evidence, where TodoMe stands after the 2026-08-15
one-shot build, what the quillex house pattern actually demands *today*, what
four earlier TODO iterations teach, and what has to change for this to be the
final implementation. This is an assessment. The plan comes after the
decisions in §8.

Method: read every TodoMe source file, test, config and script; compiled and
ran the ExUnit suite; drove the *live* dev instance (running from this
directory, scenic_mcp port 9995) through view toggles and the create dialog
with screenshots and graph inspection; read quillex's *working tree* (not
HEAD — it carries a large uncommitted restructure and files touched today);
surveyed flamelex, todo_app, merlinex and merlinex-web; read the memelex TODO
API, TidBit struct, SQLite schema and migrations; cross-checked every "the
widget does X" claim against the pinned code in `deps/`.

---

## 1. Where TodoMe stands today

**Size.** 32 files, 2,477 lines under `lib/`; ~540 lines of tests. Compiles
clean on Elixir 1.20.2-otp-28 / OTP 28.1 (what `_build` was made with; the
repo has no `.tool-versions`, quillex pins these). No warnings from TodoMe
itself; the noise is upstream memelex.

**Tests.** `mix test --no-start`: 19/20 pass; the 20th is flaky (~1 in 3).
Root cause in §1.3.

**Live app.** Runs against a real memex with 191 TODOs. List, filter/sort
dropdowns, Kanban toggle, details split and the create dialog all *render*.
Boot is heavy (~5 CPU-minutes, 1.3 GB RSS) because memelex unconditionally
starts its Nx/LLM stack (`memelex/lib/app.ex:33`).

**Version control.** There is no `.git` directory (`DEVIATIONS.md` #1: T01
could not initialise one). A day of work is unversioned.

**Honest summary.** The store line and the pure core are right and are the
part of the pattern that matters most. The GUI layer *looks* complete but
three of its five interactive flows are broken in ways a click-through does
not reveal and the spex cannot detect. The one-shot delivered the skeleton;
it did not deliver a usable app.

### 1.1 Confirmed defects

Ordered by severity. "Verified" = reproduced on the live app or confirmed by
reading the pinned dependency source, not just TodoMe's code.

| # | Defect | Verified by |
|---|---|---|
| D1 | **The New-TODO dialog leaks and is never removed.** `Renderizer.@layer_ids` contains `:new_todo_dialog` (`root_scene_renderizer.ex:16`) but `render_dialog/3` (`:147-206`) never assigns that id and does not wrap the dialog in a group, so `Graph.delete(:new_todo_dialog)` deletes nothing. Every ViewStore publish while the dialog is open (each keystroke: `root_scene.ex:97-105` → `view_store.ex:113-116` → `layout_changed?/2` true because it includes `new_todo_form`, `:226-227`) appends a *second full dialog* — overlay rect with `input: [:cursor_button]`, two text fields, two dropdowns, two buttons — under a freshly appended background. After Cancel/Create the primitives are hidden behind the new background but still alive: the originally focused text field keeps its `:codepoint/:key` capture, so later keystrokes keep mutating the form and forcing full rebuilds; the stale overlay eats clicks on empty background and fires `cancel_new_todo_dialog`. | Live: script count 33 → 81 after typing 5 chars + Cancel; `cancel_new_todo`/`create_new_todo` buttons still in graph afterwards. |
| D2 | **Typing in the dialog loses focus after one character.** Same root cause: the rebuild recreates the field. Typing `Probe` left `P`. | Live screenshot `dlg_2.png`. |
| D3 | **Every dialog keystroke and every selection change rebuilds the whole scene** — list/kanban pane with all its card processes, details pane, tools, dialog. Also why toggling Kanban with 191 cards stalled the driver (`sys.get_state` timeout from scenic_mcp). | Live; code. |
| D4 | **The details editor is non-functional.** (a) `TodoDetailsPane` defines no `handle_cast/2`; `LukesDropDown` does `cast_parent(scene, {:focus, id})` when opened (`deps/scenic_widget_contrib/.../lukes_drop_down.ex:462`) and `Scenic.Scene` injects no default (`deps/scenic/lib/scenic/scene.ex:1591` delegates unconditionally) → opening the priority or status dropdown crashes the pane. (b) Title edits are dropped: `Scenic.Components.text_field` emits `{:value_changed, id, v}` (`deps/scenic/.../text_field.ex:583`) but the pane matches `{:text_changed, :title_editor, _}` (`todo_details_pane.ex:59`) and the catch-all at `:112` swallows it → Save writes the old title. (c) `update_form/3` rebuilds from `Graph.build()` on every `:text_changed`, restarting the description `ScenicWidgets.TextField` per keystroke; each new instance starts at cursor `{1,1}`, so typed text is inserted at the head. | Dep source read; pane has zero `handle_cast`. |
| D5 | **Double dispatch on every button.** The fork's button sends `{:btn_pressed, id}` on press *and* `{:click, id}` on release (`deps/scenic/.../button.ex:323,364`); RootScene (`:117-156`) and DetailsPane (`:83-110`) handle both. `:view_toggle` reads `scene.assigns.view.mode` on the second event, which may or may not have been updated → toggle races itself (observed: first click appeared not to switch). `:create_new_todo` fires twice and, because of D1, the button survives → likely duplicate TODO creation. `:mark_complete`/`:delete_todo` double-write. | Dep source read; live toggle behaviour. |
| D6 | **`put_child` messages are dropped.** `Scenic.Scene.put_child/3` sends `{:_put_, v}` and requires `handle_put/2` (`scene.ex:514-525, 1493-1503`); `TodoListPane` only implements `handle_cast`. Shift-turbo scroll (`root_scene.ex:54`) and the dropdown-guard relay (`:77`) are dead. | Dep source read. |
| D7 | **The prod release cannot boot.** memelex is `runtime: false` with no `releases: [applications: [memelex: :load]]`; `_build/prod/rel/todo_me/lib/` contains no memelex/ecto/exqlite/timex, so `Boot.start!` (`boot.ex:17`) MatchErrors. `bin/todome --rebuild` therefore cannot launch. | `ls _build/prod/rel/todo_me/lib` — 0 matches. |
| D8 | **Kanban shows everything as Untriaged.** memelex's `tidbits` schema has no `status` column (`memelex/lib/memelex/schemas/tidbit.ex`; migration `20260412000001`), so no historic TODO carries a status; TodoMe's sidecar table only knows statuses set through TodoMe. Not TodoMe's bug, but the board is meaningless until fixed at the source (§4). | Live screenshot; schema read. |
| D9 | **Unprotected read path.** `TodoStore.do_refresh` (`todo_store.ex:181`) and `Memex.TODOs.fetch_all` (`todos.ex:12-21`) have no rescue; one malformed TidBit that makes `Memelex.My.TODOs.all/0` raise crash-loops the store — the opposite of PLAN decision D6 and the facade moduledoc. | Code. |
| D10 | **Search only searches the current filter's result.** `recompute/2` applies `search` after `filter` (`todo_store.ex:185-193`); under the default `{:top_priority, 25}` a search cannot find anything outside the top 25. `{:random, n}` reshuffles on every publish. | Code. |
| D11 | **Facade does not call canonical memelex setters** despite `DEVIATIONS.md` #4 and `ARCHITECTURE.md` saying it does: `set_status`/`mark_complete` write only the sidecar (`todos.ex:53-57,106-108`); priority/dates hand-edit `meta` and `Wiki.save` (`:42-47,86-96,122-130`); `create/1` saves twice (new + save) → two `:tidbit_saved` events → two refreshes. | Code. |
| D12 | **Boundary seam weakened.** `TodoMe.RootScene`/`Renderizer`/`Assets`/`App` live in the *root* boundary (namespace `TodoMe.RootScene`, not `TodoMe.GUI.*`), which may implicitly use every child export incl. `Memex.TODOs`; and `gui.ex:5` lists `TodoMe.Memex` as a dep. PLAN §8's load-bearing rule (GUI cannot reach Memex) is not compile-enforced for the scene that does most event handling. `TodoMe` exports 16 modules (`todo_me.ex:9-28`) with no justification and no test — the opposite of how quillex reasons about exports. | Code. |
| D13 | **`ScenicWidgets.VerticalList` is not used** — `TodoListPane` hand-rolls a windowed list (`todo_list_pane.ex:120-160`). Kickoff §4a said "reuse it, do not rebuild it". Not logged in DEVIATIONS; `AGENTS.md`/`todo_card.ex:25` warnings about VerticalList are stale. Also unused from contrib: Header1/6, Frame.Grid (PLAN §13 lists them as reused). | Code. |
| D14 | **Panes rebuild from `Graph.build()` on every snapshot** with unnamed components (`todo_list_pane.ex:99-102`, `kanban_pane.ex:45-48`, `todo_details_pane.ex:114-117`), restarting every child on every publish. quillex's rule is "message surviving children". | Code. |
| D15 | Tools bar hydrates filter/sort/search labels from `TodoStore.get_state()` at build time only (`renderizer.ex:76`); RootScene never subscribes to `:radix_todos`, so labels drift the moment the query changes from anywhere but those dropdowns. Hard-coded pixel offsets (`{960,21}`, `{1080,21}`). | Code. |
| D16 | Card title runs under the priority badge on narrow Kanban cards — no clipping/ellipsis in `TodoCard.render/2`. | Live screenshot. |
| D17 | Swallowed events: `handle_event(_,_,_)` catch-alls (`root_scene.ex:158`, `todo_details_pane.ex:112`) drop `{:escape_pressed,_}` and `{:save_requested,_,_}` (Ctrl+S) from `ScenicWidgets.TextField`, which PLAN T15 required. `RootScene` duplicates ViewStore's `@initial` (`root_scene.ex:9-16`). `last_error` is published and rendered nowhere. Esc while a field is focused never reaches RootScene (field captures `:key`). | Code. |
| D18 | Test-fixture drift: `MemexSeeder.reset!` is dead under `mix spex` (sexy_spex starts the app before any `setup_all`, `deps/sexy_spex/lib/mix/tasks/spex.ex:95`); the seeded test DB has 7 tidbits but only 3 status rows — "Water the plants" lost its `in_progress`. Hard-coded `/tmp/todome_test_memex` in two places. | DB inspected. |

### 1.2 Contract vs delivered (PLAN §15, T01–T20)

Delivered as specified: T01 scaffold (minus git), T02 App/Sources/Supervisor,
T03 Boot (+ explicit `load_env`), T04 Core + ExUnit, T06 TodoStore +
EventListener, T07 ViewStore, T08 widget kit, T09 TodoCard, T16 complete/
delete buttons, T17 Kanban, T18 headless + façade.

Partial: T05 facade (D11), T10 RootScene/Renderizer (D1), T11 list pane
(D13, D6), T12 tools row (D15; spex 03 asserts none of its acceptance), T13
dialog (D1/D2/D5 — the plan's explicit either/or "fix in renderizer or keep
drafts scene-local, and record it" was done neither way), T14 details pane
(D4), T19 launcher/release (D7; window pinner dropped, unlogged), T20 docs
(exist, but assert VerticalList semantics no code uses, misstate the facade
(D11), and DEVIATIONS #11's justification — "scenic_mcp interaction helpers
not stable in the pinned fork" — is contradicted by quillex using
`Probes.click_element/send_keys/send_text` >800 times against the *same*
scenic_mcp rev `8ebf0c6a`).

Not delivered in practice: T15 description edit (D4).

### 1.3 The flaky headless test — a lesson about the store line

`test/headless_test.exs:65` fails ~1 in 3 with `assert todo` → `nil`. It does
`TodoStore.create_todo/1` (cast) → `TodoStore.sync()` (call) →
`TodoStore.get_state()`. `sync/0` returns the store's own snapshot;
`get_state/0` reads `Scenic.PubSub.get/1`, and **`Scenic.PubSub.publish/2` is
asynchronous** — it `send`s to the PubSub server which inserts into ETS later
(`deps/scenic/lib/scenic/pubsub.ex:283-296, 431-435`). A store call followed
by an ETS read is a race. The app is not broken; the test reads the wrong side
of the line. quillex's store tests poll (`wait_for_view/2`) for this reason.
Fix: use the `sync()` result or poll, and document that `get_state/0` is
eventually consistent with `sync/0`.

### 1.4 What is genuinely good

- **The store line is real.** `TodoStore` and `ViewStore` are one-source,
  one-commit-point GenServers with guarded cast APIs and a `sync/0`
  heartbeat; `TodoStore.publish/2` suppresses no-op publishes; panes hydrate
  from `PubSub.get`, push once, then subscribe; every scene and pane has
  explicit `:data`/`:registered`/`:unregistered` clauses and no catch-all
  above them. `todo_store.ex` is nearly the plan's quoted skeleton.
- **`TodoMe.Core.*` is pure and unit-tested** (~14 real tests: top-priority,
  needs-triage legacy strings, overdue with malformed dates, this-week both
  shapes, next-30-days boundaries, search, nil-safe sorts, kanban routing).
- **`TodoMe.Memex.TODOs` is the single facade**, boundary-enforced, and its
  *writes* normalise failures into `{:error, msg}`.
- **`headless_test.exs`** is the one test that exercises the store line end to
  end (create → visible; search; full-record update; `:next_30_days`;
  `TodoMe.open/1`), and it is decent apart from §1.3.
- Standalone/headless split, boundary declarations, `constellation_dep/5`,
  the doc set — all exist. Details-pane draft is component-local, the right
  place. `Dates` never raises on malformed data.

---

## 2. The house pattern, as quillex practises it today

quillex HEAD is `6a479c1 (2026-08-15)`; the working tree carries a large
uncommitted restructure and files touched today (2026-08-16). Read the tree.
What bears on TodoMe:

1. **Directory topology moved.** `lib/radix_cache/` → `lib/gui/radix_cache/`
   (RadixCache is *frontend* state); fluxus demoted under it; file utilities
   and the lifecycle coordinator → `lib/utils/`; test helpers evicted from
   `lib/` to `test/support/`. TodoMe has top-level `lib/radix_cache/`.
2. **Two runtime modes; `children_for/1` returns explicit lists; unknown mode
   raises; a unit test asserts both shapes without booting**
   (`quillex/test/app_runtime_mode_test.exs`). TodoMe has the modes and
   `children_for/1` is public (`app.ex:24-36`) but there is no such test.
3. **`RadixCache.Supervisor` starts `Scenic.PubSub` before any store and
   before Scenic.** TodoMe conforms (`ensure_scenic_pubsub/0`).
4. **Sources minted in one module; whole-state snapshots; selectors wrap
   `PubSub.get`; guarded casts; one private `publish/2`; timers/refs out of
   the snapshot; `sync/0` for tests.** TodoMe conforms.
5. **PaneStore** — a stable `{source, dispatch}` control plane a widget
   subscribes to for life while the store retargets what backs it. TodoMe has
   no equivalent; it becomes relevant when the details editor must survive
   selection changes (today the pane is deleted and recreated on every
   selection because `selected_uuid` is in `layout_changed?`).
6. **Scenes: build → `push_graph` → `Process.register` → then subscribe; one
   `render_snapshot/2`; one `request_input/2` list with a comment per input
   type.** TodoMe's RootScene does this.
7. **Semantic actions as `{:action, [...]}` lists applied atomically;
   unmatched actions fail loudly.** TodoMe uses per-verb casts (fine at this
   size) and has no keymap module because it handles almost no keys.
8. **Renderizer owns z-order; delete+rebuild only on genuine layout change;
   otherwise `put_child` the survivor and move its transform; never delete a
   focused input component to apply a setting.** The rule TodoMe violates
   (D1–D3, D14). quillex's current answer to recreation churn is manual
   `put_child` messaging (`{:update_settings, …}`, `{:set_tabs, …}`,
   `move_component`), *not* a keyed renderer — and this month it moved further
   in that direction (TabBar, TextField preserved across rebuilds).
9. **Boundary**: `top_level?: true, deps: []`, a *justified* `exports` list, a
   test asserting it literally, and less-privileged `*.Spex`/`*.TestHelpers`
   boundaries under `test/support`. TodoMe: D12.
10. **Launcher**: `--foreground`/`--rebuild`/detach/XDG log/single-instance
    probe, prod release by default, staleness warning, `rel/env.sh.eex` with
    `RELEASE_DISTRIBUTION=none`. TodoMe: partial, and the release is broken
    (D7).
11. **Testing**: `run_spex.sh` starts the window pinner and warns when
    sibling forks exist but `*_LOCAL_DEPS` is unset; `run_spex_quiet.sh` for
    agent runs. TodoMe's scripts are one-liners without either.
12. **Direction of travel**: ViewStore keeps absorbing chrome; a single
    `Commands` registry drives shortcuts, menus and help from one table; assets
    pruned to one font; component preservation over recreation everywhere.

---

## 3. What four iterations teach

Chronology: flamelex (oldest) → todo_app (2026-03) → merlinex-web (a frozen
2026-03-26 snapshot of merlinex, *not* a later iteration; its web TODO page is
a placeholder) → merlinex (2026-05, the richest).

| Feature | flamelex | todo_app | merlinex Scenic | merlinex web | **TodoMe today** |
|---|---|---|---|---|---|
| Memelex/TidBit backed | ✅ | ❌ | ✅ | ✅ | ✅ |
| Create | ✅ modal | ✅ inline | ✅ popup | ✅ | ⚠️ D1/D2 |
| Edit title/description | ⚠️ | ❌ | ✅ | ✅ | ❌ D4 |
| One-click complete | ⚠️ unwired | ✅ | ❌ | ✅ | ❌ (details only) |
| Delete | ⚠️ unwired | ✅ | ❌ | ❌ | ✅ details |
| Priority model | 3 scales at once | — | Fib as *string* | Fib | Fib int ✅ |
| Status (5) | ✅ | — | ✅ | ✅ | ✅ sidecar |
| Due/planned dates | display | — | ✅ DatePicker | ✅ | ✅ DatePicker (in D4 editor) |
| Tags | ❌ | — | ✅ | ✅ | ✅ |
| Filters / sorts | 11 / 5 | 3 / – | 12 / 6 | 12 / 6 | 14 / 7 |
| Search | dead button | — | title | title+body | title+body ✅ (D10) |
| History timeline | placeholder | — | ✅ | ❌ | ✅ |
| Split/detail | ✅ | — | ✅ | ✅ | ✅ |
| UUID deep-link | ❌ | — | ✅ | ⚠️ | ✅ `TodoMe.open/1` |
| Keyboard nav | ❌ (specced) | ❌ | ❌ | ❌ | ❌ |
| Kanban | ❌ | ❌ | ❌ | ❌ | ✅ (D8) |
| Declarative render layer | ❌ | ✅ ScenicDiff | ❌ | n/a | ❌ |
| Live external refresh | ✅ per-uuid | ✅ | ⚠️ | ✅ | ✅ EventBus |

On *feature list* TodoMe already equals or beats every predecessor except in
the two places that matter most for daily use — keyboard navigation (shipped
in **zero of five** iterations, though specced in
`flamelex/docs/todo_keyboard_navigation_plan.md`) and one-click completion
from the list. On *working quality* it is behind merlinex.

Recurring lessons that should become rules here:

- **Every iteration shipped controls that dispatch nothing** (flamelex's
  Search button and status multiselect; merlinex's non-clickable checkbox;
  "Timeline: Unknown" tiles). TodoMe's D1/D4 are the same species. Rule: no
  rendered control without a spex that *drives* it.
- **Self-congratulatory summaries lie** (`flamelex/docs/TODO_FEATURE_COMPLETE_SUMMARY.md`
  says ✅ for half-wired features; TodoMe's `DEVIATIONS.md` #4 and #11 do the
  same). The honest documents were the ones listing gaps.
- **The priority trichotomy** (`"high"` strings vs Fibonacci ints vs 1..610)
  was the clearest data-model failure. TodoMe picked Fibonacci integers and
  never writes strings — correct; keep it enforced at the facade.
- **`merlinex/docs/flamelex-my-todos.md`** (542 lines) is the best spec in the
  corpus — layouts, filter/sort tables, status table, "priority/status changes
  save immediately, no explicit save for metadata". Use it as the acceptance
  checklist.
- **The design brief for a declarative render layer was written in flamelex**
  (`todo_details.ex:88-95`). todo_app answered with ScenicDiff; merlinex paid
  for not having it with ~130 lines of hand-computed hit boxes; TodoMe pays
  with D1–D3/D14. §5 is that decision.

---

## 4. The data layer — fix at the source, not with sidecars

Three memelex defects, confirmed by reading the code:

1. **`TidBit.status` is not persisted.** No `status` column in schema or
   migrations; `to_row/1`/`from_row` omit it; `TidBit.modify/2` writes only the
   struct field. So memelex's own `set_status/2`, `mark_complete/1` and
   `all(filter: :done|:cancelled|:needs_triage)` are silent no-ops across a
   reload. `tidbit.ex:408` admits it. `history` got a rescue migration
   (`20260420000001`); status should get the same. TodoMe's sidecar is a
   correct stopgap but means memelex, flamelex, merlinex and TodoMe disagree
   about a TODO's status. **Proposal: `status` column + migration in memelex,
   backfill from `meta["status"]`, delete the sidecar.**
2. `TidBit.modify/2` accepts only `done|cancelled|blocked` for status while
   `My.TODOs.@valid_statuses` also has `in_progress` — setting `in_progress`
   through memelex raises.
3. `My.TODOs.selected/0`/`current/0` are `nil` stubs (GUI state leaked into
   memelex). TodoMe correctly keeps selection in `ViewStore`.

Also for memelex: `:started_by_flamelex?` → `:embedded?` (kickoff §5), and the
LLM stack should be opt-out for embedders. memelex's working tree has 10
uncommitted modified files under `lib/`; any proposal goes against that tree.

---

## 5. Rendering — the recreation-churn decision

The evidence log the kickoff asked for now has hard data: D1–D3 make the
create dialog unusable and Kanban with ~200 cards stall the driver; D4/D14
make the editor unusable. All are one pattern misapplied: quillex's "delete
all, rebuild bottom-to-top" applied to *every* snapshot change instead of to
genuine layout changes, plus panes rebuilding from `Graph.build()` with
unnamed children.

Two ways out, not equivalent:

- **A. quillex's pattern, applied correctly.** Narrow `layout_changed?/2` to
  `mode`, presence of `selected_uuid`, `creating_new_todo?`, `frame`. Wrap
  the dialog in a named group. Everything else becomes messages to survivors:
  dialog error/values via `Graph.modify`/`put_child`; details pane told
  `{:show, uuid}` rather than recreated; tools bar subscribing to
  `:radix_todos`. Panes update children by stable id instead of rebuilding.
  Proven this month at quillex's scale (TabBar, TextField). Cost: manual
  identity management forever, and a PaneStore-like control plane once the
  editor must survive selection changes.
- **B. scenic_diff for the root layer.** Pure `render/1` + keyed
  reconciliation dissolves `layout_changed?/2` and most `put_child` plumbing;
  z-order correct by construction. Cost: unproven at this scale (`todo_app`
  is ~880 lines, flat list), and it makes TodoMe the family's experiment.

Recommendation: **A first** — the final app must work on the family's current
doctrine, A is a bounded and well-understood fix, and it makes
`SCENICDIFF_ASSESSMENT.md` carry real numbers (D1–D3) for the family-wide
decision. If after A the dialog/details plumbing is still where the GUI bugs
live, run B on the modal layer only — which is what the assessment already
suggests.

Independent of A/B: **cards should not be processes.** 191 process components
for the board is the wrong shape. A card only needs a click; `todo_app` shows
the alternative — stateless `draw/2` rows with `input: [:cursor_button]` on a
primitive whose `id` is `{:todo_card, uuid}`, and the *pane* handling the
click. That removes ~200 processes, makes Kanban rebuilds cheap, removes the
`draw/2`-vs-process ambiguity `AGENTS.md` warns about, and makes the card a
trivially extractable pure widget.

---

## 6. Feature gaps for a daily driver

In value order:

1. Keyboard navigation — `j/k`/arrows, Home/End, PgUp/PgDn, Enter (open),
   Space (complete), `n` (new), `/` (search), Esc, `dd` (delete) — via a
   `Keymap` module translating input → semantic actions, so the backend never
   learns which key produced an action.
2. One-click complete from the card (checkbox affordance).
3. Status persistence at the source (§4), then per-card status change on the
   board (drag-to-column later).
4. Working create dialog and details editor (D1–D5).
5. Search across all TODOs, not the filtered subset (D10); clear-search that
   clears the field.
6. Visual pass — the palette (`:blue`→`:dark_slate_blue` gradient,
   `:light_slate_gray` cards, pure `:red` overdue) is placeholder-grade; align
   with quillex's tokens, one font, frame-relative layout, ellipsised titles.
7. Timeline over real memelex history entries.

---

## 7. Tests — what must be true before anything is called done

- Every rendered control has a spex that drives it with `Probes.*`
  (click/type) and asserts a resulting snapshot or rendered text. Today six of
  seven spex are tautological given 01; there is no `02_`.
- Store tests use `sync/0` or poll; never `PubSub.get` after a cast (§1.3).
- Runtime-mode test over `children_for/1` without booting; boundary-export
  test asserting the list literally.
- Isolated, *seeded* memex per run (statuses, dates, priorities) and a
  `reset!` that actually runs under `mix spex` (D18).
- Missing unit coverage: `:this_month`, `{:newest/oldest/random,n}`,
  `:done/:cancelled/:all`, `Sort :default`, Colors blocked-vs-overdue, Kanban
  non-untriaged columns and legacy meta-status routing, `TodoCard.render/2`
  smoke, store action vocabulary in isolation, facade error normalisation,
  EventListener path.
- `run_spex.sh` gains the window pinner and LOCAL_DEPS warning;
  `run_spex_quiet.sh` for agent runs.

---

## 8. Decisions needed before planning the next pass

1. **Rendering strategy** — A (quillex-correct `put_child`) or B
   (scenic_diff) for the root layer. Recommendation: A now.
2. **memelex changes** — `status` column + migration and `:embedded?` flag in
   the memelex working tree, or keep the sidecar and treat memelex as frozen?
3. **Directory topology** — move `lib/radix_cache/` under `lib/gui/` now
   (quillex's uncommitted shape) or wait for quillex to commit it?
4. **Cards** — process components (current) or pure `draw/2` rows with
   pane-level click handling (recommended)?
5. **Scope of "final"** — drag-to-column in scope, or set-status-from-card
   enough?
6. **Version control** — `git init` and commit the current state as the
   baseline before any change.

---

## Appendix A — one-line risk ranking (what breaks first on launch)

1. Create dialog (D1/D2/D5) → leaks, one char per click, likely double create.
2. Details editor (D4) → dropdown crashes pane; title edits ignored; text
   reversed.
3. `bin/todome --rebuild` (D7) → release boot MatchError.
4. Turbo scroll / dropdown guard silently dead (D6).
5. Store crash-loop on any tidbit that makes `My.TODOs.all/0` raise (D9).
6. Double actions on every button (D5).
7. Rebuild churn on every publish (D3/D14); `{:random,20}` reshuffles.
8. Search confined to current filter (D10).
9. Spex cannot detect any of the above (D18, §7).
10. Docs claim behaviour the code does not have (D11, D13).

## Appendix B — context outside this repo

- quillex working tree (touched today): `mix.exs`/`mix.lock` (widget-contrib
  re-pin `5b7c632d`), `lib/gui/radix_cache/view_store.ex`, root scene (+170),
  renderizer (+251), `buffer_manager.ex`, `buffer_reducer.ex`, `commands.ex`
  (+128), seven new spex (35–40). Two quillex prod-release instances are
  running on this machine.
- memelex working tree: 10 modified files under `lib/`, uncommitted.
- The live TodoMe dev instance (pid 2408042) was probed during this dive; it
  now carries the leaked dialog primitives from D1. Restart it before relying
  on its behaviour.
