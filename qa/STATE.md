# QA loop: state (the baton)

Every shift rewrites this file. Keep it under about 80 lines: it is a
handoff, not a history (history goes in LOG.md).

- **shift-count:** 314 (shift 20261019-075001, **QA**, in progress:
  the owed full run, as quarters: **lower-b** (77 files: 323 324 325
  327 328 added) started 07:51, log `/tmp/qa_s314_lowerb.log`,
  meanwhile code-reading the core loop for leads. Shift 313: B-456,
  B-457 fixed (`tools_bar.ex` `resync_menus/1`). Last full run 320/320
  on 2026-10-19 (shifts 307-309).
- **Contrib:** pinned `dae0a04`. B-160's proposed "a text put clears
  the undo stack" would break B-443/B-448/B-453: ask for an explicit
  `{:action, :clear_history}` (note in B-160). Patches waiting for the next bump:
  B-340 (Q-056), B-229 (Q-057), **B-362** (Q-063; spex 249 parked),
  **B-455** (`qa/patches/b455_wrap_indent.patch`, which also closes B-338: not B-338's own patch; move parked spex 326 from
  `qa/patches/` into `test/spex/todo_me/`; green on a patched copy), **B-402** (`qa/patches/b402_date_picker_close.patch`: contrib `handle_put(:close)` + the pane's put). **B-160:** when contrib binds Ctrl+Z in
  `:direct` mode, delete the app's three Ctrl+Z clauses (pane editor,
  subtask field B-228, search bar), or spex 89/133 double-undo.
- **compile baseline:** **0** boundary, **0** other warnings (`qa
  compile`), and 0 app warnings in a **forced** compile (memelex prints
  18 of its own). A spex calling `TodoMe.Core`/`GUI` adds one per call.
- **unit baseline:** 481/481 (`qa test`, app **down**; right after
  `qa spex`, or B-037, it can fail 1-45: rerun until clean; shift 251
  had 41 once; shifts 252-253 clean first time).
- **refs:** `refs/qa/baseline` (pre-loop); `refs/qa/latest` = shift 313's end `220cacc` (B-457 `d36cc03`: `tools_bar.ex` `resync_menus/1` + `assigns.menu_dress`; B-456 `37441f8`: `todo_details_pane.ex` `editor/2` "Description" label at `{pad, 89}`); shift 312's end `7e80ad1` (B-455: qa/ files only, no app code); shift 311's end `0923317` (B-453 `9591391`: `todo_details_pane.ex` `undo_step_before_pick/3` on the link press route); shift 310's end `f306f07` (B-450 code `4b0467a`: `todo_details_pane.ex` `description_runs/2` + `link_runs/2`); shift 309's `4d42e29` (B-449: `validate.ex` `printable/1` drops U+200B/U+2060/U+FEFF, `query_lang.ex` `searchable/1`); shift 308's `9a826bf` (B-448: `field_text.ex` `put_cleaned/4`, dialog `cleaner/3`, pane `one_line/3` + `untabbed_description/2` (its `cleaned_caret/4` moved to FieldText), `tools_bar.ex` `put_cleaned_search/3`); shift 307's `5d3a663` (B-447: five spex only); shift 306's end `7653ae6` (B-446: `validate.ex` `valid_utf8/1`, `memex/todos.ex` `readable/1`; B-445 `82f181b`: `lib/gui/clipboard.ex`, `config/config.exs`); shift 305: (B-443 `422246f`: `validate.ex` `printable/1`, dialog `untabbed/3`, pane `cleaner/3` + `cleaned_caret/4`; B-444 `tools_bar.ex`; before: `d3ba6f4`/`6244388`/`d98794d`: B-442, `todo_details_pane.ex` `untabbed/3`, `untabbed_description/2`; `3a68426`: B-441, `confirm_delete.ex` only; B-440 `2ec46d9`, list pane).
  Next **B-458**, **Q-078**, spex **329** (249 and 326 are parked, taken) (76 parked; B-103/104 twice).
  `git diff refs/qa/latest` lists untracked files (calendar_pane.ex,
  confirm_complete.ex, the .orig) as deleted: they are on disk; ignore.
  Match `status_message` (carries `at:`) as a subset, never with `==`.
- **Stray files:** `…/todo_details_pane.ex.orig`, `…/new_todo_dialog.ex.orig` (not ours). `qa key` has
  no `slash` or `period`: `qa type '/'`, `qa type '>'`. After `qa restart`, `qa reset`. A press in a
  12 px field's **lower half** puts the caret at column 0 (B-220): press
  at y−8. `qa view` maps span lines: `grep -A3 status_message`.
- Older notes: `git show ef64874:qa/STATE.md`. A drawn row's state
  by pixel: `qa/lib/xgrab.py` frames + `read_png` from
  `qa/patches/crop.py` (`/tmp/s261/px.py` was the probe; cursor fill
  (60, 80, 120), plain row (72, 74, 96)).

## In progress

Shift 314: the full run's quarter **lower-b** (started 07:51) holds
`:77`. If cut off: its result is in `/tmp/qa_s314_lowerb.log` and the
newest `qa/.runtime/spex-*.log`; then lower-a, upper-a, upper-b remain
(one per shift, in minute 1; a whole `qa spex` is ~80 min, too long).

## Next up (in order)

1. **Shift-count 314 owes the full spex run** (`qa spex`, background,
   `timeout: 1800000`; start it in the first 3 minutes); it also checks
   B-457's `tools_bar.ex` change (any menubar spex red: look at
   `resync_menus/1` first). B-456 added a
   "Description" text to the editor: a spex that counts "Description"
   runs or waits for its absence would show it (none found by grep).
   Next is a feature turn only if a Q-044..Q-077 `ANSWER:` arrives (none
   at 07:30, 2026-10-19). Else a core lead: more fresh-eyes walking of
   the core loop by mouse (the delete confirm from the pane, the date
   pickers on a TODO in the list's done group, the TODO menu routes), or
   B-393. C-02's leftovers are done (shift 312's log).
   **Never pipe `qa clip-set`**; raw bytes, a `\n` or U+200B:
   `ScenicWidgets.Clipboard.System.copy/1` in a `qa eval`.
