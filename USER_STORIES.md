# User stories

Scenarios where somebody actually wants to get something done, driven as spex.
The existing twelve spex are feature-shaped — *does the filter filter?* — and
they pass while the app visibly misbehaves, because nothing exercises two
features in sequence. These are journey-shaped: each one is a sitting at the
desk, doing a piece of work, start to finish.

The rule for this phase: **every hiccup hit while writing a story stops the
story and gets fixed.** The story is not done when it is written, it is done
when it is green against an app that behaves.

Drafted 2026-08-30.

---

## Why journeys and not features

The two defects found by hand on 2026-08-24 were both invisible to the
feature suite, and both are of the same kind:

- The **New TODO button stopped responding to a second click** — one click
  worked, the next did nothing, no error in the log. No spex clicks it twice.
- **Spex 09 failed once in a full run and never again**, a
  `Scenic.Component.Button` dying with `reason: :shutdown` before it finished
  initialising. Only appears under suite ordering, i.e. only when something
  else has already happened.

Neither is a feature failing. Both are *state left behind by the previous
interaction*. A journey is the only shape of test that catches those.

---

## The stories

Each becomes one spex under `test/spex/todo_me/`, numbered from 20 so the
existing feature suite keeps its numbers.

### S1 — Monday morning triage
*"I have a pile of untriaged TODOs and I want to sort them out."*

Boot against a memex with a realistic backlog. Filter to **Needs triage**,
walk down with `j`/`k`, and give each of the first ten a priority and a status
from the details pane. Watch them leave the filter as they are triaged. Finish
with the untriaged count at zero.

Exercises: filter recompute *while mutating*, `Core.Cursor` re-resolution when
the row under the cursor leaves the visible set, the details pane surviving ten
consecutive selection changes, and the same dropdown opened ten times — which
is the shape that broke by hand.

### S2 — Capture a thought without losing your place
*"I'm halfway down a filtered list and I've just remembered something."*

Scroll deep into a long list with a filter and a sort applied. Press `n`,
create a TODO, come back. The filter, the sort, the scroll offset and the
cursor should all be where you left them, and the new TODO should appear where
the sort says it belongs — not at the top, not at the bottom.

Exercises: the dialog's full open→create→close lifecycle twice in a row, scroll
preservation across a store refresh, and the create → refresh → re-sort path.

### S3 — Plan the week
*"What am I doing, and when?"*

Set due and planned dates on several TODOs through the date pickers, then move
through **This week**, **Next 30 days** and **Overdue** and confirm each TODO
lands in the bucket its dates imply. Include one TODO with a deliberately
malformed date, which must behave as *missing* rather than raising.

Exercises: `DatePicker` (and the frame-pin trap that draws it at 0,0), the meta
date write path, the three date filters against a known clock.

### S4 — Work the board
*"I want to see this as columns and push things along."*

Switch to Kanban, move one TODO through every column with `<`/`>` and another
by clicking, switch back to list, and confirm the statuses stuck. Column counts
must stay honest the whole way.

Exercises: the mode switch, which is the renderizer's *category 1* — delete
every layer and rebuild — and the `board derives from all, list from visible`
invariant.

### S5 — Find it, fix it
*"There's a typo in one of these and I know one word of it."*

Search for a word that appears in a description, open the match, edit both
title and description, save with `Ctrl+S`, clear the search, and confirm the
edit persisted and the history timeline recorded it.

Exercises: search → open → edit → save → clear, and the timeline actually
gaining an entry.

### S6 — Finish things
*"Clearing the decks."*

Complete several TODOs with `Space` from the list, reopen one, delete another
through the confirm dialog, then cancel a delete and confirm nothing happened.
After every one of those the cursor must land somewhere sensible.

Exercises: the documented cursor behaviour under deletion, the confirm dialog's
both paths, and the complete/reopen toggle.

### S7 — Resize and keep working
*"I moved the window."*

Drag the viewport through several sizes with the details pane open and a dialog
up, then keep using the app. Nothing orphaned, nothing drawn at `{0, 0}`.

Exercises: the renderizer's *category 2* — geometry-only, every layer survives
via `put_child(id, {:update_frame, frame})` — which is the case most likely to
be silently violated.

### S8 — A big, messy, real memex
*"This is my actual life, not nine seeded rows."*

