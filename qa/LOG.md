# QA shift log

Append-only, newest last. Each shift adds one entry in this shape:

```
## <shift id> — <charter or bugs>
- did: …
- found: B-…   fixed: B-…   questions: Q-…
- tests: unit N passed · compile: B boundary warnings · spex: (files) result
- checkpoint: <id or "none">
```

## setup — 2026-10-13 (interactive session, not a shift)
- Built the harness: `qa/bin/qa` (Xvfb `:77` and a test app on node
  `todome_qa@127.0.0.1`, real-keyboard input, X-level screenshots, a private
  clipboard, tree checkpoints into `refs/qa/*`) and `qa/bin/cron.sh`
  (flock, pause file, back-off, deadline).
- Confirmed the QA app opens only `/tmp/todome_test_memex`; the user's dev
  app on 9995 holds the real memex.
- Found while proving the harness: B-001 (root cause), B-002, B-003, B-004,
  B-005 and B-006. Raised Q-001.
- tests: unit 175 passed · compile: 25 boundary warnings (pre-existing)

## 20261013-065826 — B-006 (accidental shift, finished interactively)
- A flawed lock test during setup launched a real shift. It took B-006 as
  STATE.md said to. It added `TodoMe.TestHelpers.Screenshot.take!/2`, which
  falls back to an X grab when the driver image is black. It routed spex 25,
  26, 27 and 31 and `AppReset.field_focused?` through it, and exported `Png`
  and `Screenshot` from the TestHelpers boundary.
- It was stopped during verification. The edits were reviewed: they were
  surgical, and the reversals matched exactly. Verification was then
  completed by hand.
- fixed: B-006. B-003 dropped from 25 to 19 boundary warnings as a side
  effect.
- tests: unit 175 passed · compile: 19 boundary warnings · spex: affected
  6/6, then the full suite 25/25 on `:77`
- checkpoint: see `git log refs/qa/latest`, the first entry after
  `refs/qa/baseline`

## 20261013-082001 — C-01 / B-002 (shortcut keys leaking out of text fields)
- did: mapped the B-002 leak matrix across all 7 text fields. Fixed it in
  `Keymap.in_scope?`: while a field is taking text, only `:typing`-scoped
  commands (Escape) apply. Found and fixed B-007: the subtask field never
  reported focus, so it leaked every list shortcut; it now has a `:subtask`
  focus, `ViewStore.release_focus/1` and `:blur_subtask`. Found and fixed
  B-008: the title editor caret started at position 0. Added
  `TestHelpers.Keyboard` (real key press + codepoint + release) and spex 33.
  The hand replay caught a regression in my first B-007 version (`:details`
  → `:subtask` blurred the field); it was fixed before the final runs.
  INBOX.md and PROMPT.md changed mid-shift (08:34). Filed U-001..U-003 as
  B-010..B-012 and applied U-004 (Focus note, `later` charters, STATE order).
- found: B-007, B-008, B-009 (S4), and B-010..B-012 from INBOX ·
  fixed: B-002, B-007, B-008 · questions: none
- tests: unit 179 passed (QA app down; with it up, 17 were invalid) ·
  compile: 19 boundary warnings (unchanged) · spex: full suite 26/26 three
  times this shift, the last at 08:37 after the final code change
  (spex-20261013-083729.log)
- checkpoint: `refs/qa/latest` (e02253c for the code, plus the final
  paperwork checkpoint after this entry)

## 20261013-085001 — B-010 (U-001) and B-012 (U-003), toolbar part
- did: reproduced B-010 on `:77`. A plain choose-then-reopen worked; a
  status message clearing while Sort was open left the list drawn but dead,
  with hover going to the rows behind it. Root cause: the toolbar dropped
  its capture and its open list on every view snapshot without redrawing.
  Fixed: only a mode or dialog change closes the list now. Spex 26 gains
  "opened a second time" and "a status message clearing under an open list",
  plus `mostly_colour?/4`, because the old any-pixel check passed on a
  dead list. Then B-012 for the toolbar. Attempt 1 (capture `:key`, swallow
  all keys) broke spex 30 (Tab with a list open) and was reverted. Attempt 2
  closes the list on Esc, and on any other key closes it and re-sends the
  key through `ViewPort.Input.send`. The details-pane version works by hand
  but its spex oracle failed (the text "Blocked" is also on the parked board;
  the semantic options looked stale), so it is parked in `0029071`.
- found: no new bugs (B-010 and B-012 reproduced) · fixed: B-010, B-012
  (toolbar part) · questions: none
- tests: unit 179 passed · compile: 19 boundary warnings (unchanged) · spex:
  full suite 25/26 at 09:00 (the failure was attempt 1, reverted), then
  **26/26 at 09:10 on the final code** (spex-20261013-091017.log)
- checkpoint: `a51b6b0` (B-010 alone was `b16abaa`)

## 20261013-092001 — B-012 (U-003): details and New TODO dialog lists; B-013
- did: re-applied the parked details-pane Esc fix (`0029071`) and gave it an
  honest oracle: pixels (the pointer on Done paints the row in the hover
  colour only while the list is drawn) plus a click-through (a click where
  Done was must not change `meta`). Watched it fail pre-fix for the right
  reason. Reproduced the same bug in the New TODO dialog, where it was
  worse: Esc on an open list closed the dialog and lost the typed draft.
  Fixed it with the same pattern (capture `:key` while open; the clause sits
  above the dialog's Tab clause, so Tab still walks the fields). Spex 26
  gained two scenarios (details Status+Priority; dialog Priority+Status
  then Create). Found and fixed B-013: the details Status/Priority controls
  were 8px left of the pane's edge (`Theme.space(:md)` vs `:lg`); spex 06
  checks it. Reproduced the date-picker and menubar parts of U-003: the
  pickers are contrib and request input only, so filed B-014 (upstream,
  patch in the entry) and Q-002; the menubar has an app-side route
  (recorded in B-012) for the next shift.
- found: B-013 (S4), B-014 (S2, upstream) · fixed: B-012 details + dialog
  parts, B-013 · questions: Q-002
- tests: unit 179 passed · compile: 19 boundary warnings (unchanged) · spex:
  26 alone failed pre-fix twice (details, dialog) then passed; full suite
  **26/26** at 09:27 (spex-20261013-092654.log); 06+08+26 3/3 at 09:32
  after B-013 (spex-20261013-093233.log)
- then, same shift: the menubar part of B-012. The tools bar captures `:key`
  while IconMenu reports a menu open and closes it on Esc
  (`put_child(:menu_bar, {:close_menu})`); spex 32 gained "Esc closes an
  open menu, and only the menu" (failed pre-fix, then passed). **B-012 is
  fixed** apart from the pickers (B-014, upstream).
- final tests: full suite **26/26** at 09:39 (spex-20261013-093921.log),
  unit 179, boundary warnings 19
- checkpoints: `75f02f3` (details/dialog/B-013), `f7edd13` (menubar, final)

## 20261013-095001 — B-011 (U-002), then C-01's search-focus suspicion (B-015)
- B-011: `?` opens nothing anywhere. `:help` is a menu-only command
  (`keys: []`, `shortcut: nil`) in `commands.ex`; the overlay lists keyed
  commands only; a fourth menubar menu, Help (`?` icon), holds "Keyboard
  shortcuts" (moved out of View). Status bar drops `? help`. README and
  DEVIATIONS updated. keymap_test: "? does nothing anywhere", table test
  allows menu-only commands. Spex 12 presses a real `?` (asserts nothing
  opens) and opens Help by mouse; failed pre-fix ("? opened :help"). Spex
  33's search probe is now `can we? n`.
- B-015 (found + fixed): clicking away from the focused search bar left
  ViewStore focus at `:search`; every key dead and the suggestion popup
  stuck over the list until Esc. `tools_bar.ex` now answers
  `{:focus_lost, :search_field}` with `ViewStore.release_focus(:search)`.
  Spex 33 gained a scenario (failed pre-fix, then passed).
- B-009 (S4): status-bar hints while the editor or the subtask field takes
  text now read `ctrl+s save    esc cancel` / `enter add    esc back`. Spex
  33 asserts it (failed pre-fix); 33+07+29 3/3.
- C-01: clicking a row while the search bar is focused is fine (opens it;
  `e` edits).
- found: B-015 (S3) · fixed: B-011, B-015, B-009
- tests: unit 179 passed · compile: 19 boundary warnings (unchanged) · full
  suite **26/26** at 09:54 on `87ec862` (spex-20261013-095410.log); 33+28+04
  3/3 after B-015 (spex-20261013-100019.log); full suite **26/26** again at
  10:06 on `ffbe8a0` (spex-20261013-100132.log)
- checkpoints: `87ec862` (B-011), `ffbe8a0` (B-015), `c489d59` (B-009, final)

## 20261013-101001 — C-01 leftovers (explored), then C-04 tags
- C-01: `/` then fast typing loses nothing (0–200 ms gaps, rollover).
  Caps Lock is harmless on GLFW (no lock mods), but the keymap compared
  modifier sets exactly, so a driver reporting `:caps_lock`/`:num_lock`
  switched every shortcut off: B-016 (S4, latent), fixed in `keymap.ex`.
- B-017 (S3): every command honoured key repeat. Holding space flipped
  completion per tick; holding Enter to create opened an unrelated TODO
  (row 1) behind the closed dialog; a held Esc unwound every layer. Fixed:
  `repeat: true` on the six movement commands (`commands.ex`), and
  `Keymap.translate/2` acts on a repeat only for those. keymap_test +2;
  new spex 34 (`Keyboard.hold/3`) failed pre-fix ("status is nil").
- B-018 (S2): a tag typed but not Entered was silently dropped by Create.
  `new_todo_dialog.ex` tracks `tag_text`; `submit/1` keeps the pending tag.
  Spex 27 gained a scenario (failed pre-fix: `tags: ["#TODO"]`).
- Filed B-019 (S3, open): chips that overflow the tags row are hidden but
  saved. B-020 (S3, open): no keyboard way to pick a suggested label
  (Down does nothing; Enter adds the fragment). Q-003: tags can't be
  edited after creation (PR-EDIT-06 Absent). Q-004: tag case and commas.
- U-004's tags checklist written into C-04/C-05.
- tests: unit 181 passed · compile: 19 boundary warnings (unchanged) · full
  suite **27/27** at 10:22 on the B-016/17 tree (spex-20261013-101643.log);
  27+05+31 3/3 after B-018
- checkpoints: `45a7de6` (B-016/B-017), `52277ac` (B-018), `7c183f9`, `a5a1104` (final)

## 20261013-103001 — B-020, B-019, then B-022 (C-04 tags)
- B-020 (S3): the label band was mouse-only; Enter added the fragment.
  `new_todo_dialog.ex`: `tag_highlight`, Down/Up (press and repeat) while
  the tag field has focus, Enter takes the highlight, the band scrolls to it,
  highlight drawn with `:cursor` fill + `:accent` border. Spex 27 scenario
  failed pre-fix (`tags: ["#TODO", "urg"]`).
- B-019 (S3): chips past the row beside the field were skipped. Now
  `chip_layout/1` wraps to three rows plus a muted "+N more"; the band moves
  down under extra rows and keeps its bottom edge. Spex 27 scenario (seven
  long tags, click the seventh) failed pre-fix (all seven saved).
- B-022 (S3, found and fixed): a label over ~17 characters ran past its
  150px chip and the visible × was outside the hit area. `fit/2` shortens
  capped labels with `FontMetrics.shorten(… "…")`. Spex 27 pixel + click
  scenario failed pre-fix.
- Filed B-021 (S2, open): once text is wider than a single-line field, the
  tag field shows none of it and the dialog's title field draws overlapping
  fragments, each with a grey block (scrollbar thumb?) at the right edge.
- tests: unit 181 passed · compile: 19 boundary warnings (unchanged) · spex
  27+31+05(+26) green after each fix (3/3, 4/4, 3/3). No full run (next at
  shift 10).
- checkpoints: `e1736c7` (B-020), `9b8f701` (B-019), `1456e13` (B-022), `232e02f` (final)

## 20261013-105001 — B-021 (root cause), then C-04's remaining checklist
- B-021 (S2): root-caused, no app change. Contrib TextField word-wraps
  `:single_line` fields (`wrap_mode` defaults to `:word`) and draws every
  wrapped piece on the one row, while the x scroll follows the unwrapped
  line, so the fragments overlap or leave the field. All five single-line
  fields have it (dialog title and tags, search, details title, subtasks).
  `wrap_mode: :none` can't help on the pinned rev: `wrap_for_mode/3` has no
  `:none` clause (tried, reverted). The user's contrib commit `19a8ca1`
  fixes it and is in `20f106e`, so it rides Q-001's bump (note added to
  Q-001). Status `upstream`.
- C-04 explored (first pass): open by `n`, button, TODO menu; every field
  to the store and through a restart; blank, whitespace and hostile titles;
  click-away from tags; Tab order; click outside; 800×500.
  Filed B-023 (S3, Q-005: a new TODO the default filter hides vanishes after
  "Created"), B-024 (S3: Priority/Status/Due not keyboard-reachable),
  B-025 (S4: short window overflow), B-026 (S3, Q-006: click outside loses
  the draft), B-027 (S4: emoji tofu).
- New spex 35 (create with every field set, real keys + mouse, store
  asserted); `Keyboard` helper maps `&`, `"`, `\`. Spex 33 flaked once
  (title unsaved after 05+31), passed on two reruns; it now waits for the
  typed text before Save so a repeat names the cause.
- tests: unit 181 passed · compile: no new boundary warnings (no `lib/`
  change this shift) · spex 35, 05, 31, 33 green. No full run (next at
  shift 10).
- checkpoints: `21e923f`, `e9b3650` (final)

## 20261013-111001 — B-024 (fixed), then a first look at C-05: B-030 (fixed)
- B-024 (S3) fixed in the New TODO dialog: Tab/Shift+Tab ring now includes
  Priority and Status (2px accent focus border); Space/Enter/Down/Up open a
  focused list on its current value; Up/Down move, Enter/Space take, Esc
  closes only the list. A mouse-opened list takes the focus too (first cut
  didn't: the title's late `focus_lost` sent Tab to Description; caught by
  hand). Files: `widgets/dropdown.ex`, `components/new_todo_dialog.ex`.
  New spex 36 (3 scenarios). Due stays mouse-only (B-014).
- B-030 (S2) found and fixed: after a Save or Cancel, every later `e` gave
  the details title no keyboard (typing lost, Ctrl+S dead), because focus
  stayed `:details` and the root only refocuses on a focus change. One
  clause in `RootScene.apply_focus/3`. New spex 37. `Keyboard.chord/2` now
  presses the modifier keys around a chord (its Ctrl+S never pressed Ctrl).
- Filed B-028 (S3, Q-007: no keyboard route to Priority on an existing
  TODO) and B-029 (S3, Q-008: Space twice turns In progress/Blocked/
  Cancelled into Untriaged; Space "completes" a cancelled TODO).
- tests: unit 181 passed · compile: 19 boundary warnings (unchanged) ·
  **full spex 30/30** (spex-20261013-112335.log) · spex 33 didn't flake.
- checkpoints: `d5918db` (B-024 first cut), `f52bafa` (final)

## 20261013-114001 — C-05 continued: B-031 (fixed), B-032 and B-033 filed
- B-031 (S2) found and fixed: Ctrl+S or Save with a blank title closed the
  details editor and silently threw the whole draft away (a description
  edit too). Two layers: the pane closed the editor whatever happened, and
  `TodoStore.write/2` put `last_error` into the old snapshot before
  `publish/2` compared, so a refused write that changed no data was never
  published (the status bar never heard). Files: `radix_cache/todo_store.ex`,
  `components/todo_details_pane.ex`. New spex 38. It first passed its error
  check pre-fix because `AppReset.wait_for_todos` reads `TodoStore.sync/0`
  (internal state); it now polls the published snapshot and failed for the
  right reason before the fix.
- B-032 (S3) filed: Tab in the details editor doesn't reach the
  description (keyboard-only can't edit it). Ready failing spex parked in
  `qa/pending/39_editor_tab_spex.exs`; fix deferred over a design trap (the
  dialog's strip-all-tabs would rewrite tabs in existing descriptions).
- B-033 (S3) filed: a 23-line description shows 11 lines in the viewer,
  with no marker and no scroll (INVENTORY §10 suspicion confirmed).
- Checked OK: Edit/Save/Cancel buttons by mouse, Ctrl+A + type, Cancel
  discards, multi-line description entry with Enter.
- tests: unit 181 passed · compile: 19 boundary warnings (unchanged) ·
  **full spex 31/31** (spex-20261013-114513.log; store change = shared
  plumbing).
- checkpoints: `c3cb77e` (B-031), `5bbb9c8` (final)

## 20261013-120001 (shift 11): C-05, B-032 / B-033 / B-034 fixed, B-035 filed
- B-032 (S3) fixed: Tab in the details editor now walks title ⇄
  description, Shift+Tab back; a click into a field keeps the ring in step.
  The "design trap" from shift 10 doesn't apply: in `:direct` mode the
  contrib field inserts no tab (plain Tab only raises `tab_pressed`, and
  Shift+Tab is a no-op), so nothing is stripped. File:
  `components/todo_details_pane.ex` (requests `:key` while editing). Spex 39
  moved in from `qa/pending/`.
- B-033 (S3) fixed: the viewer draws "+ N more lines (e to edit)" in place
  of its last line when a description doesn't fit. New spex 40 types a
  23-line description with real keys and checks that drawn + hidden adds
  up to all 23.
- B-034 (S3) found and fixed: an unbroken 300-character word in a
  description ran out of the box and off the window (`wrap_line/2` broke
  only at spaces). Spex 40's second spex.
- B-035 (S3) filed: at 800×500 the details pane's bottom-anchored sections
  overlap the top ones; the subtask field covers Status and takes its
  clicks.
- B-036 (S4, upstream) filed: Ctrl+Left/Right and Ctrl+Backspace act per
  character in every field (contrib `:direct` mode has no word moves);
  patch sketch in the entry. B-027 extended: Hebrew draws as tofu too.
- Checked OK: open by `j` + Enter; Home/End, Shift+Left selection replaced
  by typing; Ctrl+S from a tabbed-into description, Tab then Esc cancels,
  Tab in a second edit session (B-030's path). History never records edits
  (that's PR-LIFE-09, a known gap). Tags in the details editor are Q-003.
- B-037 (S3, triage) filed: the unit suite flaked 2 runs in 10
  (`TodoStoreTest` setup, "no such table: tidbits"); not this shift's code.
- tests: unit 181 passed (8 of 10 runs; see B-037) · compile: 19 boundary
  warnings (unchanged) · **full spex 34/34** (spex-20261013-121053.log; details pane key handling).
- checkpoints: `aab4610` (B-032), `4c1b547` (B-033/B-034), `5e51c7b` (final)

## 20261013-123001 (shift 12): C-05 finished (first pass); B-038/B-039/B-040 fixed, B-041/B-042 filed
- B-038 (S3) fixed: a 300-character title ran under the details pane's ×
  and off the window (the list row was already ellipsised). New
  `heading/3` in `todo_details_pane.ex` shortens it with the font metrics.
  Spex 41 (one flake in four runs before it waited for "Editing"; hardened).
- B-039 (S3) fixed: "Delete this TODO?" had no keyboard answer; Enter now
  deletes (press only), Esc keeps, and the status bar says
  "enter delete    esc keep". INVENTORY §16 had suspected it.
  `confirm_delete.ex`, `status_bar.ex`. Spex 42.
- B-040 (S4) fixed: "This TODO is no longer here" had no ×. Spex 43 with a
  new seeder helper `MemexSeeder.delete_elsewhere!/1`.
- B-041 (S3, upstream memelex) filed: `My.Wiki.delete/1` never fires
  `:tidbit_deleted`, so another client's delete reaches the UI only after
  some save. Patch in the entry. PR-MEMEX-03's "Met" holds for saves only.
- B-042 (S4, triage) filed: with no cursor the TODO menu's rows are dead.
  The menu's Open and Edit work with a cursor.
- tests: unit 181 passed · compile: 19 boundary warnings (unchanged) ·
  spex 41/42/43 + 06/07/09/33/34/40 green; **full spex 37/37**
  (spex-20261013-124455.log; three components changed).
- checkpoints: `8beea8f` (B-038), `9cb6ef7` (B-039), `aab8403` (B-040/B-041), `de766c9` (final)

## 20261013-130001 (shift 13): B-035 fixed; C-06 begun: B-044 fixed, B-045 (S1, upstream) and B-043 filed
- B-035 (S3) fixed: in a short window the details pane's bottom-anchored
  Subtasks/History crossed the top block and the subtask field sat on
  Status (one click opened Status and focused the field). New
  `lower_layout/1` in `todo_details_pane.ex`: everything; Subtasks without
  History (pane ≥ 544); or neither, with "N subtasks hidden: window too
  short". Spex 44 (800×500 Status by mouse; 800×720 add a subtask).
- B-044 (S3) fixed: a half-typed subtask followed you to the next TODO and
  Enter filed it under the wrong parent. The pane clears `:subtask_field`
  when the selection changes. Spex 45 (stored "half typedfresh" before).
- B-045 (S1, upstream contrib DatePicker) filed: a day clicked in the
  details calendar also clicks the subtask row under it; the pane jumps to
  the subtask and the date is written to it. Any window under ≈950px tall.
  B-014's contrib patch (capture while open) fixes it; Q-002 updated.
- B-043 (S3) filed: below ≈1230px wide the toolbar runs off the window
  (New TODO and every menu unreachable by mouse). Q-009 asks the minimum.
- tests: unit 181 passed · compile: 19 boundary warnings (unchanged) ·
  spex 06/08/12/29/33/40/41/43/44/45 green (no full run: one component).
- checkpoints: `1073122` (B-035), `8f5217d` (B-044), `2c2f18a` (final)

## 20261013-132001 (shift 14): B-045 fixed app-side; C-06: B-046 fixed, B-047 and B-048 filed
- B-045 (S1) fixed app-side: a day clicked in the details calendar also
  clicked the subtask row under it, so the date went to the subtask. Scenic
  sends a press to the hit-tested scene before `request_input` listeners,
  so the pane now holds presses the calendar can cover (subtask row and
  checkbox, Complete/Edit/Delete) behind a viewport call and a ping to each
  picker, and drops them if a date event arrived meanwhile. Spex 46 (red
  with the guard bypassed). The contrib capture (Q-002) is still the real
  fix; month-arrow presses over rows remain (no data).
- B-046 (S3) fixed: a Planned-only date was labelled "due" on the card.
  `todo_card.ex` now says "planned" when there is no due date. Spex 47.
- B-047 (S3, blocked Q-010) filed: Clear and change leave the old ISO date
  tag; three date chips after one Planned date was set, cleared, changed.
- B-048 (S3, triage) filed: four date edits, `history` still `[]`
  (DEVIATIONS says merge_meta writes history).
- tests: unit 181 passed · compile: 19 boundary warnings (unchanged) ·
  spex 06–09/29/37/42–47 green; **full spex 41/41**
  (spex-20261013-133021.log).
- checkpoints: `0ba6ec1` (B-045), `f280264` (B-046), `7a03aa9` (final)


## 20261013-135001 (shift 15): B-048 triaged; C-06: B-049 and B-051 fixed, B-050 filed
- B-048 (S3) triaged → blocked **Q-011**: memelex's `TidBit.modify/2`
  appends history only for `append_to_history` and `"planned_date"`;
  every TodoMe write (merge_meta, title, status, description) records
  nothing. PR-LIFE-09 is already "Absent"; DEVIATIONS P0.4 and
  USER_STORIES S5 claim otherwise. Recommended: log edits via
  `My.TODOs.log/2`.
- B-049 (S2) fixed: picking "Untriaged" or "No priority" in the details
  pane did nothing (`apply_choice(_, _, nil)` swallowed the nil value).
  Spex 08 scenario (red first).
- B-050 (S3) filed → **Q-012**: a leftover legacy `meta["status"]` (what
  memelex's backfill leaves) keeps the card ticked "Done" and the Done
  filter listing a TODO the pane calls Untriaged. Recommended: read the
  column only.
- B-051 (S3) fixed: in a 600px window the Priority list opened up past the
  window top and under the toolbar (4 of 11 options unreachable).
  `Dropdown.direction_for/3` pins a list that fits neither way inside the
  room. Unit tests + spex 48 (red with the fix reverted).
- C-06: every status route checked (`< >`, Complete/Reopen, checkbox,
  menu) — consistent apart from B-049/B-050.
- tests: unit 183 passed · compile: 19 boundary warnings (unchanged) ·
  spex 08, 48 green; **full spex 41/41** (spex-20261013-140250.log)
- checkpoints: `8197bf9` (B-049), `71ab98d` (B-051), `3599970` (final)

## Shift 20261013-142001 — C-06 remainder: date labels, tiles, day rollover
- B-052 (S3) found and fixed: the store reckoned `today` only on a cast, so
  an app left open overnight kept yesterday's Overdue / This week /
  `due:today` results (and cards that redrew disagreed with their list).
  `TodoStore` now polls the clock (`:day_check`, 60 s; 250 ms in test) and
  recomputes on a new day. Spex 49 (red before: "today stayed 2026-10-12").
- Q-013 filed: no "due today" cue on cards, the details pane never says
  overdue, "Modified —" until the first edit (Modified does fill in after
  one). Presets writing `is:overdue` into the bar is documented design.
- tests: unit 183 passed · compile: 19 boundary warnings (unchanged) ·
  **full spex 43/43** (spex-20261013-142503.log, 8m03s)
- C-06 by hand: a past Planned-only date reads "overdue" (kept); week
  plans label and go overdue correctly but read as one day (added to
  Q-013). C-06 marked explored (first pass).
- C-13 started: blank/whitespace adds refused; shortcut chars and emoji land
  intact. B-053 (S3, open): only four children drawn, "+ N more" inert, a
  new 5th/6th child never appears in its parent. B-054 (S3, Q-014):
  deleting a parent leaves the children with a dead `parent_uuid`, unwarned.
- checkpoints: `7941402` (B-052), `5086ba1` (final)

## Shift 20261013-144001 — B-053 (subtasks past the fourth), C-13 remainder
- B-053 (S3) fixed: the Subtasks rows are a window of four with clickable
  "+ N more" / "N earlier" (rects with ids, through B-045's press guard); a
  child just added is brought into view when its snapshot lands; the window
  resets per TODO. Second cause found: rows followed the collection's
  modified-last order, so ticking a child moved it to the bottom row; rows
  are now in `created` order. Titles shortened with "…" to the strip.
  Spex 50 (red first: row 4 opened "four", not the new "six"); spex 29
  corrected (it read the collection order as the row order).
- B-056 (S4) fixed: `j` / Page Down from a cursor the list hides (a hidden
  subtask opened from its parent) skipped row 1. `Core.Cursor.step/3`;
  unit test (red first).
- B-055 (S3, Q-015) filed: a subtask's pane never names its parent and has
  no way back; with the default filter hiding the child it's a dead end.
- C-13 by hand: `is:subtask`, `has:subtasks`, `is:subtask is:open` right;
  no negation in the query language (documented: malformed → free text);
  children and done state survive `qa restart`; completing a child from
  the list updates the parent's pane (2 of 6) without reordering its rows;
  Esc in the subtask field blurs and keeps the draft, a second Esc closes.
- tests: unit 184 passed · compile: 19 boundary warnings (unchanged) ·
  spex 29, 33, 44, 45, 46, 50, 11, 02 green; 34 failed once after 02/11
  in one invocation, passed alone (not the cursor code: a click_todo!
  miss before any key; watch it in the next full run).
- checkpoints: `ca9cdb4` (B-053), `5f233df` (B-056), `9b5ee55` (code), `a0a9264` (final, docs)

## Shift 20261013-150001 (18): C-07 search and query language
- C-07 explored (first pass). Tried: bad facet values, a bare facet from
  the popup, Esc from the bar and from the list, editing inside a query,
  fast typing, the × button, the popup from the keyboard, searching with a
  details pane open.
- B-057 (S3) fixed: clicking the `tag:` suggestion (or typing `status:`)
  blanked the list ("No TODOs match \"tag:\""): a bare known facet was free
  text. `lib/core/query_lang.ex` (a known facet with no value is pending,
  filters nothing). Unit test + spex 28 step (both red first; spex "0 of 9").
- B-059 (S2) fixed: typing inside a search query scattered it ("water
  plants" + "the " before "plants" → "water tplantshe "): the tools bar
  pushed the echo of every keystroke back into the field, moving the caret
  to the end. `tools_bar.ex` keeps component-local `echoes` and skips
  them; the × button, presets and completions still reach the field. Spex 28
  scenario (red first). Spex keyboard helper gained `:` `;` `-` `_`.
- B-058 (S3, Q-016) filed: the empty-search hint says Esc clears the
  search; it never does. B-060 (S3, open) filed: the popup is mouse-only
  (Down/Tab/Enter do nothing useful). B-061 (S4, triage): a search hiding
  the open TODO leaves its pane beside a different highlighted row.
- tests: unit 185 passed (+1) · compile: 19 boundary warnings (unchanged) ·
  full spex **44/44** (8m20s, 15:16) after the tools-bar fix.
- checkpoints: `c4399f6` (B-057), `a66ca8a` (B-059), `e8ad1b7` (final, docs; a re-checkpoint follows for this line)

## Shift 20261013-152001 (19): B-060, C-07 value forms
- did: B-060 (S3) fixed: the search popup was mouse-only. `tools_bar.ex`
  requests `:key` while focus is `:search` and keeps a component-local
  `suggest_index`: Down/Up highlight a row (drawn `:cursor` + accent), Tab
  completes the highlighted or first row, Enter on a highlight completes and
  keeps the bar (none: back to the list). Status-bar hint "tab complete".
  Spex 28 scenario with real keys (red first: "Tab did not complete `sta`").
- did: C-07 value forms: `due:<7d` vs `due:<ISO`, malformed and mixed-case
  values.
- found: B-062 (S3, blocked Q-017): `due:<7d`, the hint's own example, drops
  overdue TODOs while `<ISO` keeps them. B-063 (S3) fixed: `status:Done`
  (the cards' label) matched nothing; `query_lang.ex` `token/1` now ignores
  case in facet names and keyword values, tags stay exact. Unit test (red
  first).
- questions: Q-017.
- tests: unit 186 passed (+1) · compile: 19 boundary warnings (unchanged) ·
  full spex **44/44** (8m23s, 15:33) after B-060; spex 28 + 04 pass after
  B-063.
- checkpoints: `69c0a1c` (B-060 + B-063), `7676807` (shift final, docs; re-checkpointed for this line).

## Shift 20261013-154001 (20): C-07 finished, B-064, B-065
- did: C-07 rest: `random:` under writes, `planned:`/`date:` forms, a
  309-TODO search. Pass 1 of C-07 is done. Started C-08 (all seven sorts).
- found + fixed: B-064 (S3): a `random:N` sample (and the "Random 20"
  preset) was redrawn on every recompute, so ticking one off swapped the
  others. The store keeps a seed, renewed only when the query or filter
  changes; `Query.apply({:random, n, seed})` ranks by `phash2({seed,
  uuid})`; `QueryLang.run/4` takes `seed:`. Unit test + spex 51.
- found + fixed: B-065 (S3): the store held Memelex's order (grouped by
  status), so a status change moved the row under Default and among the
  ties of every sort (the default view, top:25, swapped two P2s on an
  edit). `Core.Sort.canonical/1` (created, uuid) applied in
  `do_refresh/2`. Unit test + spex 52 (red first: row 3 → row 8).
- questions: Q-018 (`date:` and This week are due-else-planned: a TODO
  planned today but due Sunday is missing from both).
- tests: unit 188 passed (+2) · compile: 19 boundary warnings (unchanged) ·
  full spex **46/46** (8m33s, 16:02) after B-065.
- checkpoints: `7bb258a` (B-064), `2ff7c37` (B-065 + shift final; re-checkpointed for this line).

## Shift 20261013-161001 (21): the user's answers (Q-003..Q-008), B-066, B-026
- did: acted on the ANSWERs that arrived at 16:09, and U-005. Q-004:
  `tag:` is exact and case-sensitive (agrees); B-019's spelling note closed
  as by design. Q-007: B-028 → S4 deferred. Q-008: DEVIATIONS.md entry
  ("reopen means Untriaged"), B-029 wontfix. Q-005: B-023 unblocked with a
  plan. Q-003 → B-068 and U-005 → B-067 filed as features with plans.
  C-08: every Filter preset checked against its label.
- found + fixed: B-066 (S3): a tag with a space (kept as typed per Q-004)
  couldn't be searched; the bar's own `tag:deep work` suggestion split at
  the space. `Core.QueryLang` now groups double-quoted words, suggests
  `tag:"deep work"`, and `"phrase"` free text works. 2 unit tests + spex 53
  (red first).
- fixed: B-026 (S3, Q-006): Esc / a click outside park the New TODO draft;
  `n` restores it; Cancel and Create clear it. Attempt 1 broke spex 05
  (asserted the old rule) and leaked a parked draft into spex 21 and 24, so
  it was reverted; attempt 2 added `ViewStore.discard_new_todo_draft/0` (an
  epoch in the view snapshot) for the reset path. Spex 54 (red first).
- questions: Q-019 (High priority lists done and cancelled TODOs).
- tests: unit 190 passed (+2; one B-037 flake run) · compile: 19 boundary
  warnings (unchanged), 0 other · full spex **47/48** (8m54s,
  16:35) after the ViewStore hook; spex 51 failed once (random sample,
  space) and passed alone right after.
- checkpoints: `4e5d9ea` (B-066), `1d9c7ee` (B-026), shift final re-checkpointed after this line (`refs/qa/latest`).

## Shift 20261013-164001 (22): the Q-001/Q-002 contrib pin bump (tried, reverted), B-069
- kind: qa (the bump counts as QA and goes first, PROMPT §2).
- did: U-006 applied (→ line; subtasks on hold). Bumped `scenic_widget_contrib`
  af27f6f → e4534ee as Q-001/Q-002's answers ask: `mix.exs` needed
  `override: true` (calendex pins af27f6f) and the unused `opts \\ []`
  default dropped. Compile green (19 boundary, 0 other), unit 190/190, full
  spex **38/48** (spex-20261013-164129.log): every failure typed into a field.
- found: B-069 (S2). Reproduced by hand (`qa key /; qa type cobalt` →
  `search="co"`). The new TextField captures `:codepoint` when focused; a
  parent rerender with a changed `initial_text` re-inits it in place
  (`{:_update_, …}`, no `handle_update/3`) with `focused: false`, and the
  stale capture swallows all later typing. Fixed app-side: the tools bar
  (`search_seed`) and the New TODO dialog (`field_seed`) keep the fields'
  params fixed while typing. That turned 7 of the 10 failures green on the
  bumped tree. 23, 27, 28 and the new paste spex 56 still failed, so the pin
  was **reverted** (pin, lock, `deps/` verified on af27f6f).
- kept: the B-069 seeds, verified on af27f6f (10/10 typing spex, unit 190/190).
  New spex 55 (B-014 picker Esc + Q-002 whole month) and 56 (B-001 paste)
  are parked in `qa/patches/contrib-bump/` for the retry.
- tests: unit 190 passed · compile 19 boundary warnings (unchanged), 0 other ·
  full spex on the reverted tree with the seeds **46/48** (8m18s,
  spex-20261013-165721.log): 23 (today's calendar cell set no due date) and
  27 (due landed on the 24th, not the 10th) both failed on date-picker
  clicks, and both **passed together** straight after (2/2, 17:06) and in
  the 16:54 subset. They are order-dependent picker-click flakes, not the
  seeds, which touch only the text fields' params. Watch them.
- checkpoints: `f3ce4b0` (pre-bump), `8065cbe` (bump, before the seeds),
  `5de468c` (bump + seeds); shift final `4208f35`, re-checkpointed for this line (`refs/qa/latest`).

## Shift 20261013-171001 (23): the contrib pin bump lands (B-069), B-071
- kind: qa (the bump counts as QA and goes first, PROMPT §2).
- did: re-applied the Q-001/Q-002 bump (contrib af27f6f → e4534ee,
  `override: true`, `constellation_dep/5` default dropped, spex 55 and 56
  moved back in). Three app-side causes behind last shift's 23/27/28/56
  failures: (1) a click focuses or blurs a `:direct` TextField without
  moving its `:codepoint` capture, so the hosts (tools bar, dialog, details
  pane) now answer `focus_gained`/`focus_lost` with `put_child(id, :focus |
  :blur)`; (2) single-line Tab arrives as `{:tab_pressed, id, shift?}`, which
  the search bar's completion didn't match; (3) spex 56 raced xclip taking
  the selection (`copy!` now waits). Failing set 3/5 → 5/5, then full run.
- found: B-070 (S3, upstream: a click below the last line puts the caret at
  the start; contrib patch in the entry), B-071 (S3: two lines pasted into
  the title stored a newline; fixed app-side with `Core.Validate.title/1` at
  both title writes; red-first unit test + spex 56 scenario).
- fixed: B-069, B-001 (on `:77`; awaiting the user's desktop check), B-014,
  B-021 (all via the bump), B-071 (app side).
- tests: unit 191 passed (+1) · compile 19 boundary warnings (unchanged), 0
  other · full spex **50/50** at 17:26 (spex-20261013-171616.log, 545s) on the
  bumped tree before B-071; 56 + 05 + 07 3/3 after it. Second full run after
  B-071: **50/50** at 17:39 (spex-20261013-173016.log, 547s).
- checkpoints: `75d15f0` (failing set green), `bd6bf07` (full run green),
  `0d6156b` (B-071); shift final = `refs/qa/latest`.

## Shift 20261013-174001 (24): B-068 steps 1-2 (tag editing, the store side)
- kind: feature (the last shift was qa; B-068 is the oldest approved feature).
- did: spex 27 baseline green (6 scenarios). New pure `TodoMe.Core.Tags`
  (exported): `user_tag?/1` (not the `#TODO` marker spellings, not an ISO
  day), `user_tags/1`, `normalize/1` (trim, drop blanks and exact repeats,
  case kept per Q-004), `replace_user_tags/2`. `TODOs.update_details/2`
  takes `:tags` (the whole label set) as one canonical `replace_tags`
  modification that keeps `#TODO` and date tags; absent means untouched. So
  the editor's existing `update_todo` Save carries tags with no new store
  action. The dialog's vocabulary and the search bar's `tag:` suggestions use
  `Core.Tags.user_tags/1` instead of two copies of the rule. By hand on `:77`:
  dialog-created tags replaced through the store survive `qa restart`, and
  `tag:work` finds them. Step 3 (extracting the tag field) was sized and not
  started: the chip code is tied to the dialog's geometry. The design, line
  ranges and step 4 notes are in the B-068 entry.
- found: B-072 (S4, blocked Q-020): the dialog accepts `todo` (then hidden
  everywhere) and `2026-10-20` (stored as a date tag: a due-looking chip and a
  calendar date with no Due set) as labels.
- tests: unit **195/195** (+4, red first: `test/core/tags_test.exs` ×3,
  headless "update_todo replaces the user's tags…") · compile 19 boundary
  (unchanged), 0 other · spex 27, 28, 53 3/3 (spex-20261013-174523.log);
  05, 07, 08 3/3 (spex-20261013-174802.log).
- checkpoints: `2133a08` (code); shift final = `refs/qa/latest`.

## Shift 20261013-180001 (25): B-045 guard removed, B-047 fixed (Q-010)
- kind: qa (the last shift was a feature).
- did: Next up #1, the B-045 re-test. The contrib DatePicker (e4534ee)
  captures the pointer while open and the viewport sends a captured press
  only to the capturer, so the details pane's re-delivery guard
  (`date_events`, `{:press_settled, …}`, the `:_ping_` calls) was removed;
  covered presses act at once. By hand at 1680×860 a day over a subtask row,
  a day over its checkbox and gap/band presses never reach the pane. Spex 46
  gained the checkbox route. Then B-047 (S3, core dates; Q-010 answered
  option 1): `lib/memex/todos.ex` `set_date/3` untags the old ISO day on a
  change or Clear unless the other date shares it (untag before tag: each
  memelex write applies to the struct it is handed). Spex 57 drives Planned
  set → change → Clear by mouse.
- found: B-073 (S4, upstream): the calendar's Clear chip covers the sixth
  week's Fri/Sat numbers.
- tests: unit **196/196** (+1, red first: headless "changing or clearing a
  date takes its old ISO tag with it") · compile 19 boundary (unchanged), 0
  other · spex 06–09, 29, 37, 42–45, 55 11/11 + 46 1/1 (guard removal);
  spex 57 red with the untag disabled, then 08, 23, 24, 27, 46, 47, 49, 55,
  57 9/9 (spex-20261013-180925.log) · full run **51/51** at 18:21
  (spex-20261013-181135.log, 560s; 57 is new).
- checkpoints: `194bd77` (B-045), `f890914` (B-047); shift final =
  `refs/qa/latest`.

## Shift 20261013-183001 (26): B-068 steps 3 and 4 — tags in the details editor
- kind: feature (the last shift was qa).
- did: B-068 step 3: the New TODO dialog's chips, label band, highlight,
  band scroll and their geometry maths moved into the pure
  `TodoMe.GUI.Widgets.TagEditor` (`lib/gui/widgets/tag_editor.ex`); the
  dialog keeps its TextField, focus, Tab ring and clicks and passes a
  geometry map and origin (its layout unchanged, ~230 lines out). Step 4:
  the details editor has a Tags row under the description using the same
  module — type + Enter, × chips, band pick by Down/Enter and by mouse,
  half-typed label kept on Save/Ctrl+S, Cancel discards; `field_seed`
  keeps the title/description params fixed while tag rerenders happen
  (the B-069 hazard). Store side is step 2's `update_todo(…, %{tags: …})`.
- found: B-074 (S4, the editor's band has no wheel scroll): reproduced; a
  fix worked by hand but its new spex 58 scenario failed (bubble click
  added nothing), so both were reverted and saved as `qa/patches/B-074.diff`.
- tests: unit **202/202** (+6, `test/gui/tag_editor_test.exs`) · compile 19
  boundary (unchanged), 0 other · spex 27, 05, 53 3/3 after the extraction
  (spex-20261013-183248.log) · spex 58 red on the pre-step-4 pane
  ("Element 'tag_editor' not found"), green after (spex-20261013-184035.log)
  · full run **52/52** at 18:51 (spex-20261013-184151.log, 577s; 58 is new).
- by hand: dialog tags (chips, band narrowing, Down/Enter, mouse pick, ×,
  Cancel, wheel and key scroll with 43 labels); editor tags (title edit +
  tags in one Save, Ctrl+S, `qa restart` keeps `["#TODO", "persist-me"]`).
- checkpoints: `cdb5993` (step 3), `1332db3` (step 4); shift final
  `f21308f` = `refs/qa/latest`.

## Shift 20261013-190001 (27): U-007 filed; B-023 fixed; B-058 attempted and reverted
- kind: qa (the last shift was feature).
- did: INBOX U-007 (hyperlinks, `[[` picker, uuid targets) filed as B-075
  (feature, four pieces, queued after B-067), with the `→` line; the stale
  NOTE above `also_subtask_link` (memelex used to drop link kinds) corrected.
  B-023 (Q-005): `TodoStore` publishes `last_created`; the tools bar amends
  the dialog's `Created "X"` through a new compare-and-set
  `ViewStore.amend_status/2` to `…: hidden by the <label> filter` / `the
  search` when the landed TODO isn't visible. First design (the tools bar
  saying every "Created") made spex resets show stale "Created" (the seeder
  creates through the store) and failed spex 01; replaced the same shift.
  B-058 (Q-016: Esc on the list clears an active search): built with a
  unit test and spex 60 (red without, green with), but the full run showed
  it breaks spex 26; reverted, saved as `qa/patches/B-058.diff`, left in
  progress with notes.
- found: nothing new filed (the spex-26 interaction is in B-058's entry).
- tests: unit **203/203** (+1, `view_store_test.exs` amend) · compile 19
  boundary (unchanged), 0 other · spex 59 red for the right reason
  (spex-20261013-190148.log), green with 05, 54, 04 (…190252) and 01, 05,
  28, 60 (…190739) · full run **53/54** at 19:18 (spex-20261013-190855.log,
  574s; 26 failed from the B-058 patch) · spex 26 alone 1/1 after revert.
- by hand: `qa restart`, `n`, a title, Enter → status bar `Created "Ring
  the dentist": hidden by the Top priority filter`; `qa reset` leaves it
  empty; no errors.
- checkpoints: `2d7745a` (B-023 first design), `26bba4b` (pre full run),
  `16f032f` (B-058 reverted); shift final = `refs/qa/latest`.

## Shift 20261013-193001 (28): B-058 landed; U-008 filed as B-076
- kind: qa (resumed in-progress B-058, priority 2; the last shift was also qa).
- did: B-058 (Q-016: Esc on the list clears an active search): re-applied
  `qa/patches/B-058.diff`, then found why spex 26 broke. Filter → Done
  leaves the cursor on the only row; the reset's Esc now cleared the search
  first, so the list pane scrolled to keep that row (the last of 39) in
  view, and `MemexSeeder.reset_view/0`'s nil cursor never scrolled it back,
  so `click_todo!` hit a gap between rows. The app is right (it's what the
  × does); the shared test reset now flips the sort with a nil cursor to
  send the pane back to its top, then clears the cursor. INBOX U-008
  (subtasks settled, amended at about 19:40: the migration only adds) filed
  as feature B-076 with four pieces and the user's "ensure we dont delete
  anything" condition; B-054/B-055 unblocked as its pieces 3 and 2; B-075
  requeued after B-076 piece 1; the U-006 hold note lifted.
- found: B-077 (S4, triage): spex 51 failed once in the full run (the space
  after Esc from the bar didn't complete); passes alone 7/7.
- tests: unit **204/204** (+1 keymap) · compile 19 boundary (unchanged), 0
  other · spex 26 alone 0/1 (patch, old reset) → 1/1 (new reset) · full
  run **53/54** at 19:46 (spex-20261013-193627.log, 594s; 51 = B-077) ·
  spex 51 alone 7/7.
- by hand: `/`, `priority:high`, Esc keeps the query, Esc clears it (9 of
  9); Help's row "Back, or clear the search" unclipped; no errors.
- checkpoints: `5eac90b` (B-058), `3257ab3` (shift final, before this LOG
  entry); final = `refs/qa/latest`.


## Shift 20261013-195001 (29): B-067 built (U-005, similar titles)
- kind: feature (the last shift was qa).
- did: B-067 steps 2-4 (INBOX U-005). `TodoMe.Core.Similar.titles/3`
  (new, pure; words, case-insensitive, the last word a prefix while typed,
  one slip forgiven, stopwords never match alone, >= 60% of the draft's
  real words, closest first; 12 units incl. 1000 TODOs < 100 ms). The New
  TODO dialog lists up to 5 similar TODOs (status shown, done green)
  beside the panel, level with the title; a click parks the draft and
  opens the old TODO via the new `TodoStore.reveal/1` (clears the search,
  then the filter to All, only if they hide it; the status line says so).
  The dialog now owns its Esc: it hides the rows first, then closes;
  `Commands.actions(:escape, %{dialog: :new_todo})` is `[]`.
- found: Scenic's semantic store never forgets a primitive a live graph
  dropped, so `click_element` can't prove absence (noted in STATE, spex 61
  clicks and asserts nothing opened; memory saved).
- tests: unit **218/218** (+12 similar, +1 keymap, +1 store reveal) · compile 19 boundary (unchanged), 0 other · spex 61
  alone 1/1 (5 scenarios), then with 59 and 54 3/3 (7 scenarios) · full run **55/55** at 20:10 (spex-20261013-200001.log, 609s; step 3 + the Esc change).
- by hand: `pay the elec` → the row beside the panel; Esc hid it, `t`
  brought it back, Esc Esc closed, `n` reopened with the draft and the row,
  a click opened the TODO (9 TODOs, cursor on it); with the Done filter, `fix the leak` + click → filter All, the row under the cursor, "Opened \"Fix the leaking tap\": the list was hiding it". No errors.
- checkpoints: `37813ad` (step 2), `e4fe3b0` (step 3), `29f97ee` (step 4); final
  = `refs/qa/latest`.


## Shift 20261013-202001 (30): three answered questions fixed (Q-017, Q-018, Q-012)
- kind: qa (the last shift was feature).
- did: B-062 (Q-017): `due:<7d` / any `<Nd` is now "open and due before
  today+N" (overdue in, day N and done/cancelled out); Filter → Next 30 days
  (`date:<30d`) follows. B-078 (new, from Q-018): `date:` ranges and
  `Query.in_range/2` match when either the due or the planned date is in
  range; overdue/none keep the action date. B-050 (Q-012): `Colors` and
  `Query` read the status column only; "pending"/"unknown" dropped from
  Active. DEVIATIONS gains two 2026-10-13 lines (`<Nd`, PR-DATE-03).
  QUESTIONS: Q-017/018/012 → Resolved; Q-019 and Q-020 had been filed under
  the Resolved heading and are back in Open.
- found: B-078 (S3, fixed: This week left out a TODO planned today but due
  after the week); B-079 (S4, triage: the popup offers the token just typed).
- tests: unit **221/221** (+2 Q-018, +1 B-050; B-062 extended one) · compile
  19 boundary (unchanged), 0 other · each new unit and spex step failed first
  for the right reason · spex 28 + 03 2/2 (B-062), 28 + 03 + 20 3/3 and 49
  1/1 (B-078), 08 + 09 + 03 + 10 + 20 5/5 (B-050) · full run **55/55** at 20:43 (spex-20261013-203211.log, 624s).
- by hand: `/` + `due:<7d` → tap (overdue) + bill; Next 30 days the same,
  completing the bill drops it; bill planned today → This week lists it,
  This month tap + bill, Overdue the tap; migrated Done TODO → Untriaged:
  card unticked, no pill; legacy `pending` shows no pill. No errors.
- checkpoints: `31c47fa` (B-062), `b161b36` (B-078), `4e355b9` (B-050);
  final = `refs/qa/latest`.


## Shift 20261013-205001 (31): B-076 piece 1, the subtask link model
- kind: feature (the last shift was qa).
- did: B-076 piece 1 (INBOX U-008). `Core.Subtasks.parent_uuid/1` reads the
  oldest `subtask_of` link (no meta read); `Memex.TODOs.create/1` puts the
  link in the `TODOs.new/1` params (one write; `also_subtask_link/2` and the
  meta write gone). Add-only migration: `Subtasks.link_migration/1` (pure
  plan) + `Memex.TODOs.migrate_subtask_links/0` (one save per child: link +
  `subtask_link_migrated` marker; `meta.parent_uuid` and kind-less links
  stay; orphans untouched and logged), run by `TodoStore` in
  `:initial_refresh` before the first read. `TodoMe.Core` exports
  `Subtasks` (B-003: 19 → 14). DEVIATIONS and ARCHITECTURE (Storage) say so.
  History for the migration waits on B-048 (nothing writes history yet).
- found: nothing new (B-077 seen a second time; noted on the entry).
- tests: unit **232/232** (+11: 9 in subtasks_test, 2 in todo_store_test
  incl. the superset/rerun test; the create test failed first on the old
  code, and a links-replacing mutation failed the superset test) · B-037
  flake seen once (13 failures), then 3 green runs · compile **14** boundary
  (was 19), 0 other · spex 29 + 50 2/2 · full run **54/55** at 21:08 (spex-20261013-205815.log, 625s; spex 51 failed at line 49 = B-077, second sighting; 1/1 alone).
- by hand: subtask added from the pane → one `subtask_of` link, meta `%{}`, the ↳
  badge and 0/1 pill, unchanged after `qa restart`; a meta-only child
  planted on "Old idea" → no parent before restart, after it the link +
  marker (meta.parent_uuid kept) and "Write TodoMe spex" shows 0/1 (shot
  20261013-210923-migrated.png); a second restart changed nothing. The
  migration's info line is filtered in test (`config/test.exs` level
  :warning). No errors.
- checkpoints: `feb576d` (piece 1a: reader + atomic create), `2fffef0` (final) =
  `refs/qa/latest`.


## Shift 20261013-211001 (32): Q-013 date cues (B-080), B-081 found
- kind: qa (the last shift was a feature).
- did: Q-013 (answered "do all four") as B-080. `Core.Dates.cue/3` (pure:
  `{:overdue | :today | :due | :planned, text}`, open TODOs only for
  overdue/today) and `Dates.planned_label/1` ("week of <Sunday>"). The card's
  `date_label/4` uses it: "due today" in the accent, "planned week of …" for
  week plans. The pane's tiles are now four: Created · Modified (falls back
  to Created) · Due ("Overdue" in the overdue colour / "Due today" in the
  accent) · Planned (day or "week of …", red when the plan made it overdue;
  "week of" moves to the label line in narrow tiles). (2) and (3) of the
  answer both named the Due tile, so Due stayed and Planned joined it: noted
  under Q-013 for the user to overrule.
- found: **B-081** (S3, upstream): a Due/Planned calendar reopens on the month
  it was last browsed to, even for another TODO with no date (contrib
  `DatePicker.handle_update/3` keeps `display_month` on a nil selection;
  `close/2` never resets it). Patch proposed in the entry. Found because
  spex 62 missed today's cell after spex 47 browsed to next month.
- tests: unit **237/237** (+5 `cue/3`/`planned_label/1`; failed first on the
  undefined function) · compile **14** boundary, 0 other · spex 62 new: failed
  on the old card/pane (`no "due today" on the card`), passes now · spex
  06+08+47+49+57+62 **6/6**, final 06+47+62 3/3.
- by hand: due today, overdue tile, planted week plans (current and last
  week), 1000×700 tile fit; shots 20261013-2113* / -2119* / -212023-*. No
  errors.
- by hand too: a due-today TODO completed from the pane reads "due
  2026-10-13" muted and a plain "Due" tile (shot -212233-done-due-today).
- checkpoints: `4dc9a54` (B-080); final = `refs/qa/latest`.


## Shift 20261013-213001 (33): B-076 piece 2 (parent line), B-082 found and fixed
- kind: feature (the last shift was qa).
- did: B-076 piece 2 (INBOX U-008 item 5, Q-015): a subtask's details pane
  shows a muted "↳ <parent title>" under the heading, on the tags' line
  (tags follow it; ellipsised to half the pane), and a press on it
  (`:open_parent`, a rect under the text) opens the parent with the cursor
  on it, even when the filter hides the child. A middle TODO shows its
  parent line and its own Subtasks; a missing or deleted parent draws no
  line. Closes B-055. One file: `todo_details_pane.ex`.
- found: **B-082** (S3): on a list row a child's ↳ badge was drawn over its
  date label ("↳ Write Todo<due 2026-10-18>spex"), a parent's long title ran
  under its `0/1` pill, and the badge was cut mid-word. Fixed in
  `todo_card.ex` (title reserves the pill's slot; the badge ends left of the
  date, measured, and is ellipsised). Asked **Q-021** (a key to go to the
  parent; the line is mouse-only, as the subtask rows are).
- tests: spex 63 new (failed first: no "↳ Write TodoMe spex" line; passes) ·
  unit `test/gui/todo_card_test.exs` new, 3 tests (0/3 on the old card,
  3/3 now) · unit **240/240** · compile **14** boundary, 0 other (spex 63
  first referenced `Core.Subtasks` = 15; rewritten black-box) · spex
  63+29+50+06+58 5/5, 01+02+10+29+62+63 6/6 · full run **56/57** (spex-20261013-213959.log, 637s; spex 38 failed once, 2/2 alone: filed B-083 triage).
- by hand: child, grandchild, tags beside a long parent, deleted parent,
  1000×700, the B-082 rows before and after; no errors. A replay of mine
  typed into the still-focused subtask field and then ran as list shortcuts
  (space completed the parent): my sequencing, not a bug (the field keeps
  focus after Enter by design).
- checkpoints: `66861f4` (piece 2); final `0da3ca7` = `refs/qa/latest`.


## Shift 20261013-220001 (34): B-048 history entries (Q-011 answered)
- kind: qa (the last shift was a feature).
- did: B-048 / Q-011 (the user: "Every time we update a tidbit, we ought to
  be recording history … History should be immutable"). `lib/memex/todos.ex`
  logs one line per change through the canonical `Memelex.My.TODOs.log/2`
  after each successful write: create (`Created` / `Created as a subtask`),
  status, priority, Due/Planned (set, change, clear), description, the
  editor's title (`Renamed from …`) and tags (`Tags: +x, −y`), and delete
  (after it, on a fresh read that carries `deleted?`, so it can't undelete;
  memelex's `get` returns soft-deleted rows). Each line is written on a
  fresh read: `also_date_tag/2` hands back the untagged struct, and
  `log/2` saves the whole struct, so logging on it would drop the day tag
  (unit-tested). Best-effort: a failed log never fails the edit. The
  subtask link migration appends its line in its one existing save.
  Found and fixed alongside: `Core.History` sorted by day only, so a day's
  edits showed oldest first and `recent/2` kept the oldest. DEVIATIONS
  entry corrects P0.4. Upstream memelex patch proposed in B-048 (record
  history in `Wiki.update/2`; then TodoMe's `also_log/2` must go).
- tests: spex 64 new (failed first: no entry after a status change;
  passes) · unit `history_test.exs` +1 (failed first: oldest first) and
  `todo_store_test.exs` +2 (date log keeps the day tag; delete logged and
  stays deleted) · spex 08 and 57 asserted a word was nowhere on screen,
  and the timeline now rightly shows it: they use the new
  `AppReset.wait_for_no_text_outside_history?/2` · unit **243/243** ·
  compile **14** boundary, 0 other · spex 64+08+57+07+58+29+05 4/7 (64's
  given step and 08/57 as above), then 64+08+57 3/3 · full run **58/58**
  (spex-20261013-220546.log, 642s; before the delete log and B-084) ·
  after them 09+43+64 3/3, 64 (with B-084's scenario) + 06 + 44 pass.
- found: **B-084** (S4): a timeline line was cut at a fixed 60 characters,
  mid-word, no "…", with half the pane free (`timeline_entries/4`'s
  `String.slice`). Fixed: shortened to the pane's width with
  `FontMetrics.shorten(…, terminator: "…")`. Spex 64 scenario 2 drives `e`,
  real typing and Ctrl+S (failed first with the cut; passes).
- by hand: status pick, long rename, history newest first (shots
  -221735-after_edit, -221937-b084_after); history survives `qa restart`
  (stamps reload as strings, still ordered); no errors.
- checkpoints: `18800ca` (B-048 + B-084); final = `refs/qa/latest`.

## Shift 20261013-223001 (35): B-076 piece 3a (subtree writes), B-085 found and fixed
- kind: feature (the last shift was qa).
- did: B-076 piece 3 split; 3a is the store half of U-008 items 6-7.
  `Core.Subtasks.descendants/2` (any depth, each TODO before its parent,
  cycle-safe) and `open_descendants/2`; `Memex.TODOs.set_parent/2` (one save
  replacing only the `subtask_of` links, its history line naming the old
  parent's title and uuid; refuses a loop); `TodoStore.complete_all/1`,
  `delete_all/1` (soft deletes) and `delete_keeping_children/1` (children
  move to the TODO's own parent or top level first). One TODO per write,
  children first, stopping at the first failure, each write logged. No UI
  yet: 3b (the confirm) is planned in B-076 with every entry point.
- found: **B-085** (S3, test infra): `await_store_ready!/0` returned before
  the store's 250 ms boot poll had run, so the store's once-per-boot link
  migration fired inside a test and stole its planted legacy child (the
  migration test, `{:ok, 1}` for 2, deterministic with seeds 2 and
  750170). Fixed: wait past one poll, then `sync/0`. Possibly B-037's cause.
- tests: units `subtasks_test.exs` +2 and `todo_store_test.exs` +3 (store
  tests failed first on the missing actions; the core ones were written
  first but not run red) · store file 21/21 on seeds 2, 750170 and 6
  random · unit **248/248** · compile **14** boundary, 0 other · spex 29 +
  09 2/2 · full run **58/58** (spex-20261013-224000.log, 648s).
- checkpoints: `287c8b8` (code); final = `refs/qa/latest`.

## Shift 20261013-231001 (36): C-08 finished; B-086 found and fixed
- kind: qa (the last shift was a feature).
- charter: C-08 (filter, sort and view dropdowns), now `explored`. All
  seven sorts again on the fixture: ties keep creation order in both
  priority directions, "no priority" last both ways, Newest/Oldest mirror,
  Default = Oldest first (by design, B-065). Keyboard in an open toolbar
  list: any key but Esc closes it and routes as usual, like the details
  pane's lists; left as is under Q-007's answer.
- found and fixed: **B-086** (S3): in a 500px window the Filter list (14
  rows) always opened downward, so "Done" was drawn under the status bar
  and "Cancelled" fell below the window edge. The renderizer now tells the
  bar its room below (`room_below`, in its data and a put on each reframe);
  `ToolsBar.list_direction/3` reuses B-051's `Dropdown.direction_for/3` in
  window coordinates, pinning a list that doesn't fit to end at the status
  bar (over the bar and title if it must). An open list re-pins on resize.
- tests: spex 65 (new; failed first: "Cancelled ends at y=547.0; the status
  bar starts at 474"; passes) · unit **248/248** · compile **14** boundary,
  0 other · full run **58/59** (spex-20261013-231623.log, 656s; the
  failure is spex 51, B-077's flake, third sighting; 51 + 65 alone 2/2).
  Spex 51 now prints `{focus, search}` before `j`, before the space and at
  the failure, read without a settle wait (B-077's suggested logging)
- by hand: 1680×500 all presets on screen and "Cancelled" picks; 1680×1005
  opens down; Sort at 800×500 down; resize with Filter open re-pins. No log
  errors. Random 20 over 309 TODOs: cursor on the sample's first row, list
  at the top (C-08's old sighting not reproduced).
- checkpoints: `abb8365` (B-086); final = `refs/qa/latest`.

## Shift 20261013-233001 (37): B-076 piece 3b, delete half (closes B-054)
- kind: feature (the last shift was qa).
- feature: deleting a TODO with subtasks now asks. `ConfirmDelete` reads
  the target's descendants on open; with some it adds "It has N
  subtask(s)." and Keep / **Just this one** (`delete_keeping_children/1`:
  children move up to its parent, or top level) / **Delete all**
  (`delete_all/1`). Enter is Just this one, never "all"; the status bar
  then says "enter just this one    esc keep". Without subtasks the dialog
  is unchanged. Every delete route goes through this dialog. Files:
  `confirm_delete.ex`, `status_bar.ex`, spex 66 (new).
- found: **B-087** (S3, kanban, filed only): with the details pane open
  a board card for a TODO with subtasks shows no title, only "0/1" (the
  title gets ~1px: check, priority slot and pill slot all reserved).
  B-043 (toolbar off an 800px window) seen again; peripheral. Q-022: a key for Delete all (recommend `a`).
- tests: spex 66 failed first ("the confirm doesn't say the TODO has a
  subtask"), then 66 + 42 + 09 3/3, 29 + 63 2/2 · unit **248/248** ·
  compile **14** boundary, 0 other · full run **60/60** (spex-20261013-233535.log, 665s)
- by hand: two typed subtasks, `x`, the three-button confirm; Just this
  one by mouse left both children linkless; a grandchild then Delete all
  removed both with "Deleted "child one" and 1 subtask". Kanban `x` and TODO menu → Delete TODO on a parent with a done child: "It has 3
  subtasks.", Delete all, gone after `qa restart`. No log errors.
- checkpoints: `bc49cd1` (the dialog); final `d6ada92` = `refs/qa/latest`.

## Shift 20261013-235001 (38): C-09, list pane at scale
- kind: qa (the last shift was feature).
- charter: C-09 explored with `qa bulk 300` / `bulk 40`: wheel, scrollbar,
  clicks and the checkbox after 200 ticks (right rows), hidden rows under
  the toolbar/title/status bar (not clickable), the wheel under the New
  TODO dialog, `j` auto-scroll, hover, the "No TODOs match" state.
- found and fixed:
  - **B-088** (S3): the list's scrollbar was never painted, at any length.
    The driver leaks the rows' scissor onto later siblings; the old
    workaround lived in a hand-patched `deps/` and the contrib bump lost
    it. `TodoListPane.render/1` now gives the bars a scissor group of their
    own. Spex 25 now counts thumb pixels (it only hit-tested before).
  - **B-089** (S3): the wheel scrolled the list behind the New TODO dialog,
    even over its description box. The wheel handler now checks `modal?/1`
    as hover did.
  - **B-090** (S4): after a wheel turn or `j` auto-scroll, the hover fill
    rode away with its row. `scroll_to/3` drops a set hover with one rebuild.
  - **B-091** (S3, test): `QueryLangTest` "date: ranges…" failed Wednesday
    to Saturday (today − 3 is inside a Sunday-started week); "past" is now
    the day before the week began.
- tests: spex 25 failed first for each of B-088/089/090, then 25 alone
  1/1 each time; 02, 06, 09, 11, 25, 31, 34, 52 **8/8** · unit **248/248**
  · compile **14** boundary, 0 other. No full run (due shift 42).
- by hand: thumb and track paint at 309 rows (and at x≈831 with the
  details pane open); row 101 stays put through 40 ticks under the dialog;
  no stale hover after a turn, the right row lit after one move. No log errors.
- harness note: `qa bulk 300` exits on a 5 s `TodoStore.sync` timeout
  (one refresh per create); the rows still land.
- checkpoints: `856a77f` (B-088/089), `551d091` (B-090/091); final = `refs/qa/latest`.
- late addition: the wheel under the delete confirm is ignored (by hand).
  Filed **B-092** (S4, triage, C-12): `x` from the list opens the details
  pane for the confirm's target, and Keep/Esc leaves it open.

## Shift 20261014-001001 (39): B-076 piece 3b, the complete half
- kind: feature (the last shift was qa).
- feature: U-008 item 6. Completing a TODO that still has open subtasks
  asks "Complete this TODO? / It has N open subtasks." with Cancel,
  **Just this one** (lit; Enter) and **Complete all**; Esc and a scrim
  click cancel; reopening and leaves never ask. One pure decision,
  `Commands.complete/2`, behind every complete route: space and the TODO
  menu (`Keymap.context` now carries `all`), the list and board
  checkboxes, the details pane's Complete and subtask rows
  (`Commands.run/1`). New permanent layer `ConfirmComplete`; `ViewStore`
  gains `confirm_complete/1` and a `dialog_target` cleared with the dialog.
  Status bar "enter just this one    esc cancel". Piece 3 is complete.
- found while looking: the lit button was Complete all though Enter
  answers Just this one, and the status read "2 open subtasks still
  open"; both fixed before the run. New **Q-023**: the Status dropdown,
  the board's `>` and a drag into Done set Done without asking
  (recommend: ask there too).
- tests: keymap units +2 (failed first) · spex 67 new, red with the
  decision disabled ("space on a parent with open subtasks did not ask"),
  then green · unit **250/250** · compile **14** boundary, 0 other ·
  full run **60/61** (spex-20261014-001628.log, 692s): spex 62 failed on a
  hardcoded "overdue 2026-10-10" (B-093, S4 test; now read off the
  snapshot), then 62 + 67 + 66 3/3.
- by hand (`:77`): End + space, TODO menu → Complete / reopen, panel click
  (stays), `j x n space` under the dialog (inert), scrim click (cancels),
  Complete all (three done), board checkbox + Enter (parent only, "1
  subtask still open"). No log errors.
- checkpoints: `a350f80` (the feature); final `7c7b510` = `refs/qa/latest`.
- next: QA turn, C-12 (B-092 first, now easy with `dialog_target`).

## Shift 20261014-003001 (40): C-12 delete side — B-092, B-094
- kind: qa (the last shift was feature).
- did: B-092 reproduced (`x` with no pane, then Keep or Esc, left the pane
  open) and fixed: the delete confirm now takes `view.dialog_target` like
  the complete confirm (`ViewStore.confirm_delete/1`, one
  `{:confirm, dialog, uuid}` cast for both); `Commands` sends it when
  nothing is open, so `x`, Delete, the board's `x` and the TODO menu ask
  without opening anything. `ConfirmDelete` and the status bar's hint read
  `dialog_target || selected_uuid`.
- found while checking it: B-094 (S4): after Delete all on a parent whose
  subtasks sort above it, the cursor skipped two rows past the parent's
  neighbour. `Core.Cursor.resolve/3` kept the old index; it now follows the
  first surviving TODO after the cursor (else the nearest before). Fixed.
- found: B-094   fixed: B-092, B-094   questions: none
- tests: unit **252/252** (+2 cursor cases, red first; keymap case
  rewritten) · compile **14** boundary, 0 other · spex 42 new scenario (red
  first: "x opened the details pane to ask") · spex 66 new scenario (red with
  the old rule: "on Shipped it, not Read Widgex guide") · 42 + 66 + 09 + 22
  4/4 · full run **61/61** (spex-20261014-003623.log, 699s).
- by hand (`:77`): TODO menu → Delete TODO, the Delete key, Esc, Keep, a
  scrim click, a 2-subtask parent from the list (three buttons, "enter just
  this one", Delete all + status line), cursor after deleting the first,
  the last and a subtree. No log errors.
- checkpoints: `43d1ce4` (the fixes); final `36850f3` = `refs/qa/latest`.
- next: feature turn, B-076 piece 4 (reparent/detach); then C-12's
  complete side.

## Shift 20261014-005001 (41): B-076 piece 4a (detach) + B-095
- kind: feature (the last shift was qa).
- did: B-076 piece 4 split; **4a built**: the "↳ parent" line in a
  subtask's pane ends in a small × (`:detach_parent`); a press calls the
  new `TodoStore.set_parent(uuid, nil)` (wraps `Memex.TODOs.set_parent/2`:
  one save, other links kept, history "Parent: "X" (uuid) → top level"),
  with a status line. Both TODOs stay; the pane stays on the child. The
  store action also reparents and refuses loops (for 4b's picker).
- found while checking it by hand at 00:53 AWST: **B-095** (S3): Created,
  Modified and History lines showed the UTC day (yesterday, for 8 hours
  every morning in Perth). Fixed: `Core.Clock.local_date/1,2`, used by
  `Core.Dates.to_date(%DateTime{})`.
- found: B-095, B-096 (S3, upstream: the DatePicker's "today" is UTC),
  B-097 (S4, upstream: its Clear button covers two cells)   fixed: B-095
  questions: Q-024 (the three DatePicker patches)   B-037 flake recurred once.
- tests: unit **257/257** (+2 store set_parent, +3 new `clock_test.exs`;
  red first) · compile **14** boundary, 0 other · spex 63 new scenario (red
  on the old pane: "could not click :detach_parent", then green) · 29 + 06
  + 63 3/3 · 49 + 62 + 64 3/3. No full run (due at shift 45).
- by hand (`:77`): × on a child's parent line (badge, parent's 0/1 and the
  line gone; history and status line right); a TODO made with `n` after
  midnight reads 2026-10-14 everywhere; a middle TODO detached keeps its
  grandchild, and both survive `qa restart`. No log errors.
- checkpoints: `9b03959` (code); final = `refs/qa/latest`.
- next: QA turn, C-12's complete side; then feature 4b (the reparent picker).

## Shift 20261014-011001 (42): C-12's rest + B-098, B-099
- kind: qa (the last shift was feature).
- did: C-12 by hand on a three-level tree (bill → account number → old
  bill): ticking a subtask row with an open child of its own asks and
  Complete all ticks the grandchild; the pane's Complete + Enter (Just this
  one); Complete all then reopen leaves the children done; all of it
  survives `qa restart`; the cursor after Complete all under Top priority
  lands on the next row. All right. Then delete while editing, through the
  TODO menu: **B-098**.
- found: **B-098** (S3): a confirm (or New TODO, or Help) opened over the
  details editor gave focus to `:list`, so the editor had no keyboard
  after Keep/Esc; and Keep's press also focused the description under it
  (the contrib TextField takes every press), so the next letter went to
  the start of the description. Fixed: `ViewStore.close_dialog` returns to
  `:details` while the editor is open; the pane blurs a `focus_gained`
  while a dialog is up, and `:focus` leaves only the title focused.
  **B-099** (S3): a menubar menu dismissed while editing left no field
  focused (typing, even Ctrl+S, lost). Fixed: the tools bar bubbles
  `{:menubar_closed}` and the root re-sends the pane `:focus` while the
  editor is open with no dialog.
  **B-100** (S3, open): a toolbar list (Sort + Esc) opened while editing
  does the same as B-099; filed for the next QA turn.
  fixed: B-098, B-099   questions: none   B-037 flake recurred once.
- tests: unit **258/258** (+1 ViewStore; first run hit B-037, rerun green)
  · compile **14** boundary, 0 other · spex 68 new (red: storage held
  `{"Old idea DRAFT", "Yno priority, needs triage"}`, then green 1/1) ·
  full run (with B-098) **62/62** (713s) · B-099's scenario red with the
  tools-bar half backed out (storage `"Old idea"`), then 68 + 32 + 12 4/4
  and 42 + 66 + 67 + 61 + 37 5/5.
- by hand (`:77`): Keep → "Cancelled thing DRAFTXY", description untouched;
  menubar New TODO over the editor, Esc, type, Ctrl+S → letter in the
  title; TODO menu + Esc and View menu + click-away → "…D1ZK". No log
  errors.
- checkpoints: `04c4b21` (B-098), `664ddaa` (B-099); final = `refs/qa/latest`.
- next: feature turn, B-076 piece 4b (the reparent picker); then B-100,
  then C-12's last items.

## Shift 20261014-014001 (43): B-076 piece 4b (core + Q-025), B-075 piece 1
- kind: feature (the last shift was qa).
- did: B-076 piece 4b, "Make a subtask of…": no picker exists to copy and
  U-008 item 9 says to ask when placement is unclear, so **Q-025**
  (recommended: a small dialog reached from a muted pane line, a TODO menu
  row and a `p` key). Built the placement-free half:
  `Core.Subtasks.parent_candidates/4` (`Core.Similar` title match; never
  the TODO, its subtree, its current parent or a deleted TODO; open ones
  first; five at most). Then **B-075 piece 1** whole: `Core.Links`
  (`segments/1`, `uuids/1`, `link/2`; memelex's own link pattern, exported
  from Core) and `also_sync_links/1` in `lib/memex/todos.ex`, calling
  `Memelex.My.Wiki.sync_links/1` after every description write (create,
  `set_description`, `update_details` with a description) on a fresh read
  after the history lines.
- found: nothing new.   fixed: none (features)   questions: Q-025.
- tests: unit **271/271** (+2 subtasks, +9 links, +2 store; each seen red
  first: undefined function / missing module / no `mentions` link) ·
  compile **14** boundary, 0 other · spex 07, 37, 64, 29, 05 **5/5** ·
  full run **63/63** (spex-20261014-014943.log, 717s); then a tidy of
  `also_sync_links/2` (same behaviour): unit 271/271, spex 07, 05, 64 3/3.
- by hand (`:77`): typed a `[Fix the leaking tap](memex://…)` link into
  Old idea's description with real keys, Ctrl+S → a `mentions` link and a
  backlink on the tap; Ctrl+A, retyped plain text, Ctrl+S → both gone;
  history only "Description edited" ×2. No log errors.
- checkpoints: `5e32a43` (cores + Q-025), `12ff07a` (sync); final =
  `refs/qa/latest`.
- next: QA turn, B-100; then the feature turn: Q-025's picker if
  answered, else B-075 piece 2 (drawing and clicking links).

## Shift 20261014-021001 (44): B-100 (toolbar lists while editing), B-101
- kind: qa (the last shift was feature).
- did: **B-100** reproduced (Sort + Esc while editing: T lost, Ctrl+S dead).
  Root cause as B-099: the opening press blurs the title, and nothing told
  the root when a toolbar list closed. `tools_bar.ex` `close_dropdown/1`
  (every close: Esc, any key, a choice, a click away, a sibling switch) now
  sends the parent `{:menu_closed}`; the menubar route emits the same event
  (renamed from `{:menubar_closed}`), and `root_scene.ex`'s one clause
  refocuses the editor. Spex 68 gains "dismissing a toolbar list returns
  to the editor" (Sort + Esc; Sort + a choice). Then **B-101**, seen while
  replaying it: "Priority (high first)" (201.6px) ran under the Sort box's
  ▾; `Dropdown.draw_control/2` now shortens any label to the caret's edge
  with "…" (one pixel of side-bearing slack); spex 03 asserts it.
- found: B-101 (S4).   fixed: B-100, B-101.   questions: none.
- tests: unit **271/271** (one 246/271 run right after `qa down`, then 271
  twice; output not kept) · compile **14** boundary, 0 other · spex 68 red
  first (storage `"Old idea"`), then 3/3; the choose-a-row route red by
  hand with the line backed out · full run **64/64**
  (spex-20261014-021435.log, 724s) · B-101: 03 red first ("still draws the
  whole label"), then 03 + 26 + 68 5/5 and 08, 20, 35, 36, 48, 59 6/6.
- by hand (`:77`): Sort pick, Filter + Esc, View + click away → "Cancelled
  thing STUV" saved; sibling switching + Esc; Tab through an open list
  still moves to the description; View → Kanban mid-edit keeps the editor;
  Filter → Needs triage mid-edit → "Old idea FG"; Sort box reads "Priority
  (high firs…". No log errors.
- checkpoints: `cdd7d51`; final = `refs/qa/latest`.
- next: feature turn: Q-025's picker if answered, else B-075 piece 2; then
  C-12 / C-08 leftovers.

## Shift 20261014-024001 (45): B-075 piece 2 (links in the pane), B-102
- kind: feature (the last shift was qa). Q-025 still unanswered, so B-075.
- did: **B-075 piece 2.** `todo_details_pane.ex`: `description_runs/2`
  maps `Core.Links.segments/1` to styled runs (a live TODO's current
  title; a memex note's title from `todo.links`; a gone/deleted target's
  stored text, muted); `wrapped_text/6` now wraps styled graphemes, and
  `draw_line/4` gives each link piece a chrome rect shape with
  `id: {:description_link, uuid}` + `input:` and a 1px underline in the new
  `Theme.color(:link)`. A press opens a TODO as a subtask row does (even
  filtered out); a note sets the status line. Found and fixed on the way:
  text drops leading spaces ("tapand"), and **B-102** (S4: the reader lost
  an indented line's leading spaces; pre-existing). `MemexSeeder.plant_note!/1`
  added for the note case.
- found: B-102 (S4), B-103 (S4: search matches `memex://` markup, not the
  title the pane shows; open).   fixed: B-102.   feature: B-075 piece 2 done.
- tests: unit **271/271** · compile **14** boundary, 0 other · spex 69 red
  first on the old pane ("the link should draw as \"Old idea\""), its note
  scenario red with the expected text altered, then green; 06, 07, 29,
  33, 40, 63, 64, 68 green. B-102's scenario (two links' press-area
  bounds, as `text_with_positions` reports x=0 for all text) red on the
  old wrapper (x=28.0 both), then green.
- by hand (`:77`): a link wrapping over two lines (both pieces open the
  tap), a hidden target opened under Top priority, gone link inert, note
  link → status line, emoji and an indented line around links. No log
  errors.
- checkpoints: `49b1d7f`, `a3cde40`; final = `refs/qa/latest`.
- next: QA turn: B-103, then C-12 / C-08 leftovers, then C-09's; feature
  turn after: Q-025's picker if answered, else B-075 piece 3 (`[[` picker).

## Shift 20261014-030001 (46): B-103 (search reads links), C-12 / C-08 / C-09 leftovers
- kind: qa (the last shift was feature).
- did: **B-103.** The bar's search is `QueryLang.matches_text?`, not
  `Query.search/2` (no caller in `lib/`). New `Core.Links.display_text/2`;
  `QueryLang.apply/4` builds a uuid → title map from `all` when the query
  has free text, and the haystack is the description as the pane draws it
  (a live TODO's current title, a deleted one's stored text, another
  tidbit's title from the TODO's `links`), never `(memex://uuid)`.
  Then by hand: C-12 (`x` with a search's only match, from the list and
  from the pane; empty-list keys; the complete confirm over the editor:
  Complete all by mouse over the description, scrim click, reopen, Ctrl+S
  keeps done; the three-button delete confirm at 800×500), C-08 (High
  priority hiding the TODO being edited), C-09 (wheel under Help; thumb
  drag under New TODO), C-07 hostile queries, and a renamed link target
  found by its new title.
- found: nothing new (B-061 seen again; a list checkbox click while editing
  blurs the title: conventional).   fixed: B-103.
- tests: unit **272/272** (one B-037 flake on a run, green on rerun) ·
  compile **14** boundary, 0 other · B-103 unit red ("memex" matched) then
  green · spex 69's new scenario red on the old haystack ("\"memex\" found
  the source through its link markup"), then 69, 04, 28 green; 49, 51,
  59, 61 green.
- by hand (`:77`): `memex` 0/9, `leaking` → the tap + Old idea, `faucet`
  (stale stored text) 0/9, a uuid piece 0/9; no log errors anywhere.
- checkpoints: `3b1c288`; final = `refs/qa/latest`.
- next: feature turn: Q-025's picker if answered, else B-075 piece 3 (`[[`
  picker); QA turn after: B-061, then C-12 / C-13 / C-09 leftovers.

## Shift 20261014-032001 (47): B-075 piece 3 (TextField check + core), piece 4 core
- kind: feature (the last shift was qa).
- did: Q-025 unanswered, so B-075 piece 3. **The TextField check U-007
  asked for, on `:77`:** the description editor (direct mode) reports its
  caret through its documented fetch (`{1, 37}` after ` see [[leak` typed
  with real keys); `put(text)` sets the text but always puts the caret at
  the end; `{:set_cursor, _}` is ignored in direct mode. Wrote the contrib
  patch `qa/patches/B-075-set-cursor.diff` (one `process_action` clause),
  tried it by loading the patched reducer into the QA app's memory only
  (lands, clamps, a real keystroke types at the new caret); asked as
  **Q-026**. Built the placement-free core: `Core.Links.open_query/2`,
  `candidates/4`, `complete/4`. Then piece 4's core: checked by hand that
  the store refreshes a target's `backlinks` when a source's description
  gains or loses a link (no store change needed), and added
  `Links.linked_from/2`. Moved Q-021..Q-025 from under *Resolved* back
  into *Open*.
- found: no app bugs. My first probe used `GenServer.cast` for a put and
  crashed the QA editor (the probe, not the app; noted in STATE.md).
- tests: unit **285/285** (+13 in `links_test.exs`, each seen red:
  undefined functions) · compile **14** boundary, 0 other · no UI change,
  so no spex run.
- checkpoints: `205f660` (piece 3 core + patch), `6527563` (piece 4
  core); final = `refs/qa/latest`.
- next: QA turn: B-061, then C-12 / C-13 / C-09 leftovers; feature turn
  after: Q-025 / Q-026 if answered, else B-075 piece 4's pane half.

## Shift 20261014-033001 (48): B-061 triage, B-103, B-104 (Q-019), B-072 marker half (Q-020)
- kind: qa (the last shift was feature).
- did: **B-061** triaged as a product call → **Q-027** (recommended: keep
  the cursor on the open TODO while the pane is open). C-09 empty states:
  every Filter preset goes through the bar, so an emptied preset reads
  `No TODOs match "status:done"`; "Nothing in this filter" is reachable
  only from the boot default. While there, found the Filter box naming a
  filter that isn't applied (**B-103**, S3) and fixed it with spex 03.
  Then drove all 14 presets (C-08's last open checkbox): High priority
  still listed done/cancelled because **Q-019's answer was never applied**
  (**B-104**, S3, fixed). Audited every answered question for a `→` line:
  Q-020 was also answered and unapplied, so applied its `todo` half
  (**B-072**: a typed marker is dropped in the dialog and the editor);
  its date half: the editor hides a typed day (asked as **Q-028**) and a
  Q-010 spex pin, next QA turn.
- found: B-103 (S3, fixed), B-104 (S3, fixed); B-072 updated (open).
- tests: unit **286/286** (+1 in `query_test.exs`, seen red; tag_editor
  test extended) · compile **14** boundary, 0 other · spex 03 (two new
  scenarios / steps, each seen red), 04, 26, 28, 30, 59, 68, 63, 69, 27
  (new scenario, seen red) green · full run: **65/65** (751s, spex-20261014-034416.log).
- checkpoints: `c02f3eb` (B-103), `7add4d2` (B-104), `0e8162f` (B-072);
  final = `refs/qa/latest`.
- next: feature turn: Q-025 / Q-026 if answered, else B-075 piece 4's
  pane half; QA turn after: B-072's date half, then C-12 / C-13 / C-09
  leftovers.

## Shift 20261014-040001 (49): B-075 piece 4, "Linked from" in the details pane
- kind: feature (the last shift was qa).
- did: no INBOX items open; Q-025..Q-028 unanswered, so the feature was
  B-075 piece 4's pane half. Spex **70** first (seen red: "no \"Linked
  from\" line", setup green), then `todo_details_pane.ex`: when
  `Links.linked_from/2` is non-empty and the description box has two or
  more lines, its foot reads "Linked from A, B, + N more"; each name is
  the source's current title (shortened to a third of the line) as a
  link with a `{:linked_from, uuid}` rect shape, and a press opens it as a
  subtask row does, filter or not. By hand: six sources, a 30-line
  description, 800×500 (hidden with the one-line box, like Subtasks), a
  300-char title (shortened, press opens it), emoji/RTL (tofu, B-027).
- also: audited every answered question for a `→` line. Q-014 and Q-015
  were built (B-076) but unrecorded there: lines added. Q-015's last half,
  a hint on the subtask field, was never applied: applied ("+ add a
  subtask…", the contrib `placeholder:`), with a new spex 29 scenario
  (seen red: "the empty subtask field has no hint").
- found: nothing new. Limits recorded in B-075 (one-line box, "+ N more"
  inert, no keyboard route).
- tests: unit **286/286** · compile **14** boundary, 0 other · spex 06,
  07, 29, 33, 40, 63, 64, 68, 69, 70 **13/13**, spex 29 again after the
  hint · full run **66/66** (757s, spex-20261014-040719.log; before the
  hint).
- checkpoints: `ca2d1a0` (piece 4), `3457f95` (hint); final =
  `refs/qa/latest`.
- next: QA turn: B-072's date half, then C-12 / C-13 / C-09 leftovers;
  feature turn after: Q-025 / Q-026 if answered, else QA.

## Shift 20261014-043001 (50): B-072's Q-010 pin, C-12 leftovers
- kind: qa (the last shift was feature).
- did: no INBOX items open; Q-025..Q-028 unanswered. **B-072 date half:**
  spex **71** creates a TODO by keyboard with two typed days, sets Due on
  one in the details pane (tagged once), changes it (the typed day goes,
  as Q-010 accepted; the other stays) and Clears it; every step waits on
  the stored `due_date`. Green first time: a pin. B-072 now waits only on
  Q-028. **C-12 leftovers:** the delete confirm at 800×500 (two- and
  three-button, list and pane; Keep/Delete/Just this one by mouse, Esc, a
  scrim click over the pane's Delete) all fine; the complete confirm over
  the editor: a scrim click over the description cancels and the next key
  lands in the title.
- found + fixed: **B-105** (S4): a long status message ran off the left
  edge and overprinted the count (`status_bar.ex` `fit/3` shortens the
  right-hand text to the room the count leaves; spex 72, seen red).
  **B-106** (S2): Tab under a confirm over the editor walked the fields
  behind it, and the confirm's Esc then cancelled the edit, draft lost
  (`todo_details_pane.ex` Tab clause ignores Tab while `view.dialog` is
  set; spex 68 "Tab, then Esc", seen red).
- noted: shift 48 reused B-103/B-104 for different bugs (STATE says so);
  next ID B-107.
- tests: unit **286/286** · compile **14** boundary, 0 other · spex 71
  1/1; 01, 03, 12, 26, 33, 59, 61, 65, 66, 67, 71, 72 **12/12**; 07, 37,
  39, 42, 58, 67, 68 **9/9**. No full run (next at 54).
- checkpoints: `f17d4d6` (B-105 + spex 71), `9c2a5d4` (B-106), `d3689b2` (end); final =
  `refs/qa/latest`.
- next: feature turn: Q-025 / Q-026 if answered, else QA (C-13 pass 2,
  C-09 scrollbar). C-12's view-mode Tab checked: nothing leaks.

## Shift 20261014-045001 (51): C-13 pass 2 (subtasks)
- kind: qa (a feature turn, but Q-025/Q-026 are unanswered, so taken as QA).
- did: C-13 pass 2, all through the UI on a three-level tree: a subtask
  row with open children asks and Complete all cascades; reopening a
  child, or the top parent after Complete all, leaves children done; a
  child ticked with the parent's pane closed shows in the parent's count;
  52-53 children (pill, page-2 ticks hold, add jumps to the last page);
  delete with a cancelled child, Just this one, then `qa restart` (no
  re-attach); two-line paste joins with a space; a 320-char title elides;
  800×500 hides the section, 1100×720 fits.
- found + fixed: **B-107** (S3): the wheel over a long Subtasks list did
  nothing, so 53 children took 13 clicks (a clear `:cursor_scroll`-only
  rect under the rows; `-round(dy)` rows a notch; inert under a list or a
  confirm; spex 50 new step, seen red). **B-108** (S4): the pager read
  "+ 44 more    4 earlier" (now back, then forward; spex 50's pager
  geometry moved first, seen red).
- asked: **Q-029**: a cancelled child stays in "0 of 3 done", so the pill
  never fills, while the complete confirm treats cancelled as finished;
  the delete confirm's "It has 4 subtasks" counts descendants beside it.
- tests: unit **286/286** (twice) · compile **14** boundary, 0 other ·
  spex 50 red then green (both fixes); 06, 25, 29, 50, 63, 66, 67 **7/7**;
  06, 29, 63 **3/3** after B-108. No full run (next at 54).
- checkpoints: `d24e608` (B-107), `d0e4bf9` (B-108), `10077ef` (end);
  final = `refs/qa/latest`.
- next: feature turn: Q-025 / Q-026 if answered (or Q-029 as QA), else QA
  (C-09 scrollbar at 800×500, then pass-2 angles over C-01, C-04-C-06).

## Shift 20261014-051001 (52): C-09 pass 2, keyboard-only core loop, C-02 paste
- kind: qa (a feature turn, but Q-025/Q-026/Q-029 are unanswered, so taken
  as QA).
- did: C-09 pass 2 (800×500 and 1000×1000 with the pane open, 309 rows,
  thumb drag to the end, clicks and `k` after it). The core loop keyboard
  only (create with hostile text, edit, status, complete, restart, search,
  delete). C-02 started: a two-line paste into the search bar and the
  dialog's Tags field.
- found + fixed: **B-109** (S4): Shift+wheel turbo scroll (PR-VIEW-11,
  "Met") was dead code; the list pane now watches Shift itself (spex 02
  new scenario, seen red). **B-112** (S3): a newline pasted into the
  search bar was kept (overprinted bar and empty state, status line off
  the window); `Validate.one_line/1` in the store's search commit (spex 56
  new scenario, seen red; unit).
- found: **B-110** (S4, upstream: Ctrl+Home/End do nothing in the
  description; patch in the entry), **B-111** (S4, upstream: no keyboard
  route to Due/Planned; the picker has no keys; Q-007's ruling),
  **B-113** (S3: a newline pasted into the Tags field is stored in the
  label).
- fixed late: **B-113** (S3): a newline pasted into a label is now a
  space (`TagEditor.add/2` uses `Validate.title/1`; spex 56 new scenario,
  seen red with the fix reverted; unit).
- tests: unit **288/288** · compile **14** boundary, 0 other · full spex
  **68/68** (spex-20261014-052640.log, 814s, before B-113) · spex 02, 11,
  25 3/3 (B-109); 56, 04, 28, 60 4/4 (B-112); 56 + 27 2/2 (B-113).
- checkpoints: `cb71198` (B-109), `519ad4f` (B-112), `6655da9` (end, with
  B-113); final = `refs/qa/latest`.
- next: feature turn: Q-025 / Q-026 if answered (or Q-029 as QA), else
  QA: the rest of C-02 (B-113 by hand, subtask-field paste, Ctrl+X/A/C).

## Shift 20261014-055001 (53): C-02 cut and paste in the core fields
- kind: qa (a feature turn, but Q-025/Q-026/Q-029 are unanswered, so taken
  as QA).
- did: C-02 continued: a two-line paste into the subtask field (stored as
  one line; the field overprints until Enter, B-071's upstream half) and
  into the details editor's Tags field (one chip, B-113 holds); Ctrl+A +
  Ctrl+X in the search bar, the dialog's title and description, and the
  editor's description.
- found + fixed: **B-114** (S2): Ctrl+X emptied the field but no draft
  heard of it (contrib sends only `{:clipboard_cut, id, cut}`), so an
  emptied title still created the old TODO and a cut search kept
  filtering; the three hosts now read the field's text after a cut
  (`Widgets.FieldText.of/2`). Spex 73 (new, three scenarios), seen red.
  **B-115** (S3): a mouse Create refused for a blank title left no field
  with the keyboard, so the next typing was lost; the title now takes it,
  after the blurred field's `focus_lost`. Spex 05 extended, seen red.
- tests: unit **288/288** (app down) · compile **14** boundary, 0 other ·
  spex 73 red then green; 73, 56, 07, 04 4/4; 05 red then green; 05, 73,
  27, 33, 36, 61, 56 7/7 · full spex **69/69** (spex-20261014-060316.log, 827s, after both fixes).
- checkpoints: `09a1087` (B-114 + B-115), `02200b1` (end); final = `refs/qa/latest`.
- next: feature turn: Q-025 / Q-026 if answered (or Q-029 as QA), else
  QA: the editor's blank-title Save by mouse (B-115's question there),
  then the rest of C-02.

## Shift 20261014-062001 (54): C-02, the editor's refusal by mouse
- kind: qa (a feature turn, but Q-025/Q-026/Q-029 are unanswered, so taken
  as QA).
- did: C-02 continued: the details editor's blank-title Save by mouse
  (STATE's question from B-115), refused from the title, the description,
  the Tags field and with no field focused; Ctrl+V reach in the editor
  title (pastes there only).
- found + fixed: **B-116** (S3): a refused mouse Save left no field with
  the keyboard (typing and Ctrl+S lost); `save/2` now marks the refusal
  and the blurred field's `focus_lost` (or a 150 ms fallback when no field
  had focus) hands the title the keyboard. Spex 38 extended, seen red.
- found + fixed: **B-117** (S3): once in 5, `e` right after `qa reset`
  opened the editor with no field focused: the root's `:focus` could beat
  the pane's queued `:render_now`. Reproduced every time by suspending the
  pane (`find_point` gives its pid); the pane now focuses the title itself
  after the build. No spex (can't be held black-box); spex 33, 37, 07, 38,
  58, 73 6/6.
- tests: unit **288/288** twice (app down; the first run hit B-037's
  `TodoStoreTest` flake, 25 setup failures, green on rerun) · compile
  **14** boundary, 0 other · spex 38 red then green; 07, 33, 58, 73, 38
  5/5. No full run (next at shift 58).
- checkpoints: `bf921be` (B-116), `b16a637` (B-117); end = `refs/qa/latest`.
- next: feature turn: Q-025 / Q-026 if answered (or Q-029 as QA), else
  QA: the rest of C-02.

## Shift 20261014-064001 (55): C-02 finished: selection, paste reach, the clipboard's failure path
- kind: qa (a feature turn, but Q-025/Q-026/Q-029 are unanswered, so taken
  as QA).
- did: C-02's remaining items: Ctrl+V in the New TODO dialog opened over
  the details editor (lands in the dialog only; the editor keeps its draft
  and the keyboard after Create), Shift+arrows, typing over a selection,
  double-click and drag, Ctrl+A/C in the search bar and both Tags fields,
  Home/End, unicode, leading and trailing whitespace, a 320-character
  title, and the copy/cut/paste failure path. C-02 is now `explored`.
- found: **B-118** (S3, upstream): no double-click or drag selection in
  any field (`:direct` mode has neither; patch proposed). **B-120** (S4,
  upstream): a blurred field keeps drawing its selection, even over the
  placeholder after Ctrl+A then × (patch proposed).
- found + fixed: **B-119** (S3): a refused copy, cut or paste did nothing
  and said nothing (every host swallowed `{:clipboard_error, …}`); the
  dialog and details pane pass it up and the root scene shows an error
  status line. Spex 74 (new), seen red, then green.
- tests: unit **288/288** (app down) · compile **14** boundary, 0 other ·
  spex 04, 05, 07, 38, 56, 73, 74 7/7 · full spex **70/70** (spex-20261014-065121.log, 839s, after B-119).
- checkpoints: `db32784` (B-119), `ba1da46` (end); final = `refs/qa/latest`.
- next: feature turn: Q-025 / Q-026 if answered (or Q-029 as QA), else
  QA: pass-2 angles on the core (hostile input, time boundaries, scale).

## Shift 20261014-071001 (56): pass 2 on the core: hostile titles, the zone switch, the pickers' today
- kind: qa (a feature turn, but Q-025/Q-026/Q-029 are unanswered, so taken
  as QA).
- did: P2-06 on the core: a 300-character unbroken title typed into the
  dialog and followed through the list row, status line, details heading,
  similar-titles list and both confirms (pane button and the list's Delete
  key); a CJK + emoji + Hebrew title in the same places; the query
  language with hostile tokens (huge counts, impossible dates, negative
  days, stray quotes: no crash). P2-07: the Settings zone switched to
  America/Denver with a TODO due today (row, tiles, history all re-dated
  at once), and back; month end by picker and search bar (Oct 31 vs Nov 1
  in `date:this_month`, `due:<18d`/`<17d`, the Sunday week start): all
  right; year end (Dec 31 vs Jan 1 by picker; `due:<2027-01-01`,
  `<79d` / `<80d`): right. A 300-char subtask title in the Subtasks row,
  the list's ↳ badge and a grandchild's "↳ parent ×" line: all shortened
  with "…".
- asked: **Q-030** (no sort orders by due date; recommended "Due date
  (soonest first)").
- found + fixed: **B-121** (S4): the delete and complete confirms cut a
  long title at a fixed 52 characters with no "…"; both now shorten to the
  panel with `FontMetrics.shorten`. Spex 75 (new), seen red for the right
  reason in each half (the complete half by reverting only its file).
- refiled by mistake: **B-122**, the contrib DatePicker's UTC "today"
  (before 08:00 AWST it highlights yesterday), which is **B-096** (Q-024).
  Marked a duplicate; what it adds is a ready two-half diff
  (`qa/patches/B-122-contrib-today.diff`: contrib `today:` as a Date or a
  0-arity function, app passes `&Clock.today/0`), compiled in the QA node
  but not proven on screen (the live pickers outlive a hot load).
- tests: unit **288/288** (app down) · compile **14** boundary, 0 other ·
  spex 75, 09, 42, 66, 67 5/5. No full run (next at shift 60).
- checkpoints: `69eaba1` (B-121), `bf1058b` (end); final = `refs/qa/latest`.
- next: feature turn: Q-025 / Q-026 if answered (or Q-029 as QA), else
  QA: the rest of P2-06 / P2-07 on the core (CHARTERS lists it).

## Shift 20261014-073001 (57): pass 2 on the core: rapid input finds a lost editor draft
- kind: qa (a feature turn, but Q-025/Q-026/Q-029 are still unanswered, so
  taken as QA).
- did: P2-06 rapid mixed input on the core, each a no-gap `qa eval` burst:
  `n` + typing; Enter (create) + `n` + typing; row click + `e` + typing;
  Ctrl+S + `e` + type + Ctrl+S; Space Space; Delete + Enter; `n` + type +
  Esc + `n`; `/` + type + Down + Enter; three subtasks with Enter between;
  a keyboard-only j/Enter/e/Ctrl+S/Esc/j/Enter/Space loop. All right, no
  log errors. A click on the subtask field + a key within 30 ms loses the
  key (100 ms doesn't): not human-reachable, not filed. Also P2-06's
  300-char title in "Linked from" (capped at a third of the line, by
  design) and on the kanban card; subtask-field Ctrl+C/X, multi-line
  paste, whitespace-only Enter; Ctrl+V with the Status list open. P2-07:
  Settings → Pacific/Auckland (same day at this hour): consistent.
- found: **B-123** (S2, core): opening another TODO by a list row or a
  board card while editing silently drops the unsaved title, description
  and tags (Kanban, New TODO + Esc and the menus keep them). Root cause:
  `ViewStore.open_details/1` clears `editing?` and the pane re-seeds its
  draft from the new TODO. Asked as **Q-031** (park as Q-006 does /
  refuse the switch / save on switch; recommended park).
- prepared, not applied: `qa/patches/B-123-park-draft.diff` (pane only)
  and `qa/patches/76_editor_draft_parking_spex.exs`. With the patch the
  spex went green (3 of 4 runs; the red one was a reseed race in its own
  setup, fixed); without it red at the "Unsaved edit" step. Tried by hand
  on `:77`; the tree was then restored exactly (`cmp` against the copy).
- tests: unit **288/288** (app down) · compile **14** boundary, 0 other ·
  spex 76 (out of tree) as above. No full run (next at shift 60).
- checkpoints: `a5919d8` (records), then the final one = `refs/qa/latest` (adds the board-route check to B-123).
- next: Q-031 if answered (apply the patch + spex); else the feature turn
  (Q-025/Q-026/Q-029/Q-030 if answered) or the rest of pass 2.

## Shift 20261014-075001 (58): pass 2 on the core: spex honesty (P2-08)
- kind: qa (a feature turn, but Q-025/Q-026/Q-029/Q-030/Q-031 are still
  unanswered, so taken as QA).
- did: P2-08 on the core. Replayed spex 04, 05, 06, 07, 09, 21 and 23 by
  hand on `:77` with real keys and clicks (edit " (revised)" + Save, edit +
  Cancel; create, blank Create, Esc-parked draft restored by `n`; `/`
  cobalt, ×, zzzznothing, Esc twice; New TODO button capture; j Enter Esc
  x; the pane's Due picker). The app did all of it right; no log errors.
  Then read every core spex step for evidence that could not fail.
- found: **B-124** (S4, fixed): spex 05's "says why" asserted "Title" (the
  field's label, on screen before the press) and spex 23's "the pane shows
  the date" asserted "Due" (the tile's label, drawn with no date); both
  proven with a before/after `text_visible?` probe. Spex 08's "pane is
  showing that TODO" was text only. Now: "Title is required", the picker's
  own "%b %d, %Y" label, and the view's open uuid.
- also: `Probes.send_text` sends codepoints with no key press and
  `Probes.send_keys("n")` a press with no codepoint, so neither is a real
  keystroke. Spex 03-07, 09, 11, 21, 23, 27, 28, 29, 31, 35, 36 now type
  and press letter shortcuts through `Keyboard.type` (`(` `)` added).
  Left: 33's openers, 51, 60 (core), seven peripheral spex.
- not bugs: the yellow boxes on `(`/`)` in the title field are contrib's
  matching-brace highlight; the picker's green "today" on the 13th before
  08:00 is B-096.
- tests: unit **288/288** · compile **14** boundary, 0 other · spex 8/8 +
  7/7 + 1/1 on the touched files · full run **71/71** (854 s).
- checkpoints: `e4a0a6d` (B-124 first batch), `89911c0` (end) = `refs/qa/latest`.
- next: Q-031 if answered; else the feature turn (Q-025/Q-026/Q-029/Q-030),
  else finish P2-08 (spex 33/51/60, then mouse-side honesty).

## Shift 20261014-082001 (59): P2-08 spex honesty, keys and mouse; B-125
- kind: qa (a feature turn, but Q-025/Q-026/Q-029/Q-030/Q-031 are still
  unanswered, so taken as QA).
- did: the rest of P2-08's keyboard half. Spex 09, 26, 33, 34, 49, 51, 52,
  60, 69, 71 and 72 opened dialogs, the search and the editor (and pressed
  space/`j`) with `Probes.send_keys`, which sends no codepoint; now
  `Keyboard.type` / `chord`. All 11 green, so no leak was hiding (a real
  `n` or `/` did not type itself into the field it opened). Only
  peripheral 10 and 24 are left. Mouse half: `click_element` presses the
  centre of an id's screen bounds; for the core buttons the spex use, that
  point is on the drawn control, and presses 2px inside Create/Cancel's
  drawn corners work.
- found: **B-125** (S4, fixed): a press on blank New TODO dialog or details
  editor space blurred the field (contrib TextField blurs on any outside
  press) and nothing gave the keyboard back, so typed text vanished until
  Tab. Now a press no field took returns the keyboard to the title or
  description it blurred (deferred 120 ms so a press on another field,
  which reaches the same background, is told apart by its `focus_gained`).
  The tag field still closes its suggestions on an outside press. Spex 77,
  red before, green after; replayed by hand.
- tests: unit **288/288** · compile **14** boundary, 0 other · spex 11/11
  (keystroke conversions) · 77 + 05, 07, 33, 37, 38, 61, 68 **10/10** ·
  full run **72/72** (864 s)
- checkpoints: shift-59 keystroke batch, `a455605` (B-125), then the final
  one = `refs/qa/latest`.
- next: Q-031 if answered; else the feature turn (Q-025/Q-026/Q-029/Q-030),
  else P2-08's mouse side on the pane's buttons, confirms and subtask rows.

## Shift 20261014-085001 (60): P2-08 mouse side, P2-06 held keys
- kind: qa (a feature turn, but Q-025/Q-026/Q-029/Q-030/Q-031 are still
  unanswered, so taken as QA).
- did: P2-08's mouse side. Pressed 2px inside opposite drawn corners of
  the pane's Complete/Edit/Delete, the editor's Cancel/Save, both forms of
  the delete confirm, the complete confirm's three buttons, subtask check
  boxes and title strips, list checkboxes and the TODO menu's rows; each
  checked in the store. All honest (the menu's hit area is its drawn
  highlight; a checkbox's very corner pixel is outside its rounded rect,
  as drawn). P2-06: held keys (press, repeats, release) in the dialog
  title/description/tags, search, editor title and subtask field all
  repeat correctly; a held Enter in the subtask field adds one subtask.
  Mixed Hebrew/Latin moves the caret in logical order (glyphs are tofu,
  B-027). Also: a tag typed without Enter survives a mouse Create or Save;
  a create the search hides says so; today's writes survive `qa restart`.
  Spex 34 gained "holding Backspace in a text field deletes once per
  repeat" (red with one repeat fewer: "Held backspacez"). Then **B-074**
  (S4) again: refreshed its patch (`-p0`; the spex now plants its fixture
  through a test helper, not `TodoStore`). The fix works by hand and with
  the spex's own `Probes` calls replayed, but the spex scenario still
  failed twice ("no band label was added: []"), so it is reverted
  (files byte-identical to the shift-60 checkpoint) and marked `blocked`
  with the next debugging step in its entry.
  Last: P2-03 started; S1 triage (six rows) and S6 (complete, reopen,
  delete, cancelled delete) work by mouse alone.
- found: nothing new.
- tests: unit **288/288** · compile **14** boundary, 0 other · spex 34
  green (and red on the mutation); spex 58 with the B-074 patch 0/1
  (twice), reverted.
- checkpoints: shift-60 spex 34; `7766b1b`; then the final one =
  `refs/qa/latest`.
- next: Q-031 if answered; else the feature turn; else P2-03 mouse only /
  P2-01 persistence on the core.

## Shift 20261014-091001 (61): P2-03 mouse only (S2, S3, S5), P2-01 persistence
- kind: qa (a feature turn, but Q-025/Q-026/Q-029/Q-030/Q-031 are still
  unanswered, so taken as QA).
- did: P2-03 finished on the core. S2 by mouse on 309 TODOs (Filter
  Active, Sort Title Z-A, wheel deep, click a row, New TODO, Create): all
  view state kept, the new row sorted into place. S5 by mouse (search a
  description word, open, Edit, Save, ×) and S3 by mouse (pickers, then
  This week / Next 30 days / Overdue) all right. P2-01: nine mutation
  kinds by mouse, each surviving `qa restart` (store table identical);
  then a second client writing while the app is open.
- found: **B-126** (S3) "Similar TODOs" left out the near-duplicate when
  the last word is new ("Bulk row 156a" listed 001-005); **B-127** (S2)
  the editor's Save undid another client's description and labels written
  while it was open. Notes on B-079 (popup covers the match after a
  clicked value) and B-061 (a third route to two highlights).
- fixed: B-126 (`Core.Similar`: the left-out last word breaks ties by
  shared start; unit + spex 61 scenario, red then green). B-127
  (`todo_details_pane.ex` Save sends only changed fields; labels merge via
  new `Core.Tags.merge_edit/3`; `MemexSeeder.write_as_another_client!/3`;
  unit + spex 78, red then green).
- tests: unit **290/290** · compile **14** boundary, 0 other · spex 61 +
  05 **2/2**; 78 + 07, 37, 38, 58, 64 **6/6**; 78 + 07 + 33 **3/3**. No
  full run (next due shift 64).
- checkpoints: `ff7dba2` (B-126), `eff7a3f` (B-127), then the final one =
  `refs/qa/latest`.
- next: Q-031 if answered (the B-123 patch may need refreshing after
  B-127); else the feature turn; else P2-07 / P2-04 / P2-05 on the core.

## Shift 20261014-094001 (62): P2-04 cross-view consistency (core)
- kind: qa (a feature turn, but Q-025/Q-026/Q-029/Q-030/Q-031 are still
  unanswered, so taken as QA).
- did: P2-04 on the core writes, all by real gestures: due date via the
  pane picker (list, pane tiles, history, calendar dot and day panel, live);
  title via the editor in calendar mode; complete from the pane in calendar
  and board views; rename out of an active search; list-checkbox complete
  with the pane open; Done filter + Reopen (count 3 → 2); priority under
  Priority sort; subtask add / complete / delete (pill, "N of M done",
  count, cursor); tag add/remove under `tag:`; "+ TODO on this day".
  Then another client writing while the New TODO dialog and the search
  popup were open, and renaming a parent while its child was open.
- found: **B-128** (S3, peripheral: a narrow board card draws "Done" and
  "due 2026-10-20" over each other with the pane open); **B-129** (S4,
  peripheral: the calendar shows done TODOs like open ones); **B-130** (S3,
  "Similar TODOs" kept a renamed TODO's old title/status, even after more
  typing); **B-131** (S4, the search popup kept offering a tag no TODO has
  until the next keystroke).
- fixed: B-130 (`new_todo_dialog.ex` subscribes to the todos source after
  push_graph, recomputes the column on a snapshot while open, compares rows
  not uuids; `MemexSeeder.rename_as_another_client!/2`; spex 79, red then
  green). B-131 (`tools_bar.ex` also rerenders when the snapshot changes
  the popup's suggestions; spex 80, red then green; a 17-char burst during
  8 external writes landed whole).
- tests: unit **290/290** · compile **14** boundary, 0 other · spex 79 +
  61 + 05 + 59 **4/4**; 80 + 03, 04, 26, 33, 53, 60 **7/7**. No full run
  (next due shift 64).
- checkpoints: `0671d30` (B-130), `74ed02c` (B-131), then the final one =
  `refs/qa/latest`.
- next: Q-031 if answered; else the feature turn; else P2-05 scale on the
  core (time the B-130 recompute at 1000 TODOs), P2-04 leftovers.

## Shift 20261014-100001 (63): P2-05 scale on the core
- kind: qa (a feature turn, but Q-025/Q-026/Q-029/Q-030/Q-031 are still
  unanswered, so taken as QA).
- did: seeded 1000 TODOs (the store choked), then had another client write
  1000 TODOs straight into the memex, timed `fetch_all` (165 ms at 1009),
  `sync`, and typing a 12-character search at 1009 TODOs (lands whole).
  Bursts of × and typing in the search bar. The New TODO dialog at 309
  TODOs, and typing into it while another client wrote 200 more: intact.
- found: **B-132** (S3: every memex save casts a full store reload and
  nothing coalesced them; `qa bulk 1000` left 1655 `:refresh` casts queued
  and the store frozen for ~3 minutes). **B-133** (S4 latent, open: the
  search field and the store bounced a search back and forth forever after
  programmatic searches at 1009 TODOs; a no-gap burst of × then typing lost
  "Bu"). Root cause and fix in the entry; no human-speed route found, and a
  drafted spex was dropped because it would not have been red.
- fixed: B-132 (`todo_store.ex`: a refresh drops the refreshes already
  waiting, then reloads once). Unit test counts `fetch_all` calls by
  `:erlang.trace`: red 50, green 1. Hand replay: 1000 external writes
  settle in ~3 s, `sync` 1 ms.
- tests: unit **291/291** · compile **14** boundary, 0 other · full spex
  **69/70 + 5 invalid** (spex-20261014-100934.log, 818 s): 01–05 died in
  `setup_all` because this shift left 1009 TODOs in /tmp, and 51 was
  B-077's flake (4th sighting; focus was `:list`, so that suspect is out).
  01–05 + 51 rerun **6/6**.
- checkpoints: `7196a07` (B-132), `6631fc8`, then the final one =
  `refs/qa/latest`.
- next: Q-031 if answered; else the feature turn; else P2-05 leftovers
  (`qa reset` before any `qa spex`).

## Shift 20261014-103001 (64): P2-05 scale leftovers on the core
- kind: qa (a feature turn, but Q-025/Q-026/Q-029/Q-030/Q-031 are still
  unanswered and the INBOX has nothing new, so taken as QA).
- did: another client wrote 1000 TODOs (1009 total, queue 0 in ~25 s).
  Wheel-scrolled 45 rows and to the end; clicks on rows there opened
  exactly the row clicked. Boot at 1009: 3.6 s, no errors. The New TODO
  dialog at 1009: 20 keys landed whole (822 ms), Similar right. P2-05 is
  explored for the core (board drag at scale is peripheral).
- found: **B-134** (S3: a priority off the 1,2,3,5…89 ladder (flamelex's
  P144, another client's P4 or P0) showed on the card, but the details
  pane's Priority control was blank and its list marked nothing).
  Took **B-042** (S4 triage, core menubar) as the second unit.
- fixed: B-134 (`todo_details_pane.ex`: the TODO's own off-ladder value
  joins its list at its rank, so the control names it; re-picking the
  current value writes nothing, which also keeps a listed P0 from hitting
  the store's `>= 1` guard). Spex 81, red ("drawn 1 time") then green.
  B-042 (`tools_bar.ex`: each cursor row's `enabled?` is whether its
  command would do anything; IconMenu greys and ignores disabled rows; the
  menus rebuild when that set changes). Spex 82 (label pixels: 229 vs 230
  before, grey after; a click on Open opens nothing; `j` brings it back).
- tests: unit **291/291** · compile **14** boundary, 0 other · spex 81 +
  08 + 48 **3/3**; 82 + 32 + 68 **5/5** (scenarios); 03, 04, 12, 26, 81
  **5/5**; 05, 07, 09, 11, 42, 65 **6/6**; full spex **77/77**
  (spex-20261014-104431.log, 886 s).
- checkpoints: `dedec1b` (B-134), `08aac69` (B-042), then the final one =
  `refs/qa/latest`.
- next: Q-031 if answered; else the feature turn; else new core charters
  from the fragile spots (other clients' values, menu enabled state).

## Shift 20261014-110001 (65): C-02 pass 2, then C-07 leftovers
- kind: qa (a feature turn, but Q-025/Q-026/Q-029/Q-030/Q-031 are still
  unanswered and the INBOX has nothing new, so taken as QA).
- did: C-02 pass 2 on the core fields: subtask-field Ctrl+A/C/X/V (cut
  then Enter adds nothing; a partial Shift+Left cut adds the rest); held
  keys (`Keyboard.hold/2`: press + N repeats) in the subtask field, search
  bar, dialog title/description, editor title/description and both Tags
  fields all land N+1 times, and held Backspace never eats a chip; paste
  with a list open (dialog Priority, toolbar Sort, pane Status, menubar
  over the editor) closes the list and pastes nowhere. No bugs. Other
  clients: a DateTime due reads as the local day everywhere; memelex
  refuses unknown statuses and string priorities, so those can't arrive.
  Then C-07's untried items: `#hash` labels fine; a label with a `"`
  unsearchable.
- found: **B-135** (S4: `say "hi"` as a label could not be found, even by
  the popup's own suggestion; unquoting stripped every `"`). Took
  **B-079** (S4 triage, core search) as the first fix.
- fixed: B-079 (`query_lang.ex`: a suggestion equal to the fragment is
  dropped). Unit test + spex 28 step (a press where the echo row sat opens
  the first TODO): red ("selected = nil, search = \"due:<7d \"") then
  green. B-135 (`query_lang.ex`: unquote drops one wrapping quote each
  end; a value with `"` is wrapped). Unit test + spex 53 scenario (label
  made in the dialog, `tag:say`, popup click): red ("visible = []") then
  green.
- tests: unit **293/293** (one B-037 flake run, 267/293; reruns 3/3
  green) · compile **14** boundary, 0 other · spex 28, 04, 53, 80 **4/4**
  (B-079); 53, 28, 04, 80, 27 **5/5** (B-135).
- checkpoints: `6605ef9` (B-079), `9cb9c47` (B-135), then the final one =
  `refs/qa/latest`.
- next: Q-031 if answered; else the feature turn; else C-07's exact-date
  `due:2026-10-18` (probably a Q), free-text quotes mid-query.

## Shift 20261014-112001 (66): C-07 pass 2, the search popup and exact dates
- kind: qa (a feature turn, but Q-025/Q-026/Q-029/Q-030/Q-031 are still
  unanswered, no approved feature unit is free, and the INBOX has nothing
  new, so taken as QA).
- did: C-07 pass 2 on the search bar with real keys: quotes mid-query
  (`water "the pl` works), a partial value (`status:in` blanks, known),
  the popup after a typed space and after a picked value, exact dates.
- found: **B-136** (S3: every typed space reopened all 8 facets over the
  results; a press on the first result picked `tag:`). **B-137** (S4:
  `due:2026-10-19`, as the card prints it, was silent free text). The
  facets reopening after a *picked* value is designed (USER_STORIES
  2026-08-31) and hides the results too: **Q-032**. Unfiled S4: the
  status bar's "tab complete" when nothing is offered (noted in B-136).
- fixed: B-136 (`query_lang.ex`: `suggest/3` with `typed?:` offers
  nothing between terms; `tools_bar.ex`: a component-local `typed?` flag,
  cleared by a pick or a store-sent text). A first try added a GUI call
  site to `QueryLang` and raised the boundary count to 15; moved behind
  the existing `suggest` call (14). B-137 (`query_lang.ex`: a bare ISO day
  is `{:on, date}`). Both: unit tests and spex 28 scenarios, red for the
  right reason ("search = \"water tag:\""; "visible = []"), then green.
- tests: unit **295/295** (one B-037 flake run, 268/294; rerun green) ·
  compile **14** boundary, 0 other · spex 28, 04, 53, 60, 80 **5/5**
  (B-136); 28, 03, 04 **3/3** (B-137).
- checkpoints: `e5a0e1c` (B-136), `87ee7e9` (B-137), then the final one =
  `refs/qa/latest`.
- next: Q-031/Q-032 if answered; else the feature turn; else the "tab
  complete" hint, legacy week-planned TODOs in `planned:overdue`.

## Shift 20261014-114001 (67): C-05 pass 2, the details editor's tags
- kind: qa (a feature turn, but Q-025/Q-026/Q-029/Q-030/Q-031/Q-032 are
  still unanswered and the INBOX has nothing new, so taken as QA).
- did: C-05 pass 2: typing straight after `e` (no race: stored), the
  editor's Tags with repeats, case variants and Esc with the band open;
  the same in the New TODO dialog.
- found: **B-138** (S3: Enter on a label already chosen left it in the
  field, so the next label merged into it: "Workwork", "HomeGarden").
  **B-139** (S3: Esc with labels showing under Tags cancelled the whole
  edit, title draft and all; in the dialog it closed the dialog).
- fixed: B-138 (`tag_editor.ex`: a repeat gives `{:added, tags}` with
  nothing appended, so both hosts clear the field). B-139
  (`commands.ex`: the root leaves the editor's Esc alone, as it does the
  dialog's; `todo_details_pane.ex`: a raw-Esc clause closes the band if
  it shows labels, else cancels; under a confirm it does nothing; the
  fields' `escape_pressed` is halted; `new_todo_dialog.ex`: the band
  before the similar titles). Two keymap unit asserts updated. Both red
  first for the right reason, then green; spex 27's journey hit ExUnit's
  60 s limit, so its new scenarios are a separate `spex` block.
- tests: unit **295/295** · compile **14** boundary, 0 other · spex 58,
  27 **3/3**; 07, 31, 32, 68 green with the fix; 11, 38, 55, 60, 77 **5/5**
  (the Esc routes). Full run not done: due first next shift.
- checkpoints: `f596348` (B-138), `991469a` (B-139 and the shift) = `refs/qa/latest`.
- next: the full spex run (the root's Esc changed); Q-031/Q-032 if
  answered; C-05 pass 2 leftovers (long labels, short window, reopening
  the band after its Esc).

## Shift 20261014-121001 (68): the due full spex run; B-140, B-141
- kind: qa (shift 67 was qa too, but the full run was due first, and no
  approved feature unit is free: Q-025/26/29/30/31/32 unanswered).
- did: the full spex suite after B-139 moved Esc in the editor from the
  root to the pane: **76 passed, 2 invalid** (02, 03 in `setup_all`), no
  Esc regressions. Then C-05 pass 2's leftover from B-139.
- found: **B-140** (S3: in the details editor, after Esc closed the label
  band, typing never reopened it; Down found nothing and Enter stored the
  half-typed "spe" as a new label; the dialog already reopens it).
  **B-141** (S4 infra: `MemexSeeder`'s `TodoStore.sync` used the 5 s
  default, so 120 queued bulk creates under load failed 02's
  `setup_all`, and 03's reset behind them).
- fixed: B-140 (`todo_details_pane.ex`: the tag `text_changed` also opens
  the band when the text really changed and the field has the keyboard;
  the tag field's `focus_lost`/`focus_gained` keep `blurred_field`).
  B-141 (`memex_seeder.ex`: a 60 s `settle/0` at the three waits). Spex
  58 gained a third scenario, red first (`labels: ["spe"]`).
- tests: unit **295/295** · compile **14** boundary, 0 other · full run
  76 + 2 invalid · 58 (red, then green), 02, 03 **3/3** after B-141 ·
  58, 27, 77, 39 **5/5** with B-140.
- checkpoints: `65be787` (fixes), `007b130` (docs) = `refs/qa/latest`.
- also: long labels in the editor's chip row checked by hand: fine
  (shortened with "…", wrapped, band below).
- next: the feature turn (Q-031/Q-032 if answered); else C-05 pass 2
  (short window, the band's wheel); then C-04 pass 2.

## Shift 20261014-124001 (69): C-05 pass 2 at 800×500; B-142, B-143, B-144
- kind: qa (shift 68 was qa, but no approved feature unit is free:
  Q-025/26/29/30/31/32 unanswered).
- did: C-05 pass 2, the details editor's Tags in a short window, then the
  focus after a mouse pick in the band (editor and dialog).
- found + fixed: **B-142** (S3: at 800×500 the description stops at
  80px, so the label band ran under the hint and Cancel/Save, which were
  drawn over it; a press on a label's lower edge pressed Cancel, losing
  the typed title, or Save without the label. `editor/2` now draws the
  band after the buttons; `TagEditor.draw_band` gives its rect a press
  (`:tag_band`) and skips rows wholly outside the band; spex 83).
  **B-143** (S3: after a band pick by mouse the Tags field had blurred and
  nothing had the keyboard: typing, Down and Ctrl+S did nothing. A delayed
  `:keep_tag_typing` refocus, as B-125 does for the other fields; spex 58
  scenario 5). **B-144** (the same in the New TODO dialog; spex 27).
- tests: compile **14** boundary, 0 other · unit **295/295** (app down;
  15 and 19 failures when run right after `qa spex`, 295 on rerun) · 83
  red then green · 58, 27 red then green · 27, 58, 83, 77, 44, 05, 61
  green after the fixes; 71, 54 green (spot check of the widget change).
  Full run **not** done (due: shared widget).
- checkpoints: `b3d6d08` (B-142), `6b9457b` (B-143), `dfd2343` (B-144),
  then the docs (`1e39412`).
- unfiled (S4): after the band's Esc, Down or a click on the
  still-focused Tags field doesn't reopen it; only typing does.
- next: the full spex run; then Q-031/Q-032 if answered; else C-05/C-04
  pass 2 leftovers.

## Shift 20261014-131001 (70): full spex run; C-05 pass 2 leftovers; B-145, B-146
- kind: qa (shift 69 was qa, but no approved feature unit is free:
  Q-025/26/29/30/31/32 unanswered; the full run was due first).
- did: the full spex run due for shift 69's `TagEditor` change; then the
  C-05 pass-2 leftover shift 69 noted (the Tags band after its Esc), in
  the editor and the dialog.
- found + fixed: **B-145** (S4: after the band's Esc, Down walked a band
  with no labels, so Enter stored the half-typed text; a click in the
  focused editor field didn't bring it back either. Down now opens the
  hidden band on the typed text; the editor's `text_changed` opens it
  whenever the field has the keyboard, as the dialog's does; spex 58 two
  scenarios, 27 one). **B-146** (S3: re-entering a Tags field still
  holding text, by click or Tab, offered the whole vocabulary from its
  first label; focus now opens the band on `tag_text`; spex 58).
- tests: full spex **79/79** (941 s, shift 69's tree) · compile **14**
  boundary, 0 other · unit **295/295** · red: 58 `["spe"]`, 27 `["urg"]`
  · B-146's scenario red alone (its hunk reverted: `["Dup"]`) · green:
  58, 27 (2 spex), 77, 39 **5/5**, 58 again · hand replay of both, no
  log errors.
- lesson: a spex scenario must use a label its own spex creates (the
  first draft's "urgent" came from another spex in the file).
- checkpoints: `e768a7b` (B-145 + B-146), then the docs.
- next: feature turn if Q-031/Q-032 answered; else finish C-05 pass 2
  (B-146's Tab route and dialog by hand), then C-04 pass 2.

## Shift 20261014-134001 (71): C-04 pass 2; B-147, B-148
- kind: qa (shift 70 was qa, but no approved feature unit is free:
  Q-025/26/29/30/31/32 unanswered).
- did: C-04 (New TODO dialog) pass 2: keyboard only (forward and
  Shift+Tab walks, lists, labels), hostile input (300-char single word,
  `<b>&amp;`, Hebrew, padded labels), paste into every field, `qa
  restart` persistence, Ctrl+Enter with a list or the Due calendar open.
- found + fixed: **B-147** (S3: once the keyboard left the title nothing
  created; Ctrl+Enter was ignored on the lists and typed a newline into
  the description, and the hint said only `esc cancel`. Ctrl+Enter now
  creates from any field, a refused one hands the title the keyboard
  without a stray newline, the next draft starts clean; hint `ctrl+enter
  create    esc cancel`; spex 36). **B-148** (S3: the dialog deleted every
  tab to undo a held Tab key's, so a pasted tab glued words: `para
  threewith tab`; a pasted tab is now a space; spex 56).
- tests: compile **14** boundary, 0 other · unit **295/295** (×3) · red:
  36 "Ctrl+Enter on Status created nothing", 36 with one hunk reverted
  `"kept\n"`, 56 `"Tabbedtitle"` · green: 36; 05, 27, 31, 33, 35, 54 +36
  **7/7**; 36, 05, 54 **3/3**; 56, 31, 34, 36 **4/4** · hand replays, no
  log errors. Full run not due (dialog-local changes).
- checkpoints: `e8398fd` (B-147), `e6f87b8` (B-148), then the docs.
- next: feature if Q-031/Q-032 answered; else finish C-04 pass 2 (300
  TODOs similar titles, 800×500 keyboard, held Tab by hand), then C-06
  pass 2.

## Shift 20261014-140001 (72): C-04 pass 2 finished; B-149
- kind: qa (shift 71 was qa, but no approved feature unit is free:
  Q-025/26/29/30/31/32 unanswered; INBOX empty).
- did: C-04 (New TODO dialog) pass 2, the rest: similar titles at 300
  TODOs (exact duplicate first; a click opens it scrolled into view; `n`
  restores the draft), 800×500 keyboard only (every field lands; B-025's
  overflow stands), a held Tab in the description (moves one field, no tab
  stored).
- found + fixed: **B-149** (S3: reopening the dialog on a parked draft
  changed the TextFields' `initial_text` param; Scenic re-ran
  `TextField.init` in place, which started a second 500 ms blink timer
  without cancelling the first, so the caret flickered or never showed,
  and each later reopen on a different draft added another timer. The
  dialog's `field_seed` now never changes (the open path already writes
  the draft with `put_child`). Root cause is contrib's `init`: patch in the
  entry, `upstream`. Spex 84 samples the field's draw script every 2 ms.)
- tests: compile **14** boundary, 0 other · unit **295/295** · red: 84
  "the caret toggled after [189, 186, 316, 186, 314, …] ms" (a screenshot
  oracle passed pre-fix: dropped) · green: 84, 54, 05, 36, 61, 77 **6/6**
  · hand replay: one timer, caret visible; Ctrl+Z after Create + `n`
  shows no older draft; no log errors. Full run not due (dialog-local).
- checkpoints: `5aa8c61` (B-149), then the docs.
- also: the search and subtask fields keep one blink timer after a
  facet search, two resizes and two TODOs opened (no other B-149 leak).
- next: feature if Q-031/Q-032 answered; else C-06 pass 2.

## Shift 20261014-142001 (73): C-06 pass 2; B-150, B-151
- kind: qa (shift 72 was qa, but no approved feature unit is free:
  Q-024/25/26/29/30/31/32 unanswered; INBOX empty).
- did: C-06 (metadata) pass 2: persistence across `qa restart` (status,
  due, a cleared planned, tags), Clear on Due by mouse, shared due/planned
  day tag, hostile dates and priorities from another client (no crash
  anywhere; bad values read as none), week plans (labels,
  `planned:overdue`), "due today" contrast measured (≈2.9:1, palette-wide,
  not filed). C-08 pass 2 started (restart resets filter/sort by design,
  rapid clicks, two lists, 309 TODOs sorted).
- found: **B-150** (S2, upstream: the DatePicker takes a day click only
  above local y 225, so the sixth week's row answers on its top 10px; Jan
  31 2027, Aug 30-31 2026 can't be picked by clicking the number, in the
  details pane and the New TODO dialog. Patch
  `qa/patches/B-150-datepicker-sixth-week.diff` (taller dropdown, a
  `@grid_bottom` bound; also fixes B-073/B-097), tried in the QA app's
  memory; spex 85 parked in `qa/patches/`: red as is, green with the
  patch compiled in; added to Q-024.)
- fixed: **B-151** (S4: replacing a legacy week plan logged "Planned:
  2026-10-11 → …", and picking the plan's own Sunday logged nothing though
  the card turned overdue; `date_log/3` now reads the old value through
  `Core.Dates.planned_label/1`; unit test in `todo_store_test.exs`).
- tests: compile **14** boundary, 0 other · unit **296/296** · red: 85
  "Plan the cobalt expedition was not given 2027-01-31: due nil"; B-151's
  test `["Created", "Planned cleared (was 2026-10-11)"]` (old line
  swapped back to prove it) · green: 85 with the patch (1/1, throwaway
  copy); 64, 57, 62 **3/3** · hand replay of B-151 in the pane; no log
  errors. Full run not due (one memex-layer line).
- checkpoints: `17efb56` (B-151), then the docs.
- next: feature if Q-031/Q-032/Q-024 answered; else finish C-08 pass 2,
  then C-12 pass 2.

## 20261014-144001
- kind: qa (shift 73 was qa, but no approved feature unit is free:
  Q-024/25/26/29/30/31/32 unanswered; INBOX empty).
- did: C-08 pass 2 finished: View switching mid-edit (Kanban, Calendar),
  toolbar lists and menubar menus opened and closed with the caret in the
  description. C-08 is explored twice; only Q-027 is left there.
- found + fixed: **B-152** (S3: after a toolbar list, menubar menu or
  confirm closed, the keyboard went to the title, not the field that had
  it, so a keystroke meant for the description silently changed the title.
  The pane now refocuses its `editor_field`; a short pointer guard keeps a
  menubar row's or dialog button's press from focusing the description
  under it. Upstream half left: that press still moves the description's
  caret, contrib TextField). **B-153** (S2: a View switch mid-edit re-ran
  the details pane's `init/3`, Scenic's default for a component with no
  `handle_update/3`, so the draft reset while the fields still showed it,
  and Save saved nothing; `handle_update` now reframes).
- tests: compile **14** boundary, 0 other · unit **296/296** · red first:
  68 `{"Old ideaZ", "…DRAFT"}` (B-152, also red with only
  `handle_put(:focus)` reverted) and `{"Old idea", "…triage"}` (B-153) ·
  green: 07, 32, 37, 38, 58, 66, 67, 68, 82, 83, 84 **14/14**; 68, 30, 06,
  07, 12, 44 **10/10**; 03, 10, 26, 31, 36, 42, 54, 65 **8/8** · hand
  replays, no log errors. Full run due
  (shared plumbing touched); not started for lack of time.
- checkpoints: `7c8dabb` (B-152), `57b72e0` (B-153), then the docs.
- next: full spex run; other components without `handle_update/3`; then
  C-12 pass 2.

## 20261014-151001
- kind: qa (shift 74 was qa, but no approved feature unit is free:
  Q-024/25/26/29/30/31/32 unanswered; INBOX empty).
- did: the due full spex run; B-153's suspicion (components without
  `handle_update/3`) read through Scenic's child management and driven by
  hand (resize to 1400×900, search, View → Kanban → List, Filter, typing):
  only the tools bar, status bar and overlays get re-inited, on the first
  View switch after a resize, and nothing is lost. Not filed.
- found: B-077's fifth sighting in the full run; likely cause is the spex
  itself (the fixture's done "Shipped it" can land under the cursor, and
  space reopens it). Spex 51 now waits for a toggle from the starting
  status and prints `{focus, search, dialog}`. A real "space did nothing"
  still fails.
- tests: full spex **81/82** (`spex-20261014-151029.log`, 996 s; the one
  failure is 51 / B-077) · 51 alone **1/1** after the change · compile
  **14** boundary, 0 other · unit **296/296**.
- checkpoints: `9fa410b` (spex 51), then the docs.
- next: feature if a question is answered; else C-12 pass 2 (rapid
  delete/complete input, persistence); then whether a Filter preset
  replacing the typed search is documented.

## 20261014-154001
- kind: qa (shift 75 was qa too, but no approved feature unit is free:
  Q-024/25/26/29/30/31/32 unanswered; INBOX empty).
- did: C-12 pass 2 (delete/complete/confirm): rapid `x enter` ×3, `x
  enter enter`, `space enter` on a parent, space inside the confirm,
  `space` ×2/×3 on a leaf, Just this one then `qa restart`, `x`/Delete
  typed into the subtask field and search, double-clicks on every button
  that opens a modal. All keyboard routes right; persistence right.
- found: **B-154** (S3): a double-click on New TODO, the pane's Delete,
  Help's menu row or a parent's checkbox opened the modal and the second
  press (on the freshly unparked scrim) closed it; in the New TODO dialog
  it also blurred the title. **Q-033**: with the pane open and the cursor
  moved off it by `j`/`k`, `x`/`e` act on the open TODO and space/Enter
  on the highlighted one (recommended: every list row key acts on the
  highlighted row).
- fixed: B-154: overlays stamp `opened_at` and ignore a scrim press within
  500 ms; the dialog hands that press to B-125's `:keep_typing`. Spex 86
  (red for each scenario on its own).
- tests: 86 + 05, 09, 12, 66, 67, 75, 77 **8/8**; 21, 23, 31, 54, 61, 68
  **10/10** · compile **14** boundary, 0 other · unit **296/296**.
- checkpoints: `8b2f629` (B-154), then the docs.
- next: feature if a question is answered; else the Filter-preset-replaces-
  search check, then C-02 pass 2 / open pass-2 boxes on C-04..C-09.


## 20261014-160001
- kind: qa (no question answered, INBOX empty; no approved feature unit
  is free).
- did: Next-up 2: Filter → a preset replacing a typed search is by design
  (USER_STORIES.md:675), no question. Then pass 2, mouse only: a
  double-click on an option in each host's list (toolbar Sort, details
  pane Status, New TODO dialog Priority).
- found: **B-155** (S3): the second press of a double-clicked option
  landed on what the closed list had covered: a TODO row opened (Sort),
  the Due calendar opened (pane Status), the description took the caret
  (dialog). Q-033 had been filed under "## Resolved": moved back to Open.
- fixed: B-155: `Dropdown.hold_after_pick/2` etc.; after a mouse pick the
  host holds `:cursor_button` for 500 ms, drops a press within 8px of the
  pick, re-sends any other press. Toolbar, details pane, dialog. Spex 87
  (red for each scenario on its own); `AppReset.open_option_point!/2`.
- tests: 87 + 03, 05, 06, 08, 20, 35, 44, 64, 65, 68, 81, 86 **17/17** ·
  full run **84/84** (1010 s) · compile **14** boundary, 0 other · unit
  **296/296**.
- checkpoints: `9236db8` (B-155), then the docs `1da966c`.
- next: feature if a question is answered; else the remaining click races
  (a double-click on a closed toolbar control, the menubar's menus), then
  open pass-2 boxes on C-04/C-05.


## 20261014-163001
- kind: qa (no question answered, INBOX empty; no approved feature unit
  is free).
- did: Next-up 2, the click races left from B-154/B-155: a double-click
  on each closed toolbar control (Filter, Sort, View: the list opens and
  stays, no bug) and on each menubar icon.
- found: **B-156** (S3): a double-clicked menubar icon (TODO, View,
  Settings, Help) opened its menu and the second press closed it; the icon
  looked dead. Contrib's `IconMenu` toggles on every press. **B-157** (S4,
  upstream, peripheral): an open menu's icon tooltip covers its first row.
- fixed: B-156, app-side: `Dropdown`'s pick hold now covers an area;
  `hold_after_open/2` holds the opening icon for 500 ms when the menubar
  goes from closed to open (`ToolsBar`'s `{:dropdown_opened, …}`,
  `icon_area/2`). Spex 88 (red before: the row press opened the TODO
  under the closed menu).
- tests: 88 + 03, 12, 26, 32, 68, 82, 86, 87 **13/13** · full run
  **85/85** (1021 s) · compile **14** boundary, 0 other · unit **296/296**.
- checkpoints: `98ac71b` (B-156), then the docs `2c3a2bc`.
- next: feature if a question is answered; else the open pass-2 boxes on
  C-04/C-05/C-08.


## 20261014-170001
- kind: qa (no question answered, INBOX empty; no approved feature unit
  is free).
- did: Next-up 2, the open pass-2 boxes: C-04 Enter held (title, Tags,
  Ctrl+Enter, delete confirm: one action each, nothing opened: clean);
  C-05 History after many edits and in a short window; C-08 a
  triple-clicked option in Sort, pane Status and dialog Priority (clean).
- found: **B-158** (S3): History's "+ N earlier" was inert text, so no
  entry past the four newest could ever be seen. **B-159** (S4): a window
  too short for History (1000×700) dropped it without a word. **Q-034**:
  History stamps show only the day.
- fixed: B-158: `History.page/3` (clamped like the subtask pager) and a
  component-local `history_offset`; "N newer" / "+ N earlier" are the
  subtask pager's own links; another TODO resets the page, and the open
  TODO's history growing returns to the newest page. Spex 64 (red: no
  `history_earlier`; then red on the edit-while-paged step). B-159: the
  `{:subtasks, _}` layout adds "history hidden: window too short"; spex 44.
- tests: 64, 29, 44, 35 green along the way · the 21 details-pane spex files **22/22** (265 s) · compile
  **14** boundary, 0 other · unit **297/297**.
- checkpoints: `eafdecf`, `9978759` (B-158), `c69cf20` (B-159), then the
  docs `f5bcf1d`. Also: an editor edit with Unicode, quotes, `<b>&amp;`,
  a backslash and an indented second line survives `qa restart`.
- next: feature if a question is answered; else the rest of C-05 pass 2
  (editor box, restart persistence, mouse-only), then C-09 pass 2.


## 20261014-172001
- kind: qa (no question answered, INBOX empty; no approved feature unit
  is free).
- did: C-05 pass 2, the editor box: a whole edit mouse-led (row click,
  Edit, click at the title's end, Unicode/quotes/`<a&b>`/backslash, click
  in the description, Save): stored, drawn and logged right. Then the
  editing chords: Ctrl+Z, Ctrl+Shift+Z, Ctrl+X/Ctrl+V with undo.
- found: **B-160** (S3): Ctrl+Z did nothing in any text field (contrib
  binds it only in `:store_backed` mode), so Ctrl+A and one stray key
  wiped a title with no way back but Esc. **B-161** (S4, upstream): a
  Ctrl+X is not on the undo stack. **B-162** (S4, open): the search
  hint always offers "tab complete", even when Tab does nothing.
- fixed: B-160: `TodoDetailsPane` and `ToolsBar` (the search) send the
  focused
  field `{:action, :undo | :redo}` on Ctrl+Z / Ctrl+Shift+Z (the field's
  own host API; its `text_changed` keeps the drafts in step). Spex 89 (red
  first: "X soon" saved). The dialog's clause worked but was reverted the
  same shift: its fields keep undo history across drafts, so Ctrl+Z in a
  fresh dialog brought back the last TODO's title; upstream patch
  (`put(text)` clears the stacks) in B-160. The app clauses must go when
  contrib binds the keys itself.
- tests: spex 05, 07, 27, 33, 38, 54, 58, 77, 89 **10/10**
  (`spex-20261014-172523.log`), then 89, 04, 33, 53, 60, 80 **6/6**
  (`spex-20261014-173236.log`), after the revert 89, 07, 04, 54 **4/4**
  (`spex-20261014-173541.log`) · compile **14** boundary, 0 other · unit
  **297/297**.
- checkpoints: `49cc7de` (B-160), `9e60795` (search bar), then the
  revert + docs one.
- next: feature if a question is answered; else Ctrl+Z in the subtask
  field, then C-05's pager keys, then C-09 pass 2.

## 20261014-174001
- kind: qa (no question answered, INBOX empty; no approved feature unit
  is free).
- did: B-162 (core search, S4 open), then C-09 pass 2: hostile titles
  through the dialog (padded, 150/210 unbroken W's, `<b>&amp; "q" \ 'z'
  #tag`, RTL, zero-width space, one letter), the same strings as
  searches, keyboard-only paging at 309 rows (End, PgUp, PgDn, Home),
  fast search typing at 309 rows, USER_STORIES S2 at 310 rows.
- found: **B-163** (S4, latent): End with a nil cursor went to row 1.
  **B-164** (S3): with the cursor wheeled off screen, ticking a checkbox
  jumped the list back to the cursor; the next click hit another TODO.
  Everything else clean (glyph boxes are B-027).
- fixed: **B-162**: the status bar's search hint is "enter/esc back to
  list"; the suggestion popup gained a muted footer "tab complete
  up/down choose", drawn exactly when Tab would complete (`status_bar.ex`,
  `tools_bar.ex`). Spex 90, red first. **B-163**: a `move(nil, todos,
  :last)` clause in `core/cursor.ex`; unit test, red first. **B-164**:
  `todo_list_pane.ex` chases the cursor only when it moves or the query
  changes. Spex 91, red first.
- tests: spex 90, 28, 53, 80, 04 **5/5** (`spex-20261014-174218.log`);
  11, 02 **2/2** (`spex-20261014-175221.log`); 91, 02, 11, 09 **4/4**;
  05, 59, 63, 67 **4/4** · compile **14** boundary,
  0 other · unit **298/298**.
- checkpoints: `0ca45e4` (B-162), `0990991` (B-163), `3d2956a` (B-164),
  then the docs one.
- next: feature if a question is answered; else the full spex run
  (B-164), C-05's pager keys (likely a question), C-12/C-13.

## 20261014-183001
- kind: qa (INBOX first: U-009 and U-010 had no `→` line; then answered
  plain fixes, which U-009 makes QA turns).
- did: U-009 applied (CHARTERS.md mouse-first note, STATE.md order).
  U-010 filed as B-165 (feature, four pieces); its "also check" (the
  parent's Subtasks list after Enter) not reproduced on `:77` (three
  adds, two TODOs, rows within 0.4 s). The contrib bump's BUGS.md
  leftovers: B-073, B-081, B-096, B-097, B-150 marked fixed. B-123's
  build plan written into its entry (needs a shift-start and a full
  run). Mouse probes: thumb drag with the pane open at 69 rows (clean);
  double-click word select in the editor title (B-118, raised as Q-035).
- found: nothing new; B-118 rechecked on `dae0a04` (still no mouse
  selection) → **Q-035**.
- fixed: **B-166** (Q-034): History lines show day and time in the
  Settings zone (`Clock.local_datetime/2`, `History.stamp/2`); units and
  spex 64, red first. **B-167** (Q-029) half: `Subtasks.progress/2`
  leaves cancelled children out; unit, red first; by hand 0/2 → 0/1.
  Spex 92 (B-081, the picker forgets a browsed month); spex 29 presses
  the new subtask row right after Enter (red with an empty row index).
- tests: 92 **1/1**; 29, 92, 45 **3/3**; 64, 81, 29, 06 **4/4**; 08,
  70, 57 **3/3**; 29 **1/1**; 29, 50, 66, 67 **4/4** · compile **14**
  boundary, 0 other · unit **303/303**.
- checkpoints: `9422cdf`, `7d6c78f`, `ba359ad`, then the docs one.
- next: B-123 at a shift's start (full run after); B-167's spex and
  confirm wording; U-010 piece 1.

## 20261014-185001
- kind: feature (last shift was qa; B-123 = U-009's first answer, Q-031).
- did: B-123 built for the mouse. `ViewStore` gains `pane_unsaved?`,
  `set_pane_unsaved/2` (stale uuids dropped), `switch_refused?/1` and a
  guard clause on `{:open_details, other}` that only shows "Unable to
  switch TODO: editing in progress"; the details pane reports unsaved
  text (editor edits per `edits/4`, or a half-typed subtask, new
  `subtask_text`); list row, board card and calendar entry presses keep
  the cursor when refused. Spex 45 rewritten for the new rule (Enter
  files the half-typed subtask under its own TODO, then the switch goes
  through). Also: a press on the edited TODO's own row closed the editor
  and dropped the draft (`open_details(same)`); now a no-op while unsaved.
- found: **B-168** (S3): the refused press blurs the field, so Ctrl+S /
  typing go nowhere until a click back in. Spex oddity: ten
  `Keyboard.chord(:key_backspace)` in spex 45 did not empty the subtask
  field (by hand they do).
- tests: 93 + 45 **red** with the guard disabled (status-line step), then
  93 **1/1** (after Save moved to the mouse, B-168), 45 **1/1**; area 93,
  45, 06, 07, 22, 29, 63 **7/7** · unit **305/305** · compile **14**
  boundary, 0 other · full run **91/91** (19:01, before the own-row clause; after it: 93
  **1/1**, unit **305/305**, compile 14). The own-row step was not shown
  red (the removal script missed the formatted clause; out of time).
- checkpoints: `5a4cf0a` (code), then the docs one.
- next: B-168 (QA turn); then Q-033's pane-follows-cursor and Q-027;
  B-167's rest.

## 20261014-193001
- kind: qa (last shift was feature).
- did: **B-168** (S3) fixed. A refused switch (or a press on the edited
  TODO's own row) blurred the field being typed in, so Ctrl+S, typing and
  Enter went nowhere. `ViewStore` now counts every open `pane_unsaved?`
  holds back (`held_opens`, published with the status line in one
  snapshot via `put_status/4`); the details pane, on a bump, hands the
  keyboard back 120 ms later (`:open_held`): the blurred editor field
  (title, description, Tags) or the half-typed subtask's field.
- found: nothing new. The B-123 "spex note" (ten backspaces) still
  unchased; contrib's backspace path reads correctly.
- tests: spex 93 (back to Ctrl+S, plus typing after the refusal and the
  own-row press) **red** at Ctrl+S before the fix, then green; spex 45
  (types on after the refusal, no click back) **red** with the old pane,
  then green; area 45, 93, 06, 07, 22, 29, 63 **7/7** · unit **306/306**
  (new `ViewStoreTest` case) · compile **14** boundary, 0 other · full
  run **91/91** (`spex-20261014-193649.log`).
- by hand: title, description, Tags and subtask fields all keep typing
  after a refused row press; Ctrl+S / Enter act; no log errors.
- checkpoints: `799a940` (code), `9658205` (docs).
- next: B-123's rest (Q-033 pane follows the cursor, Q-027) on the
  feature turn; B-167's rest; C-05 refused calendar/link/parent presses.

## 20261014-200001
- kind: feature (last shift was qa).
- did: **B-123**, Q-033's "pane follows the cursor". With the details
  pane open, every cursor move (`j`/`k`, arrows, Home/End, PgUp/PgDn,
  `h`/`l` on the board) opens the TODO it lands on: `Commands.follow/2`
  works the landing out with `Core.Cursor` (as the store does) and
  returns `set_cursor` + `open_details`, so the highlight and the pane
  never part and space/Enter/`x`/`e` act on the one TODO both show. While
  the pane holds unsaved text (a half-typed subtask; the editor already
  takes every key but Esc), a move only asks `open_details`, which
  `ViewStore` refuses with the status line, and space, `<`, `>`, `x`, `e`
  do nothing (guard in `Keymap.translate`; a first version in `Commands`
  also blocked the TODO menu's Delete over a dirty editor: spex 68 red in
  the full run, fixed the same shift). `Keymap.context` carries `visible`, `board`,
  `pane_unsaved?`. ARCHITECTURE's "Pressing j" walkthrough notes it.
- found: nothing new.
- tests: spex **94** **red** with the old `move/2` (pane stayed put),
  then green · `KeymapTest` +7 · unit **313/313** · compile **14**
  boundary, 0 other · full run **91/92** (`spex-20261014-200621.log`, 68 the
  only red, from the first guard), then 68, 94, 82, 93, 45 **9/9**.
- by hand: `j j` from row 1 opens "Old idea" (pane and highlight agree);
  a half-typed subtask, Esc, `j`: refused, "half" kept, the field has the
  keyboard back; no log errors.
- checkpoints: `9b2a319` (code), then the docs one.
- next: B-167's rest (QA turn); Q-027 (plan in STATE.md); C-05 refused
  calendar/link/parent presses, held `j` on 300 TODOs.

## 20261014-203001
- kind: qa (last shift was feature).
- did: **B-167** finished (Q-029): spex 95 cancels a child through its
  pane's Status dropdown and checks the parent's pill (`0/1`, then `1/1`
  after the other's checkbox) and the "Subtasks  N of M done" header,
  plus no pill when every child is cancelled; the delete confirm says
  "It has 2 subtasks, counting theirs." when the count reaches past the
  TODO's own children (`ConfirmDelete.target/0` returns `deep?`).
  **B-169** (Q-022, answered: a Tab focus ring) built on both confirms:
  Tab / Shift+Tab move an accent ring across the buttons, Enter presses
  the ringed one, the ring starts where Enter always answered (Delete /
  Just this one), the status bar reads "tab choose    enter press    esc
  keep|cancel". Ring state is component-local.
- found: **B-170** (S4, spex honesty): parked confirms keep their static
  labels in `rendered_text_list()`, so six `wait_for_text?` label checks
  in spex 09, 42, 66, 67 can't fail (each has an honest neighbour).
- tests: spex 95 green, then **red** with `progress/2`'s cancelled clause
  removed ("the pill still counts the cancelled child"); spex 66 **red**
  on "counting theirs" and on the Tab scenario (old confirm: "Enter on
  Keep deleted something"); spex 67 **red** on Shift+Tab → Cancel (old
  confirm completed the top). Green: 66, 42, 95, 75, 67, 09, 86 **7/7**;
  67, 66, 42, 09, 34, 86 **6/6**; 68, 93 **6/6** · unit **313/313** ·
  compile **14** boundary, 0 other.
- by hand: chain built through the pane's subtask field; the pane's
  Delete → "counting theirs", ring on Just this one, Tab/Shift+Tab move
  it, Enter on Keep keeps all; reopen resets the ring; two-button confirm
  rings Delete; the complete confirm's ring reaches Complete all; no log
  errors.
- checkpoints: `e9e3674` (B-167), `33e31da` (B-169 delete), `df17e38`
  (B-169 complete), then the docs one.
- next: Q-027 (feature turn); Q-023 + B-170 (QA turn); C-05 refused
  presses while dirty.


## 20261014-205001
- kind: feature (last shift was qa).
- did: **Q-027** (answered option 1), the last piece of **B-123**, now
  fixed. While the details pane is open, a search, filter preset or write
  that hides its TODO leaves the cursor on it (no row highlighted); Enter
  reopens it; `j` steps onto the first row shown and opens it (B-056).
  `TodoStore.pin/1` names the open TODO (store-internal, never published);
  the root scene sends it when `selected_uuid` changes; `recompute/2`'s
  `cursor/3` keeps a cursor equal to the pin while the TODO is in `all`.
  Decided (in Q-027's → line for the user): writes pin too, so Complete
  under "Active" no longer moves the highlight off the pane's TODO.
  ARCHITECTURE.md's cursor section says so.
- found: nothing new.
- tests: unit +6 in `TodoStoreTest` (2 **red** with the rule off), spex
  **96** (click open, click search, type `water`; Esc, Enter; `j`; Done
  and All from the Filter list by mouse) **red** without the rule, green
  with it. Green: 96, 94, 04, 03, 93, 11 **6/6**; 63, 69, 06, 09, 45
  **5/5** · unit **319/319** · compile **14** boundary, 0 other. Full
  spex run started (plumbing change): **40/40** before a 590 s timeout
  cut it off; the suite now needs a background run.
- by hand: search hides the tap (row drawn at rest, pixel-checked), Esc
  Enter keeps the tap, `j` opens Water; Complete under Active leaves no
  highlight and the pane on the done tap; no log errors.
- checkpoints: `d7b8a2a` (code), then the docs one.
- next: the full spex run; Q-023 + B-170 (QA turn); U-010 piece 1.

## 20261014-212001
- kind: qa (last shift was feature).
- did: the overdue **full spex run** first (shift 87's store/root-scene
  change): **94/94 passed** in 1136 s (`spex-20261014-212032.log`), run in
  the background. Then **Q-023** (answered option 1) as **B-171**, fixed:
  `Commands.set_status/3` asks (`ViewStore.confirm_complete/1`) when Done
  would finish a TODO with open subtasks; the pane's Status dropdown and
  the board's drop run it; `<`/`>` ask only for a step into Done
  (`move_status/2`), else the store's `move_cursor_status` as before. The
  shared rule is `finishes_open_work?/2`, which `complete/2` now uses too.
- found: nothing new. B-170 not started.
- tests: unit **321/321** (+2) · compile at the 14 baseline · spex **97**
  new (3 scenarios: dropdown, board `>`, drag), **red** with the rule
  off; green: 97, 67, 22, 08, 10 **5/5**.
- by hand: drag of a blocked parent into Done asks with the card still in
  Blocked; Cancel keeps `blocked`; no log errors.
- checkpoints: `c94c3ef` (code), then the docs one.
- next: B-170 (QA turn, small); U-010 piece 1 (feature turn); a full run
  after Commands (keymap) changed.

## 20261014-215001
- kind: feature (last shift was qa).
- did: the due **full spex run** first (shift 88's `Commands` change):
  **95/95 passed** in 1158 s (`spex-20261014-215034.log`), in the
  background. Meanwhile **B-165 (U-010) piece 1**: `lib/core/tree.ex`
  `Core.Tree.rows(all, matches, expanded)` turns the collection, the
  query's sorted matches and the expanded set into tree rows (`depth`,
  `caret`, `context?`, `hidden`, `loop?`, `more_levels`). Top-level rows
  keep the query's order; children in creation order; non-matching
  ancestors of a match are dimmed and opened down to it; one "↻" leaf
  per loop, its oldest member top-level; at most 10 levels. Exported
  from `TodoMe.Core`. No UI yet.
- found: no bugs. Asked **Q-036** (should a search open a matching
  parent over its matching subtasks? recommended: yes, for the search
  box only).
- tests: `tree_test.exs` **14/14**, red with children left newest-first
  (3 order tests) · unit **335/335** (+14) · compile at the 14 baseline,
  0 other.
- checkpoints: `b0124e7` (code), then the docs one.
- next: B-170 (QA turn); B-165 piece 2, the store (feature turn).

## 20261014-222001
- kind: qa (last shift was feature).
- did: **B-170** (spex honesty). Closed confirms are parked, not
  emptied, so their labels read visible with every dialog shut; and the
  semantic table never drops an entry, so after a three-button confirm
  closes, `:confirm_delete_one`/`:all` stay registered at their on-screen
  spots (probed). New `AppReset.wait_for_on_screen?(ids)`: a row of ids
  at positive origins, one line, strictly left to right, led by one the
  dialog always draws (so a stale button fails the order). Beside the
  label checks in spex 09, 42 (x2), 66, 67. Then its sibling **B-172**:
  "Description" (parked New TODO dialog), "New TODO" (toolbar too),
  "Planned" (parked picker placeholder) and "+ add a subtask…" (parked
  field) also read visible with nothing open; gates added in 05, 29, 40
  (x2), 41, 75, 86, 87 (`:subtask_field` is parked, so always current;
  pane buttons go stale); 62 reads its Planned tile by position.
  Then **B-173** (peripheral, same unit): in list mode "Untriaged",
  "In progress", "Blocked", "Done", "Cancelled" all read visible (pills,
  the parked dialog), so the board spex 10, 30, 32 proved nothing on
  screen; new `AppReset.wait_for_text_matching?/2` matches the board's
  own "Untriaged  5" headers (red by hand in list mode).
- found: B-172, B-173 (S4, both fixed). No app bugs; no log errors.
- tests: spex 09/42/66/67 **4/4**, 05/40/41/75/86/87 **7/7**, 62/29
  **2/2**, 10/30/32 **3/3**, and `element_origin!/2`'s users 06/44/94
  **3/3** (it now shares `registered_origin/1`); red proven twice with temporary spex copies (09: the closed
  confirm; 75: label passes, dialog gate refuted, pane gate fails),
  plus by-hand probes on `:77`. Unit **335/335** · compile at the 14
  baseline. Test-only change: no app code touched.
- checkpoints: `504bc34` (B-170), `54c3ec2`, `703b45a` (B-172),
  `0364689` (B-173), then the docs one.
- next: B-165 piece 2 (feature turn); the answered Q-028/Q-030/Q-032;
  C-01/C-04 pass 2 by hand.

## 20261014-224001
- kind: feature (last shift was qa).
- did: **B-165 piece 2**, split: switching `visible` to the drawn rows
  before the pane has carets would leave every child unreachable in the
  list, so that switch goes with piece 3. **2a built:** `TodoStore`
  publishes `expanded` (opened parents; empty, so "Collapsed" to start)
  and `rows` (`Core.Tree.rows/3` over `visible`); `toggle_expanded/1`
  (unknown uuid: no publish); a new subtask (`add_subtask`, the pane's
  field) opens its parent and every ancestor via the new
  `Core.Subtasks.ancestors/2`. `ARCHITECTURE.md` names the keys and why
  the open set lives in `TodoStore`. By hand on `:77`: a subtask typed in
  Old idea's pane gives `rows` Old idea `:expanded` with the child at
  depth 1; the list still draws flat. Then a read-only survey for piece
  3 (in B-165): the pane's four `visible`-indexed sites must use `rows`;
  the status bar count; spex 66's B-094 scenario breaks; the caret must
  not sit at `click_checkbox!`'s x=16.
- found: no bugs; no log errors.
- tests: `subtasks_test` +2, `todo_store_test` "the tree (B-165)" +4,
  red first (no `rows`, undefined functions), then 56/56 · unit
  **341/341** · compile at the 14 baseline, 0 other · full spex **95/95**
  in 1159 s (`spex-20261014-224301.log`; due after a store change).
- checkpoints: `29213a8` (code), then the docs one.
- next: QA turn (Q-028 / Q-030 / Q-032, one per shift); B-165 piece 3
  on the next feature turn.

## 20261014-231001
- kind: qa (last shift was feature).
- did: **B-174** (the answered Q-030): "Due date (soonest)" in the Sort
  list (4th row): by due, else planned, day (`Dates.action_date`), so
  overdue first; undated last; ties by title, case-insensitive. The
  answer's label "Due date (soonest first)" overflowed the 220 px list
  (shot `20261014-231354-q030_open.png`), so it reads "Due date
  (soonest)"; noted in B-174 and Q-030's `→` line. By hand on `:77`: picked
  by mouse; a due set to Oct 10 or cleared in the pane re-sorts at once
  and the highlight follows; 309 rows sort instantly; the 8-row list fits
  800×500. Spex 21's Title A-Z moved from row 5 to 6.
- found: **B-175** (S4, Q-037): an edit to the open TODO's due date or
  priority can send its row off screen; the list keeps its scroll (B-164's
  rule). **B-176** (S4, Q-038, peripheral): the board re-sorts every
  column by priority (PLAN.md:1499), so the live Sort box does nothing
  there. No log errors.
- tests: `sort_test` +2, red first (`FunctionClauseError`); spex 98 red
  with the toolbar row taken out, then green; spex 98, 03, 21, 52, 26, 68
  **10/10** · unit **343/343** (third run; the first two right after
  `qa down` showed 13 and 4 stray failures) · compile at the 14 baseline,
  0 other.
- checkpoints: `c73a801` (B-174), `59ef965` (docs), then the final docs
  one.
- next: B-165 piece 3 (feature turn); then Q-028, Q-032 on QA turns.

## 20261014-233001
- kind: feature (last shift was qa).
- did: **B-165 piece 3a**, the list draws the tree (U-010). The store
  feeds the query's matches to `Core.Tree.rows/3`; `visible` is now the
  drawn rows' TidBits (less "↻" leaves), a new `match_count` is what the
  status bar counts, and `reveal/1` opens a subtask's parents first. The
  card takes `:depth`/`:caret`/`:muted?`/`:note`: indent 20 px a level,
  a caret slot right of the (unmoved) checkbox on every row, the caret a
  `:clear` rect `{:todo_caret, uuid}` drawn over the row; "N subtasks
  hidden" / "N more levels" take the "↳ parent" badge's slot. The pane
  draws, hit-tests, sizes and follows the cursor by `rows`; a caret press
  is `toggle_expanded/1` only; a "↻" leaf opens its TODO. By hand on
  `:77`: caret shut and opened by mouse, `sketch` searched under a dimmed
  parent, status bar counts right. Q-036's search opening is 3b, planned
  in B-165.
- found: **B-177** (S3, open): spex 25's hover probe is red since this
  piece (green on the old files, swapped in and restored); lead in the
  entry. Spex 87 was red from B-174's new Sort row: fixed (row 4). No
  log errors. A "↻" row can't be made through the app (both write paths
  refuse a loop), so it was not seen on screen.
- tests: spex 99 (new) red first (caret press stubbed out: "the caret did
  not hide the subtasks"), then 99, 66 (B-094 follower is now the row
  after the subtree), 29, 67, 95 **5/5** · unit **343/343** · compile at
  the 14 baseline, 0 other · full spex **95/97**
  (`spex-20261014-233723.log`; 25 and 87 red, 87 then fixed 1/1).
- checkpoints: `c08f2a3` (code), `fc2b906` (spex 87 fix + docs).
- next: **B-177 first** (loop-broken spex 25); then QA turn (Q-028,
  Q-032; C-13 tree checks by hand); 3b on the next feature turn.

## 20261015-001001
- kind: qa (last shift was feature).
- did: **B-177** first (loop-broken spex 25). Decoding the kept shot
  (stdlib Python PNG reader) showed the "hover" was title-glyph edges:
  matches only at x 100/125, one line per row, (86,88,109), every card
  the plain (72,74,96). `hover_colour_present?/2` now needs 11 of its 21
  columns on one line (a fill gives 21, glyphs 2) and the B-090 scenario
  first asserts the probe sees the hover under a resting pointer.
  Then **Q-028** (answered option 2) as B-072: `Core.Tags.editor_tags/1`
  and `replace_editor_tags/2`; the details pane's draft and Save merge,
  `Memex.TODOs.apply_tags/2` and the History line use them, so every ISO
  day is a removable editor chip (the Due day's included) and Due is never
  touched by it. `merge_edit/3` had also been dropping a day **typed**
  into the editor on Save; now kept.
- found: **B-178** (S3, spex honesty): `click_element_at!(:tag_editor)`
  is the field's top-left corner (zero-size component bounds), so every
  chip × and band press in spex 58 missed (85 px left, 16 px high) and the
  remove-then-pick-back steps passed anyway. Geometry fixed; making the
  old steps able to fail is left (entry has the plan).
- tests: spex 25 red with B-090's clause disabled ("the hover fill moved
  up with its row…"), green restored; 25, 99, 02 **3/3**. Unit
  `tags_test.exs` red first (2 new), headless B-068 test updated to the
  chip-set contract (Due asserted kept). Spex 58 new scenario red on the
  original lib files ("the day chip's × left 2026-10-12 stored"), green
  on the new; 58 **1/1**, 57/71/83 green. Unit **345/345**; compile 14 / 0.
  By hand on `:77`: the editor's `2026-10-12 ×` chip pressed, Save →
  tags `["#TODO"]`, no log errors.
- checkpoints: `e2c5613` (B-177), `4256dc2` (Q-028, B-178), docs after.
- next: feature turn (B-165 piece 3b); then B-178's remainder, Q-032.

## 20261015-003001
- kind: feature (last shift was qa).
- did: **B-165 piece 3b**, Q-036's search opening. `Core.Tree.rows/4`
  with `open_matches: true`: every row opens down to the matches below
  it (rest counted in `hidden`), a row in the given set draws all its
  children (misses dimmed), and a parent whose subtasks all miss keeps
  a ▸. The store passes it while `search != ""`, with a new key
  `search_open` (carets pressed during this search, emptied with the
  search; each press also mirrored into `expanded`). Departure from the
  3b plan: the plan used `expanded` itself, which would have shown every
  subtask of a parent opened *before* the search, undoing U-010's
  "match + N hidden" (spex 99's `crates` scenario). Spex 29's "list
  stays flat" comments reworded.
- found: nothing new. Known limit (Q-036 → line): a search-opened ▾ whose
  subtasks all match can't be shut while searching.
- tests: `tree_test.exs` +3, red (`rows/4` undefined) then 17/17. Spex 99
  scenario 3 red on the old `tree.ex`/`todo_store.ex` ("not the parent
  then its matching subtask"), green after; 99, 04, 29 **3/3**. Unit
  **348/348**; compile 14 / 0. Full spex run **97/97** (`spex-20261015-003549.log`, 19.7 min).
  By hand on `:77`: `tap`, caret, ×, `plumber`, `leaking` (B-165 entry).
- checkpoints: `0db1d33` (B-165 3b), docs after.
- next: QA turn: Q-037 (answered) → B-175; then B-178's remainder, Q-032.
  Feature turn after: Q-025 piece a.

## 20261015-010001
- kind: qa (last shift was feature).
- did: **B-175** on Q-037's answer. `todo_list_pane.ex` gains
  `open_todo_write/2`: with the query unchanged and the open TODO's
  record changed by the snapshot, a row that left the list → status line
  "The TODO you are viewing is no longer visible with the current
  filters", no scroll; a row moved from on screen to off screen →
  `ensure_cursor_visible`. B-164's rule otherwise unchanged.
- found: **B-179** (S4, open): under Active, "Complete all" on the open
  parent loses its own "Completed X and N subtasks" line to B-175's.
  Its red spex (draft in `qa/patches/`) could not get past setup: a
  `click_todo!` after spex 100's scenario 2 opened nothing, 3/3, not
  reproduced by hand. Probed: every row press is dead there, also with
  the pre-B-175 pane and with space for Complete, so it predates B-175
  (details in B-179). Next shift looks at that first.
- tests: spex 100 scenario 1 red on the old pane ("the list did not
  follow it"), green after; 100, 91, 96, 94, 02, 98, 08 **7/7**. Unit
  **348/348** (runs right after `qa spex` gave 311/348 and 325/348,
  75 s of TodoStoreTest timeouts; reruns green in 2 s);
  compile 14 / 0. By hand on `:77`: 309 rows, due set in the pane →
  row followed to row 1; Overdue + due moved out → line shown, pane
  kept; delete still says "Deleted …"; space on the open row under
  Active → line shown.
- checkpoints: `f45939e` (B-175), docs after.
- next: the B-179 draft's dead setup click; then the feature turn
  (Q-025 piece a).

## 20261015-013001
- kind: qa (last shift was qa too; STATE put the dead-click check first,
  and it was a possible S2).
- did: STATE Next up 1. The "every row press is dead" after spex 100
  scenario 2 was **not** a dead list: `reset_view!` leaves the cursor
  nil, `set_filter(:active)` resolves it to "Bulk row 001", and
  `set_sort(:title_desc)` chases it to the list's end. `row_point(0)`/
  `(4)` = y 136.0/376.0 fall in the 3-px row gaps there (re-probed:
  nil; a press at y 375 opens a row). Reproduced the same by mouse →
  **B-180** (S3, open on **Q-039**: should a sort follow the highlight?
  Recommended: a sort starts at the top; with the pane open, follow the
  open TODO). Then **B-179 fixed**: `todo_list_pane.ex`
  `announce_dropped/1`. A showing line that names the open TODO (the
  status line clears itself within 4 s, so it is this gesture's) keeps
  its text, with "; it is no longer visible with the current filters"
  joined via `ViewStore.amend_status/2`. Otherwise the B-175 line stands
  alone. The draft's setup now sets the sort before the filter.
- found: B-180 (S3). A press in a row gap does nothing: by design
  (`todo_list_pane.ex:476`).
- tests: spex 100 scenario 3 red before the fix (status only B-175's
  line), green after. 100, 67, 96, 91, 94, 02 **6/6**. Units **348/348**
  (the first run right after `qa spex` gave 331/348; a rerun was green).
  Compile 14 / 0. By hand on `:77`: B-179's repro now reads `Completed
  "Old idea" and 1 subtask; it is no longer visible with the current
  filters`. "Just this one" under Active keeps the parent drawn, so its
  line stands alone (right). No log errors.
- checkpoints: `9a34821` (B-179), docs after.
- next: feature turn, Q-025 piece a; B-180 when Q-039 is answered.

## 20261015-015001
- kind: feature (last shift was qa; nothing broken, nothing in progress,
  INBOX all picked up, Q-039 unanswered).
- did: **Q-025 piece a** (B-076): a **New subtask…** button in the
  details pane beside "+ add a subtask…" opens New TODO through
  `ViewStore.open_new_todo(%{parent_uuid: …})`; the draft holds
  `parent_uuid`, the heading reads "New subtask" with "↳ <parent>" and a
  × that makes it top-level; Create links the child in the create's own
  write (`Memex.TODOs.create/1` already did), the store's create now
  opens the parent in the list (`open_above/2`), and the status line says
  `Created "X" as a subtask of "P"`.
- found (own regressions/edges, fixed the same shift, no new B-ids):
  the tools bar's "hidden by …" amend matched only the old exact text
  (now both use `NewTodoDialog.created_message/2`); a parent deleted
  while the dialog was open stayed named (the dialog redraws on store
  snapshots while it has a parent).
- tests: spex 101 (4 scenarios), each new one seen red for the right
  reason, then green. Area spex 05, 35, 29, 61, 63, 99, 101 **7/7**;
  101, 59, 70, 05, 61 **5/5**; 101, 61 **2/2**; at the end a wider
  subset over the store's create and the pane (03, 04, 07, 09, 45, 66,
  67, 93, 96, 100) **10/10**. Units **348/348** (the
  run straight after `qa spex` fails 16-37: rerun green). Compile 14 / 0.
  By hand on `:77`: create, Esc-park + toolbar reopen, ×, grandchild,
  1100×720, a 130-char parent, Filter → High priority by mouse, a
  second-client delete. No log errors.
- checkpoints: `1bb4d42`, `8a0539c`, `f10482b`, docs after.
- next: full spex run (due), then a QA turn (B-180 if Q-039 answered),
  then piece b.

## 20261015-022001
- kind: qa (last shift was a feature; nothing broken, nothing in
  progress, INBOX all picked up, Q-039 still unanswered).
- did: the due **full spex run, 99/99** (`spex-20261015-022034.log`,
  1216 s). **B-178's remainder**: spex 58's × steps each save and check
  storage on their own ("Shipped it" holds both labels, set up through the
  store, so a saved-off label stays in the band); the cancel step types a
  chip too. C-13 "caret press with the editor dirty": **B-181** found and
  fixed (a list caret press blurred the editor / subtask field; now
  `ViewStore.keep_typing/0` bumps `held_opens` and the pane's B-168 path
  hands the keyboard back). **B-182** found (the list checkbox, same root
  cause), filed open with the one-line fix.
- tests: spex 102 red for the right reason, then 102, 99, 93, 45 **4/4**;
  spex 58 **1/1**. Units **348/348** (post-spex run 311: rerun green).
  Compile 14 / 0. By hand on `:77`: the caret repro saved "Water the
  plants XYZ Q"; no log errors.
- checkpoint: `5047e35` (+ docs after).
- next: B-182 (one line + spex 102 scenario), then B-180 if Q-039 is
  answered, else C-13's remaining tree checks; feature turn: Q-025 piece b.

## 20261015-025001
- kind: feature (last shift was qa). Small: Q-025 piece b0, core only;
  B-182 first (QA, per the baton), and B-183 found on the way.
- did: **B-182** fixed: a list or board checkbox ticked mid-edit
  completed the row but left the editor deaf; `ViewStore.keep_typing()`
  in both `{:todo_check, uuid}` presses (`todo_list_pane.ex`,
  `kanban_pane.ex`). By hand: a tick that opens "Complete this TODO?"
  mid-edit hands the keyboard back after Esc and after Enter.
  **B-183** found and fixed: a press on the list's scrollbar (track or
  thumb) mid-edit did the same; same call in both presses. **Q-025 b0**:
  `Core.Subtasks.parent_candidates/4` takes a nil uuid (a TODO not made
  yet, `parent:` excludes the draft's current parent); b1's build plan
  written at the end of B-076.
- tests: spex 102 gained scenarios 3 (list checkbox), 4 (board
  checkbox), 5 (scrollbar track, 40 bulk rows); each seen red for the
  right reason first. 102, 67, 09 **3/3**; 102, 10, 22, 99, 93 **5/5**;
  102, 25, 02 **3/3**. Unit test for b0 red (FunctionClauseError) then
  green; units **349/349** (post-down run 37 failures: rerun green).
  Compile 14 / 0. By hand on `:77`: all three repros saved the whole
  edit; no log errors.
- checkpoints: `fe8d739` (B-182), `1db2d66` (b0), `06cc9e7` (B-183),
  docs after.
- found, open: **B-184** (a press on the blank list area under the
  rows mid-edit leaves the editor deaf; fix options in the entry).
- next: QA turn (B-184, then B-180 if Q-039 answered, else C-13's other
  presses-that-open-nothing mid-edit), then Q-025 piece b1.

## 20261015-031001 — B-184, then B-185 and B-186 (C-13 probes)
- kind: qa (last shift was a feature).
- did: B-184 fixed: the list pane's background rect (and the empty
  state's) is a press target calling `ViewStore.keep_typing()`, so a
  press below the rows mid-edit no longer leaves the editor deaf.
  Probed bare presses across the window mid-edit: the details pane's
  blanks were fine; the status bar and the tools bar's far end were not
  (B-185: both fixed the same way; the tools bar's only while no list
  is open). The title band is left (root scene, shared plumbing).
  C-13: `j`/`k` over open and shut parents are right; shutting a parent
  with the highlight on its child threw it onto the next unrelated row
  (B-186: fixed in `TodoStore`, the cursor goes to the shut parent
  unless the pane pins it).
- found: B-185, B-186   fixed: B-184, B-186, B-185 (2 of 3 spots)
- tests: spex 102 gained scenarios 6 (blank list), 7 (shut over the
  highlight), 8 (status bar + tools bar), each red first for the right
  reason. 102, 02, 25, 99, 93 **5/5**; 102, 03, 04, 32, 12 **5/5**;
  102, 99 **2/2**. Units **349/349** (345 straight after a spex run,
  rerun clean). Compile 14 / 0. By hand on `:77`: all three repros
  right; search and an open Filter list still behave on blank presses;
  no log errors.
- checkpoints: `952e50c` (B-184), `8b34710` (B-185), `376ad5d` (B-186),
  docs after.
- next: the full spex run (owed: `TodoStore` changed), then the
  feature turn (Q-025 b1), then B-185's title band.

## 20261015-033001 — the owed full spex run, then B-185's title band
- kind: qa (last shift was qa too, but the full run owed for B-186's
  `TodoStore` change came first and ate most of the shift, leaving too
  little for Q-025 b1, a two-turn feature; the feature turn passes on).
- did: full spex run **100/100** (1266 s, `spex-20261015-033029.log`).
  B-185 finished: the root renderizer's window-wide `:background` rect
  gains `input: [:cursor_button]` and the root scene's press clause
  calls `ViewStore.keep_typing()`, so a press on the title band (or any
  other bare chrome) mid-edit no longer leaves the editor deaf.
- found: none   fixed: B-185 (title band; status/tools bar were 031001)
- tests: spex 102 scenario 8 gained the title band press + " E"; red
  first for the right reason (line 438), then 102, 32, 12 **3/3**. Units
  **349/349**, compile **14** / 0. By hand on `:77`: repro stored "Old
  idea AB C"; a title-band press with the TODO menu open still closes
  it; no log errors.
- checkpoints: `e21d26a` (B-185 title band), docs after.
- next: feature turn (Q-025 b1) with the owed full run (root scene
  changed) in the background; then C-13's still-to-checks.

## 20261015-040001 — the owed full spex run, then Q-025 piece b1
- kind: feature
- did: full spex run **100/100** (1266 s, `spex-20261015-040037.log`,
  covering B-185's root-scene change). While it ran, wrote Q-025 b1:
  the New TODO dialog's "Make subtask of…" field (beside Cancel/Create,
  so nothing else moves); 3+ characters list `parent_candidates` in the
  similar column; a row press or Enter sets the parent; Esc clears it
  first; Tab reaches it last.
- found: B-187 (S4, the candidate heading overruns a narrow column)   fixed: none (feature)
- tests: spex 103 new, red first on the old dialog ("Element
  'parent_field' not found"), then green. Spex 36's two Status → title
  Tab wraps gained a Tab. 05, 31, 35, 59, 61, 101, 103 **7/7** plus 36
  after its fix. Units **349/349**, compile **14** / 0. By hand on
  `:77`: candidates beside the field, Enter picks, Create stores the
  `subtask_of` link; no log errors.
- checkpoints: `eb73997` (b1), docs after.
- next: QA turn: C-13's still-to-checks (or B-180 if Q-039 answered);
  then feature turn Q-025 piece c.


## 20261015-043001 — C-04: Q-025 b1's "Make subtask of…" field
- kind: qa
- did: explored the new field with C-04's checklist (shortcut keys,
  quotes, `\`, `<>`, ☕ type in cleanly; Esc order; Create routes; mouse
  picks). Found three bugs and fixed all three in `new_todo_dialog.ex`.
  Spex 77 was red since b1 (its "blank" press landed in the new field):
  the press moved to real blank space.
- found: B-188 (S3, Create with a query typed but no row picked made a
  top-level TODO silently), B-189 (S4, Esc with an unmatched query closed
  the dialog), B-190 (S3, after a mouse pick no field had the keyboard)
  fixed: B-188, B-189, B-190
- tests: spex 103 gained two scenarios and a step, each red first for
  the right reason, then green. 05, 27, 36, 38, 77, 101, 103 **7/7** (77
  after its fix). Units **349/349**, compile **14** / 0. By hand on
  `:77`: refusal line, pick → typing goes on → Esc → Ctrl+Enter links;
  no log errors. Sweep of the other 25 dialog spex: **25/25** (328 s).
- checkpoints: `7e2f74d` (fixes), docs after.
- next: feature turn Q-025 piece c; then C-04's field leftovers.

## 20261015-050001 — Q-025 piece c: "↳ make subtask of…" in the details pane
- kind: feature
- did: built piece c. A TextField right of the pane's New subtask…; 3+
  letters list up to four `parent_candidates` above it; a press (fixed
  ids `:parent_pick_0..3`) or Enter moves the open TODO under the pick
  via `TodoStore.set_parent/2`, with `Moved "X" under "Y"`. Esc empties
  it. The store's `set_parent/2` now opens the new parent in the same
  publish as the move (by hand the list first called the moved TODO "no
  longer visible with the current filters"). B-165's `family!` fixture
  shuts the parent again.
- found: B-191 (S3, the field is parked in a window under ~1230 px wide)
  fixed: none (feature)
- tests: spex 104 new (3 scenarios), red first ("Element
  'parent_pick_field' not found"; Esc: "Esc left the candidates up"),
  then green. Unit test for `set_parent` opening the parent, red first.
  Area spex 06, 29, 45, 63, 66, 93, 99, 101, 103, 104 **10/10**. Units
  **350/350**, compile **14** / 0. Full spex run started 05:13 did not finish by the 05:34 cutoff (0
  failures so far): owed to the next shift.
- checkpoints: `85883a0` (code), docs after.
- next: QA turn on piece c's leftovers (C-13 line) or B-191; then
  feature turn piece d (drag).

## 20261015-054001 — owed full spex run; B-191 (make subtask of… in a narrow pane)
- kind: qa
- did: the full spex run owed since shift 105: **102/102** (1303 s,
  `spex-20261015-054034.log`). Then B-191: `parent_pick_place/1` gains a
  `:beside_rows` place (x+270, level with the first subtask row,
  candidates opening downward) for panes 470-590 px wide, so 1100×720
  has the field. Only `todo_details_pane.ex`.
- found: none new (noted: "the" alone lists no candidates, stopwords
  skipped as in the dialog; a 2-px gap between 4 candidates over New
  subtask… reaches the button)
  fixed: B-191
- tests: spex 105 new, red first on the old code ("parked off screen at
  1100×720"), then green; 104 + 105 **2/2**. Units **350/350**, compile
  **14** / 0. By hand at 1100×720: field, "pla" → two candidates under
  it, mouse pick moved Old idea; no log errors.
- checkpoints: `5fee9b3` (code), docs after.
- next: feature turn Q-025 piece d (drag onto a row); then C-13's
  leftovers (narrow place with 4+ subtasks, hostile input, 300 TODOs).

## 20261015-061001 — Q-025 piece d: drag a list row onto another
- kind: feature
- did: a press on a list row is now a drag candidate (input captured,
  the board's pattern); released within 8 px it is the old click (rows
  now open on **release**); past 8 px the held row dims and the row under
  the pointer is outlined with a note ("drop to make it a subtask", or
  amber with why not); the release calls `set_parent/2` and says
  `Moved "X" under "Y"`, or refuses (own subtree, current parent, dirty
  pane) with a status line. Only `todo_list_pane.ex`.
- found: none new (gaps noted in B-076: no edge auto-scroll, no Esc
  cancel)
  fixed: none (feature)
- tests: spex 106 new (3 scenarios), red first on the old pane ("no
  drop-target note while a row is held over another"), then green.
  Units **350/350**, compile **14** / 0. Full spex run after the change:
  **104/104** (1325 s, `spex-20261015-061555.log`).
- checkpoints: `ff28d62` (code), docs after.
- next: QA turn on piece d's leftovers (C-13's 061001 line); then the
  next approved feature.

## 20261015-064001 — C-13: piece d's leftovers (drag edge cases)
- kind: qa
- did: probed the row drag by hand (60 bulk rows, the fixture, the pane
  open, filters). Two bugs, both fixed in `todo_list_pane.ex` only:
  the wheel mid-drag now works the drop target out again (B-192), and a
  drag's release hands the keyboard back to the field being typed in
  (B-193). Checked fine by hand: a drop after scrolling with a cursor
  set, a release over another row's checkbox, a drop onto the TODO open
  in the pane (its Subtasks update at once), a release over the pane
  (cancels), a dirty editor's refused drop then typing + Ctrl+S, a drop
  onto a Done TODO then Filter → Active; the open TODO dragged with a
  clean editor (keeps typing; the Save after keeps the new parent).
- found: B-192 (S3), B-193 (S3); Q-040 (a drop under a Done TODO is
  silent; recommended: leave it)
  fixed: B-192, B-193
- tests: spex 106 scenarios 4 and 5 (new), each red first on the old
  code for the right reason, then green; 106 + 02 + 99, and 106 + 102 +
  93 green. Units **350/350**, compile **14** / 0.
- checkpoints: `1d51cd1` (B-192), `cae35e4` (B-193), docs after.
- next: feature turn (the next approved feature: U-009's order, B-165
  piece 4); then C-13 piece c's leftovers.

## 20261015-070001 — B-075 piece 3: the `[[` link picker in the details editor
- kind: feature
- did: built the last piece of U-007, unblocked since Q-026's contrib
  bump (`dae0a04`, `set_cursor` in direct mode). In the details editor,
  `[[` in the description opens a box under the Tags field (hint under 3
  letters, "No TODO matches", or up to 5 rows from `Links.candidates/4`);
  a press or Enter replaces `[[query` with `[Title](memex://uuid)` and puts
  the caret after it; Esc closes only the box. Enter is recognised as the
  field's own newline at the caret (no contrib change). First placement
  over the Tags field failed by hand: a contrib TextField takes every
  press in its bounds even under a drawn box, so it moved below the field.
  Files: `todo_details_pane.ex`, `widgets/field_text.ex` (`caret/2`),
  `test/support/test_helpers/keyboard.ex` (`[ ] { }`), spex 107 (new).
- found: nothing new (limits in B-075: no Up/Down through rows, Ctrl+Z
  after a pick, not in the New TODO dialog).
  fixed: none (feature). B-075 is done.
- tests: spex 107 (3 scenarios), red twice for the right reasons (no
  `set_cursor`: caret thrown to the end; Enter-pick off: `[[water\n`
  stored), then green. Spex 07, 39, 40, 58, 69, 70, 102, 107 **9/9**.
  Units **350/350**, compile **14** / 0. By hand at 1680×1005 and 800×500;
  then `[[cob` + Enter on a description's line 2, and a press on the box's
  heading (keeps typing): both fine, no log errors.
- checkpoints: `d8b39db` (code), `b4e896f` (docs), a last docs one after.
- next: QA turn (C-13 piece c/d leftovers, or the `[[` hostile-input
  leftovers in C-05); then the next feature (B-165 piece 4, low priority).

## 20261015-072001 — C-13 piece c's leftovers: "↳ make subtask of…" (pane and dialog)
- kind: qa
- did: hostile input in the pane's field (shortcut characters, spaces,
  a two-line paste, Enter with no match), a candidate deleted by a second
  client while listed, a query left typed after a blur then a row press,
  the narrow place (1100×720) with six subtasks and four candidates; then
  the same near-miss presses on the New TODO dialog's candidate column.
- found: B-194 (S3), B-195 (S4 triage), B-196 (S4), B-197 (S4), B-198 (S3)
  fixed: B-194 (the pane's candidate box swallows presses that miss its
  rows and hands the keyboard back), B-197 (pasted lines flattened with
  `Validate.one_line/1`), B-198 (the dialog's column, "Similar TODOs"
  included, swallows presses instead of the scrim closing the dialog).
  Files: `todo_details_pane.ex`, `new_todo_dialog.ex`, spex 103/104/105.
- tests: spex 105 scenario 2, 104 scenario 4, 103's last scenario, each
  red first for the right reason, then green; 103 + 61, 104 + 105 green.
  Units **350/350**, compile **14** / 0. All three replayed by hand on
  `:77`, no log errors.
- checkpoints: `6bf990c` (B-194), `042b9fd` (B-197), `a8373fe` (B-198),
  docs after.
- next: feature turn (INBOX first, then B-165 piece 4, low priority);
  then C-05's `[[` leftovers, B-196.

## 20261015-074001 — B-165 piece 4: the tree's keys (finishes U-010)
- kind: feature
- did: → / `l` opens the shut parent under the highlight; ← / `h` shuts
  an open one, or climbs from a subtask to the parent drawn above it
  (with the pane open the parent opens too; unsaved pane text refuses it
  with the usual status line). List mode only: the board keeps h/l (the
  tree's commands sit after the board's in `Commands`, since the board
  keeps the `:list` focus), and the help labels the two pairs "(board)"
  and "(list)". New `TodoStore.set_expanded/2` (idempotent, so a second
  press that outran the snapshot can't flip the row back). Files:
  `commands.ex`, `keymap.ex`, `todo_store.ex`, `ARCHITECTURE.md`.
- found: nothing new. My own first ordering broke the board's h/l (4
  keymap tests red), fixed before any spex ran.
  fixed: none (feature). B-165 is done.
- tests: spex 108 (new), red first with the old `commands.ex` for the
  right reason, then green; 108, 99, 94, 11, 10, 12 **6/6**. Units
  **356/356** (+6), compile **14** / 0. By hand on `:77`: ←/→, `j` then
  `h`, pane-open climb, board `l`, help overlay; no log errors.
- full spex run (keymap is shared plumbing): **105/106** in 1378 s
  (`spex-20261015-075155.log`); spex 02 failed once (Shift+wheel row
  read `nil`), then **1/1** alone: a flake, noted in STATE.md.
- checkpoints: `f40df6f` (code), docs after.
- next: QA turn (C-05's `[[` leftovers, B-196); the next feature turn
  has no approved item left beyond piece d's "not done" (check Q-025).

## 20261015-082001 — C-05's `[[` picker leftovers (QA)
- kind: qa
- did: hostile input on the details editor's `[[` link picker. `[[`
  inside an existing link's text opened the picker, and a pick nested a
  link in it, breaking the old one into raw `…](memex://uuid)` text and
  dropping its mention (B-199, S3): `Core.Links.open_query/2` now
  refuses a caret in a link's display text. Tab or a click out of the
  description left the box up over the Tags field's band, and a press on
  its row still linked a TODO from Tags (B-200, S3): the box now shows
  only while the description has focus, and returns on coming back.
  Files: `lib/core/links.ex`, `todo_details_pane.ex`, `links_test.exs`,
  spex 107.
- found: B-199, B-200 (fixed); B-201 (S3, open: after a press on blank
  editor space once Tags had focus, nothing has the keyboard and Ctrl+S
  is deaf; B-125's deliberate exception for Tags). Fine: a title with
  `[ ] ( )`; Enter in Tags with the box up adds the tag.
- tests: unit tests (B-199) red first, then green; spex 107 +2
  scenarios, each red first with the old code for the right reason
  (nested link stored; cobalt linked from Tags), then green; 107, 58,
  69 **3/3**, 07, 102 **2/2**. Units **358/358** (+2), compile **14** / 0.
  By hand on `:77`: both repros fixed, no log errors.
- checkpoints: `92aca81` (B-199), `8c938ed` (B-200), docs after.
- next: feature turn (INBOX, else drag auto-scroll); then QA: B-201,
  C-05's last `[[` leftovers, B-196.

## 20261015-084001 — Q-025 piece d: drag auto-scroll at the list's edges (feature)
- kind: feature
- did: while a list row is dragged, a pointer within 40 px of the
  list's top or bottom edge (or past it, within the pane's width) now
  pulls the list that way: a 40 ms tick scrolls 6-30 px, faster deeper
  into the band, re-targets the drop under the still pointer (as the
  wheel does, B-192) and rebuilds rows only when the target changes. It
  pulls only toward the edge the pointer moved to, so a row grabbed at an
  edge and nudged away doesn't run off. Files: `todo_list_pane.ex`,
  spex 109 (new).
- found: nothing new. Spex lesson: `AppReset.row_point/1` assumes a
  whole-row offset; a list scrolled to its very end is mid-row, and a
  press there can land in the 4-px gap (the list background). Noted in
  STATE.md and B-076.
- tests: spex 109 (3 scenarios) red first for the right reason (drop
  onto "Bulk row 015", the last row on screen), then green; scenario 3
  checked red without the direction rule, then restored. 109, 106 **2/2**;
  02, 99 **2/2**. Units **358/358**, compile **14** / 0. By hand on `:77`:
  top-edge pull to Bulk row 001 and the drop; no log errors.
- checkpoints: `44533b9` (code + spex), docs after.
- next: QA turn (B-201, C-05's `[[` leftovers, B-196); the next feature
  turn: Esc to cancel a drag (needs a decision on the root's Esc).

## 20261015-090001 — B-201 and B-202: Tags keeps its keyboard (qa)
- kind: qa
- did: B-201 (S3, core): a press on blank editor space after typing in
  Tags left no field the keyboard, so typing and Ctrl+S went nowhere;
  the New TODO dialog had the same gap (and lost Ctrl+Enter). Both
  `:keep_typing` clauses now cover the tag field, with its band kept
  shut (B-125's popup rule holds; typing reopens it); the dialog's Tags
  `focus_lost` now records `blurred_field`. Files: `todo_details_pane.ex`,
  `new_todo_dialog.ex`, spex 77.
- found: **B-202** (S3, core): a press on a tag chip's × did the same,
  in the editor and the dialog (spex 58 had been working around it).
  Fixed in the same shift: both chip × handlers send `:keep_typing`.
- tests: spex 77 +4 scenarios. The editor ones red first for the right
  reason (still editing after Ctrl+S), the dialog ones red on the old
  dialog (nothing created); then green. 77, 58, 27, 05, 103, 107 green.
  Units **358/358**, compile **14** / 0. By hand on `:77`: blank press
  then `pha` saved `alpha`; chip × then `gamma`/`three` kept; no log
  errors. Spex lessons (STATE.md): spex 58 is near sexy_spex's 60 s
  per-test timeout; `click_element_at!(:tag_field)` puts the caret at 0.
- also: C-05 `[[` leftovers probed: two links on one line stored and drawn
  right; a 300-char `[[` query raised nothing. B-070 (upstream) noted
  again: a click below wrapped text puts the caret inside a link.
- checkpoints: `62aa391` (code + spex), docs after.
- next: feature turn (Esc to cancel a drag; may need a question), then
  QA: the `[[` box on resize, B-196, B-194's "Left".

## 20261015-093001 — Esc cancels a list-row drag (feature)
- kind: feature
- did: B-076 piece d's last leftover. While a row is held past the drag
  threshold, Esc cancels the drag: the outline, its note and the dimming
  go, an edge pull stops, and the release moves nothing and opens nothing
  (it hands a blurred editor field its keyboard back, as a drop does). The
  Esc is the drag's alone: an open pane stays open; the next Esc acts as
  before. How: the list pane `capture_input(:key)` when the drag starts
  (Scenic sends captured input only to the capturer, so the root's
  `:escape` never fires; no store fact was needed), marks the drag
  `cancelled?` on Esc and keeps the pointer captured until the release.
  Files: `todo_list_pane.ex`, spex 110 (new). INBOX → line added.
- found: nothing new. Seen, by design: any press on the list leaves the
  search box for the list (`keep_typing` serves editor/dialog fields only).
- tests: spex 110 (2 scenarios) red first for the right reason (`the drop
  note is still drawn after Esc`), then green; 106, 109, 02 **3/3**. Units
  **358/358**, compile **14** / 0. By hand on `:77`: with the pane open;
  mid edge-pull at 69 rows (stopped dead); from a focused search; with a
  dirty editor title (draft kept, `!` + Ctrl+S saved, no link); over a
  refused (amber) target (no "Can't move" line). No log errors.
- checkpoints: `9986006` (code + spex), docs after.
- next: QA turn (C-05's `[[` on resize, B-196, B-194's "Left"); the full
  spex run is due at shift 116.

## 20261015-095001 — full spex run; B-203 (a resize wiped the editor's typing)
- kind: qa
- did: the due full spex run, then C-05's last `[[` leftover (resize with
  the box up). The box itself was fine (follows Tags, keeps its match),
  but any resize while editing re-inited the title, description and Tags
  fields from the texts the editor opened with, unfocused: the typing
  vanished from the screen while the draft kept it, and the next key made
  the draft the stored text plus that key (with the box up, a resize
  there and back plus Ctrl+S threw " [[cob" away). **B-203** (S2) filed
  and fixed: on a size change while editing the pane reads each field's
  live text, caret and focus (`FieldText.live/2`, new) into `field_text`,
  which the editor merges into the fields' init options; `field_seed`
  stays the edit base. Files: `todo_details_pane.ex`, `field_text.ex`,
  spex 111 (new). The New TODO dialog is safe (fixed-size panel).
- also: read B-196 and wrote a six-file plan into STATE (a `:parent_pick`
  focus); not started (shared plumbing, needs a full run after).
- tests: full spex **108/108** (1449 s, `spex-20261015-095206.log`), before
  the fix. Spex 111 red first for the right reason (title field no longer
  showed the typing), then green; 07, 44 green. Units **358/358**,
  compile **14** / 0. By hand at 1000×650: "Cancelled thingZZ" / "not
  happeningQQWW", description still focused; no log errors.
- checkpoints: `cc871a8` (code + spex), docs after.
- next: feature turn (nothing approved queued, so QA): B-196 per STATE's
  plan, B-203's viewer-field leftover, B-194's "Left".

## 20261015-102001 — C-13 pass 2: the tree at depth and scale; B-204, B-205
- kind: qa
- did: the tree checks owed since B-165 piece 1. An 11-deep chain (seeded
  under Old idea) draws ten levels; the tenth has no caret and "2 more
  levels", a press on it opens that TODO and the pane lists the eleventh.
  Beside the pane the note read "2 more leve…" on a row with nothing else
  on its second line: it kept clear of the tag chips' whole 40% band
  (**B-204**, S4, fixed: `TagsRow.drawn_width/3`, the note keeps clear of
  the chips actually drawn; `tags_row.ex`, `todo_card.ex`, spex 112).
  300 rows with three parents: wheel to row 151, a caret press opens in
  place; shutting a parent with its child's pane open keeps the pane.
  A search over the subtasks, then its ×, threw the highlight from the
  now-hidden subtask to Bulk row 290, 140 rows down, and scrolled there
  (**B-205**, S3, fixed: `TodoStore.cursor/4` sends a cursor that still
  matches but sits under a shut caret to its nearest drawn ancestor, as
  B-186 does for a caret; `todo_store.ex`, spex 113).
- tests: spex 112 red (`["2 more leve…"]`) then green; spex 113 red
  (`went to "Read Widgex guide"`) then green; 99, 62, 29, 08, 102, 108,
  96, 66, 11, 04, 09 green; after the docs, 51, 94, 63, 106, 93 green too. Units **358/358** (a 319/358 run straight
  after `qa spex` was the known flake; rerun clean), compile **14** / 0.
  By hand on `:77`: both repros fixed, a tagged deep row's note stops
  short of its chips, 1000×700 fine, no log errors. **No full spex run**
  (no time): owed first thing next shift.
- checkpoints: `184e1ff` (B-204), `921d328` (B-205), docs after.
- next: the owed full spex run; B-196 per STATE's plan; C-04 leftovers.

## 20261015-104001
- kind: qa
- worked: the owed full spex run (STATE's #1, after B-205 changed
  `TodoStore`), then B-196 (S4, the status bar's hint in "↳ make subtask
  of…").
- full spex run: **111/111** in 1479 s (`spex-20261015-104028.log`), no
  flakes. B-205 is clean.
- B-196 fixed: make subtask of… set `focus: :subtask`, the same value as
  New subtask…, so the status bar offered "enter add    esc back". It now
  has its own `:parent_pick` focus (view store, keymap, commands, root
  scene `blur/2`, status bar, pane): hint "enter move under first    esc
  clear". Also removes a shared-value race between the two pane fields'
  set/release. Edits were written during the spex run and compile-checked
  in a copy of `_build/test` so the run never saw a rebuild.
- tests: spex 114 (new) red on the old code ("does not show make subtask
  of…'s keys"), green after; 104, 105, 44, 29 green. Units **359/359**
  (+1 view store test, keymap cases), compile **14** / 0. By hand on
  `:77`: hint shown, Enter moved Water the plants under Plan the cobalt
  expedition, no log errors. Focus stays `:parent_pick` after that Enter:
  right, `pick_parent/2` empties the field but keeps it focused.
- checkpoints: `6ea12ea` (B-196), docs after.
- next: a full spex run (B-196 is shared plumbing); B-203 / B-194
  leftovers; C-04 leftovers.

## 20261015-111002
- kind: qa
- worked: the owed full spex run (STATE's #1, after B-196's shared
  plumbing), then B-194's "Left" and B-203's "not checked yet" (make
  subtask of… through a resize), which became B-206.
- full spex run: **112/112** in 1482 s (`spex-20261015-111027.log`), no
  flakes. B-196 is clean.
- B-194 left fixed: with History hidden, four candidates under the field
  ended 2 px into Delete, and a press on the box's bottom edge opened
  "Delete this TODO?". The box's foot is now 2 px (as its row gaps), so
  it ends at `h - 46`, above Delete at `h - 44`. Spex 115 (new): red on
  the old line (`:confirm_delete`), green after; 105, 104 green.
- B-206 found and fixed (S3): a resize that changed the pane's width
  re-inited "make subtask of…" empty and unfocused, while its candidates
  and "enter move under first" stayed up. The field now keeps its live
  text, caret and focus in `parent_field_text` (set on a viewer size
  change, cleared when another TODO opens, merged into every `pickers/5`).
  Spex 116 (new): red ("no longer shows \"cobalt\""), green after; 104,
  105, 111, 114 green.
- tests: units **359/359**, compile **14** / 0. By hand on `:77`: B-206's
  repro keeps "cobalt" with caret and focus border; no log errors.
- checkpoints: `8cbd72c` (B-194 left), `ff454db` (B-206), docs after.
- next: C-13 leftovers (subtask field through a resize, the `[[` box in a
  short editor, B-195); C-04 leftovers.

## 20261015-114001
- kind: qa
- worked: C-13's resize leftovers (STATE's #1): the viewer's subtask
  field through a resize, the `[[` box in a short editor.
- subtask field: 1680→1100×720 keeps text, caret, focus; Enter adds
  (fine). At 800×500 the section hides but the field keeps the keyboard
  unseen (**B-208**, S4 triage; nothing lost).
- **B-209** found and fixed (S3): at 800×500 the `[[` box reaches over
  Cancel/Save, and a press on its foot pressed Cancel (editor closed,
  draft gone). Its background is now `:link_pick_box` with `input:`,
  handing the keyboard back to the description. Spex 117 (new): red, then
  green. Spex 107's `refute wait_for_on_screen?([:link_pick_0])` went red
  when 117 ran first (stale bounds); it now refutes the heading text.
- **B-207** found and fixed (S4): with one line of room the viewer's
  description showed only "+ 2 more lines (e to edit)"; it now shows the
  first line, then "… +N more line". Spex 118 (new): red, then green.
- **B-210** filed (S3, upstream): a click under a wrapped description's
  text puts the caret at column 1 of the last row (contrib
  `click_to_cursor/2`); patch in `qa/patches/B-210-click-below-last-row.diff`.
- tests: units **359/359**, compile **14** / 0; spex 117, 118, 107, 115,
  40, 69, 06 green. By hand on `:77`: both repros fixed, no log errors.
- checkpoints: `423a8b6` (spex 117), `bc1f6f6` (B-209), `713e4ed`
  (B-207), docs after.
- next: C-04 dialog-field leftovers; B-195/B-208 triage; pass-2 angles.

## 20261015-120001
- kind: qa
- worked: C-04's dialog-field leftovers (STATE's #1: "Make subtask of…"
  at 1100×720 / 800×500, a parked draft's query, a parent deleted while
  picked), then STATE's #2 triage (B-195, B-208).
- **B-187** fixed (S4): the candidates' heading overran its 246 px column
  at 1100×720; the column now draws the first heading that fits ("Subtask
  of — click one"). Spex 119 (new) measures both headings with the app
  font: red ("238 px … in a 246 px column"), then green.
- **B-211** found and fixed (S3): at 800×500 the column has no room and
  was drawn nowhere, yet Enter made the draft a subtask of its first row,
  unseen. A line over Cancel/Create now reads "Enter picks: <title> (+N
  more)". Spex 120 (new): red, then green.
- **B-212** found and fixed (S4): a draft parked by a click outside kept
  its half-typed tag but wiped the parent query; it now comes back with
  its candidates ("New subtask…" still opens with the field empty).
  Spex 121 (new): red, then green.
- **B-195** decided and fixed (S4): the pickers ("make subtask of…" in
  pane and dialog, `[[`) retry a query without its trailing space when
  the whole-word reading matches nothing (`Similar.picker_titles/3`);
  the duplicate list unchanged. Unit test red, then green.
- **B-208** closed wontfix: keeping the hidden field's keys loses
  nothing; blurring would turn letters into list commands.
- Checked fine: a picked parent deleted, the parked draft reopened →
  plain "New TODO", Create makes a top-level TODO with no links.
- tests: units **360/360**, compile **14** / 0; spex 119, 120, 121, 103,
  104, 107, 101, 61, 54 green. By hand on `:77`: all four repros fixed,
  no log errors.
- checkpoints: `a48918b` (B-187), `d58f2df` (B-211), `437f32c` (B-212),
  `afce771` (B-195), docs after.
- next: B-180 if Q-039 answered; P2-07 time boundaries (in progress);
  P2-02 keyboard-only over the newer features.

## 20261015-122001
- kind: qa
- worked: C-05's leftover (a half-typed subtask and a "make subtask of…"
  query through a resize in the viewer), then P2-07's time boundaries
  through the details pane (STATE's #2).
- **B-213** found and fixed (S3): a query in "↳ make subtask of…", then a
  shrink to 800×500, hid the field and its candidates but left it the
  keyboard, and Enter moved the open TODO under a TODO nobody could see
  (the pane's twin of B-211). The pane's "N subtasks hidden" note now
  reads "Enter moves under: <title> (+N more)" while that field has the
  keyboard and candidates; the count gives way before the title is cut.
  Spex 122 (new): red ("subtasks hidden: window too short" only), green.
- Checked fine: both fields keep text, caret and keyboard through
  1680×1005 → 1500×900 → back. P2-07 under America/Los_Angeles: a TODO
  due yesterday (Perth) reads "due today", `due:today`/`is:overdue` right,
  and a zone switch re-evaluates a live search; week edge Sat 17 in / Sun
  18 out of `date:this_week`; "Next 30 days" = `date:<30d`, Nov 13 in /
  Nov 14 out. Only the zone-ahead case is left (needs 19:00+ AWST).
  The dialog twin (B-211) also holds when the query is typed at full size
  and the window shrunk after: "Enter picks: Water the plants", draft kept.
- tests: units **360/360**, compile **14** / 0; spex 122, 104, 44, 111,
  120, 63 green. By hand on `:77`: the repro fixed (both the 9-TODO
  fixture and `qa bulk 30`), no log errors.
- checkpoints: `8237c3f` (B-213), docs after.
- next: B-180 if Q-039 answered; P2-07's Auckland case after 19:00 AWST;
  P2-02 keyboard-only over the newer features; then peripheral charters.

## 20261015-124001
- kind: qa
- worked: B-043 (S3, open since shift 13) per the user's Q-009 answer,
  option 1 (STATE's #1-#2 had nothing workable before 19:00 AWST).
- **B-043** fixed: below ≈1230 px the toolbar ran off the window, so at
  1000 px New TODO was cut and all four menus were unreachable by mouse.
  The search alone could only reach ≈1090 px, so to meet the answer's
  "about 950" the search squeezes first (260 → 110), then Filter and
  Sort (220 → 160, labels cut with "…", their lists still 220 wide);
  fits to ≈960 px, menus unmoved, nothing changes at 1680. A resize that
  changes the layout rebuilds the bar with the search field's live text,
  caret and keyboard (`FieldText.live/2`). `tools_bar.ex` (`layout/1`),
  `widgets/dropdown.ex` (optional `:list_width`). Spex 123 (new): red
  ("the Help menu's icon ends at x 1220, past the 960-px window"), green.
  Q-009 marked applied.
- Checked fine: typing in the search through 1680 → 960 and 1000 → 1680;
  Sort's full-width list picks at 960; Help's menu right-aligned inside
  the window by contrib; three resizes during a boot; the details pane
  and the New TODO dialog at 960×700.
- tests: units **360/360**, compile **14** / 0; spex 123, 03, 04, 05, 08,
  12, 28, 32, 59, 60, 65, 68, 82, 86, 87, 98, 100 green (21 spex). Full
  run due shift 124.
- checkpoints: `116a452` (B-043), docs after.
- next: the full spex run (start early, ≈25 min); B-180 if Q-039 is
  answered; P2-07's Auckland case after 19:00 AWST; P2-02 keyboard-only;
  then peripheral charters.

## 20261015-130001 — full spex run; B-214, B-215 (long labels)
- kind: qa
- did: the due full spex run, **121/121** (1546 s). Read the core for
  unchecked INVENTORY suspicions (unpadded `due:` dates: honest "No TODOs
  match", already in the hostile pass; the dead toolbar list: B-010 fixed
  it). B-004/B-005 read as by design (notes in STATE, shots still owed).
- found: B-214 (S4: a long `tag:` label ran past the search popup's
  edge), B-215 (S4: a first label too wide for a row's chip space drew
  nothing).   fixed: B-214, B-215 (`tools_bar.ex`, `tags_row.ex`).
- tests: spex 124 (new) red → green, 53 green; unit `todo_card_test` red
  → 4/4; full units 322/361 twice right after `qa spex` (all TodoStoreTest
  setup "no such table", the known flake; rerun next shift) · compile:
  unchanged warnings.
- checkpoint: `f2ae977`, docs after.
- next: confirm units 361/361; hand replay of B-214/B-215; close B-004/B-005.

## 20261015-134001 — B-216, B-217 (long labels in the band and the chips); B-004/B-005 ruled
- kind: qa (feature turn, but nothing approved queued: Q-038/39/40 open)
- did: units confirmed 361/361 with the app down; B-214/B-215 replayed by
  hand (popup row cut with …; the narrowed row's chip cut with …): fine.
  Ruled B-004 (day chip is an ordinary chip per Q-028; fixed chip column
  `@tags_dx 110`) and B-005 (the gap is the reserved label band) wontfix
  by design, with shots.
- found: B-216 (S3: every label in the dialog's and the editor's band was
  cut to a 150 px bubble, so `release-2026-q4-backend-api` and `-ui`
  were the same bubble), B-217 (S3: the same for chosen chips beside the
  field, so a click removed a label you couldn't name).
  fixed: both, in `lib/gui/widgets/tag_editor.ex` (FontMetrics widths up
  to the band's / the first chip row's room; text cut only past that).
- tests: spex 125 (new, two scenarios) red → green; spex 27's B-022 check
  and `tag_editor_test.exs`'s wrap test re-sized from the old 150 px cap
  (same intent); spex 125, 58, 83, 31, 77, 27 green; units 361/361 ·
  compile: 14 warnings (unchanged).
- checkpoints: `09712b7` (B-216), `a68e4c0` (B-217), docs after.
- next: full spex run (TagEditor is shared); B-180 if Q-039 answered;
  C-04 leftovers (many long chosen labels → "+N more"; 800×500 dialog).

## 20261015-141002 — full spex run; B-218 ("+N more" chip padding)
- kind: qa (feature turn, but nothing approved queued: Q-038/39/40 open)
- did: the full spex run due since B-217 changed the shared `TagEditor`:
  **123/123** (`qa/.runtime/spex-20261015-141058.log`, 1565 s). While it
  held the display, probed `TagEditor.draw_chips/4` from a copied build
  (C-04's leftover: many chosen labels reaching "+N more").
- found: B-218 (S4: "+N more" still sized by the 8 px-a-character
  estimate, so 8 px left of its text and ≈20 px right, beside measured
  chips). Latent only: a geometry narrower than `chips_x` gives chosen
  chips negative widths (window < ≈420 px). The band's width is fixed
  (560 px panel), so "a label wider than the band at 800×500" is moot.
  fixed: B-218 (`more_width/1` measured in `draw_chips/4` and
  `make_room/3`; the chip gets `id: :tag_more` + input; the details pane
  routes it to the `:editor_panel` clause).
- tests: spex 126 (new) red → green; unit test red → green; spex 125, 27
  green; units 362/362 · compile: 14 warnings (unchanged).
- checkpoint: `0a4501d` (B-218), docs after.
- next: C-04 by hand (Enter held in the title; narrow windows + Tab order
  with "Make subtask of…"); B-180 if Q-039 answered; P2-07 Auckland.

## 20261015-145001 — C-05 pass-2 leftovers: refused presses (B-219, B-221), B-220
- kind: qa (feature turn, but nothing approved queued: Q-038/39/40 open)
- did: C-05's untried leftovers by hand: Planned/Due day chips in the
  editor (all as Q-010/Q-028 rule, incl. Due and Planned on one day:
  clearing Due keeps the tag), and a description link / Subtasks row
  pressed while the pane holds a half-typed subtask; then every other
  `open_details/1` caller.
- found: B-219 (S3: the refused press still moved the list highlight to
  the link's target, so highlight and pane disagreed), B-221 (S3: the New
  TODO dialog's similar-title press, refused the same way, cleared the
  user's search, moved the highlight and said "Opened …"), B-220 (S3,
  upstream: a press in the lower half of a 12 px single-line field puts
  the caret at column 0; contrib's `click_to_cursor/2` uses the font
  size as the row height; patch in the entry, on B-118's list).
  fixed: B-219 (`todo_details_pane.ex`, one clause for links, rows,
  "Linked from", "↳ parent"), B-221 (`new_todo_dialog.ex`): both ask
  `ViewStore.switch_refused?/1` first, as list/board/calendar do.
- tests: spex 127 (new, three scenarios) red → green for each; spex 93,
  45, 69, 63, 70, 61 green; units 362/362 · compile: 14 warnings
  (unchanged).
- checkpoints: `b73dbe8` (B-219), `efa6f02` (B-221), docs after.
- next: C-13 pass-2 leftovers; P2-02 keyboard-only; full run at 131.

## 20261015-151001 — C-13 pass-2 leftovers, C-07 hostile input (B-222), C-12 double-clicks (B-223), P2-01 leftovers
- kind: qa (feature turn, but nothing approved queued: Q-038/39/40 open)
- did: C-13's leftovers by hand on a seeded tree: a parked New subtask
  draft whose parent is completed, then deleted (falls back to a plain
  New TODO, title kept); a search started on a dimmed-context parent; a
  caret press mid-search then more typing; a press, the wheel, a release
  in place (opens the pressed row). C-07 pass 2: paste into the bar, a
  392-character query, quotes, backslashes, `<>&`, malformed facets.
  P2-01's leftovers: a planned date and a reparent across `qa restart`
  (snapshot diff identical); a second client writing while the New TODO
  dialog's similar list is up (updates live, typing kept).
- also: Sort → Priority (high first) under All puts "Shipped it" (Done,
  P1) above every open P2: asked Q-042. Then C-12 pass 2 (mouse only):
  double-clicks on the complete controls.
- found: B-222 (S4: a long search that matches nothing ran `No TODOs
  match "…"` off both sides of the list, and the status bar's count ran
  over its hint; with the pane open a 60-character query was enough).
  fixed: B-222 (`todo_list_pane.ex` `empty_text/2`, `status_bar.ex`
  `count_label/2`: the query is cut with "…" inside its quotes).
  Asked Q-041: subtasks keep creation order under every sort (U-010's
  default), so "Title A-Z" reads unsorted under a parent.
  B-223 (S3: a double-click on the pane's Complete or a list checkbox
  completed and at once reopened the TODO, two history lines). fixed:
  B-223 (`todo_details_pane.ex` `complete_once/2` for Complete and the
  subtask rows' checks, `todo_list_pane.ex` for the checkbox: a second
  press on the same TODO within 500 ms is ignored).
- tests: spex 128 (new) red (headline 2604 px in a 1680 px list) →
  green; spex 129 (new, three scenarios) each red (reopened again) →
  green; spex 04, 124, 96, 53, 99, 01, 09, 67, 86, 102, 29, 46, 95 green;
  units 362/362 · compile: 14 warnings (unchanged).
- checkpoints: `3402871` (B-222), `ac6e40a` (B-223), `a69a1b4` (B-223's
  subtask rows), `986a6aa` (docs).
- next: Q-038..42 answers if any; other double-clicked toggles in the
  core; P2-07 Auckland.

## 20261015-154001 — C-12 pass 2 (mouse only): the core's remaining double-clicks (B-224, B-225)
- kind: qa (feature turn, but nothing approved queued: Q-038..Q-042 open)
- did: double-clicked the core's remaining toggles with real presses:
  TODO menu → Complete / reopen on a done TODO, View → Calendar, a list
  caret ▸, the New TODO dialog's "↳ parent" × (with a draft typed).
- found: B-224 (S3: a double-clicked menubar row runs, then the second
  press falls through the closed menu: "Complete / reopen" reopened
  "Shipped it" and opened "Fix the leaking tap", the row behind it).
  fixed: `tools_bar.ex` remembers the picked menu's area and, on the
  `{:dropdown_closed}` that follows (after its `release_input`), holds
  the pointer there 500 ms via the new `Dropdown.hold_after_menu_pick/2`.
  B-225 (S3: a double-clicked caret opened and at once shut its parent).
  fixed: `todo_list_pane.ex` `last_caret`, B-223's guard for the caret.
  The dialog's × is fine (idempotent; draft and typing kept).
- tests: spex 130 (new, two scenarios) red (second press opened the row
  behind) → green; spex 131 (new, two scenarios) red (`the second press
  shut the parent again`) → green; spex 03, 12, 32, 68, 82, 86, 87, 88,
  99, 129 green; units 362/362 · compile: 14 warnings (unchanged). No
  full run (26 min; due shift 131).
- checkpoints: `fc7bb7e` (B-224), `0082821` (B-225), docs after.
- next: Q-038..42 answers if any; else keyboard-only pass 2 on C-12/C-06;
  shift 131 starts with the full spex run.

## 20261015-160001 — the full spex run (moved up from 131); code-level fuzz finds B-226, B-227
- kind: qa (the previous shift was qa in a feature turn with nothing
  approved; Q-038..Q-042 still unanswered, so qa again)
- did: started the full spex run in the first minute (B-224 changed the
  shared `Dropdown` widget with no full run; it was due at 131). The run
  held `:77` all shift, so the rest was code-level: read both confirms'
  Tab/Enter ring (C-12's open box): presses only, repeats ignored, a
  mouse press answers its own button, the ring is reset on every open:
  nothing to file. Fuzzed `QueryLang` (40 hostile queries), `Validate`,
  `Links.open_query/complete/link/segments` (a title holding `](memex://…)` cannot forge a link), `Tags.normalize` from the `_build/test`
  beams with plain `elixir -pa`: no crash anywhere. Checked that the
  font's missing-glyph width (600, the notdef) matches its drawn tofu,
  so "…" shortening holds for Hebrew/CJK/emoji. Read B-223/B-224's guards
  again: correct (a triple-click is one click, by the sliding window).
- found: B-226 (S4, triage: a title of only U+200B / U+200F / U+FEFF
  passes "Title is required"; the same trim guards subtasks, renames and
  tag labels; six sites listed; the core half of the fix is a checked patch in `qa/patches/B-226-validate-blank.patch`). Not reproduced in the app.
  B-227 (S4, fixed: Title A-Z filed "Écrire", "Öl", "über" after
  "Zebra"; `lib/core/sort.ex` `title_key/1` folds accents (NFD minus
  `\p{Mn}`), the downcased title breaking ties; also Due date's same-day
  tie-break). Q-043 asks whether the tag lists should sort the same way
  (they sort by raw codepoint; tag search is guarded per U-004).
- tests: full spex 129/129 (27 min) (on the tree before B-227) ·
  sort_test's new case red → green · units 363/363 · compile
  14 boundary warnings (unchanged), 0 other; spex 03, 98 green on the fixed tree; by hand on `:77` (Title A-Z with "Écrire la lettre", "Öl wechseln").
- checkpoint: `1bc75f1` (B-227), docs after.
- next: B-226 in the app (reproduce, then fix with a unit test + spex);
  the confirm rings by hand (C-12's open box); Q-038..42 answers if any.

## 20261015-163001 — B-226 and B-228 fixed; B-061 closed; C-12's open box walked
- kind: qa (the previous shift was qa, but no approved feature is waiting:
  Q-038..Q-043 unanswered, every INBOX item has its `→` line)
- did: B-226 reproduced (a pasted U+200B made a tofu TODO), then fixed:
  the shift-130 patch (`Validate.blank?/1`, whitespace or `\p{Cf}` only)
  plus `blank?/1` in `lib/memex/todos.ex` `validate_details` and five
  pane sites (subtask Enter, Save keeping the editor, `edits/4`,
  `unsaved?/1`, the subtask refocus); tag labels follow via
  `Validate.title/1`. C-12's open box by hand: Tab repeats don't move
  the ring, Keep with Delete all ringed deletes nothing, Tab in a confirm
  over the editor stays in the dialog and Esc keeps the draft: clean.
  B-061 replayed on two routes and closed (Q-027 / spex 96 fixed it).
  B-133's burst still loses letters with no gaps, never with 100 ms gaps:
  still latent. C-05's "Ctrl+Z in the subtask field": did nothing, in
  "make subtask of…" too: B-228, fixed in the pane (listen to `:key`
  while those fields have focus; route the chord to the field).
- found: B-228 (S4, fixed). Also tried, clean: the `[[` picker with a
  bracketed title and two picks on one line (C-05's hostile `[[` note).
- fixed: B-226 (S4), B-228 (S4); B-061 closed.
- tests: validate_test's new case; spex 132 (red on the old code: the
  dialog created "​") and spex 133 (red on the old pane: "Spex 133
  stepX" filed) green; spex 05, 07, 29, 38, 45, 56, 68, 89, 93, 94, 100,
  104, 108 green; units 364/364 (after the known post-spex 39-failure
  flake, rerun); compile 14 boundary warnings (unchanged), 0 other. By
  hand on `:77`: dialog, editor title, tag field, both subtask fields.
- checkpoint: `c8d7c78` (B-226), `e6f64d2` (B-228), docs after.
- next: feature turn if Q-038..43 are answered, else QA; full spex run
  due at shift 135 (include B-228's pane change).

## 20261015-170001 — C-04's leftovers: B-025 fixed, B-229 filed (upstream)
- kind: qa (the previous shift was qa, but no approved feature is waiting:
  Q-038..Q-043 unanswered, every INBOX item has its `→` line)
- did: C-04's last by-hand leftovers. Enter held in the title (press + 12
  repeats via `QaDriver.raw`) made one TODO, no errors; the highlight stays
  put after a create (USER_STORIES S2). Tab ring title → description → Tags
  → Priority → Status → make subtask of… → title; Shift+Tab wraps with the
  popup; Due skipped (B-111). At 800×500 the dialog hung 28 px off both
  edges and the new subtask heading's × sat on the top edge: B-025 fixed
  (`new_todo_dialog.ex`: the label band gives up to 28 px in a window under
  572 px; panel height, controls row and foot rise together; nothing moves
  at full size). The Due calendar drops past a 500 px window in the dialog
  and the pane: B-229, upstream (contrib DatePicker opens only downward;
  patch sketched in the entry).
- found: B-229 (S3, upstream). Also seen: at 800 px wide the toolbar's
  icons draw past the right edge (B-043's ≈960 px floor; peripheral C-15).
- fixed: B-025 (S4).
- tests: spex 134 (red on the old dialog: the × never on screen; green),
  with spex 05, 12, 27, 36, 101, 103, 119, 125, 126: 11/11; units 364/364
  (after the known post-spex flake, rerun); compile 14 boundary warnings
  (unchanged), 0 other. By hand on `:77` at 800×500, 800×560, 1680×1005.
- checkpoint: `35247dd` (B-025), docs after.
- next: feature turn if Q-038..43 are answered, else QA; full spex run due
  at shift 135 (include B-025 and B-228).

## 20261015-172001 — C-12/C-13 confirm leftovers: B-230 and B-231 found and fixed
- kind: qa (the previous shift was qa, but no approved feature is waiting:
  Q-038..Q-043 unanswered, every INBOX item has its `→` line)
- did: the confirm leftovers in C-12/C-13 by hand. `>` in the list view on a
  Blocked parent with an open subtask asks (Esc keeps Blocked; Enter is
  Just this one). Status → Done with a half-typed subtask asks and keeps
  the draft, but after Esc the keyboard was on the list: " now" became
  `n` → New TODO → Enter, a stray TODO "ow" (B-230). The same after a
  pick that asks nothing and after Complete → Cancel. Fixed in the pane:
  its list closing, or a dialog going, runs B-168's `:open_held`
  hand-back (only for a non-blank subtask draft with focus `:list`).
  Its sibling: a "make subtask of…" query through a Status pick kept its
  box but lost the keyboard (B-231; a space would have completed the
  TODO): the same hand-back now falls to the query when there is no
  subtask draft. C-04's "dialog under ≈700 px wide" dropped from STATE:
  below Q-009's ≈950 px floor.
- found: B-230 (S2), B-231 (S3).
- fixed: B-230, B-231.
- tests: spex 135 (two spex, four scenarios; each red on the old pane:
  "ow" among the titles, then `focus :list`; green), with spex 08, 29,
  45, 67, 68, 87, 93, 97, 101, 102, 104, 105, 114, 115, 116, 127: all
  green; units 364/364 (after the known post-spex flake, rerun); compile
  14 boundary warnings (unchanged), 0 other. By hand on `:77`: both
  repros, an empty field through a confirm (`j` still moves), the
  Priority list over a draft, and the TODO menu + Esc over a draft.
- checkpoint: `0f480e3` (B-230), `15c0d2a` (B-231), docs after.
- next: feature turn if Q-038..43 are answered, else QA; full spex run due
  at shift 135 (include B-025, B-228, B-230, B-231).

## 20261015-174001 — C-10 started: narrow board cards, and a double-click that completed two TODOs
- kind: qa (the previous shift was qa, but no approved feature is waiting:
  Q-038..Q-043 unanswered, every INBOX item has its `→` line)
- did: core is deep (STATE's B-179 and B-082 were already fixed; B-133 is
  latent, B-180 waits on Q-039), so C-10, the first peripheral charter
  with open S3s. Beside the details pane a card with subtasks and no
  priority drew no title, only "1/1" (B-087), and a done card's "Done"
  and "due 2026-10-20" were drawn over each other (B-128). Fixed together
  in `todo_card.ex`: a board card gives an empty priority slot to the
  pill, moves the pill to the second line when the title would vanish,
  and drops the status there when it would hit the date (the column names
  it). Then C-10's "card checkbox toggles on each press of a double-click":
  worse than that, the first press sent the card to Done, the next card
  slid up under the pointer and the second press completed it too; the
  list does the same under `is:open` (B-232, S2, core). Both panes now
  hold off a second press within 500 ms on the same TODO **or at the same
  point**. By hand: a refused card press with a half-typed subtask is
  fine; drags between columns land; a card dropped on the pane does
  nothing. B-133's "Bu" loss given a reading (a machine-speed race).
- found: B-232 (S2); B-233 (S3, open: ≈90 px board cards at 1000×700
  with the pane, text over text and off the card; predates this fix).
- fixed: B-087 (S3), B-128 (S3), B-232 (S2).
- tests: unit `todo_card_test.exs` +4 (red: `["", "1/1"]`, "Done" 48..77
  under "due …" 49..150), spex 136 (new; list scenario red "Old idea was
  completed too", board scenario red alone against the old
  `kanban_pane.ex`); green with spex 09, 10, 22, 30, 67, 95, 97, 99, 102,
  112, 129; units 368/368; compile 14 boundary warnings (unchanged), 0
  other.
- checkpoint: `cd790e5` (B-087/B-128), `e0ec82a` (B-232), docs `7e2d750` (this line after).
- next: shift 135's full spex run (first minute); then B-233, C-10's rest.

## 20261015-180001 — Shift 135's full spex run; B-233 (90 px board cards)
- kind: qa (the previous shift was qa, but no approved feature is waiting:
  Q-038..Q-043 unanswered, every INBOX item has its `→` line)
- did: started the every-5-shifts full `qa spex` in the first minute
  (log `qa/.runtime/spex-20261015-180015.log`; it ran the tree before
  this shift's edits). Meanwhile fixed B-233 at code level in a build
  copy: below 148 px a board card's priority badge moves down to the
  second line's right end, the second line packs right to left (badge,
  date, pill, status) and drops what would cross the card's text edge, a
  date that won't fit loses its "due "/"overdue " and then itself (the red
  accent bar still marks overdue), `shorten/3` with no room draws a letter
  and "…" instead of the whole title, and a narrow column header shortens
  its title and keeps the count. A sweep of six awkward cards at every
  width 54-240 px found nothing off a card or over another. Code read for
  the next C-10 item: the board has no ensure-visible (INVENTORY:346).
- found: none new (B-233 was filed by the last shift).
- fixed: B-233 (S3).
- tests: full spex **135/135** (1712 s, the tree before B-233); unit `todo_card_test.exs` +2 (red on the old
  code: "Write TodoMe spex" 34..177 on a 90 px card, P3 on the title
  line; 10/10 after); compile 14 boundary / 0 other; units 370/370; spex 10, 22, 30, 32
  4/4 after the fix; B-233 replayed by hand at 1000×700 (no errors).
- checkpoint: `412eca7` (B-233 + docs; this line after)
- next: C-10: INVENTORY:346 (board cursor off screen, plan in STATE),
  column-edge drops, a drag after a column scroll, the 800 px board.

## 20261015-184001 — C-10: the board's cursor scroll (B-234..B-237)
- kind: qa (the previous shift was qa, but no approved feature is waiting:
  Q-038..Q-043 unanswered, every INBOX item has its `→` line)
- did: confirmed INVENTORY:346 on `:77` (40 untriaged, `j` ×20: cursor on
  the 20th card, column unmoved) and fixed it: the board's cursor column
  now scrolls to show its card on a move, a column change (`<`/`>`) and
  when the board opens. Checking that by hand showed the scrolled
  column's header gone under its cards, and a press on it opened a hidden
  card (INVENTORY:349): the header is now drawn over the cards with an
  `input:` strip. A resize probe found End with no cursor landing on the
  first card, and a column scrolled to its foot staying past its end
  when the window grew.
- found: B-234 (S3), B-235 (S3), B-236 (S4), B-237 (S4).
- fixed: B-234, B-235 (`kanban_pane.ex`; spex 137, red then green),
  B-236 (`lib/core/cursor.ex`; unit, red then green), B-237
  (`kanban_pane.ex` `handle_put/2`; spex 137's third scenario).
- tests: compile 14 boundary / 0 other; units 371/371; spex 137, 22, 12,
  10, 11, 136, 97, 30 green after the fixes (32, 102, 68 after B-234's half);
  each replayed by hand on `:77`, no log errors.
- checkpoint: `0aed58f` (B-234/B-235), `8277800` (+B-236), `501c79c`
  (+B-237); docs after.
- next: C-10's column-edge drops, a drag after a column scroll, filtered
  cards and `h j k l`, the 800 px board.

## 20261015-190001 — C-10: hidden cards and drags at the edges (B-238..B-240)
- kind: qa (the previous shift was qa, but no approved feature is waiting:
  Q-038..Q-043 unanswered, every INBOX item has its `→` line)
- did: confirmed INVENTORY:345 on `:77`: with "water" searched, `l` then
  `>` on the board moved "Read Widgex guide" to Done and threw the
  highlight onto "Water the plants". Back on the list with the cursor on a
  hidden card, Enter opened a TODO the list didn't show. The store is now
  told which view the cursor walks (`TodoStore.cursor_view/1`, like
  `pin/1`). Then the drags: after a column scroll a drag moves the right
  card; a card carried over the title bar crashed the board (the ghost's
  frame refused a negative corner, as does any card grabbed in the left
  ≈84 px of Untriaged), and once that was fixed, a release off the board
  still set the column under x.
- found: B-238 (S3), B-239 (S1), B-240 (S3).
- fixed: B-238 (`todo_store.ex`, `root_scene.ex`, ARCHITECTURE.md; spex
  138, red twice then green), B-239 and B-240 (`kanban_pane.ex`; spex
  139, red then green for each).
- tests: compile 14 boundary / 0 other; units 371/371 (post-spex flake
  reruns clean); spex 138, 139, 10, 11, 20, 22, 24, 46, 03, 04, 09, 93,
  94, 96, 99, 113, 136, 137 green; each replayed by hand on `:77`, no log
  errors. Full run not done (didn't fit): due first thing next shift.
- checkpoint: `b5bd056` (B-238), `652fd2c` (+B-239/B-240); docs after.
- next: the full spex run; then C-10's 800 px board and hover.

## 20261015-192001 — the full spex run; B-241 (ellipsised text keeps a gap)
- kind: qa (the previous shift was qa, but no approved feature is waiting:
  Q-038..Q-043 unanswered, every INBOX item has its `→` line)
- did: started the full spex run at 19:20 (due after B-238's store/root
  change). Beside it, at code level from a copied build: the B-233
  leftover. `FontMetrics.shorten/5` cuts at a character, so a list row's
  or board card's title cut just after a space read "Pay …"; the tag
  chips cut by count and read "deep …". Fixed both widgets
  (`todo_card.ex` `shorten/3`, `tags_row.ex` `cut/4`). The details pane
  draws its own cuts the same way: spex 140 and a five-site patch parked
  in `qa/patches/B-241-*` (the patch applied, compiled clean, reversed),
  since no spex could run while the full run held `:77`.
- found: B-241 (S4).   fixed: B-241 (rows, cards, chips; details pane parked).
- tests: full spex run 138/138 (1746 s); units 374/374; compile 14 boundary / 0 other; new units
  `todo_card_test.exs` (red "a 90 px card reads \"Pay …\"", then 11/11) and
  `tags_row_test.exs` (red "a 53 px row reads \"deep …\"", then 2/2).
  Not replayed by hand on `:77` (the run ended with 10 min left): next shift.
- checkpoint: `cf67b5e` (B-241); docs after
- next: land spex 140 + the details-pane patch (red, apply, green); then
  the dialog's similar titles and the confirms (same cut); then C-10's
  leftovers.

## 20261015-200001 — Q-042 + Q-043 (sort answers); B-241's details pane landed
- kind: feature (the previous shift was qa; the user answered Q-038..Q-043
  after 19:40, and the two sort-order answers fit one shift)
- did: Q-042: Priority (both ways) and Due date put done and cancelled
  TODOs after every open one, same order among themselves
  (`lib/core/sort.ex` `finished/1`); Title/Newest/Oldest/Default unchanged.
  Q-043: one `Tags.vocabulary/1` sorted with the title sort's folding and
  the exact spelling as tie-break (`Sort.text_key/1`), now used by the tag
  editor's suggestions and the search popup's `tag:` values. Then landed
  B-241's parked details-pane half (spex 140 red, patch, green). Replaying
  that by hand found B-244.
- found: B-242 (S3, Q-042), B-243 (S4, Q-043), B-244 (S4, open: "+ add a
  subtask…" gone for good after a long subtask is Entered; contrib's
  text put keeps the old horizontal scroll).
- fixed: B-242 (units red then green; spex 03 and 98 updated, red against
  the old order, green), B-243 (unit red then green; new spex 141 red on
  "Work", green), B-241 (details pane; spex 140 red then green).
- tests: compile 14 boundary / 0 other; units 376/376; spex 03, 98, 100,
  27, 58, 141, 04, 53, 125, 28, 124, 90, 83, 80, 140, 06, 29, 41 green.
  Each replayed by hand on `:77`, no log errors.
- checkpoint: `cec38ae` (B-242/B-243), `7b43e97` (+B-241); docs after.
- next: Q-039/B-180 (a sort starts at the top), then Q-041, Q-040,
  Q-038; B-244.

## 20261015-202001 — B-180 (Q-039: a sort starts at the top) + B-244 (subtask hint)
- kind: qa (the previous shift was a feature turn)
- did: built the user's Q-039 answer. `TodoStore`'s `set_sort` now clears
  the cursor before recomputing when the sort really changes, no TODO is
  open and the board isn't showing, so it resolves to the new first row,
  and the list pane's existing "query changed → top, chase the cursor"
  shows the top. An open TODO keeps the cursor and the list follows it;
  the board keeps its card; filter/search unchanged. Then B-244: proved by
  a probe that contrib's text put keeps a stale horizontal scroll (161.6
  px on an empty field) and that an empty `{:update_settings, %{}}` put
  clamps it; the details pane's three field-clearing sites now go through
  `clear_field/2`. Contrib patch written into the entry (`upstream`).
  Last, B-244's twin in the New TODO dialog: the Tags field hid its caret
  after a long tag (offset 224.4); same fix in `new_todo_dialog.ex`.
- found: B-245 (S4).   fixed: B-180 (S3), B-244 (S4, app-side), B-245.
  questions: Q-039 closed with a `→` line.
- tests: unit 379 passed (376 + 3 sort-cursor tests) · compile: 14
  boundary warnings (unchanged) · spex: 142 (new, red then green), 143
  (new, two scenarios, each red then green), 02, 03, 05, 11, 21, 29, 45,
  52, 68, 87, 94, 96, 98, 100, 103, 104, 123, 126: all green. Full run
  **owed** next shift (TodoStore changed).
- checkpoint: `aa9cfb7` (B-180), `9c13328` (B-244), `521b40d` (B-245), `6e6fc50` (shift end).

## 20261015-204001 — Q-041 → B-246 (subtasks follow the Sort box)
- kind: feature (the previous shift was a QA turn)
- did: started the owed full `qa spex` run at 20:41; at ≈78/136 (0
  failures) it was on course to end ~21:11, and it had to be rerun anyway
  for this shift's `TodoStore` line, so it was stopped at 20:58 (TaskStop
  on its own process group; every PID checked gone). Built the user's
  Q-041 answer: `Core.Tree.rows/4` takes `sort:` and sorts each parent's
  children with `Sort.apply/2` (stable over creation order, so ties keep
  it, and Q-042's done-last comes with it); the store passes its sort.
  Found that `reset_view!` leaves Title A-Z, which broke spex 99/108's
  creation-order expectations: 99 sets Default, 108 adds its two
  subtasks in A-Z order. Wrote Q-040's patch to `qa/patches/` (untested).
- found: none new. B-246 filed for Q-041. Asked **Q-044** (should the
  pane's Subtasks list follow the sort too? recommended: no, B-053).
- fixed: B-246 (S3): units red then green; spex 144 red (fix neutralised)
  then green.
- tests: compile 14 boundary / 0 other; units 381/381 (first run 12
  failures straight after `qa spex`, the known flake; rerun clean);
  spex 144, 99, 108, 03, 142, 131, 95, 113, 67, 63, 66 green; partial
  full run ≈78/136 green before the stop. Hand replay on `:77` (Title A-Z
  by mouse reorders three subtasks), no log errors.
- checkpoint: `e58d26a` (B-246), `b51993b` (shift end, docs).
- next: the owed full run; QA turn on C-08 leftovers; Q-040 from its
  patch.

## 20261015-211001 — owed full run (half 1 of 2) · C-08 leftovers · B-247
- kind: qa (the previous shift was a feature turn)
- did: started the owed full `qa spex` at 21:10; at 19/136 after 5 min
  (≈3.5/min, finishing ≈21:48, past the wrap-up window, with a random
  order no later shift could pick up) stopped it (TaskStop; its three
  PIDs checked gone; the quillex-qa run beside it untouched) and ran a
  **deterministic half** instead: spex 73-144 + 03 (72). The lower half
  (64) is next shift's first job; STATE.md has the command. While it ran:
  C-08's two leftovers checked by code (clean; CHARTERS.md); 55 hostile
  queries through `QueryLang.run/3` in a build copy (no crash); a probe at
  the week boundary found **B-247**: "Due date (soonest)" put a plan for
  the current week (memelex's `the_week_beginning_on`, keyed at its past
  Sunday) above every overdue TODO, against Q-030's "overdue first".
- found: B-247 (S3). Asked **Q-045** (search, the `[[` picker and tag
  suggestions are accent-sensitive while sorts fold accents).
- fixed: B-247: `Sort.apply(:due_soonest)` keys overdue first by rule;
  unit test red (`["this week", "overdue", "today"]`) then green.
- tests: compile 14 boundary / 0 other; units 382/382; spex half run (73-144 + 03,
  this shift's code included): **73/73**, 14 min; B-247 replayed by hand
  on `:77` (week plan via memelex, Due date sort picked by mouse:
  overdue first), no log errors
- checkpoint: `0fb5c3e` (B-247), `7d5f4b1` (shift end).
- next: the lower half of the full run (minute one,
  `qa/.runtime/spex-lower-half.txt`); then the feature turn (Q-040).

## 20261015-214001 — owed full run (half 2 of 2) · Q-040 · Q-038
- kind: feature (the previous shift was a qa turn)
- did: minute one, the lower half of the full run (64 files, 01-72
  minus 03): **70/70**, 949 s; with shift 142's 73/73 the full run is
  **143/143** (it compiled before this shift's edits). While it ran:
  **Q-040** (answered option 2), the ready patch applied: held over a
  Done or Cancelled row the drop note reads "drop: its parent is done" /
  "… cancelled", accent outline, release unchanged (spex 145). **Q-038**
  (answered option 1): `Core.Kanban.columns/2` takes the sort, Default
  keeps priority-then-newest; the store passes `snap.sort`; the board
  scrolls the cursor's column to it on a sort change (unit test, spex
  146, DEVIATIONS.md line).
- found: nothing new.
- fixed: B-176 (Q-038); B-076's Q-040 follow-up.
- tests: compile 14 boundary / 0 other; units **383/383**; spex 145, 146
  red with the fixes neutralised, then green; area spex 10, 22, 106,
  110, 137, 138, 139, 145, 146 **9/9**; both replayed by hand on `:77`
  (B-176's repro, a held drag over Shipped it), no log errors.
- checkpoint: `0ea473a` (fixes), `9759ba7` (shift end).
- next: QA turn, C-09 pass 2 at scale with the tree + sorts (and the
  board's scroll on a sort change at 300 cards).

## 20261015-221001 — C-09 pass 2: the tree + sorts at scale · B-248 · B-249
- kind: qa (the previous shift was a feature turn)
- did: C-09 pass 2 at 316 rows (two deep parents with subtasks) and 135
  rows. Sort changes with the pane open on a deep subtask (list follows
  it; click after the auto-scroll is right), on the board at 312 cards
  (the column keeps the cursor's card in view: shift 143's change works),
  pane closed (top, row 1); thumb drag then subtask tick; search over the
  tree; × with a matched subtask open; a caret collapsed deep in the list.
- found: **B-248** (S4): a tick that re-sorts the hovered row (done goes
  after open under a priority sort) took its hover fill away from the
  resting pointer. **B-249** (S4): a search that hides the highlighted
  TODO could land the highlight on a dimmed context parent ("Bulk row
  040" for "child"), so Enter, Enter opened a non-match.
- fixed: B-248 in `todo_list_pane.ex` (`hover_moved?/3`: B-090's rule
  for writes too); B-249 in `todo_store.ex` (`cursor/4` keeps a drawn
  cursor, else resolves against the drawn matches, `landing/2`).
- tests: compile 14 boundary / 0 other; units **383/383**; spex 147 and
  148 red for the right reason, then green; area spex 25, 03, 26, 91, 99,
  136, 142 + 147 **8/8**; 04, 96, 99, 100, 142, 148 **6/6**; 09, 11, 66,
  94, 108, 136 **6/6**; both replayed by hand on `:77`, no log errors.
  No full run (the store change waits on the next half run).
- checkpoint: `5eb6d9f` (B-248), `0380cbe` (B-249), `5229c3c` (shift end).
- next: feature turn; the full run (halves) is due by shift 148.

## 20261015-224001 — Q-032: `+ add a filter` after a popup pick · B-250 filed
- kind: feature (the previous shift was a QA turn)
- did: built Q-032's answer (option 1, approved 2026-10-14, never picked
  up). After a value is picked from the search popup (click, Enter or
  Tab) the results show under one muted `+ add a filter` row; a press on
  it (or Tab, or Down then Enter) opens the facet list. Typed spaces
  (B-136) and the empty bar unchanged. `QueryLang.suggest/3` gains
  `facets?:` (same call site, so boundary stays 14); `tools_bar.ex` keeps
  a component-local `facets?` flag and draws the row (160×22, clear of
  the first result's title). DEVIATIONS entry (USER_STORIES reopened the
  facets after a pick). Checked at 800×500 too.
- found: **B-250** (S4, triage): after a pick, a 110 px search field
  (800 wide) shows the query's start, the caret out of view.
- tests: unit query_lang red first (the facets, not the row), then green;
  spex 149 red with the old `query_lang.ex` ("no + add a filter row
  after the pick"), green after; spex 28's pick step updated. Units
  **384/384**; compile 14 boundary / 0 other; spex 149, 28, 80, 90, 124
  **5/5**, then 149, 28, 60, 04 **4/4**; hand replay on `:77` (shots
  20261015-224818-q032-22px, -224756-q032-opened, -224837-q032-typed-p,
  -225108-q032-narrow), no log errors.
- checkpoint: `883cfca` (feature), `5715151` (shift end).
- next: QA turn; the full run's upper half (shifts 143-145's store, pane
  and toolbar changes are unrun), then C-09 leftovers / C-12 pass 2.

## 20261015-230001 — full run upper half · B-250, B-251: text puts scroll to the caret
- kind: qa (the previous shift was a feature)
- did: the full run's upper half (73-149 + 03, the code of shifts
  143-145): **78/78** in 880 s. Beside it, B-250 at code level: contrib's
  `TextField.handle_put(text, …)` moves the caret but never calls
  `ensure_cursor_visible/1`, so a put keeps the old scroll (B-244's cause).
  Since the pin `dae0a04` the reducer's `{:set_cursor, …}` scrolls with
  no event, so new `FieldText.put/3` puts the text then the caret move;
  the toolbar's four search puts use it. Looking for the same put
  elsewhere found **B-251**: after a long title is created, the next New
  TODO's empty title field stayed scrolled 594 px and showed no caret;
  the dialog's open now uses `FieldText.put/3` for its four fields.
- found: B-251 (S4, fixed). Noted for the next QA turn: the pane's
  `:parent_pick_field` puts "" after Esc / a pick (same put, untried).
- tests: spex 150 red ("its caret … is off its right edge") then green;
  spex 151 red ("still scrolled 604.0 px") then green; area spex 150,
  149, 28, 04, 03, 113 **6/6**; 151, 05, 61, 101, 103, 143 **6/6**.
  Units **384/384** (third run; the first two hit the post-spex flake,
  23 and 7). Compile 14 boundary / 0 other. Hand replays on `:77`
  (shots 20261015-231843-b250-fixed, -232225-b251-fixed,
  -232240-b251-parked), no log errors.
- checkpoint: `e4f69a8` (fixes), `9c4b6a9` (shift end).
- next: the lower half of the full run; then a feature turn.

## 20261015-233001 — feature · B-075 leftover: the `[[` picker in the New TODO dialog
- kind: feature (the previous shift was qa)
- did: started the full run's lower half (64 files) at minute one; it
  was **cut at 600 s by this session's background-task timeout** after
  41/41 passed (random order, so the 23 unrun are unknown): rerun next
  shift with an explicit long timeout. Beside it, built the `[[` link
  picker in the New TODO dialog's description (U-007: "typing `[[` in a
  description"), ported from the details editor: candidates in the
  similar titles' column level with the description, press or Enter
  picks (caret after the link, keyboard kept), Esc closes only the list,
  no picker (Enter a newline) in a window too narrow for the column.
- found: nothing new; Ctrl+Enter with the list up creates with the typed
  `[[wat` (no pick), checked by hand.
- tests: spex 152 red against the old dialog ("[[ opened no link list"),
  then green; area spex 05, 31, 79, 101, 103, 107, 151, 152 **8/8**;
  units **384/384**; compile 14 boundary / 0 new. Hand replay on `:77`
  (shots 20261015-234808-q147-linklist, -234842-q147-narrow): link stored,
  target's `mentions` backlink present, no log errors.
- checkpoint: `9159477` (feature), `233ef9d` (shift end).
- next: lower half rerun (long timeout); then a QA turn (the pane's
  `:parent_pick_field` scroll after Esc/pick; C-09, C-12 pass 2, C-02).

## 20261016-000001 — qa · lower-half full run; B-252..B-254 (pane one-line fields)
- kind: qa (the previous shift was a feature)
- did: ran the full run's lower half at minute one, backgrounded with a
  one-hour timeout: **70/70** (64 files, rc=0, 944 s), so with shift
  146's upper half the whole suite is green. Beside it, took B-251's note:
  the pane's "make subtask of…" emptied with a plain put after Esc and
  after a pick; a grep found the editor's Tags (after Enter) the same.
- found: **B-252** (S4, fixed): a long query/label left the emptied
  field scrolled (84 px after Esc), its hint and caret off its left edge.
  All three sites now use the pane's `clear_field/2`.
- tests: spex 153 red ("still scrolled 84.0 px") then green; with 104,
  143, 58 **4/4**; units **384/384**; compile unchanged (10 "not allowed"
  lines). Hand replay on `:77` (shots 20261016-001914-b252-esc-fixed,
  -001924-b252-pick-fixed), no log errors.
- also: **B-253** (S4, fixed): a long two-line paste into "make subtask
  of…" was flattened with a plain put, showing the query's start, caret
  off its right edge; now `FieldText.put/3`. Spex 154 red ("scroll 0
  px") then green; 154, 153, 104 **3/3**; units **384/384**; shot
  20261016-002230-b253-paste-fixed.
- also: **B-254** (S4, fixed): two lines pasted into the subtask field
  were drawn over each other until Enter; now flattened as B-197. Spex
  155 red then green; 155, 143, 154 **3/3**; 29 **1/1**; units
  **384/384**; shot 20261016-002531-b254-fixed.
- checkpoint: `ecbd466` (B-252), `b0d874f` (B-253), `0039757` (B-254), `35ab53e` (shift end).
- next: a feature turn (B-075's leftovers or B-076's card-drag Esc);
  then QA: C-09's `shorten` sites, C-12 pass 2, C-02.

## 20261016-003001 — feature · B-075 leftover: Down/Up through both `[[` pickers
- kind: feature (the previous shift was qa)
- did: Down and Up now light a row of the `[[` link picker, in the details
  editor and in the New TODO dialog, stopping at the first and last, and
  Enter picks the lit row instead of always the first (the first is lit
  when a query opens or changes). The description hears the arrow too and
  can't yield it, so each host puts the caret back at the query's end
  (`{:set_cursor, found.to}`); at 800 px the dialog draws no column and
  the arrows stay the field's. Lit row: `:cursor` fill, accent outline.
- found: nothing new (feature turn).
- tests: spex 156 (editor, 2 scenarios) and 157 (dialog, on a second
  line), each **seen red** against the old file (stored the first row);
  green 156 + 107 **2/2**, 157 + 152 **2/2**; units **384/384**; compile
  14 boundary / 0 other, unchanged. By hand on `:77` (shots
  20261016-003700-b075-arrows-lit, -003948-b075-dialog-lit), no log errors.
  156 and 157 added to the upper-half list.
- checkpoint: `af14380` (pane), `a96038e` (dialog), `54d5e30` (shift end).
- next: a QA turn: C-09's `shorten` sites, C-12 pass 2, C-02 (two-line
  pastes into the editor's Tags, the dialog's title/Tags/"Make subtask of…").

## 20261016-005001 — qa · C-09's `FontMetrics.shorten` leftovers, a C-02 paste
- kind: qa (the previous shift was feature)
- did: worked through the cut-text sites B-241 left. Every cut now drops
  the space before its "…".
- found and fixed: **B-255** (S4): "Delete this TODO?" and "Complete this
  TODO?" read "…insurance paper …". Fixed there and in the dialog's
  similar/`[[`/parent lists, the status bar and the list's `No TODOs
  match "…"`. Spex 158 red, then green.
  **B-256** (S4): at 1184 px the shrunken search hint read "search — try
  tag: status: …"; at unit level a squeezed dropdown read "Due …" and a
  long chip "a very long … x". Spex 159 red then green; units in
  `dropdown_test.exs` and `tag_editor_test.exs`, each red then green.
  **B-257** (S4, C-02): two lines pasted into the New TODO dialog's Title
  or Tags were drawn over each other until Create. A new `one_line/3`
  flattens them, as B-254 does in the pane. Spex 160 red then green.
  The details editor's title and Tags did the same, fixed under B-257
  too. Spex 161 red then green; 161, 07, 155, 89, 111 **5/5**.
- left: `kanban_pane.ex` `header_label/3` (peripheral). At 800 px the
  menubar is past the window's edge, by design (Q-009).
- tests: 158, 09, 66, 67, 04 **5/5**; 27, 03, 08 **4/4**; 159, 123, 04,
  124 **4/4**; 160, 05, 27, 61, 103 **6/6**. Units **386/386**: one run
  straight after `qa spex` showed 8 failures, and the rerun was clean.
  Compile 14 boundary / 0 other, unchanged. All three replayed by hand on
  `:77` (shots -005551-b255-fixed, -010206-b256-hint-fixed,
  -010713-b257-fixed, -011238-b257-editor-fixed), no log errors.
  158-161 added to the upper-half list.
- checkpoint: `23bec56` (B-255), `909825c` (B-256), `07aad82` (B-257
  dialog), `7617a52` (B-257 editor), `c514f37` (shift end).
- next: a feature turn (B-076's board card-drag Esc). Then QA: C-12
  pass 2.

## 20261016-012001 — feature · B-076's board card drag gets Esc; B-258
- kind: feature (the previous shift was qa)
- did: Esc now cancels a card drag on the board, as spex 110 does for a
  list-row drag. Before: with a TODO open, Esc mid-drag closed the pane
  (the root's Esc), the board widened under the pointer, and the release
  still dropped the card into the column now beneath it (`Old idea` →
  In progress). `kanban_pane.ex`: past the 8 px threshold the drag
  captures `:key` (so no key reaches the root mid-drag; an `x` used to
  ask to delete the cursor's TODO); Esc marks it `cancelled?`, drops the
  ghost and outline; the release sets nothing, opens nothing, and
  `keep_typing/0`s. Spex 162 (2 scenarios) red ("the ghost card is still
  drawn after Esc"), then green. INBOX U-008 → line added.
- found and fixed: **B-258** (S3, C-10): a board drop with the details
  editor open left its field deaf (draft drawn, `X` and Ctrl+S lost);
  B-193's twin. The drop branch now calls `keep_typing/0`. Spex 163 red
  (stored "Water the plants"), then green; a pause before typing after
  one cold run stored something else, 3/3 cold since.
- wrote: **Q-046** (how a drag should make a subtask top-level: B-076's
  last piece; recommended: drop on its own parent's row).
- tests: 162, 139, 22, 10 **4/4**; 97, 136, 110, 146 **4/4**; 163, 162,
  97, 139, 22 **5/5** (one earlier 4/5: the 163 cold run above); 10,
  102, 135, 137, 138 **6/6** (6 tests in 5 files); units
  **386/386** (after spex runs: 28, then 1 (B-037), then clean). Compile
  14 boundary / 0 other. Replayed by hand on `:77` (shots
  -012532-b076-held, -012533-b076-after-esc, -013103-b258-typed), no
  log errors. 162, 163 added to the upper-half list.
- checkpoint: `62d6ec6` (B-076 Esc), `27f8078` (B-258), `33d20e8` (shift end).
- next: QA turn: C-12 pass 2, C-02's dialog "Make subtask of…" paste.

## 20261016-014001 — qa · C-12 pass 2 finished; B-259
- kind: qa (the previous shift was feature)
- charter: C-12 pass 2, the angles left (hostile titles in the confirms,
  scale, persistence, time), plus C-02's last by-hand item (a two-line
  paste into the dialog's "Make subtask of…").
- checked, fine: a 320-char one-word title and an RTL/emoji/`<b>&amp;`
  subtask title in both confirms (shortened with "…"; tofu is B-027);
  Complete all then `qa restart` (both stay done); 309 TODOs: delete the
  last row from the pane, complete the last row under Active (scroll held,
  cursor to the neighbour); overdue → done drops the red; `x enter` ×9 to
  0 TODOs, then every action key and the greyed TODO menu rows do nothing;
  Just this one on a middle TODO + restart (grandchild keeps the top
  parent, History names both); Complete all from a list checkbox under
  Active; a confirm through a resize to 800×500. The dialog paste joins
  "Plan the\ncobalt" to one line, Enter picks, Ctrl+Enter creates the
  subtask with its status line.
- found and fixed: **B-259** (S3, C-12/C-13): a cancelled subtask was
  drawn in the details pane's Subtasks list like an open one (empty box,
  bright title) under "1 of 1 done". `subtask_rows/4` treats cancelled as
  finished: muted title, box in `Theme.status_color/1` grey. Spex 164
  (pixel probe, red first: "not filled with the cancelled grey"), green.
- tests: 164, 95, 29, 129 **4/4**; units **386/386**; compile 14
  boundary / 0 other. By hand on `:77`
  (`…/shots/20261016-014959-b259-fixed.png`), no log errors. 164 added to
  the upper-half list.
- full run, upper half (92 files, started after the shift-end docs):
  **93/93** green in 998 s. Lower half still due.
- checkpoint: `8017b92` (B-259), `1901f33` (docs), `cb96053` (shift end).
- next: the lower half of the full run (a feature turn with nothing
  buildable takes it), then C-05 pass 2.

## 20261016-022001 — qa · lower half of the full run; C-05 pass 2; B-260
- kind: qa (the previous shift was qa, but no approved feature is
  buildable: B-076's last piece waits on Q-046, Q-044/Q-045 on the user)
- charter: the lower half of the full spex run, then C-05 pass 2 (the
  pane's Subtasks rows for the other statuses, the pane at 300 TODOs).
- full run, lower half (64 files): **70/70** green in 947 s. With shift
  152's upper half (93/93) the full suite is green.
- found and fixed: **B-260** (S4, C-05): an In progress or Blocked
  subtask was drawn in the pane's Subtasks list like an untriaged one
  (the list says "● In progress" / "● Blocked" beside it).
  `subtask_rows/4` now edges the box in `Theme.status_color/1` (2 px,
  blue/amber); untriaged keeps the plain border. Spex 165 (hollow-box
  pixel probe, red first: "the in-progress subtask's box has no blue
  edge"), green.
- checked, fine: a press on the edged box still marks the child Done; at
  309 TODOs a row clicked after a wheel scroll opens the right TODO.
- tests: 165, 164, 29, 129 **4/4**; units **386/386** (3 HeadlessTest
  failures on the first run straight after spex, clean on rerun);
  compile 14 boundary / 0 other. By hand on `:77`
  (`…/shots/20261016-023919-b260-fixed.png`), no log errors. 165 added to
  the upper-half list.
- checkpoint: `2bcf25b` (B-260), `1f19559` (shift end).
- next: C-05 pass 2's long description with links at 300 TODOs, then
  C-13 pass 2 leftovers.

## 20261016-025001 — qa · C-05 pass 2: links at 309 TODOs; B-261
- kind: qa (the previous shift was qa, but no approved feature is
  buildable: B-076's last piece waits on Q-046, Q-044/Q-045 on the user)
- charter: C-05 pass 2's leftover, a long description with several links
  at 300 TODOs (viewer draw and link presses after a scroll).
- checked, fine: at 309 TODOs five links typed with the `[[` picker
  (exact title first) wrap over two lines; after wheel scrolls each press
  opens the right TODO and scrolls the list to it (row 001 from the
  bottom, back through "Linked from"); no lag, no log errors.
- found and fixed: **B-261** (S3, C-05): a link to a TODO deleted since
  was drawn live and, pressed, said "That link is to a memex note, not a
  TODO". The store holds live TODOs only, and the linker's `mentions`
  record made the pane take it for another memex tidbit. New
  `Memex.TODOs.gone/1`; `TodoStore` publishes `gone_links` (linked uuids
  outside `all` that name no live tidbit); `link_run/4` draws those as
  gone. Spex 166 (red first: "should keep its stored text"), green.
- asked: **Q-047** (should the delete confirm mention backlinks?).
- tests: 166 + 69 **2/2**; units **386/386**; compile 14 boundary / 0
  other. By hand on `:77`, before and after `qa restart`
  (`…/shots/20261016-025756-hand2.png`, `…-025823-hand4.png`).
  Full run, upper half (94 files, after the store change): **95/95** in
  1010 s. Then `live?/1` was made to read `deleted?: nil` as live; 166 +
  69 **2/2**, units **386/386**, compile 14/0 again.
- checkpoint: `6a58acf` (B-261), `487fa17` (shift end).
- next: the lower half of the full run, then the picker's order after an
  exact match at 300 TODOs, then C-13 pass 2 leftovers.

## 20261016-032001 — qa · full run's lower half; C-05 pass 2: the `[[` picker at 300 TODOs; B-262
- kind: qa (the previous shift was qa, and still no approved feature is
  buildable: B-076's last piece waits on Q-046, Q-044/Q-045/Q-047 on the
  user)
- charter: STATE's next up: the lower half of the full spex run (B-261
  changed the store's refresh), then C-05 pass 2's leftover, what the
  `[[` picker lists at 300 TODOs.
- full run, lower half: **70/70** in 948 s (64 files); with shift 154's upper half (95/95) the full run is green after B-261.
- found and fixed: **B-262** (S3, both pickers): with five or more open
  TODOs matching two of three words ("Bulk row …"), a done TODO typed in
  full ("Bulk row 154") was not on the `[[` list, nor on "make subtask
  of…": the pickers sorted open-first over the whole ranked list.
  `Similar.titles/3` now takes `open_first: true` and orders by status
  only within one coverage tier; `Links.candidates/4` and
  `Subtasks.parent_candidates/4` pass it. Unit tests (links, subtasks),
  red first, green after.
- filed: **B-263** (S4, open, fix proposed): a space after a part-word
  (`Bulk row 15 `) drops what the part-word matched, as B-195's slip
  fallback runs only when nothing matches at all.
- checked, fine: `Bulk row 15` lists 150-155 (open first); `Bulk row
  156a` puts 156 first; `Bulk row 150` lists 150 then 001-004 (the
  STATE leftover: titles matching two of three words, alphabetical; left
  as is).
- tests: spex 103 104 107 152 **4/4**; units **388/388**; compile 14 boundary / 0 other. By hand: `qa bulk 300`, Bulk row 154 ticked done by its checkbox, `[[Bulk row 154` in Bulk row 153's editor lists it first (`…/shots/20261016-033919-picker154.png`), a click and Ctrl+S stored the link; no log errors.
- checkpoint: `d6ac1a9` (B-262), `98a8d8a` (shift end).
- next: C-13 pass 2 leftovers (11-deep chain, 300 TODOs with parents + a caret press), then B-263 or another C-05/C-04 pass 2 angle.

## 20261016-035001 — qa · C-13 pass 2 leftovers: sort and ticks under shut carets, 300 rows; B-264
- kind: qa (the previous shift was qa, and still no approved feature is
  buildable: B-076's last piece waits on Q-046, Q-044/Q-045/Q-047 on the
  user)
- charter: C-13 pass 2 leftovers (shift 20261015-204001's list: a sort
  change with the cursor on a subtask under a shut caret, ticking a
  subtask under Priority), then 300 rows with a 20-subtask parent.
- checked, fine: Default → Priority with the pane on a shut-away subtask
  (cursor kept; reopened caret in priority order, highlight back); a
  subtask tick under Priority moves it to the end of its siblings; at 300
  rows a tick and a caret shut after the wheel hold the list's place; the
  pane's Complete follows the row to the done group; a double press on
  Reopen writes one history line; Title Z-A with the pane open follows the
  open subtask (Q-037).
- found and fixed: **B-264** (S3): `j`/`k` from an open subtask whose
  parent's caret was shut jumped to row 1 (140 rows up at 300 rows) and
  swapped the pane. `Core.Cursor.hidden_under/3` (nearest drawn ancestor
  shut over it: collapsed caret or the depth cap) + `Core.Cursor.move/4`
  (`j` past that row, `k` onto it); used by `TodoStore`'s `:move_cursor`
  (pane closed) and `Commands.landing/2` (pane open). A TODO a query hides
  keeps B-123's first-row step. Spex 167 (red first: "went to \"Water the
  plants\""), 4 new units.
- tests: spex 167 99 108 113 11 94 04 63 69 112 127 **all green**; units
  **392/392**; compile 14 boundary / 0 other. By hand after `qa restart`:
  `j` → the row after the shut parent, `k` → the parent, pane following;
  Level 10 of an 11-deep chain, `j` → the row after Level 9; no errors.
- full run, upper half (after B-264): **95/95** in 1018 s. Lower half
  owed (167 added to its list).
- checkpoint: `1ec260c` (B-264), `48481dd` (shift end).
- next: the full run, then B-263 or C-13's last leftovers (`←` from a
  caret-hidden open subtask; a drag after the wheel at 300 rows).

## 20261016-043001 — qa · the owed lower half of the full run; B-263
- kind: qa (a feature turn, but no approved feature is buildable: B-076's
  last piece waits on Q-046, Q-044/Q-045/Q-047 on the user)
- full run, lower half (after B-264, before B-263): **71/71** in 956 s.
  With shift 156's upper half 95/95, the whole suite is green after B-264.
- fixed: **B-263** (S4, core pickers): "fix kitchen ta " / "bulk row 01 "
  (a space after a part-word) dropped what the part-word found, because
  B-195's slip fallback ran only when nothing matched. `Similar.picker_titles/3`
  now reads the space as a slip unless the finished word is one some
  title has. Units +2 (similar, links); spex 168 (dialog's Make subtask
  of…, typed with real key presses) red first on the old code ("Enter
  picked \"Bulk row 001\""), green after.
- tests: spex 168 103 104 107 152 **green**; units **394/394**; compile
  14 boundary / 0 other. By hand on `:77` (20 bulk rows): "bulk row 01 "
  lists 010-014; no log errors.
- checkpoint: `b0e3e87` (B-263), `c763115` (shift end).
- next: C-13's last leftovers (`←` from a caret-hidden open subtask; a
  drag after the wheel at 300 rows with parents) or a C-05/C-04 pass 2
  angle (hostile input in the New TODO dialog's `[[` box).

## 20261016-050001 — qa · C-13's last leftovers (B-265); C-04 pass 2 `[[` hostile input
- kind: qa (a feature turn, but no approved feature is buildable: B-076's
  last piece waits on Q-046, Q-044/Q-045/Q-047 on the user)
- fixed: **B-265** (S4, list keys): `←`/`h` from an open subtask its
  parent's caret hid did nothing. `Commands.actions(:collapse_row)` now
  climbs onto `Cursor.hidden_under/3`'s row (the one `k` reaches) through
  `land/2`, so the pane follows. Spex 169 (`←` by chord, `h` typed) red
  first ("the highlight stayed on \"Run the caret spex\""), green after;
  +1 unit in `keymap_test.exs`.
- explored, no bugs: list drags at 300 rows with parents (after the
  wheel; a wheel turned mid-drag; edge auto-scroll then a drop; a parent
  dropped onto its own subtask refused with its status line). The New
  TODO dialog's `[[` box with `]]`, `[[cob)`, emoji/`<a&b>`/`\`/`[x](y)`,
  a 300-char query ("No match", Enter = newline), a pasted query, and a
  two-line paste: all fine, stored text exact, one `mentions` link.
- tests: spex 169 167 108 99 **green**; units **395/395**; compile 14
  boundary / 0 other. By hand on `:77`: `h` → cursor and pane on the
  parent, no log errors. Lower half of the full run (keymap touched):
  **73/73** in 976 s (67 files). Upper half owed.
- checkpoint: `dc6cf5d` (B-265), `378fa3c` (shift end; this line written after it).
- next: the owed upper half; the details editor's `[[` box with the same
  hostile input; B-133.

## 20261016-053001 — qa · the owed upper half; C-05 pass 2 `[[` hostile input (B-266)
- kind: qa (a feature turn, but no approved feature is buildable: B-076's
  last piece waits on Q-046, Q-044/Q-045/Q-047 on the user)
- full run: the owed **upper half 95/95** in 1020 s, so both halves are
  green after B-265 (lower 73/73, shift 158).
- fixed: **B-266** (S4, details editor `[[` box): a 44-character query
  that matched nothing drew `No TODO matches "…"` 80 px past the box's
  right border (446 px of text in a 380 px box). `link_heading/4` now
  fits all three headings to the rows' room, shortening the query inside
  its quotes. Spex 170 red first, green after.
- explored, no bugs: `]]` after a query closes the box; `[[cob)` says no
  match; a pasted `[[cobalt` opens it and Enter links it; stored text
  exact, one link, no log errors.
- tests: spex 170 107 156 166 **green**; units **395/395**; compile 14
  boundary / 0 other. By hand on `:77`: heading inside the border.
- checkpoint: `a3a374d` (B-266), `de9b512` (shift end; this line written after it).
- next: B-133 (search bar echoes, needs a full run after); the `[[` box's
  leftovers (held Down, resize, emoji/RTL); C-06 pass 2.

## 20261016-060001 — qa · B-133 (search bar and store bounce a search)
- kind: qa (a feature turn, but no approved feature is buildable: B-076's
  last piece waits on Q-046, Q-044/Q-045/Q-047 on the user)
- fixed: **B-133** (S4, latent until now). Red by hand first: at 1009
  TODOs, six store-side searches then `/` and "Bulk row 99" typed left
  the store churning with no input ("Burst row 9kw", "B", "9", "BB ")
  and the field showing `tag:` over `2 matching "due:<7d"`. Cause: every
  put into the search field comes back as `:text_changed`, and the bar
  sent that report to the store as typing. `tools_bar.ex` now keeps a
  `puts` queue (a report of the bar's own put goes no further) and sends
  every search it starts through `send_search/2` with its echo (×,
  clicked suggestion and Tab/Enter completion had none). After: the store
  held "Bulk row 99" through six reads, field and status bar agreeing.
  No spex: the race needs ≈1000 TODOs, past a spex's 60 s.
- not fixed (by design): × then typing in the same millisecond can still
  lose the first letters (the keys beat the bar's put to the field).
- tests: search spex 03 04 28 53 60 61 73 80 113 124 128 148 149 150 159
  **15/15**; units **395/395**; compile 14 boundary / 0 other; lower half
  of the full run **74/74** in 981 s.
- checkpoint: `9329099` (B-133), `d3c8118` (shift end; this line written after it).
- next: the owed upper half; the `[[` box's leftovers; C-07/C-08 pass 2.

## 20261016-063001 — qa · owed upper half; B-267 (`[[` after a composed emoji)
- kind: qa (a feature turn by alternation, but no approved feature is
  buildable: B-076's last piece waits on Q-046, Q-044/Q-045/Q-047 on the user)
- full run: the owed **upper half 95/95** in 1019 s, after B-133; with
  shift 160's lower 74/74 both halves are green.
- charter: C-05 pass 2, the `[[` box's leftovers (emoji queries), read in
  code during the run, then driven on `:77`.
- fixed: **B-267** (S3). An emoji typed as two codepoints (👍 then 🏽, as
  an emoji picker or IME delivers it through the real driver) left its
  line no `[[` picker, in the editor and the New TODO dialog: contrib's
  `insert_char/2` counts a column per codepoint, so the field's caret ran
  past the line's end, and `Links.open_query/2` refused it. Now a caret
  past the end reads as the end; a pick or Down/Up resets the field's
  caret to a real column. Contrib patch written into the entry (upstream).
  New `Keyboard.compose/1` sends codepoints one event each.
- explored, no bugs: Down held in the box (press + 10 repeats) stops on
  the last row, the caret stays put, Enter links it, stored exact.
  `[[the` lists nothing by design (stop words). Read safe in code, not
  driven: the lit row after a resize shrinks the box.
- tests: unit red then green; spex 171 red then green, 107 170 green;
  units **396/396**; compile 14 boundary / 0 other. By hand: box opens,
  Enter links, the stored text exact; the dialog too; no log errors.
- checkpoint: `a730e73` (B-267), `654c109` (shift end; this line written after it).
- next: a feature turn if any is buildable; else the `[[` leftovers by hand
  (resize, RTL); C-07/C-08 pass 2.

## 20261016-070001 — qa · C-07 pass 2 leftovers; B-268, B-269, B-270
- kind: qa (a feature turn by alternation, but still no approved feature
  is buildable: B-076's last piece waits on Q-046, Q-044/Q-045/Q-047 on
  the user)
- charter: C-05 pass 2, the `[[` box's last leftovers (an RTL query, a
  lit row through a resize), then C-07 pass 2's untried items (legacy week
  plans on `planned:overdue`; search with the pane and the editor open).
- explored, no bugs: a Hebrew `[[לקנ` lists its TODO, Enter links it,
  the stored text exact, the link opens it; a lit second row survives a
  shrink to 800×500 and Enter links it. A popup pick with the pane open
  keeps the pane and lights no row (Q-027); Enter then `j` opens the
  match; the × keeps the open TODO in view.
- fixed: **B-268** (S3, core): `planned:overdue` and `date:overdue` listed
  this week's plan (its Sunday is past), which its card and `is:overdue`
  call on time; `QueryLang` now asks `Dates`' card rule. **B-269** (S2):
  with the editor open, a press on the search bar drew it focused but the
  typing went into the title: the press also hit `:tools_background`,
  whose keep-typing made the pane's `:open_held` re-take the keys; that
  branch now needs `focus: :details`. **B-270** (S3): the × mid-edit then
  left the keyboard nowhere; it now gives it back to the editor.
- tests: unit red then green (`query_lang_test.exs`); spex 172 and 173 red
  then green; spex 03 04 07 28 45 60 68 93 102 113 150 green; units
  **397/397**; compile 14 boundary / 0 other. All three replayed by hand
  on `:77`; no log errors.
- checkpoint: `dea758b` (B-268), `40a1565` (B-269), `71876da` (B-270), then
  the shift-end one (this line written before it).
- next: a feature turn if buildable; else C-07's `random:` and a pick with
  the editor open; full run at shift 165.

## 20261016-073001 — qa · C-07 pass 2 leftovers; B-271, B-272, B-273 (B-274 filed)
- kind: qa (a feature turn by alternation, but no approved feature is
  buildable: B-076's last piece waits on Q-046, Q-044/Q-045/Q-047 on the
  user)
- charter: C-07 pass 2's last leftovers: `random:` reshuffles, and the
  search bar with the details **editor** open (a pick, then each way out
  of the bar).
- explored, no bugs: `random:3` holds through a completion, a title edit,
  a New TODO (kept out, "hidden by the search"), a sort change. A popup
  pick with the editor open: the pick lands in the bar, the editor stays,
  typing goes to the bar.
- fixed: **B-271** (S2): with an editor draft, Esc in the search bar
  closed the editor and threw the draft away: the pane heard the bar's
  Esc as "cancel the edit"; it now ignores Esc while `focus: :search`,
  and the bar's Esc hands the keys to the editor. **B-272** (S4): a space
  typed and deleted in the bar redrew a `random:N` sample; the store now
  reseeds only when the query's tokens change. **B-273** (S3): Enter in
  the bar (nothing lit) mid-edit left the keys nowhere; it now hands them
  to the editor.
- filed: **B-274** (S3, open): from the bar mid-edit, a refused row press
  leaves the keys nowhere (repro, suspected cause and spex plan in it).
- tests: spex 174 (Esc and Enter scenarios) red then green, 175 red then
  green; spex 04 07 28 33 51 58 60 61 102 107 113 127 172 173 green;
  units **397/397**; compile 14 boundary / 0 other. All three replayed by
  hand on `:77`; no log errors.
- checkpoint: `0f3f121` (B-271), `bddd507` (B-272), `6caa6e1` (B-273),
  then the shift-end one (this line written before it).
- next: a feature turn if buildable; else B-274; full run at shift 165.

## 20261016-075001 — qa · B-274 (cut off; no entry of its own)
- kind: qa. Wrote spex 176 and a fix in `tools_bar.ex`, then was cut off
  before running either; shift 20261016-103001 verified and recorded both.

## 20261016-103001 — qa · B-274 resumed, B-276 found and fixed; U-011 filed as B-275
- kind: qa (resuming shift 164's work in progress, priority 2)
- bugs: **B-274** (S3, fixed): with the editor open and the search bar
  typing, a refused row press ("Unable to switch TODO") left the keys at
  `:list`, which types nothing mid-edit. The bar now notes when it was
  blurred and, on a `held_opens` bump within 400 ms, re-takes the keys
  (`:search_held` → `:refocus_search`); a press on an editor field keeps
  `:details`, so the bar keeps out. Also covers a press on the list's
  empty space.
- inbox: **U-011** → **B-275** (feature, approved): "blocked by" links,
  seven pieces in the user's order; none built.
- tests: spex 176 red without the fix (`focus: :list`, search "the"),
  green with it; spex 172 173 174 93 green; units **397/397**; compile 14
  boundary / 0 other. Replayed by hand on `:77` (theQ; empty-space press
  → theR; description press types there, Ctrl+S saves, Esc cancels); no
  log errors.
- also fixed: **B-276** (S3, found verifying B-274): from the bar, a
  press back into the editor's description typed there but left the view
  at `:list`, so a refused row press then left the keys nowhere; a press
  on an editor field now claims `:details`. Spex 177 red then green
  (176 172 93 green), units 397/397, compile 14/0, replayed by hand.
- full run: lower half 78/79 + 1 invalid (1049 s): 02 missed one click
  after a scroll, 04's setup timed out on 02's rows; both green rerun
  alone. Upper half due next.
- checkpoint: `ec08d96` (B-274), `65e0383` (B-276), then the shift-end
  one (this line written before it).
- next: feature turn, B-275 piece 1 (pure core module); upper half.

## 20261016-110001 — feature · B-275 (U-011) pieces 1 and 2
- kind: feature
- built: **piece 1**, `TodoMe.Core.Blockers` (`lib/core/blockers.ex`,
  exported from `TodoMe.Core`): blocker uuids, `blockers/2` (`:gone` for
  deleted/missing), open blockers, `waiting?`, `waiting_counts/1`,
  `blocks/2`, `would_loop?/3`, `sibling_order/1` (loops broken up front at
  the oldest member, then Kahn's lowest-ready-first). 22 unit tests, seen
  red (module undefined), then green. The order rule is **Q-048**.
  **Piece 2**: `Memex.TODOs.add_blocker/2`, `remove_blocker/2` and the
  `TodoStore` casts; every other link kept, a history line each way;
  self, missing and loops refused with nothing written. 2 store tests,
  seen red (`add_blocker/2` undefined), then green. Nothing calls them yet.
- tests: units **421/421** (397 + 22 + 2); compile 14 boundary / 0 other. No UI yet, so
  nothing to replay on `:77`.
- full run: upper half **95/95** (1042 s, 2026-10-16). Lower half last at
  shift 165 (78/79 + 1 invalid, both green alone).
- checkpoint: `fbd1241` (piece 1), `d8841f7` (piece 2), then the shift-end one (this
  line written before it).
- next: a QA turn (C-08 pass 2, hostile input); then piece 3 (the pane's
  picker and its two lists).

## 20261016-113001 — qa · C-08 pass 2 (hostile titles, the wheel), by mouse
- kind: qa
- charter: C-08 pass 2. 13 hostile titles (`item 10`/`Item 2`, `ß`, `ü`,
  Hebrew, `☕`, `"Quoted"`, `#tag`, `_`, `1st`, `a`) through Title A-Z/Z-A
  from the Sort box; Newest/Random 20 at 309 rows; the wheel over every
  kind of open list.
- found and fixed: **B-277** (S4): Title A-Z put "item 10" before
  "Item 2" and "ßtraße" after "Zebra". `Sort.fold/1` reads a digit run as
  its number and ß as ss (tag lists too). Unit test red, then green.
  **B-278** (S3): the wheel over an open Filter/Sort/View list or menubar
  menu scrolled the TODO rows behind it. `ToolsBar` now captures
  `:cursor_scroll` while one is open. Spex 178 red (each half seen red on
  its own), then green.
- tests: units **422/422**; compile 14 boundary / 0 other; spex 178 03 25
  26 32 68 82 87 88 green (13/13), 03 141 144 green after B-277. Both
  replayed by mouse on `:77` (B-278 at 309 rows). No log errors.
- full run: none this shift. Upper half 95/95 (shift 166); lower half
  due at shift 170, now 76 files with 178.
- checkpoint: `654bbdd` (B-277), `cab6c95` (B-278), then the shift-end
  one (this line written before it).
- next: a feature turn, B-275 piece 3 (the pane's "⛓ blocked by…"
  picker and its two lists); then C-08's leftovers.

## 20261016-115001 — feature · B-275 piece 3a (the pane's Blocked by / Blocks lines) + 3b's core half
- kind: feature
- worked: B-275 (U-011). Piece 3 split: **3a** the two lists, **3b** the
  picker. 3a built; 3b's screen-free half built; its UI is the next
  feature turn.
- built: the details pane's description box gives its foot lines to
  "Blocked by" (each name a link + ×; a deleted blocker "(deleted TODO)",
  dimmed, × kept), "Blocks" (links) and "Linked from" (now one
  `name_line/6`). Names open through `switch_refused?/1`; the × removes
  only that link. Found on the way and fixed: the removal's history named
  a deleted blocker by bare uuid (`remove_blocker/2` → `blocker_label/2`);
  a × line read "tap × , Plan" (gap separator now).
  `Blockers.blocker_candidates/4` for the picker (loops stay listed; the
  store refuses them with the reason, per U-011).
- tests: spex **179** red ("(deleted TODO)" not drawn) then green; store
  test red (bare uuid) then green; 3 candidate unit tests red then green.
  Units **426/426**; compile 14 boundary / 0 other; spex 179 70 63 06 69
  green, then 07 08 45 93 101 104 107 green (7/7). Replayed by mouse on `:77` (1680×1005, 1300×1000, 1000×800,
  1000×600); no log errors. Gap: a one-line description box (window
  ≲ 850 px tall) draws no foot lines, as Linked from already did.
- full run: none. Lower half due at shift 170 (now 77 files with 179).
- checkpoint: `7a51ba8` (3a), `ebaa720` (3b core), then the shift-end
  one (this line written before it).
- next: a QA turn (C-08's leftovers, then C-09 pass 2); then 3b's UI
  (placement plan in B-275).

## 20261016-121001 — qa · C-08 leftovers + C-09 pass 2 (time boundaries, carets at depth)
- kind: qa
- worked: C-08's leftovers (the dialog's Priority list + wheel at
  800×500; Sort/Filter on the board with 13 hostile titles), then C-09's
  pass-2 angles (a day roll by the zone setting; hover after a filter
  pick at 69 rows; a context row's caret at depth during a search).
- found: **B-279** (S3, open on **Q-049**: on the board a search or a
  Filter preset changes nothing while the bar, the box and "0 matching"
  say it applies; PLAN.md D3), **B-280** (S4, fixed: the bar's hint said
  "back to list" on the board and calendar; spex 180), **B-281** (S3,
  fixed: during a search, shutting a context parent's caret threw the
  highlight off the still-drawn match onto the dimmed parent, so Enter
  opened a non-match; `TodoStore.expand/3` now moves the cursor only when
  its row goes; spex 181). Clean: the dialog's band closes before the
  Priority list opens; the board orders hostile titles as the list does;
  overdue/today labels, `due:today`, Overdue and the pane follow a day
  roll; hover follows the pointer after a filter pick.
- tests: spex 180 red then green, with 128 138 10 (4/4); spex 181 red
  then green, with 99 108 148 113 102 (6/6). Units **426/426** (one
  post-spex flake run, 408, rerun clean). Compile 14 boundary / 0 other.
  Both replayed by hand on `:77`; no log errors.
- full run: lower half (79 files) started 12:24: **85/85**
  (1078 s), no failures.
- checkpoint: `156e1ba` (B-280), `036112b` (B-281), then the shift-end
  one (this line written before it).
- next: a feature turn (B-275 piece 3b's UI, the "⛓ blocked by…"
  picker); then a new core charter on the highlight's rules across
  carets, search and the pane's pin (B-186/B-249/B-281 keep breaking).

## 20261016-125001 — feature · B-275 piece 3b's UI (the pane's "+ blocked by…" picker)
- kind: feature
- worked: B-275 (INBOX U-011) piece 3b's UI, which finishes piece 3.
  Placement (b): the pane's foot, right of Delete, drawn at every window
  height (parked only in a pane under ≈530 px wide). Three letters list
  up to four TODOs just above it (over History's last lines); a press or
  Enter stores the link (status "Now blocked by "X""); a loop is refused
  with the store's `last_error` and nothing written; Esc empties. A new
  focus `:blocker_pick` in ViewStore, Keymap, Commands (Esc), RootScene's
  blur and the status bar's hint. 6 lib files + spex 182.
- found: the ⛓ glyph (U+26D3) isn't in IBM Plex Mono and drew a box, so
  the placeholder is "+ blocked by…" (noted for piece 4's badge). New
  charter **C-16** (the picker and its lists) for the next QA turn.
- tests: spex 182 green, seen red with the store write removed ("links
  now: []"), green again; with 179 104 115 09 06 (5/5). Units
  **426/426**. Compile 14 boundary / 0 other. By mouse on `:77`: pick,
  Esc, the Blocked by line and History; no log errors.
- full run: upper half (94 files) started 12:59 after the shared-plumbing
  edits: **95/95** (1030 s), no failures. Units 426/426 and compile
  14/0 again after it.
- checkpoint: `57aaa8e` (B-275 piece 3b), `65d5c65` (shift end; this
  line written after it).
- next: QA turn: C-16 (the picker and its lists), then P2-09; the next
  feature turn is B-275 piece 4 (4a board, 4b badge; plan in B-275).

## 20261016-132001 — QA · C-16 (the blocked-by picker and its lists)
- kind: qa
- worked: C-16, explored once (hostile keys, paste, switch/close/board
  mid-query, a depth-3 loop, deleted and done blockers, 1100 wide and
  800 tall, presses between candidate rows, the wheel).
- found: **B-282** (S3) "+ blocked by…" never drawn in a 1060-1259 px
  window: the pane's width is `width / 2`, a float, and the field's
  `is_integer` guard parked it; **B-283** (S4, triage) a loop refusal
  stays on the status bar after moving to other TODOs (store
  `last_error`, by the bar's rule); **B-284** (S4) "plan" ranked "Water
  the plants" (prefix) above "Plan the cobalt expedition" (the word), so
  Enter linked the wrong TODO. Noted in B-275: U-011's "the delete
  confirm says how many it blocks" is in no piece.
- fixed: B-282 (`is_number`; spex 183, seen red then green); B-284
  (`Similar` counts whole-word matches before precision; unit test seen
  red then green).
- tests: units **427/427**; compile 14 boundary / 0 other; spex 183 182
  179 105 (4/4) and 61 79 103 104 107 152 156 168 182 (9/9). Both fixes
  replayed by hand on `:77`; no log errors.
- checkpoint: `7aa6820` (B-282), `e799897` (B-284), then the shift-end
  one (this line written before it).
- next: feature turn, B-275 piece 4 (board, then badge); then P2-09.

## 20261016-134001 — feature · B-275 piece 4a (waiting cards in the board's Blocked column)
- kind: feature
- worked: B-275 piece 4a (U-011). `Core.Kanban.columns/3` takes the
  waiting counts (`Blockers.waiting_counts/1`, from
  `TodoStore.recompute`): an open waiting TODO is drawn in Blocked with
  its own status pill; a done or cancelled one stays put. `KanbanPane`'s
  drop sets nothing on the column the card is already drawn in (a
  waiting card let go on Blocked used to become status "blocked").
- found: a drag of a waiting card out of Blocked to In progress does
  nothing visible (filed as **Q-050**, as U-011 asked); `<`/`>` step by
  the drawn column, so `>` on a waiting In-progress TODO goes to Done
  (read from code, in Q-050; next QA turn reproduces it). The UI font
  lacks ⛓ ⏳ ⊘ ▸ ● ✕ (fc-query; noted in B-275 for the badge, 4b).
- tests: unit (kanban) seen red (`columns/3` undefined), green; spex
  **184** seen red twice (no waiting map: "is in :in_progress, not
  :blocked"; no drop guard: "set its status to "blocked""), then green.
  Units **428/428**; compile 14 boundary / 0 other; spex 184 10 11 22 97
  137 138 139 146 163 179 182 (12/12). By mouse on `:77`: board shot,
  drag to In progress; no log errors.
- full run: lower half (82 files, 184 added) started 13:46: **88/88**
  (1098 s), no failures. Units after it: 383 then 427 then **428/428**
  (the B-037 post-spex flake, rerun until clean); compile 14/0.
- checkpoint: `eef296e` (piece 4a), `6751fc1` (shift end; this id written after it).
- next: QA turn (Q-050's key repro, then P2-09); the next feature turn is
  piece 4b, the badge.

## 20261016-141001 — QA · B-285 (Q-050's key note), P2-09 started (B-286)
- kind: qa
- did: reproduced Q-050's note on `:77`: on a waiting In-progress TODO
  `>` set **done** in one key and `<` did nothing (B-285, S3). Fixed in
  core: `Cursor.adjacent_column/3` steps a TODO drawn in Blocked from its
  own status (`Kanban.status_column/1`, made public). Then P2-09 with a
  4-level tree: shutting the root with the highlight at depth 3 is right;
  a search that turns the highlighted root into a dimmed context parent
  kept the highlight there, so Enter, Enter opened a non-match (B-286,
  S4). Fixed in `TodoStore.cursor/4` (`demoted?/3`: a changed search or
  filter moves a non-match cursor to a match; a click on a context row
  in the same query still stays).
- found: B-285, B-286   fixed: B-285, B-286   questions: Q-050 updated
  (its key half is B-285; only the status line waits on the answer)
- tests: unit cursor test red then green; spex 185 red (fix disabled:
  "set "done", not Blocked") then green, with 184 and 97 3/3; spex 148's
  new scenario red then green, with 03 04 94 96 99 100 108 142 181
  10/10. Units **429/429** (after two post-spex flake runs). Compile 14
  boundary / 0 other. By hand on `:77`: list and board keys, the search
  repro; no log errors.
- full run: upper half (94 files) started 14:25 after the store change:
  **95/95** (1028 s), no failures.
- checkpoint: `e8fe946` (B-285), `289b713` (B-286), `74c8cea` (shift end; this id written after it).
- next: feature turn (B-275 piece 4b); the lower half is owed at 175.

## 20261016-145001 — feature · B-275 piece 4b, the "waiting on N" badge
- kind: feature
- did: built U-011's badge. `TodoStore`'s snapshot gains `waiting`
  (`Blockers.waiting_counts/1`, computed once per change and shared with
  the board's columns); the list and board pass each TODO's count to
  `TodoCard.draw/2`, which draws "waiting on N" in the Blocked colour
  right after the status pill (no ⛓: the font lacks it). Done or
  cancelled TODOs draw none; a row's tag chips move right past the badge
  when they must; a narrow board card keeps its status and drops it.
- found: none   fixed: none (feature)
- tests: spex **186** red ("no "waiting on 2" drawn; drawn: []"), then
  green; store unit test red (publish line removed: timeout), then green.
  Units **430/430**; compile 14 boundary / 0 other; spex 186 184 185 182
  179 10 22 99 02 06 (10/10). By hand on `:77`: list, board, narrow board
  and a tagged waiting row (shots `20261016-1456*-badge-*.png`); no log
  errors.
- full run: lower half (84 files, 186 added) started 14:58 after the
  store/card change: **90/90** (1110 s), no failures.
- checkpoint: `9da242a` (piece 4b), `906a4d9` (shift end; this id written after it).
- next: QA turn (upper half first, then P2-09's rest); next feature turn
  is piece 5, Default order.

## 20261016-152001 — qa · the owed upper half; B-287 (badge pushes chips over the date)
- kind: qa
- did: ran the upper half owed after piece 4b's store/card change
  (**95/95**, 1033 s, on the code before the fix). Then STATE.md's open question on `tags_x/3`: a unit test
  over row widths 420-840, depth 0/3, with and without "waiting on 2",
  found the chips running over the date label at 640 px (pane open, 1280
  window): B-287. Widening it with a `↳ parent` found B-288 (S4, filed).
- found: B-287 (S3), B-288 (S4, open).   fixed: B-287.
- tests: todo_card unit test red ("640 px row, depth 3, waiting 2:
  "due 2026-10-21" (531..632) and "expedition-planning" (397..533) are
  drawn over each other"), green after. Units **431/431**
  (one post-spex flake run first); compile 14 boundary / 0 other; spex
  186 99 112 02: 4/4. By hand on `:77` at 1280×1005, pane open: the
  chips stop before "due 2026-10-21" (`…-153822-b287-fixed-1280-due.png`).
  P2-09: pane open on a depth-3 TODO, its depth-1 ancestor shut: pin
  holds, `j`/`k` step from under it (right). No log errors.
- checkpoint: `a45559b` (B-287), `69bf498` (shift end; this id written after it).
- next: feature turn 176: B-275 piece 5 (Default order); then
  P2-09's rest; B-288 needs its small call.

## 20261016-155001 — feature · B-275 piece 5a (Default order follows blocked-by links)
- kind: feature
- did: split piece 5; built 5a. Under the Default sort `Core.Tree.rows/4`
  orders each parent's children (all of them, so a filter can't reorder
  them) and the matched top-level rows with `Blockers.sibling_order/1`:
  each TODO after the siblings it waits on, the incoming order breaking a
  tie (creation order, or a filter's own order such as Top priority); a
  subtask match keeps its slot, so a context row keeps its place. Other
  sorts ignore links. Store untouched. ARCHITECTURE.md's `rows` paragraph
  says so.
- found: nothing new.   fixed: n/a (feature).
- tests: 4 units in `tree_test.exs` (3 red first, e.g. `["a","b","c"]` for
  `~w(b c a)`), spex **187** red with the clauses switched off ("the
  waiting TODO stayed above its blocker"), then green. Units **435/435**;
  compile 14 boundary / 0 other; spex 187 182 186 99 03 29 (6/6). By hand
  on `:77`: the pane's "+ blocked by…" pick moved "Water the plants" from
  first row to last, highlight and pane with it; a subtree draws the
  blocker subtask first (`…155547-b275p5-moved.png`,
  `…155613-b275p5-subtree.png`); no log errors.
- full run: lower half (85 files with 187) started 15:57 after 5a: **91/91** (1112 s), no failures.
- checkpoint: `0bbbfb1` (piece 5a), `872200a` (shift-end docs), `afb1977` (with the run result; this id written after it).
- next: QA 177 (upper half owed; 5a on a 300-row list: does a moved open
  row stay in view?); feature 178: piece 5b, the ↻ mark.

## 20261016-162001 — QA · owed upper half; B-275 5a on 300 rows; C-16 second pass
- kind: qa
- did: ran the upper half owed since 5a (`Core.Tree.rows/4`): **95/95**
  (94 files, 1026 s), so both halves are green after 5a. By hand on `:77`
  with `qa bulk 300`, Default: "+ blocked by…" → "Bulk row 250" moved
  Water the plants from row 1 to 259 and the list scrolled to keep it
  lit and in view (`…163852-after-pick.png`); its × moved it back to
  row 1 and the list followed (`…163906-after-unlink.png`). C-16: emoji,
  Arabic and shortcut letters stay in the field; 300-char paste; Ctrl+Z;
  Enter keeps focus in the field, a mouse pick leaves it on `:list`
  (noted, not filed: mouse-first, and "make subtask of…" does the same).
- found: **B-289** (S4, upstream): Ctrl+Z after a long paste leaves a
  single-line field scrolled past its restored text (contrib
  `State.ensure_cursor_visible/1` never clamps `offset_x`); patch in the
  entry. A slip of my own: text typed straight after a double reset
  (post-bulk) landed as shortcuts and completed a test TODO; STATE now
  says to check `qa view` first.
- fixed: none (no code changed).
- tests: spex upper half 95/95; units/compile not rerun (no code change;
  baseline 435/435, 14 boundary).
- checkpoint: `3a8de07` (shift-end docs; this id written after it).

## 20261016-165001 — feature · B-275 piece 5b, the ↻ loop mark
- kind: feature
- did: a loop of "blocked by" links stored by another client (the app
  refuses one) is broken under Default at its oldest member; that row now
  draws "↻ loop" after its "waiting on N" ("● In progress  waiting on 1
  ↻ loop"), at every level of the tree. `Core.Tree` rows gain
  `wait_loop?` (from `Blockers.sibling_order/1`'s `looped`, which both
  `children_by_parent/3` and `blockers_first/4` used to drop); the list
  pane passes it to `TodoCard`, whose `waiting_label/3` adds the mark.
  Other sorts break nothing, so mark nothing; the board has no mark. New
  seeder helper `MemexSeeder.add_blocker_as_another_client!/2`.
- by hand on `:77`: Water ⇄ cobalt loop → only Water marked
  (`…165621-b275p5b-loop.png`); opened, its "Blocked by" × pressed → only
  that link went, the mark went, history and status line say so
  (`…165636-b275p5b-unlinked.png`); no log errors.
- found: nothing new. fixed: none (feature).
- tests: unit (tree_test, seen red `[]` vs `["uuid-a","uuid-x"]`), spex
  **188** (seen red with the pane's flag forced off: "no "waiting on 1
  ↻ loop" on screen"); units **436/436**; compile 14/0; spex 03 29 99 108
  179 182 186 187 188 (9/9); lower half **92/92** (86 files, 1119 s); upper half owed
- checkpoint: `cdafbcc` (piece 5b), `c11097d` (shift-end docs; this id written after it).
- next: QA 179 (upper half owed after 5b, then P2-09's rest); feature
  180: piece 6, the complete confirm.

## 20261016-172001 — qa · upper half owed after 5b; P2-09 → B-290
- kind: qa
- did: ran the upper half owed since piece 5b: **95/95** (94 files,
  1031 s), so both halves are green after 5b. Then P2-09's "`←`/`h` over
  context parents during a search": Root → Mid → "Deep grandkid zebra",
  search "zebra", Esc to the list, `←` climbed to Mid and then stuck.
- found: **B-290** (S4): during a search a parent drawn open because a
  match sits below it can't shut (Q-036), and `←` only tried to shut it,
  so it never climbed past it.
- fixed: B-290. `Commands` `:collapse_row` climbs past a row the search
  holds open (`held_open?/2`: searching, not in `search_open`); a caret
  pressed open in this search still shuts first. `Keymap.context/3`
  carries `search_open`. By hand on `:77`: grandkid → Mid → Root
  (`…173944-b290-climbed.png`), no log errors. After: search "mid" (a
  match whose subtasks all miss): `→`, `j` `j`, `←` ×3 behave as a file
  tree, also with the pane open, the pane following (right).
- tests: unit +1 (seen red), spex **189** (seen red: "the second ← left
  the highlight on "Mid child""); units **437/437**; compile 14/0; spex
  189 108 169 181 148 99 (6/6); upper half **95/95**.
- checkpoint: `c098b51` (B-290), `f4944c3` (shift-end docs; this id written after it).
- next: feature 180 (B-275 piece 6); QA 181: P2-09's rest.

## 20261016-175001 — feature · B-275 pieces 6 and 7 (U-011 done but Q-050)
- kind: feature
- did: piece 6a, completing a waiting TODO asks on every route
  (`Commands.finishes_open_work?/2` widened with `Blockers.waiting?/2`;
  `ConfirmComplete` says "It's blocked by N open TODOs.", Cancel / Complete
  anyway when there are no open subtasks, both lines and three answers when
  there are); 6b, the delete confirm says "It blocks N open TODOs."; 7,
  `is:waiting` in the search language (offered by the `is:` popup).
- found: nothing filed. A lead: spex 192's first draft lost its first two
  keys typed at once after the search box press (store already `:search`).
- fixed: none (feature).
- tests: spex **190** (red: "ticking a waiting TODO did not ask"), **191**
  (red: "the delete confirm does not say what waits on it"), **192** (red,
  token clause removed: ""is:waiting" listed []"), unit is:waiting (red
  `[]`); with 67 97 66 09 04 all green; units **438/438**; compile 14/0.
  By hand on `:77`: both confirms, Tab ring, `>` on a Blocked-status
  waiter, the taller panel's press, the popup click; no log errors.
- checkpoint: `c155840` (6a), `a48d4be` (6b), `8003a02` (7), `f3fdd53` (shift-end
  docs; this id written after it).
- next: QA 181: the lower half (190-192 already added to its list), then P2-09's rest.

## 20261016-182001 — qa · lower half; P2-09 writes under the highlight (B-291)
- kind: qa
- did: ran the lower half owed since shift 180: **96/96** (90 files,
  1164 s), no failures. Then P2-09's "a write under the highlight while a
  search draws context rows": "is:open", the highlight on "Plan the cobalt
  expedition" with one open subtask, space, Just this one.
- found: **B-291** (S3): the done parent stayed drawn (as its subtask's
  dimmed context row) and stayed lit; the next space **reopened** it
  instead of completing the subtask (`…184057-b291-after-one.png`).
- fixed: B-291. `TodoStore.cursor/4` gains `written_off?/4`: a cursor
  that was a match row, is still drawn, and no longer matches moves to
  the next match below it in the list as now drawn. Click-on-context
  (B-286) and the pane's pin (Q-027) unchanged. By hand on `:77`: the
  highlight lands on Quilt the beds (`…184348-b291-fixed.png`), the
  second space completes it; no log errors.
- tests: unit +1 (seen red), spex **193** (seen red: "the highlight
  stayed on "Plan the cobalt expedition""); units **439/439**; compile
  14/0; spex 193 148 67 189 99 (5/5); lower half **96/96** (before the
  fix). 193 added to the lower-half list.
- checkpoint: `a7e3286` (B-291), `f78e4b6` (shift-end docs; this id written after it).
- next: feature 182 (oldest approved after B-275); both halves owed
  (store touched), upper first; QA 183: P2-09's rest.

## 20261016-185001 — qa · upper half; B-288; P2-09 (filter case, search-press timing)
- kind: qa
- did: no approved feature was unblocked (B-275 waits on Q-050, B-076 on
  Q-046), so a QA turn. Ran the upper half owed since B-291: **95/95**
  (94 files, 1025 s). Meanwhile fixed B-288's clear half and asked the
  rest as **Q-051**. P2-09: the Filter-preset case of B-291 (Active,
  parent shut) is a unit test, green first time (the highlight lands on
  the subtask). Timed piece 7's lead: a key typed 0 / 20 ms after a
  QaDriver click drops 2 / 1 keys, 40 ms and later none, so no person
  hits it: not filed. Spex need ≥ 50 ms.
- found: a low-priority lead. After those gap-0 runs and a store-side
  clear, the search field kept "is:open" while the store said "", and a
  later press put it back. At a person's pace the same clear empties the
  field (`…191202-lead-normal-typing.png`). Recorded in CHARTERS P2-09.
- fixed: **B-288** (S4): a `↳ parent` badge or row note that can only be
  cut to "↳…"/"d…" is left out instead of drawn over the last chip
  (`todo_card.ex` `parent_badge/7`). Whether a note should claim room
  ahead of the chips is Q-051.
- tests: unit +2 (B-288 seen red with the entry's own numbers; P2-09's
  filter case green first time); units **441/441**; compile 14/0; spex
  186 145 99 (3/3); upper half **95/95**.
- checkpoint: `6538c74` (B-288), `76c487d` (shift-end docs; this id written after it).
- next: the lower half (owed), then P2-09's rest (`x` under a context
  row, Complete all under "is:open", Page/Home/End during a search).

## 20261016-192002 — qa · lower half; P2-09 writes under a search
- kind: qa
- did: no approved feature was unblocked (Q-046/Q-050/Q-051 unanswered),
  so a QA turn. Ran the lower half owed since B-291's fix: **97/97**
  (91 files, 1168 s): both halves now green after it. P2-09's write
  cases, as two store unit tests (green first time) and by hand on `:77`:
  `x` + Enter on "Quilt the beds" under cobalt during search "beds" lands
  on "Air the beds", not the dimmed parent (`…194103-p209-x-after.png`),
  and × keeps it there; Complete all on cobalt under "is:open" takes both
  out and the highlight goes to the row before (Pay); a drag of the lit
  "Fix the leaking tap" onto cobalt during search "the" keeps it drawn
  and lit under cobalt, and × keeps it so. Read Page/Home/End
  over a search: Home can land on a context parent, as j/k can: not a bug.
- found: nothing new. (A slip of mine: typing "is:open" passes through
  "is", which drops the highlighted "Air the beds", so the highlight went
  to the first row and my space completed "Water the plants": the app was
  right.)
- fixed: none. No app code changed.
- tests: unit +2 (**443/443**); compile 14/0; lower half **97/97**.
- checkpoint: `ee7c083` (tests), shift-end docs after it.
- next: feature 184 if one is unblocked; else P2-09's rest ("make
  subtask of…" during a search, by hand; search edits
  that drop the match's parent chain).

## 20261016-195001 — qa · P2-09's mouse cases; C-16's pieces 6-7 leftovers
- kind: qa
- did: no approved feature was unblocked (Q-046..Q-051 unanswered), so a
  QA turn, by hand on `:77`. P2-09: "↳ make subtask of…" from the pane
  during search "tap" (cobalt drawn as context, Fix kept lit and open; ×
  shows cobalt open, Fix lit); search edits that drop and restore a lit
  match's parent chain; Title A-Z / Z-A with the highlight at depth, pane
  shut and open; a caret pressed during a search with the pane pinned.
  All right; P2-09 is explored for the mouse. C-16: the TODO menu's
  Complete, a waiting subtask ticked in its parent's pane, and the pane's
  Status → Done each ask "Complete anyway?" and Cancel/Esc keep the
  status (the dropdown too); Overdue preset + " is:waiting" right; the ↻
  mark on a 3-TODO loop, a subtask loop, a done member, and a narrow
  (800×600) marked row with tags and a date.
- found: **B-292** (S4, blocked on **Q-052**): a Filter preset writes
  its query with no trailing space, so a term typed after it runs into
  it ("is:overdueis:waiting" → no matches), while a suggestion pick
  leaves a space. The fix changes every preset's text and 11 test files:
  asked. Not filed: "p" → "pl" → Backspace leaves the highlight where the
  narrowing put it (Q-039's ruling); the menubar past an 800 px window's
  edge (below Q-009's 950 px).
- fixed: none. No app code changed.
- tests: none run (docs only; last: units 443/443, compile 14/0, both
  halves green at shifts 182/183).
- checkpoint: `2cb9e38` (shift-end docs; this id written after it).
- next: a feature when Q-046/Q-050/Q-051/Q-052 are answered; else a new
  core charter from the fragile areas, or P2-09's keyboard leftovers.

## 20261016-200001 — qa · C-17 (status-line messages): B-283, B-293
- kind: qa
- did: no feature unblocked (Q-046..Q-052 unanswered), so QA. Wrote core
  charter **C-17** (who sets and who clears the status line's messages)
  from STATE's "fragile areas", starting with B-283 (S4 triage).
  Reproduced it on `:77`, then found its sibling B-293.
- found: **B-293** (S4): after a refused blank-title Save, Esc (or
  Cancel) threw the edit away but "! Title can't be blank" stayed under
  the viewer. The New TODO dialog refuses blank titles itself: fine.
- fixed: **B-283**: a refusal now goes when another TODO opens or the
  pane shuts (`TodoStore` `pin`), once it has been up 1 s (`error_at`,
  stamped in `publish/2`), so a delete that fails and shuts the pane
  still shows its failure (D17). **B-293**: new `TodoStore.dismiss_error/0`
  called by the pane's Esc and Cancel (`cancel_edit/0`); not on every
  editor close, or a successful Save's dismiss would hide a real save
  failure. Spex **194** (4 scenarios), red first each time for the right
  reason. 2 lib files, 1 spex.
- tests: compile 14/0; units **443/443** (two post-spex runs flaked 9 and
  17, four clean after); spex 194 182 38 07 93 94 96 104 106: all green.
  Full run **owed** (store changed).
- checkpoint: `31d032b`, `df95ebf`, `d8a0901`; shift-end docs after.
- next: the owed full spex run; a feature if a question is answered;
  C-17's leftovers (other `last_error` setters, ViewStore messages).

## 20261016-202001 — qa · the owed full run (upper half); C-17: B-294
- kind: qa
- did: no question answered, so no feature. Ran the full spex run that
  shift 185's `TodoStore` change made owed: only one half fits a shift,
  so the **upper half** (94 files). Then C-17 by hand for the time left.
- found: **B-294** (S4): after a refused blank-title Save, a click on
  another row is refused (right) but its "Unable to switch TODO: editing
  in progress" is hidden under the older `! Title can't be blank`
  (`last_error` outranks every ViewStore line), so the click looks dead.
  Fix proposed in the entry (stamp both, the newer wins). Not filed: a
  ViewStore message replaces the New TODO dialog's hints for its 4 s.
- fixed: none. No app code changed (docs only).
- tests: spex upper half **95/95** (1032 s). Lower half still owed.
  No compile or unit run (nothing changed; last: 14/0, 443/443).
- checkpoint: `17a84f1` (shift-end docs; this id written after it).
- next: the lower half; B-294; a feature if a question is answered.

## 20261016-205001 — qa · the owed full run (lower half); C-17: B-294
- kind: qa
- did: no question answered and no new INBOX item, so QA. Ran the lower
  half of the full spex run that shift 185's `TodoStore` change made
  owed (upper half: shift 186), which completes it. While it ran, wrote
  B-294's spex scenario and fix as patches (`qa/patches/B-294-*`) and
  compile-checked the fix in a build copy; after the run, red, fix, green.
- found: none new.   fixed: **B-294** (S4): a newer ViewStore line now
  wins the status bar over an older `last_error`, which comes back when
  the line clears. `ViewStore.put_status/4` stamps `at:`; `TodoStore`
  publishes `last_error_at`; `StatusBar.message_or_hints/5` compares.
  3 lib files, spex 194's 5th scenario (red on "the line still says
  [\"! Title can't be blank\"]").
- tests: spex lower half **98/98** (91 files, 1182 s): full run complete
  (upper 95/95, shift 186). After the fix: compile 14/0; units 443/443;
  spex 194 93 177 106 4/4; spex 94 104 100 26 4/4. By hand on `:77`: the repro now
  shows the amber refusal, then the error again; no log errors.
- checkpoint: `df7e508` (fix); shift-end docs after.
- next: the full run again (shared plumbing changed); a feature if a
  question is answered; C-17's leftovers.

## 20261016-212001 — qa · the owed full run (upper half); C-17: B-295, B-296
- kind: qa
- did: no question answered and no new INBOX item, so QA. Ran the upper
  half of the full run that B-294 (shift 187) made owed. While it ran,
  read the status-bar hints against the keymap (C-17's leftover) and the
  confirm messages; drafted spex 195 and the fix, then reproduced by hand,
  red, fix, green after the run.
- found: **B-295** (S4, core): a TODO another client left untitled is
  "Untitled" in its row, pane and delete confirm, but the line then said
  `Deleted ""` (the complete confirm and `announce_dropped` the same).
  **B-296** (S3, peripheral C-03): in Calendar view `space` silently
  completed the hidden list cursor's TODO (`< >`, `j/k`, `h/l` act on it
  too, by reading), and the bar advertises those keys there. Filed, fix
  proposed, not done (peripheral).
- fixed: **B-295**: `todo.title || "Untitled"` in the six confirm lines
  and `announce_dropped/1`'s match (3 lib files); test support gained
  `MemexSeeder.untitle_as_another_client!/1`. Spex 195 (red: `Deleted
  \"\"`), added to the lower half's list.
- tests: spex upper half **95/95** (94 files, 1034 s); lower half still
  owed. After the fix: compile 14/0; units 443/443; spex 195 09 190 191
  100: 5/5; by hand on `:77`: `Deleted "Untitled"`, no log errors.
- checkpoint: `23a327c` (fix + bug entries); shift-end docs after.
- next: the lower half; a feature if a question is answered; C-17's
  leftovers (untitled TODO elsewhere, two messages in a row, 800 px).

## 20261016-215001
- kind: qa
- did: no question answered and no new INBOX item, so QA. Ran the lower
  half of the full run B-294 made owed (the upper half was shift 188).
  While it ran, read an untitled TODO's path through the board, sort,
  search, the pickers and the status line (C-17's leftover); drafted
  spex 196 and the fix, then red, fix, green, by hand after the run.
- found: **B-297** (S4, core): a subtask of an untitled TODO: the New
  subtask dialog read "↳" with no name and Create said `Created "X"`,
  dropping "as a subtask of" (a loop row's "↳ parent" badge too).
  **Q-053**: typing "untitled" finds an untitled TODO nowhere (search or
  pickers); recommended: leave it.
- fixed: **B-297**: `title || "Untitled"` at four places (3 lib files:
  `new_todo_dialog.ex`, `tools_bar.ex`, `todo_list_pane.ex`). Spex 196
  (red: "the dialog's parent line does not say Untitled"), added to the
  lower half's list.
- tests: spex lower half **99/99** (93 files, 1204 s), so the full run is
  green (95 + 99). After the fix: compile 14/0; units 443/443; spex 196
  101 195: 3/3; by hand on `:77`: "New subtask ↳ Untitled ×", the
  line `Created "Ask about the old idea" as a subtask of "Untitled"`,
  the `subtask_of` link stored, no log errors.
- checkpoint: `f8ced0d` (fix + bug entries); shift-end docs after.
- next: a feature if a question is answered; else C-17's last leftovers
  (800 px messages, an untitled TODO in drags), then mark C-17 explored.

## 20261016-222001
- kind: qa
- did: no question answered and no new INBOX item, so QA: C-17's last
  leftovers, driven on `:77`. A refused drag (parent onto its own
  subtask) over a loop refusal's `last_error`: the drop's warning wins
  (B-294's fix holds). An untitled TODO as a list drop target and as a
  board card dragged into Done (confirm, Completed line): all say
  "Untitled". Long lines at 800×500.
- found: **B-298** (S4, core): at 800 px `Moved "<70-char title>" under
  "Plan…`: the end-cut lost the parent's name (every two-name line).
- fixed: **B-298**: `status_bar.ex` `fit/3` shortens the longest quoted
  title first (floor 16 chars), then cuts the end as before; aims one
  "…" narrower, as `FontMetrics.shorten/5` reserves it. Spex 197 (red:
  `under "Fix th…`); spex 72's assertion updated (`…"`). 197 added to the
  lower half's list.
- tests: compile 14/0; units 443/443; spex 197 72: 2/2; 128 158 194 195
  196 03 106: 7/7; by hand at 800×500 both lines name both TODOs, no
  log errors. Full run not due (next at shift 194).
- checkpoint: `b614529` (fix + bug entry); shift-end docs after.
- next: a feature if a question is answered; else the status line's
  word-cut "…" (a pass-2 angle), P2-09's keyboard leftovers.

## 20261016-224001
- kind: qa
- did: no question answered and no new INBOX item, so QA. The baton's
  "streetlight o…" word-cut was judged consistent (every view cuts at a
  character) and dropped. At 22:40 AWST (Sat 03:40 in Auckland) P2-07's
  last case became possible: Settings → Pacific/Auckland with TODOs due
  16 / due 17 / planned 17: labels, tiles, History, both pickers' today,
  `due:today`, `is:overdue`, the Overdue preset, `this_week`, `<1d`,
  `<2d`, `this_month` all follow the 17th; back to System clock re-dates
  live with a query up. Clean; P2-07 explored. Then P2-09 leftovers: the
  only user route to `reveal` (the New TODO dialog's similar row) by
  mouse: clean; Home/End/PgUp/PgDn/`j`/`k` over a search's context rows.
- found: **B-299** (S4, core, keyboard): during a search `→` on a parent
  held open by a match ("1 subtask hidden") did nothing, while its caret
  shows the miss. **Q-054**: should the History pane hide the uuid after
  a linked TODO's name (stored deliberately by B-076)?
- fixed: **B-299**: `commands.ex` `:expand_row` also opens a held-open
  parent (`set_expanded(uuid, true)`, the caret's store action). Spex 189
  extended (red: `→ … drew ["Root parent", "Mid child", "Deep grandkid
  zebra"]`), unit in `keymap_test.exs`.
- tests: compile 14/0; units 444/444; spex 189 108: 2/2; 99 102 112 148
  193: 5/5; by hand on `:77` `→` drew cobalt dimmed, `←` back, no log
  errors. Full run not due (next at shift 194).
- checkpoint: `987302a` (fix + bug entry); shift-end docs after.
- next: a feature if a question is answered; else P2-09's last keyboard
  leftovers (depth-2 caret, `k` past a shut caret in a search).

## 20261016-230001
- kind: qa
- did: no question answered and no new INBOX item, so QA. P2-09's
  keyboard leftovers on a 4-level tree: `h`/`l`/`j`/`k` over shut and
  open carets at depth 0-3, `k` up through a search's context rows,
  `priority:<=8` with a shut matching parent, the pane open (every
  landing opens its TODO): all clean, so P2-09 is explored and the core
  is explored twice everywhere. A ▾ press on a search-held parent is
  kept for after the search (Q-036's documented limit; not refiled).
  Then C-10 (peripheral, active): the board's drag into Done on a
  waiting TODO (asks; Cancel and Complete anyway right; C-16's last
  item), Due date sort on the board, 800×500 and 800×400 boards, `h`/`l`
  into a scrolled column, a drop on a scrolled column's foot.
- found: **B-300** (S4): a narrow column header read "In …  1", the one
  `shorten` caller B-241 missed. **B-301** (S4, a layout call): at 800
  px every card title is 3-5 letters (badge kept on line 1 to 48 px).
  **B-302** (S4): a card dropped on a scrolled column, with the cursor
  elsewhere, stayed out of view.
- fixed: B-300 (`kanban_pane.ex` `header_label/3` closes the gap; spex
  198, red "In …  1"). B-302 (`kanban_pane.ex`: the release keeps
  `landing`, the snapshot that draws the card in its new column scrolls
  it into view; spex 199, red only once the cursor sat elsewhere and the
  window was 800×400: two weaker drafts passed on the old code).
- tests: compile 14/0; units 444/444; spex 198 199 10 137 139 162 163 184
  22: all green; both repros replayed by hand on `:77`, no log errors.
  Full run not due (next at shift 194).
- checkpoint: `ddd2a64` (B-300), `869600e` (B-302); shift-end docs after.
- next: a feature if a question is answered; else a new core charter or
  C-10's untried items; the full run at shift 194.

## 20261016-233001
- kind: qa
- did: no question answered and no new INBOX item, so QA. The core is
  explored twice everywhere, so a new core charter, **C-18**: persistence
  of everything built since P2-01. By mouse, each followed by `qa
  restart` and a full snapshot diff (identical three times): blocked-by
  picks and ×, an editor `[[` link (blocked-by kept), a chain, a deleted
  blocker ("(deleted TODO) ×" and its × after restart), a renamed
  blocker, another client's link written mid-edit (Save kept it), a
  loop from another client (↻ kept; "Done ↻ loop" by design), a
  reparented subtask that blocks a TODO.
- found: **B-303** (S3): Delete all on a parent whose subtask blocks an
  open TODO asked only "It has 1 subtask."; U-011's blocks line counted
  the parent alone.
- fixed: B-303 (`confirm_delete.ex`: `below_blocks` counts open TODOs
  outside the subtree waiting on a subtask; a third line "Its subtasks
  block 1 open TODO."; the panel grows per line). Spex 191's 3rd
  scenario, red at that assertion first.
- tests: compile 14/0; units 444/444 (first run B-037's 394, rerun
  clean); spex 191 66 09 158 195: 5/5; replayed by hand on `:77` (two-
  and three-line confirms), no log errors. Then the owed full run's
  **upper half: 95/95** (1030 s); the lower half is the next shift's.
- checkpoint: `3bd849e` (B-303); shift-end docs after.
- next: the full run's lower half; C-18's leftovers; C-10.

## 20261017-001001
- kind: qa
- did: no question answered and no new INBOX item, so QA: priority 2,
  the owed full run's **lower half** (the upper passed at shift 193).
  Then C-18's leftover "chains at 300 TODOs across a restart": 309
  TODOs, a 60-long blocked-by chain plus a TODO waiting on 5, a snapshot
  (titles, status, links, waiting, Default order, board columns) before
  and after `qa restart`: identical under the same filter; the visible
  rows differ only by the restart's start filter (Top priority 25, by
  design). "row 29" searched: "waiting on 1" on 299-290, in chain order.
- found: nothing new. Not filed: 65 `add_blocker` calls in one burst
  overran the 5 s `sync` (setup only, not a gesture).
- fixed: nothing (no code changed).
- tests: full run complete: upper **95/95** (shift 193, 1030 s) + lower
  **103/103** (1236 s, this shift). No log errors on `:77`.
- checkpoint: `08675fb` (shift-end docs only).
- next: a feature if a question is answered; else C-18's last item (a
  waiter inside a deleted subtree), then C-10.

## 20261017-004001
- kind: qa
- did: no question answered and no new INBOX item, so QA. C-18's last
  item by mouse: a child waiting on its own parent; "Just this one" and
  "Delete all" both right (the confirm's "It blocks N" counts the
  parent's own subtask: a true fact, matches the pane, not filed);
  storage identical across `qa restart`. C-18 marked **explored**. Then
  C-10's leftover, a sort change with the cursor deep in a 300-card
  column: the cursor's column is right, but a column without the cursor
  kept its old offset through a new sort (**B-304**). While checking
  board hover, found the list coming back from the board at its top with
  the cursor's row out of view (**B-305**, core list pane).
- found: B-304 (S4, board), B-305 (S3, list). Hover: cards get no fill
  (list rows do), noted in C-10, not filed yet.
- fixed: B-304 (`kanban_pane.ex`: a new sort empties the scroll map
  before `show_cursor/1`; spex 200, red first). B-305
  (`todo_list_pane.ex`: `init/3` calls `ensure_cursor_visible/1`; spex
  201, red first).
- tests: compile 14/0; units 444/444 (twice); spex 200, 146, 137, 199:
  4/4; spex 201, 02, 10, 91, 138, 142, 200: 7/7 (a first run had 02 fail
  once as the first module, "the wheel changed nothing"; passed alone and
  on the rerun). Both repros replayed on `:77` at 309 TODOs; no log
  errors.
- checkpoint: `c863a0c` (B-304), `c783149` (B-305), `b8bb319` (shift end).
- next: a feature if a question is answered; else board hover (S4), then
  mark C-10 explored; then C-03.

## 20261017-011001
- kind: qa
- did: no question answered and no new INBOX item, so QA. C-10's last
  item: board cards got no hover fill under a resting pointer (**B-306**,
  S4), filed, spex 202 red first, fixed; checked by hand over the open
  pane, through an open Sort list, under the New TODO scrim, after a
  wheel turn and after a drag. C-10 marked **explored**. Then C-03's
  open S3, **B-296** (the calendar ran the list's keys on the hidden
  cursor: space completed a TODO it doesn't show): unit test and spex 203
  red first (real keystrokes), fixed as proposed. C-03 is now active;
  code-level suspicions in its day panel added to its checklist.
- found: B-306 (S4, board). C-03 suspicions noted, not filed (unshortened
  day-panel labels, no cap on a day's entries, the panel past a narrow
  frame).
- fixed: B-306 (`kanban_pane.ex`: requests `:cursor_pos`, `card_at/2`,
  the list's hover-drop rules; checkpoint `4588644`). B-296 (`keymap.ex`
  calendar clause in `in_scope?/2`; `commands.ex` `n`, `/`, Tab gain
  `:calendar`; `status_bar.ex` calendar hint; checkpoint `1d01d7a`).
- tests: compile 14/0; units 446/446 (+2); spex 202, 10, 162, 199, 200,
  137: 6/6; spex 203, 24, 46, 180, 30, 11, 32: 7/7. Both repros replayed
  on `:77`; no log errors.
  Full run, upper half (keymap touched): **99/99** (1049 s); spex 202
  rerun alone after pinning its probe's `^offset`: 1/1. Lower half due.
- checkpoint: `4588644` (B-306), `1d01d7a` (B-296), `23377ee` (shift end).
- next: the lower half of the full run; then a feature if a question is
  answered; else C-03's checklist (its day-panel suspicions first).

## shift 20261017-014001
- kind: qa
- did: no question answered and no new INBOX item, so QA. Priority 2
  first: the full run's lower half (due after B-296's keymap change):
  **103/103** (1234 s), so the full run is 202/202 with shift 196's
  upper 99/99. Then C-03's day panel: **B-307** (S4, a long title drawn
  whole ran over "due" and off the window) reproduced, spex 204 red
  first ("756 px wide in a row with 274 px before "due""), fixed.
  **B-308** (S4, with the pane open in a window under ~1520 px the
  panel slides under the details pane) reproduced at 1200×800, filed
  as a layout call.
- found: B-307 (S4), B-308 (S4), both calendar (peripheral).
- fixed: B-307 (`calendar_pane.ex`: `entry_label/2` shortens with "…"
  to the room before the kind; checkpoint `a5832b5`).
- tests: compile 14/0; units 446/446 (second run; first 435/446 straight
  after `qa spex`, B-037); spex 204, 24, 46, 203: 4/4; full run lower
  half 103/103. Repro replayed on `:77`; no log errors.
- checkpoint: `a5832b5` (B-307), `e201358` (shift end).
- next: a feature if a question is answered; else C-03's many-entries
  day (seed in `qa/.runtime/tools/seed_many.exs`), then B-308.

## shift 20261017-021001
- kind: qa
- did: no question answered and no new INBOX item, so QA. C-03's
  many-entries day: 40 TODOs due tomorrow listed 28, the 28th touching
  the status bar, the rest drawn below the window, wheel dead
  (**B-309**, S3). Spex 205 red first ("draws all 40 rows, the last at
  y 1290 in a 1005 px window"); fixed with the details pane's pager
  ("N earlier" / "+ N more") and a wheel rect, offset reset on a new
  day. Replay showed the first build paged the panel behind the New
  TODO dialog (B-089 again): the pane now keeps a `modal?` flag from
  the ViewStore; spex 205's third scenario red with the guard off.
  Then B-308: its hidden part was found to take presses through the
  details pane at 1200×800 (opened the New TODO dialog, and "Due
  tomorrow 10" from blank Subtasks space), so S3; spex 206 red first,
  fixed in `layout/1` (the panel gives way to 200 px, then the grid).
  C-03's checklist finished by hand: Esc, ‹ ›, out-of-month days, "+
  TODO on this day" on Dec 1, a due date moved from the pane (clean).
- found: B-309 (S3); B-308 raised S4 → S3.
- fixed: B-309, B-308 (`calendar_pane.ex` only).
- tests: compile 14/0; units 446/446; spex 24, 46, 203, 204, 205, 206:
  6/6. Both repros replayed on `:77`; no log errors.
- checkpoint: `bc27360` (B-309), `f0f2c30` (B-308), `95e08eb` (shift end).
- next: a feature if a question is answered; else C-11; full run due
  ~shift 201.

## shift 20261017-023001
- kind: qa
- did: no question answered and no new INBOX item, so QA: C-11
  (menubar and settings). Re-picking the ticked zone or view unticked
  it (**B-310**, S3): spex 207 (pixel-probes the tick boxes) red first
  ("ticked zone rows were []"), fixed by `sync_menus/2` after each
  Toggle's value change. A press on a menubar icon through a dialog's
  scrim also opens the menu (**B-311**, S4, upstream: IconMenu takes
  the whole window's presses; patch proposed). In a 1000×600 window the
  Settings menu ran off the bottom, Save unreachable (**B-312**, S3):
  spex 208 red first ("Save … ends at y 704.5 in a 600-px window"),
  fixed by giving the IconMenu `max_dropdown_height: room_below`; its
  scrollbar drag reaches Save. The wheel still can't scroll it
  (**B-313**, S4: B-278's capture drops it). Checked clean: hover-
  switching, TODO menu items, greyed rows, zone save + restart, five
  bad settings files.
- found: B-310 (S3), B-311 (S4), B-312 (S3), B-313 (S4).
- fixed: B-310, B-312 (`tools_bar.ex` only).
- tests: compile 14/0; units 446/446; spex 207, 208, 32, 123, 178:
  5/5. Both repros replayed on `:77`; no log errors.
- checkpoint: `4dfde48` (B-310), `ca0084b` (B-312), `94303d1` (shift end, before this line).
- next: a feature if a question is answered; else the full run (due),
  then C-14.

## shift 20261017-030001
- kind: qa
- did: no question answered and no new INBOX item, so QA. The full
  run's **upper half** (due after B-310/B-312's `tools_bar.ex`):
  **99/99**, 1056 s. Beside it, C-14 (help, status bar, shell) by
  reading, then by hand: in a 1000×500 window the Keyboard shortcuts
  panel (572 px) ran off both edges, heading cut and "esc or click to
  close" below the window (**B-314**, S4): spex 209 (pixel probe on the
  panel's fill at the window's top and foot) red first ("covers the
  window's row y 2"), fixed by closing the lines up to the room (15-22
  px). README's key table had no `c` (**B-315**, S4, docs, fixed). Esc
  on the calendar does nothing though the command's own description
  says it returns (**B-316**, S4, open, patch in the entry). Checked
  clean: Help reached over a New TODO draft (B-311's route) keeps the
  draft; no boot "database is locked" in 12 logs; status bar is C-17's.
- found: B-314 (S4), B-315 (S4), B-316 (S4).
- fixed: B-314 (`help_overlay.ex`), B-315 (README.md).
- tests: compile 14/0; units 446/446; spex upper half 99/99; spex 209,
  12: 2/2. Repro replayed on `:77` at 1000×500 and 1680×1005; no log
  errors.
- checkpoint: `9ad4fa5` (B-314, B-315), `d08bd23` (shift end, before this line).
- next: a feature if a question is answered; else the lower half of the
  full run, then C-15.

## shift 20261017-033001
- kind: qa
- did: no question answered and no new INBOX item, so QA. The full
  run's **lower half** (due): **109/109**, 1276 s
  (`qa/.runtime/spex-20261017-033049.log`); with shift 200's upper half
  the whole suite is green. Beside it, C-15 by reading (the pane and list
  reframe paths, the pure-draw dropdowns, `query_lang` date values),
  then by hand at 1000×1000: list, pane, editor, dialog, board, calendar
  fit, but the pane's foot has no "+ blocked by…" field under 1060 px
  wide, so a blocked-by link can't be added at all there (**B-317**, S3,
  open; B-282 only covered 1060-1259). Learnt: `qa resize` only sends a
  reshape and the QA window is fixed at 1680×1005, so 1920×1080 can't be
  checked here (noted in CHARTERS C-15 and STATE). 1205×700 clean.
- found: B-317 (S3).
- fixed: none (no code changed).
- tests: spex lower half 109/109 (upper 99/99 shift 200); compile and
  units not rerun (no code changed since shift 200's 14/0, 446/446).
- checkpoint: `7224f69` (docs), then a final one at shift end.
- next: a feature if a question is answered; else B-317, then C-15's
  resize-mid-gesture checks.

## shift 20261017-040001
- kind: qa
- did: no question answered and no new INBOX item, so QA: **B-317**
  (S3, core: details pane), STATE's next item. Under ≈1060 px wide the
  pane's "+ blocked by…" was parked (no room right of Delete), so no
  route at all to add a link. Now `blocker_pick_place/1` gives it its own
  row above Complete/Edit/Delete when the window is tall enough for
  History; History shows 2 lines there (pager steps by 2), and the
  candidates box, drawn after the pickers, opens upward over History.
  Then checked the fix across resizes by hand: text and focus survive the
  move from foot to own row; but a shrink to 1000×700 parks the focused
  field and Enter linked a TODO nobody could see (**B-318**, S3, B-213's
  twin): fixed with the same note line, "Enter adds blocked by: X".
- found: B-318 (S3).
- fixed: B-317, B-318 (`todo_details_pane.ex` only).
- tests: spex 183 (new 1000×1000 scenario) red first, spex 210 (new) red
  first; then 210 + 122 + 182 + 183 4/4, 64 + 187 + 194 3/3; units
  446/446 (one B-037 rerun); compile 14 / 0. Both repros replayed by hand
  on `:77` (shots `…/20261017-0405*-b317-*`, `…-041725-b318-note.png`);
  no log errors. Spex craft: keys typed straight after the focus wait
  were lost in 210's first form; a 200 ms settle fixed it (noted B-318).
- checkpoint: `360e61f` (B-317), `27cec09` (B-318), then a final one.
- next: a feature if a question is answered; else C-15's resize-mid-
  gesture checks, then core pass-2. Full run due shift 205.

## shift 20261017-042001
- kind: qa
- did: no question answered and no new INBOX item, so QA: **P2-04 pass
  2** (cross-view consistency, core), the oldest-passed core angle with
  leftovers: the confirms while another memex client writes, then the
  board's own writes against the list and pane. A rename under an open
  delete confirm keeps the old title in the dialog (by design: read
  once). A subtask another client adds under an open 2-button delete
  confirm was left pointing at the deleted parent, no history line
  (**B-319**, S3, fixed: plain Delete now goes through
  `delete_keeping_children`). Board drag / checkbox / pane Reopen /
  subtask tick all agree with list and pane; but a blocker finished on
  the board still read like an open one on the waiter's pane "Blocked
  by" line (**B-320**, S4, fixed: "(done)" / "(cancelled)"). The inverse
  of B-319: "Delete all" takes a late subtask the dialog never counted,
  and the status line says "and 1 subtask" for 2 (**B-321**, S3, open on
  **Q-055**, with a recommended ~30-line plan).
- found: B-319 (S3), B-320 (S4), B-321 (S3).
- fixed: B-319 (`confirm_delete.ex`), B-320 (`todo_details_pane.ex`);
  `MemexSeeder.add_subtask_as_another_client!/2` added.
- tests: spex 211 red first, then 211 + 09 + 66 + 191 + 195 5/5; spex 212
  red first, then 212 + 179 + 186 + 188 4/4 and the other ten blocked-by
  spex 10/10; units 446/446 (one B-037 rerun); compile 14 / 0. Both
  repros replayed by hand on `:77`, no log errors.
- checkpoint: `bf7e3d7` (B-319), `9a9e6cf` (B-320), then a final one.
- next: a feature if a question is answered (Q-055 has a ready plan);
  else "Complete anyway?" under another client's writes, C-15's rest.
  Full run due shift 205 (210-212 not yet in one).

## shift 20261017-044001
- kind: qa
- did: no question answered and no new INBOX item, so QA: **P2-05 pass
  2** (scale, core) on what came after its first pass (2026-10-14): the
  tree, blocked-by order, `is:waiting`. 349 TODOs, 8 parents with 5
  subtasks, a 60-long blocked-by chain, written as another client. A
  search hiding the chain's middle let its end jump above its start
  ("Bulk row 115" above the 150-159 it waits on): **B-322** (S3, fixed:
  `Blockers.sibling_order/2` orders the matches over the whole top-level
  group, so a wait through a hidden row still counts and a loop breaks
  where the unfiltered list breaks it). Measured: tree 3 ms, store search
  5 ms, list pane re-render <= 120 ms at 349; the ~1.5 s screen trail on
  `:77` is the software driver (no bug). Clicks after scrolling an
  expanded tree exact; `is:waiting` 59 in chain order; restart 5 s,
  intact; a held row drag auto-scrolled ~80 rows and dropped exactly.
- found: B-322 (S3).
- fixed: B-322 (`lib/core/blockers.ex`, `lib/core/tree.ex`).
- tests: tree unit test red first, then tree + blockers 50/50; spex 213
  red first (old order), then 213 + 187 + 188 + 04 + 192 + 99 6/6; units
  447/447; compile 14 / 0. Replayed by hand at 349, no log errors.
  Then 11 spex near the change (03, 29, 59, 96, 108, 181, 186, 190,
  210-212): 10/10 + 03 invalid (its setup reset timed out on my 349-row
  memex: no `qa reset` first, the known gotcha), 03 alone 1/1.
- checkpoint: `005a6d1` (B-322), then a final one.
- next: the full spex run (due shift 205; 210-213 never in one), then a
  feature if a question is answered; else P2-03 pass 2 (mouse only).

## shift 20261017-050001
- kind: qa
- did: no question answered and no new INBOX item, so QA. The full run
  was due: ran the **lower half** (107 files, 113 tests incl. 210-213,
  never in a full run before): **113/113**, 1309 s
  (`qa/.runtime/spex-20261017-050051.log`). Meanwhile a static read of
  the post-10-14 mouse controls for P2-03 pass 2 (mouse only) gave five
  suspicions; the first tried: a double-click on a blocker's × in the
  details pane removed the next blocker too (its × slides under the
  pointer): **B-323** (S3, fixed: the × now holds the pointer for the
  double-click via `Dropdown.hold_after_pick/2`; one file).
- found: B-323 (S3).
- fixed: B-323 (`lib/gui/components/todo_details_pane.ex`).
- tests: spex 214 red first (`links now: []`), then 214 + 179 + 182 3/3;
  units 447/447; compile 14 / 0. Replayed by hand on `:77` (dclick the
  first × removes one; a later single click removes the other; no log
  errors). 214 appended to the lower half.
- checkpoint: `68d100e` (B-323), final `308ecf7` (docs).
- next: the upper half of the full run; then P2-03 pass 2's other
  double-click suspicions (listed in B-323), then the rest of the pass.

## shift 20261017-053001
- kind: qa
- did: no question answered and no new INBOX item, so QA. Ran the
  **upper half** of the full run: **99/99**, 1066 s
  (`qa/.runtime/spex-20261017-053033.log`); with shift 205's lower half
  113/113, the whole suite is green. Then P2-03 pass 2 (mouse only), the
  first of B-323's "same family" suspicions: a double-click on a tag
  chip in the details editor or the New TODO dialog removed that label
  and the next one, which slid under the pointer: **B-324** (S3, fixed:
  both `{:tag_remove, _}` clauses hold the pointer with
  `Dropdown.hold_after_pick/2`; two files).
- found: B-324 (S3).
- fixed: B-324 (`lib/gui/components/todo_details_pane.ex`,
  `lib/gui/components/new_todo_dialog.ex`).
- tests: spex 215 red first (`labels now: [], want ["bravo"]`), then
  215 + 58 + 214 + 27 5/5; units 447/447; compile 14 / 0. Replayed by
  hand on `:77` (stored tags `["#TODO", "bravo"]`, no log errors). 215
  appended to the lower half.
- checkpoint: `cbf4ba7` (B-324), then a final one (docs).
- next: a feature if a question is answered; else P2-03 pass 2's caret
  double-click at the scrolled bottom, then the rest of B-323's list.

## shift 20261017-060001
- kind: qa
- did: no question answered and no new INBOX item, so QA: P2-03 pass 2
  (mouse only), B-323's "same family" suspicions 2 and 3. A caret
  double-clicked at the list's scrolled bottom shut that parent and the
  one whose caret slid under the pointer as the list clamped: **B-325**
  (S3, fixed: the caret's guard matches by point as well as uuid, as the
  checkbox's B-232 does). A pane subtask check double-clicked at 1280×800
  answered the 3-way complete confirm it opened, completing the TODO
  unasked: **B-326** (S3, fixed: the check holds the pointer with
  `Dropdown.hold_after_pick/2`; a time-only guard on the confirm's
  buttons was tried first and reverted, it broke spex 97/135/193).
  ConfirmDelete checked by geometry at 1680/1280/1000 wide: no overlap.
- found: B-325 (S3), B-326 (S3).
- fixed: B-325 (`lib/gui/components/todo_list_pane.ex`), B-326
  (`lib/gui/components/todo_details_pane.ex`).
- tests: spex 216 red first (`the second press shut "Water the plants"
  as well`), then 216 + 131 + 99 + 102 4/4; spex 217 red first (`the
  second press answered the confirm`), then 217 + 97 + 193 + 135 5/5 and
  67 + 190 + 29 + 214 4/4; units 447/447 (twice); compile 14 / 0. Both
  replayed by hand on `:77`, no log errors. 216, 217 appended to the
  lower half.
- checkpoint: `8a753b2` (B-325), `a1e4d45` (B-326), final `bdfbadb` (docs).
- next: a feature if a question is answered; else P2-03 pass 2's blocker
  candidate over History's "+ N earlier", then the rest of the pass.

## shift 20261017-062001
- kind: qa
- did: no question answered and no new INBOX item, so QA: P2-03 pass 2
  (mouse only). A "+ blocked by…" candidate double-clicked at 1000×800
  made the link, then the second press paged History back over the line
  saying so: **B-327** (S4, fixed: the pick holds the pointer, as do
  "make subtask of…" picks). A "Blocks" name double-clicked opened the
  waiting TODO and the second press hit the × its pane draws there,
  removing the link unasked: **B-328** (S3, fixed: every pane press that
  opens another TODO holds the pointer; a pane subtask row double-click,
  which jumped two levels, checked by hand). Complete anyway on the
  board by mouse: confirm survives a double-click, finishes only that
  TODO. By geometry: no confirm
  button lies under a board checkbox or the pane's Complete/Delete that
  opens it, down to 800 wide.
- found: B-327 (S4), B-328 (S3).
- fixed: B-327, B-328 (`lib/gui/components/todo_details_pane.ex`, two
  `handle_input` clauses).
- tests: spex 218 red first (`History hides the new line … "2 newer"`),
  spex 219 red first (`the second press removed the link: []`); then 219
  + 127 + 166 + 179 + 69 + 70 + 63 + 218 + 29 9/9 and 218 + 104 + 182 +
  210 + 214 (4/5 on 218's own wrong regex, then 1/1); units 447/447
  (twice); compile 14 / 0. Both replayed by hand on `:77`, no log
  errors. 218, 219 appended to the lower half.
- checkpoint: `6d9217c` (B-327), `ef64874` (B-328), then a final one
  (docs).
- next: a feature if a question is answered; else P2-03 pass 2's
  Complete anyway and History's pager by mouse, then the rest.

## shift 20261017-064001
- kind: qa
- did: no question answered and no new INBOX item, so QA: P2-03 pass 2
  (mouse only) continued. Complete anyway by mouse from the list
  checkbox, the pane's Complete and the Status dropdown: Cancel (also
  double-clicked) changes nothing, Complete anyway (double-clicked)
  finishes only that TODO. History's pager at 1680 and 1000×800, the
  "(deleted TODO) ×" and "↳ parent" double-clicked: all clean. Text typed
  in "+ add a subtask…" was dropped by **New subtask…** beside it, and the
  leftover then refused every row switch ("editing in progress") with no
  mouse way to empty it: **B-329** (S3, fixed: the press carries the text
  into the dialog's title and empties the field). A "Make subtask of…" row
  double-clicked beside the New TODO dialog closed it on the scrim:
  **B-330** (S4, fixed: the parent and `[[` picks hold the pointer). A
  similar-title row double-clicked opened its TODO's Planned picker:
  **B-331** (S4, fixed the same way).
- found: B-329 (S3), B-330 (S4), B-331 (S4).
- fixed: B-329 (`lib/gui/components/todo_details_pane.ex`
  `press(:new_subtask)`), B-330 + B-331
  (`lib/gui/components/new_todo_dialog.ex`, the `@similar_ids` clause).
- tests: spex 220 red first (`the subtask field still holds the typed
  title behind the dialog`), then 220 + 101 + 114 + 93 4/4, 45 + 29 2/2;
  spex 221 red first (`the second press closed the dialog`), then 221 +
  103 + 120 + 152 + 157 + 215 + 220 7/7; units 447/447 (twice); compile
  14 / 0. B-331: 221's scenario 2 red on the old code (`opened a date
  picker: ["October 2026"]`), then 221 + 103 + 61 3/3, 127 + 79 + 121
  3/3, units 447/447. All three replayed by hand on `:77`, no log errors.
  220, 221 appended to the lower half.
- checkpoint: `0c42c5b` (B-329), `9db548c` (B-330), `f81816d` (B-331), then a final one
  (docs).
- next: the full run's lower half (due shift 210); then a feature if a
  question is answered, else P2-03's leftovers (pane `[[` link, board
  Complete anyway over 6+ cards, History's pager at 1280).

## shift 20261017-070001
- kind: qa
- did: the full run's lower half (due shift 210): **121/121 passed** in
  1383 s (`qa/.runtime/spex-20261017-070040.log`). While it ran, P2-03
  pass 2 (mouse only) by reading: neither confirm held the pointer after a
  mouse answer, so the second press of a double-click on Delete, Keep,
  Just this one, Complete all/anyway or Cancel landed on the list row the
  dialog had covered and opened it: **B-332** (S3, fixed).
- found: B-332 (S3).
- fixed: B-332 (`lib/gui/components/confirm_delete.ex`,
  `lib/gui/components/confirm_complete.ex`: `held/2` +
  `Dropdown.hold_after_pick`; `lib/gui/widgets/dropdown.ex`:
  `end_pick_hold` tolerates a host with no `open_dropdown`).
- tests: spex 222 red first (`the second press opened the TODO behind the
  dialog`), then 222 + 09 + 136 + 86 4/4; units 447/447; compile 14 / 0.
  Replayed by hand on `:77`, no log errors. 222 appended to the lower half.
- checkpoint: `3b56eab` (B-332), then a final one (docs).
- next: the full run's upper half (shift 211); then the complete confirm's
  answers by hand over the board; History's pager at 1280.


## shift 20261017-073001
- kind: qa
- did: the full run's upper half (due shift 211): **99/99 passed** in
  1049 s (`qa/.runtime/spex-20261017-073047.log`); with shift 210's lower
  half 121/121 the suite is green (the lower half predates B-332). While
  it ran, P2-03 pass 2 (mouse only) by reading: the New TODO dialog's
  Create and Cancel and the details editor's Save and Cancel held nothing
  after a press, so a double-clicked Create opened the list row behind
  the dialog, and at 1280 wide the editor's Save put the keyboard in
  "+ blocked by…": **B-333** (S3, fixed).
- found: B-333 (S3).
- fixed: B-333 (`lib/gui/components/new_todo_dialog.ex`,
  `lib/gui/components/todo_details_pane.ex`: `Dropdown.hold_after_pick`
  after each of the four presses).
- tests: spex 223 red first (`the second press opened the TODO behind the
  dialog`), then 223 + 05 + 07 + 221 + 222 5/5; units 447/447; compile
  14 / 0. Replayed by hand on `:77` (Create over `qa bulk 30`; Save at
  1280×800), no log errors. 223 appended to the lower half.
- checkpoint: `cd53fcb` (B-333), final `338fa78` (docs).
- next: the full run's lower half (shift 212); then P2-03's leftovers.


## shift 20261017-080001
- kind: qa
- did: the full run's lower half (due shift 212): **123/123 passed** in
  1391 s (`qa/.runtime/spex-20261017-080038.log`, 222 and 223 included);
  with shift 211's upper 99/99 the whole suite is green. While it ran,
  P2-03 pass 2 (mouse only) by reading: shift 211's two suspicions clear
  (Edit's second press meets the editor's panel; New TODO's meets the
  time-guarded scrim), and the search's × clears twice, harmlessly. A
  search suggestion double-clicked did something unasked: the first press
  blurred the bar and the second opened the list row under the popup, or
  picked the value redrawn there: **B-334** (S3, fixed).
- found: B-334 (S3).
- fixed: B-334 (`lib/gui/components/tools_bar.ex`: both `{:bar_suggest,
  _}` clauses end with `Dropdown.hold_after_pick`); spex 28's same-spot
  pause 500 → 700 ms.
- tests: spex 224 red first (`the second press opened a TODO under the
  popup`), then 224 + 28 + 04 + 124 4/4; units 447/447 (second run);
  compile 14 / 0. Replayed by hand on `:77`, no log errors. 224 appended
  to the lower half.
- checkpoint: `97e5d8a` (B-334), then a final one (docs).
- next: a feature if a question is answered; else P2-03's by-hand
  leftovers; then B-334's family (other popups that redraw in place).

## shift 20261017-083001
- kind: qa
- did: P2-03's by-hand leftovers (STATE Next up 1, no question answered):
  over a Blocked column of 7 cards, Complete anyway and Cancel
  double-clicked (`qa dclick`) do only what a click does; History's pager
  at 1280 by geometry. Then B-334's family (Next up 2) by reading and by
  hand with a person's 200 ms double-click: the tag band's label press
  held nothing in the dialog or the editor (**B-335**), and a day
  double-clicked in the pane's Planned calendar at 1280×700 pressed New
  subtask… under it (**B-336**). P2-03 now explored twice (one leftover:
  the dialog's Due calendar).
- found: B-335 (S3), B-336 (S3), B-337 (S4, the pane's calendar drawn
  under the subtask fields; cause and fix in the entry).
- fixed: B-335 (`new_todo_dialog.ex`, `todo_details_pane.ex`: both
  `{:tag_suggestion, _}` clauses end with `Dropdown.hold_after_pick`);
  B-336 (`todo_details_pane.ex`: the four date handlers hold the
  calendar's rect, `hold_calendar/2`).
- tests: spex 225 red first in both scenarios (`labels now: ["dclka",
  "dclkb"]`), then 225 + 215 + 58 + 05 + 125 5/5; spex 226 red first
  (`the second press opened :new_todo under the calendar`), then 226 +
  23 + 55 + 101 + 220 5/5; units 447/447; compile 14 / 0. Both replayed
  by hand on `:77`, no log errors. 225, 226 appended to the lower half.
- checkpoint: `39fb71f` (B-335), `5e54e78` (B-336), then a final one
  (docs).
- next: a feature if a question is answered; else B-336's dialog
  leftover and B-337; full run at shift 215.

## shift 20261017-085001
- kind: qa
- did: B-336's leftover (STATE Next up 2): the New TODO dialog's Due
  calendar double-clicked at 1280×700 (a day over the scrim: Due set,
  draft and dialog kept) and at 800×500 (no day above the foot, B-229):
  clean, nothing filed. B-337 fixed. Then P2-06 pass 2 (hostile input) on
  the post-10-14 core fields by hand: "+ blocked by…" (shortcut
  characters, case and spaces, a three-line paste, its own title, a
  duplicate, a loop: all right or by design), "↳ make subtask of…"
  (shortcut characters, 300-char word), the editor's `[[` picker (Esc,
  a mid-text pick, nested `[[[[`). P2-06 explored twice.
- found: B-338 (S3, upstream: contrib `Wrapping.word/3` drops a wrapped
  line's leading spaces, so the caret is drawn right of where typing
  lands; patch in the entry), B-339 (S4: brackets, or prose after an
  unclosed `[`, typed before a link vanish from the viewer).
- fixed: B-337 (`todo_details_pane.ex`: the DatePickers go last in
  `pickers/6`); B-339 (`lib/core/links.ex`: `segments/1` splits a display
  text at its last `[`; memelex's match set unchanged).
- tests: spex 227 red first (`{863.0, 588} shows {50, 52, 65}, an
  uncovered day {40, 40, 45}`), then 227 + 226 + 23 + 55 + 101 + 220 6/6;
  B-339's unit tests 3 red, then links + query_lang 56/56; spex 228 red on
  the old `links.ex` (`the viewer dropped the [[`), then 228 + 107 + 152 +
  156 4/4; units 448/448 (rerun; B-037 straight after spex); compile
  14 / 0. Both replayed by hand on `:77`, no log errors. 227 and 228
  appended to the lower half.
- checkpoint: `932cb8f` (B-337), `292cadc` (B-339), `30d58f1` (spex
  228), then a final one (docs).
- next: a feature if a question is answered; else the full run at shift
  215; then P2-06 pass 2's leftovers (the dialog's `[[` picker).

## shift 20261017-092001
- kind: qa
- did: no answered question, so the shift-215 full run: the upper half
  (`qa spex $(cat qa/.runtime/spex-upper-half.txt)`). Then P2-06 pass
  2's leftover by hand on `:77`: the New TODO dialog's `[[` picker with
  hostile text (`a "q" <&> ? n x / [[pla`: every key in the field, no
  shortcut), Down + Enter pick, a hand-typed `]]` (closes; Backspace
  reopens), a two-line Ctrl+V ending in `[[cob` (opens on the last line;
  a click picks), Ctrl+Enter (stored text exact; one `mentions` link and
  cobalt's backlink), an 800-px window (Enter is a plain newline), Esc ×3
  parking and a resize (no stale picker). P2-06 pass 2 done.
- found: nothing new. The menubar past x 800 at 800 px is Q-009's
  answer (fit to ~950), not filed.
- fixed: nothing (no code changed).
- tests: upper half **99/99** (1091 s,
  `qa/.runtime/spex-20261017-092113.log`); compile 14 boundary / 0
  other; no log errors in the hand session. Units not rerun (no code
  change since shift 214's 448/448).
- checkpoint: `3d7a663` (docs).
- next: a feature if a question is answered; else the lower half of the
  full run; then P2-08 pass 2 on the post-10-14 core spex.

## shift 20261017-095001
- kind: qa
- did: no answered question and no new INBOX item, so the full run's
  lower half (`qa spex $(cat qa/.runtime/spex-lower-half.txt | tr '\n'
  ' ')`). While it held `:77`, P2-08 (spex honesty) pass 2 by reading:
  spex 150-228 grepped for `send_text` / `send_keys` / store actions in
  place of a gesture (none in the core; 182's loop setup is commented
  setup), 182/192/218/220 read through (real presses, `Keyboard.type`,
  store-side asserts; the 60 ms double-clicks sit inside the 500 ms
  hold). Looked at New subtask… over a parked dialog draft: its title is
  replaced, as B-329 chose; not filed.
- found: an open **lead**, not yet a bug: spex 177/192 sleep 500 ms after
  pressing the search box because keys typed at once were dropped (focus
  already `:search`), and nobody has timed a person's click-to-type gap.
  Probe written: `qa/patches/typeahead_probe.exs` (0-200 ms gaps;
  "check" shows whether an early `c` opens the calendar). Not run: the
  half ended 10:16.
- fixed: nothing (no app code changed).
- tests: lower half **126 passed, 2 invalid** (1528 s,
  `qa/.runtime/spex-20261017-095026.log`): 04 and 179 died in
  `setup_all` (`TodoStore.sync` 5 s time out in the reseed, the known
  flake); both green alone, **2/2** (`…/spex-20261017-101620.log`). With
  shift 215's upper 99/99 the full run is green. Units/compile not rerun
  (no code change since shift 214: 448/448, 14 / 0).
- checkpoint: `5f6c824` (docs).
- next: a feature if a question is answered; else run the type-ahead
  probe on the search box, then the pane's fields; then P2-08 pass 2's
  hand replays (179-192, 152/157, 218-228).

## shift 20261017-102001
- kind: qa
- did: no PAUSE, no new INBOX item, no answered question, so STATE's
  next-up: the **type-ahead lead** (P2-08 pass 2), then P2-08's hand
  replays. Ran `qa/patches/typeahead_probe.exs` and wrote five more
  (`typeahead_{keys,pane,tab,enter,burst}_probe.exs`), all real
  `QaDriver` keys.
- found: nothing filed. Keys pressed within ~40 ms of a press on the
  search box or the pane's subtask / "make subtask of…" / "+ blocked by…"
  fields are dropped (gap 0: "cobalt" → "balt"; 30 ms "heck"; 50-60 ms
  and up intact) and never leak (no calendar from `c`, no editor from
  `e`). No person types that soon after a click, so the spex' settles are
  craft, not a hidden bug. `/` and `n` then typing at 0 ms, the dialog's
  Tab between fields, three subtasks with Enter between, and "/cob⏎⏎" /
  "/pla⏎j⏎" bursts all lose nothing. Editor Tab into the description
  puts the caret at its start: B-032's recorded choice.
  Hand replays (real clicks/keys, store + shots): 152, 157, 179, 182,
  186-187, 190, 191, 192, 228; at a person's double-click (150-350 ms)
  222, 223, 224. All honest. Seen and left as designed: the pane keeping
  a TODO the search hides (Q-033/B-123), the cursor staying put after
  Create (user story S2).
- fixed: nothing (no app code changed).
- tests: none run (no code change since shift 214: units 448/448,
  compile 14 / 0; last full run green, shifts 215-216).
- checkpoint: `e04ff3e` (docs only; this line added after it).
- next: a feature if a question is answered; else finish P2-08's hand
  replays (218-221, 225, 227 at a person's double-click), then a second
  pass on P2-01 or P2-07.

## shift 20261017-104001
- kind: qa
- did: no PAUSE, no new INBOX item, no answered question (QA turn).
  Finished **P2-08 pass 2**: hand replays of spex 218, 219, 220, 221,
  225, 227 with real clicks/keys, double-clicks at a person's pace
  (`QaDriver.click` 200-300 ms apart), store + shots. All honest; P2-08
  now explored twice. Also at 200 ms: pane Complete, list checkbox, New
  TODO, TODO menu icon: all held. Then **P2-01 pass 2** (persistence of
  what was built since pass 1): pane subtasks (Unicode title), Just this
  one / Complete all / Delete all, two blocker links + one ×, editor label
  add + chip × + `[[` link; `qa/patches/persist_snapshot.exs` before and
  after `qa restart`: identical twice, backlink kept, deleted subtree
  stays gone. A second client mid-edit: a link added shows live and
  survives Save; a link removed isn't resurrected by Save; a description
  rewrite keeps a half-typed subtask. **P2-07**: 13 hostile date queries
  in the search box: free text by contract, no errors.
- found: nothing new (bracket-match boxes in fields: contrib's, seen in
  B-339; ☕ tofu: B-027; the menu's hidden `n`: B-157).
- fixed: nothing (no app code changed).
- tests: none run (no code change since shift 214: units 448/448,
  compile 14; last full run green, shifts 215-216).
- checkpoint: `3a48a89` (docs only; this line added after it).
- next: a feature if a question is answered; else new core charters
  from the double-click/hold family and narrow-window pane controls.

## shift 20261017-110001
- kind: qa
- did: no PAUSE, no new INBOX item, no answered question (QA turn).
  Wrote **C-19** (the pane's dropdowns, the search popup and pane
  controls double-clicked at a person's pace, in narrow windows) and ran
  its first pass: Status/Priority rows over the Due/Planned pickers,
  description, New subtask… (1000×800) and Delete (1280×700), Status
  Done whose confirm puts Complete all under the pointer, search facet
  and value rows at 1000×800: every second press held.
- found: **B-340** (S2, upstream; Q-056): contrib `TextField` has no
  `handle_update/3`, so each in-place re-init re-runs `init/3` and stacks
  another caret-blink timer. Measured 19 flips in 2 s on the search field
  after two resizes (visible 23%), and the pane's "+ blocked by…" /
  "make subtask of…" gain a timer per TODO opened (10 → 21, 22 → 36
  flips after three opens). Caret mostly invisible; timers leak.
  Contrib patch and app-side plan in the entry. **B-341** (S4, open):
  the pane's Priority list reads "P1" … "P89" while the New TODO
  dialog's same ladder says "P1 — now" / "P89 — someday". Also: the
  dialog at 1000×800 (lists open upward; P3 double-clicked over the
  Description held).
- fixed: nothing (no app code changed). Probes added:
  `qa/patches/crop.py` (zoom a shot, no PIL), `blink_rate.exs`,
  `field_state.exs`.
- tests: none run (no code change since shift 214: units 448/448,
  compile 14; last full run green, shifts 215-216).
- checkpoint: `b0e2732` (docs + probes only; this line added after it).
- next: a feature if a question is answered; else B-340's app-side half
  (stable params for the three fields), then C-19's leftovers.

## shift 20261017-112001
- kind: qa
- did: no PAUSE, no new INBOX item, no answered question (QA turn; Q-056
  option 1 lets a shift start B-340's app-side half). Traced every
  in-place re-init reaching a live TextField (`qa/patches/
  update_trace.exs`, new: prints which param keys changed): a switch
  between open TODOs re-inits nothing; the pane's two pickers re-inited
  twice per pane open from closed and per resize (the B-206 live-merge
  added `initial_cursor`/`focused`, the next switch reset it to `%{}`;
  widths changed with parking and narrow windows); the search field once
  per toolbar layout change (width + `search_live`).
- fixed: **B-340** app-side (S2): the search field and the pane's
  "↳ make subtask of…" / "+ blocked by…" keep one fixed param (born at
  the max width, no live merge) and are sized in place by
  `{:update_settings, %{frame: …}}` after a render, only when the width
  changed (`todo_details_pane.ex` `size_pickers/1`, `picker_widths/1`;
  `tools_bar.ex` `size_search/1`; the `parent_field_text`,
  `blocker_field_text`, `search_live` state is gone). Before: pickers 27
  flips / 2 s; after: 0 re-inits, every field 4-5, visible ~50%; typing
  survives a resize; the original 1000×800 search repro 5 flips, 92/200.
  Contrib patch still wanted (Q-056); the editor's four fields still
  re-init on a resize while editing.
- spex: **229** (films "+ blocked by…" for 3 s via `qa/lib/xgrab.py`
  after five opens and two resizes): failed on the old code (21 changes,
  8 allowed), passes on the fix (6). Also green: 104, 105, 116, 123, 153,
  154, 159, 182, 183, 210, 218.
- tests: units 448/448 (third run; two straight after spex flaked,
  B-037); compile 14 boundary warnings (baseline).
- checkpoint: `a3e4171` (code + spex + BUGS entry; STATE/LOG/CHARTERS
  after it).
- also fixed: **B-341** (S4): the pane's Priority list now says
  "P1 — now" / "P89 — someday" as the dialog's does; the hint was cut to
  "P89 — someda…" in the 150 px box, so the box is 170, lined up with
  Status and Planned (`todo_details_pane.ex`). Spex **230** failed on
  the missing hint, then on the truncation; passes. Also green 08, 20,
  26, 48, 64, 81, 100. Units 448/448, compile 14. Checkpoint `5afae83`.
- next: full spex run (due), then C-19's leftovers; the editor fields'
  resize re-init (bounded per edit session) when wanted.

## shift 20261017-115001
- kind: qa
- did: no PAUSE, no new INBOX item, no answered question (QA turn). Ran
  the due full spex run's **upper half**: **98/99** in 1069 s; 147
  ("no hover fill on the row under the pointer") then passed alone, a
  flake (log `qa/.runtime/spex-20261017-115131.log`). During the run,
  wrote B-340's remainder: the details editor's three fields took a new
  param on every resize (frame + B-203's live text merge), so each
  resize re-inited them and stacked a caret-blink timer.
- fixed: **B-340** editor fields (`todo_details_pane.ex` only): their
  params keep the size born with the edit session (`editor_born`, set
  with the draft in `sync_draft/1`); `size_editor_fields/1` sends the
  live size by `{:update_settings, %{frame: …}}` after each render;
  `reseed_fields/2` and `field_text` are gone. Patch also in
  `qa/patches/B-340-editor-fields.patch`.
- spex: **231** (edit, type, three resizes, film the title 3 s, type
  on): failed on the old code ("changed 19 times in 38 frames over
  3010 ms; one 500 ms blink allows 8"), passes on the fix. Also green
  111, 68, 07, 89.
- found: **B-342** (S4): five spex use an unpinned `binary-size(offset)`
  that Elixir 1.20 warns about at every spex load.
- tests: units 448/448 (second run; the first, straight after spex,
  398/448, B-037); compile 14 boundary warnings (baseline).
- checkpoint: `350a97b`.
- replayed by hand after the write-up: edit, two resizes, typing on:
  0 re-inits traced, "Water the plants now ok" kept with its caret.
- next: the lower half (231 is on its list), then B-342.

## shift 20261017-123001
- kind: qa
- did: no PAUSE, no new INBOX item, no answered question (QA turn). Ran
  the due full spex run's **lower half**: **131/131** in 1465 s (log
  `qa/.runtime/spex-20261017-123054.log`). Beside it, at
  code level, the build's own noise:
- fixed: **B-342** (S4): `binary-size(^…)` at all eight spex sites (25,
  27, 31, 147, 164) and three in `png.ex`/`app_reset.ex`; no "pin operator" warning
  left in a spex log.
- fixed: **B-003** (S3, open since shift 1): the boundary compiler is
  quiet: a forced compile in a copied build path
  reports **0** forbidden references (was 14). `QueryLang` exported from `TodoMe.Core`
  (`core.ex`); AppReset reads a dropdown's row height from option 0's
  own bounds instead of `GUI.Widgets.Dropdown.row_height/0`; spex 29
  reads parent, children and progress off the snapshot's `subtask_of`
  links and checks `has:subtasks` / `is:subtask` through the store's
  search and `match_count`. No `deps` widened.
- fixed: **B-343** (S4, filed): three plain compile warnings the loop
  left (`on_todo/2` unused, `Tuple.append/2`, an unused `todos`), and
  five more a forced compile showed (`@impl` ×2, `_y`, two spex
  aliases): app warnings 21 → 13, the rest listed in the entry.
- spex: lower half 131/131; then 29, 03, 147, 164, 178, 87 pass on the
  new tree.
- tests: units 448/448 (second run; the first, straight after spex,
  427/448, B-037); `qa compile` **0** boundary, 0 other warnings.
- checkpoint: `e0ad495` (`5559141`, `8aabbfb` before verification).
- next: a feature if a question is answered; else C-19's leftovers, then
  B-343's 13 remaining warnings.

## shift 20261017-130001
- kind: qa
- did: no PAUSE, no new INBOX item, no answered question (QA turn).
  C-19's core leftovers, at a person's pace (200-300 ms) by
  `QaDriver.click`, store + `qa view` + shots: the pane's Due month arrows
  double/triple-clicked, a pane day double-clicked, the New TODO dialog at
  1280×700 and 1000×800 (resize mid-draft), a dialog Due day
  double-clicked at 1000×800, the editor's tag band at 1000×800 (labels
  double-clicked at 200 and 300 ms, three chip rows, a tag written by
  another client under the open editor kept by Save). All held.
- found: **B-229 is wider than filed** (S3, upstream): the dialog is
  centred, so its Due calendar passes the window's foot in any window
  under ≈975 px tall: at 1280×700 nothing after the 17th can be pressed,
  at 1000×800 the last row is half cut and Clear is off. Ready patches:
  `qa/patches/B-229-datepicker-direction.diff` (contrib, `direction:
  :down | :up`, default `:down`; the patched file compiles) and
  `qa/patches/B-229-dialog-due-up.diff` (app, 9 lines). **Q-057** asks to
  put it in the next contrib bump with Q-056.
- fixed: **B-343** (S4): the last 13 warnings a forced compile showed
  (8 clause groups regrouped keeping clause order, 2 unused defaults, 2
  orphaned `@doc`s re-homed, spex 79's dead `opened && …`). A forced
  compile now prints 0 app warnings.
- tests: units 448/448 (second run; first 420/448, B-037); `qa compile`
  0 boundary, 0 other; spex 03, 07, 09, 42, 79, 104, 107, 182 pass (8/8).
- found and fixed: **B-344** (S3): at 1000×800 a press on a "+ blocked
  by…" row drawn over "+ add a subtask…" also focused that field
  (contrib TextField hears every press in its bounds), so `j`/space were
  typed into it. The pane now blurs the field when its focus comes from
  the blocker box or its held pick. Spex 232 failed first for the right
  reason, passes after; spex 101, 102, 105, 127, 135, 182, 218 (8/8);
  units 448/448; compile 0/0; replayed by hand.
- checkpoints: `f09eb81` (B-343), `26a9f7c` (B-344); docs after.
- next: a feature if a question is answered; else "↳ make subtask of…"
  rows in a short window; full spex run at shift 226.

## Shift 20261017-133001
- kind: qa
- charter: C-19 pass 2, the pane's pickers in short windows (STATE Next
  up 2): "↳ make subtask of…" at 1000×800 and 1280×700, "+ blocked by…"
  at 1280×700, the pane at 800×500 (pickers hidden by design).
- found and fixed: **B-345** (S3, list pane): at 1000×800 "↳ make subtask
  of…" moved the open TODO to the list's last row with only 4 px showing,
  and the list didn't follow (`on_screen?/2` counted any pixel). The
  destination test is now `wholly_on_screen?/2`. Spex 233 failed first
  ("the list's last row shows "Garden bed three""), passes after.
- found and fixed: **B-346** (S3, details pane): at 1280×700 a blocked-by
  pick over "↳ make subtask of…" also focused it (`j` typed in); and
  B-344's guard refused any press on "+ add a subtask…" while the box was
  up, so its typing went to "+ blocked by…". Both fields now blur and
  settle for 120 ms, taking the focus unless the box was pressed. Spex 234
  failed first with the pre-fix pane, passes after.
- tests: units 448/448 (twice); `qa compile` 0 boundary, 0 other; spex
  233, 100, 91, 104, 02 (5/5) after B-345; 234, 232, 104, 182, 101 (5/5)
  after B-346; both replayed by hand.
- checkpoints: `84e4d59` (B-345), `0005e7a` (B-346), `ea485c5` (docs).
- next: full spex half at shift 226; "↳ make subtask of…" where it
  switches place (≈1100-1230 wide). The candidate boxes staying up after
  their field blurs is by design (B-194), not a bug.

## Shift 20261017-135001
- kind: qa
- charter: C-19 pass 2 (STATE Next up 3): "↳ make subtask of…" where it
  switches place (beside New subtask… at 1182 px wide and up, beside the
  subtask rows below 1180): 1170/1178/1182/1230 wide, 640-800 tall.
  Typed query kept across a 1170 → 1230 resize (text, focus, the box
  follows the field); mouse picks stored at 1230×800, 1170×680 (4th row)
  and 1170×700; B-191's noted 2-px row gap over New subtask… is inert
  now (the box rect takes the press). 1170×640 hides the section and
  keeps the field's keyboard ("Enter moves under: …"), by design.
- found: no bugs. Asked **Q-058**: under 1060 wide and ≈680-790 tall
  the pane draws its subtasks but no "+ blocked by…" and no note (B-317
  left that band parked); recommended a place under "↳ make subtask of…"
  (940-1060 wide) plus a note below 940.
- tests: full spex run, **upper half 99/99** (1047 s). No code changed:
  no compile or unit run needed.
- checkpoint: `38ed5f2` (docs only).
- next: lower spex half (shift 226); "+ blocked by…" at 1060-1100 wide.

## Shift 20261017-142001
- kind: qa
- charter: due full spex run (lower half), then C-19 pass 2 (STATE Next
  up 3): "+ blocked by…" at 1060×800, the foot field's narrowest (160 px).
  Typed "cobalt" with real keys: heading "Blocked by — click" and the
  shortened title fit; a mouse pick stored the link (row "waiting on 1",
  re-sorted under cobalt, History line), focus back to `:list`, no errors.
- found: **B-347** (S3, open): after the pick the pane shows no "Blocked
  by" line or × at 1060×800 (at 1680×1005 it does). `body/7` gives a
  one-line description box all its lines; the foot lines are dropped
  without a note.
- tests: lower spex half **134/134** (1521 s). No code changed: no
  compile or unit run needed.
- checkpoint: `bf43e5d` (docs only).
- next: B-347 (spex first); "+ blocked by…" at 1080/1100 and in the
  {:subtasks} layout.

## Shift 20261017-145001
- kind: qa
- charter: B-347 (STATE Next up 2, core S3), C-19 pass 2.
- fixed: **B-347**: at 1060×800 (any window under 804 tall) the details
  pane's one-line description box dropped "Blocked by" and its ×. `body/7`
  now takes `lines` foot lines (first baseline ≥ y+45, 17 px under the
  description's line) and grows the 40 px floor box 3 px so the link's
  underline stays inside. Spex 235 (1060×800 real mouse pick then ×;
  1060×760 store link then ×): failed first ("the pane draws no Blocked
  by line"), passes. By hand at 1060×800 and 1060×740: pick, line, × by
  mouse, link gone, no log errors.
- found: **B-348** (S4, open): in a one-line box the second foot line
  ("Blocks", "Linked from") is still dropped without a count.
- tests: compile 0/0 warnings; unit 448/448 (one 442/448 run straight
  after `qa spex`, the B-037 flake, then clean twice); spex 235, 179,
  182, 219, 70, 44, 118: 7/7 (twice, before and after the 3 px growth).
- checkpoint: `a93f453` (B-347), `255322f` (docs).
- also probed: "+ blocked by…" at 1080×800 and 1100×800 by mouse
  (pick stored, line + × drawn, focus `:list`): clean.
- next: a new core charter (the pane's short/narrow layouts); B-348.

## Shift 20261017-151001
- kind: qa
- charter: B-348 (STATE Next up 3, core S4), then new charter **C-20**
  (the pane's lower half in short windows), first probes.
- fixed: **B-348**: a one-line description box dropped its second and
  third foot lines ("Blocks", "Linked from") without a word. `body/7`
  now names them at the end of the last drawn line ("+ Blocks: 1, Linked
  from: 1", or "+ 2 more lines" when the long form would leave the first
  name under ten letters); `name_line/7` keeps the room and squeezes the
  first name. My first version overflowed past the window at 800 wide
  (seen on a C-20 probe), fixed the same shift. Spex 236 (1060×740 and
  800×560): failed first ("says nothing about the TODO this one
  blocks"), passes.
- found: **Q-059** (the `:hidden` layout, windows ≈560-674 tall, hides
  "+ add a subtask…" while ≈110 px sit empty; recommended a
  `:field_only` step). C-20 probes otherwise clean: pane checkbox, a
  subtask typed with `? j k / n x`, the pager both ways, a squeezed
  blocker name pressed at 800 wide.
- tests: compile 0/0 warnings; unit 448/448 (twice); spex 236, 235,
  179, 70, 182, 44: 6/6.
- checkpoint: `3cff6f9` (B-348), `e7c4dff` (800 px fit), then docs.
- also: 900×600 foot note fits; the menubar "?" sits past the window below ≈950 wide (peripheral lead, STATE).
- next: C-20's unexplored list; a feature if Q-046/Q-050..Q-059 answered.

## Shift 20261017-153001
- kind: qa
- charter: C-20 (the pane's lower half in short windows), its unexplored
  list: 1000×650, "Blocks" first with a long name, the 300-subtask pager.
- fixed: **B-349** (S3): under 1060 wide and too short for History,
  "+ blocked by…" was parked (1000×650: 150 px empty, no route to add a
  link). `blocker_pick_place/1` now gives it the row above the foot in
  the `:hidden` layout when a four-row candidates box clears the date
  pickers (contrib DatePicker hears presses under the box). Spex 237:
  red first ("parked off screen at 1000×650"), green.
- fixed: **B-350** (S4): "+ 1 more+ Linked from: 3": the renderer drops a
  text run's leading spaces, so B-348's trailer had no gap except after
  a ×. Drawn trimmed and shifted. Spex 236 extended: red first, green.
- fixed: **B-351** (S3): Enter in "make subtask of…" / "+ blocked by…"
  after a shrink parked it picked, but kept the keyboard in the invisible
  field (the next `j` vanished). `give_back/3` hands it to the list when
  the field is parked. Spex 238 (two scenarios): red first, green.
- probed clean: 300 subtasks at 1060×720 (pager pages by four, wheel one
  row per tick, a paged checkbox stores done and the page holds); B-349
  shrink/regrow with the field focused; 800×620.
- tests: compile 0/0 warnings; unit 448/448 (three times); spex 238,
  237, 236, 235, 234, 233, 232, 229, 227, 223, 218, 210, 182, 183, 179,
  154, 153, 135, 133, 122, 116, 115, 114, 105, 104, 70: all green (234
  failed once in a batch, then green alone and after 227).
- checkpoint: `0c6b037` (B-349), `b82e8f6` (B-350), `39fda8d` (B-351),
  then docs.
- next: C-20's remaining list (`:subtasks` band under 1060 wide); a
  feature if Q-046/Q-050..Q-059 answered.

## Shift 20261017-160001
- kind: qa
- charter: C-20 (the pane's lower half in short windows), its last
  unexplored items; C-20's first pass is now **explored** (its only gap
  is Q-058).
- fixed: **B-352** (S3): a window that shrank left the list's highlighted
  row under the status bar, so space completed a TODO nobody could see.
  `update_frame` now keeps a cursor row that was fully in view in view
  (a first cut that followed the cursor on every reframe broke spex 02:
  the pane's opening press reframes before the new cursor arrives).
  Spex 239: red first, green.
- fixed: **B-353** (S4): under ≈840 wide "New subtask…" ran 20 px past
  the pane's margin to the window's edge; the button narrows to fit.
  Spex 240: red with the old width, green.
- probed clean: 800×900 → 800×560 with "+ blocked by…" focused (parks
  with its note; Enter stores the link and gives the keyboard back); a
  shrink with the pane open on the last row (1300×900 → 600).
- not filed: the menubar icons past the window under ≈950 wide (Q-009's
  agreed floor; "Don't move the menus").
- tests: compile 0/0 warnings; unit 448/448 (one B-037 flake run of
  421/448 straight after a spex run, then clean, twice); spex 239, 240,
  201, 101, 178, 25 green; 02 flaked once in a batch, then green alone
  and in the next batch; first-cut batch 12/13 (02, explained).
- checkpoint: `42c31d2` (B-352, B-353), then docs.
- next: the full spex run (due shift 231, upper half first); a feature
  if any of Q-044..Q-059 is answered.

## Shift 20261017-162001
- kind: qa
- charter: the due full spex run (upper half); C-07 by reading during it.
- tests: full spex run, **upper half 99/99** (1058 s); spex 02 did not
  flake. Lower half last run shift 226 (134/134); next full run due
  shift 236, lower half first (spex 241 added to it).
- fixed: **B-354** (S4): the search bar's popup had no row for
  `oldest:` or `random:`, so "ol"/"ra" offered nothing and Tab completed
  nothing, though both parse and the Filter presets write them. Two
  `@facet_hints` rows in `query_lang.ex`; the empty bar's eight rows are
  unchanged. Unit test red then green; spex 241 (real keys: "ol" Tab "2",
  "ra" Tab "3") red without the rows, green with them; spex 28 green. By
  hand: "ol" shows "oldest:  the N least recent", a press then "2" gives
  `oldest:2` and two rows. Moduledoc grammar now lists `is:waiting`.
- probed clean (pass 2, persistence): "+ blocked by…" → cobalt on
  Water by mouse, `qa restart` (no reset), 900×600: Water still after
  cobalt under Default, "waiting on 1" drawn, last row in view.
- not filed: `status:"in progress"` is free text; "+ add a filter" shows
  only the first eight facets (limits reachable by mouse via presets).
- tests: compile 0/0 warnings; unit 449/449.
- checkpoint: `6a66b56` (B-354), then docs `ab1f2aa`.
- next: a feature if any of Q-044..Q-059 is answered; else pass-2 on the
  core (the cursor through a shrink with the pane open and a search).

## Shift 20261017-165001
- kind: qa
- charter: pass 2 on the core (C-09 with C-05/C-07): the list cursor
  through a shrink with the pane open and a search active.
- probed clean: search "the" + pane, Delete → next match; renaming the
  open TODO out of the search keeps pane and cursor ("no longer
  visible" line).
- found + fixed **B-355** (S3): Complete in the pane under "Active" at
  row 99 of 306, ×, then `j` → row 1 and the list at its top; worse, with
  the pane closed a tick on another row did the same (mouse only).
  `TodoStore` keeps private `written_out` (the row above a cursor a write
  hid, same query); `move_cursor` steps from it (`Cursor.move/4`), and
  `cursor/4`'s last branch lands it on the row that took its place. One
  file. Spex 242 (3 scenarios: j, k, a tick) red first, green after;
  96, 100, 09, 11, 167, 102, 148, 113, 138, 181, 193, 66 green. By hand:
  j → 100, k → 098, scroll kept.
- lead: a query-hidden open TODO deleted → row 1 (B-123's rule). Not a
  bug: the "you are viewing" line after × was the Complete's own note,
  0.7 s old (the line clears itself within seconds).
- tests: compile 0/0 warnings; unit 449/449 (after a 416/449 B-037 flake
  right after spex).
- checkpoint: `c3622a8` (B-355), then docs `01b2dea`.
- next: the full spex run (lower half first), as `TodoStore` changed.

## Shift 20261017-171001
- kind: qa
- charter: the due full spex run, then B-355's lead (pass 2 on C-09:
  a *search*-hidden open TODO, mouse only, a scrolled list).
- spex run: lower half stopped at 53/136 after 17 min (0 failures bar
  01's known post-bulk `setup_all` sync timeout); the machine is shared
  with other sessions' builds and a half no longer fits a shift. Split
  into quarters `qa/.runtime/spex-{lower-a,lower-b,upper-a,upper-b}.txt`.
- found + fixed **B-356** (S3): pane on "Water the plants", search
  "Bulk", list wheeled to row 007; × then a tick on 009 (or Delete in
  the pane) landed the cursor on row 1 and the list chased it to the top,
  so the next press at the same spot hit 003. The pane now follows a
  cursor change only from a drawn row or a pure move (`all` unchanged):
  `cursor_moved?/2` in `todo_list_pane.ex`, one file. Fix compiled in a
  `MIX_BUILD_PATH` copy during the run and parked as a patch (applied
  and removed since), so spex 243 went red first ("cursor now on
  "Bulk row 001", first tick: "Bulk row 009"") and green after. Also
  green: 91, 96, 242, 02, 09, 11, 167, 100, 113, 142, 233, 239. By hand:
  ticks keep row 007 on top; Delete keeps it; `j` → 002 and followed.
- lead: Enter after × on a query-hidden open TODO reopens it (keyboard,
  low); a filter-hidden open TODO goes the same path (not tried by hand).
- tests: compile 0/0 warnings; unit 449/449.
- checkpoint: `4c9bdd0` (B-356), then docs `7d8522a`.
- next: spex quarter lower-a in the first 3 minutes; then pass 2 on
  C-12 with a scrolled 300-row list.

## Shift 20261017-174001
- kind: qa
- charter: the due spex quarter lower-a, then C-07's last unticked item
  ("every facet and value form, malformed ones") while `:77` was busy.
- spex run: quarter lower-a **75/75** in 16.7 min (69 files), 0 failures.
- found + fixed **B-357** (S3): `status:"In progress"`, what the cards
  and the Status list print, matched nothing, as did `status:in-progress`
  and any quoted value on a facet but `tag:` (`status:"done"`,
  `is:"open"`): only `tag:` unquoted its value. `query_lang.ex`: every
  facet value loses its wrapping quotes, `status:` takes `in progress` /
  `in-progress`. One file. Unit test red then green (in a build copy
  during the run); spex 244 (real keys) red with the fix reversed
  ("visible = []"), green after; 04, 28, 149, 241 green. By hand: 1/9,
  1/9, 7/9.
- filed **Q-060**: near misses on a known facet (`priority:high`,
  `is:cancelled`, `due:tomorrow`, `has:tags`, `top:0`…) are silent free
  text; recommend naming the refused value in the empty state.
- probed clean: B-356's path under a *filter* ("Newest 20" hiding the
  open Water), wheeled list, × then two ticks at one spot: both hit
  row 055, list stayed at 057.
- tests: compile 0/0 warnings; unit 450/450 (after a 400/450 B-037 flake
  right after spex).
- checkpoint: `97ec7f0` (B-357), then docs.
- next: spex quarter lower-b; then a feature if Q-044..Q-060 has an
  answer, else pass 2 on C-01 in the pane's lower fields.

## Shift 20261017-181001
- kind: qa
- charter: the due spex quarter lower-b; shift 234's lead "the popup
  offers nothing after `status:"`" (C-07) while `:77` was busy; then
  C-01 pass 2 on the details pane's three lower fields.
- spex run: quarter lower-b **68/68** in 9.9 min, 0 failures.
- found + fixed **B-358** (S4): the bar's popup matched values only lower
  case and unquoted, so `status:D`, `Status:d`, `IS:WA`, `status:"`,
  `status:"In p` and `Tag:ho` offered nothing and Tab completed nothing,
  though the parser takes all of them (B-063, B-357). `query_lang.ex`
  only: facet downcased before its values are looked up, values narrowed
  by an unquoted, lower-case needle with "In progress" read as
  `in_progress`, and the B-079 echo check reads a typed value in those
  forms. Unit test red then green (build copy); spex 245 (real keys,
  `status:D` + Tab, `status:"bl` + Tab, against the snapshot) red with
  the fix parked, green after; 28, 124, 241, 244 green. By hand: 1/9,
  1/9, no errors.
- filed **Q-061**: "+ add a filter" lists 8 of 12 facets, so top:,
  newest:, oldest:, random: can't be added after a term by mouse.
- C-01 pass 2 (by hand, no bugs): shortcut characters and Tab/Home/End/
  PgUp/PgDn/Delete/Enter in "↳ make subtask of…", "+ blocked by…",
  "+ add a subtask…"; phantom subtask after Esc (none); half-typed
  blocker query then a row click (emptied); the dialog's Tags field
  with no label band (tag stored exactly).
- tests: compile 0/0 warnings; unit 451/451.
- checkpoint: `242809a` (B-358), then docs.
- next: spex quarter upper-a; then a feature if Q-044..Q-061 has an
  answer, else C-01 pass 2 in the two Tags fields.

## Shift 20261017-185001
- kind: qa
- charter: the due spex quarter upper-a; C-01 pass 2 in the two Tags
  fields with the label band open (STATE Next up 2); C-01 now explored
  twice.
- spex run: quarter upper-a **51/51** in 10.3 min, 0 failures.
- found + fixed **B-359** (S3): with a label lit in the band by Down,
  Ctrl+Enter in the New TODO dialog and Ctrl+S in the details editor
  saved the half-typed fragment ("groc" beside "groceries", B-020's
  near-duplicate); Enter took the lit label. New `TagEditor.pending/2`
  (lit label, else the typed text) used by both save paths. 3 files +
  unit test; spex 246 (new).
- found + fixed **B-360** (S1): Enter with text selected (Shift+Left)
  in the dialog's Tags, the editor's Tags or "+ add a subtask…" crashed
  that TextField (`String.slice("", 6, -6)` in contrib's selection
  renderer) for the rest of the session. Contrib's text put keeps the
  selection; `clear_field/2` in both components now sends `{:action,
  {:set_cursor, {1, 1}}}` first. Upstream one-liner proposed in the
  entry. Spex 247 (new).
- by hand, clean: `?jk` into the editor's Tags, Down clamping, Up back
  to the typed text, Esc order and draft parking, Tab off a lit label,
  mouse Create with a lit label (3/3 kept it), search-bar × with a
  selection (no crash).
- tests: spex 246 and 247 red first, then 246, 247, 27, 58, 77 green; unit
  452/452; compile 0/0 warnings.
- checkpoints: `fb03b87` (B-359), `edfdf7c` (B-360), then docs.
- next: spex quarter upper-b (52 files, 246/247 included); then a
  feature if Q-044..Q-061 has an answer, else C-05 pass 2.

## shift 20261017-192001
- kind: qa
- spex quarter **upper-b 52/52** (7.7 min): every quarter since B-355 is
  now green (lower-a 75, lower-b 68, upper-a 51, upper-b 52).
- charter: C-05 pass 2 (details pane). B-360's cousins first: the dialog's
  draft refill after a Create with a selection in Title, Description or
  Tags, and the search bar's sync via Filter → All with a selection, do
  **not** crash: `FieldText.put/3` follows each put with a caret move
  that drops the selection before any full render. A speculative spex
  for them was written and deleted (it could not go red).
- found + fixed **B-361** (S4): a History rename from a long title was
  ellipsised as a whole, inside the old title, so the new title never
  showed. `timeline_line/2` shortens the quoted titles first, longest
  first (`fit_quoted/5`), one file. Spex 248 (new, red first); spex 64's
  B-084 check now accepts `…"`.
- by hand, clean: editor Save/Esc with a selection, multi-line paste into
  the editor title, Due 10-31 / Planned 11-01 through a restart, "make
  subtask of" its own child (excluded), a 300-char subtask, the complete
  confirm swallowing `x j n`, double-click on Complete, Delete + Enter,
  ticking the edited TODO mid-edit, Esc on a lit label then Ctrl+S.
- tests: spex 248 red then green; 06, 44, 64, 248 green; unit 452/452;
  compile 0/0 warnings.
- checkpoints: `83cfef6` (B-361), then docs.
- next: spex quarter lower-a; a feature if Q-044..Q-061 is answered, else
  C-13/C-06 pass 2.

## shift 20261017-195001
- kind: qa
- spex quarter **lower-a 74/75** (16.7 min): spex 33 ("shortcut letters
  in the subtask field") found the field still parked; rerun alone 1/1.
  A flake, not filed.
- charter: C-06 pass 3, mouse on the pickers' openers. Found **B-362**
  (S3, upstream): a double-click (200 ms) on the pane's Due date/Planned
  or the dialog's Due opens the calendar and the second press shuts it;
  contrib's `DatePicker` toggles on every press and tells the host nothing
  on open, so no app-side hold is possible. Patch
  `qa/patches/B-362-datepicker-double-click-open.diff` (also: Clear lit
  for any pointer right of and below the calendar). Spex 249 parked in
  `qa/patches/`: red on the pin, green with the patch from a scratch copy.
  **Q-063** (bump), **Q-062** (Planned later than Due: say so?).
- by hand, clean: the pane's Status control double-clicked stays open;
  no log errors.
- tests: no app code changed (only `qa/`); spex 33 1/1, spex 249 red
  (pin) and green (patched copy).
- checkpoint: `4e8df94`, then the final docs checkpoint (`refs/qa/latest`).
- next: spex quarter lower-b; a feature if Q-044..Q-063 is answered, else
  C-07/C-08 pass 3.

## shift 20261017-202001
- kind: qa
- spex quarter **lower-b 67/68** (9.8 min): spex 218 red, and red again
  alone: **B-364** (S3, fixed), a regression from B-361. History's
  `fit_quoted/5` cut a link line's TODO name to 7 letters ("Blocked by: +
  "Plan th…" (649f20f2-…") to keep its uuid; it now measures the line
  without the trailing `(uuid)`, so the edge cuts the uuid first.
- charter: C-07 pass 3, the 8-row cap under a long tag vocabulary.
  **B-363** (S3, fixed): `tag:` offered the first 8 labels only, said
  nothing, and the wheel over the popup scrolled the list behind. The
  core caps only the facets now (Q-061 still open); the popup shows 8 rows
  from `suggest_top`, scrolls by the wheel (its background rect takes
  `:cursor_scroll`) or Down past row 8, and its footer reads "1-8 of 12".
  Spex 250 (wheel, list unmoved, press on the 12th, Down×12+Enter) red
  then green; unit test in `query_lang_test.exs`.
- by hand on `:77`: popup "1-8 of 12", wheel → "5-12 of 12" with the list
  still, a press on label-11 searched `tag:label-11 `; no log errors.
- tests: units 453/453; compile 0/0 warnings; spex 250, 218, 124, 149,
  241, 245 green; 248 flaked once in its 200-key typing step, 1/1 alone.
- checkpoint: `5bb32b7`, then the final docs checkpoint (`refs/qa/latest`).
- then spex quarter **upper-a 51/51** (10.4 min), as B-363 touched the
  toolbar.
- next: spex quarter upper-b (now holds 250); a feature if Q-044..Q-063
  is answered, else C-08 pass 3.

## shift 20261017-205001
- kind: qa
- spex quarter **upper-b 54/54** (8.0 min, started in minute 1).
- charter: C-08 pass 3 (time boundaries, spex honesty), by core probes
  in a `MIX_BUILD_PATH` copy while `:77` ran the quarter, then by mouse.
  **B-365** (S4, fixed): a legacy week plan for the week of Sep 27 (Sep
  27 - Oct 3) was missing from This month in October while a plan for
  Oct 2 was listed; plans now match `this_week`/`this_month` on overlap
  (`Dates.planned_span/1`, `Dates.overlaps?/2`, `QueryLang`, `Query.in_range/2`).
  Unit test red (`left: []`) then green. By mouse: "Old idea" given the
  week of Sep 27, Filter → This month lists it (3/9).
- **B-366** (S4, fixed): spex 98's "the box names the sort" matched
  "Due date", which two date pickers draw as a placeholder at rest; now
  `~r/^Due date \(/` (false under Default, true under Due date, tried).
- **B-367** (S4, fixed): a sweep of every spex's positive `wait_for_text?`
  literal against the 57 strings drawn at rest: 52 hits, all titles or
  backed by a check that can fail, except spex 09's "naming the TODO"
  (the row draws the title). New `AppReset.wait_for_text_count?/3`; spex
  09 waits for 2 copies (false shut, true open, tried).
- asked: **Q-064** (This week/This month list done and cancelled TODOs;
  Next 30 days hides them), **Q-065** (re-picking Random 20 at 49 TODOs
  draws the same sample).
- tests: units 454/454; compile 0/0 warnings; spex 03, 28, 98, 09 green.
- checkpoints: `f826f71` (B-365/B-366), `1a3b487` (B-367), then the final
  docs checkpoint (`refs/qa/latest`).
- then spex quarter **lower-a 75/75** (16.7 min), with the new AppReset
  helper loaded.
- next: spex quarter lower-b; a feature if Q-044..Q-065 is answered,
  else C-09 pass 3.

## shift 20261017-213001
- kind: qa
- spex quarter **lower-b 68/68** (9.8 min), started in the first 3
  minutes. Every quarter green since B-364; next is **upper-a**.
- charter: **C-09 pass 3** (list pane at 1000+ rows, mouse). 1000 TODOs
  written as another client (0.7 s). **B-368** (S3, fixed): each hover
  change rebuilt all 1009 rows (175-450 ms; 5 ms at 9), so a 10-row
  pointer sweep left a press 1.5 s from opening its row (107 ms at rest;
  always the right row). A hover change now re-fills only the two rows'
  surfaces (`rehover/3`, `refill/3`, `TodoCard.surface_fill/2`): 17-36
  ms a change, sweep-then-press 45 ms. Spex 251 red first (600 rows: 715
  ms), green at 1000. New seeder helpers write and delete 1000 rows as
  another client in seconds, so scale spex can clean up inside 60 s.
- tests: units 454/454; compile 0/0; spex 251, 25, 147, 202, 02, 99, 136
  green.
- checkpoints: `92a81b2` (B-368), then the docs checkpoint
  (`refs/qa/latest`).
- next: spex quarter upper-a (251 is new: add it to a quarter list); a
  feature if Q-044..Q-065 is answered, else C-12.

## shift 20261017-220001
- kind: qa
- spex quarter **upper-a 51/51** (10.4 min), started in the first
  minute. Every quarter green since B-364; next is **upper-b**.
- charter: **C-12 pass 3** (delete, complete and confirm: the blocked-by
  confirms). Read the confirms while the quarter held `:77`: every route
  to Done goes through `Commands.complete/2` or `set_status/3`.
  **B-369** (S3, fixed): Complete all on a parent finished an open
  subtask still waiting on an open TODO elsewhere, and the question said
  only "It has 1 open subtask." (the complete side of B-303). It now adds
  "Its subtasks are blocked by N open TODOs.", leaving out blockers
  Complete all finishes too; the panel grows a line. **B-370** (S4,
  fixed): a blocker's "Blocks" line named a finished waiter like a
  waiting one; it now reads "(done)", as B-320 marks "Blocked by". Both
  went red first. By hand: the three-line confirm at 1680×1005 and
  800×500, Tab + Enter, Cancel by mouse, Complete anyway twice under
  `is:waiting`, the mark after `qa restart`; no app errors.
- tests: units 454/454; compile 0/0; spex 252, 212 (new scenario), 190,
  67, 75, 222, 97, 179 green.
- checkpoints: `4dd12d0` (B-369), `a144a83` (B-370), then the docs
  checkpoint (`refs/qa/latest`).
- next: spex quarter upper-b; a feature if Q-044..Q-065 is answered,
  else C-02 on the core text fields.

## shift 20261017-222001
- kind: qa
- spex quarter **upper-b 55/55** (8.1 min), started in the first
  minute. Every quarter green since B-364; next is **lower-a**.
- charter: **C-02 pass 3** (text fields added since pass 2: the pane's
  "+ blocked by…" and "↳ make subtask of…"). Read the pane's handlers
  while the quarter held `:77`. **B-371** (S3, fixed): Ctrl+X in the
  pane's three foot fields never reached the pane (B-114's
  `:clipboard_cut` clause named only the editor's fields; the dialog and
  search bar cover all of theirs), so Enter in "+ blocked by…" cut empty
  linked the cut query's first TODO, "make subtask of…" the same, and a
  subtask draft cut to nothing still refused other rows ("Unable to
  switch TODO: editing in progress"). Fix: the clause's `when` list gains
  the three fields. Spex 254 red first (each scenario run alone); spex
  253 (new guard): `x?<>jke ` and a space inside the picked query in both
  pick fields. By hand: the cut, Ctrl+Backspace, a 300-character paste
  (still lists cobalt: Similar drops a last word that bites nothing, by
  design), a two-line paste (one line, Enter links); after the long
  paste, Ctrl+A, Backspace, the next text sits scrolled off the left
  (B-289's family, noted there); Ctrl+Z after a cut gives "cobal" (B-161).
  The dialog's "Make subtask of…" cut checked clean (Enter picks nothing).
- tests: units 454/454; compile 0/0; spex 254, 253, 73, 182, 104, 33
  green (6/6).
- checkpoints: `b057f49` (B-371), then the docs checkpoint
  (`refs/qa/latest`).
- next: spex quarter lower-a; a feature if Q-044..Q-065 is answered,
  else C-02 pass 3's leftovers, then C-04/C-05 pass 3.

## shift 20261017-224002
- kind: qa
- charter: spex quarter lower-a (`qa/.runtime/spex-lower-a.txt`, 69
  files): **75/75** in 16.6 min. Then C-02 pass 3's leftovers in the
  pane's "+ blocked by…" and "↳ make subtask of…", by hand on `:77`
  (probe scripts in `qa/.runtime/s244/`, real driver keys and clicks):
  Ctrl+Delete at Home takes the first word and the candidates follow;
  Backspace held (8 repeats) empties the field, the box goes, and Enter
  then does nothing; Enter held (12 repeats) on "cobalt" makes one link
  and one History line, field emptied, keyboard kept. Read first: contrib
  emits `text_changed` for Ctrl+Delete in `:direct` mode, and the pane's
  Enter reads its own query, emptied by the pick, so repeats find
  nothing. C-05 leftover: the `[[` picker's Down held stops on the last
  row and Enter links it; draw and Enter both clamp the lit row. Seen on
  the way and already filed: a press below the description's text puts
  the caret at its start (B-070), Ctrl+End dead (B-110), bracket-match
  boxes a column off on a wrapped line.
- bugs: none new. **Q-066**: both pick fields accept the same TODO, so a
  subtask can wait on its own parent; recommend refusing the pair as a
  loop is refused.
- tests: spex lower-a 75/75; no code changed (no compile/unit run needed).
- checkpoints: `c7dcdc0` (docs; `refs/qa/latest`).
- next: spex quarter lower-b; a feature if Q-044..Q-066 is answered,
  else C-04/C-05 pass 3.

## shift 20261017-231001
- kind: qa
- charter: spex quarter lower-b (`qa/.runtime/spex-lower-b.txt`, 68
  files): **68/68** in 9.9 min. Then C-04 pass 3's lead "a 3-chip-row
  band at 800x500", read in `TagEditor` first: 84 px band − 28 squeeze
  (B-025) − 2 × 28 per extra chip row (B-019) + 8 = an **8 px** band, its
  label row a 2 px sliver. Then C-05 pass 3's `[[` emoji leftovers by
  hand in the editor's description: `[[☕ bu` lists and links "☕ Buy
  coffee beans" (stored exact, ` after` lands after the link);
  `[[☕☕☕` says no match; `[[wat [[cob` follows the last `[[` and leaves
  the first as typed. Read, not filed: B-267's upstream caret drift
  would make a mid-line `[[` after a typed skin-tone emoji eat a
  character (B-267's contrib patch covers it).
- bugs: **B-372** (S4, fixed): at 800×500 with three rows of chosen
  labels the dialog's label band was 8 px, so the memex's labels could
  not be seen or found. `TagEditor.chip_layout/2` now keeps only the chip
  rows that leave the band one whole label row (34 px); the rest go to
  "+N more". Full size and the details editor keep three rows. Spex 255
  (real keys, mouse press on the band's label, asserted on geometry then
  the store); unit test in `tag_editor_test.exs`. Both red first.
- tests: spex lower-b 68/68; 255 red then 255 134 126 27 250 58 **7/7**;
  units **455/455**; compile 0 boundary / 0 other. By hand at 800×500 and
  1680×1005, no log errors.
- checkpoints: `e323133` (B-372); `ab2cfbf` (docs, `refs/qa/latest`).
- next: spex quarter upper-a; a feature if Q-044..Q-066 is answered,
  else C-04 pass 3's rest (keyboard-only with chips at 800×500).

## shift 20261017-233001
- kind: qa
- charter: spex quarter upper-a (`qa/.runtime/spex-upper-a.txt`, 54
  files): **55/55** in 11.4 min. Then C-04 pass 3: which presses on the
  tag widgets' own rects does each host handle? Read in
  `new_todo_dialog.ex` / `todo_details_pane.ex` / `TagEditor`, then by
  hand and spex. C-12's RTL lead closed by reading: B-027/B-121 already
  cover it (the UI font has no Hebrew, Arabic or CJK glyphs).
- bugs: **B-373** (S3, fixed): in the New TODO dialog a press on the
  chosen chips' "+N more" blurred Tags and nothing gave the keyboard back,
  so the next label and its Enter vanished (the editor already kept
  typing, B-218). A `:tag_more` press clause sends `:keep_typing`. Spex
  256. **B-374** (S3, fixed): a press on the label band's empty space did
  the same and closed the band, in the dialog and the editor. Both hosts
  get a `:tag_band` press clause sending `:keep_tag_typing`, which now
  restores the half-typed query (`tag_text`) instead of "". Spex 257
  (dialog); the editor checked by hand.
- tests: upper-a 55/55; 256 red, then 256 126 255 27 77 **6/6**; 257 red,
  then 257 256 27 58 225 77 246 247 **9/9**; units **455/455** (twice);
  compile 0 boundary / 0 other. By hand on `:77` (dialog and editor), no
  log errors.
- checkpoints: `8bffd85` (B-373); `90fa6aa` (B-374); docs below
  (`refs/qa/latest`).
- next: spex quarter upper-b; a feature if Q-044..Q-066 is answered,
  else a spex for B-374's editor half, then C-04 pass 3's rest.

## shift 20261018-000001
- kind: qa
- charter: spex quarter upper-b (`qa/.runtime/spex-upper-b.txt`, 55
  files): **55/55** in 8.1 min, which completes a green cycle of all four
  quarters since B-355. Then B-374's editor half as a spex, and C-04 pass
  3's rest (800×500 with chips, mouse and keyboard). Then leftovers by
  hand: C-12 (a 297-character title on the three-line complete confirm),
  C-09 (the wheel with a hover set at 1010 rows), C-08 (a Filter preset
  picked mid-edit, with Tags half typed, with the tag band open, and
  with the `[[` box open).
- bugs: **B-375** (S4, open: the details pane's date tiles have a
  hard-coded 3 px black frame and their text sits high; fix sketched in
  the entry). **Spex 258** (B-374, editor): `q258-` typed in Tags,
  the band's centre pressed (`hover_element/1`), `late`, Enter, Ctrl+S;
  asserts `q258-late` stored. Red with the pane's `:tag_band` clause
  removed ("Ctrl+S did not save: still editing"), green restored. The
  dialog's B-373 comment moved from above the `:tag_band` clause to
  `:tag_more` (left misplaced by shift 246's patch). **Q-067** filed: no
  key removes a chosen label's chip, and a chip behind "+N more" can't be
  removed by mouse without removing visible ones first (recommend:
  Backspace in an empty Tags field lights the last chip, a second removes
  it).
- tests: upper-b **55/55**; 258 red, then 258 257 256 77 58 27 **7/7**;
  units **455/455**; compile 0 boundary / 0 other. By hand on `:77`, no
  log errors.
- checkpoints: `d2f9d44` (spex 258); docs below (`refs/qa/latest`).
- next: spex quarter lower-a; a feature if Q-044..Q-067 is answered,
  else B-375 (with a pixel spex), C-12's Status-dropdown Done on a parent with subtasks and
  blockers.

## shift 20261018-003001
- kind: qa
- did: spex quarter **lower-a** (**75/75**, 16.6 min). **B-375** (S4, the
  details pane's date tiles): spex **259** opens "Water the plants", finds
  the Created tile from the Status control's centre, and scans its pixels:
  the frame must be at most 2 px and no darker than the pane, and the two
  lines must have as much room above as below (within 4 px). Red on the unfixed code for the right reason: the top frame is 4 px, two rows pure black. (A first version also
  required the tile's fill to differ from the pane's and went red for
  that wrong reason: they share `{55, 58, 70}`, so the frame is now found
  with a 3-level tolerance; a second cap of 12 px missed the foot, 50 px
  down.)
  Fixed in `lib/gui/widgets/rounded_tile.ex`: a 1 px
  `Theme.color(:border)` stroke (`:border_color` param) instead of the
  hard-coded `{3, :black}`, and each line's baseline half a line pitch
  (`font_size + 4`) from the middle plus 0.36 em, as `Button` centres its
  label. Green: 259 1/1; 62 and 44 2/2 with the fix;
  by hand at 800×500 the four tiles have a thin grey border and centred
  lines, no log errors. By code, C-12's lead (the Status dropdown's Done on
  a parent with open subtasks *and* blockers) takes the same
  `ViewStore.confirm_complete` as completing (`Commands.set_status/3`);
  tried by mouse after: both lines and three answers, Cancel keeps In
  progress, Complete all finishes the parent and its subtask and leaves
  the blocker open, no errors.
- found: none new   fixed: B-375   questions: none
- tests: lower-a **75/75**; 259 red then green; 62 44 **2/2**; units
  **455/455**; compile 0 boundary / 0 other.
- checkpoint: `0977ad3` (B-375, spex 259); docs below (`refs/qa/latest`).
- next: spex quarter lower-b; a feature if Q-044..Q-067 is answered, else
  the next core pass-2 angle.

## shift 20261018-010001
- kind: qa
- did: spex quarter **lower-b** (**68/68**, 9.9 min). While it held
  `:77`, a baton lead by code: **B-376** (S4): no picker ("+ blocked
  by…", "↳ make subtask of…", `[[`) could list a TODO titled with emoji
  or punctuation alone ("???", "☕☕☕"): `Core.Similar` matched letter/digit
  words only. Unit test red (`left: []`); fix in `lib/core/similar.ex`
  (a wordless query of 3+ characters matches titles holding it as text,
  exact title first); spex **260** (☕☕☕ composed into "+ blocked by…" and
  pressed; "???" typed with real Shift+/ in "make subtask of…" and
  Enter) red on the unfixed code for the right reason, green with it,
  104 and 182 green; `[[???` by hand stored a `mentions` link. Short and
  stopword-only titles are still unfindable: **Q-068**. Then C-05 pass
  2, mouse-only at 800×500 with long values: a 164-character title and a
  44-character label saved through Edit; the viewer and a row beside the
  pane dropped the second label with no sign (**B-377**, S4): fixed in
  `lib/gui/widgets/tags_row.ex` (a later label is cut, or the rest
  counted "+N"; a cut first chip leaves room for "+N"); unit red then
  green; spex **261** (Edit, Tags, Enter, Save, then a drawn
  `^q261-a-very.*…$`) red then green with 124 and 112. By hand: row
  "2026… +1", viewer cut label. A press on the viewer's description does
  nothing and leaves the keyboard on the list (my typed text ticked a
  TODO Done): **Q-069**.
- found: B-376, B-377   fixed: B-376, B-377   questions: Q-068, Q-069
- tests: lower-b **68/68**; 260 and 261 red then green; 104 182 124 112
  green; units **457/457**; compile 0 boundary / 0 other.
- checkpoints: `fba263f` (B-376, spex 260), `bf13f5a` (B-377, spex 261);
  docs below (`refs/qa/latest`).
- next: spex quarter upper-a (first run over rows since `TagsRow`
  changed); a feature if Q-044..Q-069 is answered, else C-05 pass 2 at
  1000×1000 and C-06 mouse-only at 800×500.

## shift 20261018-013001
- kind: qa
- did: spex quarter **upper-a**, but the first run was killed at ~41/56
  (0 failures so far) by the Bash tool's 10-minute background limit (I
  gave the call no `timeout`; noted in STATE). While it held `:77`, C-05
  pass 2's History item by code: a move between parents writes
  `Parent: "Old" (uuid) → "New" (uuid)`, and B-364's fit measured
  without the *trailing* uuid only, so under ~1300 px the edge cut inside
  the old parent's uuid and the new parent was cut or never named
  (**B-378**, S3). Probed the private function in a `MIX_BUILD_PATH`
  copy (unfixed vs fixed, five widths). Fix: `drop_inner_uuids/4` in
  `todo_details_pane.ex` (a line too wide drops every uuid but the
  last). Spex **262** (1000×800; two "↳ make subtask of…" moves by real
  keys) red on the unfixed code (`Parent: "Plan th…" (aa9bfeb9-…`),
  green with the fix with 248, 218, 104; by hand at 1000×800 both
  parents are named, store right, no errors. Read clean: "Blocked by"
  lines, renames, the blocker candidates and foot name lines, the date
  tiles. Then upper-a rerun with the fix: **57/57** (11.8 min).
- found: B-378   fixed: B-378   questions: none
- tests: 262 red then green; 262 248 218 104 **4/4**; units **457/457**;
  compile 0 boundary / 0 other; upper-a **57/57**.
- checkpoints: `e7813c1` (B-378, spex 262); docs below (`refs/qa/latest`).
- next: spex quarter upper-b (with a 30-min Bash timeout); a feature if
  Q-044..Q-069 is answered, else C-05 pass 2 by hand at 1000×1000 and
  C-06 mouse-only at 800×500.

## shift 20261018-020001
- kind: qa
- did: spex quarter **upper-b**: **60/60** (8.7 min). While it held
  `:77`, STATE's lead (B-378's cousin): a move away from a parent another
  client deleted wrote `Parent: <bare uuid> → "New" (uuid)` (`parent_label/2`
  looks in `fetch_all/0`, which leaves deleted TODOs out), so the old
  parent was unnamed and at 1000 px the line ended inside its uuid
  (**B-379**, S4). Fix in two layers: `set_parent/2` names both parents
  with `named_label/2` (the old `blocker_label/2`, which already looked a
  deleted TODO up), and `drop_inner_uuids/4` shortens a bare inner uuid
  to 8 hex + "…" for lines already written. Spex **263** (two
  scenarios: real keys in "↳ make subtask of…" around a delete by
  another client; a pre-fix line planted by the new
  `MemexSeeder.append_history_as_another_client!/2`), red, then red in
  scenario 2 only with the memex half, then green. A missing parent is
  unreachable (Memelex drops links to unknown uuids). Reading the store,
  found **B-380** (S4): "Just this one" on a TODO whose own parent was
  deleted linked its subtasks to the deleted TODO (drawn top-level, logged
  as under it); reproduced on `:77`, fixed in `todo_store.ex` (`up` only
  when live). Its first unit test lacked a `refresh/0` and failed with
  the fix too; rewritten, then red/green for the right reason.
- found: B-379, B-380   fixed: B-379, B-380   questions: none
- tests: units **459/459** (one B-037 flake of 41 straight after `qa
  spex`, rerun clean); 263 262 248 218 104 **5/5**; 66 211 263 **3/3**;
  compile 0 boundary / 0 other; upper-b **60/60**. By hand at 1000×800:
  both fixed.
- checkpoints: `0f45ca0` (B-379, spex 263), `d4ce5e5` (B-380); docs
  below (`refs/qa/latest`).
- next: spex quarter lower-a (the store changed); C-05's last History
  item ("+ blocked by…" with a 300-char title); a feature if
  Q-044..Q-069 is answered, else C-05 at 1000×1000 and C-06 mouse-only.

## shift 20261018-023001
- kind: qa
- did: spex quarter **lower-a**: **75/75** (16.6 min; the store changed
  in B-380). Then C-05 pass 2's last History/foot item by hand: a
  300-char title typed in the New TODO dialog and created by mouse
  (stored whole), picked as Water's blocker in "+ blocked by…" by click,
  at 1000×1000, 800×500 and 800×1000. Candidate row, foot "Blocked by"
  name and ×, History line and status line all fit. Following the link,
  the blocker's pane read "Blocks Water the plan…" with two thirds of the
  line empty (**B-381**, S4): `name_line/7` capped every name at a third
  of the line, the share meant for several names. Fixed: the last name
  drawn gets the rest of the line, never less than before.
- found: B-381   fixed: B-381   questions: none
- tests: spex 264 red ("Water the plan…") then green; 264 212 179 237 70
  214 235 236 **8/8**; units **459/459**; compile 0 boundary / 0 other;
  lower-a **75/75**. By hand at 800×1000: "Blocks Water the plants"
  whole, and a 280-char blocker fills its line with the × inside.
- checkpoints: `58cfe44` (B-381, spex 264); docs below (`refs/qa/latest`).
- next: spex quarter lower-b; C-05 at 1000×1000 with the 164-character
  title in the editor; a feature if Q-044..Q-069 is answered, else C-06
  mouse-only at 800×500.

## shift 20261018-030001
- kind: qa
- did: spex quarter **lower-b**: **68/68** (10.1 min). While it held
  `:77`, filed and fixed last shift's unfiled lead: a picker row listed
  for a word deep in a long title showed only the title's start
  (**B-382**, S4): `Core.Similar.match_span/2` finds the matched word by
  the pickers' own rules and the pane's three pickers draw "…<word>…"
  when it is past the cut. Then C-05 pass 2's last item by mouse at
  1000×1000: a 164-letter title and a 44-char label in the editor, saved
  and stored whole; viewer, list row, tags and foot fit, but History's
  rename line read `to "Superca……` (**B-383**, S3):
  `FontMetrics.shorten/5` keeps room for its "…" and cut a line that
  already fit. Fixed: only a line wider than the pane is shortened.
- found: B-382, B-383, B-384 (S4, open: a title exactly a row's width loses its last letter)   fixed: B-382, B-383   questions: none
- tests: spex 265 red ("Filler word Filler word Filler w…") then green,
  266 red (`"Superca……`) then green; 104 107 117 156 182 183 260 64 248
  262 263 green; units **463/463** (4 new in `similar_test.exs`, red
  first); compile 0 boundary / 0 other; lower-b **68/68**. Both by hand
  at 1000×1000.
- checkpoints: `309e36f` (B-382, B-383, spex 265-266); docs below
  (`refs/qa/latest`).
- next: spex quarter upper-a; a feature if Q-044..Q-069 is answered,
  else C-06 mouse-only at 800×500; the New TODO dialog's picker rows
  (B-382's other half).

## shift 20261018-033001
- kind: qa
- did: spex quarter **upper-a**: **57/57** (11.9 min). While it held
  `:77`, wrote spex 267 and parked the fix for **B-384** (S4, filed last
  shift): `FontMetrics.shorten/5` keeps room for its "…" even when the
  text fits, so a title exactly as wide as its room was cut to its own
  width ("L90 x…x" drawn as 89 + "…" at 1000 px). Fixed in the core
  shorteners: `TodoCard.shorten/3` (list rows, board cards), the details
  pane's `shortened/4` and `heading/3`, the New TODO dialog's
  `similar_title/2`: text that measures within its room is drawn whole.
- found: none new   fixed: B-384   questions: none
- tests: spex 267 red ("a 92-glyph title that fits was cut to as many
  glyphs") then green; 41 140 158 265 266 119 170 06 10 186 198 green;
  units **463/463** (three B-037 flaky runs first, all in
  `todo_store_test.exs`; that file alone 52/52); compile 0 boundary / 0
  other; upper-a **57/57**. By hand at 1000×1000: L86-L90 whole, L91+
  cut to 89 + "…".
- checkpoints: `e56a3dc` (B-384, spex 267); docs below (`refs/qa/latest`).
- next: spex quarter upper-b; a feature if Q-044..Q-069 is answered,
  else C-06 mouse-only at 800×500; B-382's dialog half.

## shift 20261018-040001
- kind: qa
- did: spex quarter **upper-b**: **65/65** (9.5 min). While it held
  `:77`, fixed **B-385** (S4, filed this shift; B-382's dialog half): the
  New TODO dialog's Similar TODOs, Make subtask of… and `[[` rows, and
  the 800 px "Enter picks:" line, drew a long title's start, so a TODO
  listed for its 31st word read "Filler word Filler word…". Each list's
  query now reaches `draw_similar`/`unseen_pick_note`, which draw
  `picker_title/3` (a match past the cut is drawn from its word, after a
  "…"). Also B-384's two core leftovers: the details pane's Subtasks
  rows (232 px) and "↳ parent" line called `FontMetrics.shorten/5`
  directly; they now use the pane's `shortened/4`. Then the last core
  one, the list's empty state: a search query exactly as wide as `No
  TODOs match "…"`'s room lost its last letter.
- found: B-385   fixed: B-385, B-384 (pane and empty-state follow-up)
  questions: none
- tests: spex 268 red (`no row shows Zanzibar: ["Filler word Filler word
  Filler word…", …]`) and 269 red (`a 32-glyph title that fits was cut
  to as many glyphs`), then both green with 265 267 152 120 221 61 63
  157 (10/10); units **463/463** first time; compile 0 boundary / 0
  other; upper-b **65/65**. By hand at 1680×1005: "…Zanzibar spice
  order  Untriaged", a press on it opened the TODO, no log errors.
  Spex 270 red (`a 121-glyph query that fits was cut`), then green with
  128 04 53; units 463/463 again; by hand the 121-glyph query quoted whole.
- checkpoints: `118b991` (B-385, B-384 pane, spex 268-269); `bcb7510`
  (B-384 empty state, spex 270); docs below
  (`refs/qa/latest`).
- next: spex quarter lower-a; a feature if Q-044..Q-069 is answered,
  else C-06 mouse-only at 800×500; B-384's peripheral callers.

## shift 20261018-043001
- kind: qa
- did: spex quarter **lower-a**: **75/75** (17 min). While it held
  `:77`, read the pane's Status/Priority/date code for C-06 (direction
  of the lists in short windows, the pinned `{:at, _}` list and its
  hit-test order, the store's no-op writes, the dialog's upward lists:
  all sound). Then **C-06 pass 4, mouse only** on `:77` at 1000×1000 and
  1000×650: Cancelled and Done (Complete all) on a parent with two open
  subtasks under Active; a 200 ms double-click on P89; Due by calendar
  on Sat Oct 24 / Sun Oct 25 under This week, then Clear; Planned on
  yesterday under Overdue; the Priority list pinned over its control
  ("No priority" picked there); all of it again after `qa restart`.
- found: none   fixed: none   questions: none
- tests: lower-a 75/75; no code changed, so no compile/unit run. `qa
  errors` clean after every sequence.
- checkpoint: docs only, `d634e29` (`refs/qa/latest`).
- next: spex quarter lower-b; shift 257 is a feature turn (any answered
  Q-044..Q-069), else C-05 pass 2; B-384's peripheral callers.

## shift 20261018-050001
- kind: qa
- charter: C-05 pass 2 leftovers (a feature turn, but no Q-044..Q-069
  had an `ANSWER:`); B-384's two confirms.
- did: spex quarter **lower-b**: **67/68** (10 min); 234 ("a press on +
  add a subtask… beside the box was refused") passed alone straight
  after: a flake. While it held `:77`: B-384 in `confirm_delete.ex` and
  `confirm_complete.ex` (`title_of/2` now measures first), spex 271
  written; red (a 52-glyph title that fit drawn 51 + "…" in Delete this
  TODO?), green. Then C-05's two untried leftovers at 1000×800 by mouse
  and real keys: "+ blocked by…" with a 300-character blocker, "↳ make
  subtask of…" with it, and a move between two 300-character parents.
  All right except History's link lines, which ended in a lone "…" after
  the quote (B-386), fixed with spex 272.
- found: B-386 (S4)   fixed: B-384 (confirms), B-386   questions: none
- tests: lower-b 67/68 (234 flake); 271 + 158 09 195 green; 272 + 218
  248 262 263 266 green; units 463/463 (after B-037 reruns); compile
  0/0. `qa errors` clean after every sequence.
- checkpoint: `9b05306` (B-384 confirms), `85c2a58` (B-386), then the
  end-of-shift docs checkpoint (`refs/qa/latest`).
- next: spex quarter upper-a; shift 258 may take a feature (none
  approved yet), else C-05's editor keyboard-only with shortcut letters;
  B-384's seven peripheral callers.

## shift 20261018-053001
- kind: qa
- charter: C-05 pass 2's last angle (a feature turn, but no Q-044..Q-069
  had an `ANSWER:`); B-384's status-bar callers.
- did: spex quarter **upper-a**: **56/57** (11.7 min); 101's `setup_all`
  reset timed out on `TodoStore.sync` and 101 passed alone straight after.
  While it held `:77`: B-384 in `status_bar.ex` (`fit/3` for every
  message, `quoted/3` for the search count; both now measure first, and
  `fit/3` no longer squeezes a line that fits), spex 273 written; red
  (a 102-glyph query that fit drawn 101 + "…"), then red on scenario 2
  with only `quoted/3` fixed (a 206-glyph `Deleted "…"` title cut), green
  with both. Then C-05's editor keyboard-only at 1000×800: every shortcut
  letter typed into title and description lands and is stored; focus
  after Ctrl+S, `j` and Esc as designed. Enter in the title does nothing
  while the dialog's creates: Q-070. Last: B-384 in `TagEditor.fit/3`
  (a chosen chip's label), spex 274 red (a 43-glyph label cut), green.
- found: none (Q-070 asked)   fixed: B-384 (status bar, tag chip)   questions: Q-070
- tests: upper-a 56/57 (101 setup flake, 1/1 alone); 273 + 128 197 72 04
  09 158 green; 274 + 27 125 126 58 green; units 463/463; compile 0/0.
  `qa errors` clean after every sequence.
- checkpoint: `5271943` (B-384 status bar, spex 273), `5f6894a` (tag
  chip, spex 274), then the
  end-of-shift docs checkpoint (`refs/qa/latest`).
- next: spex quarter upper-b; shift 259 may take a feature if anything is
  answered, else C-07 or C-09 pass 3; B-384's last four callers (low).

## shift 20261018-060001
- kind: qa
- charter: C-07 pass 3 (search; 258 was qa and no Q-044..Q-070 had an
  `ANSWER:`), finished.
- did: spex quarter **upper-b**: **72/72** (11.3 min). While it held
  `:77`, by reading and `QueryLang` probes in a build copy: `-term` and
  `#tag` are literal free text and free text never searches labels
  (Q-071); the popup offered a facet only for a lower-case start
  (B-387: unit test red, fix parked); `tools_bar.ex` kept the lit popup
  row by number through B-131's snapshot redraw (B-388, fix parked, spex
  276 written). On `:77`: B-388 reproduced: Tab after another client
  removed the lit label raised `FunctionClauseError` in
  `complete_suggestion/2` and left the whole toolbar dead. 275 and 276
  red on the old code, both fixes in, green. Then B-388's shape in the
  Tags band: the lit label was looked up by number in the live
  vocabulary, so Enter added `zz-0`, a label another client added and
  the band never drew (B-389); spex 277 red (`["#TODO", "zz-0"]`), fix
  in `tag_editor.ex` (the highlight is the label), green.
- found: B-387 (S4), B-388 (S1), B-389 (S3)   fixed: all three
  questions: Q-071
- tests: upper-b 72/72; 275 276 + 28 80 245 250 green; 277 + 27 141 246
  257 green; units 464/464 (twice); compile 0/0. `qa errors` clean after
  each fix's by-hand replay.
- checkpoint: `5926729` (B-387 + B-388), `9b3584d` (B-389 and the
  shift's docs), then the end-of-shift docs checkpoint (`refs/qa/latest`).
- next: spex quarter lower-a (B-389 replayed by hand in the dialog and
  the details editor: clean); a feature if anything is answered, else C-09 pass 3; B-388's shape in
  other highlights.

## shift 20261018-063001
- kind: qa
- charter: B-388's shape in other highlights (baton item 2; 259 was qa
  and no Q-044..Q-071 had an `ANSWER:`), on C-05's `[[` picker.
- did: spex quarter **lower-a**: **75/75** (16.7 min). While it held
  `:77`, by reading: the `[[` link picker in the details editor and the
  New TODO dialog held its lit row as a number and looked rows up in the
  live store; the editor never redraws on a snapshot while editing, the
  dialog only when its similar titles change. A `Similar.picker_titles`
  probe in a build copy showed a TODO renamed "Pla" by another client
  sorts above Plan, so Down-lit Plan → Enter links Water (B-390). Fixes
  written and compiled in a copy while the quarter ran; spex 278 (editor)
  and 279 (dialog) **red** on the old code (`[Water the plants]` linked),
  green after. A forced compile also showed B-389's unused `index` in
  `tag_editor.ex:311` (fixed: `_index`).
- found: B-390 (S3)   fixed: B-390
- tests: lower-a 75/75; 278 279 + 107 152 156 157 117 268: 8/8; units
  464/464 (second run; first was B-037's 23); compile 0/0. By hand on
  `:77`: the picker redraws with Plan still lit, Enter stores Plan; `qa
  errors` clean.
- checkpoint: `f1c0fd1` (B-390), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- next: spex quarter lower-b; the dialog's "↳ subtask of" column (same
  shape, a press by row number); C-09 pass 3.

## shift 20261018-070001
- kind: qa
- charter: baton items 1-2 (260 was qa, no Q-044..Q-071 `ANSWER:`, no
  new INBOX): spex quarter lower-b, then B-390's leftover on C-05 (the
  dialog's "Make subtask of…" column), then C-09 pass 3 (keyboard at
  1009 rows).
- did: lower-b **68/68** (9.9 min). While it held `:77`, by reading: the
  dialog's `:radix_todos` handler left a typed parent query's column
  undrawn while a press/Enter took the row by number from the live store.
  A `parent_candidates` probe in a build copy: a TODO renamed "Pla" sorts
  first. Spex 280 (list searched "cobalt" so only the column can draw
  Pla; real keys; the rename as another client) **red** ("the column kept
  its old rows"), fixed (a snapshot with a parent query typed redraws),
  green. The details pane's parent/blocker pickers draw only in the
  viewer, which redraws every snapshot: unaffected. C-09 pass 3 at 1009
  rows: End, Home, PgDn, `space` clean; ten fast `k` leave the highlight
  seconds behind the pane: frame grabs put a move at 170-230 ms (pane
  closed), 310-370 ms (open) vs ≤78 ms at 9 rows (B-392: every snapshot,
  cursor-only too, rebuilds all rows; the view snapshot a second time).
- found: B-391 (S3), B-392 (S3)   fixed: B-391
- tests: lower-b 68/68; 280 + 103 120 121 221 279 268 134 168: 9/9;
  units 464/464 (third run; B-037's 13 and 36 first); compile 0/0. By
  hand on `:77`: the column redraws on a rename with nothing typed, the
  field keeps its text and caret, a press on the drawn Water row stores
  Water as the parent; `qa errors` clean.
- checkpoint: `ac9055d` (B-391), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- next: B-392 (spex first, timed); spex quarter upper-a; C-09 pass 3
  leftovers (held `j`, a sort with the cursor deep).

## shift 20261018-073001
- kind: qa
- charter: baton item 1 (261 was qa; no Q-044..Q-071 `ANSWER:`, no new
  INBOX): B-392, then spex quarter upper-a (the fix touched the list's
  shared plumbing).
- did: spex 281 first (1009 TODOs, pane open on row 1, ten real `j`s, the
  store's cursor checked, then a press on row 12 timed to its open):
  **red**, 2995 ms. The pane rebuilt all rows for a cursor-only snapshot
  and again for every view snapshot (the open TODO, any status line or
  menu). Fix in `todo_list_pane.ex` / `todo_card.ex`: a cursor-only
  snapshot re-fills two rows (fill and left bar, now id
  `{:todo_accent, uuid}`); a view snapshot re-strokes the old and new
  open rows, drops a hover under a modal by a re-fill, else draws
  nothing; the chase's scroll under a resting pointer re-fills instead of
  rebuilding. A probe put `Subtasks.progress/2`'s O(n²) at 32 ms of the
  170-230 ms full rebuild: noted, not filed.
- found: none new   fixed: B-392
- tests: 281 red then green; 02 11 91 94 242 243 251 281 8/8, 25 99 106
  109 110 147 164 165 8/8; upper-a **57/57** (11.5 min); units 464/464
  first run; compile 0/0. By hand at 1009: ten `k`, fill, bar and outline
  on the store's row in the first shot; one `k` drawn in the first
  grabbed frame (78 ms, was 306-372); hover dropped under the dialog;
  `qa errors` clean.
- checkpoint: `6459036` (B-392), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- next: upper-b quarter; C-09 pass 3 leftovers (sort with the cursor
  deep, held `j`, profile the full rebuild); B-384's last callers.

## shift 20261018-080001
- kind: qa
- charter: baton item 1 (262 was qa; no Q-044..Q-071 `ANSWER:`, no new
  INBOX): spex quarter upper-b, then C-09 pass 3 leftovers (held `j`, a
  sort with the cursor deep, profile the full rebuild).
- did: upper-b quarter first. Profiled the 1009-row rebuild in a build
  copy: 139 ms of row building, nearly all Scenic's per-primitive option
  validation; a push ≈10 ms warm (B-393, filed with a sketch). Spex 282
  (hold `j` through 30 repeats at 1009 with the pane open, press the row
  above the cursor): **red**, "meant for 0022, opened 0008"; by hand the
  press opened 0031 with the cursor on 0054. Fix in `todo_list_pane.ex`:
  one push per mailbox pass (`push/2`, `:push_now`). Red-checked again
  on the old file with the spex's 150 ms pause (opened 0011). Sort change
  with the cursor deep at 1009, pane closed and open: clean.
- found: B-393 (S4), B-394 (S3)   fixed: B-394
- tests: upper-b **79/79** (12.5 min); 282 red then green; 282 281 251
  02 11 109 164 91 243 9/9; 03 04 09 25 99 100 106 110 142 147 148 165
  181 201 242 15/15; units 464/464 first run; compile 0/0. By hand at
  1009: a press 80/150 ms after the release opens the right row in 44 ms;
  `qa errors` clean.
- checkpoint: `b68a133` (B-394), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- next: lower-a quarter; held `k`/PgDn at 1009; B-393 or C-12.


## shift 20261018-083001
- kind: qa
- charter: baton item 1 (263 was qa; no Q-044..Q-071 `ANSWER:`, no new
  INBOX): spex quarter lower-a, then C-09 pass 3 leftovers (held `k` and
  Page Down at 1009 rows, pane open).
- did: lower-a first (75/75). Wrote spex 283: End, hold `k` through 30
  repeats, press the row below the cursor (drawn at the list's top); hold
  PgDn through 30 repeats from row 1, press the row above the cursor.
  Green on the current pane; red-checked on the pre-B-394 pane
  (`qa/pending/todo_list_pane.ex.orig263`): "meant for 0970, opened
  0986", so B-394's one push per mailbox pass already covers both keys;
  the fix was copied back (`cmp` clean). By hand at 800×500 with 49 rows:
  Page Down moves a fixed 10 rows though the help says "one screenful",
  and with 6 rows on screen the second press skipped rows 12-15 unseen
  (B-395, filed with a fix sketch).
- found: B-395 (S4)   fixed: none (spex 283 is a guard)
- tests: lower-a **75/75** (16.6 min); 283 green, red on the old pane,
  then green code back in place; units 464/464; compile 0/0; `qa errors`
  clean.
- checkpoint: `8d4e8ae` (spex 283, B-395), then the end-of-shift docs
  checkpoint (`refs/qa/latest`).
- next: lower-b quarter; B-393 or B-395, or C-12 pass 4.


## shift 20261018-090001
- kind: qa
- charter: baton item 1 (264 was qa; no Q-044..Q-071 `ANSWER:`, no new
  INBOX): spex quarter lower-b, then B-395 (C-09 pass 3's last keyboard
  bug), then C-12 pass 4 at 1009 rows.
- did: lower-b first (68/68). B-395: the keymap's `page_rows` was a fixed
  10 that no caller overrode, so Page Down skipped rows in a short window.
  `TodoListPane.page_rows/1` (pure: rows a frame draws whole, ≥ 1) and the
  root scene's `key_context/1` passes it in list mode; keymap doc updated;
  spex 283's PgDn landing follows the window's count. Spex 284 (new):
  49 TODOs at 800×500, Page Down twice, press the list's top row: red on
  the old code ("rows 12-15 were never drawn"), green with the fix. Unit
  file `test/gui/todo_list_pane_test.exs` (4 tests, red without the
  function). By hand: pages 2-7, 8-13, Page Up back to 7. The board still
  pages 10 and skips in a short window: B-396 (S4, peripheral, filed).
  C-12 pass 4 at 1009/1011 rows: deep Delete + Enter, deep space-complete,
  Complete all and Delete all on a parent at row 999, the TODO menu's
  Delete on row 1002 (mouse only): all correct, scroll held.
- found: B-396 (S4)   fixed: B-395 (S4)
- tests: lower-b **68/68**; 284 red then green; 284 283 11 02 94 5/5;
  units **468/468**; compile 0/0; `qa errors` clean.
- checkpoint: `0a54086` (B-395), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- next: upper-a quarter; C-12 pass 4 leftovers or B-393.

## shift 20261018-092001
- kind: qa
- charter: baton item 1 (265 was qa; no Q-044..Q-071 `ANSWER:`, no new
  INBOX): spex quarter upper-a; C-12 pass 4's "confirm answered while
  another client writes" (by reading: already covered by B-319 and B-321
  on Q-055); then B-384's two core callers left (toolbar).
- did: upper-a first (**57/57**, ≈18 min). Found that B-384's "fixed strings"
  both hit at the default 1680 window: the empty search bar's hint read
  `…due:<7…` and the Sort box `Priority (low first…` (`FontMetrics.
  shorten/5` always reserves one "…"). `Dropdown.shorten/2` and
  `ToolsBar.hint_text/2` now measure first, as `TagEditor.fit/3` does.
  Spex 285 (new: type and clear the bar, then pick Priority (low first)
  by a press): red on the old code (`["search — try tag: status: due:<7…"]`), red on the Sort box with only the hint fixed (`["Priority (low first…"]`), green with both. Unit test in `test/gui/dropdown_test.exs`:
  red on the old code (`"Priority (low first…"`), green after.
  C-12 pass 4: another client deleting a TODO while its complete
  confirm asks leaves the confirm asking, and Complete anyway writes
  Done and History onto the deleted record, saying "Completed …"
  (B-397, filed with a fix sketch). The TODO menu's Complete on a deep
  parent (row 1003 of 1010, mouse only): asked, Complete all right,
  scroll held.
- found: B-397 (S4)   fixed: B-384's toolbar callers (S4)
- tests: upper-a **57/57**; 285 red then green; 285 159 123 26 03 98 6/6;
  units **469/469**; compile 0/0; `qa errors` clean.
- checkpoint: `7f02121` (B-384 toolbar), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- next: upper-b quarter; B-397 (spex 286 first); then B-393.

## shift 20261018-095001
- kind: qa
- charter: baton item 1 (266 was qa; no Q-044..Q-071 `ANSWER:`, no new
  INBOX): spex quarter upper-b; then B-397 (C-12 pass 4's last case).
- did: upper-b first (**83/83**, ≈14 min). While it held `:77`, wrote
  spex 286 and parked the fix in `qa/pending/` (compiled clean in a
  `MIX_BUILD_PATH` copy). B-397: both confirms read their target once, on
  open, and wrote to it when answered, even after another client deleted
  it. `confirm/2` in `confirm_complete.ex` and `confirm_delete.ex` now
  checks the uuid is still in the TODO snapshot; if not, it writes
  nothing, closes, and says `"X" was deleted elsewhere` (`:warning`).
  New `MemexSeeder.stored_as_another_client!/1` reads a deleted record.
  Spex 286 red on the old code (`Completed "Water the plants"`), red on
  scenario 2 with only the complete fix (`Deleted "Old idea"`: the delete
  case was real too), green with both. Replayed by hand: fine.
  Replaying found B-398: `x` on the "This TODO is no longer here" pane
  asked to delete "(no TODO selected)"; its Delete did nothing. Fixed in
  `Commands.actions(:delete_todo, …)` (asks nothing unless the open uuid
  is in `all`); the TODO menu greys Delete TODO there too. Spex 287 red
  then green; keymap tests updated (+1).
- found: B-398 (S4)   fixed: B-397 (S4), B-398 (S4)
- tests: upper-b **83/83**; 286 red, red, then green; 286 09 158 190 195
  211 217 222 **8/8**; 287 red then green; 287 286 09 11 68 195 211
  **11/11**; units **470/470**; compile 0/0; `qa errors` clean.
- checkpoint: `61ac08f` (B-397), `bf8d2be` (B-398), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- next: lower-a quarter; the vanished pane's other live menu rows; B-393.

## shift 20261018-102001
- kind: qa
- charter: baton item 1 (267 was qa; no Q-044..Q-071 `ANSWER:`, no new
  INBOX): spex quarter lower-a; then B-398's lead, the TODO menu's rows
  still live on a vanished pane (C-12).
- did: lower-a first (**74/75**, ≈16 min: spex 61's parked-draft step
  failed under load and passed solo right after, so a flake, not filed).
  While it held `:77`, read the vanished pane's routes: `e` and the
  menu's Edit TODO set `editing?: true, focus: :details` with no editor
  drawn, so `Keymap.typing?/1` swallowed `n`, `/`, `j`… until Esc
  (**B-399**, S3). Fixed in `Commands.actions(:edit_todo, …)` (answers
  `[]` unless the open uuid is in `all`; `still_here?/2` shared with
  B-398's Delete clause), which greys the menu's Edit TODO as well. Open
  and Complete stay live by design: the cursor resolves to the
  highlighted neighbour and both act on it. Spex 288 (mouse menu row,
  then `e` + `n`), keymap unit test.
- found: B-399 (S3), B-400 (S3: Save in the editor after another
  client deleted the TODO did nothing and said nothing)
  fixed: B-399 (S3), B-400 (S3: `save/2` says `"X" was deleted
  elsewhere` and keeps the editor; spex 289)
- tests: lower-a **74/75** (61 flake; solo pass); keymap test red then
  green (54/54); 288 red on the old code (`editing?: true`), then 288
  287 82 07 43 **5/5**; units **471/471** (second run; B-037's 25
  first); compile 0/0; hand replay on `:77` clean, `qa errors` clean.
  B-400: 289 red on the old code (`status: nil`), 289 288 07 43 **4/4**,
  units **471/471** (second run), compile 0/0, Ctrl+S replayed by hand.
- checkpoint: `1e42b74` (B-399), `32ac29e` (B-400), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- next: lower-b quarter; the pane's other mid-edit states when the TODO
  vanishes; B-393.

## shift 20261018-105001
- kind: qa
- charter: baton items 1-2 (268 was qa; no Q-044..Q-071 `ANSWER:`, no new
  INBOX): spex quarter lower-b; then B-400's family, the viewer's mid-edit
  states when another client deletes the open TODO (C-05).
- did: lower-b first (**67/68**, ≈10 min: spex 234 failed under load and
  passed solo right after, so a flake, not filed). While it held `:77`,
  read the vanish path: the missing page parks the pane's fields but kept
  their text, the ViewStore focus and `pane_unsaved?`, and an open list's
  capture. Wrote spex 290 and the fix (parked in `qa/pending/`), then
  reproduced by hand: a half-typed subtask kept `focus: :subtask`, `n`
  typed into the hidden field, and a row press was refused as "editing in
  progress" (**B-401**, S3). Fixed with `let_go_of_vanished/3` in the
  pane: it clears, blurs and unfocuses the three parked fields, drops an
  open list and its capture, and names the subtask not added on the
  status line. Driven after the fix: a "make subtask of…" query lets go
  too; a local Delete still says "Deleted …". An open Due date picker
  still eats one press (**B-402**, S4: contrib's DatePicker has no close
  put; patch sketch in the entry).
- found: B-401 (S3), B-402 (S4, upstream: `qa/patches/b402_date_picker_close.patch`)   fixed: B-401 (S3)
- tests: lower-b **67/68** (234 flake; solo pass); 290 red on the old
  code (`focus: :subtask, pane_unsaved?: true`), scenario 2 red with the
  fix minus `release_input`, then 290 133 289 135 127 288 **7/7**; units
  **471/471** (second run; B-037's 22 first); compile 0/0; hand replay
  on `:77` clean, `qa errors` clean.
- checkpoint: `cd37a77` (B-401), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- next: upper-a quarter; B-402's contrib patch; the rest of the vanish
  family ("+ blocked by…", board/calendar); B-393.

## shift 20261018-111001
- kind: qa
- charter: baton items 1-2 (269 was qa; no Q-044..Q-071 `ANSWER:`, no new
  INBOX): spex quarter upper-a; then the vanish family on drags (C-13 /
  C-09, with the board's twin from C-10).
- did: upper-a first (**57/57**, 11.5 min). While it held `:77`, read the
  list pane's row drag: the todos snapshot never looked at `row_drag`, so
  a held row whose TODO another client deleted went on dragging nothing,
  silently, and a press in waiting opened the deleted TODO on release
  (**B-403**, S4). The board's twin was worse: its drop wrote the column's
  status and a History line onto the deleted record, B-397's shape
  (**B-404**, S4). Wrote spex 291/292 and parked the fixes; both spex red
  on the old code, B-404's write and B-403's click-in-waiting confirmed
  by hand with real `Probes` presses. Fixed with `let_go_of_vanished/3`
  in both panes: the drag ends as Esc ends it, the keyboard capture goes,
  and the status line says `"Old idea" was deleted elsewhere`. The
  calendar has no drag, so no third twin. Then "+ blocked by…" half-typed
  and the TODO deleted elsewhere, by hand: clean (B-401's code).
- found: B-403 (S4), B-404 (S4)   fixed: B-403, B-404
- tests: upper-a **57/57**; 291/292 red on the old code (status nil), then
  291 292 106 110 162 109 139 163 199 **9/9**; units **471/471**; compile
  0/0; hand replay on `:77` clean (no write, warning shown, `n` free after
  the vanish), `qa errors` clean.
- checkpoint: `4a6928a` (B-403/B-404), then the end-of-shift docs
  checkpoint (`refs/qa/latest`).
- next: upper-b quarter (85 files); B-393; core pass-2 angles.

## shift 20261018-113001
- kind: qa
- charter: baton item 1 (270 was qa; no Q-044..Q-071 `ANSWER:`, no new
  INBOX): spex quarter upper-b; then C-13 / C-09, another client
  mid-gesture, next to B-403's fix.
- did: upper-b first (**90/90**, 13.6 min). While it held `:77`, read the
  list pane's todos snapshot handler: it never re-works a live row drag's
  target, though the wheel and the edge pull do (B-192). By hand with a
  real `Probes` hold: another client's new TODO slid every row down one,
  the outline and "drop to make it a subtask" rode down with "Plan the
  cobalt expedition", and the release, which reads the row under the
  pointer, moved "Old idea" under "Pay the electricity bill" instead
  (**B-405**, S3). A first spex asserting only the drop passed on the old
  code (the drop was already right); rewritten as spex 106's B-192
  scenario (the slide brings the held row itself under the pointer: no
  outline allowed), red for the right reason. Fixed with one `retarget/3`
  call in the snapshot handler; both slide directions replayed by hand.
- found: B-405 (S3)   fixed: B-405
- tests: upper-b **90/90**; 293 red on the old code, then 293 291 106 109
  110 145 251 91 **8/8**; units **471/471** (first run 419/471, B-037's
  flake right after the spex; rerun clean); compile 0/0; `qa errors`
  clean.
- checkpoint: `1dbe4d9` (B-405), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- next: lower-a quarter; B-405's leads (held row re-sorted away, slide
  during an edge pull); B-393; core pass-2 angles.

## shift 20261018-120001
- kind: qa
- charter: baton item 1 (271 was qa; no Q-044..Q-071 `ANSWER:`, no new
  INBOX): spex quarter lower-a; then B-405's leads, another client
  mid-drag.
- did: lower-a first (**75/75**, 16.7 min). While it held `:77`, read the list pane's
  todos snapshot handler next to B-405's `retarget/3`: after it, the same
  handler still chases the open TODO when a write re-sorts it out of view
  (B-175, Q-037), and a cursor another client's delete moved, on the
  grounds that the pointer is in the details pane. During a row drag it
  is in the list. B-405's two leads are clean by reading (the held row
  re-sorted away: retarget and the release both read the row under the
  pointer; an edge-pull tick retargets on its own scroll). Spex 294
  written first (pane open on "Read Widgex guide", "Old idea" held over
  "Pay the electricity bill", another client renames the open TODO to
  sort last below the fold): red on the old code ("a subtask of nil"); by
  hand the list jumped to its foot from under the held pointer, no
  outline on screen, and the release did nothing (control without the
  write: the drop worked). Fixed by gating that chase on no row being
  held (one file); replayed by hand: list stays, drop lands on the
  outlined row.
- found: B-406 (S3)   fixed: B-406
- tests: lower-a **75/75**; 294 red on the old code, then 294 293 291
  106 100 233 243 283 284 **9/9**; units **471/471** (third run: 443,
  419 first, B-037's flake after the spex); compile 0/0; `qa errors`
  clean.
- checkpoint: `e4e673f` (B-406), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- next: lower-b quarter; B-393 (S4, risky); core pass-2 angles; the chase during a
  scrollbar-thumb drag (lead, not filed).

## shift 20261018-123001
- kind: qa
- charter: baton item 1 (272 was qa; no Q-044..Q-071 `ANSWER:`, no new
  INBOX): spex quarter lower-b; then a pass-2 angle never run on the
  core: P2-03 mouse only with the other buttons (right, middle).
- did: lower-b first (**67/68**, 10 min). Spex 234 failed at its last
  step ("a press on + add a subtask… beside the box was refused"), the
  third failure at that step in the last four lower-b runs, each passing
  solo after. Filed it rather than calling it a flake again: **B-407**.
  Certain cause found in the spex: after the first pick, the second
  `wait_for_on_screen?([:blocker_pick_0])` is satisfied by the first
  listing's stale semantic entry, so the press was timed by a 300 ms
  sleep alone. Replaced with `wait_for_no_text?` / `wait_for_text_matching?`
  on the box's own heading ("Blocked by — click"). By hand at 1280×700
  with `Probes` (type "gar", press the subtask field 0-300 ms later):
  one 0 ms try in ~17 left the keyboard in "+ blocked by…", the spex's
  failure state; never at 20 ms or more. Cause not found (reading traced
  every ordering to `:subtask`); B-407 stays open on that. Then by hand on `:77`:
  right- and middle-presses on a row's checkbox and body, New TODO,
  Filter, Sort, the TODO menu, search; the pane's Complete, Edit,
  Delete, Status, Priority, Due, ×, New subtask…; the New TODO dialog's
  scrim, Create and Cancel with a draft; and a right/middle press during
  a held row drag; the wheel over both dialogs' scrims with 69 rows
  behind (control without a dialog scrolls). All inert (revision, cursor, focus, dialog, draft
  unchanged; the drag's left release made exactly one `subtask_of`); no
  log errors. Nothing filed.
- found: B-407 (S4, spex 234 + a 0 ms app race)   fixed: — (spex half only)
- tests: lower-b **67/68** (234); 234 solo 1/1 with the new waits, 234
  182 232 233 **4/4**, 234 twice more 1/1; units **471/471** first run;
  compile 0/0; `qa errors` clean.
- checkpoint: `37b1b84` (B-407), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- next: upper-a quarter; watch 234 in lower-b (B-407); B-393; core
  pass-2 angles (P2-07 time boundaries is the least-deep core pass-2).

## shift 20261018-130001
- kind: qa
- charter: baton item 1 (273 was qa; no Q-044..Q-071 `ANSWER:`, no new
  INBOX): spex quarter upper-a; then a core pass-2 angle the calendar
  handed us: P2-07 time boundaries on a **Sunday**, the first day of the
  app's week (2026-10-18).
- did: upper-a first (**57/57**, 11.5 min). While it ran, read B-407's
  focus paths (ruled out three setters; lead: the by-hand failures all
  typed onto a non-empty query; in the entry) and the date code. Then on
  `:77`, 13 TODOs dated around the week and month edges (Sat 17 / Sun 18
  / Sat 24 / Sun 25 / Oct 31 / Nov 1, legacy week plans of 11/18/25):
  Filter → This week, This month, Overdue, Next 30 days by mouse; typed
  `date:today`, `due:<7d`, `planned:2026-10-20`; the pane's Due picker
  (today in the Su column; Sat 24 joins This week; Sun 25 under This
  week drops the row, keeps the pane, says so; History logs both); Sort
  → Due date (soonest); the New TODO dialog's picker on today ("due
  today"). All right except one inconsistency: a week plan matches
  `date:today` only on its Sunday and no exact day of its week:
  **Q-072** (product choice; ready patch, red then `test/core` 269/269 in
  a `/tmp` copy, not applied). In passing on the calendar: today's green
  cell hides its count, **B-408** (S4, calendex, peripheral; patch
  proposed in the entry). No log errors.
- then B-407 on `:77` (probe `qa/patches/b407_race_probe.exs`): fails
  ~1 in 10 at 0 ms, empty or non-empty query alike (lead refuted); an
  `:erlang.trace` of `ViewStore.set_focus/1` and the pane's timer
  receives found the cause: the press also hits the root's
  `:background`, whose `keep_typing` schedules `:open_held`, which reads
  a stale `:list` focus and sets `:blocker_pick`, racing the settle.
  Fix sketch in the entry; not fixed (no time to go red first).
- found: Q-072, B-408 (S4, upstream); B-407's cause   fixed: —
- tests: upper-a **57/57**; Q-072's patch `test/core` 269/269 (copy);
  no app code changed, so no compile/unit run needed.
- checkpoint: the end-of-shift docs checkpoint (`refs/qa/latest`).
- next: upper-b quarter; fix B-407 (cause known); core pass-2 (P2-04 /
  P2-05 are least deep).

## shift 20261018-133001
- kind: qa
- charter: baton item 1 (274 was qa; no Q-044..Q-072 `ANSWER:`, no new
  INBOX): spex quarter upper-b, then fix B-407 (cause found in 274).
- did: upper-b first (**92/92**, 13.8 min). While it ran, wrote spex 295
  (24 tries: "gar" in "+ blocked by…", then at once a press on "+ add a
  subtask…"; every try must end on `:subtask`) and the fix in
  `todo_details_pane.ex`: a field press refused under the blocker box is
  marked `settling`; `:open_held` (from the root background's
  keep-typing) holds back while it settles, runs after if the press was
  the box's, and is dropped if the field won, until the snapshot shows
  that focus (2 s bound). Red first against the pre-fix copy: **3/24**
  lost the keyboard to `:blocker_pick`.
- found: — (checked a lead: the blocked-by box over "New subtask" at
  1280×700; the button's uncovered end still opens the New subtask dialog
  with the draft: fine)   fixed: **B-407** (S4)
- tests: upper-b 92/92; 295 red 0/1 (3/24), then 295 234 182 232 233 93
  45 77 102 135 177 **12/12**; compile 0/0; units **471/471**; by hand
  the 274 probe **0/20** lost (was ~1/10), no log errors.
- checkpoint: `9883a85` (B-407), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- next: lower-a quarter; the scrollbar-drag chase lead; core pass-2
  (P2-04 / P2-05 least deep).

## shift 20261018-140001
- kind: qa
- charter: baton item 1 (275 was qa; no Q-044..Q-072 `ANSWER:`, no new
  INBOX): spex quarter lower-a, then the scrollbar-thumb chase lead
  (C-13 / C-09, another client mid-gesture; B-406's leftover).
- did: lower-a first (**75/75**, 17 min). While it ran, wrote spex 296
  and parked the fix. By hand: thumb held at the top with the pane open,
  another client renames the open TODO to sort last: the list and thumb
  jumped to the foot from under the pointer. With `Probes.mouse_up` the
  release's leading move put it back; a still release (the button alone)
  left it chased, and a press on the first row's place opened "Zz filler
  0007". Fix: the chase also waits while the thumb is held.
- found: **B-409** (S4)   fixed: **B-409**
- tests: lower-a 75/75; 296 red 0/1 on the old code, then 296 294 25 293
  100 283 284 **7/7**; compile 0/0; units **471/471** (second run; the
  first printed no summary line); by hand the press opens the first row,
  no log errors.
- checkpoint: `3fa3b68` (B-409), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- next: lower-b quarter; still releases on other held gestures (board
  card drag, pager, label band); core pass-2 (P2-04 / P2-05 least deep).

## shift 20261018-143001
- kind: qa
- charter: baton item 1 (276 was qa; no Q-044..Q-072 `ANSWER:`, no new
  INBOX): spex quarter lower-b; the still-release lead (read: only the
  list has held gestures in the core, all guarded by B-405/B-406/B-409);
  then C-15 on the core at **1366×768**, the commonest laptop screen,
  never tried before.
- did: lower-b first (**68/68**, 13 min, 234 green). At 1366×768 the
  list, toolbar, pane, editor and New TODO dialog fit, but the viewer's
  description box was one line ("… +3 more lines") over ~100 px of empty
  pane. The cause: with History left out for height, Subtasks start 110
  px lower than the description's 350 px reserve assumes. The fix: the
  box takes that room (`body_height/2` reads `lower_layout/1`).
- found: **B-410** (S4)   fixed: **B-410**
- tests: 297 red 0/1 on the old code ("did not draw the description's
  second line"), then 297 + the 18 spex at windows 678-787 tall
  **19/19**; compile 0/0; units **471/471**; by hand all four lines
  drawn, no log errors.
- checkpoint: `f4d3a4e` (B-410), then the end-of-shift docs checkpoint
  (`refs/qa/latest`).
- also by hand at 1366×768 after the fix: Due picker pick, Status →
  Blocked, "+ blocked by…" link and its × (all stored, no log errors).
- next: upper-a quarter; the rest of 1366×768 on the core (Priority,
  Planned, pager, "Linked from", label band, `[[`); core pass-2 (P2-04 /
  P2-05 least deep).

## 20261018-145001 — C-15 1366×768 on the core (the rest), P2-04/P2-01/P2-05 there
- kind: qa
- did: spex quarter **upper-a** first (57 files, 12 min). Then by mouse at
  1366×768, the leftovers from shift 277: Priority list (fits to y≈657,
  P89 just above "+ add a subtask…", the press stores 89), Planned picker
  (clear of the subtask field, Oct 31 stored), six typed subtasks and the
  pager (4 + "+ 2 more" / "2 earlier", tight above the field, both
  pages), "Blocked by" + "Linked from" together at the taller box's foot
  (the name opens its TODO), the editor's `[[` picker and label band, the
  dialog's `[[` picker (right of the dialog, to x≈1353), an editor draft
  surviving New TODO opened and created over it. Then the same writes
  across views (board Blocked column and counts, calendar dots and day
  panel), through `qa restart` (all back, History lines too), and 300
  rows (wheel, thumb to the foot, row presses and a checkbox land).
- found: none. Checked and left: a label typed `home, garden` is one
  label (Q-004's answer); the board's Untriaged order is priority then
  newest (DEVIATIONS 2026-10-15); the `[[` heading "Link to — click" is
  as coded.
- tests: spex upper-a **57/57**; no code changed (no compile/unit run
  needed); no log errors all shift.
- checkpoint: `3d87cf1` (docs only, `refs/qa/latest`).
- next: upper-b quarter; core leads in STATE Next up 2-4; C-15's resize
  during an edit/dropdown/drag when the core runs dry.

## 20261018-151001 — upper-b quarter; C-15 resize mid-drag (B-411); P2-08 pass 3 by code read (B-412)
- kind: qa
- did: spex quarter **upper-b** first (94 files, ~14.5 min). While it
  held `:77`: two read-only reviewers read spex 229-297 for honesty
  (P2-08 pass 3), and a code read of the list pane's resize path for
  C-15's unchecked "resize mid-drag" found it still chased the cursor's
  row with a row held. Spex 298 written first and seen red, then the
  fix, the touched area's spex, unit, and a hand replay on `:77` (hold
  Water over Read Widgex guide, shrink to 1680×705: the outline stays,
  the drop lands there).
- found: **B-411** (S3, fixed: a window shrink mid-drag scrolled the
  list from under the held row; the release dropped onto a row nobody
  outlined; spex 298, `todo_list_pane.ex` only). **B-412** (S4, open:
  spex 243, 238, 288 s1 can pass with their bug back, verified by
  reading; 255, 290 s2 reported, unverified; fixes sketched).
- tests: upper-b **94/94** (77 invalid in `setup_all`, cold-start sync
  timeout, passed on rerun with 298 red); 298 + 294, 296, 106, 12, 239
  **6/6** after the fix; unit **471/471** (429/471 straight after `qa
  spex`, the known flake, then clean); compile 0 boundary, 0 other.
- checkpoint: `66aaeb7` (B-411), end docs `55898a8` (`refs/qa/latest`).
  Also by hand after: the pane's Status list open through a shrink and
  the Due calendar open through a grow both follow the pane and store
  their pick (`blocked`, `2026-10-23`); clean.
- next: lower-a quarter; B-412's spex fixes while it runs; C-15's last
  resize-during cases (thumb held, toolbar list, board card drag).

## 20261018-154001 — lower-a quarter; B-412 spex honesty fixes; B-413 found
- kind: qa
- did: spex quarter **lower-a** first (69 files, ~17 min). While it held
  `:77`: B-412's fixes written: 243 records the unscrolled third row and
  refutes the first tick hit it; 238 types `k`/`j` after the Enter and
  waits for the cursor to move; 288 s1 gets a positive control (the same
  menu presses edit a TODO that is still here) and an `n` check; 290 s2
  waits for one more "Cancelled" (option labels are drawn only while a
  list is open). 255 and 290 s2 verified by reading (stale semantic
  entries: `find_clickable_elements` keeps one entry per id; the
  semantic store only inserts). Then the four run, a hand repro of 288's
  failure, and red checks of 243 (wheel removed: red, right reason) and
  238 (blur removed: still green, the blur is not load-bearing).
- found: **B-413** (S3, open: after a press on the TODO menu's greyed
  Edit TODO on a vanished pane, the next key is lost; the second `n`
  works; spex 288 s1 is its red test). B-412 mostly fixed (255 left).
- tests: lower-a **75/75**; 243, 238, 290 green, 288 **red on B-413**;
  unit **471/471**; compile 0 boundary, 0 other.
- checkpoint: `ffbd100` (spex + docs), end docs in `refs/qa/latest`.
- next: B-413 (288 red), lower-b quarter, 255's fix, C-15's last cases.

## 20261018-161001 — lower-b quarter; B-413 fixed (a key with a menu open was lost)
- kind: qa
- did: spex quarter **lower-b** first (68 files, ~10 min). While it held
  `:77`, B-413 read to its root: IconMenu ignores a press on a greyed row
  (the menu stays open); the next key is what shut it. With a menu open,
  IconMenu captures `[:key, :codepoint]` under the bar's `[:key,
  :cursor_scroll]`; the bar released, put `{:close_menu}` and re-sent the
  key at once, so the viewport gave it to IconMenu, which dropped it. Any
  key on any menu, in any state. Fix in `tools_bar.ex`: hold the key in
  `menu_key` and send it from `{:dropdown_closed}` (IconMenu sends that
  right after its own release). New spex 299 (`n`; `/` + `cobalt`, menu
  shut), red on the old bar for the right reason, each scenario; then
  green. Hand replay of B-413's repro: menu still open after the greyed
  press, first `n` opens the dialog with an empty title; Tab with the
  View menu open shows the board; a letter typed over the editor with
  the TODO menu open lands in the title.
- found: **B-414** (S4, upstream: a greyed menu row lights up with the
  full hover band). Fixed: **B-413** (S3).
- tests: lower-b **68/68**; 299 288 32 82 68 130 178 88 207 102 **14/14**;
  unit **471/471** (first run 419/471 straight after `qa spex`, B-037;
  rerun clean); compile 0 boundary, 0 other.
- checkpoint: `057a699` (B-413), end docs in `refs/qa/latest`.
- next: upper-a quarter, B-412's 255, C-15's last resize-during cases.

## 20261018-163001 — upper-a quarter; B-412 closed (spex 255); B-415 found and partly fixed
- kind: qa
- did: spex quarter **upper-a** first (57 files, 11.6 min). While it held
  `:77`, B-412's last piece: spex 255 read `:tag_band` by id, and the
  semantic index (a set: the scene that compiled an id last) and table
  (`{scene, id}`, insert-only) both keep the details pane's band, so the
  height and the label's band could come from different scenes or an
  older render. 255 now takes the dialog's scene from `:create_todo`,
  forgets that scene's band entries before "gard", reads both from the
  scene and projects the press through `fetch_scene_tx`. Red with B-372
  reverted ("the label band is 8 px tall"), green after. Then C-11's
  leftover, keys around an open menu: Esc shuts only the menu, `e` does
  Edit TODO as listed; but a menu or the Filter list opened from the
  search box and shut with Esc left the keyboard on the list (**B-415**).
  Spex 300, red on the old bar; fix in `tools_bar.ex` (remember a menu
  opened from the box; refocus it on a close with no pick and no key).
- found: **B-415** (S3, partly fixed: Filter list and letter-shut menu
  left). Fixed: **B-412** (S4, closed), B-415's menubar/Esc part.
- tests: upper-a **57/57**; 58 255 225 **3/3** (255 red first with B-372
  reverted); 300 299 68 288 **8/8** (300 red first); unit **471/471**
  (first run 439 after `qa spex`, B-037; rerun clean); compile 0 boundary,
  0 other.
- checkpoint: `9713401` (255), `98ea359` (B-415), end docs in `refs/qa/latest`.
- next: upper-b quarter, B-415's Filter-list and letter-shut leftovers,
  C-15's last resize-during cases.

## 20261018-170001 — upper-b quarter (B-416 cascade); B-415's toolbar lists fixed
- kind: qa
- did: spex quarter **upper-b** first (97 files, 16.3 min, load 4-5 with
  the quillex QA beam at 554%): **89/97, 1 invalid**. Spex 283 (held keys
  over 1000 rows) went red and, failing before its cleanup, left 1000
  rows that sank 284-291; a rerun of 283-291 did the same (283 red in its
  other half). 283 hasn't passed since B-411's list-pane fix: filed
  **B-416**, untriaged; test memex cleaned by hand. Meanwhile B-415's
  leftover: a Filter/Sort/View list opened from the search box and
  dismissed (Esc, a press outside) now refocuses the box
  (`tools_bar.ex`: `open_dropdown/3` records `list_from_search?`,
  `close_dropdown/2` sends `:refocus_search` when dismissed). Spex 300
  gained a Filter+Esc and a Sort+press-outside scenario, each red first
  (old bar; fix minus its outside branch). A press on the open list's
  own box doesn't shut it (**B-417**); a letter typed with a list or menu
  open is lost (confirmed by hand): **Q-073**.
- found: **B-416** (S3, open), **B-417** (S4, open), Q-073. Fixed: B-415's
  toolbar-list part.
- tests: upper-b **89/97 + 1 invalid** (B-416); 283-291+300 rerun 1/9
  (B-416); 300 **1/1** (3 scenarios, two red first); 300 299 03 142 3/4
  before 300's scenario 3 was reworked (B-417); unit **471/471**; compile
  0 boundary, 0 other.
- checkpoint: `15a2cb2` (B-415), end docs in `refs/qa/latest`.
  Triage at 17:27: 283 **alone passes** (order-dependent, not plainly
  B-411); 283 now deletes its rows in `on_exit` too (283 alone 1/1).
- next: B-416's order dependence (which file before 283 leaves state),
  then quarter lower-a, then B-417.

## 20261018-173001 — B-416 (spex 283 order dependence), B-417, B-418 (toolbar lists)
- kind: qa
- did: B-416 (priority 1): `mix spex` takes no `--seed`, so the order
  can't be replayed; the rerun was tainted by the quarter's leftover rows.
  The quarter's failure fits a window size left by an earlier file (283's
  `page_rows` read `ViewPort.info`, which keeps the start-up size).
  283 now resizes to 1680×1005 itself, computes its page from that, and
  its cursor wait names the row reached; 284, 12 and 137 restore the
  window in `on_exit`. B-417: the hit-tested "press on a box opens it"
  clause took captured presses over an open list's own box; it now
  matches only with every list shut. B-418 (found probing B-417's
  neighbours): the clear × cleared the search under an open list and left
  it open; the clause now shuts the list first. A press on New TODO with
  a list open checked by hand: fine.
- found: B-418   fixed: B-416 (inferred cause), B-417, B-418   questions: none
- tests: unit 471 passed · compile: 0 boundary, 0 other · spex: 283-291
  295 298 300 12/12; toolbar set (21 files) 25/25, again 25/25 on the final
  tree (spex-20261018-174827.log); search/toolbar set 10/10;
  301 red first, each scenario for the right reason
- checkpoint: 302a1d7 (B-416, B-417), ea7a9a2 (B-418), end 30b8e71

## 20261018-180001 — quarter lower-a; B-419 (search box pressed with a toolbar list open)
- kind: qa
- did: ran quarter lower-a first (B-416 settled, full run due). While it
  held `:77`, read B-418's unprobed neighbour (a press in the search box
  with a list open) down into Scenic: a captured press reaches only the
  capturer, so the search's TextField never hears it. Wrote spex 302 and
  a parked fix compiled in a `MIX_BUILD_PATH` copy; after the quarter,
  reproduced by hand, saw 302 red, applied the fix.
- found: B-419 (S3)   fixed: B-419 (`tools_bar.ex`: the captured-press
  clause shuts the list and refocuses the search for a press inside the
  box)   questions: none
- tests: unit 471 passed · compile: 0 boundary, 0 other warnings · spex:
  lower-a **75/75** (`spex-20261018-180030.log`); 302 red first
  (`spex-20261018-181958.log`), then 302 03 04 26 99 113 150 173 178 300
  301 **11/11** (`spex-20261018-182027.log`)
- checkpoint: `1b4a446` (B-419); end `3b8643d`

## 20261018-183001 — quarters lower-b and upper-a; B-420 (menubar icon pressed with a toolbar list open)
- kind: qa
- did: ran quarter lower-b first (full run due). While it held `:77`,
  took B-419's neighbour from the baton: read the captured-press clause and
  IconMenu (it reads presses by `request_input`, so a captured press never
  reaches it), wrote spex 303 and a fix compiled in a `MIX_BUILD_PATH`
  copy, parked as `qa/pending/tools_bar.ex.fix286`. After the quarter:
  reproduced by hand, saw 303 red, applied the fix (re-send the press to
  the viewport after the release, in screen coordinates), replayed by hand
  (Filter→TODO menu, Sort→View menu, a double-click, `n` after). Then
  started quarter upper-a (303 appended to `spex-upper-b.txt` and
  `spex-upper-half.txt`).
- found: B-420 (S4)   fixed: B-420 (`tools_bar.ex`)   questions: none
- tests: unit 471 passed · compile: 0 boundary, 0 other · spex: lower-b
  **68/68** (`spex-20261018-183039.log`, 10 min); 303 red first
  (`spex-20261018-184121.log`), then 303 302 301 300 299 178 173 150 113
  99 26 04 03 **13/13**; upper-a **57/57** (`spex-20261018-184528.log`)
- checkpoint: `1dece19` (B-420); end in `refs/qa/latest`

## 20261018-191001 — quarter upper-b (completes the full run); B-421 (B-419's caret leftover)
- kind: qa
- did: ran quarter **upper-b** first (100 files, 15.7 min): **101/101**,
  so B-416 is settled and the due full run (lower-a 75, lower-b 68,
  upper-a 57, upper-b 101) is green. Meanwhile wrote spex 304 and parked
  the fix in `qa/pending/tools_bar.ex.{orig,fix}287`; ran 304 red on the
  old code, then copied the fix in.
- found: B-421 (S4: a press in the search box with a toolbar list open
  focused it but left the caret where the field kept it)   fixed: B-421
  (the press is re-sent to the viewport after the release, B-420's way)
- tests: unit 471 passed · compile: 0 boundary, 0 other warnings · spex:
  upper-b 101/101 (`spex-20261018-191028.log`); 304 red then 304 302 303
  301 300 299 26 04 03 9/9 (`spex-20261018-192914.log`)
- checkpoint: `a7bcd9b` (B-421); end `6d15515`


## 20261018-194001 — B-422 (the open TODO deleted elsewhere: highlight and space on the wrong row); B-423 filed
- kind: qa
- did: probed STATE's lead 2. Opened a TODO and had another client
  delete it: the list highlighted the row that slid into its place while
  the pane said "This TODO is no longer here", and space completed that
  row unseen (Q-027's answer: one "current" TODO). Wrote spex 305 and saw
  it red twice on the old code; fixed it in the store (`cursor/4` keeps
  the pinned open TODO even once gone; the store's own deletes unpin
  first, so an in-app delete still lands on the next row) and in
  `commands.ex` (space and `<`/`>` do nothing on a gone cursor). Replayed
  by hand: no highlight, space inert, `j` opens row 1, in-app delete
  unchanged, × then a row press fine. Then filed B-423 (the hints still
  offer "enter open   space done" there), wrote spex 306 and parked its
  fix while quarter lower-b ran; after it, saw 306 red, applied the fix
  (`status_bar.ex` `hints/2`: "j/k move   n new   / search" there) and
  replayed by hand.
- found: B-422 (S3), B-423 (S4)   fixed: B-422 (`todo_store.ex`,
  `commands.ex`, `keymap_test.exs`), B-423 (`status_bar.ex`)
  questions: none
- tests: unit **472/472** (first run 455: B-037 after a spex run) ·
  keymap 55/55 · compile 0 boundary, 0 other · spex: 305 red
  (`spex-20261018-194408.log`, `-195022.log`), then 305 09 11 286-289 45
  93 94 96 **11/11** (`-194756.log`), 43 66 191 263 290-298 10 63 69 285
  **17/17** (`-195136.log`); quarter lower-b (store fix = shared
  plumbing): **68/68** (`-195537.log`, 10 min); 306 red
  (`-200549.log`), then 306 305 273 230 143 114 90 159 180 **9/9**
  (`-200613.log`); units 472/472 again
- checkpoint: `9d686b6` (B-422), `762cd8d` (B-423); end in `refs/qa/latest`

## 20261018-201001 — full-run quarter lower-a; B-424 (the board's hints over a vanished card)
- kind: qa
- did: resumed the full spex run B-422 made due: quarter **lower-a**
  **75/75** (`spex-20261018-201019.log`, 17 min). While it ran, read
  STATE lead 2 (the board's side of B-422/B-423) in `commands.ex` and
  `status_bar.ex`: on the board, over a card another client deleted,
  space, `<`/`>`, `x` and `e` act on nothing (B-422's guards), Enter
  reopens the same pane, j/k/h/l land on the first card; but the hints
  still offered "<> status   space done   enter open". Wrote spex 307
  (a press opens the card, another client's delete, the short hints;
  space and `>` write nothing, to any card or the deleted record; `l`
  opens the first card) and parked the fix. After the quarter: 307 red
  on the old code for that reason, then the fix (`hints/2` covers
  `mode: :kanban`, "j/k move   h/l column   n new   / search"), and a
  hand replay on `:77`.
- found: B-424 (S4)   fixed: B-424 (`status_bar.ex`)   questions: none
- tests: unit **472/472** · compile 0 boundary, 0 other · spex: lower-a
  **75/75** (`-201019.log`); 307 red (`-202733.log`), then 307 306 305
  292 138 10 **6/6** (`-202757.log`)
- checkpoint: `efe5c1f` (B-424); end in `refs/qa/latest`

## 20261018-204001 — full-run quarter upper-a; B-425 (the list's keys on a cursor a search hid, pane shut)
- kind: qa
- did: started the full run's **upper-a** quarter in the first two
  minutes (B-422 made it due): **57/57** green (`spex-20261018-204016.log`).
  Meanwhile, by reading, took B-356's lead (P2-02 keyboard angle): with
  the pane shut on a TODO a search hid, no row is lit but space, `<>`,
  Enter, `x` and `e` acted on it, and the hints offered them. Wrote spex
  308 and a keymap unit test (red in a `MIX_BUILD_PATH` copy, mid-run),
  parked the fix (`qa/pending/*.{orig,fix}290`). After the quarter: 308
  red on the old code (hints step), red again with only the hints half
  (space completed Water unseen), green with the fix; hand replay on
  `:77`, TODO menu greys the same items; the caret-hidden shape (open a
  subtask, shut its parent's caret, ×) checked by hand: clean.
- found: B-425 (S3)   fixed: B-425 (`commands.ex` `unseen?/1`,
  `status_bar.ex` hints)   questions: none (product note in B-425: Enter
  no longer reopens the TODO just shut)
- tests: unit **473/473** (first run 11 B-037 flakes, rerun clean) ·
  compile 0 boundary, 0 other · spex: upper-a **57/57**; 308 red
  (`-205345.log`, `-205409.log`), then 308 243 305 306 307 96 60 04 11
  193 63 69 138 242 82 32 **16/16** (`-205428.log`)
- checkpoint: `17899b2` (B-425); end in `refs/qa/latest`

## 20261018-211001 — full-run quarter upper-b; B-426 (pane hand-back timers vs the search bar)
- kind: qa
- did: started the full run's **upper-b** quarter in the first two
  minutes: **106/106** green (`spex-20261018-211011.log`, 19 min), which
  completes the full run B-422 made due (a fresh one is due for B-425's
  `commands.ex`). Meanwhile, by reading: closed P2-02's two leftovers
  (Filter-preset hiding shares `visible`; Page Down/Home from an unseen
  cursor land on the first/last row, as `j`), and took STATE's P2-05 lead:
  the pane's `:keep_picking_parent/blocker`, `:keep_typing` and
  `:keep_tag_typing` hand the keyboard back 120 ms after a missed press
  without asking whether the search bar took it since. Wrote spex 309
  (three scenarios) and parked the fix. After the quarter: 309 red on the
  old code (focus `:parent_pick`), red again with only the pickers fixed
  (the editor's title took `water`), green with the fix.
- found: B-426 (S3)   fixed: B-426 (`todo_details_pane.ex`)   questions:
  none. Lead left: `:refocus_title` (same shape, needs its flag cleared).
- tests: unit **473/473** (two B-037 flake runs first, all
  `todo_store_test`) · compile 0 boundary, 0 other · spex: upper-b
  **106/106**; 309 red (`-212935.log`, `-212954.log`), then 309 77 107
  115 117 101 105 104 163 172 187 225 257 258 58 83 295 **17/17**
  (`-213029.log`)
- checkpoint: `6fa0cea` (B-426); end in `refs/qa/latest`

## 20261018-214001 — full-run quarter lower-b; B-427 (a refused Save's title hand-back vs the search bar)
- kind: qa
- did: started the fresh full run's **lower-b** quarter in the first two
  minutes (due for B-425's `commands.ex`): **68/68** green
  (`spex-20261018-214015.log`, 10 min). Meanwhile took B-426's leftover
  lead by reading: `:refocus_title` (150 ms after Save is refused on a
  blank title with no field focused, B-116) checked only its flag. Wrote
  spex 310 (two scenarios from a blank title with the search bar holding
  the keys: Save, then 40 ms later the bar or the description) and parked
  the fix. After the quarter: 310 red on the old code at the bar scenario
  (search "", the title took `water`); the description scenario alone was
  **green on the old code**, so the suspected `focus_gained` half was
  dropped and that scenario stays as a guard. Shipped the guard only:
  hand back while the view says `:list`/`:details`, else clear the flag.
- found: B-427 (S3)   fixed: B-427 (`todo_details_pane.ex`)   questions:
  none. Lead left: `{:settle_field_press, …}` (same shape, by reading).
- tests: unit **473/473** (three B-037 flake runs first, 26/21/40, all
  `TodoStoreTest` setup in `clear_todos!`) · compile 0 boundary, 0 other
  · spex: lower-b **68/68**; 310 red (`-215304.log`), desc-only green on
  old code (`-215421.log`), then 310 38 177 309 102 07 **6/6**
  (`-215459.log`)
- checkpoint: `a857f20` (B-427); end `5fe2c34` (`refs/qa/latest`); hand replay on `:77` green

## 20261018-221001 — full-run quarter lower-a; B-428 (a settling field press vs the search bar)
- kind: qa
- did: started the fresh full run's **lower-a** quarter in the first two
  minutes: **75/75** green (`spex-20261018-221014.log`, 18 min). Meanwhile
  took B-427's leftover lead by reading: `{:settle_field_press, …}` (a
  press on "+ add a subtask…" or "↳ make subtask of…" while the blocked-by
  box is up waits 120 ms, B-344/B-346/B-407) granted the field without
  asking whether the search bar took the keys since. Wrote spex 311 (Water
  the plants at 1280×700, `gar` in "+ blocked by…", the subtask field then
  the bar 40 ms later, `water` typed) and parked the fix. After the
  quarter: 311 red on the old code (search "", focus `:subtask`), green
  with the fix: grant only while the view says `:list`, the field's own
  focus or `:blocker_pick`, else clear `settling`.
- found: B-428 (S3)   fixed: B-428 (`todo_details_pane.ex`)   questions:
  none. Lead left: the tools bar's `:refocus_search` (mirror case).
- tests: unit **473/473** (clean first run) · compile 0 boundary, 0 other
  · spex: lower-a **75/75**; 311 red (`-222855.log`), then 311 295 232 234
  309 182 **6/6** (`-222927.log`)
- checkpoint: `56754a9` (B-428); end `a321b12` (`refs/qa/latest`); hand replay on `:77` green

## 20261018-224001 — full-run quarter upper-a; B-429 (the bar's refocus vs a pane field)
- kind: qa
- did: started the fresh full run's **upper-a** quarter in the first two
  minutes: **57/57** green (`spex-20261018-224047.log`, 11.6 min).
  Meanwhile took B-428's mirror lead by reading: a press on a search-bar
  suggestion (or `+ add a filter`) sends `:refocus_search` 80 ms on, and
  it focused the bar without asking whether anything had taken the keys
  since. Wrote spex 312 (Water the plants open, `status:in` in the bar,
  the popup's first row pressed, "+ add a subtask…" 40 ms later, `pears`
  + Enter) and parked the fix. After the quarter: 312 red on the old code
  (search "status:in_progress pears"), green with the fix: refocus only
  while the view says `:list` or `:search`. Also read and found clean: the
  pane's `:open_held` clauses and `:focus_title`/`:focus_editor`.
- found: B-429 (S3)   fixed: B-429 (`tools_bar.ex`)   questions: none.
  Lead left: the New TODO dialog's keep-typing timers (likely safe, modal).
- tests: unit **473/473** (second run; first 18 B-037 flakes) · compile 0
  boundary, 0 other · spex: upper-a **57/57**; 312 red (`-225421.log`),
  then 312 124 224 225 300 302 176 173 28 311 04 **11/11** (`-225455.log`)
- checkpoint: `ff11e65` (B-429); end in `refs/qa/latest`; hand replay on `:77` green

## 20261018-231001 — full-run quarter upper-b; B-430 (spex 312's setup race); the dialog's hand-backs read
- kind: qa
- did: started the fresh full run's last quarter, **upper-b** (109 files),
  in the first two minutes: **109/110** (`spex-20261018-231015.log`,
  17 min). The red one was spex 312 (B-429's, shift 294), red alone too:
  "the TODO did not open". Its setup cast `set_sort(:default)` straight
  after a reset that ends on Title A-Z, and `click_todo!` read Water's row
  from the snapshot before the sort landed (AGENTS.md: never read after a
  cast). Now waits for the sort and settles; 312 1/1, 312+311 2/2, 1/1.
  Meanwhile read the New TODO dialog's `:keep_typing`/`:keep_tag_typing`
  (Next up 2): guarded (a list or field sets `focused_field`; close and
  reopen reset). The Due picker sends no event, but its press lands on the
  panel, so the title takes the keyboard back and keeps it through the
  calendar: by hand, `n` "Duecheck", Due, the 23rd, `Z`, Enter →
  "DuecheckZ" due 2026-10-23, no log errors. Also clean: the list's
  `:edge_pull`, ViewStore `:clear_status`.
- found: B-430 (S4, QA infra)   fixed: B-430 (spex 312 only)   questions: none.
  The full run is complete: 68 + 75 + 57 + 110, all green after B-430.
- tests: unit **473/473** · compile 0 boundary, 0 other · spex: upper-b
  **109/110**, then 312 **1/1**, 312 311 **2/2**, 312 **1/1**
- checkpoint: `3d2bf30` (B-430); end in `refs/qa/latest`

## 20261018-234001 — B-431 (stale "Complete anyway?"), the pane pickers under another client, a live midnight
- kind: qa
- did: P2-04's lead "Complete anyway?" while another client writes: the
  tap waiting on "Old idea", its checkbox pressed, then "Old idea" finished
  elsewhere: the list behind dropped "waiting on 1" but the dialog kept
  "It's blocked by 1 open TODO." (**B-431**, S4, on Q-055's recount; noted
  under Q-055); Complete anyway completed the tap, no errors. Then both
  pane pickers ("+ blocked by…", "↳ make subtask of…") under another
  client's rename (B-390/B-391's shape, never driven in the pane): both
  redraw, and a press on the drawn row stored exactly it. Clean. Then
  P2-07 pass 3 on a **real** local midnight (Sun 18 → Mon 19 AWST): the
  store's `today` flipped 0.38 s after 00:00; the `due:today` search
  swapped Water for Write, the open pane's tile went red "Overdue", the
  open Due calendar stayed open (its green today followed on the next
  pointer move: contrib, noted), a pick after midnight stored 2026-10-25
  with History "2026-10-19 00:00". No log errors.
- found: B-431 (S4, blocked on Q-055)   fixed: none   questions: Q-055 note.
- tests: no app code changed (qa/ files only); unit and compile not rerun
  (baseline 473/473, 0/0 from shift 295).
- checkpoint: end in `refs/qa/latest`

## 20261019-001001 — P2-02's B-425 leftover driven; B-432 (the space hint over a done row)
- kind: qa
- did: P2-02's leftover from B-425, closed by reading in shift
  20261018-211001, now **driven** on `:77`. Water open, Filter → Done (a
  preset writes `status:done`, so the same `visible` check), the pane's
  ×: the short hints; space, `>`, `<`, Enter, `x`, `e` acted on nothing;
  Page Down/Home/End/Page Up landed on the one drawn row. A shut caret
  hiding "Kid row", then ×: short hints, space inert, Page Down/End → the
  last row, Home → the first, `←` → Water. No log errors. Over the done
  row the cursor landed on, the hints said "space done" while space
  reopens it (**B-432**): `status_bar.ex` `space_hint/2` now says "space
  reopen" when the cursor's TODO is done (list and board). The TODO
  menu's row already reads "Complete / reopen".
- found: B-432 (S4)   fixed: B-432 (spex 313)   questions: none.
- tests: unit **473/473** (first run after the spex: 11 B-037 flakes;
  rerun clean) · compile 0 boundary, 0 other · spex: 313 **red** on the
  old code, then 313 308 306 307 201 239 09 **7/7**
- checkpoint: `ed17755` (B-432); end in `refs/qa/latest`

## 20261019-003001 — B-432's lead in the core; P2-05 pass 4, the details pane at scale
- kind: qa
- did: B-432's lead (words that ignore the TODO they name) on the core:
  over a Cancelled TODO the pane's "Complete" and the hint's "space done"
  both complete it (toggle design, consistent); the "space reopen"/"space
  done" hint follows the pane's Reopen and another client's status write;
  `<` on Cancelled sets Done (the board's column order, "Move back a
  column"), `>` there does nothing. The "↳ make subtask of…" picker, a
  Done TODO's "+ add a subtask…" and "New subtask…" file an open TODO
  under a finished parent silently, where the drag warns (Q-040):
  **Q-074**. Then P2-05 pass 4 on the pane: 30 subtasks (pager pages,
  holds through a tick, jumps to a new 31st; Complete all 31 writes in
  ≈0.6 s; Delete → Just this one moved 30 up; a last-page pager clamps
  when another client deletes 10), a 40-line description (wheel scroll,
  a press past line 35 + `Z` + Ctrl+S stored exactly there). Person-paced
  double-clicks (200 ms) on the pane's Complete, a list checkbox, a pane
  subtask checkbox, Create and the delete confirm's Delete: each once.
  The TODO menu's "Complete / reopen" works over the open TODO. P2-06's
  last untried cases (the dialog's `[[` picker): hostile query quoted
  intact in "No TODO matches", a hand-typed `]]` and a newline both shut
  it. No log errors all shift.
- found: B-433 (S4, upstream: the description editor's 16-px line pitch
  vs the viewer's 20)   fixed: none   questions: Q-074.
- tests: no app code changed (qa/ files only); unit and compile not rerun
  (baseline 473/473, 0/0 from shift 297).
- checkpoint: end in `refs/qa/latest`

## 20261019-005001 — P2-01 pass 3: persistence at shutdown and under a busy memex
- kind: qa
- did: a new `qa close` (`qa/lib/xclose.py`) sends the window the
  `WM_DELETE_WINDOW` a window manager's × sends, so the real `on_close:
  :stop_system` path runs on `:77`. A close with typed text in the details
  editor or the New TODO dialog quits at once and the text is gone:
  **B-434** (S3), **Q-075** (recommended: ask only when something is
  unsaved). Clean: writes at a person's pace before × (a checkbox 150 ms
  before at 1009 TODOs; "Complete all" on 40 subtasks 300 ms before, all
  41 stored; Ctrl+S 150 ms before); × over the delete confirm; a killed
  TodoStore/ViewStore (restart with boot defaults). Then a memex another
  program holds (`BEGIN EXCLUSIVE` on the test db): a list checkbox is
  refused cleanly but the status bar drew the raw SQL as a cut-off second
  line: **B-435** (S3) **fixed** (`Memex.TODOs.safely/1` logs it all and
  returns the first line; new spex helper
  `MemexSeeder.hold_write_lock_as_another_client!/0`; spex 314, red then
  green). The editor's Save under the lock closes the editor and loses
  the edit: **B-436** (S2, open, sketch + pitfall in the entry). Creates
  (dialog, "+ add a subtask…") wait the lock out and land.
- found: B-434 (S3, blocked Q-075), B-435 (S3), B-436 (S2)   fixed:
  B-435   questions: Q-075.
- tests: compile 0 boundary, 0 other · unit **473/473** · spex 314 (red on
  the old code), then 314 194 38 182 313 09 **6/6**
- checkpoint: `2d936cb` (B-435); end in `refs/qa/latest`

## 20261019-011001 — full-run quarter lower-b; B-436 (a refused Save loses the edit)
- kind: qa
- did: shift 300 owed the full run: started a fresh one with quarter
  **lower-b** in minute 2: **68/68** (598 s, `spex-20261019-011103.log`).
  Added 313/314 (then 315) to `qa/.runtime/spex-upper-b.txt`; they were in
  no quarter. While it ran, built **B-436** (S2, core) by the entry's
  pitfall: an explicit ack, not "wait for a publish". `TodoStore.update_todo/3`
  answers in the snapshot's new `last_write: {ref, :ok | :error}` (a fresh
  ref every time, so `publish/2`'s dedupe never drops it); the pane keeps
  the editor open with `pending_save` and closes it on its own `:ok`
  (only if the draft hasn't moved on), keeps it on `:error`, and drops the
  ref on leaving the editor. Compiled in a `MIX_BUILD_PATH` copy mid-run;
  spex 315 (Ctrl+S and the Save button under
  `hold_write_lock_as_another_client!/0`) red on the old code after the
  quarter ("editing? false, draft drawn? false"), green on the fix. Hand
  replay on `:77`: editor held with "! Database busy", Ctrl+S after the
  lock stored "Water the plants busy-save" and closed it; no log errors.
- found: none new   fixed: B-436 (`todo_store.ex`, `todo_details_pane.ex`)
  questions: none.
- tests: compile 0 boundary, 0 other · unit **474/474** (new headless
  test: `update_todo/3` landed, unchanged-again, refused) · spex: lower-b
  **68/68**; 315 red (`-012431.log`); 315 314 07 310 **4/4**
  (`-012459.log`); every other spex driving Save (42 files) **47/47**
  (`-012610.log`)
- checkpoint: `2b153d1` (B-436); end in `refs/qa/latest`

## 20261019-014001 — full-run quarter lower-a; B-437 (a repeated refusal hid behind the success line)
- kind: qa
- did: full run's **lower-a** quarter, 69 files (`spex-20261019-014013.log`):
  74 passed, 1 invalid (04's `setup_all` reset timed out on
  `TodoStore.sync`; 04 passed on its rerun, `-015913.log`). While it ran,
  P2-01 pass 3's leftovers under the lock by reading `write/4`: all refuse
  cleanly, but a second refusal in the same words was never published.
- found: B-437 (S3)   fixed: B-437 (`todo_store.ex` `write/4`: a refusal
  is published against a cleared `last_error`, so it is always news)
- tests: unit 474/474 (454 straight after spex, B-037; rerun clean) ·
  compile: 0 boundary, 0 other · spex: 316 red then green; 316 314 315
  179 **4/4**, 194 38 310 182 **4/4**; lower-a 74 + 1 invalid (04 green on rerun)
- checkpoint: `a381f00` (fix), `742cb52` (end of shift)

## 20261019-021001 — full-run quarter upper-a; B-438 (a refused date pick stayed on the picker)
- kind: qa
- did: full run's **upper-a** quarter, 56 files (`spex-20261019-021013.log`):
  **57/57**. While it ran, P2-01 pass 3's last leftovers under the lock by
  reading the pane: the Priority/Status dropdowns are drawn from the
  snapshot (clean), but the contrib DatePicker keeps a picked day the
  memex refused. Red in a new spex, fixed, replayed by hand. An editor
  Save under a 1.2-s lock waits it out and closes ~0.8 s late (clean).
  Then split upper-b into b1 (32) and b2 (83) and started **upper-b1**.
- found: B-438 (S3)   fixed: B-438 (`todo_details_pane.ex`: a fresh
  refusal hands both pickers the stored date with `update_child/3`;
  `picker_data/2` shared with the render)
- tests: unit 474/474 (435 straight after the spex, B-037; rerun clean) ·
  compile: 0 boundary, 0 other · spex: 317 red (`-022409.log`), then 317
  85 314 23 08 **5/5**; upper-a **57/57**; upper-b split: b1 **32/32**,
  b2a **18/18**, b2c 23 passed of 25 files (4-min cap; 2 unconfirmed);
  40 files left (`spex-upper-b2-rest.txt`)
- checkpoint: `0c4d355` (fix); end in `refs/qa/latest`

## 20261019-025001 — full run finished (green); scale 0; B-439, B-440 (empty-result messages)
- kind: qa
- did: finished the full run started in shift 300: upper-b's last 40
  files plus b2c's 25 again as one run (`spex-20261019-025040.log`):
  **65/65**. Full run: lower-b 68/68, lower-a 74+1 invalid (04 green on
  rerun), upper-a 57/57, upper-b 115/115. Then P2-05 at scale **0**: the
  9 fixture TODOs deleted by keyboard, `qa restart` on the empty memex,
  the first TODO made by mouse with a brand-new tag, its pane's two
  pickers, then sorts and presets on the empty store: all clean except
  B-439 and B-440.
- found: B-439 (S4), B-440 (S4)   fixed: both. B-440: `todo_list_pane.ex`
  `empty_text/2` puts "No TODOs yet" before a search's "No TODOs match".
  B-439: (`new_todo_dialog.ex`
  `similar_column/3`: an unmatched parent query draws `No TODO matches
  "…"` level with the field, as the pane's picker does)
- tests: unit 474/474 · compile: 0 boundary, 0 other · spex: 318 red
  (`-030455.log`) then 318 103 **2/2**, 61 152 268 **3/3**; 319 red
  (`-031243.log`) then 319 04 128 270 53 **5/5**; full run's
  last 65 **65/65**
- checkpoint: `8856739` (B-439), `2ec46d9` (B-440); end in `refs/qa/latest`

## 20261019-032001 — scale 1 (`[[` picker clean); P2-06 pass 3: pasted tabs; B-441, B-442
- kind: qa
- did: P2-05's last core leftover at scale 1 (fixture cut to one TODO by
  keyboard): the editor's `[[` picker never offers the TODO itself, Enter
  and Esc right, brackets saved literally. Its one subtask, then Delete →
  Just this one: B-441. Then P2-06 pass 3 on the pane's fields: two-line
  pastes into the foot pickers are clean; a pasted tab was stored raw in
  the editor's title, description and "+ add a subtask…": B-442.
- found: B-441 (S4), B-442 (S3)   fixed: both. B-441: `confirm_delete.ex`
  says "its subtask moved up a level" for one. B-442:
  `todo_details_pane.ex` `untabbed/3` (title, Tags, subtask field) and
  `untabbed_description/2` (caret put back), as the dialog's B-148.
- tests: unit 474/474 (52 once straight after the spex, B-037; rerun
  clean) · compile: 0 boundary, 0 other · spex: 66 red (`-032347.log`)
  then 66 211 222 191 **4/4**; 56 red three times (title `-032845.log`,
  description, subtask field), then 56 07 73 **3/3**, 39 **1/1**, 56
  **1/1**, 107 156 171 07 39 73 **6/6**, 56 220 **2/2**, 155 160 **2/2**
- checkpoint: `3a68426` (B-441), `d98794d` `6244388` `d3ba6f4` (B-442);
  end in `refs/qa/latest`

## 20261019-034001 — P2-06 pass 3 leftover: pasted control characters; B-443, B-444
- kind: qa
- did: pasted ESC, BEL, BS, DEL, SOH, VT, FF, `\r`, `\r\n` into every core
  text field. The New TODO title stored the controls raw and drew boxes;
  a `\r\n` or lone `\r` in a description drew its lines over each other
  and was stored (B-443). The pane's foot pickers and the search bar kept
  an ESC, so the query matched nothing (B-443 for the pickers, B-444 for
  the bar). Learned: never pipe `qa clip-set` (xclip's forked owner holds
  the pipe; the call hangs).
- found: B-443 (S3), B-444 (S4)   fixed: both. B-443: `Validate.printable/1`
  (any line break is `\n`, other C0/C1 controls and DEL go) in the
  dialog's `untabbed/3`, the pane's new `cleaner/3` (+ `cleaned_caret/4`,
  caret kept after a paste) and its foot pickers' `one_line/3`. B-444:
  `tools_bar.ex` cleans and puts back through `put_search/3`.
- tests: unit 475/475 (423 once straight after the spex, B-037; rerun
  clean) · compile: 0 boundary, 0 other · spex: 56 red (`-034532.log`),
  then 56 05 07 39 73 107 155 160 220 **9/9**; 56 red on the picker
  (`-035254.log`), then 56 104 153 154 182 232 **6/6**; 56 red on the bar
  (`-040227.log`), then 56 04 112 128 133 **5/5**
- checkpoint: `422246f` (B-443), `42808cf` (B-444); end in `refs/qa/latest`

## 20261019-041001 — P2-06 pass 3's last bits: NUL, invalid UTF-8, held Tab; B-445, B-446
- kind: qa
- did: a pasted NUL is dropped (B-443's cleaner). A paste that isn't
  UTF-8 crashed contrib's TextField (`Folding.indent/1`): the New TODO
  title stayed dead until a restart, even after Cancel (B-445). A title
  stored as invalid UTF-8 by a raw sqlite write crash-looped the list pane
  (`TodoCard.shorten/3` → `FontMetrics`) and closed the window; Memelex
  itself refuses such a write (B-446). A held Tab in the editor's title
  acts as one Tab. Esc on a dirty editor cancels it: by design ("esc
  cancels"), not filed.
- found: B-445 (S1), B-446 (S1)   fixed: both. B-445: `lib/gui/clipboard.ex`
  (`TodoMe.GUI.Clipboard`, contrib's System adapter with the paste made
  valid UTF-8, stray bytes read as Latin-1) set in `config/config.exs`;
  upstream patch for contrib's `paste/0` in the entry. B-446:
  `Validate.valid_utf8/1` (`lib/core/validate.ex`) applied to title, data,
  tags and history logs in `Memex.TODOs.fetch_all/0` and `get/1`.
- tests: unit 479/479 (28 once straight after the spex, B-037; rerun
  clean) · compile: 0 boundary, 0 other · spex: 320 red (`-041421.log`),
  then 320 56 74 160 161 155 **6/6**, 104 154 132 73 254 **5/5**; 321 red
  (`-042801.log`), then 321 320 **2/2**, 01 06 09 70 179 289 **6/6**
- checkpoint: `82f181b` (B-445), `7653ae6` (end, B-446); in `refs/qa/latest`

## 20261019-044001 — full run lower-b; P2-01 pass 3 done; P2-08 pass 3 read of 298-321: B-447
- kind: qa
- did: started the due full spex run with quarter **lower-b** in minute 1
  (318-321 were in no quarter: added to `qa/.runtime/spex-lower-b.txt`):
  **72/72** (`spex-20261019-044038.log`). Then P2-01 pass 3's last
  leftovers by mouse under `busy_lock.py 9`: a refused Clear on a dated
  TODO and a refused Planned pick both put their button back on what is
  stored, nothing written, no log errors (clean). While lower-b ran, one
  reviewer read spex 298-321 for honesty: 19 honest, five weak (**B-447**):
  317's "Due date" was the parked dialog's placeholder, 312 never checked
  its suggestion press, 319 looked once, 316 timed from first sight, 309
  trusted a stale `:blocker_pick_0`. All five tightened; 317's count and
  312's pick confirmed by hand first. Then quarter **lower-a** at 04:59.
- found: B-447 (S4)   fixed: B-447 (spex 309 312 316 317 319 only)
- tests: unit 479/479 · compile: 0 boundary, 0 other · spex: lower-b
  **72/72**; 317 312 **2/2**, 319 **1/1**, 316 317 **2/2**, 309 **1/1**;
  lower-a **75/75** (`spex-20261019-045851.log`, 18.5 min)
- checkpoint: `5d3a663` (B-447); end in `refs/qa/latest`

## 20261019-052001 — full run upper-a; B-448 (a cleaned paste keeps its caret)
- kind: qa
- did: started the full run's quarter **upper-a** in minute 1: **57/57**
  (`spex-20261019-052015.log`). While it held `:77`, read the B-442..B-446
  cleaners: every one-line field (New TODO title, tags, parent; editor
  title, tags; subtask field; both foot pickers; the search bar) wrote a
  cleaned paste (two lines, a tab, a control character) back with
  `FieldText.put/3`, caret at the **end**, so after a paste into the
  middle of a title the next letter landed after it (**B-448**, S3; B-442
  had noted it in passing, unfiled). Fix: `FieldText.put_cleaned/4` (the
  pane's description caret logic moved there and shared); spex 322
  (three scenarios) red on the old code for each part, then green.
- found: B-448 (S3)   fixed: B-448
- tests: unit 479/479 (30 failed once right after the spex, B-037; rerun
  clean) · compile: 0 boundary, 0 other · spex: upper-a **57/57**; 322 red
  (`-053203.log`), 322 56 07 05 **4/4**; 39 73 107 132 155 160 220 257 254
  320 **10/10**; 322 red again on the search scenario (`-053725.log`), then
  322 56 04 28 128 320 **6/6**; by hand on `:77`: dialog title, subtask
  field, dialog description, search bar all keep the caret, no log errors
- checkpoint: `9a826bf` (B-448, end); in `refs/qa/latest`

## 20261019-055001 — full run upper-b; B-449 (zero-width characters)
- kind: qa
- did: started the full run's last quarter **upper-b** in minute 1:
  **116/116** (`spex-20261019-055016.log`), which completes the full run
  begun in shift 307: **320/320** (lower-b 72, lower-a 75, upper-a 57,
  upper-b 116). While it held `:77`, followed STATE's lead on U+200B by
  reading and probing the core in a `MIX_BUILD_PATH` copy: a zero-width
  space inside a stored word hid the TODO from search, and a pasted one
  (or a BOM, a word joiner) was stored and drawn as a box (**B-449**, S4).
  Fix: `Validate.printable/1` drops U+200B/U+2060/U+FEFF on every paste
  route; `QueryLang` free text compares through `searchable/1` (no
  `\p{Cf}`, downcased). The joiners, direction marks and soft hyphen,
  which carry meaning, went to **Q-076**.
- found: B-449 (S4)   fixed: B-449   asked: Q-076
- tests: unit 481/481 (30 failed once right after the spex, B-037; rerun
  clean) · compile: 0 boundary, 0 other · spex: upper-b **116/116**; 323
  red (`-061016.log`, title stored with U+200B/U+FEFF), then 323 56 322 04
  **4/4** (`-061158.log`); by hand on `:77`: a pasted `Buy
  fire​wood﻿` draws and stores `Buy firewood`, no log errors
- checkpoint: `4d42e29` (B-449); `refs/qa/latest`

## 20261019-062001 — C-02 pass 3: the details editor's description
- kind: qa
- did: no INBOX item and no new `ANSWER:`, so STATE's core lead: C-02 on
  the editor's description, by hand on `:77`. A 400-character paste (one
  300-letter word) wraps; Ctrl+Z undoes it in one step; a paste the pane
  cleans (tab, U+200B) undoes in one step and Ctrl+Shift+Z restores the
  clean text, which Save stores. Clicks on wrapped lines and Up/Down by
  drawn line are right. Found: Home/End act on the whole paragraph
  (**B-452**, upstream); a 60-line paste leaves the caret's line clipped
  by the border (**B-451**, upstream, patch in the entry); Ctrl+A,
  Backspace, Save (and every TODO made with no description) drew a blank
  box, not "(no description)" (**B-450**, fixed in
  `description_runs/2`). Rechecked: the dialog's Ctrl+Z is still dead
  (B-160's upstream half); Ctrl+Backspace is word-wise now, Ctrl+arrows
  still per character (note on B-036).
- found: B-450 (S4), B-451 (S4), B-452 (S4)   fixed: B-450
- tests: unit 481/481 (8 failed once right after the spex, B-037; rerun
  clean) · compile: 0 boundary, 0 other · spex: 324 red
  (`spex-20261019-062542.log`, `stored: ""`), then 324 06 07 73 107
  **5/5** (`-062630.log`); by hand on `:77`: a bare TODO's pane says
  "(no description)", `e` opens an empty field, no log errors
- checkpoint: `4b0467a` (B-450); end `f306f07` (`refs/qa/latest`)

## 20261019-064001 — C-02 pass 3 leftovers: the editor's description
- kind: qa
- did: no INBOX item, no new `ANSWER:`, no approved feature left, so
  STATE's core lead: C-02's leftovers on the editor's description, by
  hand on `:77`. Shift+Down across hard lines and across wrapped lines
  selects the right span; a paste (or typing) over it replaces it and
  Ctrl+Z restores it; Shift+Up + Ctrl+X over wrapped lines copies and
  stores exactly. `[[` right after a paste, and a pasted `[[cob`, open
  the picker. Ctrl+Z after a pick **by mouse** went to `[[co`, losing
  the `b` (**B-453**, S4, fixed): contrib's text put pushes no undo, so
  the press route now inserts the link after the query first
  (`undo_step_before_pick/3`), pushing the typed state; the Enter route
  was already right and is untouched. The dialog's picker has the same
  shape, unseen while its Ctrl+Z is dead (note on B-160, with a caution
  that its proposed "put clears history" would undo B-443/B-448/B-453).
  Shift+Up on the first line / Shift+Down on the last select nothing
  (**B-454**, S4, upstream).
- found: B-453 (S4), B-454 (S4)   fixed: B-453
- tests: unit 481/481 · compile: 0 boundary, 0 other · spex: 325 red
  (`spex-20261019-064359.log`, `stored "… see [[cobal"`), then 325 107
  **2/2** (`-064508.log`), 117 156 170 171 228 278 **6/6**
  (`-064603.log`); by hand on `:77`: a mouse pick undoes to `[[cob`
  (picker reopens), Ctrl+Shift+Z relinks, Enter-pick + Ctrl+Z gives
  `[[cob` with no newline; no log errors
- checkpoint: `9591391` (B-453); end `0923317` (`refs/qa/latest`)

## 20261019-070001 — C-02 leftovers: the editor's description, links and indents
- kind: qa
- did: a feature turn, but no `ANSWER:` and no approved feature left, so
  STATE's core lead: C-02's leftovers on the editor's description, by
  hand on `:77`. A `[[cob` pick typed at the description's start left a
  paragraph beginning with a space; once it wrapped, the drawn row lost
  the space, the caret was drawn 2 columns right of where X landed, and
  a press before the drawn "X" put Q inside the link's uuid. An indented
  paragraph of numbered words: a press at row 2's start typed `wZ20`.
  The dialog's description drops the indent too (**B-455**, S3,
  upstream: contrib `Wrapping.word/3` swallows leading spaces while the
  caret, selection and press mapping count from 0; patch
  `qa/patches/b455_wrap_indent.patch`; spex 326 parked in `qa/patches/`).
  The viewer keeps the indent (its own wrap). Also clean: a selection
  over a link's own text typed over with `[[wat` and a mouse pick, Ctrl+Z
  back to `[[wat` whole, then step by step to the restored link; Shift+Down
  from mid row 1 through a link + Ctrl+X cut exactly the drawn span.
- found: B-455 (S3)   fixed: none (upstream)
- checkpoint: `7e80ad1` (`refs/qa/latest`)
- tests: no app code changed. Spex 326 red on `dae0a04`
  (`spex-20261019-070735.log`, stored `"… w19 wZ20 w21 …"`); on a
  `/tmp/s312/tree` copy with the patch in its `deps/`: 326 325 **2/2**
  (`/tmp/todome_spex_20261019_070815.log`), 05 07 117 156 170 171 228 278
  324 **9/9** (`/tmp/todome_spex_20261019_070854.log`); no log errors

## 20261019-072001 — fresh-eyes walk of the core loop; the editor's description label
- kind: qa
- did: QA turn (the last entry was qa, but no `ANSWER:` and no approved
  feature). Bookkeeping first: B-455 (shift 312) is B-338's root cause
  found again; both entries now say to apply B-455's patch only. Then a
  mouse-first walk of the core loop at 1680: New TODO by the button with
  tags `Home`, `home`, `a,b`, `#urgent` (kept as typed, Q-004), `/`
  `tag:` listing all four, a mouse pick of `tag:home`, the row opened,
  Edit, a chip's ×, Save ("no longer visible", History "Tags: -home"),
  Due date (soonest), checkbox ticks with a person's double-click on a
  slid-up row (B-232's guard holds). The editor labels its title
  ("Editing") and Tags but not the description: an empty TODO's Edit
  showed a large unnamed box (**B-456**, S4, fixed: a muted
  "Description" label in the gap under the title, `todo_details_pane.ex`
  `editor/2`). Typing `tag:` letter by letter moves the highlight off a
  TODO the narrower `ta` hid, and it never comes back (**Q-077**).
  Then the TODO menu with a TODO open: after a resize (800×500 → 1680)
  Open/Edit/Complete/Delete were greyed and a press on Edit TODO did
  nothing (**B-457**, S3, fixed: the tools bar handed its IconMenu the
  rows as first built, with no cursor, and a resize re-initialised it
  from them; `resync_menus/1` re-sends the live rows after any push that
  changes the menubar's frame or theme).
- found: B-456 (S4), B-457 (S3)   fixed: B-456, B-457   asked: Q-077
- tests: unit 481/481 · compile: 0 boundary, 0 other · spex: 327 red
  (`spex-20261019-072520.log`, "the viewer drew 2 … the editor 1"),
  then 06 07 40 41 111 107 green beside it (`-072601.log`; 327's own
  step returned `:ok`, fixed), 327 **1/1** (`-072749.log`); by hand on
  `:77`: label centred in the gap at 1680 and 800×500, a press on it
  mid-edit keeps the description typing; no log errors. B-457: 328 red
  (`spex-20261019-073447.log`, "Edit TODO did nothing after the
  resize"), 82 32 207 208 123 12 130 299 300 303 88 green
  (`-073602.log`), 328 **1/1** (`-074109.log`); unit 481/481 again; by
  hand the four rows live after the resize and Edit TODO edits
- checkpoint: `37441f8` (B-456), `d36cc03` (B-457); end `220cacc` (`refs/qa/latest`)
- owed: the full spex run (shift-count 314; tools_bar.ex is shared)