2. Live clock edges can only be run when the clock is there: a shift
   spanning 23:59-00:01 AWST on a **Saturday** (week edge) or **Sat Oct
   31** (month edge) should replay `qa/.runtime/s296/midnight.sh`'s stage
   (with `date:this_week` / `date:this_month` in the box). Sun→Mon is done.
3. B-393 (S4, sketch in the entry: draw only rows near the viewport;
   risky, drive 251 281 282 283 284 109 100 164 02). Peripheral after:
   B-396 (the board's Page Down), B-384's `kanban_pane.ex:580` and
   `calendar_pane.ex:384`; B-432's board leftovers (`<` on Cancelled).
4. Leads not filed: C-20 waits on Q-058. A semantic id's
   `wait_for_on_screen?` stays true after its box goes: check with a
   shot. A press below a description's text puts the caret at its start
   (B-070), Ctrl+End is dead (B-110): click on the last line instead.
   The viewer's description is **not** a field (Q-069). The editor's
   description field at 1680: origin (860.5, 204) from
   `hover_element(%{"element_id" => "description_editor"})`, text at
   x+10, drawn rows 16 px apart, row n's middle at y + 11 + 16(n-1).
   A paragraph starting with spaces that wraps draws and maps wrong
   (B-455): keep a probe's description unindented. Open the editor
   with Edit (585, 446 at 800×500; 1025, 951 at 1680; 685, 746 at
   1000×800). Pane geometry at 1000 wide: Status (605, 288), Priority
   (795, 288), Due (605, 336), Planned (795, 336). At 1680 a blocker's ×
   is on screen via `hover_element` (≈1092, 623 for the fixture's 9th row).
   Red-first while the fix exists: park the fixed file in `qa/pending/`
   (`*.fix290`/`*.orig290`), copy the old one in, `qa compile`, run the
   spex, copy the fix back (~2 min with the app down). A keymap unit
   test red-checks mid-run in a `MIX_BUILD_PATH` copy (shift 290; a
   copy compile in shift 301 rebuilt memelex only and never the app:
   don't trust it, use `qa compile` after the quarter).
   ExUnit's `refute x, msg`/`assert x, msg` build `msg` eagerly: a
   message that reads the failing state crashes on the passing path
   (spex 305's first green run): build it inside `if … do flunk(…)`.
   A deleted record as stored: `MemexSeeder.stored_as_another_client!(uuid)`.
   New TODO dialog at 1680: "Make subtask of…" field (725, 740).
   The list's lag is visible as a **press** waiting behind the pane's
   mailbox: time a row press after the gesture (spex 251, 281-283).
   Pixel probe for a drawn row: `/tmp/s262/px.py` (cursor (60, 80, 120),
   plain (72, 74, 96), hover (84, 87, 112)).

## Environment notes

- Bytes Memelex refuses (invalid UTF-8) reach the test memex only by a raw
  write: python `sqlite3` on `/tmp/todome_test_memex/wiki.db`, `UPDATE
  tidbits SET title=CAST(x'…' AS TEXT) WHERE uuid=?`, then
  `TodoStore.refresh()` (spex 321's `retitle_raw!/2`). Put the row back.
- Since B-437 every refused **write** is published with a fresh
  `last_error_at` (even "Database busy" twice), so it outranks an older
  status message; a refused **refresh** in the same words still isn't news.
  The status bar draws "! Database busy" at the bottom **right** (y≈992).
- Since B-436 the editor closes on the store's **ack** of its Save
  (`last_write: {ref, …}`), not at the keystroke: a spex or a hand check
  after Ctrl+S/Save must `wait_for_view(&(not &1.editing?))`, never read
  `editing?` at once. Under a lock held past exqlite's 2-s busy timeout the
  editor stays open with "! Database busy".

- A busy memex by hand: `qa/patches/busy_lock.py N` (python sqlite3, `BEGIN
  EXCLUSIVE` on `/tmp/todome_test_memex/wiki.db` for N s, run in the
  background with `&`). Updates fail after exqlite's 2-s
  busy timeout ("Database busy"); creates wait it out and land.
- `qa close` ends the app through its real `on_close` (`System.stop`);
  for a close N ms after a gesture, one `qa eval 'QaDriver.click(X, Y);
  Process.sleep(N); System.cmd("python3", ["-I", "<repo>/qa/lib/xclose.py",
  ":77"])'` (shift 299). `Process.exit(pid, :kill)` on a store: the
  supervisor restarts it with boot defaults (filter Top priority).
- A live clock edge (shift 296): arm a background script that polls
  `qa todos` for the new `today=` and shoots (`qa/.runtime/s296/midnight.sh`);
  wait in the foreground with an `until [ "$(date +%H%M%S)" -ge … ]; do
  sleep 1; done` under 600 s per call. The store rolls within ~0.4 s.
- `AppReset.reset!` ends on Title A-Z, synced. A spex that then casts
  `set_sort(:default)` must `wait_for_todos(&(&1.sort == :default))` (and
  settle ~300 ms) before `click_todo!`, which reads the row from the
  snapshot: B-430 (spex 312 passed by timing for one shift).
- Scenic gives a **captured** input to the capturer only
  (`ViewPort.handle_input/2` → `do_captured_input`): `request_input`
  listeners, like a contrib TextField, never see it (B-419). A component
  holding a capture must act for any field under the press itself, or
  replay it: `release_input`, then `ViewPort.Input.send` the press in
  screen coords (local + `frame.pin`); it then routes as if uncaptured
  (B-420).
- Wait on a background `qa spex` without polling: `timeout 290 tail -n0 -f
  LOG | grep -m1 Result` in the foreground (no `sleep`); lower-a took 19
  min (4 files/min) at shift 285.

- Scenic input capture is a stack per input type, the newest on top: a
  `release_input` then `ViewPort.Input.send` hands the key to the next
  capturer, not the root. While a menubar menu is open IconMenu captures
  `[:key, :codepoint]` under the bar (B-413): resend only after the
  holder's own release (its `:dropdown_closed`).

- `ViewportResizer.resize/2` (and `qa resize`) sends the driver's reshape
  event; `ViewportResizer.viewport_size/0` keeps the **old** size after
  it, so a spex can't assert the shrink that way (shift 279's first 298
  run). A mid-drag resize: one `qa eval` with `mouse_down`, moves and
  `resize(w, h)`, then `mouse_up` in a second (`qa/.runtime/s279/b411_hold.exs`).

- A press **held** across another client's write (`qa` has no hold):
  one `qa eval` with `ScenicMcp.Probes.send_mouse_move/2`,
  `mouse_down/2`, moves, `MemexSeeder.delete_prefixed_as_another_client!`,
  then `mouse_up/2` (shift 270; B-403/B-404 repros in their entries).
  Board card screen y = 108 + its semantic `top` + 32; column k's
  middle x = k·W/5 + W/10.

- The semantic table's bounds ignore a **group's** translate (scenic's
  semantic compiler applies a primitive's own transforms only), so a list
  row's bounds don't move with the scroll: read what is drawn with a
  press (spex 284) or pixels, not `find_clickable_elements`.

- A spex verified against a patched dep: copy the tree to `/tmp` (`rsync
  --exclude /.git`), patch its `deps/`, `MIX_ENV=test mix deps.compile
  <dep>`, then from the copy `CALENDEX_PATH=/home/jedi/workbench/calendex
  env -u WAYLAND_DISPLAY DISPLAY=:77 scripts/run_spex_quiet.sh FILE`. A
  private pane function can be probed in a `MIX_BUILD_PATH` copy by
  pasting it into a probe module (`/tmp/s250/probe2.exs`): `mix run
  --no-start PROBE`.
- Run `qa spex` from the repo root with `test/spex/…` paths: from a
  subdirectory it compiles, finds no files and still exits 0 (shift 254).
- A spex log's summary is `Result: N passed` (or `N/M passed`), not
  ExUnit's "N tests, N failures": a wait loop on that never ends (shift
  255). Just let the background `qa spex` notify you.
- A store unit test that deletes through Memelex must `TodoStore.refresh()`
  and wait (B-041: no delete event), or it passes or fails for the wrong
  reason (shift 251). A `MIX_BUILD_PATH` copy can't start Tzdata for
  `todo_store_test.exs`: red-check by copying the old file over the
  source, `qa test FILE:LINE` (app down), then copying the fix back.
  Memelex drops a link to a uuid no tidbit has.
- `qa compile` is incremental: it prints only recompiled files'
  warnings. Boundary's manifest keeps spex references from their last
  load (that was 10 of the 14). For the whole list: copy `_build/test`
  to `/tmp/…` and `MIX_BUILD_PATH=/tmp/… MIX_ENV=test mix compile --force`.
- Scale by hand: `qa eval 'TodoMe.TestHelpers.MemexSeeder.write_many_as_another_client!(1000, "Scale row")'`
  (<2 s), and `…delete_prefixed_as_another_client!("Scale row")` after:
  `qa reset` from 1009 times out (B-132 notes). Probes: `qa/.runtime/s241/`.
- `qa resize` only reshapes (1680×1005 max). `qa reset` makes **new
  uuids**: look TODOs up by title in `qa eval`. Board **Tab**, calendar `c`.
- `qa eval` truncates long results: have the expression `File.write!` to
  `qa/.runtime/…` (see `qa/patches/persist_snapshot.exs`). A second
  memex client: `TodoMe.TestHelpers.MemexSeeder.*_as_another_client!`
  or `Memelex.My.Wiki.update/2`. `qa restart` boots on Top priority:
  set the filter `:all` after it. Adding a subtask row shifts every row
  below it by 60 px: re-read rows before the next click.
- Spex craft (B-318): keys pressed within ~40 ms of a press on a field
  are dropped (never misrouted; no person types that fast: shift 217's
  probes), so sleep 200 ms before `Keyboard.type`. Key openers (`/`, `n`)
  and Tab/Enter between fields lose nothing at 0 ms.
- Double-click guards: hold the pointer at the opener with
  `Dropdown.hold_after_pick/2` (rect: `hold_after_open/2`), never a
  time-only guard (B-326..B-336; a hold host needs `{:end_pick_hold,
  ref}`). Pane elements register **pane-local** bounds: screen point via
  `ScenicMcp.Tools.hover_element/1` (spex 218/219). A person's
  double-click: `qa eval 'QaDriver.click(X, Y); Process.sleep(200);
  QaDriver.click(X, Y)'` (`qa dclick` is 60 ms). `AppReset.scroll_list(-n)`
  scrolls **down**.
- `qa todos | head` prints an `:epipe` "Writer crashed" trace: that is
  the eval's stdout closed by `head`, not the app; write it to a file.
  `AppReset.wait_for_on_screen?/1` raises on a tuple id (`to_string`):
  poll `hover_element(%{"element_id" => inspect(id)})` (spex 258).
- Tag band labels (`{:tag_suggestion, l}`) sit in a translated group:
  their bounds are group-local, so take screen points from
  `hover_element/1` (spex 225, 255). A spex `bounds` helper that tries
  `to_string(id)` raises on a tuple id. A quarter took 9.9 min on a quiet
  machine (shift 245).
- A component registers **zero-size** bounds at its origin
  (`find_clickable_elements`); `hover_element/1` gives that origin on
  screen. Pixel checks: compare a strip with an uncovered twin (spex 227),
  as a field's fill can match what it covers. `rendered_text_list()` holds
  each drawn text run (spex 228). The renderer **drops a text run's
  leading spaces** (B-350): offset the run instead of padding it.
- Run `qa spex` as a background Bash and let its completion notify you;
  never wait on `pgrep -f run_spex_quiet.sh` (it matches the waiting
  shell's own command line, so it never ends: shift 235 lost 6 min).
  Give that Bash call `timeout: 1800000`: the default background limit
  is 10 min and kills the run mid-quarter (shift 250). A separate
  quillex QA programme runs spex in `bwrap` on `:78`: not ours, leave it.
- A spex quarter (~50-70 files) takes ~20 min on a busy machine (3
  files/min in shift 233): start it in the first 3 minutes or not at
  all; nothing else can use `:77` meanwhile. While it runs, read code,
  write the next spex, compile a fix in a `MIX_BUILD_PATH` copy and park
  it as a patch (`qa/pending/`) so the spex can still go red first.
- Mid-run (a half takes `:77`): compile only in a copy
  (`MIX_BUILD_PATH`), never `_build/test`, no `qa test`. Source edits are
  safe mid-run (beams loaded at start). A core unit test runs fine
  mid-run in a copy: `cp -a _build/test /tmp/x/test`, then
  `MIX_BUILD_PATH=/tmp/x/test MIX_ENV=test mix test --no-start FILE`.
- Spex honesty: parked dialogs and the closed pane draw their labels
  ("Description", "Delete this TODO?", "Due date", "+ add a subtask…"),
  and rows draw titles: a positive `wait_for_text?` on one proves
  nothing. Pair it with `wait_for_on_screen?([id])` (false at rest), use
  `wait_for_text_matching?(~r/^…/)`, or `wait_for_text_count?(t, n)`.
- **A spex is one ExUnit test, 60 s timeout**. `Keyboard.type/1` /
  `chord/2` / `hold/2`; `click_todo!/1` needs the **full** title.
- Zoom a shot: `python3 -I qa/patches/crop.py SHOT X Y W H [SCALE]`
  (no PIL/ImageMagick here). A caret blinks at 500 ms: shoot 3+ times.
- Filming in a spex (229): the driver's `take_screenshot` is black on
  Xvfb and times out back to back; `qa/lib/xgrab.py :77 PATH "TodoMe
  (test)"` takes ~100 ms a frame. A spex step must return `{:ok, ctx}`.
- A contrib TextField re-runs `init/3` (and leaks a blink timer) on any
  changed param **or opts**: never merge live state into a field's
  param; size it with `{:update_settings, %{frame: …}}` after the render.
- Another client mid-gesture (B-388/B-389 shape): `qa eval
  'TodoMe.TestHelpers.MemexSeeder.write_as_another_client!(TITLE, DESC,
  LABELS)'` between two `qa key` calls; it waits until the store has it.
  New TODO dialog at 1680: Tags field (665, 520).
- `qa eval` of 300 `add_subtask` casts returns before they land; poll
  `TodoStore.sync()` (it times out while busy). Snapshot key is `.all`.
- After `qa bulk 300` a spex's `setup_all` reset can time out on
  `TodoStore.sync` (5 s): rerun it once and it passes.
- Fixture: 9 TODOs, filter "All", window 1680×1005; rows from y≈135,
  60 px apart; list pane y 108-979. Toolbar y≈82 (search x≈140, New TODO
  993); editor (`qa key e`): title (1200, 168), description (1200, 400),
  Tags (945, 719), Save (1605, 951).
- Sort box (660, 82): rows 32 px from (650, 115); Filter (430, 82), same
  rows; TODO menu icon (1097, 82). `qa reset` and `qa bulk` leave the sort
  at **Title A-Z**: `qa eval 'TodoMe.RadixCache.TodoStore.set_sort(:default)'`
  **after** both.
