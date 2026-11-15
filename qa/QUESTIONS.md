# Questions for the user

These are decisions the loop must not make alone: product behaviour,
dependency bumps, sibling repos, anything outward-facing. Each one includes
a recommendation.

**To answer:** add a line starting with `ANSWER:` under the question. The
next shift acts on it, then moves the question to *Resolved*.

## Open

### Q-001 — How should TodoMe get a Wayland-aware clipboard? (blocks B-001)
Paste fails on your desktop because the pinned `scenic_widget_contrib`
(`af27f6f`) only knows `xclip`. Your sibling checkout already fixes this in
commit `20f106e` (branch `fix/direct-mode-command-codepoints`), but that
commit is not pushed. Options:

1. **(Recommended)** Push `20f106e`, which is also behind its upstream by 4,
   so it needs a rebase first, and bump TodoMe's pin to it. That fixes it
   where quillex and TodoMe share it, and the loop then verifies it across
   every text field. It needs you, because the push is outward-facing.
2. The loop adds a small app-side adapter (`config :scenic_widget_contrib,
   clipboard_adapter: TodoMe.GUI.Clipboard`) that mirrors the sibling's
   wl-paste → xclip → xsel preference. It's quick and self-contained, but it
   duplicates code that will land in contrib.
3. Run TodoMe with `TODOME_LOCAL_DEPS=1`, which builds against the sibling
   checkouts. That is a workaround, not a fix.

ANSWER: (2026-10-13, interactive) Correction first: nothing needed pushing
for the clipboard. Contrib `main` (6376c0b, "Bring main up to what quillex
runs on") already has wl-paste and the TextField chord fix; local `20f106e`
is an unpushed duplicate of the pushed `e9a2468`. The user chose: **pin
contrib to a pushed revision, no local deps.** The interactive session
pushed branch `fix/date-picker-esc` = main + the Q-002 DatePicker fix, so
pin to it:

    ref: "e4534eeb5de8323d8ad3cf195c5dc88b2ca2f8b1"

**The bump (one dedicated unit of work; Q-001 and Q-002 together):**
- Change the `scenic_widget_contrib` ref in `mix.exs`, then
  `MIX_ENV=test mix deps.get`. Fetching updates `deps/` and `mix.lock`;
  that's allowed here and isn't the hand-editing rule 6 forbids.
- `deps/` is shared with the user's running dev app. It's unaffected until
  the user restarts, and then it compiles whatever is in `deps/`. So finish
  the bump green within one shift. If it can't be made green, revert
  `mix.exs` and `mix.lock` and re-run `MIX_ENV=test mix deps.get` back to
  `af27f6f` before you leave, and write up what broke.
- It's a big jump (af27f6f, 16 Aug → main, 28 Sep: ~90 commits, ~10k lines,
  including TextField, IconMenu, Scrollable and SearchBar). Run `qa compile`
  and `qa test`, then a full `qa spex`. Fix TodoMe-side fallout. Anything
  that needs a contrib change goes into a bug entry as a proposed patch, and
  the user or an interactive session pushes it to the same branch.
- **B-001:** on `:77`, check paste (ctrl+v) and copy in every text field,
  with real keys. The code that picks wl-paste when `WAYLAND_DISPLAY` is set
  can only be read or unit-tested; never touch the real session (rule 4).
  Mark B-001 "fixed, pending the user's confirmation on the desktop".