Boot against a memex with a thousand TODOs including malformed dates, legacy
string priorities and missing fields. It must boot, stay responsive, and put
errors in the status bar rather than crash-looping.

Exercises: the `nothing at the Memelex boundary raises` invariant, and
performance under a load nobody has ever run this against.

---

## Infrastructure these need first

TodoMe has three spex helpers (`AppReset`, `MemexCase`, `ViewportResizer`).
quillex has thirteen, and three of them are the reason its suite catches things
ours cannot.

1. **`PerfMonitor`** — port from `quillex/lib/utils/perf_monitor.ex`. Hooks
   Scenic's `[:render, :start]` / `[:render, :finish]` telemetry for render
   time and wraps handlers with `measure/2` for handler time. Without it,
   "performant" is a feeling. With it, S8 gets hard budgets and a perf
   regression fails the suite instead of being noticed by eye. quillex's
   budgets — avg handler < 33ms, max handler < 500ms, avg render < 16.7ms —
   are a sane starting point.

2. **`Invariants.assert_invariants!/0`** — modelled on quillex's. Properties
   that must hold after *any* interaction, called as one line in every `then_`
   block so every scenario doubles as an invariant check. For TodoMe:
   - the cursor's uuid is in the visible set, or the visible set is empty
   - the scroll offset is within `[0, content_height - viewport_height]`
   - every rendered layer has a positive frame
   - the layer set on screen matches what `{mode, dialog}` implies — no
     orphans, no duplicates

3. **Rebuild-discipline tests — in ExUnit, not in spex.** The contract says a
   non-structural change must leave every layer alive and reframe it, never
   rebuild it. That is an implementation property, so it is tested as one:
   `Renderizer.layer_set/1` and `frames/1` are already pure functions, and
   `render/4` dispatches on them alone. A plain `test/gui/renderizer_test.exs`
   with no viewport can assert:

   - `layer_set/1` is unchanged by opening a dialog, opening the details pane,
     moving the cursor, changing the filter or typing — and changes *only* on
     list ↔ kanban.
   - `frames/1` changes on a resize and on the details pane opening, and on
     nothing else.
   - `render/4` returns the graph identically unchanged when neither differs.

   That pins the discipline at the only place it is decided, cheaply, with no
   window. Whether a PID survived is a consequence of those three, and the
   spex have no business knowing about PIDs.

## What the spex do and do not test

The spex are **product tests**. They exercise the app the way a person does
and assert what a person can see: what is on screen, what got stored, how long
it took. They do not assert PIDs, module names, graph internals or which
branch of the renderizer ran — those are implementation, and a product test
that knows them breaks every time the implementation improves.

Performance is explicitly *not* implementation: a slow app is a product
defect, so budgets belong in spex.

**Errors already fail a spex.** `fail_on_error_logs` defaults to `true` in
sexy_spex and no spex overrides it, so anything logging at `[error]` during a
scenario fails it — this is what caught the `Scenic.Component.Button` crash on
2026-08-24. New stories inherit it by saying nothing. Never pass
`fail_on_error_logs: false` to get a story green.

---

## The goal this phase is aiming at

**Solid, not complete.** Two different finish lines, and only one of them is
close:

- **Solid** — everything TodoMe already does works flawlessly. Professional
  components throughout, no `spare_parts`, no crash on any input, quillex
  patterns followed, every journey covered by a spex, zero logged errors
  across repeated full runs. This is the goal of this phase.
- **Complete** — the fifty Absent requirements in `PRODUCT_REQUIREMENTS.md`:
  calendar, reminders, recurring tasks, the links UI, sub-tasks, comments.
  That is weeks of product work and is not what "finished" means here.

### Exit criteria for solid

1. No `ScenicWidgets.SpareParts.*` left in `lib/`. The dropdown is replaced by
   `TodoMe.GUI.Widgets.Dropdown` (pure `draw/2`) and no component can die of
   an input clause it does not have.
2. **Three consecutive full spex runs with zero logged errors.** One green run
   proves nothing while a ~50% intermittent is live.
3. S1–S7 written and green.
4. `PerfMonitor` ported and S8 asserting hard budgets.
5. `test/gui/renderizer_test.exs` green — the rebuild discipline pinned.

