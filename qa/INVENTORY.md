<!-- Built 2026-10-13 by reading the code (nothing was run). file:line references are
     against the working tree of that date and will drift. Every "Suspicion" is
     UNVERIFIED: reproduce it with qa/bin/qa before filing it in BUGS.md.
     Shifts: grep this file for the area you are chartering. Update it when
     you learn the code differs. -->

# TodoMe exploratory-QA inventory

I only read files for this. Nothing was compiled, run or edited. Line numbers are against the current working tree, uncommitted changes included. Every item marked **suspicion** comes from reading the code and has not been reproduced.

---

## 0. Before you start: three cross-cutting facts that matter for every area

### 0.1 Text-entry fields (all are `ScenicWidgets.TextField`, `input_mode: :direct`)

| # | Field id | Where | Mode | Enter does | Esc does |
|---|---|---|---|---|---|
| 1 | `:search_field` | tools bar, `tools_bar.ex:335-350` (260px wide) | single_line | blur, focus→`:list` (`:262-266`) | blur, focus→`:list` (`:256-260`) |
| 2 | `:title_field` | New TODO dialog, `new_todo_dialog.ex:621-637` | single_line | **submit** (`:268-270`) | close dialog (`:282-285`) |
| 3 | `:description_field` | New TODO dialog, `:639-651` | multi-line | newline | close dialog |
| 4 | `:tag_field` | New TODO dialog, `:653-666` (170px) | single_line | add tag (`:263-266`) | close dialog |
| 5 | `:title_editor` | details editor, `todo_details_pane.ex:844-857` | single_line | nothing in the pane (but see 0.3) | `set_editing(false)` (`:325-328`) |
| 6 | `:description_editor` | details editor, `:858-870` | multi-line | newline | `set_editing(false)` |
| 7 | `:subtask_field` | details viewer, `:442-455` (240px; parked at -20000 when not shown) | single_line | `add_subtask` + clear (`:281-288`) | `set_editing(false)`; the field does **not** blur (see 0.3) |

There is no typed date entry anywhere. Dates come only from `ScenicWidgets.DatePicker`, which is mouse-only (picker cells, `<` `>` month buttons, Clear).

What to try in every field:
- unicode, emoji, CJK and RTL text (titles are shortened with `FontMetrics.shorten`, `todo_card.ex:218-227`; glyphs missing from IBM Plex Mono may render as boxes)
- very long input (no max length anywhere; the only check is "title not blank", `validate.ex:4-6`)
- Home/End, Shift+arrows to select, Ctrl+A
- Ctrl+C / Ctrl+X / Ctrl+V
- Escape and Tab
- leading and trailing whitespace (titles are trimmed on save, `memex/todos.ex:58,203`; descriptions are not)
- holding a key down (repeats)