**Added shift 20261013-105001: the same bump also fixes B-021 (S2).** Every
single-line field (New TODO title and tags, search, the details title editor,
subtasks) garbles or blanks text wider than the field, because the pinned
contrib word-wraps one-line fields. Your commit `19a8ca1` ("a one-line field
never wraps") fixes it and is already in `20f106e`; there is no app-side fix
on the pinned rev (see B-021). This makes option 1 fix two S2s at once.

**Shift 20261013-164001 (not the user's text):** bump tried, not green,
reverted to af27f6f as instructed. Compile and unit tests were green, but
the full spex run was 38/48: the new TextField keeps a stale `:codepoint`
capture when it is re-inited or loses focus, so typing into the search bar
and the dialog lost characters. Half of that was the app's fault and is
fixed (stable TextField params, B-069), which brought the bumped tree to 7
of those 10 green. The rest, and a contrib patch proposal, are in B-069.
The next shift retries the bump from there.

→ done, shift 20261013-171001: contrib pinned to `e4534ee` (`override: true`, since calendex pins af27f6f). Full spex 50/50, unit 190/190. B-069 fixed app-side (the capture follows a click's focus; `tab_pressed/3`); B-021 fixed; B-001 fixed on `:77` (paste in the dialog, search and details editor), **please confirm paste on the Wayland desktop**. Your running dev app compiles the new contrib from `deps/` on its next restart.

### Q-002 — Date pickers: patch contrib's DatePicker for Esc, or own the widget? (B-014)
Esc with a date picker open closes the details pane, or the New TODO dialog
with its draft (U-003). The contrib `DatePicker` never captures input and
never tells its parent it opened, so the app can't stand Esc down. B-014 has
a ready ~15-line contrib patch (capture `[:cursor_button, :cursor_pos, :key]`
while open; Esc closes only the calendar; other keys close it and are
re-sent).
1. **(Recommended)** Apply B-014's patch in your `scenic-widget-contrib`
   checkout and bump TodoMe's pin (same route as Q-001; it could ride the
   same bump). The loop then adds the spex.
2. The loop writes a TodoMe-owned date picker beside `GUI.Widgets.Dropdown`.
   Self-contained, but it duplicates a contrib widget.

ANSWER: (2026-10-13, interactive) Fix it in contrib. Done: commit `e4534ee` on
branch `fix/date-picker-esc` (pushed). While open, the calendar captures
`:cursor_button`, `:cursor_pos` and `:key`. Esc closes only the calendar;
other keys close it and are re-sent; every close releases the capture. It
also fixes two month bugs found while reading the code:
- A selected date became the displayed month as-is, so a TODO due 20 Oct
  showed a grid starting Sun 18 Oct, with 1-17 Oct missing.
- `<` from 1 March skipped February.
Arrives with the Q-001 pin bump. Then:
- Add spex for B-014: Esc on an open picker in the dialog (the dialog and
  draft survive) and in the details pane (the pane stays).
- Add a check for a TODO that has a due date: its picker shows the whole
  month.
- B-045: re-test the click-through with the app-side guard removed. If the
  capture alone holds, drop the guard; otherwise keep it and say why.

**Now more urgent (shift 20261013-130001): B-045, S1.** Because the picker
doesn't capture clicks, a day clicked in the details pane's calendar also
clicks the subtask row under it: the pane jumps to the subtask and the date
is written to the subtask instead. It happens in any window under ≈950px
tall. B-014's patch (capture `:cursor_button` while open) fixes this too.

→ done, shift 20261013-171001: arrived with the bump. Spex 55 (Esc on an open picker in the dialog and the details pane; the whole month for a TODO with a due date) is green. B-014 fixed. Still to do: re-test B-045 with the app-side guard removed.
→ done, shift 20261013-180001: the B-045 guard is gone; the picker's capture alone holds (spex 46 now drives a day over a subtask row and over its checkbox).

### Q-003 — Tags can't be changed after a TODO is created. Add the dialog's tag field to the details editor?
U-004 asks that "all the TODO editing stuff" works, and C-05's tags checklist
assumes the details editor edits tags. It doesn't: the details pane only draws
them (`todo_details_pane.ex:550`, `TagsRow.draw`), and `PRODUCT_REQUIREMENTS.md`
PR-EDIT-06 ("Tags can be added, removed and replaced from the UI") is marked
**Absent**. So a mistyped tag can only be fixed by deleting and recreating the
TODO.
1. **(Recommended)** Give the details editor the New TODO dialog's tag field
   and chip row (type to narrow the vocabulary, Enter adds, × removes), saved
   through a `TodoStore` action over memelex's `replace_tags`. The dialog's tag
   code would move into a shared component used by both. It's a feature, so
   it's yours to approve. It is also more than the loop's ~6-file limit, so it
   would take a dedicated shift or two.
2. Leave tags create-only for now, and mark C-05's tags checks "n/a until
   PR-EDIT-06".

ANSWER: (2026-10-13, interactive) Option 1, approved. Give the details editor
the dialog's tag field and chip row through one shared component. The user
says the dialog's tag search already works well, so the shared component must
keep that behaviour exactly (spex first). Take dedicated shifts for it; the
~6-file limit doesn't apply to this feature. Tag spelling stays as typed (Q-004).
→ B-068, shift 20261013-161001: filed with a plan (spex 27 is the guard); work starts next shift.
→ B-068, shift 20261013-183001: done. The dialog's chips and label band are one shared module (`Widgets.TagEditor`, spex 27 unchanged and green); the details editor has a Tags row under the description that saves with Save/Ctrl+S (spex 58). Please try it on the desktop. Wheel-scrolling the editor's band is still to do (B-074).

### Q-004 — Tag spelling: should "Home"/"home" be one tag, and should a comma split tags?
In the New TODO dialog, adding `Home` then `home` keeps both, and typing
`a, b` + Enter makes one tag named "a, b" (shift 20261013-101001, B-019's
repro). Leading and trailing spaces are trimmed; `#hash` is kept as typed.
1. **(Recommended)** Treat tags case-insensitively for duplicates (keep the
   first spelling, and offer it from the vocabulary when a case variant is
   typed), and split on commas so `a, b` adds two chips. That is the common
   convention, and it stops the vocabulary filling with near-duplicates.
2. Keep tags exactly as typed (case-sensitive, commas allowed). Then the loop
   only checks that search's `tag:` facet agrees with that choice.

ANSWER: (2026-10-13, interactive) Option 2. Keep tags exactly as typed:
case-sensitive, commas allowed, no merging of case variants. Just check that
search's `tag:` facet agrees with that, and close B-019's spelling part as
by design.
→ done, shift 20261013-161001: `tag:` is exact and case-sensitive, so it agrees; B-019's spelling note closed as by design. A tag with a space couldn't be searched at all (B-066, fixed: `tag:"deep work"`).

### Q-005 — A new TODO the filter hides: show it, switch the filter, or just say so? (B-023)
With the default filter (Top priority) and the dialog's default priority
(none), a quickly captured TODO disappears the moment it's created; the only
sign it worked is "Created …" and the counter going up. USER_STORIES S2 says
it should appear where the sort puts it, and also that the filter must stay
where you left it. Those two conflict when the filter excludes it. Options:
1. **(Recommended)** Keep the filter, and say so: "Created "Call mum": hidden
   by the Top priority filter". This needs the store to publish the new
   TODO's uuid (for example `last_created` in the snapshot), so the dialog's
   parent can word the message once the create has landed. It's small, it
   changes no behaviour, and the user learns where it went.
2. Keep a just-created TODO visible (pinned to its sorted place) until the
   filter or search next changes. That is friendlier, but it bends the
   filter's meaning, and the store would need a "pinned" set.
3. Switch the filter to "All" when the new TODO would be hidden. That's simple
   but it loses your place, which S2 forbids.

ANSWER: (2026-10-13, interactive) Option 1. Keep the filter and say so in the
status line ("Created "Call mum": hidden by the Top priority filter").
→ B-023, shift 20261013-161001: unblocked, plan written into the entry; not started.
→ B-023, shift 20261013-190001: fixed as answered. The status line now says `Created "Call mum": hidden by the Top priority filter` (or `: hidden by the search`), worded once the TODO has landed. Spex 59. Please confirm on the desktop.

### Q-006 — Should a click outside the New TODO dialog be able to lose the draft? (B-026)
Today one click on the dimmed area outside the panel cancels the dialog and
discards whatever was typed (as Esc does). Options:
1. **(Recommended)** Keep the closing behaviour but keep the draft: a dialog
   closed by Esc, a click outside or Cancel parks its draft, and the next `n`
   or New TODO restores it (Create clears it). Nothing typed is ever lost,
   and dismissing stays one gesture. The draft stays component-local
   (AGENTS.md), so it only has to outlive the dialog's own close, not a
   restart. Needs a "clear" affordance in the dialog: Cancel could clear while
   Esc and click-outside park.
2. A click outside does nothing while the draft has any text (Esc and Cancel
   still close). That's simplest, but a click outside that does nothing can
   feel stuck.
3. Keep it as it is (a click outside = Cancel), and record it in DEVIATIONS.md.

ANSWER: (2026-10-13, interactive) Option 1. Esc and a click outside close the
dialog but park the draft, and the next `n` or New TODO restores it. Cancel
and Create clear it.
→ B-026, shift 20261013-161001: fixed. Esc and a click outside park the draft (title, description, tags, the half-typed tag); `n` or New TODO restores it; Cancel and Create clear it. Spex 54. Please confirm on the desktop.

### Q-007 — Which keys should open the details pane's Status and Priority lists? (B-028)
In the New TODO dialog, Tab now reaches Priority and Status (B-024). The
details pane has no such route: its keys go through the global keymap, and
Priority can't be changed from the keyboard at all once a TODO exists.
Options:
1. **(Recommended)** Two details-scope commands, `p` opens Priority and `s`
   opens Status, with the open list taking Up/Down/Enter/Space/Esc exactly as
   in the dialog. They show in the help overlay and the status-bar hints,
   and `typing?` already keeps them out of text fields.
2. Tab cycles through the pane's controls (Status, Priority, Due, subtask
   field, buttons) like a form. More general, but Tab today switches the
   view, so it would need its own exception while details is open.
3. Leave the lists mouse-only and add `[`/`]` (or `+`/`-`) on the list to
   step priority, like `<`/`>` for status.

ANSWER: (2026-10-13, interactive) "This is really not a high priority...". Do
none of these for now. Leave the details lists mouse-only, mark B-028 as
deferred (S4), and don't spend shifts on it until the core charters are done.
→ done, shift 20261013-161001: B-028 is S4 / deferred.

### Q-008 — What should reopening a completed TODO restore? (B-029)
Space (and the checkbox, and Complete) on a done TODO sets it to Untriaged,
so completing "In progress" by mistake and pressing Space again loses "In
progress". Options:
1. **(Recommended)** `TodoStore` remembers, for the session only, the status
   each TODO had when it was completed, and reopen restores it (falling back
   to Untriaged). No data-format change; an accidental Space is undone by
   Space. After a restart, reopen gives Untriaged as today.
2. Store the previous status in the record (e.g. a `reopen_status` meta
   field) so it survives restarts. That is a memex data-format change.
3. Keep it, and record in DEVIATIONS.md that reopen means Untriaged.
Separately: should Space on a **cancelled** TODO do nothing (or reopen it)
rather than mark it done? Recommended: Space on Cancelled reopens it to
Untriaged, the same as on Done, since both are "closed".

ANSWER: (2026-10-13, interactive) Option 3. Keep it: reopen means Untriaged.
Record that in DEVIATIONS.md and close B-029 as by design. The Cancelled
sub-question wasn't answered, so leave Space on Cancelled as it is.
→ done, shift 20261013-161001: DEVIATIONS.md entry added; B-029 closed as wontfix (by design).

### Q-009 — What is the narrowest window TodoMe must fit? (B-043)
The toolbar and menubar are laid out at fixed widths and need ≈1230px, so
at 800 wide New TODO and all four menus are outside the window. Options:
1. **(Recommended, now)** The search field shrinks to absorb the
   difference. That fits down to ≈950px with no design change.
2. **(Recommended too, if 800×500 is meant to work)** Also move the four
   menubar icons up into the title row beside "My TODOs", which is empty.
   That fits 800px; it changes where the menus live, so it's your call.
3. Declare a minimum window size and enforce it.

ANSWER: (2026-10-13, interactive) Option 1. The search field shrinks so the
toolbar fits down to about 950px. Don't move the menus. Resize stays a
peripheral charter (U-004), so this is low priority.

→ Applied shift 20261015-124001 as B-043 (spex 123). The search alone
could reach only ≈1090 px (the controls after it need 948), so to meet
your 950 the Filter and Sort boxes squeeze too (220 → 160, labels cut
with "…", their lists still full width) after the search (260 → 110).
Fits to ≈960 px; the menus didn't move.

### Q-010 — When a date is cleared or changed, should its ISO date tag go too? (B-047)
Setting a Due/Planned date writes `meta` *and* tags the TODO with the ISO
day (the loose date coupling, `lib/memex/todos.ex:121-126`). Clear and
change only touch `meta`, so old days pile up as chips (three after
setting, clearing and changing one Planned date) and,
for the calendar's ISO-tag catch-all, the TODO stays on that day.
1. **(Recommended)** On clear or change, untag the *old* ISO day only if no
   other date on the TODO still uses it (Due and Planned on the same day),
   via the memex's canonical untag modification. A tag the user added by
   hand on the same day is indistinguishable and would go too; that seems
   the lesser surprise.
2. Leave tags alone (dates and tags stay independent), but don't show a
   date-shaped tag chip that duplicates no date. The calendar would still
   date the TODO.
3. Leave it as it is.

ANSWER: (2026-10-13, interactive) Option 1. On clear or change, untag the old
ISO day unless another date on the TODO still uses it, through the memex's
canonical untag.

→ B-047, shift 20261013-180001: fixed. A Due/Planned change or Clear in the details pane untags the old ISO day through memelex's `remove_tags`, unless the other date is on the same day. Spex 57 drives it by mouse. TODOs already carrying stale day tags keep them (no migration); a tag you add by hand on that day goes when the date moves, as the question said.

### Q-011 — Should TodoMe write history entries for its own edits? (B-048)
The details pane has a History timeline, but nothing TodoMe does ever
writes to it, so for every TODO made or edited in TodoMe it says "nothing
recorded yet". Verified (shift 20261013-135001, memelex source, read-only):
`TidBit.modify/2` appends history only in its `append_to_history` /
`append_history_entry` clauses and its `"planned_date" => %Date{}` clause.
`merge_meta` (dates, priority), `title`, `"status"` and `set_description`
append nothing. So DEVIATIONS P0.4's "history and `:tidbit_saved` still
happen" is half wrong (the event happens, history does not), and USER_STORIES
S5 ("confirm … the history timeline recorded it") cannot pass. PRODUCT_
REQUIREMENTS already lists this as PR-LIFE-09, **Absent** (IDEAS §4).
1. **(Recommended)** Implement PR-LIFE-09 in `lib/memex/todos.ex` only: after
   each successful status / priority / date / title / description / subtask
   write, call the canonical `Memelex.My.TODOs.log/2` (→ `Wiki.rec_history/2`)
   with a short sentence ("Status: In progress → Done", "Due set to
   2026-10-20"). Cost: a second write and a second `:tidbit_saved` per edit.
   The pane already renders `%{timestamp, log}` entries (`Core.History`).
   A ready patch is a ~40-line change to one file plus a spex (edit a
   status, then assert the snapshot's `history` grows and the pane shows it).
2. Same, but compose both modifications and persist once (`TidBit.modify/2`
   twice, then `Wiki.save/1`): one write, but it edges towards the
   "never hand-build and save" rule in `lib/memex/todos.ex`'s moduledoc.
3. Leave it absent; then hide the History section (or say "TodoMe does not
   record history yet") and correct DEVIATIONS P0.4 and USER_STORIES S5.

ANSWER: (2026-10-13, interactive) The user's words: "Every time we update a
tidbit, we ought to be recording history - from the moment its created,
through to the point where we one day archive or complete it or whatever.
Then yeah the UI ought to be able to show this. History should be immutable".
So:
- Every write TodoMe makes records history: create, title, description,
  status (complete, reopen and cancel included), priority, dates, tags,
  subtask links, and delete or archive if the record survives it. Use
  option 1, the canonical `Memelex.My.TODOs.log/2` after each successful
  write, unless option 2's single save turns out to be the canonical route.
- History is append-only. Nothing in TodoMe ever edits or removes an entry,
  and no UI offers to.
- The details pane's History timeline shows it, newest first, with a spex
  that edits and then sees the entry.
- The principle is memex-wide ("every time we update a tidbit"), so it
  arguably belongs in memelex's `TidBit.modify/2` for every client. That is
  outside the loop's reach (rule 6). Write it up as an `upstream` note in
  B-048 with a proposed memelex patch. If memelex ever does it, TodoMe's own
  log calls must go, or every entry is doubled.

→ B-048, shift 20261013-220001: built with option 1. Every TodoMe write now logs a line through `My.TODOs.log/2` (create, status, priority, dates, description, the editor's title and tags, delete; the migration inside its own save), and the pane's timeline is newest first to the second. Spex 64. The upstream memelex patch is written in B-048.

### Q-013 — Date cues: "due today", overdue in the details pane, "Modified —"
Three small display choices met in C-06 (shift 20261013-142001), none of them
in PRODUCT_REQUIREMENTS, so not filed as bugs:
- A TODO due **today** reads "due 2026-10-13" in the same muted grey as one
  due next month (`todo_card.ex:198-224`); only overdue gets a colour.
- The details pane never says **overdue**: its Due tile and picker show the
  bare date while the card beside it says "overdue 2026-10-10" in red
  (`todo_details_pane.ex:716-722`).
- A never-edited TODO shows **Modified "—"** (memelex leaves `modified` nil
  until the first write; it fills in correctly after any edit). The row of
  tiles also repeats Due, which the picker right under it already shows,
  and has no Planned.
- A **week plan** (`planned_date: %{"the_week_beginning_on" => …}`) reads as
  one day: the card says "planned 2026-10-12" and the Planned picker "Oct 12,
  2026", so nothing says "that week". Its overdue rule is the week's
  (correct: last week's plan is overdue, this week's is not).
Recommendation: (1) the card says "due today" in the accent colour; (2) the
Due tile's value takes the overdue colour and the word "overdue", using the
card's rule (`Dates.overdue?/1`, not for done/cancelled); (3) Modified falls
back to Created, and the Due tile becomes "Planned" or goes; (4) a week plan
reads "week of 2026-10-12" on the card and the tile. Each is a one-file
change in `lib/gui`; say which you want.

ANSWER: (2026-10-13, interactive) Do all four: (1) "due today" in the accent
colour on the card; (2) the details pane's Due tile shows overdue, using the
card's colour and rule; (3) Modified falls back to Created, and the
repeated Due tile becomes Planned; (4) a week plan reads "week of
2026-10-12" on the card and in the pane.
→ B-080, shift 20261013-211001: done, all four. Card: "due today" in the accent colour, "planned week of 2026-10-11" for a week plan. Pane: four tiles, Created · Modified (falls back to Created) · Due · Planned. Due is labelled "Overdue" in the overdue colour or "Due today" in the accent, by the card's rule; Planned shows the day or "week of …". (2) and (3) both named the Due tile, so it stayed and Planned was added beside it. If you meant three tiles, with Due gone, say so: it's one list in `tiles/5`. Spex 62. Please look on the desktop.

### Q-014 — What should deleting a TODO with subtasks do? (B-054)
Today the parent goes, the children stay with a `parent_uuid` that points at
nothing, and the confirm never mentions them. Options:
1. **(Recommended)** Keep the children and make them honest: the confirm
   reads "Delete this TODO? Its 6 subtasks will be kept as TODOs of their
   own", and the store clears each child's `parent_uuid` (and its
   `subtask_of` link) in the same action. Nothing the user typed is lost.
2. Delete the children with the parent ("…and its 6 subtasks"): tidy, but a
   wider blast radius than a user who forgot the children expects.
3. Offer both buttons in the confirm (Keep subtasks / Delete all).
Either 1 or 2 is a store action plus the confirm's text (≈3 files, with a
spex driving the confirm).

ANSWER: (2026-10-13, interactive) On hold. The user wants to design subtasks
as a whole, both the memex data model and the UI, in an interactive session.
Don't act on this question, and don't build new subtask behaviour, until
INBOX says the design is settled. Only crashes and data loss in subtasks get
fixed meanwhile.
ANSWER (update): (2026-10-13, interactive) Settled: the user chose **ask each
time**. The confirm says how many open subtasks there are and offers
**Delete all** (the whole subtree) or **Just this one** (its children move up
to its own parent, or to top level). Completing a parent works the same way,
with Complete all / Just this one. Build it as INBOX U-008 piece 3, after
piece 1 (subtasks become typed links).
→ B-076 pieces 3a/3b, shifts 20261013-223001 to 20261014-001001: built as asked (B-054 closed; spex 66 delete, spex 67 complete). Found unrecorded here by shift 20261014-040001's audit.

### Q-015 — Should a subtask's details pane show its parent, with a way back? (B-055)
A child opened from its parent's Subtasks rows shows only its own title: no
"↳ parent", no link up. Under the default "Top priority" filter the child
(untriaged, no priority) isn't in the list either, so the user is on a TODO
with no context and no way back except finding the parent by hand. The list
row already says "↳ <parent>"; the pane, where the relationship is worked,
says nothing. `SEARCH_AND_SUBTASKS_PROPOSAL.md` §UI v1 doesn't mention it.
1. **(Recommended)** A muted, clickable "↳ <parent title>" line between the
   heading and the date tiles (there is a free row at y≈170 in the pane),
   a rect with an id like the subtask rows; a press opens the parent
   (`set_cursor` + `open_details`), and it goes through B-045's
   press-settling guard. One file (`todo_details_pane.ex`) plus a spex.
2. Leave the pane alone and rely on the list badge.
Q-015 also covers the spec's "+ add a subtask…" placeholder: the field is
blank with no hint (B-053 notes); recommend adding the placeholder if the
contrib TextField supports one.

ANSWER: (2026-10-13, interactive) On hold. The user wants to design subtasks
as a whole, both the memex data model and the UI, in an interactive session.
Don't act on this question, and don't build new subtask behaviour, until
INBOX says the design is settled. Only crashes and data loss in subtasks get
fixed meanwhile.
ANSWER (update): (2026-10-13, interactive) Settled: option 1. A muted,
clickable "↳ <parent title>" line in the pane opens the parent, even when the
filter hides it. Subtasks can nest to any depth, so a child's pane shows both
its parent line and its own subtasks. Build it as INBOX U-008 piece 2, after
piece 1. The placeholder hint for the subtask field is still recommended, if
the TextField supports one.
→ B-076 piece 2, shift 20261013-213001: the "↳ parent" line built (B-055 closed; spex 63). Shift 20261014-040001's audit: the placeholder half was never applied; the TextField does support `placeholder:` (the search field uses it).
→ applied, shift 20261014-040001: the empty subtask field now reads "+ add a subtask…", dimmed; it goes as you type and comes back after Enter adds the subtask. Spex 29's new scenario (seen red). Checkpoint `3457f95`.

### Q-016 — Should Esc clear the search? (B-058)
With a search that matches nothing, the list says "esc or the x button
clears the search". Esc doesn't: from the bar it returns focus to the list
(query kept), and a second Esc does nothing. The Help overlay says Esc
closes "the overlay, the editor, or the details pane", which is what it
does. Options:
1. **(Recommended)** Make the hint true by giving Esc one more layer, after
   the details pane: on the list with nothing open and a search active, Esc
   clears the search (`TodoStore.set_search("")`; the tools bar already
   echoes the store's search into the field). Esc from the bar still only
   returns to the list, so j/k over the results keeps working; a second Esc
   clears. One clause in `lib/gui/commands.ex` (`actions(:escape, %{search:
   s}) when s != ""`, so the context needs `search`, built in the root
   scene), the Help text "…the details pane, or the search", and a spex
   that presses real Esc twice. Touches the keymap: a full spex run after.
2. Keep Esc as it is and change the hint to "the x button clears the
   search" (one line in `todo_list_pane.ex`).

ANSWER: (2026-10-13, interactive) Option 1. Esc from the bar returns to the
list. On the list, with nothing open and a search active, Esc clears the
search. Update the Help text, and run a full spex suite afterwards.
→ B-058, shift 20261013-190001: implemented as answered (list view only: the board and calendar don't show the search) with a spex, but reverted because it broke an existing spex (26) in the full run; the patch is in `qa/patches/B-058.diff` and the next QA shift finishes it.

### Q-019 — Should Filter → "High priority" hide done and cancelled TODOs?
Shift 20261013-161001 (C-08, every preset on the fixture). "High priority"
writes `priority:<=8` into the bar, and the old `Core.Query` `:high_priority`
filter (`lib/core/query.ex:17`, used for a saved default) is the same rule,
`1..8` with any status. So the list it gives is P1–P8 **including** the done
"Shipped it" and the cancelled "Cancelled thing" (7 of 9 on the fixture). The
other "what to work on" presets leave closed TODOs out: Top priority
(`top:25`) and Active (`is:open`). Options:
1. **(Recommended)** "High priority" means open work: the preset becomes
   `is:open priority:<=8`, and `:high_priority` gets the same status rule, so
   the bar and a saved default agree. One line each plus a unit test; the
   query is visible in the bar, so nothing is hidden from the user.
2. Keep it: a priority filter is about priority only; done ones can be
   hidden with `is:open` by hand.
(Also seen, not a question: the week runs Sunday to Saturday in both "This
week" and the calendar grid, so they agree. If you'd rather weeks start on
Monday, say so and both should change together.)

ANSWER: (2026-10-13, interactive) Option 1: "High priority" means open work.
The preset becomes `is:open priority:<=8`, and `:high_priority` gets the
same status rule, so the bar and a saved default agree. Week start: keep
Sunday to Saturday, as now, in both places.
→ B-104, shift 20261014-033001: applied (no shift had acted on it).

### Q-020 — What should the Tags field do with `todo` or a date typed as a label? (B-072)
TodoMe treats `#TODO` (and `TODO`, `#todo`, `todo`) as the marker that makes
a TidBit a TODO, and `YYYY-MM-DD` tags as dates (the constellation's loose
date coupling). Neither is a label: cards hide the marker, the vocabulary
skips both, and the coming details-editor tag field (B-068) keeps them
untouched on every save. But the New TODO dialog accepts both as labels, so
`todo` is saved and then shown nowhere, and `2026-10-20` dates the TODO in
the calendar with no Due or Planned date set.
1. **(Recommended)** Refuse them in the Tags field with a short status
   line: "`todo` is how TodoMe marks a TODO: not a label" and "Dates go in
   Due or Planned". The chip isn't added and the text stays in the field.
   Small, in the dialog's `add_tag/2` and `with_pending_tag/1`, through
   `Core.Tags.user_tag?/1`; the shared tag component (B-068) inherits it.
2. Accept a typed day as a Planned (or Due) date instead of a tag.
3. Leave it: a typed tag is the user's business.

ANSWER: (2026-10-13, interactive) The user's own answer, not one of the
options:

> "Accept a date as a typed tag, if we're going to automatically add todo
> then we can silently drop the one he typed in, as long as it still gets
> that tag"

- **A typed date** (`2026-10-20`) is accepted and saved as a tag, as typed
  (Q-004). Don't refuse it, and don't turn it into a Due or Planned date.
  If the cards or the vocabulary currently hide ISO tags, so that the user
  can't see one they typed, raise that in B-072 rather than guessing.
  Remember Q-010: changing or clearing the Due or Planned date on that
  same day removes that day's tag, a hand-typed one included. That's
  existing, answered behaviour; just make sure a spex pins it.
- **A typed `todo`** (any of `todo`, `TODO`, `#todo`, `#TODO`) is dropped
  silently, with no status message. Treat it exactly like typing a tag the
  TODO already has: the field clears and no new chip appears. The saved
  TODO must still carry its TODO marker tag; assert that in storage. The
  same goes for the details editor's tag field (B-068).
→ B-072, shift 20261014-033001: the `todo` half applied (dialog + editor, spex 27). The date half: a Q-010 spex pin and the editor hiding a typed day are still open in B-072.

### Q-021 — A key for "go to the parent" in a subtask's pane? (B-076 piece 2)
Shift 20261013-213001 built the "↳ <parent>" line (Q-015 option 1): a
press opens the parent. It is mouse-only, as the subtask rows are (C-13's
open note: the rows have no keyboard route at all). A keyboard user on a
child the filter hides still has no way back.
1. **(Recommended)** A pane key, e.g. `u` ("up"), live only with focus on
   `:list` and a child open: opens the parent exactly as the line does
   (`set_cursor` + `open_details`). Keymap + help overlay + status-bar hint
   + spex; three or four files.
2. Leave it mouse-only until a wider keyboard pass over the pane
   (subtask rows, the line, the pager) is designed as one thing.

ANSWER: (2026-10-14, interactive) Option 2. Leave it mouse-only for now. The
user said the keyboard shortcuts are "not the most important part of the app
hahaha its a very mouse driven app in practice" (Q-033's answer, INBOX U-009).
No key.

### Q-022 — A key for "Delete all" in the delete confirm? (B-076 piece 3b)
Shift 20261013-233001 built the delete half of U-008 item 7: with
subtasks, the confirm offers Keep, **Just this one** and **Delete all**.
Enter answers Just this one (the narrow choice; U-008 says nothing about
Enter, and the B-076 plan said Enter must never pick "all" silently), and
Esc is Keep. So **Delete all is mouse-only**, which PR-KEY-01 (everything
from the keyboard) doesn't allow.
1. **(Recommended)** `a` answers Delete all while the confirm is up, and
   the status bar then reads "enter just this one    a delete all    esc
   keep". One clause in `ConfirmDelete.handle_input/3`, one in the status
   bar's `hints/2`, and a step in spex 66. The complete confirm (3b's other
   half) would use the same key for Complete all.
2. Tab moves a focus ring across the three buttons and Enter presses the
   focused one (Just this one first). More conventional, but nothing else
   in TodoMe's dialogs has a button focus ring yet.
3. Leave Delete all mouse-only.

ANSWER: (2026-10-14, interactive) Option 2, the **Tab focus ring**.
- Tab and Shift+Tab move a visible ring across the confirm's buttons. It
  starts on **Just this one**, so a bare Enter still never picks "all".
- Enter presses the focused button. Esc stays Keep.
- The complete confirm (Complete all / Just this one / Cancel) gets the same
  ring.
- The status bar names the keys.
- Spex 66 and 67 drive it with real keys.
Default, not the user's words: give the two-button confirms (no subtasks)
the same ring, so every confirm behaves alike.

→ B-169, shift 20261014-203001: the delete confirm has the ring (both the two- and three-button forms): it starts on Delete, or on Just this one with subtasks; Tab / Shift+Tab move it; Enter presses the ringed button; the status bar reads "tab choose    enter press    esc keep". Spex 66 drives it with real keys. The complete confirm is next.
→ B-169, shift 20261014-203001: done. The complete confirm has the same ring (starts on Just this one; the hint reads "tab choose    enter press    esc cancel"); spex 67 drives Shift+Tab → Cancel and Tab → Complete all with real keys. Please try both confirms on the desktop.

### Q-023 — Should setting a parent's status to Done some other way ask too? (B-076 piece 3b)
Shift 20261014-001001 built the complete half of U-008 item 6: every
**complete** route (the list's space and checkbox, the board's checkbox,
the details pane's Complete and its subtask rows, the TODO menu's
"Complete / reopen") goes through `Commands.complete/2`, which asks
"Complete 'X'? It has N open subtasks." when there are open subtasks.
Three routes set the status to Done without being "complete", and they do
**not** ask: the details pane's **Status** dropdown (choose Done), the
board's `>` (move a card a column right into Done), and dragging a card
into the Done column. The result is the same as "Just this one".
1. **(Recommended)** Ask on those three as well, when the new status is
   Done and the TODO has open subtasks: the user's rule is about finishing
   a parent, not about which control did it. The dropdown and the drag
   would open the same `ConfirmComplete` (via `ViewStore.confirm_complete/1`);
   Cancel leaves the old status. About 3 files and a spex step each.
2. Leave them as they are: choosing a status is deliberate, and the
   confirm is for the one-gesture complete.
Note that Complete all is mouse-only today, like Delete all (Q-022's
option 1 would give both the same key).

ANSWER: (2026-10-14, interactive) Option 1. Ask on all three as well when
the new status is Done and the TODO has open subtasks:
- the pane's Status dropdown;
- the board's `>`;
- a card dragged into Done.
Use the same `ConfirmComplete`. Cancel leaves the old status, and leaves the
card in its old column.

→ B-171, shift 20261014-212001: done. The pane's Status dropdown, the board's `>` (and `>` in the list) and a card dropped on Done now open the same "Complete this TODO?" when the TODO has open subtasks; Cancel or Esc writes nothing, so the status and the card's column stay as they were. One rule in `Commands` (`set_status/3`, and `>` asks only for a step into Done); unit tests and spex 97. Please try it on the desktop.

### Q-024 — Three more DatePicker patches for the next contrib bump? (B-081, B-096, B-097)
Shift 20261014-005001. The contrib DatePicker now has three open upstream
bugs, each with a proposed patch in its BUGS entry, and none has an
app-side fix:
- **B-096 (S3):** it marks `Date.utc_today()` as today, so in Perth the
  green square is yesterday from midnight to 08:00 (the app's own dates were
  fixed the same shift, B-095). Patch: an optional `today:` in the picker
  data (default `Date.utc_today()`), which TodoMe would fill from
  `Core.Clock.today()`.
- **B-081 (S3):** it opens on the month last browsed to, even for another
  TODO with no date.
- **B-097 (S4):** the Clear button covers the last row's Friday and Saturday.
1. **(Recommended)** Apply all three in scenic-widget-contrib (one
   commit; the patches are in the entries), then bump the pin as Q-002's
   was; a QA shift then passes `today:` from the app, with a spex.
2. Fork the DatePicker into `lib/gui/widgets` and own it (more code to keep
   in step).
3. Leave them: they show only in the early morning (B-096) or after
   browsing (B-081).

QA note (shift 20261014-071001): B-096 reconfirmed at 07:16; a ready
two-half diff for it is in `qa/patches/B-122-contrib-today.diff` (B-122 is
a duplicate entry). B-081 also bit this shift: after `qa reset`, a picker
opened on November and then January, the months browsed earlier.

QA note (shift 20261014-142001): a fourth, and the worst: **B-150 (S2)**,
the sixth week's row takes a click only on its top 10px, so Jan 31 2027 or
Aug 30-31 2026 can't be picked by clicking the number. Its patch
(`qa/patches/B-150-datepicker-sixth-week.diff`) also gives Clear its own
band, which fixes B-097/B-073; with the bump, spex 57 and 71 move
`@clear_offset` to `{121, 285}` and the parked spex 85 joins the suite.

ANSWER: (2026-10-14, interactive) Option 1, patch contrib. **The interactive
session does this**, in one contrib bump with Q-026's patch:
- B-096: `today:`;
- B-081: the browsed month;
- B-097/B-073: Clear in its own band;
- B-150: the sixth week.
Until a `→` line here says the bump has landed, shifts must not touch
scenic-widget-contrib or TodoMe's pin. After it lands, a shift:
- passes `today:` from `Core.Clock`;
- moves spex 57/71's `@clear_offset`;
- unparks spex 85;
- runs the full suite.

→ done, interactive session 2026-10-14 18:25. The contrib pin is now `dae0a04`
(branch `fix/date-picker-and-caret`, pushed). It has four commits on
`e4534ee`:
- `520e962`: `today:` (B-096);
- `68bdafd`: the sixth week takes clicks, and Clear has its own band
  (B-150, B-097, B-073);
- `d77a40b`: close forgets the browsed month, and a cleared selection shows
  today's month (B-081);
- `dae0a04`: Q-026's `set_cursor`.

App side, done in the same session:
- all three pickers (Due and Planned in the pane, Due in the dialog) pass
  `today: &TodoMe.Core.Clock.today/0`;
- spex 57 and 71 use `@clear_offset {121, 285}`;
- spex 85 is unparked into `test/spex/todo_me/`.

Results:
- compile: 14 boundary warnings;
- unit: 298/298;
- contrib reducer tests, run through TodoMe's test build: 11/11;
- full spex on `:77`: 89/89 (`spex-20261014-180358.log`);
- 85, 57 and 71 alone: 3/3.

Left for a shift, in BUGS.md:
- mark B-081, B-096, B-097, B-073 and B-150 fixed (B-122 is B-096's
  duplicate);
- add a spex for B-081: browse Due to next month, Esc, open another TODO
  with no date, and its calendar shows today's month;
- add a unit test or spex for B-096 if one can be made honest.

### Q-025 — Where does "Make a subtask of…" live? (B-076 piece 4b, U-008 item 9)
Shift 20261014-014001. U-008 item 9 asks for "Make a subtask of…" (a picker
reusing B-067's title matching) and says to ask if its placement is unclear.
It is: nothing in TodoMe opens a picker today, and the details pane already
holds a TextField the contrib widget lets steal presses (B-098). The
placement-free half is built and unit-tested: `Core.Subtasks.parent_candidates(all,
uuid, draft)` lists, by `Core.Similar` title match, the TODOs this one could
hang off (never itself, its subtree, its current parent or a deleted TODO;
open ones first; five at most). `TodoStore.set_parent/2` already writes the
link and refuses loops. Detaching (the × on the "↳ parent" line) is done.
1. **(Recommended)** A small **dialog** layer, parked like ConfirmComplete:
   "Make "X" a subtask of…", one title field, up to five matching rows
   (B-067's similar-row look); Enter or a click picks a row, Esc cancels;
   the status line says "Moved "X" under "Y"". Three ways in: a muted
   "↳ make a subtask of…" line in the pane where a child's "↳ parent" line
   sits (mouse), a TODO menu row "Make a subtask of…" (acts on the open or
   cursor TODO), and a key, `p` ("parent"; free today) with focus on the
   list. For a child the same dialog moves it under another TODO. A
   dialog owns focus and Esc through ViewStore as the confirms do, so it
   avoids the pane's TextField trouble. About 5 files plus a spex; two
   feature turns (the dialog with the menu row and key, then the pane line).
2. **Inline in the pane:** pressing the "↳" line turns it into a field with
   the rows dropping below it. Closer to the TODO, but it shares the pane
   with the editor's TextFields and the subtask field, and has no keyboard
   route without new pane focus rules (Q-021).
3. **Drag** a row onto another row in the list. Mouse only, and the list
   has no drag today; much more work. Could come later beside option 1.

ANSWER: (2026-10-14, interactive) Not one of the options. The user's words:
> "We should support dragging (so drag one "into" another is how we then
> make it a subtask) and then when we make a new todo, we should have a
> "make subtask of" option, that make subtask of option should also exist in
> the todo details pane, and we should also have a button which is like "new
> subtask" and this would pop up the "new todo" modal but pre-populated so it
> automatically makes it a subtask of the parent"

So there are four ways to give a TODO a parent. B-076 piece 4b becomes these
pieces, one feature turn or more each:
- **a. A "New subtask" button in the details pane.** It opens the New TODO
  dialog pre-filled with the open TODO as the parent, shown in the dialog and
  removable there. Create makes the child in one write (`links:` on
  `TODOs.new`).
- **b. A "Make subtask of…" option in the New TODO dialog.** A parent picker
  by title, using `Core.Subtasks.parent_candidates/3` and B-067's matching
  and row look. When it's empty, the TODO is top-level. Piece a pre-fills
  this same field.
- **c. "Make subtask of…" in the details pane, for an existing TODO.** It
  uses the same picker. For a child, it moves the child under another
  parent. It writes through `TodoStore.set_parent/2`, which refuses loops.
  It records the old parent in history first, as U-008 requires.
- **d. Dragging in the list: drop one row "into" another** to make it that
  row's subtask. The list has no drag today. It needs:
  - a movement threshold, so a click is still a click;
  - a highlight on the target row while dragging;
  - a refused drop, with a status line, onto the row itself or its own
    subtree.
  Otherwise it records and writes as piece c does.

Defaults, not the user's words:
- **Order:** a, then b, then c (they share one picker component), then d.
- **The pane's one-line subtask field:** it stays. If the button seems to
  make it redundant, ask rather than remove it.
- **Tests:** every piece gets unit tests and a spex that drives the real
  gesture. U-008's condition still applies.

→ Piece a built, shift 20261015-015001 (B-076, spex 101). Next: piece b.
→ Piece b built, shift 20261015-040001 (spex 103). Piece c built, shift 20261015-050001 (spex 104): "↳ make subtask of…" in the details pane. Next: piece d (drag).
→ Piece d built, shift 20261015-061001 (spex 106): drag a list row onto another. All four pieces are built.

### Q-026 — The `[[` picker needs the TextField to move its caret: patch contrib first? (B-075 piece 3)
Shift 20261014-032001. U-007 said to check, before building the picker,
whether the contrib TextField reports the caret and lets the app set text
and caret. Checked on `:77` against the description editor TodoMe uses
(`input_mode: :direct`):
- **It reports the caret** through its documented fetch (the whole field
  state): after typing ` see [[leak` with real keys, `cursor: {1, 37}`, the
  end of the text. No event carries it, so the pane would fetch from its own
  child on each `text_changed`.
- **It sets the text, but the caret always goes to the end.** `put(text)`
  puts the caret after the last character; `{:set_cursor, {line, col}}` is
  ignored in direct mode (only store-backed fields forward it).
So a link picked while typing at the **end** of a description can land
exactly, with the caret just after the link. A link picked in the **middle**
of existing text would be right, but the caret would jump to the end of the
description. (Also, `put(text)` skips the field's undo stack, so Ctrl+Z
straight after a pick goes back past it to the last typed key. That is true
of every `put` today.)
The pure half is built and unit-tested: `Core.Links.open_query/2` (the
`[[query` at the caret), `Links.candidates/4` (B-067's matching) and
`Links.complete/4` (the new text and where the caret belongs).
1. **(Recommended)** Apply `qa/patches/B-075-set-cursor.diff` to
   scenic-widget-contrib: one clause in `Reducer.process_action/2`, giving
   direct-mode fields `{:set_cursor, {line, col}}`, clamped to the text,
   clearing the selection, no event. Then bump TodoMe's pin as Q-002's bump
   was done. Checked by loading the patched reducer into the QA app's memory
   only: the caret lands where asked, an out-of-range position clamps to the
   end, and a real keystroke afterwards types at the new caret. A feature
   shift then builds the picker with `put(text)` + `set_cursor`, exact
   everywhere.
2. Build the picker now with what exists: exact at the end of the text,
   caret thrown to the end mid-text. Add the one `set_cursor` line when the
   pin moves.
3. Both: build now (option 2), and apply the patch whenever you next touch
   contrib.
Meanwhile B-075 piece 4 ("Linked from") doesn't depend on this, so the next
feature turn can take it.

ANSWER: (2026-10-14, interactive) Option 1. **The interactive session**
applies `qa/patches/B-075-set-cursor.diff` to scenic-widget-contrib, in the
same bump as Q-024. Until a `→` line here says it landed, shifts don't touch
contrib or the pin. After that, a feature turn builds the `[[` picker with
`put(text)` + `set_cursor`, exact anywhere in the text.

→ done, interactive session 2026-10-14 18:25. `set_cursor` for direct-mode
fields landed with Q-024's bump (contrib `dae0a04`). Two reducer tests were
added in contrib: the caret moves and typing lands there; it clamps and
clears the selection. B-075 piece 3's picker UI is unblocked: build it with
`put(text)` + `{:action, {:set_cursor, {line, col}}}`.

### Q-027 — When a search or filter hides the open TODO, which row is "current"? (B-061)
Shift 20261014-033001. With the details pane open on "Fix the leaking
tap", typing `water` into search (or picking a Filter preset that hides
it) leaves the pane on the tap, while the list's cursor jumps to the row
that took its place ("Water the plants") and draws it highlighted. The
screen then shows two different "current" TODOs, and Enter from the list
opens the highlighted one, not the one on screen. Nothing is lost: the pane
and an editor in progress stay put (typing and Ctrl+S still reach the
hidden TODO, shift 46).
There is precedent for a cursor on a hidden TODO: opening a filter-hidden
link or subtask puts the cursor on it with no row highlighted (spex 63, 69),
and `j`/`k` from such a cursor work (B-056).
1. **(Recommended)** While the pane is open, a query change keeps the
   cursor on the open TODO even when the query hides it: no row is
   highlighted, `j`/`k` step into the visible rows as they do after a
   hidden link (B-056), and Enter reopens what is already on screen.
   `Cursor.resolve_*` runs in `TodoStore`, which doesn't know the open TODO
   (`ViewStore.selected_uuid`), so the query action would carry it as a
   semantic hint (`set_query(q, keep: uuid)` or similar) from the scene that
   sends it. About 3 files plus a spex step in 04 and 03.
2. Leave it: the cursor tracks the list, the pane tracks what you opened;
   they are allowed to differ.
3. Close the pane when the query hides its TODO. Not recommended: it would
   end an edit in progress (the draft would have to be parked).

ANSWER: (2026-10-14, interactive) Option 1. While the pane is open, a query
change keeps the cursor on the open TODO even when the query hides it. No
row is highlighted. `j`/`k` step into the visible rows as after a hidden
link (B-056). Enter reopens what's on screen. This fits Q-033's answer: the
pane and the cursor are one "current" TODO.

→ B-123, shift 20261014-205001: built. While the pane is open, a search or filter that hides its TODO leaves the cursor on it: no row highlighted, Enter reopens it, `j` steps onto the first row shown (and opens it). Chosen this shift (say if wrong): a *write* that hides it, such as Complete under "Active", keeps the cursor on it too, rather than stepping to the next row, so the highlight never points at a TODO the pane doesn't show. Spex 96.

### Q-028 — A day typed as a tag can't be seen or removed in the details editor (B-072, Q-020)
Shift 20261014-033001, as Q-020's answer asked ("if the cards or the
vocabulary currently hide ISO tags, so that the user can't see one they
typed, raise that in B-072 rather than guessing"). A day typed in the New
TODO dialog's Tags field (`2026-10-20`) is kept as typed and shows on the
list card. But the details editor's tag band lists only
`Core.Tags.user_tags/1`, which counts **every** ISO day as a system tag
(the constellation's date spelling), so the editor hides it and keeps it on
every save. The only way to remove it is Q-010's rule: set Due (or Planned)
to that day and then change or clear it. Stored tags can't say whether a
day was typed or written by a Due/Planned date.
1. **(Recommended)** The editor shows an ISO-day tag as an ordinary,
   removable chip when it is **not** the TODO's current Due or Planned
   date (so it can only have been typed, or left by an older client); the
   day matching Due/Planned stays hidden and managed by its date field. One
   function in `Core.Tags` (user tags given the TODO's dates) used by the
   editor's band and its save; a spex step in 27/B-068's spex.
2. Show every ISO-day tag in the editor, removable. Simpler, but removing
   the Due date's own tag leaves `due_date` and its tag out of step.
3. Leave it: the day is visible on the card and in the calendar, and Q-010's
   set-then-clear removes it.

ANSWER: (2026-10-14, interactive) Option 2. Show **every** ISO-day tag in
the details editor as an ordinary, removable chip, including the Due or
Planned day's own tag.
- The user chose this knowing the trade-off: removing the Due day's tag
  leaves `due_date` set without its tag. Don't touch Due when that happens.
- Q-010's rule stays: changing or clearing a date removes that day's tag.

→ B-072, shift 20261015-001001: done. The details editor now shows every day tag as an ordinary chip (the Due day's own included); × and Save remove it and leave Due as it is, and the History line says "Tags: −2026-10-12". A day typed into the editor's Tags field is now kept on Save too (it used to vanish). Spex 58.

### Q-029 — Does a cancelled subtask count toward its parent's progress? (C-13 pass 2)
Shift 20261014-045001. A parent with three children, one of them
Cancelled, reads "Subtasks  0 of 3 done" and "0/3" on its card: the
cancelled child stays in the total, so the pill can reach 2/3 at most and
never turns "all done" (`Core.Subtasks.progress/2` counts every child).
The complete confirm already treats cancelled as finished: it asks only
about **open** subtasks, and with the rest done it doesn't ask at all. The
same screen also mixes two counts: the delete confirm says "It has 4
subtasks." (every descendant, which is what Delete all removes) next to
the pane's "0 of 3 done" (direct children).
1. **(Recommended)** Leave cancelled children out of the progress: "2 of 2
   done" once the others are done, "0 of 2" before; a parent whose only
   children are cancelled shows no pill. One clause in
   `Core.Subtasks.progress/2` plus unit tests; the card pill and the pane
   header follow. Leave the delete confirm's count as it is (it counts
   what Delete all removes) but say so: "It has 4 subtasks, counting
   theirs."
2. Count cancelled as finished: "1 of 3 done" with a cancelled and nothing
   else done. The pill fills, but "done" then means "done or cancelled".
3. Leave both as they are.

ANSWER: (2026-10-14, interactive) Option 1. Leave cancelled children out of
the progress count:
- once the others are done it reads "2 of 2 done";
- a parent whose only children are cancelled shows no pill.
The delete confirm keeps counting every descendant, but says so: "It has 4
subtasks, counting theirs."

→ B-167, shift 20261014-183001: the count half done (`Subtasks.progress/2` leaves cancelled children out; no pill when all are cancelled), unit-tested, checked by hand. The confirm's wording and a driving spex are next.
→ B-167, shift 20261014-203001: done. The delete confirm now says "It has 2 subtasks, counting theirs." when the count reaches past the TODO's own children (a TODO with only direct children still reads "It has 1 subtask."). Spex 95 drives the cancel through the pane's Status dropdown and checks the pill and the "N of M done" header; spex 66 checks the wording.

### Q-030 — Add a "Due date (soonest first)" sort? (P2-07, shift 20261014-071001)
Testing dates across the year end, the Sort list offered no way to put the
TODO due Dec 31 above the one due Jan 1: it has Default, Priority (high /
low first), Newest / Oldest first (created), Title A-Z / Z-A, and nothing
by due date. `date:` / `due:` queries can narrow to a window but never
order it, and the Filter's "This week" etc. come out in whatever the sort
says. For a TODO list that is the usual first sort (Things, Todoist,
Reminders all have it); flamelex's commented-out `:soonest`
(PRODUCT_REQUIREMENTS.md, the "filter wishlist" note) suggests it was
wanted before.
1. **(Recommended)** Add "Due date (soonest first)": by the action date
   (due, else planned, as the cards' label reads it), overdue first, undated
   TODOs last, ties by title. One `Core.Sort.apply(todos, :due_soonest)`
   clause with units, one entry in `tools_bar.ex`'s list and the store's
   allowed sorts, a spex that picks it by mouse and checks the order
   (3-4 files, no data written).
2. Also add "Due date (latest first)", for symmetry with the other pairs.
3. Leave it: `due:<7d` and the Filter presets are enough.

ANSWER: (2026-10-14, interactive) Option 1. Add "Due date (soonest first)":
- it sorts by the action date (due, else planned);
- overdue first, undated last, ties by title.

→ B-174, shift 20261014-231001: built. The Sort list's 4th row, **"Due date (soonest)"**, orders by due (else planned) day, overdue first, undated last, ties by title. The label drops "first": the full one ran past the Sort list's edge. Spex 98 picks it by mouse.

### Q-031 — Opening another TODO mid-edit throws the draft away: park it, block it, or save it? (B-123, shift 20261014-073001)
With the details editor open and text typed, one click on another list row
or board card opens that TODO and silently drops the edit (title,
description, tags): no write, no status line. Every other way out (View →
Kanban, New TODO then Esc, a toolbar or menubar list) keeps the draft. You
chose "nothing typed is lost" for the New TODO dialog (Q-006), which is
why this is S2 rather than a design choice.
1. **(Recommended)** Park it, as the dialog does. The click opens the other
   TODO, the status line says `Unsaved edit to "Water the plants" kept:
   press e on it to go on`, and `e` on that TODO later reopens the editor
   with the parked text. Save and Cancel drop it. Parked per TODO, in the
   pane (component-local, like the dialog's draft), so it lasts until the
   app closes. One file plus a spex; the change is ready in
   `qa/patches/B-123-park-draft.diff` (tried by hand on the QA app, then
   taken back out until you choose).
2. Refuse the switch while the draft differs from the TODO: the click does
   nothing but say `Save (Ctrl+S) or cancel (Esc) the edit first`. Simplest,
   but a click that does nothing can feel stuck (the reason you didn't pick
   it for Q-006).
3. Save on switch: the edit is written as if Ctrl+S had been pressed. Nothing
   is lost, but Cancel stops being the only way to not write, and a blank
   title would have to be refused anyway (B-031).

ANSWER: (2026-10-14, interactive) Option 2, with a status line. The user's
words:
> "BLock the switch but have a little status line (quillex has something
> like this) saying "Unmable to switch TODO, editing i progress""

**When the switch is blocked.** While the details editor holds unsaved
changes, any gesture that would open another TODO does nothing else but show
a transient status-bar message: **"Unable to switch TODO: editing in
progress"** (the user's typos corrected). That covers:
- a list row click;
- a board card click;
- `j`/`k`/Enter on the list (see Q-033);
- anything else that would replace the pane's TODO.

**Quillex's version** is `ViewStore` `status_message` plus a timer that
clears it after eight seconds: quillex `lib/gui/radix_cache/view_store.ex`
around line 203. Use TodoMe's own status-bar message the same way.

Defaults, not the user's words:
- "Unsaved changes" means the draft differs from the TODO. An editor opened
  and left untouched loses nothing, so the switch goes ahead and closes it.
- A half-typed title in the pane's subtask field counts as unsaved too
  (Q-033: "something in the text inputs").

`qa/patches/B-123-park-draft.diff` is not used; keep it for reference.

### Q-032 — After a value is picked from the search popup, should all the facets reopen over the results? (B-136, shift 20261014-112001)
Pick `status:blocked` from the popup and the bar becomes `status:blocked `,
and at once the full facet list (tag: … is:, eight rows) opens again over
the list. Its one result, "Read Widgex guide", is hidden until you press
Enter or Esc. USER_STORIES ("Query-bar discoverability", 2026-08-31) chose
this on purpose, so that a whole query can be built by mouse alone. B-136
fixed the half that wasn't designed: a *typed* space used to do the same,
on every word of a search. Now a typed space shows the results, and the
next letter offers the facets that start with it.
1. **(Recommended)** After a pick, show the results, with a single muted
   row under the bar, `+ add a filter`, that opens the facet list when
   pressed. The mouse route stays, at the cost of one more click, and the
   row covers only half of the first result's height. Toolbar only, about
   two files plus spex 28.
2. After a pick, close the popup. A click in the bar (it ends in a space)
   or the next letter brings the facets back. Simplest; mouse-only
   assembly then needs a click into the bar between tokens.
3. Keep it as designed: the facets reopen after a pick, and Enter or Esc
   reveals the results.

ANSWER: (2026-10-14, interactive) Option 1. After a pick, show the results,
with a single muted `+ add a filter` row under the bar that reopens the
facet list when pressed.

→ B-136, shift 20261015-224001: built. After a value is picked from the
popup (by click, Enter or Tab), the results show under one muted
`+ add a filter` row; pressing it (or Tab, or Down then Enter) opens the
facet list, and a facet press completes as before. Typing a letter still
offers the facets that start with it. Spex 149 (and spex 28's pick step);
DEVIATIONS entry. Please try it on the desktop.

### Q-033 — With the pane open and the cursor moved off it, space and `x` act on different TODOs (C-12 pass 2)
Shift 20261014-154001. Click "Cancelled thing" (its pane opens), then `j j`:
the list highlights "Old idea" (filled), "Cancelled thing" keeps only an
outline, and the pane still shows it. Now `x` asks "Delete this TODO?
Cancelled thing" (the open one), `e` edits the open one, but space
completes "Old idea" (the highlighted row) at once, with no question, and
Enter opens "Old idea". `commands.ex:258-271`: delete and edit act on
"whatever is open", complete and Enter on the cursor; each was chosen on
its own (B-092, B-076). Nothing is lost by `x` (the confirm names its
TODO), but space can complete a TODO the user wasn't looking at, and a
reopen sends an In progress or Blocked TODO back to Untriaged (Q-008's
ruling), so undoing the slip loses its status. Q-027 is the same split
reached by a search instead of `j`/`k`.
1. **(Recommended)** On the list, every row key acts on the highlighted
   row: space, Enter, `x` and `e`. When it isn't the open TODO, `x` asks
   about the highlighted one (as it does with no pane, B-092: Keep leaves
   the pane as it was, and Delete closes the pane only if it showed the
   deleted TODO), and `e` opens it for editing. The menu's "Delete TODO"
   and the pane's own buttons keep acting on the open TODO. About 3 files
   (`commands.ex`, `confirm_delete.ex`'s close, a spex in 09 or 42).
2. The pane follows the cursor: `j`/`k` with the pane open open the next
   TODO (a mail client's preview). Removes the split state for `j`/`k`;
   Q-027 option 1 would still be needed for searches. Changes how `j`/`k`
   feel with the pane open, and every step writes a selection.
3. Every row key acts on the open TODO while a pane is open (space would
   complete what the pane shows). Keeps the pane as the "current" thing,
   but then the highlighted row means nothing to the keyboard.
4. Leave it.

ANSWER: (2026-10-14, interactive) Not one of the options as such. The user's
words:
> "If the todo details pane has something in the text inputs, then the
> keyboard shortcuts should do nothing. Otherwise honor them (and swap the
> todo details) - the keyboard shortcuts from a ux perspective, not the most
> important part of the app hahaha its a very mouse driven app in practice"

Read as follows.
- **When the pane holds unsaved text,** the list's keys do nothing. That
  means the editor with changes, or a half-typed subtask title. The keys
  that would switch TODO (`j`, `k`, Enter) show Q-031's status line.
- **Otherwise the keys work, and the pane follows the cursor:**
  - with the pane open, moving the highlight shows that TODO in the pane
    (option 2);
  - space, Enter, `x` and `e` then act on the TODO the pane and the highlight
    both show, so there is never a split.
- **The user's remark sets a direction for the loop:** TodoMe is used
  mouse-first, so weight mouse gestures over keyboard polish (INBOX U-009).

→ B-123, shift 20261014-200001: the pane follows the cursor (`Commands.follow/2`): with the pane open a move opens where it lands; with unsaved text in the pane a move is refused with the status line and the row keys do nothing. Spex 94, red first. Q-027 is still to do.
→ B-123, shift 20261014-205001: Q-027 built too (see Q-027).

### Q-034 — History lines show only the day: should they show the time? (C-05 pass 2)
Shift 20261014-170001. Every line in the details pane's History reads
"2026-10-14  Status: Blocked → Done": `Core.History.stamp/1` keeps the
day only, though each entry stores the second and the timeline is sorted
newest first to the second (B-048). After a session of edits every line
has the same stamp, so "when did I mark this blocked?" can't be answered
from the pane, and Created / Modified tiles already give the day. Since
B-158 the older entries are reachable, which makes this the next gap.
1. **(Recommended)** Day and time, in the Settings zone, for every line:
   "2026-10-14 17:03  Status: Blocked → Done". Six more characters per
   line; long lines already end in "…" (B-084). One function
   (`History.stamp/1`, with the zone from `Clock`) plus spex 64's line
   pattern.
2. Time only for today's entries ("17:03"), the day for older ones.
   Shorter, but the column's width changes from line to line.
3. Leave it: the day is enough.

ANSWER: (2026-10-14, interactive) Option 1. Every History line shows the day
and the time, in the Settings zone: "2026-10-14 17:03  Status: Blocked →
Done".

→ B-166, shift 20261014-183001: done. History lines read "2026-10-14 18:43  Status: In progress → Blocked" (`History.stamp/2` with `Clock.local_datetime/2`); units and spex 64, red first. Checkpoint `7d6c78f`.

### Q-035 — Put B-118 (mouse selection in text fields) in the next contrib bump? (U-009)
Shift 20261014-183001. U-009 makes TodoMe mouse-first, and B-118 is the
one gap left in a mouse user's text editing: a double-click on a word, or
a drag across it, selects nothing in any TodoMe field. Rechecked today
on the bumped contrib (`dae0a04`): in the details editor, a double-click
on "the" in "Water the plants" and typing `a` gave "Water tahe plants"
(the press only placed the caret; shot
`qa/.runtime/shots/20261014-183652-after_type.png`). Shift+arrows work,
so the keyboard has a way; the mouse has none. Every TodoMe field is
`:direct` mode, and the double-click/drag code in contrib's
`text_field/reducer.ex` exists only for `:store_backed` mode (quillex).
1. **(Recommended)** The interactive session applies B-118's proposed
   patch (written out in the entry: double-click word select and drag
   select in `:direct` mode, reusing `State.word_boundaries_at/2` and
   `State.click_to_cursor/2`) to scenic-widget-contrib in the next bump,
   with reducer tests, as it did for Q-024/Q-026. A shift then adds a
   spex per gesture (double-click a word then type replaces it; drag then
   Ctrl+C copies it) in the dialog, the editor and the search bar.
2. Leave it upstream until contrib is bumped for some other reason.

ANSWER: (2026-10-14, interactive) Option 1, and wider than B-118. The
user's words:
> "heres the thing about textfield, It needs to handle two very different
> and possibly competing ideas - when I reuse the component, I should get
> *everything* that text boxes would get - even things like undo,
> backspace, shift select etc - stuff that quillex basically has, but it
> should all be available through the component. However it also needs to
> sometimes give up control to higher level components e.g. if keyboard
> shortcuts would override that functionality."

Read as two rules for contrib's TextField, which every host shares:
- **Everything comes with the component.** A host that reuses TextField
  gets the whole editing set Quillex has, from the component itself, in
  `:direct` mode as well as `:store_backed`. That means undo and redo, every
  backspace and delete variant, Shift selection, mouse selection
  (double-click a word, drag), and the rest. Today `:direct` lacks some of
  it:
  - B-118, mouse selection, is one gap.
  - Ctrl+Z is another. The undo stack exists (`State.push_undo`), but only
    `:store_backed` binds the key, so TodoMe carries app-side clauses
    (B-160).
- **The host can take keys back.** When a host's shortcut should win over
  the field's own handling, the field hands the key up as an event and does
  nothing else with it. Today the hand-ups are fixed: Esc, Tab and
  Ctrl+S/F/H/G become events, and every other key is swallowed (contrib's
  own moduledoc warns about this for `:direct`). The host should be able to
  name its own keys.

What happens next. An interactive session does the contrib work; shifts
still never touch contrib.
1. A parity audit: every input `:store_backed` handles, checked in
   `:direct`, written into B-118 as a gap list.
2. B-118's patch, and Ctrl+Z / Ctrl+Shift+Z in `:direct`, with reducer
   tests, then the pin bump. A shift then:
   - deletes TodoMe's two B-160 clauses (STATE: spex 89 goes red until
     they go);
   - adds a spex per gesture in the dialog, the editor and the search bar.
3. The host-keys option, designed with Quillex too, since it hosts the
   same component.

Meanwhile, a missing editing behaviour in a field is a contrib gap: file it
on B-118's list as `upstream`. An app-side clause is only a stopgap, and it
must say when to delete it, as B-160's does.

### Q-036 — In a search, should a matching parent open to show its matching subtasks? (B-165, shift 20261014-215001)
Shift 20261014-215001 built U-010's tree flattening (`lib/core/tree.ex`,
no UI yet). Your answer covers a match whose parent **doesn't** match: it
is drawn under its dimmed parent, opened down to it. It doesn't say what
happens when **both** match. Example: search `tap` with "Fix the leaking
tap" and its subtask "Buy a tap washer". As built, the parent follows its
own caret. It starts collapsed (▸), so the washer row is behind the
caret until you open it. The parent's row is a match and has the caret,
so nothing is lost.
1. **(Recommended)** Keep that for **filters** (Active, P1, This week…).
   Under "Active" nearly every parent and child matches, and opening every
   matching parent would undo "Collapsed to start". But while the
   **search box** has text, open every ancestor of a match, so each search
   hit is in view, as a file tree does while searching. Your own carets
   come back when the search is cleared. This is one store option
   (piece 2), passed to `Tree.rows/3`.
2. Follow the carets everywhere, as built: a search shows matching
   parents collapsed.
3. Open every ancestor of a match under filters too.

ANSWER: (2026-10-14, interactive) Option 1, with a hidden-count note. The
user's words:
> "Yeah I guess if both parent and subtasks have matches then show those,
> the subtasks that dont match would be hidden with the "x subtasks
> hidden" message on the parent (if we expand the parent, they become
> unhidden"

Read as follows.
- **While the search box has text,** a parent opens far enough to show
  every matching subtask, and the path down to deeper ones.
  - Subtasks that don't match stay hidden, and the parent's row says how
    many: "N subtasks hidden". That is the same note U-010 gives a dimmed
    parent.
  - A parent that matches is drawn normally, not dimmed.
- **Expanding that parent** with its caret shows all its subtasks, the
  hidden ones included, and the note goes.
- **Filters keep following your carets** (option 1's split), so "Collapsed
  to start" holds under "Active". "Yeah" is read as agreeing with option 1.
- My default: a caret pressed during a search is your own caret, so that
  parent stays open after the search is cleared. Only the search's own
  opening goes away with the search.
- My default: a matching parent with no matching subtasks follows its
  caret; its ▸ already says it has subtasks.

→ done, shift 20261015-003001: built as B-165 piece 3b (`tree.ex` `rows/4`, store `search_open`; units + spex 99). "Expanding shows all" counts only carets pressed **during** the search, so a parent opened before it still shows the match and "N subtasks hidden" (U-010's case). During a search a matching parent with no matching subtasks shows ▸ whatever its caret was before. Limit: a search-opened ▾ whose subtasks all match can't be shut while searching.

### Q-037 — An edit in the pane re-sorts its row off screen: should the list follow it? (B-175, shift 20261014-231001)
Found trying B-174's new sort at scale. `qa bulk 300`, Sort → "Due date
(soonest)", wheel down 20 notches, click "Bulk row 015" (its pane opens,
its row highlighted mid-screen), then set its Due to Oct 10 in the pane.
The sort moves it to row 1, out of view. The list keeps its scroll, so
the highlighted row is gone and the rows under the pointer shift up by
one (`qa/.runtime/shots/20261014-231845-bulk015_open.png` →
`…-231855-bulk015_moved.png`). The pane still shows the right TODO, and
nothing is lost. The same happens under Priority (high first) when you
set the open row's Priority from P1 to P13: it goes from mid-screen to
row 308 (`…-231950-prio_open.png` → `…-231958-prio_moved.png`). A rename
under Title A-Z should do it too (not tried). It is B-164's rule working
as designed: a publish never scrolls the list, because a tick that
yanked the list made the next click hit another TODO.
1. **(Recommended)** Follow the open TODO only when **its own row was on
   screen before** the write and isn't after it, scrolling just enough
   to bring it back (as `j` does). B-164's case, where the cursor was
   already off screen and the user had wheeled away from it, is
   unchanged. The pointer is in the pane when this happens, so moving
   the list's rows can't misdirect a click. Only `todo_list_pane.ex`
   changes (the B-164 condition gains "or the cursor's row left the
   viewport this publish"), plus a spex.
2. Leave the list still, but say where it went on the status line:
   `"Bulk row 015" moved to row 1 (Due date sort)`.
3. Leave it as it is: the pane still shows the TODO, and `j`/`k` bring
   the highlight back into view.

ANSWER: (2026-10-15, interactive) Option 1, plus a case for a TODO that
leaves the filter. The user's words:
> "yeah we should probably keep it in view - I mean, its an interesting
> question because what if it drops out of the filters at that moment in
> time? if its still visible in the filters maybe we move scroll, if its
> no longer in the filtered list maybe we dont move it and just let it
> drop - if we have the working "status bar" thing working, we could let
> the user know "The TODO you are viewing is no longer visible with the
> current filters" or similar"

Read as follows, for a write to the TODO the pane has open:
- **If it still passes the filter and search** but its row left the
  viewport, scroll just enough to bring it back. This is option 1, under
  option 1's condition: only when its row was on screen before the write.
- **If the write takes it out of the filtered list,** don't scroll. Let
  the row go, and show the status line (the same `ViewStore`
  `status_message` B-123 uses): **"The TODO you are viewing is no longer
  visible with the current filters"**. Examples: Done under "Active", or
  a due date moved outside "This week". A search counts as a filter here.
- My default: the pane keeps showing the TODO, as it does now, so nothing
  is lost and it can be changed back.
- My default: the message is for writes only. A filter or search change
  the user makes themselves is Q-027's case and doesn't show it.
- My default: under the U-010 tree, a subtask that still shows under its
  dimmed parent is still visible, so it gets no message.

→ B-175, shift 20261015-010001: built as read above, defaults included
(spex 100). One side effect: under Active, "Complete all" on the open
parent now shows only this line, not "Completed X and N subtasks"
(B-179, S4, open).
→ B-179, shift 20261015-013001: fixed. A line the same gesture already
showed about the open TODO now keeps its text, with the note joined:
`Completed "Old idea" and 1 subtask; it is no longer visible with the
current filters` (spex 100).

### Q-038 — On the board, the Sort box changes nothing: follow it, or say so? (B-176, shift 20261014-231001)
Peripheral (Kanban); found checking B-174 across views. With the Sort
box reading "Due date (soonest)", View → Kanban puts "Pay the electricity
bill" (due 10-19) above "Fix the leaking tap" (overdue 10-11) in
Untriaged (`qa/.runtime/shots/20261014-232059-kanban_due.png`). Every
column is re-sorted by priority, then newest (`Core.Kanban.columns/1`, as
PLAN.md:1499 specifies), so **no** Sort choice changes the board. The
box stays live there and names a sort the board isn't using.
1. **(Recommended)** Let the board follow the Sort box inside each column,
   keeping priority-then-newest as the board's order under "Default".
   `Core.Kanban.columns/2` takes the sort; one store call site; a unit
   test and a board spex step. That departs from PLAN.md:1499, so it gets
   a DEVIATIONS.md line.
2. Keep the board's own order, but say so: in Kanban view the Sort box
   greys out and reads "Board: by priority".
3. Leave it.

ANSWER: (2026-10-15, interactive) Option 1. On the board, each column
follows the Sort box. Under "Default" the board keeps its own order:
priority, then newest. This departs from PLAN.md:1499, so it gets a
DEVIATIONS.md line.

→ B-176, shift 20261015-214001: built. On the board each column now
follows the Sort box (Title, Priority, Due date, Created…); under
"Default" it keeps its own order, priority then newest. A sort change
keeps the card the board's highlight is on and scrolls its column to it.
DEVIATIONS.md has the line (spex 146, `test/core/kanban_test.exs`).

### Q-039 — A new sort jumps the list to its end when the highlight is on a row it moves there (B-180, shift 20261015-013001)
Core (list, sort). With 69 rows: pick Filter → Active (the highlight
lands on row 1, "Bulk row 001", without the user choosing it), then Sort
→ Title Z-A. The list opens on its **last** screen, "Bulk row 001"
highlighted at the bottom, not on the top of the new order
(`qa/.runtime/shots/20261015-013215-sortdd.png` →
`…-013222-sortza.png`). The list pane's own comment says the opposite
(`todo_list_pane.ex:90-94`: "A changed query is a new list, and a new
list starts at its top"): the pane scrolls to the top, then
`ensure_cursor_visible` chases the cursor because the query changed
(line 121), and the cursor wins. Chasing it is what keeps a searched-for
TODO in view after Esc clears the search (B-058), so it isn't plain
wrong; the question is when a sort should follow the highlight.
1. **(Recommended)** A **sort** change starts at the top, always: with
   the details pane closed, the highlight moves to the new first row (as
   a filter pick already puts it on row 1); with the pane open, the
   list follows the open TODO (the B-175/Q-037 direction), so the pane
   and the highlight still agree. Filter and search changes keep
   today's behaviour. `todo_list_pane.ex` (the chase condition) and
   one `TodoStore` call for the cursor; a spex driving both dropdowns.
2. Keep following the highlight on every query change, and drop the
   misleading comment.
3. Follow it only when the user put it there (a click, `j`/`k`), not
   when the store placed it on row 1. Needs the store to remember who
   moved the cursor: more state for a subtle difference.

ANSWER: (2026-10-15, interactive) Option 1. A sort change starts at the
top of the list:
- with the details pane closed, the highlight moves to the new first row;
- with the pane open, the list follows the open TODO (Q-037's direction),
  so the pane and the highlight still agree.

Filter and search changes keep today's behaviour.

→ B-180, shift 20261015-202001: built. A sort change with no TODO open
puts the highlight on the new first row and shows the top of the list;
with a TODO open, the highlight stays on it and the list scrolls to
wherever the sort put it. Re-picking the sort already chosen moves
nothing; the board keeps its card. Filter and search unchanged (spex 142).

### Q-040 — Should dragging an open TODO under a Done (or Cancelled) one ask first? (Q-025 piece d, shift 20261015-064001)
Core (list, subtasks), low stakes. `qa reset`, then drag "Water the
plants" (In progress) onto "Shipped it" (Done): the drop goes through with
"Moved …" and nothing else, so an open TODO now hangs off a finished one
(`qa/.runtime/shots/20261015-065142-filter-open.png`). Completing a
parent with open subtasks asks (B-076 3b); moving an open one under a
done parent doesn't, and the parent then shows ✓ beside "0/1". Under
Active the done parent is drawn dimmed for context, so nothing is lost
(`…-065148-filter-active.png`).
1. **(Recommended)** Leave it: the drop says where it went, the "↳
   parent" × undoes it, and reopening the parent is one click. A confirm
   on every drop onto a done row would slow the mouse-first gesture
   (U-009) for a rare case.
2. Allow it, but warn in the drop note ("drop: its parent is done") so
   the outline says it before the release.
3. Refuse it (amber outline, "done: reopen it first").

ANSWER: (2026-10-15, interactive) Option 2. Allow the drop, but warn
before the release: while the dragged TODO is over a done row, the drop
note reads "drop: its parent is done". There is no confirm after the
release.
- My default: over a cancelled row it reads "drop: its parent is
  cancelled".
- My default: the outline keeps its normal colour. Amber is option 3's
  refusal.

→ B-076 (Q-040), shift 20261015-214001: built. Held over a Done row the
drop note reads "drop: its parent is done" (over a Cancelled one, "drop:
its parent is cancelled"), in the normal accent outline; the release
moves it at once with "Moved …", no confirm, and neither status changes
(spex 145).

### Q-041 — Should subtasks follow the chosen sort under their parent? (C-13 pass 2, shift 20261015-151001)
Core (list, subtasks), low stakes. U-010's defaults (not your words; "raise
a question if one turns out wrong") keep children in creation order while
the sort orders only top-level rows. Seen on `:77` under **Title A-Z**:
"Water the plants" opens to "Water the fern", "Water the cactus", "Mist
the orchid" (the order they were added), and "Write TodoMe spex" to "Spex
for watering", "Spex for search" (`qa/.runtime/shots/20261015-151123-tree1.png`).
Under Priority or Due date the same: a P1 subtask can sit below a P13
sibling. A sceptical reader of a list headed "Title A-Z" sees it as
unsorted.
1. **(Recommended)** Siblings follow the chosen sort too, each level on
   its own (a parent's place among its siblings is still decided by its
   own fields, never its children's). Creation order stays as the tie
   break. `lib/core/tree.ex` already gets the query's sorted matches, so
   this is a core change with unit tests plus a spex; no data change.
2. Leave creation order: a parent's children read as a checklist in the
   order they were written, whatever the list's sort.

ANSWER: (2026-10-15, interactive) Option 1. Subtasks follow the chosen
sort, each level on its own. A parent's place among its siblings is still
decided by its own fields, never by its children's. Creation order breaks
ties.
- My default: every level uses the same sort key as the top level,
  including Q-042's done-last rule.

→ B-246, shift 20261015-204001: built. In the list, a parent's subtasks
now follow the Sort box, each level on its own (Title, Priority with
done last, Due date…); creation order breaks ties, and Default is still
the order they were added. A parent keeps its own place (spex 144). The
details pane's Subtasks list is unchanged: Q-044.

### Q-042 — Under "All", should done and cancelled TODOs sort after open ones? (C-08 pass 2, shift 20261015-151001)
Core (sort), low stakes. `qa reset`, Sort → Priority (high first): "Shipped
it" (Done, P1) is row 2, above every open P2, and "Cancelled thing" (P5)
sits between Write TodoMe spex (P3) and Read Widgex guide (P8). Every sort
treats a finished TODO like an open one; the rows are dimmed with a ✓, so
nothing is hidden, but a finished task takes a top slot in a list sorted
to answer "what next?". The Active filter already hides them; this is
only about All (and searches, which keep finished TODOs).
1. **(Recommended)** Priority and Due date sorts park done and cancelled
   TODOs after the open ones (in the same order among themselves);
   Title, Newest, Oldest and Default stay as they are, since those are
   for finding a TODO, not choosing one. A `lib/core/sort.ex` change with
   unit tests; no data change.
2. Every sort parks finished TODOs last.
3. Leave it: under All the user asked to see everything, as it is.

ANSWER: (2026-10-15, interactive) Option 1. The Priority and Due date
sorts put done and cancelled TODOs after the open ones, in the same order
among themselves. Title, Newest, Oldest and Default stay as they are.
- My default: the rule applies within each subtask level too (Q-041).

→ B-242, shift 20261015-200001: built. Priority (both directions) and Due
date put done and cancelled TODOs after every open one, in the same order
among themselves; Title, Newest, Oldest and Default are unchanged (spex
03, 98). Within subtask levels it follows once Q-041 is built.

### Q-043 — Should tag lists sort like titles: case-insensitive, accents with their letter? (B-227, shift 20261015-160001)
Core-adjacent (the New TODO and pane tag suggestions, the search popup's
`tag:` values), low stakes. B-227 fixed Title A-Z, which filed "Écrire"
after "Zebra". The tag lists still sort by raw codepoint
(`tag_editor.ex:59` `vocabulary/0`, `tools_bar.ex:791` `live_tags/1`):
every capitalised tag comes before every lower-case one ("Work" before
"errands"), and an accented one comes after "z" ("été" after "zoo").
You said tag search already works well and asked it be guarded, not
redesigned, so this is asked rather than changed.
1. **(Recommended)** Sort both lists with the same key as the title sort
   (case-insensitive, accents folded, the exact spelling breaking ties).
   Spelling is unchanged (Q-004); only the order shown moves. Two
   one-line changes and a unit test.
2. Case-insensitive only; accents stay where they are.
3. Leave it.

ANSWER: (2026-10-15, interactive) Option 1. Both tag lists sort with the
title sort's key: case-insensitive, accents with their plain letter, and
the exact spelling breaking ties. The lists are `tag_editor.ex`
`vocabulary/0` and `tools_bar.ex` `live_tags/1`. A tag's spelling doesn't
change (Q-004); only the order shown does.

→ B-243, shift 20261015-200001: built. Both lists now come from one
`Tags.vocabulary/1` sorted with the title sort's folding, the exact
spelling breaking ties: "errands", "été", "Work", "work", "zoo" (spex 141).

### Q-044 — Should the details pane's Subtasks list follow the Sort box too? (B-246, shift 20261015-204001)
Core (details pane, subtasks), low stakes. Q-041 (B-246) made the
**list's** subtask rows follow the chosen sort. The pane's own Subtasks
list (`todo_details_pane.ex` `children_of/2`) still lists them in the
order they were added, on purpose: B-053 found that a tick moved a child
to the bottom, out from under the pointer and out of a paged window.
Under Priority or Due date, done-last (Q-042) would bring that back: tick
a subtask in the pane and its row jumps to the end.
1. **(Recommended)** Leave the pane in creation order: it is a checklist
   you tick down, and the list above already shows the sorted order.
2. Follow the sort there too, done-last included, accepting that a ticked
   row moves.
3. Follow the sort, but keep a ticked row where it was until the pane is
   reopened.

ANSWER: (2026-10-16, interactive) A new option: completion order. The
pane's Subtasks checklist uses U-011's order whatever the Sort box says:
blockers first, with creation order breaking ties. A tick never moves a
row, because the order depends on links, not on status. Until
`blocked_by` links exist, this is simply creation order, as now.

### Q-045 — Should search find "Écrire" when you type "ecrire"? (C-07 pass 2, time boundaries/hostile input, shift 20261015-211001)
Core (search), low stakes. Since B-227/Q-043 the Title sort and the tag
lists file "Écrire" with the E's, but every *matcher* is only
case-insensitive: the search bar's free text (`query_lang.ex`
`matches_text?/3`, `String.downcase` + `contains?`), the `[[` link picker
(`similar.ex` `picker_titles/3`), and the tag field's suggestions
(`tag_editor.ex:67-71`). Probed in the core (shift 20261015-211001):
"ecrire" finds nothing, "écrire"/"ÉCRIRE" find "Écrire la lettre";
"cafe" finds nothing, "café" finds "Café order"; the picker and a tag
suggestion for "ete" miss "été" the same way. Nothing is lost (typing the
accent works); it only matters with accented titles or tags.
1. **(Recommended)** Every matcher folds accents on both sides with the
   sort's fold (one shared helper): free text, the `[[` picker, the
   similar-titles band and the tag suggestions. `tag:` stays exact and
   case-sensitive (Q-004). Spelling stored is unchanged. About 4 files
   plus unit tests and a spex.
2. Only the search bar's free text.
3. Leave it: type the accent.

ANSWER: (2026-10-16, interactive) Option 1. Every matcher ignores
accents on both sides, with the sort's fold in one shared helper: free
text, the `[[` picker, the similar-titles band and the tag suggestions.
`tag:` stays exact (Q-004), and stored spelling is unchanged.

### Q-046 — How should a drag make a subtask top-level again? (B-076, shift 20261016-012001)
Core (list, subtasks), low stakes: nothing is lost today. A list drag can
make a TODO a subtask (drop it on a row), and Esc cancels it (spex 110;
the board's card drag got the same Esc this shift, spex 162). There is no
drag the other way. The only route out is the × on the details pane's
"↳ parent" line (piece 4a, spex 63). Dropping a subtask on its own parent
is refused ("already its parent"), and a release over blank list space or
off the list cancels silently.
1. **(Recommended)** Drop on the parent's row = take it out. Holding a
   subtask over its own parent reads "drop to make it top-level" (accent
   outline) instead of the refusal, and the release detaches it with
   `Moved "X" to the top level`. It is the row the user is already looking
   at, it needs no new drop zone, and it works in a long list. About 2
   files (`todo_list_pane.ex` `drop_target`/`drop_mark`/`drop`) and a spex.
2. Outliner style: pull the held row left past the caret column (x < ~40)
   over any row, and the note reads "drop to make it top-level". Familiar
   from Workflowy and Notion, but invisible until you know it.
3. Blank space below the last row (and the list's header strip) is a
   top-level drop zone. Easy to see, but it is off screen in a long list.
4. Leave it: the × on "↳ parent" is enough.

ANSWER: (2026-10-16, interactive) Options 1, 2 and 3 together. The user
picked: "Drop on own parent or pull to the left, or blank space below the
list". Any of the three makes a subtask top-level again:
- dropping it on its own parent's row;
- pulling the held row left past the caret column;
- dropping it on the blank space below the last row.

Each shows "drop to make it top-level" before the release, and says
`Moved "X" to the top level` after it.

### Q-047 — Should deleting a TODO that others link to say so? (B-261, shift 20261016-025001)
Core (details pane, delete), low stakes: nothing is lost, the delete is a
soft delete and the links keep their text. Today the confirm reads
"Delete this TODO? <title>" whether or not other descriptions link to it,
even though the pane right behind it shows "Linked from …". After the
delete those links go dim and dead (B-261, fixed this shift).
1. **(Recommended)** One more line in the confirm when it has backlinks:
   "Linked from 2 TODOs: their links will go dead." Nothing else changes
   (Enter still deletes). One file (`confirm_delete.ex`, fed the count
   from `Core.Links.linked_from/2`) and a spex.
2. The same, plus a status line after the delete naming the TODOs whose
   links went dead.
3. Leave it: the dimmed link explains itself afterwards.

ANSWER: (2026-10-16, interactive) Option 1. The confirm gets one more
line when the TODO has backlinks: "Linked from 2 TODOs: their links will
go dead." Enter still deletes. Under U-011, the same confirm will also
say how many TODOs it blocks.

### Q-048 — Under Default, where does a waiting TODO go: down below its blocker, or does the blocker come up? (B-275, shift 20261016-110001)
U-011 says siblings go "in the order that we need to complete the tasks",
creation order breaking ties. Two orders both do that, and they differ when
an older TODO waits on a newer one. Say A, B, C were made in that order and
then you set "A blocked by C":
1. **(Recommended, built in piece 1)** The oldest TODO you can start goes
   first, then the next: **B, C, A**. A sinks to just below its last
   blocker, and B, which waits on nothing, keeps its place at the top. Top
   to bottom is always a valid order to work in, and the first row is
   always something you can start now.
2. The blocker comes up to just before the TODO waiting on it: **C, A, B**.
   A stays near where it was made, its blockers pulled in above it. That
   moves C above the older B, though nothing links them.

Nothing visible changes until piece 5 (Default order in the list). Option 2
would be a small change to `Core.Blockers.sibling_order/1` and its tests.


### Q-049 — Should the board follow the search bar and the Filter box? (B-279, shift 20261016-121001)
On the board a search or a Filter preset changes nothing: every TODO stays
drawn, but the bar keeps the query, the Filter box names the preset, and
the status bar counts the list's matches ("0 matching "zzzz"" over 22
cards). PLAN.md's D3 built the board over the whole collection; Q-038 then
had the board follow the Sort box. Options:
1. **(Recommended)** The board follows the bar like the list: each column
   draws only the matching cards and its header counts them, so the bar,
   the Filter box and the status bar are true on both views. "Top
   priority" (the boot default) would then hide unprioritised cards on the
   board too. The cursor rule B-238 built (a board cursor survives a
   search) stays for the pane's pin. About 4 files (`todo_store.ex`'s
   recompute, `kanban_pane.ex`, a DEVIATIONS line, spex 10/138).
2. The board stays whole but dims the cards the search misses, as the list
   dims a context parent, and the status bar says "16 of 22 match".
3. The board stays as it is, and on the board the bar and the Filter box
   say they apply to the list only (dimmed, with a status line saying so).

Option 1's core is one line in `TodoStore.recompute/2`, which already has
the matches: `board = Core.Kanban.columns(matches, snap.sort)` instead of
`snap.all`. Then a DEVIATIONS.md line (PLAN.md:2655, D3), spex 10's counts,
and spex 138 rewritten: its card hidden by the search would no longer be
on the board, so B-238's "cursor on a hidden card" can only arise from the
pane's pin.


### Q-050 — Dragging a waiting card off the Blocked column: what should happen? (B-275, shift 20261016-134001)
Since piece 4a, an open TODO waiting on an open blocker is drawn in
Blocked, whatever its own status, as U-011 asked. U-011 also said dragging
such a card to another column needs your decision. Today (tried on `:77`):
drag "Water the plants" (In progress, waiting on "Fix the leaking tap")
from Blocked to In progress, and **nothing visible happens**: its status was
already In progress, so nothing changes and the card stays in Blocked, with
no word on the status line. Dragging it to Untriaged sets no status and it
also stays put; to Done or Cancelled it moves there (a finished TODO leaves
Blocked). Dropping it back on Blocked changes nothing (built this shift, so
it can't quietly become status Blocked). Options:
1. **(Recommended)** Keep the drop as it is (it sets the column's status),
   and when the card stays in Blocked because it still waits, say so on the
   status line: `Still waiting on "Fix the leaking tap": it stays in
   Blocked`. Small: one message in `kanban_pane.ex`'s drop, one spex step.
2. Refuse the drag out of Blocked for a waiting card (no ghost, a status
   line saying why) until its blockers are done or its links removed.
3. Ask: "It's waiting on "Fix the leaking tap". Remove that link?" and, on
   yes, remove the links and set the dropped column's status.

The keys follow the same columns (keyboard, so lower priority): `<` and
`>` step from the column the card is drawn in (`Cursor.adjacent_column/3`
over the board), in the list as well as on the board. On a waiting
In-progress TODO, `<` now does nothing you can see (In progress again) and
`>` goes straight to **Done**, where before 4a it stepped to Blocked. Read
from the code, not yet tried on `:77`. With option 1 I'd make `<`/`>` step
from the TODO's own status for a waiting TODO (`>` then sets Blocked) and
show the same status line.

When piece 6 lands, a drop on Done (or `>` into Done) asks "It's blocked
by N open TODOs. Complete anyway?" first, whichever option you pick.

Update (shift 20261016-141001): the key half was reproduced and fixed as
**B-285**, whatever you pick: `<`/`>` again step a waiting TODO from its
own status (`>` on a waiting In-progress TODO sets Blocked, `<` reaches
Untriaged), as before piece 4a. Only the status line saying it stays in
Blocked waits on this answer.

### Q-051 — On a narrow row full of tag chips, should a row note push a chip out? (B-288, shift 20261016-185001)
A list row draws its tag chips, then, right of them, either the `↳ parent`
badge (a subtask whose parent isn't drawn) or a note: "N subtasks hidden"
during a search, or while you drag a row, "drop to make it a subtask" /
"can't: it is below the held TODO" / "already its parent". On a narrow
list (a window under ~1000 px with the pane open) with four or five
chips and "waiting on N", the chips leave only a few px. Until this shift
the badge or note was cut to "↳…" or "d…" and drawn over the last chip
(B-288); now it is left out there, which is safe, but a drag over such a
row then shows the amber outline with no reason beside it. Options:
1. **(Recommended)** Notes (not the `↳ parent` badge) claim about 90 px
   before the chips are laid out, so on that row the last chip or two
   gives way to "can't: it is below the held TODO" (only while the note
   is shown: during a drag or a search). The chips come back after.
2. Leave it as it is now: the note is left out when there is no room;
   the outline's colour carries the meaning.
3. Show the note on the status line as well during a drag, so it is never
   lost, whatever the row's width.


### Q-052 — Should a Filter preset leave a space after its query, so typing adds a term? (B-292, shift 20261016-195001)
Picking Filter → Overdue writes "is:overdue" into the search bar. A click
in the bar puts the caret right after it, so typing `is:waiting` gives
"is:overdueis:waiting" and the list empties. A suggestion pick from the
bar's own list already ends with a space for exactly this reason.
1. **(Recommended)** A preset writes its query with a trailing space
   ("is:overdue "), so a click and a typed word adds a term. The Filter
   box still names the preset; the status bar and "No TODOs match" would
   trim the space. About 3 app files plus `String.trim` in the 11 test
   files that assert a preset's exact query.
2. Leave it: the empty list says what was searched, and a space fixes it.

### Q-053 — Should typing "untitled" find a TODO that reads "Untitled"? (B-297, shift 20261016-215001)
A TODO another memex client saved with an empty title reads "Untitled" in
its row, card, pane and every message (B-295, B-297). But the search bar
and all four pickers (the dialog's "Make subtask of…", the pane's "make
subtask of…", "+ blocked by…", and the description's `[[`) match the
stored title, which is empty, so typing `untitled` finds nothing and the
TODO can never be picked as a parent, blocker or link target (by
reading: `Query` haystack `todo.title || ""`; `Similar.words(nil) = []`).
It can still be opened from its row and given a title there.
1. **(Recommended)** Leave it. Another client's empty title is rare, the
   row shows it, and opening it to type a title fixes everything; making
   "untitled" match would also find every TODO with "untitled" in its
   description.
2. Match an empty title as the word "untitled" in search and the
   pickers (`Similar.words/1` and `Query`'s haystack; ≈2 core files plus
   unit tests).

### Q-054 — Should the History pane hide the uuid after a TODO's name? (shift 20261016-224001)
A link change writes the other TODO's title **and uuid** into the
history line, so the record survives a rename or delete (B-076's choice,
`todos.ex` `parent_label/2`). The details pane's History prints the line
as stored, so a user reads `Blocked by: + "Plan the cobalt expedition"
(91967b98-fbfa-4759-9748-0c39d4677370)` and `Parent: "A" (…uuid…) → top
level`: 38 characters of id the user can't use, and in a narrow pane the
cut eats them first, so it costs room before it costs words.
1. **(Recommended)** Keep storing it; the History *display* drops a
   trailing ` (<uuid>)` after a quoted name (one regex in the pane's
   history row, a spex reading the drawn line). Nothing in the memex
   changes.
2. Leave it as it is: the id is the honest record, and the user may want
   it to find a deleted TODO by hand.


### Q-055 — Should the delete/complete confirms recount while they ask? (B-321, shift 20261017-042001)
The confirms count a TODO's subtree once, when they open. If another memex
client adds a subtask meanwhile, "Delete all" (and "Complete all") still
takes it, because the store reads the subtree when it writes, but the
dialog said "It has 1 subtask." and the status line then reports "and 1
subtask" for two. (A late child under the plain 2-button Delete is now
moved up a level, B-319.) Options:
1. **(Recommended)** The confirm recounts its lines live while open, for
   the same TODO, and keeps its button set: "It has 1 subtask." becomes
   "It has 2 subtasks." before you press; the status line uses the count
   at the press. A 2-button confirm stays 2-button (B-319 keeps late
   children safe), so a button never changes under the cursor.
2. Act only on what was counted: Delete all / Complete all take the
   subtree as it was when the dialog opened, and a late child is moved up
   a level (delete) or left open (complete).
3. Keep it; fix only the status line's count.
Patch for 1 (≈30 lines, `confirm_delete.ex` only): subscribe to
`Sources.todos()` after the view; on its `:data` while open, rerun the
counts for `state.todo.uuid` and `rerender/2` when they change, keeping
`button_ids/1` keyed on the count taken at open.

→ shift 20261018-234001: the complete confirm's **blockers** line has the
same staleness (B-431, S4): "It's blocked by 1 open TODO." stays after
another client finishes that blocker. Option 1's recount would cover it;
if it leaves no reason at all, say "Nothing blocks it now." rather than
close the dialog under the pointer.

### Q-056 — Put the blink-timer fix (B-340) in the next contrib bump, and avoid the re-inits app-side meanwhile? (B-340, shift 20261017-110001)
Every time the app hands a text field new params, contrib's `TextField`
re-runs `init/3` in the same process and starts another caret-blink timer
without stopping the last. The search field gets one per resize; the
details pane's "↳ make subtask of…" and "+ blocked by…" fields get one per
TODO you open. The stacked timers toggle the caret against each other, so
it shows only in brief slivers (measured: visible 8-23% of the time
instead of ~50%), and they never stop: each one re-pushes the field's
graph twice a second, so a long session gets slower. Options:
1. **(Recommended)** Both: the 6-line contrib patch in B-340 (cancel the
   old timer at the top of `init/3`) goes into the next contrib bump with
   B-338's; meanwhile a QA shift stops the app re-initing those three
   fields when nothing about them changed (keep their params stable and
   send size changes as `{:update_settings, %{frame: …}}`), with a spex
   that films the caret blinking after ten TODO opens.
2. Only the contrib patch, at the next bump; nothing app-side.
3. Only the app-side avoidance; leave contrib alone.
The app-side half fits the QA rules (2-3 files: `tools_bar.ex`,
`todo_details_pane.ex`), so a shift will start it unless you say
otherwise; the contrib half needs your bump.

→ shift 20261017-112001: the app-side half is done (B-340, spex 229,
checkpoint `a3e4171`): the search field and the pane's two pickers keep
one param and are sized in place, so opening TODOs and resizing no
longer add timers (27 flips in 2 s → 4-5). Still open: the contrib patch
(your bump), and the details editor's four fields, which still re-init
on a resize while editing.

### Q-057 — Put the date picker's "open upward" (B-229) in the next contrib bump? (B-229, shift 20261017-130001)
The New TODO dialog's Due calendar always opens downward, and the dialog
is centred, so in any window under about 975 px tall the calendar runs
past the window's bottom edge. At 1000×800 the last week is cut in half
and **Clear** can't be reached; at 1280×700 nothing after the 17th can be
pressed. (At the default 1680×1005 it just fits; the details pane's
calendars are fine down to about 645 px.) Contrib's `DatePicker` has no
way to open upward, so the app can't fix it on its own. Options:
1. **(Recommended)** Add a `direction: :down | :up` option to contrib's
   `DatePicker` in the next bump (with Q-056's B-340 and B-338), and have
   the dialog pass `:up` when the calendar wouldn't fit. Both halves are
   written: `qa/patches/B-229-datepicker-direction.diff` (contrib, default
   `:down`, so nothing else moves) and `qa/patches/B-229-dialog-due-up.diff`
   (the app, 9 lines). A QA shift applies the app half and writes its
   spex the shift after the bump lands.
2. Meanwhile, app-side only: anchor the dialog near the top of a short
   window instead of centring it. That fixes 1000×800 but not 1280×700
   (the panel plus the calendar need 764 px), and moves the dialog at
   common window sizes.
3. Leave it: create first, then set or clear Due in the details pane.

### Q-058 — A window 940-1060 wide and about 680-790 tall has no "+ blocked by…": give it a place, or say so? (C-19 pass 2, shift 20261017-135001)
B-317 gave "+ blocked by…" its own row above the foot when the foot is too
narrow (under 1060 px wide), but only when History is drawn too. In a
window under 1060 wide that is too short for History (under about 788
px) yet tall enough for the subtasks (over about 678), the pane shows its
Subtasks section, "+ add a subtask…", New subtask… and (from 940 wide)
"↳ make subtask of…", but no "+ blocked by…", and nothing says it is
hidden (History, beside it, says "history hidden: window too short").
B-317 noted this band as parked by design; I'm asking because the user
can't tell. Seen at 1040×700 (`qa/.runtime/shots/20261017-135558-b1040x700.png`):
right of Delete is 150 px, under the 160 a useful field needs. Removing a
link (the × in "Blocked by") still works there; only adding is lost.
Options:
1. **(Recommended)** From 940 to 1060 wide, put "+ blocked by…" in the
   Subtasks section's right-hand column, under "↳ make subtask of…"
   (which already sits there at these widths, B-191), its candidates
   opening upward like the foot field's. Under 940, add a muted note
   beside "history hidden…": "blocked by…: window too narrow". One file,
   `todo_details_pane.ex` (`blocker_pick_place/1` gains a third place); a
   spex at 1040×700 types "cobalt" and presses `:blocker_pick_0`.
2. Only the note, everywhere the field is parked, so it is never silent.
3. Leave it: a slightly wider or taller window shows the field.

### Q-059 — In a window about 560-674 tall, give "+ add a subtask…" the empty space the pane already has? (C-20, shift 20261017-151001)
Under about 674 px tall the pane's lower layout is `:hidden` (B-035): the
Subtasks section, "+ add a subtask…", New subtask… and "↳ make subtask
of…" all go, with "N subtasks hidden: window too short" on the
Description line. That was right for the subtask rows, which collided
with Status. But at 1280×600 about 110 px sit empty between the one-line
description box (bottom y≈420) and Complete/Edit/Delete (top y≈530)
(`qa/.runtime/shots/20261017-151509-c20-1280x600.png`), and the field row
needs about 42. So in a half-height laptop window a mouse user can't add
a subtask from the pane; the routes left are the New TODO dialog's "Make
subtask of…" and dragging a row onto a row. The note also says "subtasks
hidden" for a TODO that has none (it means the section).
Options:
1. **(Recommended)** A fourth `lower_layout/1` step, `:field_only`, from
   pane height ≈ 430 (window ≈ 560): no rows, but "+ add a subtask…" and
   New subtask… on their usual line above the buttons (and "↳ make
   subtask of…" from 1230 wide), with the note reading "N subtasks
   hidden" (or nothing when there are none). One file,
   `todo_details_pane.ex`; spex at 1280×600 types a subtask and presses
   Enter, asserting the child in the store.
2. Only the wording: "subtasks hidden" → "the Subtasks section needs a
   taller window" when the TODO has none.
3. Leave it: the dialog and the drag still make subtasks.

### Q-060 — A facet with a value it doesn't know: say so, or keep matching nothing silently? (C-07, shift 20261017-174001)
The moduledoc's rule is that a malformed token is free text: "a query bar
must never error at the user". So a near miss on a **known** facet
searches titles for the literal token and the list says only `No TODOs
match "priority:high"` / "esc or the x button clears the search". Probed
with `QueryLang.parse/1` (shift 20261017-174001): free text, matching
nothing, are `priority:high`, `priority:<3`, `priority:>8`, `priority:0`,
`due:tomorrow`, `due:<1w`, `due:>7d`, `due:<0d`, `date:this-week`,
`due:2026-10-1`, `has:subtask`, `has:tags`, `is:cancelled`,
`is:in_progress`, `is:closed`, `top:0`, `priority:<= 3` (a space). The
bar's suggestion popup lists the right values once `facet:` is typed,
but a value typed past it gets no word. (B-357, the same shape, was a
plain bug: what the cards print must parse. These are guesses at forms
the grammar never claimed.)
Options:
1. **(Recommended)** Keep them free text (nothing errors), but when the
   list is empty and the query holds a known facet with a value it
   didn't take, the empty state's second line says which and what it
   takes: `"high" isn't a priority value: 1-10, <=3, >=8, none`. A new
   `QueryLang.unknown_value/1` (first `{facet, value}` a known facet
   refused) and `empty_text/2` in `todo_list_pane.ex`; unit test plus a
   spex typing `priority:high` with real keys and reading the hint from
   `rendered_text_list()`. Two files.
2. Option 1, and also accept the likeliest aliases: `is:cancelled`,
   `has:subtask`/`has:tags`, `due:tomorrow`, `priority:<3`/`>8` (strict).
   More grammar to document and keep.
3. Leave it: the popup already shows the values.

### Q-061 — "+ add a filter" offers 8 of the 12 facets: show all of them? (C-07, shift 20261017-181001)
After a completion the popup is one row, "+ add a filter" (Q-032, so a
query stays assemblable by mouse alone). Pressing it lists
`QueryLang.suggest(text, facets?: true)`, which `Enum.take(8)` cuts to
the first eight hints: tag, status, priority, due, planned, date, has,
is. **top:, newest:, oldest: and random: are never offered there**, so a
mouse-only user can't add `top:10` to `tag:home`; the Filter presets
("Top priority", "Newest 20"…) replace the query rather than add to it
(Q-052). Typed, "to"/"ne"/"ol"/"ra" do find them (B-354). By reading
only (`query_lang.ex` `suggest_fragment/2`); not yet shot on `:77`.
Options:
1. **(Recommended)** Let the "+ add a filter" press (and the empty bar)
   list all 12; the cap stays 8 for a typed fragment, where at most 4
   match anyway. 12 rows of ~28 px fit under the bar in any window
   over ~500 px tall; check 800×500. One file plus spex 241's sibling.
2. Keep 8 rows and make the popup wheel-scrollable.
3. Leave it: the four limit facets are for typists.

### Q-062 — A Planned date later than the Due date: say so? (C-06, shift 20261017-195001)
The pane's two pickers are independent: a TODO due Oct 20 can be planned
for Oct 25, and nothing anywhere says the plan misses the deadline. The
list and board cue show the Due date only (`Dates.cue/3` prefers due),
so the late plan is invisible outside the pane. Seen by hand in shift
20261017-192001; by reading `dates.ex` and the pane's `pickers/4` now.
A plan after the deadline is almost always a slip (picked the wrong
month), though "do it after, it's a soft deadline" is possible. Options:
1. **(Recommended)** Keep both dates, and when Planned > Due, write a
   short warning-coloured note under the Planned picker ("after due
   Oct 20"), and log `Planned set to Oct 25 (after the due date)` on the
   status line. Nothing refused. One file plus a spex.
2. Refuse the pick: Planned after Due greys those days in the calendar
   (needs contrib: a `max:` on DatePicker), so it's an upstream change.
3. Leave it: the two dates mean different things and may disagree.

### Q-063 — Put the date picker's double-click fix (B-362) in the next contrib bump? (B-362, shift 20261017-195001)
A double-click on the details pane's **Due date** or **Planned** button,
or the New TODO dialog's **Due**, opens the calendar and the second press
shuts it at once: the button seems dead, as the menubar icons did before
B-156. Contrib's `DatePicker` takes every press through `request_input`,
captures on open and sends no "opened" event, so the app has nothing to
hold the second press with (the B-156 trick needs the host to see the
open). Options:
1. **(Recommended)** Add a 500 ms double-click window to `DatePicker` in
   the next bump, beside Q-056's B-340 and Q-057's B-229: a press on the
   button that soon after it opened keeps it open. The patch is
   `qa/patches/B-362-datepicker-double-click-open.diff` (contrib only, 5
   hunks, applies on top of B-229's; it also bounds the Clear hover, which
   lit for any pointer right of and below the calendar). Spex 249 is parked
   in `qa/patches/249_double_click_date_button_spex.exs`: red on the pin,
   green with the patch (run from a scratch copy, shift 20261017-195001).
2. Leave it: a single press works, and the calendar is one more press away.

### Q-064 — Should Filter → This week and This month hide done and cancelled TODOs, as Next 30 days does? (C-08 pass 3, shift 20261017-205001)
Three date presets, two rules. **Next 30 days** (`date:<30d`) lists open
work only (Q-017's ruling). **This week** (`date:this_week`) and **This
month** (`date:this_month`) list every TODO dated in the range, done and
cancelled included. Core probe, today's due date on three TODOs:
`date:this_week` and `date:this_month` → done, cancelled and open;
`date:<30d` → open only. So the week's finished and abandoned work sits
among what is left, and a cancelled TODO counts in "N matching". Q-019
ruled that the High priority preset means open work (`is:open
priority:<=8`). Options:
1. **(Recommended)** The presets mean open work, like High priority: write
   `is:open date:this_week` and `is:open date:this_month`
   (`lib/gui/components/tools_bar.ex` `preset_query/1`, two lines, plus
   spex 03/28's expectations). The `date:` facet itself stays literal, so
   typing `date:this_week` still shows everything dated this week, done
   included, for a look back.
2. Leave them: This week and This month are calendar-style views of
   everything dated there, finished work included.

### Q-065 — Should picking Filter → Random 20 again draw a new sample? (C-08 pass 3, shift 20261017-205001)
With 49 TODOs, Filter → Random 20 by mouse, then Filter → Random 20 again:
the same 20 rows, in the same order (`qa/.runtime/r1.txt` = `r2.txt`).
The store keeps its seed until the bar's words change (B-064: a write
must not reshuffle the sample), and a re-pick writes the same
`random:20`, so the second pick does nothing you can see. To get a new
sample today you pick another preset and come back, or edit the bar.
Options:
1. **(Recommended)** A re-pick of Random 20 (the menu's explicit "give me
   twenty") draws afresh; writes, ticks and edits still keep the sample
   (B-064). A store action such as `TodoStore.reshuffle/0` that only
   reseeds, called by the toolbar when the picked preset is the one in
   force (`tools_bar.ex`, `todo_store.ex`; one spex: pick twice, assert
   the uuids differ — 20 of 49 repeat by chance about once in 10^13).
2. Leave it: the sample holds until the query changes, and a re-pick is a
   no-op like re-picking any other preset.

### Q-066 — Should a subtask be allowed to wait on its own parent? (C-02 pass 3, shift 20261017-224002)
On `:77`: "Fix the leaking tap", "+ blocked by…" → "Plan the cobalt
expedition" (Enter), then "make subtask of…" → the same TODO (Enter). Both
are accepted: the row sits under cobalt saying "waiting on 1", and the
pane shows "↳ Plan the cobalt expedition" and "Blocked by Plan the cobalt
expedition" (`qa/.runtime/shots/20261017-225944-pp-held-enter.png`). The
two links pull opposite ways: the subtask can't start until its parent is
done, and the parent's Complete asks about its open subtask first (B-369),
so whichever you finish first, a confirm says the other is in the way.
The store refuses a blocked-by loop (U-011) and a parent loop, but nothing
checks the pair across kinds (read, not traced in full); the other order
(parent first, then blocker) was not tried. Nothing is lost, and the
confirms were read, not driven, on this pair.
Options:
1. **(Recommended)** Refuse it, both ways, the way a loop is refused: the
   picker lists the TODO but a pick says why ("Plan the cobalt expedition
   is this TODO's parent"), beside `Core.Blockers.would_loop?/3` (an
   ancestor as blocker) and `Core.Subtasks` (a blocker as parent);
   another client's pair is left as it is. Waiting on one of your own
   subtasks stays allowed (it says what the parent already implies).
2. Allow it, as today: a "plan, then do" parent is a way some people
   work, and the confirms already explain each finish.

### Q-067 — Should Backspace in an empty Tags field remove the last chip? (C-04 pass 3, shift 20261018-000001)
A chosen label can only be removed with the mouse, by its chip's ×, in
the New TODO dialog and in the details editor. Backspace in an empty
Tags field does nothing (held Backspace "stops at the chips", shift
20261014-110001), and no key reaches a chip, so a keyboard-only user
can add a label but never take one back off (read in
`TagEditor`: only `{:tag_remove, tag}` presses call `remove/2`). TodoMe
is mouse-first, so this is low priority. Mail clients and GitHub's label
pickers remove the last chip on Backspace in an empty field.
Related, seen on `:77` the same shift: in a short window a label behind
"+N more" (non-clickable by design, B-019) can't be removed by mouse
either, except by removing visible chips until it comes in (800×500,
13 labels: the dialog draws 7 and "+6 more", the editor 6 and "+7
more"; × on a visible chip in the dialog brings the next one in, and
nothing is lost). Option 1 would reach it.
Options:
1. **(Recommended)** Backspace in an **empty** Tags field lights the last
   chosen chip; a second Backspace removes it, any other key unlights it.
   Two presses, so a held Backspace that empties the field can't also eat
   a label. When the last chip is hidden behind "+N more" (a short
   window), it removes the newest chip anyway and the status line names
   it, since the chip can't be seen.
2. One Backspace removes the last chip at once (quicker, but a held
   Backspace clears the field and then every label).
3. Leave it mouse-only.

### Q-068 — Should a picker find a very short title, or one made only of short words, when you type all of it? (B-376, shift 20261018-010001)
The pickers ("+ blocked by…", "↳ make subtask of…", `[[`) wait for three
characters and then match words, leaving out common short words ("the",
"to", "is", "it", "on", "me"…) so "call the" doesn't list every "… the …"
TODO. B-376 lets a query with no letters at all ("???", "☕☕☕") match as
plain text. Two kinds of title still can't be listed by any query:
- a title of one or two characters: "☕", "Go", or a two-character CJK
  word such as "買物" (it is a whole word, but under the 3-character gate);
- a title made only of those short words: "Is it on?", "Me", "To do it"
  (it has no word that is allowed to match).
Such a TODO can't be a blocker (no other route), or a parent except by
dragging. Typing the whole title doesn't help today.
Options:
1. **(Recommended)** A query that is the **whole title** (the same words,
   ignoring case and punctuation; the same text for a title with none)
   always lists that TODO first, whatever its length or its words. The
   three-character gate stays for everything else, so one letter still
   lists nothing until it is the whole of some title. Five small places:
   `Core.Similar.picker_titles/3` and the gates in `todo_details_pane.ex`
   (~2996, ~3002, ~3082) and `new_todo_dialog.ex` (~1531).
2. Lower the gate to one character for scripts without spaces (CJK) only.
3. Leave it: retitling the TODO is the workaround.

### Q-069 — Should a press on the details pane's description (or title) open the editor there? (C-05 pass 2, mouse-first, shift 20261018-010001)
With a TODO open, its description sits in a dark inset box that looks
like a text field, but a press on it does nothing: the keyboard stays
with the list (`focus: :list`), so a person who clicks it and starts
typing runs list shortcuts instead. Tried on `:77`: a press at the end of
"drive the UI, assert the store", then ` see [[???` typed: the space
ticked the TODO **Done**, `e` opened the editor, and the rest landed in
the title ("Write TodoMe spexe [[???"). Nothing was lost after Esc, but
the TODO stayed Done. The only ways in are the Edit button and `e`, and a
long description's own hint says "+ N more lines (e to edit)", a key, in
a mouse-first app. The title has the same look and the same silence.
Options:
1. **(Recommended)** A press on the viewer's description opens the editor
   with the keyboard in the description, caret at the end (at the pressed
   point if the TextField can take it); a press on the title does the same
   for the title. The hint reads "+ N more lines (click to edit)".
2. Only a double-click opens the editor (a stray press stays harmless, but
   nothing says so).
3. Leave it: Edit and `e` are the routes; draw the viewer's description
   without the field-like inset so it doesn't invite a press.

### Q-074 — Should the other routes into a Done parent warn, as the drag does (Q-040)? (B-432's lead, shift 20261019-003001)
Core (details pane, subtasks), low stakes. Q-040's answer made a **drag**
warn before the release: held over a Done row the note reads "drop: its
parent is done" ("… cancelled" over a Cancelled one). Every other route
that puts an open TODO under a finished one says nothing:
- the pane's **"↳ make subtask of…"** picker lists "Shipped it" like any
  other row; a click files "Water the plants" (In progress) under it, and
  the line reads only `Moved "Water the plants" under "Shipped it"`
  (`qa reset`, open Water, press (1380, 791), type `Ship`, press the row:
  `qa/.runtime/shots/20261019-003212-s298_mso.png`, `…-003219-s298_mso_after.png`);
- the done parent's own **"+ add a subtask…"** (type `Kid`, Enter) adds an
  open "Kid" under "Shipped it" with no line at all;
- **"New subtask…"** on a Done TODO: the dialog's heading reads only "↳
  Cancelled thing" and Ctrl+Enter says `Created "Late kid" as a subtask of
  "Cancelled thing"` (`…/shots/20261019-003440-s298_newsub.png`). The
  New TODO dialog's "Make subtask of…" field is presumably the same (not
  driven).
The parent stays Done with "0/2"; nothing is lost and the "↳ Shipped it ×"
undoes a move.
1. **(Recommended)** Warn before the pick, as the drag does: a Done or
   Cancelled candidate in both "make subtask of…" pickers reads "Shipped
   it · done" (dimmed, as its list row is), and the status line after a
   pick or a "+ add a subtask…" under a finished parent appends "; its
   parent is done". No confirm. About two files (`todo_details_pane.ex`,
   `new_todo_dialog.ex`) plus a spex.
2. Only the status line after the fact ("…; its parent is done"), no mark
   in the pickers.
3. Leave it: Q-040 was about the drag, whose note is the only place a
   person can't otherwise see where the TODO is going; the picker names
   the parent, and the list row shows it dimmed with ✓.


### Q-075 — Should closing the window with an unsaved draft ask first? (B-434, shift 20261019-005001)
Core (the details editor, the New TODO dialog), lost input. Today the
window's × quits TodoMe at once (`on_close: :stop_system`). With the
details editor holding an edit, a half-typed "+ add a subtask…", or the
New TODO dialog holding a title, that text is gone and nothing said so
(B-434 has the repro). Every write you *finished* before the close is
kept, even at 1049 TODOs.
1. **(Recommended)** Ask, only when something is unsaved: the close is
   held and a small confirm reads "Quit TodoMe? Your edit to "Water the
   plants" isn't saved." with **Keep editing** (Enter, Esc) and **Quit
   anyway**. A second × while it asks quits, so the window can always be
   shut. With nothing unsaved the × quits at once, as now. App-side: an
   `on_close` callback (the driver allows `:cancel`), a `ViewStore` flag
   for the dialog's draft beside `pane_unsaved?`, and the confirm; about
   five files plus a spex driving the real close (`qa/lib/xclose.py`).
2. Save on close: the editor's draft is saved and a dialog's title
   created, then quit. No question, but it writes things you may have
   been about to throw away (a half-typed title becomes a TODO).
3. Leave it: a close is deliberate, and a draft is component-local by
   AGENTS.md. Document it in DEVIATIONS.md.

### Q-076 — Invisible characters that *do* something (a joiner, a direction mark, a soft hyphen): drop them on paste too? (B-449, shift 20261019-055001)
Core (titles, descriptions, search), low stakes. Since B-449 a paste drops
the three invisible characters that do nothing here (zero-width space,
word joiner, BOM), and search ignores every invisible format character on
both sides. Still kept, from a paste or another client: a zero-width
joiner (U+200D, glues emoji like a family into one picture), a
zero-width non-joiner (U+200C, needed in Persian words), the direction
marks and overrides (U+200E/F, U+202A-E, U+2066-9, which flip the order
other apps draw a line in), and the soft hyphen (U+00AD). The UI font has
no glyph for any but the soft hyphen, so each draws a **box** in every
view; the font has a soft-hyphen glyph, so it probably draws a "-"
mid-word (not yet seen on screen). Other memex
clients may draw them properly, so dropping them changes what they show.
1. **(Recommended)** Keep them stored, but don't draw them: list rows,
   cards and the pane's viewer skip invisible format characters when they
   draw (one helper beside `Validate.printable/1`, used where titles are
   drawn). The text fields (contrib) still show a box while editing.
   About 4 files plus a spex reading `rendered_text_list()`.
2. Drop them on paste as well (one character class in
   `Validate.printable/1`; a unit test changes). Simple, but a pasted
   emoji family becomes three faces and a Persian word loses its
   non-joiner, for every client.
3. Leave it: boxes are honest about a character the font can't draw.

## Resolved

Answered questions already acted on. (Earlier answered ones are still in *Open*, each with its `→`/bug status in BUGS.md.)

### Q-077 — Should the list's highlight go back to its TODO when a search that hid it widens again? (shift 20261019-072001)
Core (list + search), keyboard-leaning, low stakes. With the pane closed,
a search that hides the highlighted TODO moves the highlight to the first
match (B-123's rule). Typed letter by letter, a query passes through
narrower states than the one meant: `tag:` from "Water the plants"
hides Water at `ta` (only "Tag probe" has it), so the highlight lands on
Tag probe and stays there when `tag:` shows all 10 rows again. On the
fixture, from "Old idea": `/`, `tag:`, Esc, Esc leaves the search empty
and the highlight on "Water the plants" (`qa todos`, checked). Nothing is
lost; a mouse user re-clicks.
1. **(Recommended)** Remember the TODO the highlight was on when the
   search **started** (search went from "" to non-empty); while the
   search runs, put the highlight back on it whenever it is visible
   again, and on clearing the search. Store-only (`todo_store.ex`, the
   cursor reconcile), one spex typing `tag:` with real keys.
2. Leave it: the highlight follows the narrowest state it passed through
   (common in file managers and pickers).

### Q-017 — Should `due:<7d` include overdue TODOs? (B-062)
The two `<` forms of a date facet disagree about the past. `due:<2026-10-20`
(a cutoff a week out) matches everything due before it, overdue and done
included. `due:<7d`, the form the bar's own hint teaches ("try … due:<7d"),
matches only today through today+7: an overdue TODO, the one most in need
of doing, is dropped. Both read "due in under a week". `<7d` also includes
day 7 itself (the range is inclusive), so it means "≤ 7 days". This is
pinned by `test/core/query_lang_test.exs:87`, so it was a choice, not a
slip. Options:
1. **(Recommended)** `<Nd` means "due before today+N, not done": overdue
   open TODOs included, terminal ones out (as `due:overdue` does), and day N
   excluded so `<` is strict. In `lib/core/query_lang.ex` `matches?/3`
   `{:within_days, n}` → `Date.compare(date, Date.add(today, n)) == :lt and
   not terminal?(tidbit)`; the unit test's expectation becomes `["past",
   "soon", "today"]`. Check first that no Filter preset relies on `<7d`
   excluding the overdue (grep `<7d` in `lib/`).
2. Keep `<Nd` as "the next N days" and rename it in the hint and popup
   ("next 7 days"), so nobody reads it as "before".

ANSWER: (2026-10-13, interactive) Option 1. `<Nd` means due before today+N,
strict, overdue open TODOs included, terminal ones excluded. Check the
Filter presets first.

→ done, shift 20261013-202001: B-062 fixed as option 1 (`lib/core/query_lang.ex`, unit test, spex 28; DEVIATIONS 2026-10-13). Filter → "Next 30 days" (`date:<30d`) checked: it now lists the overdue open TODO and drops a done one in the window. `<ISO>` unchanged.

### Q-018 — Should `date:` (and This week / This month) count a TODO planned for the range, even when it is due later?
`date:` and the date presets read the *action date*: the due date, and the
planned date only when there is no due date (PR-DATE-03, `Dates.action_date/1`).
The bar's hint calls it "due-or-planned", which reads as "either". Shift
20261013-154001, fixture, `Pay the electricity bill` due Sun 2026-10-18 and
**planned today** (2026-10-13):
- `planned:today` → the bill and `Write TodoMe spex`;
- `date:today` → only `Write TodoMe spex`;
- Filter → This week (`date:this_week`, Sun 11 – Sat 17) → only `Write
  TodoMe spex`. The TODO the user planned for *today* is missing from
  "This week", because its due date falls on the Sunday after.
Overdue is fine either way (`date:overdue` and `is:overdue` agree: due
wins). Options:
1. **(Recommended)** `date:` ranges (`today`, `this_week`, `this_month`,
   `<Nd`, `<ISO`) match when **either** date is in the range; `overdue` and
   `none` keep the action date. In `lib/core/query_lang.ex` `matches?/3`
   for `{:date, :date, cond}`, test both `field_date(t, :due)` and
   `field_date(t, :planned)` for the range conditions; the This week/This
   month presets go through `date:` already (`tools_bar.ex` preset_query),
   and `Query.in_range/2` (the no-search path) would get the same rule. Unit
   test: due next week + planned today → in `date:today`.
2. Keep "due, else planned" (PR-DATE-03 as written) and reword the hint to
   "due (else planned) + this_week/month".

ANSWER: (2026-10-13, interactive) Option 1. A date range matches when either
date falls inside it; `overdue` and `none` keep the action date. Apply the
same rule to `Query.in_range/2`, and note the change to PR-DATE-03 in
DEVIATIONS.md.

→ done, shift 20261013-202001: B-078 fixed as option 1 (`query_lang.ex` `date:` ranges and `Query.in_range/2` test both dates; overdue/none unchanged; units + spex 28; DEVIATIONS notes PR-DATE-03).

### Q-012 — Drop the legacy `meta["status"]` fallback? (B-050)
The card, the Active/Done/Cancelled filters and the sort read
`meta["status"]` when the `status` column is nil; the details pane, board
and toggle read only the column. memelex's migration `20260816000001`
already copied every canonical meta status into the column (and left
"pending" as untriaged), so a nil column beside a canonical meta value now
means "cleared since", and the fallback resurrects it: setting a migrated
Done TODO to Untriaged (dropdown since B-049, or Space) leaves the card
ticked "Done" and the Done filter still listing it.
1. **(Recommended)** Read the column only, as DEVIATIONS 2026-08-16 says:
   `Colors.effective_status/1` → `tidbit.status`; `Query.status/1` likewise,
   and drop the retired "pending"/"unknown" from `:active`
   (`lib/core/query.ex:14`). Update `colors_test.exs:12-14`,
   `query_test.exs:58-64` and the `kanban_test.exs:65` comment. 4-5 files,
   no data written; legacy non-canonical values ("pending") become
   Untriaged, matching memelex.
2. Keep the fallback for display, but when TodoMe writes a status also set
   `meta["status"]` to nil (`merge_meta`). Fixes the resurrection, but writes
   legacy meta, which DEVIATIONS 2026-08-15 says the facade never does.
3. Leave it.

ANSWER: (2026-10-13, interactive) Option 1. Read the `status` column only, and
drop the `meta["status"]` fallback and the retired "pending"/"unknown".

→ done, shift 20261013-202001: B-050 fixed as option 1 (`colors.ex`, `query.ex`; units + spex 08; no data written).

### Q-070 — Should Enter in the details editor's title save, as it creates in the New TODO dialog? (C-05 pass 2, keyboard only, shift 20261018-053001)
In the New TODO dialog, Enter in the title creates the TODO (B-147). In the
details editor (`e`), Enter in the title does nothing at all: no save, no
newline, the caret stays put (`qa/.runtime/shots/20261018-054745-s258-enter.png`,
1000×800: typed `Q`, Enter, `W` → title `…expeditionQW`, still editing).
Only Ctrl+S or the Save button saves. Nothing is lost, so this is a
consistency question, not a bug; and TodoMe is mouse-first, so it is low
priority.
1. **(Recommended)** Enter in the editor's title saves, exactly as Ctrl+S
   does (a blank title refused as today). The description keeps Enter as a
   newline. The status bar's `ctrl+s save` would read `enter/ctrl+s save`
   while the title has the keyboard.
2. Enter in the title moves to the description (as Tab does).
3. Leave it: Ctrl+S and Save are enough.

### Q-071 — `-word` and `#label` in the bar: keep them as literal text, or make them mean "not" and "tag"? (C-07 pass 3, shift 20261018-060001)
The language has no negation and no `#` form, so both are plain free
text (`QueryLang.parse/1`, probed shift 20261018-060001): `-water` and
`-tag:home` search titles and descriptions for the literal `-water` /
`-tag:home` and so match nothing, and `#home` matches only a title or
description that holds `#home`, not a TODO *labelled* home. Free text
never searches labels at all: `home` alone doesn't find a TODO tagged
home unless its title says so (the moduledoc's "titles and
descriptions"). Many apps read `-x` as "not x" and `#x` as a label, so a
user trying either gets an empty list and only `No TODOs match "-water"`.
Nothing errors and nothing is lost; the popup does offer `tag:`.
1. **(Recommended)** Add both, as small grammar: a leading `-` negates
   the term after it (`-water`, `-tag:home`, `-is:done`; a lone `-` stays
   text), and `#label` means `tag:label` (exact, as `tag:` is; `#` alone
   or `##` stays text). Labels that themselves start with `#` (`#urgent`,
   seen on the fixture) stay reachable by `tag:#urgent` and the popup. One
   core file (`query_lang.ex`: `token/1`, `apply/4`, the moduledoc
   grammar, two facet hints) plus unit tests and a spex typing `-water`
   and `#home` with real keys. A Filter preset's query is unaffected.
2. Only `-` (negation); `#` stays text, since labels here can hold `#`.
3. Leave them as text, and fold them into Q-060's hint: when the list is
   empty and the query has a `-` or `#` word, the empty state's second
   line says `"-" and "#" are plain text here; use tag:…`.

### Q-072 — Should a week plan count as "planned today" on every day of its week, not only its Sunday? (P2-07 pass 2, shift 20261018-130001)
A legacy week plan (`planned_date: %{"the_week_beginning_on" => Sunday}`,
written by older memex clients; TodoMe only reads them) covers Sunday to
Saturday for This week and This month (QA B-365), and is late only once
its week is over (B-268). But `date:today` and `planned:today` compare
only its Sunday, so it is "planned today" on its Sunday and on no other
day of its week, and `planned:2026-10-20` (a Tuesday of the week of
2026-10-18) misses it. By reading `query_lang.ex` (`matches?/3`'s
`:today` and `{:on, day}` branches) and a unit test in a `/tmp` copy:
red on today's code. Today, Sunday 2026-10-18, is the one day of the
week on which `date:today` lists a "week of 2026-10-18" plan. So whether
it shows depends on the weekday. Nothing errors and no data is at risk.
`<Nd` and `<YYYY-MM-DD` already compare the span's first day, which is
right for "before". The row reads "planned week of 2026-10-18" whatever
the day. Related, peripheral, a sibling's: the calendar draws no dot
for a week plan at all (calendex `Entry.from_meta/4`'s `to_date/1` reads
only an ISO string, and a week plan is a map), so option 1 would not
make the calendar disagree any more than it does now.
1. **(Recommended)** Count it on each of its days, as B-365 does for the
   ranges: `date:today`, `planned:today` and `planned:<a day in the
   week>` all hold it all week. One core file (`query_lang.ex`, two
   clauses) plus one unit test. Ready and verified (red first, then
   `test/core` 269/269): `qa/patches/q072_week_plan_day_match.patch`
   (`patch -p1` from the repo root).
2. Never: a week plan has no day, so `today` and an exact day never hold
   it, not even on its Sunday (This week / This month still do).
3. Leave it: Sunday only, as now.

### Q-073 — A letter typed while a menu or toolbar list is open: where should it go? (B-415, shift 20261018-170001)
Today any key but Esc shuts the open menu (or Filter/Sort/View list) and
then acts as if the menu had never been there (B-413's route): `n` opens
New TODO, `e` edits the cursor TODO, a plain letter does nothing. That is
also what happens when the menu was opened by a press that took the
keyboard **from the search box**: "wat" typed, the Filter box pressed,
then `r` gives search "wat" and the `r` is lost (by hand, shift 283), or `e` opens the editor
under the half-typed search. Esc and a press that dismiss it now hand
the box its keyboard back (B-415). The letter is harder than it looks:
the box takes text as a `:codepoint`, which the menu (or, for a toolbar
list, nobody focused) swallows; the bar re-sends only the `:key`, so
re-routing the letter means holding the codepoint too and re-sending
both after the box has its focus back. Not data loss; one keystroke.
1. **(Recommended)** Opened from the search box, a letter that shuts it
   is typed into the box ("watr"), as if the menu had not been opened;
   opened from the list, B-413's route as now. About one file
   (`tools_bar.ex`); needs a spex driving press, codepoint and release.
2. Type-ahead, as desktop combo boxes do: in an open Filter or Sort list
   a letter jumps to the first row starting with it; Enter picks it.
   A small feature, separate from where focus goes.
3. Leave it: any letter shuts the menu and acts on the list.