### Honest pace

S1 and S2 each took roughly an hour including the hiccups they turned up, and
the dropdown replacement touches three components and six call sites. Six more
stories, the component work and the perf pass is several sessions at that
rate, not one. What is achievable in a day is criteria 1 and 2 — the crash and
the flake — which are also the two things that make the app feel broken.

---

## Order

The renderizer test first — it is small, pure, and pins the rule the rest of
the phase depends on. Then S1 — it is the densest, it covers the mutation-under-filter path where
the cursor logic lives, and it repeats the exact interaction that failed by
hand. Then S2 and S6, which are the other two that touch cursor and dialog
lifecycle. S7 next, because the geometry path is the one the renderizer test
polices from the other side. S3, S4, S5 are broader but shallower. S8 last: it needs
`PerfMonitor`, and its fixes will be different in kind — throughput, not
correctness.

---

## Where this got to — 2026-08-30

### Done

- `TodoMe.GUI.Widgets.Dropdown` and `TodoMe.GUI.Widgets.Button`, both pure
  `draw/2`. **All six dropdowns and all twelve buttons** are converted;
  `grep Scenic.Components.button lib/` and `grep LukesDropDown lib/` both find
  nothing outside the new widgets' own docs.
- The hover crash is gone by construction. A pure widget has no
  `handle_input/3`, so there is no clause for `:cursor_enter` to be missing.
- `Scenic.Component.Button` no longer appears in any failure. That whole class
  of "Scene exited or crashed before it was done initializing" is closed.
- `test/gui/renderizer_test.exs` (17) and `test/gui/dropdown_test.exs` (15).
  157 unit tests green.
- S1 and S2 written. **S2 reproduces the New TODO button defect** found by
  hand — it fails with "did not open the dialog on click 1 of 3".

### The rule this uncovered

Scenic keys a child component by its **position in the graph**. On
`push_graph` it sends `{:_update_, ...}` to children whose key survives and
stops the ones whose key vanished. So:

> **A child component must be drawn before any variable-length primitive
> content.**

The details pane drew its two `DatePicker`s after `TagsRow` and the tiles,
whose primitive counts follow the TODO's tags. Opening a TODO with a different
number of tags shifted the pickers' keys, so Scenic stopped and restarted them
— and a stop landing inside a start is the crash. The pickers now go in first,
right after the background. Their screen position comes from `translate:`, not
graph order, so nothing moved.

### Correction: components are fine, *churn* is not

An earlier draft of this section said the fix was to make `TextField` and
`DatePicker` pure too. That was wrong, and the reasoning was a bad
generalisation from two cases that had their own justifications — the dropdown
crashed on an input it had no clause for, and buttons hold no state so a
process bought nothing. `TextField` and `DatePicker` hold real state: text, a
cursor, a calendar month. Re-implementing that in the parent is a worse app,
not a better one.

Nothing is wrong with a Scenic component. What is wrong is **destroying and
recreating one**. There are exactly two ways that happens, and both are fixable
without touching the widgets:

1. **Its key shifts.** Fixed for the date pickers by drawing them before
   `TagsRow` and the tiles, whose primitive counts vary with the TODO.
2. **It is dropped from a pushed graph.** Both dialogs did this and no longer
   do — closed, each now draws *the same primitives in the same order*, offset
   off-screen, so its children are started once and live for the component's
   lifetime. Note this is **not** a group with a translate: that was tried and
   made it worse, because wrapping the content changes every key inside it.

### What is left

`TodoDetailsPane` still returns `Graph.build()` from three branches —
`render/1` when the pane has no width (`:334`), and `closed_or_missing/1` for
both the nothing-selected and the vanished-TODO cases (`:346`, `:347`). So its
two `DatePicker`s are destroyed every time the pane closes and rebuilt every
time it opens, which is the whole remaining source of

    Scene exited or crashed before it was done initializing.
    module: ScenicWidgets.DatePicker

The fix is the same parking the dialogs got, but it needs a small refactor
rather than a one-line edit: every branch — parked, missing, viewer, editor —
has to begin with the *same prefix* (background rect, then the two pickers) so
the pickers hold the same graph position in all four. Worth doing carefully
rather than at the end of a long session.