TextField facts in direct mode (`deps/scenic_widget_contrib/lib/components/text_field/reducer.ex`):
- Ctrl+Z, Ctrl+←/→ word jumps and double-click word select exist only for `:store_backed` mode (`:700-774`, `:893-919`). **No undo in any TodoMe field.** (B-160, shift 20261014-172001: the details editor and the search bar now send the focused field `{:action, :undo | :redo}` on Ctrl+Z / Ctrl+Shift+Z; the New TODO dialog and subtask field still have none (the dialog's fields keep history across drafts: upstream); a Ctrl+X is never undoable, B-161 upstream.)
- Typed characters arriving within 50 ms of a click-focus are dropped (`:23`, `:44-58`).
- Enter on a single-line field fires on key **repeat** too (`key_state > 0`, `:104-111`).

### 0.2 Clipboard: why paste does nothing

- TodoMe has no clipboard handling at all:
  - Nothing matches `{:clipboard_copy, id, text}`, `{:clipboard_cut, id, text}`, `{:clipboard_error, op, reason}` or `{:clipboard_paste_requested, id}` anywhere in `lib/`.
  - `config/*.exs` sets no `:scenic_widget_contrib, :clipboard_adapter`.
- In direct mode the TextField does the clipboard itself (`text_field.ex:489-520`), using `ScenicWidgets.Clipboard.adapter()` (`clipboard.ex:7-9`).
  - The default is `Clipboard.System`, which on Linux shells out to **`xclip` only** (`clipboard.ex:45,48`).
- This machine has no `xclip` or `xsel`. It is a Wayland session (`XDG_SESSION_TYPE=wayland`) with only `wl-copy` / `wl-paste` installed. So:
  - Paste returns `{:error, {:executable_not_found, "xclip"}}`.
  - The field sends `{:clipboard_error, :paste, reason}` to its parent and inserts nothing (`text_field.ex:517-519`, `1009-1010`).
- Where that error event ends up (it is lost silently everywhere):
  - Tools bar: the catch-all `{:cont, event, scene}` (`tools_bar.ex:312`) passes it to the root, which only `Logger.debug`s it (`root_scene.ex:116-122`). That is invisible at the configured `:info` level.
  - Details pane and New TODO dialog: their catch-alls swallow it (`todo_details_pane.ex:331`, `new_todo_dialog.ex:288`).
- Copy and Cut fail the same way. On a failed **Cut** the selection is *not* deleted, because `update_scene` is skipped.
- **Suspicion (latent, shows up once paste is fixed):** the Ctrl+V clause has no `focused: true` guard (`reducer.ex:259-263`; the comment says "works even when unfocused"). Ctrl+C and Ctrl+X (`:234-256`) have no guard either.
  - Every TextField also gets every key, because `request_input` is broadcast (`text_field.ex:247`; Scenic `view_port.ex:2193-2195`).
  - So one Ctrl+V would paste into **every live field**: the search bar (which then filters the list), the subtask field, and the parked New TODO fields. Each field would run its own `xclip`.
- **Suspicion:** pasting multi-line text into a single-line field inserts real newlines. `insert_text_at_cursor` splits on `\n` without checking the mode (`reducer.ex:1491-1540`). A pasted title could contain line breaks.
- Ctrl shortcuts match the modifier list `[:ctrl]` exactly, so they stop working with Caps Lock on (see 0.4).

### 0.3 Keys reach the root keymap even while you are typing (affects everything)

> **Status (shift 20261013-082001):** the leaks below are fixed: B-002 (`Keymap.typing?`), B-007 (subtask focus) and B-008 (caret). The `/`-then-fast-typing suspicion is still open.

- The root scene does `request_input([:viewport, :key])` (`root_scene.ex:58`). Requested input goes to **every** requester, so the root sees every key that every TextField sees.
- The only thing keeping shortcuts out of text fields is `Keymap.in_scope?` (`keymap.ex:83-95`). It blocks non-global commands only when `dialog != nil` or `focus == :search`.
- The real driver sends a `:key` event **and** a `:codepoint` event for each letter (`scenic_driver_local/lib/from_port.ex:229,253`).
- The spex type with `Probes.send_text`, which sends **only** codepoints (`deps/scenic_mcp/lib/scenic_mcp/tools.ex:147-161`). No spex can therefore see any of the leaks below.
- **Suspicion — typing in the details editor fires list/kanban shortcuts.** While editing, focus is `:details`, and line 92 (`focus in [:list,:details] and mode in scope`) lets every list command through:
  - `space` toggles completion of the cursor TODO
  - `x` or `Delete` opens "Delete this TODO?"
  - `n` opens New TODO
  - `c` opens the calendar, and Tab switches list/kanban (both are layer rebuilds)
  - `j` `k` `Home` `End` `↑` `↓` `PgUp` `PgDn` move the list cursor
  - `<` `>` change a status
  - `/` jumps to the search bar
  - **Enter in the title editor** runs `open_details(cursor)`, and `ViewStore` sets `editing?: false` (`view_store.ex:129-134`). That **discards the edit**, or switches to a different TODO.
- **Suspicion — typing in the subtask field fires every list shortcut.** The pane's catch-all swallows the field's `{:focus_gained, :subtask_field}` (`todo_details_pane.ex:331`), so focus stays `:list`.
  - Typing "charter the boat" would fire `c` (calendar), `e` (edit), space (complete cursor TODO), and so on.
- **Suspicion — `?` is `:global`.** Shift+/ typed in *any* field opens Help (`commands.ex:186-193`; `keymap_test.exs:145-150` enshrines it for search).
  - In the New TODO dialog this *replaces* the dialog (`open_dialog(:help)`), the dialog closes, and the draft is thrown away on the next open (`new_todo_dialog.ex:126-146`).
  - You cannot type "?" into a title or a search.
- **Suspicion — Esc does not blur the subtask field.** The Esc clause returns the state unchanged with `focused: true` (`reducer.ex:122-125`).
  - Esc closes the details pane; the field is parked at -20000 but stays focused.
  - Later keystrokes go into the hidden field, and the next Enter (which also opens the cursor's TODO) can call `add_subtask` with that hidden text. That would create phantom subtasks; it is the same class of bug USER_STORIES records as fixed for the dialog.
- **Suspicion — `/` followed by fast typing.** Focus moves via cast → publish → put_child, and codepoints within 50 ms of focus are dropped. The first letters can be lost or run as shortcuts.

### 0.4 Other global input facts

- **Suspicion — Caps Lock kills all shortcuts.** The driver adds `:caps_lock` to the modifiers (`from_port.ex:515-523`), and the keymap compares modifier *sets* exactly (`keymap.ex:79-81`). With Caps Lock on, `j`, `n`, `?` and Esc stop working, and so do the TextField's Ctrl shortcuts. NumLock is commented out in the driver.
- Key presses **and repeats** run commands; releases are ignored (`keymap.ex:55-62`). Holding `j` auto-repeats. Holding `space` toggles complete repeatedly.
- The keymap scope rule (`keymap.ex:83-95`): `:global` always applies. Otherwise nothing applies while a dialog is up or focus is `:search`. Otherwise a command applies if focus is in its scope, or (focus in list/details) and the mode is in its scope.
  - **Suspicion:** focus `:list` matches scope `[:list,…]` regardless of mode. Every list command is therefore live in **Calendar** mode (see §6).

---

## 1. App shell, launch and layout

**Controls and gestures**
- Window: 1680×1005 default, resizable, title "TodoMe" (`app.ex`); closing it stops the system (`on_close: :stop_system`).
- Title bar: static text "My TODOs" (`root_scene_renderizer.ex:163-171`), not clickable.
- Layers from bottom to top (`renderizer.ex:39-49`): background, title, main pane, details pane, tools bar, status bar, then the New TODO / ConfirmDelete / Help overlays.
- Heights (`theme.ex:62-68`): title 56, tools 52, status 26; content fills the rest.
- Details open: content splits 50/50; the details pane is on the right (`renderizer.ex:117-131`).
- Launch: `bin/todome` (`-f` foreground, `--rebuild`, `--help`).
- Environment variables (`config/runtime.exs`): `TODOME_MEMEX_DIR` (default `~/.todome/memex/TodoMeDev`), `TODOME_MEMEX_NAME`, `TODOME_MODE`; `XDG_CONFIG_HOME` for settings.

**State.** Changing the view mode is the only "layer set" change, and it rebuilds the whole stack (`renderizer.ex:88-90`). Geometry changes send `{:update_frame, f}` to every child (`:230-248`).

**Rules and edge cases**
- At boot the store polls `Memex.Boot.ready?` every 250 ms, up to 120 times (30 s). After that it logs an error and stays empty (`todo_store.ex:195-208`).
- The tools bar is laid out at fixed positions from the left edge. The menubar starts at x≈1100 and ends at ≈1205, so **windows narrower than ~1205px clip the menubar** (`tools_bar.ex:809-817`).

**Spex:** 01 (launch shows list), 12 (resize).

**Suspicions**
- **Suspicion:** `RootScene.view_store/0` is dead code with a misleading comment (`root_scene.ex:150-153`).
- **Suspicion:** the README key table leaves out `c` (calendar). The PRD says "turbo scroll (hold Shift) Met" and "Calendar absent", and both are stale.

---

## 2. Keyboard command table (`lib/gui/commands.ex`) — the whole keymap

| Key(s) (driver atoms) | Command id | Scope | Action → store | Def / action lines |
|---|---|---|---|---|
| `j`, `↓` (`:key_j`, `:key_down`) | cursor_down | list, kanban | `TodoStore.move_cursor(:down, mode)` | 38-45 / 232 |
| `k`, `↑` | cursor_up | list, kanban | move_cursor(:up) | 46-53 / 233 |
| `h`, `←` | cursor_column_left | kanban | move_cursor(:left) | 54-61 / 234 |
| `l`, `→` | cursor_column_right | kanban | move_cursor(:right) | 62-69 / 235 |
| `Home` (`:key_home`) | cursor_first | list, kanban | move_cursor(:first) | 70-77 |
| `End` | cursor_last | list, kanban | move_cursor(:last) | 78-85 |
| `PgDn` (`:key_pagedown`) | cursor_page_down | list, kanban | move_cursor({:page,:down,10}) | 86-93 / 238 |
| `PgUp` | cursor_page_up | list, kanban | `{:page,:up,10}` | 94-101 |
| `Enter`, keypad Enter (`:key_enter`, `:key_kpenter`) | open_details | list, kanban | `ViewStore.open_details(cursor)` | 104-111 / 241 |
| `Space` | toggle_complete | list, kanban | `TodoStore.toggle_complete(cursor)` | 112-119 / 244 |
| `<` (`:key_comma` + `[:shift]`) | status_left | list, kanban | `TodoStore.move_cursor_status(-1)` | 120-127 / 247 |
| `>` (`:key_dot` + `[:shift]`) | status_right | list, kanban | move_cursor_status(1) | 128-135 / 248 |
| `x`, `Delete` | delete_todo | list, kanban, details | open_dialog(:confirm_delete) (opens the cursor's TODO first if none is open) | 136-143 / 252-259 |
| `e` | edit_todo | list, kanban, details | set_editing(true) (opens the cursor's TODO first) | 144-151 / 263-270 |
| `n` | new_todo | list, kanban | open_dialog(:new_todo) | 154-161 / 272 |
| `/` (`:key_slash`) | search | list, kanban | set_focus(:search) | 162-169 / 273 |
| `Tab` | toggle_view | list, kanban | `ViewStore.toggle_mode` (list↔kanban; from calendar → list) | 170-177 / 274 |
| `c` | toggle_calendar | list, kanban, calendar | toggle_calendar (calendar ↔ **list**) | 178-185 / 275 |
| `?` (`:key_slash` + `[:shift]`) | help | **global** | open_dialog(:help) | 186-193 / 276 |
| `Esc` (`:key_esc`) | escape | **global** | close dialog → stop editing → leave search → close details → nothing | 194-201 / 280-289 |

- Commands that need a cursor do nothing when the cursor is nil (`commands.ex:296-297`).
- Movement clamps; it never wraps (`cursor.ex:66-93`).
- Page size is a fixed 10 rows (`keymap.ex:38`).

**Spex:** 06 (`j`, `Enter`, `Esc`), 10 (`Tab`, `>`, `<`), 11 (`j`/`k`, clamp, Home/End, cursor survives a search), 12 (`?`), 24 (`c`), 05/21/23 (`n`, `Esc`), 07 (`e`).
- **Not covered:** PgUp/PgDn, `h`/`l`, `x`/`Delete` via keyboard, keypad Enter, arrow keys, key repeat, Caps Lock, every Ctrl combination, and keys pressed while a text field has focus with real key events.

**Suspicions**
- **Suspicion — j/k/↑/↓/Home/End/PgUp/PgDn in Calendar mode crash the RootScene.**
  - In scope via `focus :list ∈ [:list,:kanban]` (`keymap.ex:91`).
  - `Commands.move` passes `ctx.mode = :calendar` (`commands.ex:291-294`).
  - `TodoStore.move_cursor/2` only accepts `mode in [:list, :kanban]` (`todo_store.ex:122-123`), so the call raises `FunctionClauseError` inside `RootScene.handle_input`.
  - The scene restarts (`restart: :permanent`, scenic `scene.ex:1287`), every child is rebuilt, and an error is logged. It repeats on every press.
- **Suspicion — Calendar mode actions on an invisible TODO.** `space`, `<` `>`, `x`, `e` and Enter all act on the list cursor, which is not shown in the calendar.
- **Suspicion — Esc does not leave the calendar** when nothing is open. The `:escape` clauses have no mode branch (`commands.ex:280-289`), but the help text says "esc or c returns to the list" (`:182`).
- **Suspicion — Esc while a menubar dropdown is open does two things.** IconMenu requests `:key` and closes on Esc, and the root also runs Escape, which closes the details pane, the editor or the dialog at the same time.
- Help-overlay text comes straight from the table. It does **not** document dialog Tab/Shift+Tab, Enter-to-create, Enter-to-add-tag, Ctrl+S save, or the query syntax.

---

## 3. Tools bar: search / query bar

**Controls and gestures** (`tools_bar.ex`)
- **Search field** (`:335-350`):
  - Live filter on every keystroke: `{:text_changed}` → `TodoStore.set_search` (`:251-254`).
  - Click into it → `focus_gained` → `set_focus(:search)` (`:268-273`).
  - Esc or Enter → focus `:list` + blur (`:256-266`).
- **Placeholder hint** "search — try tag: status: due:<7d", shown while the bar text is empty (`:400-407`).
- **"x" clear button**, on press: `set_search("")` + push "" into the field (`:528-534`, drawn `:351-357`).
- **Suggestion popup** (only while view focus is `:search`, `:415-456`):
  - Up to 8 rows (`query_lang.ex:101`), 380px wide, rows have `id {:bar_suggest, insert}`.
  - Click → `QueryLang.complete` → `set_search` + push text + refocus 80 ms later (`:536-554`).
  - Keyboard (B-060): the bar requests `:key` while focus is `:search`; Down/Up move `suggest_index`, Tab completes the highlighted or first row, Enter completes a highlighted row (none: back to the list).
  - Facet hints: `query_lang.ex:106-117`. Value lists: `:125-137`. Live tag vocabulary excludes `#TODO` and ISO-date tags (`tools_bar.ex:471-479`).

**State.** `TodoStore.set_search/1`; `ViewStore.set_focus(:search | :list)`.

**Rules**
- When search ≠ "", the query runs over **all** TODOs through `Core.QueryLang` and the filter is ignored. When search is "", `Core.Query.apply(filter)` is used (`todo_store.ex:357-368`).
- Changing filter, sort or search resets the list scroll to the top (`todo_list_pane.ex:94-100`).

**Spex:** 04 (description-only word, clearing, no-match message), 11 (cursor survives a search), 28 (facet query, suggestion popup teaches facets and values, presets fill the bar, in-place editing refilters, popup from the keyboard).

**Suspicions**
- **Suspicion — clicking outside the bar leaves `ViewStore.focus == :search`.** The field blurs and emits `{:focus_lost, :search_field}`, which is swallowed (`tools_bar.ex:307`). As a result:
  - every list shortcut stays dead
  - the status bar still says "enter/esc back to list"
  - the suggestion popup stays drawn over the list, and its rows are still clickable
  - Esc recovers.
- **Suspicion — the field and the store echo each other.** (Verified and fixed: B-059, shift 20261013-150001; the bar now skips its own echoes.) Each snapshot whose `search` differs from the previous one is written back into the field (`:142-143`, `sync_search` `:842-847`). The field's `handle_put(text)` moves the cursor to the end and re-emits `text_changed` (`text_field.ex:606-620`).
  - Typing faster than the cast round-trip could drop or reorder characters, or bounce between two values.
  - Typing in the middle of the query may jump the cursor to the end.
  - Test: type quickly, or edit inside an existing query.
- **Suspicion — the empty-list hint says "esc or the x button clears the search"** (`todo_list_pane.ex:445`). Esc only moves focus; it does not clear. (Verified: B-058, Q-016.)
- **Suspicion — typing `tag:` (or any `facet:`) with no value turns the token into free text** (`query_lang.ex:172`). (Verified and fixed: B-057; a bare known facet now filters nothing.) Mid-typing, the list empties unless a title contains "tag:". Clicking a facet suggestion inserts exactly this (`complete/2` adds no trailing space after `:`).
- **Suspicion — `?` typed in the bar opens Help** (see 0.3).

---

## 4. Query language reference (`lib/core/query_lang.ex`) — what the bar accepts

- Tokens are split on whitespace (`:46-56`). All tokens AND together. Any malformed token becomes **free text**; the bar never errors (`:170-175`, `:212`).
- Free text: every word must be a case-insensitive substring of `title <> " " <> description` (`:297-302`).
- Facet names are **case-sensitive and lowercase only** (`TAG:x` is free text). Values are case-sensitive except free text.

| Facet | Accepted values | Notes / edge cases |
|---|---|---|
| `tag:X` | any string | **exact, case-sensitive** membership (`:244`); a tag containing a space can never be matched (the query is split on spaces) |
| `status:` | `in_progress`, `blocked`, `done`, `cancelled`, `untriaged` | `untriaged` → `nil` (`:179-182`); other values → free text |
| `priority:` | `N`, `<=N`, `>=N`, `none` | N must be an integer > 0 (`:214-219`); `priority:0`, `<3`, `>3`, `=3` → free text; legacy string priorities count as `none` |
| `due:` / `planned:` / `date:` | `today`, `overdue`, `none`, `<Nd` (N>0, suffix `d` only), `<YYYY-MM-DD` (strict ISO), plus `this_week` / `this_month` | `date:` = due, else planned (`:304-306`). `<7d` means today…today+7 **inclusive**, excluding past dates (`dates.ex:43-45`). `<ISO` is strictly before and includes done items. `due:overdue` excludes done/cancelled but looks only at the due date; `is:overdue` also counts planned dates. A week is **Sunday–Saturday** (`dates.ex:34-37`). Accepted on all three facets (`:190-197`), but suggested only for `date:` (`:125-137`). |
| `has:` | `due`, `planned`, `description`, `subtasks` | description = non-blank after trim |
| `is:` | `open` (not done/cancelled), `done`, `blocked`, `overdue`, `untriaged` (status nil **and** priority nil), `subtask` | `:202-207`, `:286-295` |
| `top:N` `newest:N` `oldest:N` `random:N` | N > 0 | limits run after all filters, **in typed order** if several (`:75`); `top:` drops unprioritised and done/cancelled (`:317-322`); `random:` reshuffles on **every** recompute (`:326`) |

- After the query, the chosen **sort** is applied (`todo_store.ex:365-367`). With sort "Default", `top:` keeps its priority order.
- Suggestions (`:91-102`) take the last whitespace fragment: a bare word offers facets by prefix; `facet:partial` offers that facet's values. `oldest:` and `random:` are never offered as facets (`:106-117`).

**Suspicions**
- **Suspicion:** `due:<2026-9-5` (not zero-padded) is silently free text, so it matches nothing.
- **Suspicion:** `random:N` reshuffles on every keystroke, every write and every external memex event, so the cursor and rows jump.

---

## 5. Filter dropdown (`:filter_select`), sort dropdown (`:sort_select`), view dropdown (`:view_select`)

**Controls and gestures** (all `TodoMe.GUI.Widgets.Dropdown`, pure primitives)
- Press a control → opens and holds an input capture (`tools_bar.ex:565-568`, `620-623`).
- While open (`:572-602`):
  - hover highlights the option under the pointer (`:604-616`)
  - pressing an option chooses it and closes
  - pressing the control again closes
  - pressing a sibling control switches to that dropdown in one click
  - pressing anywhere else closes without choosing
- No keyboard navigation of an open list. Esc does not close it, except as a side effect of a view snapshot.
- Filter presets (`:50-65`) and the query each writes (`:654-668`):
  - Top priority → `top:25`; All → `""`; Active → `is:open`; High priority → `priority:<=8`
  - Next 30 days → `date:<30d`; This week → `date:this_week`; This month → `date:this_month`
  - Overdue → `is:overdue`; Needs triage → `is:untriaged`
  - Newest 20 / Oldest 20 / Random 20 → `newest:20` / `oldest:20` / `random:20`
  - Done → `status:done`; Cancelled → `status:cancelled`
- Choosing a preset runs `set_filter(:all)` + `set_search(query)` (`:642-646`).
- Sorts (`:67-76`) → `TodoStore.set_sort`: Default (store order), Priority (high first) = P1 first, Priority (low first), Due date (soonest) = action date (due, else planned), undated last, ties by title (Q-030), Newest first, Oldest first, Title A-Z, Title Z-A.
  - Unprioritised items go last in both priority sorts (`sort.ex:20-36`). Missing created dates go last.
  - Title sort is case-insensitive with no secondary key; ties keep the incoming order (stable sort).
- Views (`:81-85`): List / Kanban / Calendar → `ViewStore.show_list|show_kanban|show_calendar` (`:650-652`).

**Rules**
- Boot state: filter `{:top_priority, 25}` with an empty bar (`todo_store.ex:33`), using `Core.Query`, not the query language. TODOs without a priority are hidden at boot.
- The board and the calendar ignore the filter and the search.

**Spex:** 03 (Needs triage, Done, priority sort, sort resets scroll), 26 (hover highlight, click outside closes, hover then click chooses), 28 (presets fill the bar), 30 (view dropdown: each view, menu closes on an external view change).

**Suspicions**
- **Suspicion — after any preset the Filter control always reads "All".** `selected` is `todos.filter`, which is now `:all` (`tools_bar.ex:496`). "Top priority" is shown only at boot. Clearing the bar afterwards shows *everything*, not the top 25.
- **Suspicion — preset results differ from the old `Core.Query` semantics** (the comment at `tools_bar.ex:640` says "results are unchanged"):
  - "Needs triage" was *priority nil and not terminal* (`query.ex:33-35`); `is:untriaged` requires status nil **and** priority nil. An in-progress TODO with no priority is no longer listed.
  - "Active" was status nil/in_progress (`query.ex:13-15`, which also lists the dead "pending"/"unknown"); `is:open` also includes **blocked**.
- **Suspicion — an open toolbar dropdown can go dead while still drawn.** Any view snapshot (for example the status message auto-clearing 4 s after a create or delete, `view_store.ex:23,173-187`) releases the capture and sets `open_dropdown: nil` **without re-rendering** unless mode, dialog or focus changed (`tools_bar.ex:161-184`). The list stays drawn, hover stops, and clicks on options do nothing. Repro: create a TODO, then open Sort within 4 s and wait.
- **Suspicion — the Filter list opens down only** (`:512`). 14 rows × 32px is 448px, so short windows push options past the window edge. (Confirmed: B-086, fixed shift 20261013-231001; the bar's lists now pin between the window top and the status bar, spex 65.)

---

## 6. Menubar (IconMenu at the right of the tools bar)

**Controls and gestures** (`tools_bar.ex:674-729`)
- **TODO menu** (icon `:file`): New TODO, Open TODO, Edit TODO, Complete / reopen, Delete TODO. Labels and shortcuts come from Commands; each runs `Commands.actions` directly, bypassing the keymap scope (`:771-779`).
- **View menu**: List / Kanban / Calendar as checkmark Toggles (`menu_view_*` → show_*; the bar closes the menu, `:284-288`), then "Keyboard shortcuts".
- **Settings menu** (icon `"*"`):
  - "Time zone" section, then "System clock" plus 18 IANA zones (`clock.ex:22-41`) as Toggles → `TodoStore.set_time_zone` + close (`:290-294`).
  - "Save Settings as Default" → `TodoStore.save_settings()` → status line "Saved settings to <path>" or an error (`:761-769`).
- Hovering an icon while a dropdown is open switches menus. Tooltips appear after 600 ms. Esc closes.
- A click shield: an invisible `input:` rect sized to the open dropdown, so a click on a row doesn't reach a card underneath (`:369-374`, `786-806`).

**Spex:** 32 (View menu switches views, a row click doesn't reach the list, TODO menu runs commands, time-zone change, save as defaults).

**Suspicions**
- **Suspicion — clicking an already-checked Toggle can leave no row ticked.** The widget flips the tick locally; menus are re-synced only when the zone or mode actually changes (`:152`, `:182`). Clicking the current zone or view can leave every row unticked.
- **Suspicion — the IconMenu takes clicks without hit-testing** (`icon_menu.ex:96`), so it reacts **through modal scrims**. Clicking the dimmed menubar area while a dialog is open both closes the dialog and opens a menu underneath it.
- **Suspicion:** the Settings dropdown is about 21 rows × 28px, roughly 590px. It can overflow short windows.
- **Suspicion:** TODO-menu cursor commands quietly do nothing when there is no cursor (`commands.ex:296`), with no feedback.
- **Keys with a menu open (B-413, fixed):** two processes capture the keyboard while a menu is open, IconMenu (`[:key, :codepoint]`) and, on top, the bar (`[:key, :cursor_scroll]`). A key the bar re-sends before IconMenu's `{:dropdown_closed}` reaches IconMenu and is dropped, so the bar holds it in `menu_key` until then (spex 299).

---

## 7. List pane (`todo_list_pane.ex`)

**Controls and gestures**
- Card press anywhere (`{:todo_card, uuid}`) → `set_cursor` + `open_details` (`:161-167`).
- Checkbox press (`{:todo_check, uuid}`) → `toggle_complete` (`:156-159`).
- Hover row highlight via requested `:cursor_pos` (`:244-263`). Suppressed over the scrollbar lane and while a dialog is up.
- Mouse wheel: 30px per tick (`:229-242`). Only when the pointer is inside the pane.
- Scrollbar (Widgex.Scrollable):
  - thumb drag with capture (`:175-184`, `204-217`)
  - pressing the bare track jumps there, then drags (`:188-202`)
  - release (`:219-227`)
- The keyboard cursor auto-scrolls into view on each snapshot (`:333-348`).
- Card content (`todo_card.ex`):
  - accent bar (cursor / overdue / status colour)
  - checkbox, title ellipsised, `n/m` subtask pill, `↳ parent` badge, priority badge
  - status pill, tags (≤40% width), date label "due/overdue YYYY-MM-DD"
- Visual states: cursor = filled row + accent bar; selected (open in details) = outline; hover = lighter fill (`todo_card.ex:79-101`).
- Empty states (`:444-449`):
  - "No TODOs match "<q>"" (search running)
  - "No TODOs yet / press n…" (no TODOs at all)
  - "Nothing in this filter"

**Spex:** 02 (wheel, ends reachable), 09 (checkbox completes), 06 (click opens), 11, 25 (thumb drag, track press, scrollbar hover), 31 (list ignores the pointer under a dialog).

**Suspicions**
- **Suspicion — the date label always says "due"** even when the date shown is a *planned* date (`todo_card.ex:198-216`, which uses `action_date`).
- **Suspicion — Shift turbo scroll is dead code.** `handle_put({:set_turbo,_})` and `{:ensure_visible,_}` are never sent by anyone (`:137-141`). The PRD claims turbo scroll is Met. *(Confirmed and fixed as B-109, shift 20261014-051001: the pane now watches Shift itself; `{:ensure_visible,_}` is still unsent.)*
- **Suspicion — the wheel scrolls the list while a modal is open.** The hover handler checks `modal?`; the wheel handler does not (`:229-242`).
- **Suspicion — hidden rows may still be clickable.** Rows scrolled above or below the pane may be hit-testable through the tools bar or status bar if Scenic's hit-testing ignores the scroll clip. Try: scroll down, then click a blank part of the tools bar or the title area.

---

## 8. Kanban pane (`kanban_pane.ex`)

**Controls and gestures**
- Five columns from `board` (`kanban.ex:6-12`): Untriaged, In progress, Blocked, Done, Cancelled. Headers show a count; empty columns say "empty".
- Card press → drag *candidate* with input capture (`:104-113`):
  - movement over 8px → dragging, with a ghost card and an accent outline on the target column (`:115-125`, `254-291`)
  - release without dragging = click → `set_cursor` + `open_details` (`:127-147`)
  - release while dragging → `set_status(uuid, column)` from **x only** (`:176-197`)
- Checkbox press → `toggle_complete` immediately (`:96-99`).
- Wheel scrolls only the column under the pointer, clamped (`:149-168`).
- Keys: `j` `k` move within a column; `h` `l` / `←` `→` change column, skipping empty ones and keeping the row index where possible (`cursor.ex:104-136`); `<` `>` step the status in board order (`cursor.ex:160-170`).
- Card order: priority ascending (P1 first, unprioritised last), ties newest first (`kanban.ex:14-29`).

**Rules**
- The board always shows **all** TODOs, ignoring filter and search (`todo_store.ex:343`).
- Any status other than in_progress/blocked/done/cancelled lands in Untriaged, including legacy meta statuses (`kanban.ex:31-35`).

**Spex:** 10 (switch, `>`/`<`, back to list), 22 (long-column scroll, drag to another column, click without movement opens), 20 (triage journey).

**Suspicions**
- **Suspicion — the cursor jumps away after `<` `>` / space on a card hidden by the list query.** After any write the cursor is re-resolved against `visible` (the list's filtered set), not the board (`todo_store.ex:348`). A card outside the current filter (for example any Untriaged card under the boot top-25 filter) loses the cursor. **Confirmed and fixed: B-238 (shift 20261015-190001, spex 138): the store is told the cursor's view (`TodoStore.cursor_view/1`); on the board the cursor keeps its card, and leaving the board brings it back to a list row (Enter had opened a TODO the list hid).**
- **Suspicion — keyboard movement does not scroll the column.** There is no ensure-visible for the board, so `j` in a long column walks the cursor off-screen. **Confirmed and fixed: B-234 (shift 20261015-184001, spex 137).**
- **Suspicion:** there is no hover highlight on the board; `hover` is never set (`:39`, `:353`).
- **Suspicion:** a drop just left of the pane's x=0 maps to column 0 (`trunc` of a small negative number is 0, `:191`). A drop over the details pane, when it is open, is a no-op. **Checked shift 20261015-190001:** a drop outside the pane (title bar, status bar) set the column under x (**B-240**, fixed: `drop/3` asks `within?/2`), and the ghost crashed the board near the left or top edge (**B-239**, S1, fixed); spex 139.
- **Suspicion:** cards scrolled under a column header may still be hit-tested through it. The column group is clipped (`:331-332`), but Scenic hit-testing may not honour clipping. **Confirmed and fixed: B-235 (shift 20261015-184001): the header was drawn under the cards; it is now drawn over them with an `input:` strip.**
- **Suspicion:** the README and help text don't mention drag; the PRD says drag is "Absent".

---

## 9. Calendar pane (`calendar_pane.ex` + calendex `MonthPane`)

**Controls and gestures**
- Month grid, Sunday first, 6 weeks. Today is filled green. The selected day has an outline. A dot plus a count marks days with entries.
- Press a day cell `{:cal_day, date}` → select it, including out-of-month days, without changing the month (`:108-110`).
- `<` / `>` header buttons `{:cal_prev}` / `{:cal_next}` → previous/next month (`:112-120`).
- Day panel (right side, 320px): heading "Weekday, Month D"; button "+ TODO on this day" → `ViewStore.open_new_todo(%{due_date: day})` (`:128-131`); entry rows `{:cal_entry, uuid}` → `set_cursor` + `open_details` (`:122-126`) with a kind label due/planned/tagged.
- No keyboard navigation in the calendar. `c` toggles back to the list; Tab goes to the list (see §2 for the j/k crash).

**Rules**
- Entries come from **all** TODOs via `Calendex.entries`. It reads meta due/planned **and** ISO `YYYY-MM-DD` tags; one entry per TODO per day, precedence due > planned > tagged.
- When "today" changes (time-zone change or midnight), the grid recentres and the selected day resets to today (`:75-91`).
- Layout: grid width is at least 380px, plus a 320px panel (`:176-188`).

**Spex:** 24 (`c` opens it, a dated TODO is reachable, put a TODO on a day, `c` returns).

**Suspicions**
- **Suspicion — changing a due or planned date leaves the TODO on the old day too.** Old ISO date tags are kept on purpose (`memex/todos.ex:96-98`), so the old day shows a "tagged" entry.
- **Suspicion — the day panel slides under an open details pane.** With details open the pane is half width, but the grid stays ≥380px plus the 320px panel. The panel then sits partly under the details pane; it is hidden, but its rows and button may still be clickable through blank parts of the details pane.
- **Suspicion — `planned_date` given as a week map** (`the_week_beginning_on`): verify how calendex places it.

---

## 10. Details pane — viewer (`todo_details_pane.ex`)

**Controls and gestures**
- `×` close (`:close_details`, top-right) → `close_details` (`:192-195`, drawn `:817-828`).
- Title (heading), tags (`TagsRow`, display only), tiles Created / Modified / Due (`:568-593`).
- Status dropdown, Priority dropdown, and the Due and Planned date pickers (§12).
- Description: read-only, word-wrapped, clipped to the available height with **no scrolling or overflow marker** (`:604-646`). "(no description)" when empty.
- Subtasks section (§13). History: the 4 newest entries plus "+ N earlier", or "nothing recorded yet" (`:734-768`; `history.ex:49-52`). Since B-158 "+ N earlier" (`:history_earlier`) and "N newer" (`:history_newer`) page four at a time (`History.page/3`, the pane's `history_offset`); a window too short for History says "history hidden: window too short" (B-159).
- Buttons: Complete / Reopen (toggle), Edit (→ `set_editing(true)`), Delete (danger → confirm dialog) (`:785-813`; handlers `:179-190`).
- If the open TODO vanishes (deleted elsewhere), the pane shows "This TODO is no longer here" (`:478-496`).

**State.** `ViewStore.open_details / close_details / set_editing / open_dialog(:confirm_delete)`; `TodoStore.toggle_complete`.

**Rules.** Opening details does not move keyboard focus; the list keeps the keyboard (`view_store.ex:129-134`). The cursor and the open TODO are separate (cursor = filled row, open = outline).

**Spex:** 06 (keyboard open, Esc close, × close, click open), 08 (status/priority dropdowns), 09 (delete asks first).

**Suspicions**
- **Suspicion — long descriptions are silently truncated** in the viewer, with no indicator.
- **Suspicion:** only the first 60 characters of a history entry and the first 30 of a subtask title are shown (`:776`, `:714`).

---

## 11. Details editor (title + description)

**Controls and gestures**
- Enter via `e`, the Edit button, or the TODO menu → "Editing" view with `:title_editor` and `:description_editor` (`:830-893`).
- Save: **Save** button (`:171-172`) or **Ctrl+S** (`{:save_requested}` `:323`, only while a field has focus). Saves title and description together (`:333-350`).
- Cancel: Cancel button (`:174-177`) or Esc (field `:325-328` and global).
- Hint line: "ctrl+s saves, esc cancels".

**State.** `TodoStore.update_todo(uuid, %{title, description})` → `Memex.TODOs.update_details` (`memex/todos.ex:141-152`).

**Rules**
- The draft lives only in the component. While editing, incoming store snapshots do **not** redraw the pane (`:84-88`).
- Title is trimmed, and a write is skipped if unchanged. An unchanged description is skipped.
- Validation: title not blank (`memex/todos.ex:288-315`).
- Switching to another TODO, or entering or leaving edit, re-syncs the draft from storage (`:91-109`).

**Spex:** 07 (edit title via Save button, cancel edit). **Ctrl+S is never exercised by any spex.**

**Suspicions**
- **Suspicion — saving a blank title throws the edit away.** `save/1` always calls `set_editing(false)` (`:343`); validation fails later in the Memex layer. The editor closes, the draft is lost, and the only sign is "! Title can't be blank" in the status bar.
- **Suspicion — Enter in the title editor cancels the edit, or opens another TODO** (via the root keymap; see 0.3).
- **Suspicion — Tab in the title editor switches list↔kanban** (Tab emits `{:tab_pressed}` to the pane's catch-all, while the root runs `toggle_mode`). No Tab between the two editor fields.
- **Suspicion — the `Delete` key or typing `x`/`n`/space/`j` while editing triggers app commands** (0.3).
- **Suspicion — overlapping text fields both take focus.** Each TextField hit-tests clicks itself (`reducer.ex:430-461`). Opening New TODO (button or menu) while editing, then clicking into the dialog's description where it overlaps the details description editor, can focus both; typing then changes the details draft as well.
- **Suspicion — the title editor may not be focused after `e`.** The pane's `handle_put(:focus)` can arrive before the coalesced `:render_now` has created `:title_editor` (`:130-136`). Check whether typing straight after `e` reaches the field.

---

## 12. Metadata: status, priority, due and planned dates (immediate save)

**Controls and gestures**
- **Status dropdown** `:status_select` (x=md, 170px wide): Untriaged, In progress, Blocked, Done, Cancelled (`status.ex:21`) → `TodoStore.set_status` (`:276-278`).
- **Priority dropdown** `:priority_select`: No priority, P1, P2, P3, P5, P8, P13, P21, P34, P55, P89 (`:38-50`) → `set_priority`.
- Dropdowns open down or up depending on room (`dropdown.ex:193-195`; `:561`). Hover, sibling switching and click-outside close behave as in the toolbar (`:199-274`).
- **Due date** and **Planned** pickers: press the button → calendar popup (‹ › month nav, day cells, **Clear** shown only when a date is set) → `{:date_selected}` / `{:date_cleared}` → `set_due_date` / `set_planned_date` (`:290-304`).

**Rules**
- Every change is its own write, which creates a history entry and fires a memex event.
- Setting a date also adds an ISO `YYYY-MM-DD` tag (`memex/todos.ex:82-89`, `121-126`); clearing a date leaves the tag.
- Choosing the current value again: `write_status` with an unchanged status is skipped (`memex/todos.ex:171`), but priority and dates are written anyway.
- Overdue = due < today; or, with no due date, planned < today (week-planned: before this week's Sunday) (`dates.ex:61-84`).
- Card colours: done green > overdue red > blocked orange > in-progress yellow > cancelled slate > grey (`colors.ex:6-17`).
- Legacy string priorities ("high") show as "No priority" and filter as unassigned.

**Spex:** 08 (status and priority dropdowns), 23 (pick a due date in the New TODO dialog), 20 (triage). **No spex for the details Due/Planned pickers or Clear.**

**Suspicions**
- **Suspicion — clicks pass through the open date calendar.** The DatePicker's popup (~240×300 below y=246) has no `input:` of its own and takes clicks without hit-testing (`date_picker.ex:109,137-153`). On shorter windows it overlaps subtask checkboxes and rows (`frame.h-330…`) and possibly the Complete/Edit/Delete buttons. Clicking a day may *also* toggle or open a subtask, or press a button underneath.
- **Suspicion — on short windows the Priority list opens upward off the top of the pane, under the tools bar** (11 rows, 352px, opening up from y=164). → confirmed and fixed: B-051.
- **Suspicion — a legacy `meta["status"]` (e.g. "pending") disagrees across the UI.** The card pill says "Pending" (`todo_card.ex:180-183`), the dropdown says "Untriaged", and the board column is Untriaged. → confirmed: B-050 / Q-012.
- **Suspicion — the DatePicker has no keyboard access** and no way to type a date.

---

## 13. Subtasks

**Controls and gestures** (details viewer)
- Header "Subtasks" or "Subtasks  d of n done" (`:672-691`).
- Up to **4** child rows: checkbox `{:subtask_check}` → `toggle_complete` (`:152-159`); title `{:subtask_open}` → set cursor + open the child (`:161-165`).
- "+ N more" is plain text, not clickable (`:723-730`).
- Add field `:subtask_field`, Enter → `TodoStore.add_subtask(parent, text)`, then the field clears (`:281-288`). Blank text is ignored.
- List cards show an `n/m` pill on parents (green when all are done) and `↳ parent title` (24 characters) on children (`todo_card.ex:126-158`). The board shows the pill only.
- Query: `has:subtasks`, `is:subtask`.

**Rules**
- A subtask is stored as `meta["parent_uuid"]` plus a link with `kind: "subtask_of"` (`memex/todos.ex:107-117`, `247`).
- Single level, no cascade (completing every child does not complete the parent).
- `would_cycle?` exists (`subtasks.ex:52-54`) but is unused, since there is no re-parenting UI.

**Spex:** 29 (add two subtasks through the pane, complete a child from the parent).

**Suspicions**
- **Suspicion:** a failed subtask add is **silently dropped** (`todo_store.ex:270-271` sets no `last_error`).
- **Suspicion — deleting a parent orphans its children.** No cascade: the `↳` badge disappears (parent title unknown), but `is:subtask` still matches them.
- **Suspicion — the 5th and later children are unreachable from the pane.**
- **Suspicion — the subtask field leaks shortcuts and survives Esc focused** (0.3). Holding Enter could add duplicates (Enter repeats are handled, `reducer.ex:104-111`).

---

## 14. Tags

**Controls and gestures** (New TODO dialog only; details and cards are display-only)
- `:tag_field`: focus shows the whole vocabulary as bubbles (`new_todo_dialog.ex:241-247`); typing narrows by case-insensitive substring (`:556-564`).
- Enter adds the typed tag, existing or new (`:263-266`, `517-530`). Clicking a bubble adds it (`:335-341`).
- The wheel over the bubble band scrolls it (`:319-328`).
- Chosen tags appear as chips "tag x"; clicking a chip removes it (`:343-348`, `705-733`).

**Rules**
- Tags are trimmed, de-duplicated, and blanks dropped (`:519-521`; `memex/todos.ex:258-274`). The vocabulary leaves out `#TODO` and `\d{4}-\d{2}-\d{2}` tags.
- No editing of tags on an existing TODO (PRD PR-EDIT-06 Absent; `update_details` has no `:tags`).

**Spex:** 27 (create with tags + due date gives all date spellings; vocabulary on click, typing narrows, click adds, chip removal), 31 (band waits for focus; band scrolls).

**Suspicions**
- **Suspicion — chips that don't fit the row are not drawn and cannot be removed**, yet they are still saved (`:710-712`).
- **Suspicion — tags with spaces, mixed case or ISO-looking text misbehave:**
  - a tag with a space is accepted but can never be matched by `tag:`
  - a typed `2026-01-01` tag vanishes from the vocabulary and becomes a calendar entry
  - case variants (`Home` / `home`) are separate tags.

---

## 15. Complete, reopen and status transitions

**Controls and gestures**
- Space (cursor), the card checkbox (list or board), Complete/Reopen in details, a subtask checkbox, TODO menu → Complete / reopen. All call `toggle_complete` (`todo_store.ex:278-281`).
- `<` `>` (board order: untriaged → in_progress → blocked → done → cancelled; clamped at the ends, no-op) (`cursor.ex:160-170`).
- Drag to a column; the Status dropdown.

**Rules**
- Toggle: done → **nil (untriaged)**, anything else → done.
- Completing the row under the cursor moves the cursor onto the row that takes its place, not back to the top (`cursor.ex:50-64`).

**Spex:** 09 (checkbox, space), 10, 20, 22.

**Suspicions**
- **Suspicion — reopen loses the previous status.** An in-progress or blocked TODO that is completed then reopened comes back as Untriaged. Toggling a *cancelled* TODO marks it done.
- **Suspicion — `>` from Blocked goes to Done, and `>` from Done goes to Cancelled.** Check this matches what users expect.

---

## 16. Delete and the confirm dialog (`confirm_delete.ex`)

**Controls and gestures**
- Open with `x` / `Delete` (opens the cursor's TODO first if none is open, `commands.ex:252-259`), the details Delete button, or TODO menu → Delete.
- Dialog: "Delete this TODO?" plus the title (first 52 characters).
  - **Keep** → close (`:91-94`).
  - **Delete** → `TodoStore.delete_todo` + `close_details` + status "Deleted "…"" (`:76-89`).
  - Click on the scrim outside the panel → close (`:104-109`).
  - Esc → close.
- The target is captured when the dialog opens (`:121-129`).

**Rules.** Soft delete in the memex (`memex/todos.ex:157-167`). **No undo, trash or restore in the app.**

**Spex:** 09 ("deleting asks first").

**Suspicions**
- **Suspicion — you cannot confirm a delete from the keyboard.** Enter, `y` and `d` do nothing in the dialog (the dialog scope blocks them), so it needs the mouse.
- **Suspicion — `?` while confirming replaces the dialog with Help.**
- **Suspicion:** a `defp inside_panel?` sits between `handle_input` clauses (`:111-119`), which produces a compiler "clauses should be grouped" warning.
- **Suspicion:** "Deleted …" is shown before the cast's result is known. A failed delete then shows two contradicting messages: the error outranks the status message.

---

## 17. New TODO dialog (`new_todo_dialog.ex`)

**Controls and gestures**
- Open with `n`, the toolbar "New TODO" button (acts on press, `tools_bar.ex:523-526`), TODO menu → New TODO, or calendar "+ TODO on this day" (due date pre-filled).
- Panel 560×556, centred. Fields:
  - Title (Enter = create)
  - Description (multi-line)
  - Tags (§14)
  - Priority dropdown (P1 "now" … P89 "someday", opens **up**)
  - Status dropdown (opens up)
  - Due DatePicker
  - **Cancel** and **Create** buttons (`:673-687`)
- Tab / Shift+Tab cycle Title → Description → Tags (`:306-313`, `443-458`); stray tab characters are stripped (`:465-473`).
- Esc: close (field and global). A click outside the panel closes it; the date calendar hanging below the panel is exempt (`:417-420`, `475-497`).

**State.** On submit: `TodoStore.create_todo(draft)` + `close_dialog` (`submit/1`); since B-023 the tools bar says "Created …" (plus ": hidden by the … filter" / "the search") when the snapshot's `last_created` changes (`tools_bar.ex` `announce_created/2`). Draft: `%{title, description, priority, status, tags, due_date}`. **No planned date in this dialog.**

**Rules**
- Each opening starts a fresh draft (`:126-161`). Fields are blurred on close (`:163-175`).
- Validation: a blank or whitespace title shows a red "Title is required" (`:511-513`).
- One storage write per create. A due date also adds the ISO tag (`memex/todos.ex:258-274`).

**Spex:** 05 (type and create, blank refused, cancel discards), 21 (button keeps working, capture keeps filter/sort/place), 23 (click into description and type, pick a due date), 27, 31 (Tab/Shift+Tab, band, list ignores the pointer).

**Suspicions**
- **Suspicion — typing `?` closes the dialog and loses the draft** (0.3).
- **Suspicion — holding Enter in the title can create duplicate TODOs** (repeats count; the second submit can land before close/blur).
- **Suspicion — the "Created …" status message is unconditional.** A storage failure shows "Created" and then the error. *(Gone with B-023: "Created" is said only once the write has landed.)*
- **Suspicion — a planned date set by the setter gets an ISO tag; one set at creation would not** (`put_new_tags` only tags `due_date`, `memex/todos.ex:259-263`). Unreachable from the UI today, since the dialog has no planned date.
- **Suspicion — short windows** (<556px) clip the panel. The up-opening priority list was sized to fit 556px exactly.

---

## 18. Help overlay (`help_overlay.ex`)

- Open with `?` or View menu → Keyboard shortcuts. Close with Esc or **any click anywhere** (file lines 68-71).
- Content is generated from `Commands.shortcut_lines()`.
- **Spex:** 12.
- **Suspicion:** the help omits the dialog, editor and query-language keys (see §2). Help over another dialog *replaces* that dialog.

---

## 19. Status bar (`status_bar.ex`)

- Left side: "N of M TODOs", "N matching "<q>"", or "no TODOs yet" (`:131-137`).
- Right side, in priority order (`:92-115`):
  1. `"! " <> last_error` in red
  2. a transient message, cleared after 4 s using ref stamping (`view_store.ex:173-191`)
  3. hints for the current context (`:139-146`): dialog / search / details / kanban / list.
- **Suspicion — `last_error` sticks until the next *successful write*.** A refresh does not clear it (`todo_store.ex:310-322`, `330-331`), so a single failed create or blank-title save leaves a red error up indefinitely.
- **Suspicion — the "details" hints only show while editing** (focus `:details`), and then they say "e edit", which makes no sense there.
- **Suspicion — long search text or file paths can overlap.** Both texts are unclipped: the count on the left, the message on the right.

---

## 20. Settings persistence and time zone

- Persisted: **only `time_zone`** (`settings_file.ex:21`), written to `$XDG_CONFIG_HOME/todome/settings.json` or `~/.config/todome/settings.json` (`:24-27`, `:85-87`), or the `:settings_path` app env (test).
- Written only by Settings → "Save Settings as Default" (`tools_bar.ex:761-769`). A zone change applies to this session immediately and is lost on restart unless saved.
- Loaded once in `TodoStore.init` (`todo_store.ex:175-178`):
  - a missing file means no settings
  - malformed JSON or a non-map logs a warning and is ignored (`settings_file.ex:39-51`)
  - unknown keys and invalid zones are dropped (`:72-83`)
  - `"system"` maps to `:system`.
- The zone affects: today, overdue, this week/month, `<Nd`, the calendar's today highlight, and the calendar resetting its selected day (`clock.ex`, `calendar_pane.ex:75-91`).
- **Not persisted:** view mode, filter, sort, search, scroll, cursor, the open TODO, window size.
- **QA cases:** hand-edit the JSON (bad JSON, `"time_zone": "Mars/Base"`, extra keys); read-only config directory (expect "Could not save settings: …"); change the zone around midnight.
- **Spex:** 32 (zone change, save defaults).

---

## 21. Resize and layout

- `{:viewport, {:reshape, …}}` → recompute frames and reframe every child (`root_scene.ex:84-87`; `renderizer.ex:230-266`).
- The tools bar only resizes its background on a width change; the widgets keep their positions (`tools_bar.ex:206-226`).
- The list pane resets its viewport and clamps the scroll.
- The dialogs re-centre and keep their drafts (`new_todo_dialog.ex:197-202`).
- **Spex:** 12 ("resizing the window").
- **QA:** very narrow windows (<1205px clips the menubar; kanban columns get very thin; calendar overflow); very short windows (dropdown directions; details layout pinned to `frame.h-330`, `-196`, `-150` can overlap; dialog clipping); resize while editing, while a dropdown is open, while dragging a card, while the date calendar is open.

---

## 22. Undo, history and external changes

- **No undo anywhere:** no app-level undo, no TextField Ctrl+Z in direct mode, no trash.
- History timeline: read-only, newest first, tolerant of malformed entries (`history.ex:33-39`). The 4 newest are shown. Older pages since B-158.
- External memex writes trigger `TodoStore.refresh` through the EventBus listener (`event_listener.ex:23-28`). While editing, the details draft is unaffected.
- Malformed data is tolerated: bad dates count as missing (`dates.ex:10-27`); read or write failures go to `last_error` and the previous snapshot is kept (`todo_store.ex:327-338`).
- **QA:** edit the same TODO from another memex client while the details editor is open, then Save (last write wins on title/description); delete the open TODO from outside (expect "This TODO is no longer here").

---

## 23. Spex coverage map (files → what they drive)

| Spex | Drives |
|---|---|
| 01 | launch shows the list |
| 02 | wheel scroll, first row matches the query, ends reachable |
| 03 | Needs triage / Done presets, priority sort, sort resets scroll |
| 04 | search a description word, clear, no-match message |
| 05 | create via title + Create, blank refused, Esc cancels |
| 06 | open via keys or click, close via Esc or × |
| 07 | edit title + Save button, Cancel |
| 08 | status and priority dropdowns save |
| 09 | checkbox completes, space completes, delete asks |
| 10 | Tab to board, `>`/`<`, Tab back |
| 11 | j/k, clamp, Home/End, cursor survives a search |
| 12 | help overlay, window resize |
| 20 | triage journey |
| 21 | New TODO button, capture keeps context |
| 22 | column scroll, drag to a column, click-to-open |
| 23 | click into description and type, due-date pick |
| 24 | calendar `c`, entry opens, "+ TODO on this day", `c` back |
| 25 | scrollbar thumb, track, lane hover |
| 26 | dropdown hover, click outside, hover then choose |
| 27 | tags + due date spellings, vocabulary bubbles |
| 28 | facet query, suggestion popup, presets fill the bar |
| 29 | add subtasks, complete a child |
| 30 | view dropdown (each view, closes on an external change) |
| 31 | label band gating, Tab/Shift+Tab, band scroll, list ignores the pointer under a dialog |
| 32 | View menu, row click shield, TODO menu, zone change, save defaults |

**Never driven by a spex:**
- Ctrl+S, Ctrl+A/C/X/V, the clipboard
- PgUp/PgDn, `h`/`l`, keypad Enter, the Delete key, `x` via keyboard
- Esc in the calendar; any key in the calendar other than `c`
- details Due/Planned pickers and Clear; the planned date at all
- the "+ N more" subtasks; deleting a parent
- the `random:` preset; multiple limits
- real key events while a text field has focus (the spex infrastructure cannot: `send_text` sends codepoints only)
- Caps Lock; key repeat
- the Settings file load error paths (spex 32 only covers saving)
- blank-title save in the editor
- typing `?` in fields.

---

## 24. Ranked suspicions for the first QA sessions

1. Paste does nothing: xclip-only adapter, no adapter configured, Wayland machine; errors swallowed (0.2).
2. Real typing in the details editor and the subtask field fires list shortcuts. Enter cancels the edit, Delete or `x` opens the delete confirmation, space toggles completion (0.3).
3. `j`/`k`/arrows/Home/End/PgUp/PgDn in Calendar crash and restart the RootScene (§2).
4. `?` typed in any field opens Help; in the New TODO dialog the draft is lost (0.3, §17).
5. Esc leaves the subtask field focused and hidden, which can create phantom subtasks (0.3, §13).
6. Saving a blank title in the editor discards the edit (§11).
7. After clicking outside the search bar, focus stays `:search`: shortcuts dead, popup still showing (§3).
8. Caps Lock disables every shortcut (0.4).
9. Filter control always shows "All" after a preset; Needs triage and Active changed meaning (§5).
10. Clicks pass through the open date calendar to subtask rows or buttons (§12).
11. Toolbar dropdown goes dead but stays drawn when a status message clears (§5).
12. Kanban cursor jumps after `<`/`>` on cards outside the list filter; no auto-scroll on the board (§8).
13. Card date label says "due" for planned dates; old date tags keep TODOs on their former calendar days (§7, §9).