A `ScenicWidgets.TextField` in the tools bar is still dying occasionally too;
its key looks stable, so the likely cause is the root scene rebuilding the bar
on a `layer_set` change (a mode switch) while the field is initialising. Not
yet confirmed.
2. **A menu left open swallows the next click anywhere**, because its dismiss
   scrim is the whole screen. Correct for a menu; wrong when the menu was left
   open by something unrelated. The tools bar now closes its menu on a mode or
   dialog change and the details pane closes its own when the TODO changes, but
   S2 still loses its first click, so at least one path still leaves one open.
   Find it before writing S3.

Full suite sits at 12/14, and *which* two fail moves between runs — the
signature to grep for is `Scene exited or crashed before it was done
initializing`.

---

## The details pane refactor — attempted and reverted, 2026-08-30

The plan was sound on paper and wrong in practice. Written up so nobody
re-derives it and repeats it.

**What was tried.** `TodoDetailsPane` returned `Graph.build()` from three
branches, so its two `DatePicker`s were destroyed on every close and rebuilt on
every open. The fix was to give all four branches — zero-width, nothing
selected, missing TODO, viewer, editor — an identical three-primitive prefix
(background rect, then both pickers, parked off-screen when they should not
show), so the pickers would hold one graph position for the component's
lifetime and never be stopped.

**What happened.** The suite went from 12/14 to **1/14**, with hundreds of

    Scene exited or crashed before it was done initializing.
    module: ScenicWidgets.DatePicker

The pickers were being started and killed continuously rather than never.

**What was ruled out.** `DatePicker.validate/1` and `init/2` both accept a
`nil` `:selected` (`date_picker.ex:62-79`), so creating them with no TODO is
not the problem. All four branches were checked to emit the same prefix in the
same order.

**What is still unknown.** Why a component that now holds a *stable* graph
position is restarted more often than one that genuinely came and went. That
inverts the model the dialog fix was built on — and the dialog fix, on the same
reasoning, worked. Something about this pane differs, and until that difference
is understood the model is incomplete.

Reverted. `prefix/3` is kept and used by `viewer/2`, which is where the earlier
and *separately verified* fix lives: drawing the pickers before `TagsRow` and
the tiles so a differing tag count cannot shift their keys.

**Do not retry without first answering:** what is different between the
dialogs, where parking worked, and this pane, where it did not? Candidates
worth instrumenting: whether the root scene reframes the pane (`put_child`
`{:update_frame, _}`) on every open and close, and whether `CoalescedRender`'s
queued `:render_now` interacts badly with a child created during the render it
coalesced away.

---

## Cracked — 2026-08-30

**Three consecutive full runs: 14/14, zero init crashes, zero logged errors.**

### The root cause

`Scenic.Component.add_to_graph/3` — the call every widget's docs show — builds
a `{module, param}` pair, and `Scenic.Primitive.Component.validate/1` fills in
the missing third element itself:

    def validate({mod, param}) do
      name = @name_length |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)
      validate({mod, param, name})
    end

**A fresh random name on every call.** `Scenic.Scene` then matches running
children against a new graph *by that name*: `start_children` is every name it
has not seen, `stop_children` every running name the new graph lacks, and only
an exact match gets `{:_update_, param, opts}`.

So two structurally identical renders share no names at all, and **every full
graph rebuild stops every child component and starts a replacement**. When a
stop lands inside a start, Scenic logs `Scene exited or crashed before it was
done initializing`, `fail_on_error_logs` fails whichever spex was running, and
the failure looks like it belongs to that spex. It does not. It belongs to
whichever component happened to be rebuilding.

Proved rather than reasoned: two identical `DatePicker.add_to_graph/3` calls
produced names `4lvjx6FTpOjuepWohgVZNQ` and `GzIFjKxgz8JNnNSfLLHOmQ`.

### Why every earlier theory was wrong

- *"Keys follow graph position"* — no. Position is irrelevant; the name is in
  the primitive's data. This is why the details-pane prefix refactor made
  things **worse** (12/14 → 1/14): it added renders in the closed state, and
  every render was a full churn.
- *"An empty graph on close is the problem"* — only the extreme case. Any
  rebuild did it.
- *"Coalescing will fix it"* — `CoalescedRender` and quillex's "incremental
  updates are safe when no components are deleted" both reduce *how often* you
  rebuild. That lowers the odds without removing the cause.

### The fix

`TodoMe.GUI.NamedComponent.add/4` passes the three-tuple form with a name taken
from `opts[:id]`. Applied to every child component: the search field, both
dialog text fields, both date pickers, and all of the renderizer's own layers.
`main_pane` takes an explicit `name:` carrying the mode, because a name that
survives while the *module* changes would leave the old pane running.

The viewport now reports only stable names — `tools_bar`, `status_bar`,
`main_pane_list`, `details_pane`, `search_field`, `title_field`,
`description_field` — where it used to report random base64.

### Three real defects found along the way

1. **The New TODO button did nothing.** The tools bar opened the dialog on the
   button *press*; the dialog's scrim unparked under the cursor; the *release*
   of that same click landed on the scrim, which dismissed on release. The
   dialog opened and shut inside one click. Mouse only — which is why `n`
   always worked and no spex caught it. All dismiss scrims now act on the
   press, per `AGENTS.md`.
2. **The closed dialog drew two dropdowns over the list.** `dropdown_opts/2`
   recomputed `bounds` without the parking offset `render/1` applied, so those
   two controls stayed on screen while the rest of the dialog was parked.
   Invisible to every spex, because none of them asserts what is *absent*.
3. **The dialog and the details pane shared `:status_select`.** Since the
   dialog parks rather than disappearing, its controls are in the semantic
   table even when closed, so `click_element` could resolve either — a spex
   meaning the pane sometimes clicked a control parked at -20000. The dialog's
   are now `:dialog_status_select` / `:dialog_priority_select`.

### And one test-infrastructure defect

Every `assert Query.text_visible?(...)` was a race. The store is synchronous —
`wait_for_todos/2` returns once the commit lands — but the screen is
*eventually* consistent: the panes are separate processes that receive the
snapshot, rebuild, and `push_graph`, and only then does the text reach the
script table. Asserting on the store and then the screen in one breath fails a
few times in a hundred and passes the moment anything slows the loop — it
passed as soon as a log line was added to find it. All 42 call sites now go
through `AppReset.wait_for_text?/2` or `wait_for_no_text?/2`.

### Notes for scenic_mcp

Two limitations worth fixing upstream, both hit while debugging this:

- `click_element` resolves ids through a table that holds only atoms, so a
  primitive with a tuple id — `{:dropdown_option, :filter_select, 3}` — cannot
  be clicked by id even though `find_clickable` lists it.
- `find_clickable` reports **component-local** bounds while `click_element`
  returns **screen** coordinates. Neither is usable alone for "click the thing
  called X inside component Y", which is why `AppReset.choose_option!/2` still
  computes the option's position from the control's screen point.
- The first screenshot after a window opens comes back all black; the second
  is correct. Worth a settle inside `take_screenshot`.

---

## Manual QA round one — all three findings fixed, 2026-08-30

Suite is now 15 spex; three consecutive runs 15/15, zero init crashes, zero
logged errors.

1. **Priority sort inverted (third occurrence).** "High first" now sorts
   ascending — P1 ("now") at the top, unprioritised last. The bug survived two
   earlier passes because the unit test and the spex both enshrined the
   inverted order; both now carry comments naming the convention (*lower
   number = more urgent*) and its provenance so a fourth flip has to argue
   with the paper trail. `Core.Sort`, `test/core/sort_test.exs`,
   `03_filter_sort_spex`.
2. **Sorting/filtering/searching now resets the scroll.** The old offset is
   usually still *valid* after a re-sort, so clamping never caught it; the
   list pane resets to the top whenever the query changes. Spex: "changing
   the sort resets the scroll" (03).
3. **Kanban columns scroll.** Per-column wheel scrolling, component-local
   offsets, clamped to content. Found `Widgex.Frame` refuses negative pins
   (`Coordinates.new/1` guards `x >= 0`), so the scroll moves a *group* — a
   card pinned above the fold crashes the pane, which restarts with its
   scroll forgotten and presents as "the wheel only moves one step".
4. **Kanban drag-and-drop.** Press starts a candidate; the release decides —
   no movement is the old click (select + open), movement over a column is a
   drop that sets the card's status through the same `TodoStore.set_status/2`
   commit every other pane sees. Ghost card follows the cursor; target column
   highlights. Spex 22 covers scroll, drag, and click-still-works.

**Spex-writing lesson, twice-paid:** never locate a board card by seed order —
the column orders itself. Choose by drawn geometry (`card_top!/1` over the
semantic table). Text presence cannot test scrolling either: the script table
holds clipped primitives, so `wait_for_text?` is true for a card 1500px below
the fold. Geometry assertions are the only honest ones for scroll.

`CALENDAR_PROPOSAL.md` (research agent, same day) designs the embeddable
calendar — `Calendex`, quillex-pattern, month grid as 42 pure primitives —
with M1 being a TodoMe third view mode. Its sharpest finding: the same month
grid exists three times in the constellation and has already drifted
(`DatePicker`'s month-prev skips February). Decision needed on `meta` dates
vs ISO date tags before M1 — the calendar API currently returns zero TodoMe
TODOs.

---

## QA round three, and the calendar lands — 2026-08-30

Suite now 17 spex; two consecutive runs 17/17, zero init crashes, zero
logged errors; 157 unit tests; calendex's own 16.

### Hand-QA first, spex second — the round that proved the rule

Every fix in this round was reproduced live before a line changed, and two of
its defects were things no id-based assertion could see:

1. **Clicking the dialog's description box closed the dialog.** The scrim
   runs under the panel and `ModalShell.panel/4` carries no `input:`, so the
   press fell through. Both dialog scrims now ignore presses inside their
   panel. (The description field still *received* those clicks — TextField
   requests input non-positionally — which made the bug look impossible.)
2. **The details pane's date pickers were invisible and, once restored,
   under the description box.** A leftover from the graph-position-keys era
   put them first in the graph; with names carrying identity they now draw
   last in every branch, parked when hidden, so an open calendar sits on top.
3. **The blink sped up per dialog open.** Scenic's `{:_update_, ...}` default
   re-runs `init` on components with no `handle_update/3`; TextField had
   none, so each update added a blink timer and reset the text. Patched in
   deps (`handle_update` no-op) — NEEDS UPSTREAMING. Exposed a latent bug in
   turn: the dialog relied on that accidental re-init to clear abandoned
   drafts, and now clears its fields explicitly on open.
4. **DatePicker (deps, all NEED UPSTREAMING):** dropdown was too short for
   six-week months, leaving the last row unclickable — found by the spex
   clicking "today" on Aug 30, which my hand-QA had missed by clicking a
   mid-month day; `display_month` was never normalised to a month boundary,
   so a selected date skewed the whole grid against its own header and click
   arithmetic; month-prev used `Date.add(-30)`, which skips February.

### Calendex is real

`~/workbench/calendex`: `Core.Grid` (the one correct month grid — six
Sunday-first weeks, exact month nav, 16 boundary tests), `Core.Entry` (reads
BOTH date spellings — meta and ISO tags — per the loose-coupling decision),
`GUI.MonthPane` (pure `draw/2`, day cells as id-carrying rects, no child
components by construction). TodoMe embeds it: `c` toggles the calendar view
(`CalendarPane`), day click → day panel → entry click → details pane. TodoMe
also became a proper date *producer*: `set_due_date`/`set_planned_date` now
apply the ISO tag alongside the meta write, so tag-reading consumers
(`Memelex.My.Calendar`) see TodoMe's dates too.

Deps patches pending upstream to scenic-widget-contrib: TextField
`handle_update/3`; DatePicker height 300, `display_month` normalisation,
exact month navigation. All marked `PATCHED ... NEEDS UPSTREAMING` in
`deps/scenic_widget_contrib/`. They survive until a `mix deps.get` refetch.

---

## The scrollbar, and a driver bug — 2026-08-30

Suite now 18 spex; two consecutive runs 18/18, zero errors.

### The list has a scrollbar now, and the story of why it never did

The pane had ridden `Widgex.Scrollable` all along — state right, opacity 255,
`render_scrollbars` in the pipeline, Scenic's hit-test finding the thumb at
the right pixel — and not one bar pixel ever painted. The QA that found it
went through four wrong theories (style support, semantic-table gaps,
window-smaller-than-viewport, and one embarrassing hour of sampling
screen y where pane-local y was drawn — the +108 chrome offset) before a
probe-rect bisect proved it:

> **scenic_driver_local leaks a scissored group's clip onto every LATER
> SIBLING in the graph.** A rect drawn after `scrollable_group/5` never
> paints in the clipped-off lane; the identical rect drawn before it does.
> The scrollbars are exactly such later siblings. NEEDS UPSTREAMING (driver).

Workaround in `deps/scenic_widget_contrib` (also needs upstreaming): the
scrollbar group carries its own explicit scissor, which overrides the leak.

On top of that, the pane gained what it never had: **thumb dragging**
(capture on press, track-pixels→content-pixels over the thumb's travel) and
**track-press paging**, on the quillex/TextField pattern. Hovering the bar no
longer highlights the row underneath it. One trap for the file: a module
attribute is nil before the line that sets it — a helper placed above
`@scrollbar_inset 16` crash-looped the pane with `1681 - nil`.

Spex 25 pins all of it, using `row_owner_at/1` (Scenic's own hit-testing) as
the oracle — text presence cannot see scrolling, since the script table holds
clipped rows. Pixel assertions (`hover colour absent under the bar`) run
through `TodoMe.TestHelpers.Png`, a minimal pure-Elixir PNG decoder, because
the box has no image tooling.

### Filed next, from the same QA message

1. **Dropdown hover is broken twice over**: the open list does not highlight
   the hovered option, and rows *underneath* the list still hover. The
   dropdown should likely capture input while open (investigate quillex's
   patterns for this). The `Dropdown` widget already computes `hover` from
   scrim `:cursor_pos` — find out why the paint and the passthrough disagree.
2. **Labels/tags on New TODO, TiddlyWiki-style**: click into a tags field →
   all existing tags shown; typing narrows; enter adds, including brand-new
   tags. Due date and the rest of the metadata belong on that dialog too.
   The tag vocabulary can come from `TodoStore` (`all` tags across records);
   note `Memelex.My.TODOs.all(tagged: tag)` already exists for the filter
   side, and the calendar's date-tag convention means tag UI and dates
   interlock.

---

## Dropdown hover, and TiddlyWiki tags — 2026-08-30, late

Suite now 20 spex; two consecutive full runs 20/20, zero init crashes, zero
logged errors.

### Dropdown hover — the capture model (spex 26)

Both reported symptoms were one architectural gap. The old transparent scrim
never received `:cursor_pos` positionally (no hover highlight), and nothing
could stop the list pane's globally-requested input hovering the rows *under*
the open menu. The fix is the one the report suggested: while a list is open
its parent holds `capture_input([:cursor_pos, :cursor_button])` and resolves
everything by geometry (`Dropdown.option_at/2`, `over_control?/2`); capture
suppresses requested input elsewhere, which is exactly what an open menu owes
its surroundings. The scrim is gone; pressing a sibling control switches
menus in one click; every close path releases the capture (a leaked capture
eats every click in the app — spex 26 asserts the release by clicking a row
afterwards). Highlight and no-highlight are pixel assertions via `Png`.

### Tags + due date on New TODO — TiddlyWiki style (spex 27)

Type into the tags field and enter adds (new tags welcome); clicking into the
empty field offers the whole vocabulary; typing narrows; clicking a
suggestion adds; chips click-to-remove; a due-date picker joined the
priority/status row. Creation goes through the loose-coupling bargain in one
write: user tags + the ISO date tag + `meta.due_date` all land on the record
(`put_new_tags/2` in the facade; asserted in headless tests and spex 27).
Vocabulary comes lazily from the retained snapshot, minus `#TODO` and
ISO-date tags — a date is not a label.

### What the debugging bought, beyond the features

- **The dialog's panel guard vs the calendar**: the due picker's calendar
  hangs below the panel, and the guard read day-clicks in its lower weeks as
  click-outside — dismissing the whole dialog. The guard now carves out the
  picker's drop zone.
- **scenic_mcp text extraction is blind to re-pushed scenes** (upstream):
  `Query.rendered_text` parses only list-form scripts, so anything a scene
  draws after its first push — chips, suggestions, a picker's chosen date —
  never appears in it. Spexes must assert such content via pixels or records.
- **The window the WM grants varies run to run**, so screen coordinates
  computed from the viewport race the layout the dialog actually used. Spex
  27 derives the panel origin from the tag field's *registered* position,
  waits for it to be on-screen (the semantic table can lag a reopen, still
  holding the parked -20k origin), and clicks-until-focused with the field's
  focus border as confirmation — the reflex a human applies without noticing.
- **Debug shims must shim the catch-all too**: a temporary event-logging
  wrapper that renamed the specific clauses but missed `handle_event`'s
  fallback crashed the dialog on `{:focus_lost, :title_field}` and burned an
  hour on a bug that did not exist.

---

## The query bar and subtasks — 2026-08-31

Suite now 22 spex; two consecutive full runs 22/22, zero errors; 170 unit
tests. Design + decisions in `SEARCH_AND_SUBTASKS_PROPOSAL.md`.

### The query bar (spex 28, `Core.QueryLang`, 13 unit tests)

`facet:value` tokens AND together with free text: `tag: status: priority:
due:/planned:/date: has: is:` plus limit facets `top:/newest:/oldest:/
random:`. Malformed tokens degrade to free text. **The bar is the single
source of filtering truth**: choosing a preset writes its query into the bar
(filter resets to `:all`) — the dropdown became a menu of queries, answering
"what happens when the dropdown and the search box combine?" with "they no
longer do". Every preset is expressible in the language, by construction.
Editing a preset's query in place refilters live — presets teach.

### Subtasks (spex 29, `Core.Subtasks`, 3 unit tests)

Dual spelling, as decided: `meta["parent_uuid"]` (what TodoMe reads — one
scan over the in-memory collection) plus a `kind: "subtask_of"` link (the
graph truth; the kind is stored today, readable once memelex's hydrate is
patched upstream). Flat list: the `n/m` progress pill on parents and the
`↳ parent` badge on children are the whole hierarchy UI there; the details
pane's Subtasks section (flamelex's four-year placeholder) lists children
with working checkboxes, click-to-open, and an add field. Cycle guard at the
core (`would_cycle?/3`, bounded so corrupt data cannot hang it). The query
bar sees the relationship: `has:subtasks`, `is:subtask`.

### Bugs the ordering shook out

- **A closed dialog's fields stayed focused** — the parked title field kept
  receiving every keystroke in the app, and an enter meant for the subtask
  field *submitted the dead dialog's stale draft*, creating phantom TODOs.
  Fields are blurred on close now.
- **A click resolves against the pushed graph, not the store**: right after
  a reseed, a row click computed from the fresh store landed on a stale row
  still on screen — subtasks were typed into a deleted TODO. Journeys must
  wait for the screen to show the row (and assert the *right* record opened)
  before acting on it.
- Semantic-table coordinates for pane children are pane-local under some
  orderings and screen under others (scenic_mcp, upstream list); spex 29
  normalises by which side of the split the x falls on.

---

## Query-bar discoverability — 2026-08-31

22/22 twice, zero errors; 175 unit tests. From the report "it's not obvious
what possibilities we can use for our searches."

Three layers of visual feedback, cheapest first:

1. **A hint in the empty bar** — `search — try tag: status: due:<7d` in
   muted text, the first breadcrumb.
2. **A facet popup on focus** — click into the empty bar and all the facets
   appear, each with a one-line hint of its values (`priority:` — *3, <=3,
   >=8, none — low is urgent*). Typing narrows the facets by prefix.
3. **A value stage after the colon** — `tag:` offers the live tag
   vocabulary, `status:` the status list, dates their shorthands; clicking
   completes the token and re-opens the facet stage for the next one. A
   whole query is assemblable by mouse alone.

The engine is `Core.QueryLang.suggest/2` + `complete/2` — pure, 5 unit
tests — the GUI renders rows and inserts text, nothing more. Hints live
beside the facet names and are sized to the row (a clipped hint teaches
less than a short one).

Two mechanics worth remembering:
- The popup's visibility gate is `view.focus == :search`, and the
  focus_gained rerender **races the view snapshot** — the toolbar now
  rerenders on any focus flip to or from the bar.
- Clicking a suggestion also reaches the TextField's global input request
  as a click-outside blur, in arbitrary order with the parent's refocus —
  the refocus is deferred (`Process.send_after`, 80ms) so it always lands
  last.
