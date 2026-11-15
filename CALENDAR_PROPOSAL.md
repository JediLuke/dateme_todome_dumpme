# A calendar for the constellation

**Status:** proposal. Nothing here is built.
**Written:** 2026-08-30, from a read of the constellation checkouts under
`/home/jedi/Telamon/telamon-home-backup/workbench/flx` (read-only) and this
repository.

---

## 0. The recommendation in one page

Build the calendar as **its own library**, on the quillex pattern: a headless
core that owns the projection and publishes retained snapshots, plus a thin
Scenic layer a host adds to its own graph. Call it `Calendex`
(`:calendex`) — the "…ex" family already has quillex, flamelex, merlinex,
memelex, glyphex, sarigex, and the repo's own kickoff prompt forbids reading
`dateme_todome_dumpme` as three apps, so the calendar does not get to be
"DateMe".

The case for a library rather than a TodoMe feature is not aesthetic. It is
that **the same month grid already exists three times and the same projection
twice**, in one constellation, and TodoMe is about to add a fourth grid:

- `Merlinex.RadixCache.CalendarStore` computes the projection and publishes it
  (`R/merlinex/lib/radix_cache/calendar_store.ex:162-253`).
- The **browser** calendar consumes that projection and draws its own 6×7
  month grid in ~220 lines of vanilla JS
  (`R/merlinex/priv/static/app.js:5280-5502`, fed by
  `R/merlinex/lib/web/ws_handler.ex:186`).
- `Merlinex.GUI.Components.MyCalendar` draws a *second* 6×7 grid in Scenic and
  computes the projection **again**, independently, by calling
  `Memelex.My.Wiki.all()` in its own `init/3` — it does not use the store at
  all (`my_calendar.ex:1085-1121`; zero references to `PubSub`,
  `CalendarStore` or `radix` anywhere in the file).
- `ScenicWidgets.DatePicker` draws a *third* 6×7 grid inside its dropdown, with
  its own copy of the first-of-month arithmetic
  (`R/scenic-widget-contrib/lib/components/date_picker/date_picker.ex:424-447`).
- TodoMe would make it four grids and three projections.

They have already drifted. The JS keys day-notes by a localised
`"May 5, 2026"` while keying everything else by ISO; `MyCalendar` keys by a
differently-formatted title; the `DatePicker`'s month navigation is
`Date.add(-30)`, which **skips February** (§1.3). Three copies of a calendar
is how you get three calendars.

The projection is the reusable thing. The month grid is the cheap thing. A
library that ships both, with the projection as the contract, is the only
version of this that stops the duplication.

**First milestone for TodoMe:** a read-only month grid over `due_date` /
`planned_date`, drawn as pure primitives inside one component, with click-a-day
→ open that day's TODOs and click-a-TODO → open it in the details pane. That
closes PR-DATE-04 and PR-DATE-05 (`PRODUCT_REQUIREMENTS.md:81-82`), the two
highest-ranked absent requirements in the product, and it needs no new storage
concepts at all.

---

## 1. Prior art inventory

### 1.0 A correction before the inventory: `merlinex-web` is not a project

`R/merlinex-web` is a **stale git worktree of `R/merlinex`**, not a separate
front-end. `git -C R/merlinex-web log` fails with
`fatal: not a git repository: …/merlinex/.git/worktrees/merlinex-web`, and the
Elixir halves are byte-identical (`my_calendar.ex` 1215 lines in both, diff 0;
`my_journal.ex` 647 lines, diff 0). The *web* halves diverge, and `merlinex-web`
is the **older** snapshot: `ws_handler.ex` 221 lines vs 1421,
`priv/static/app.js` 325 lines vs 6078, and it has **no
`calendar_store.ex` at all**. Its `app.js:176` is
`case 'journal': renderPlaceholder('Journal'); break;` and its nav has no
calendar entry.

So there is no second implementation to learn from in `merlinex-web`, and
anything written against it would be written against a year-old fork. **The
browser calendar lives in `R/merlinex`**, and that is where §1.2b reads it.

### 1.1 `Merlinex.GUI.Components.MyCalendar` — the main one

`R/merlinex/lib/gui/components/my_calendar/my_calendar.ex`, 1215 lines.
**Implemented and working.** One `use Scenic.Component`, no child components,
everything drawn as primitives, all hit-testing done by hand.

**Data model** (`:1-12`):

> Each day is a potential tidbit tagged with `#DAY`. Days are only created as
> tidbits when content is added.
> Tag: `#DAY` · Title: readable format `"January 14, 2025"` · Data: the day's
> notes.

Note the consequence: **the day-note's identity is its human-readable title**,
not a date field. `fetch_day_tidbits/0` builds `%{title_string => tidbit}`
(`:1085-1095`) and `has_day_content?/2` looks a day up by formatting it back
into that string (`:1189-1199`). It works, and it is the single worst decision
in the file.

**Views.** One: a fixed **6×7 month grid**, always 42 cells, Sunday-first
(`get_calendar_weeks/1`, `:990-1009`). No week view, no agenda view, no day
view. The "day view" is a popup over the grid.

**What a cell shows** (`render_day_cell/7`, `:613-661`):

- `rrect` background, colour selected by a `cond` over
  selected → today → hovered → in-month → other-month (`:620-626`).
- The day number as `text`.
- A **green dot** (`{70, 160, 100}`, `circle(4)`) top-right if that day has a
  `#DAY` tidbit with content.
- An **orange dot** (`{180, 140, 70}`) plus a count in 10pt text if that day
  has TODOs. If both dots are present the orange one shifts 12px left.

**Interactions.**

| Gesture | Handler | Effect |
|---|---|---|
| Click header chevrons | `handle_header_click/5` `:291-313` | previous / next month |
| Click a day cell | `handle_day_click/6` `:315-337` | opens the day popup |
| Hover | `handle_input({:cursor_pos, …})` `:151-183` | recolours nav, cell, TODO row — **rebuilds and pushes the whole graph on every hover change** |
| Escape | `:186-213` | closes popup, then clears selection |
| Left / right arrows | `:215-224` | month navigation |
| Codepoint / backspace | `:226-258` | types into the day-note editor |
| Enter | `:260-283` | newline / save in the editor |
| Click a TODO in the popup | `handle_tidi_item_click/4` `:429-456` | closes the popup and emits `{:navigate_to_todo, uuid}` to the parent |

**The popup** (`maybe_render_day_popup/4`, `:666-960`) is two panels: a
400px-wide day-note panel pinned to the right of the frame, and — only when
that day has TODOs — a 250px "TIDi" panel to *its* left listing them with
checkbox, priority chip and title. Both are drawn as raw primitives inside the
same graph and dispatched by pixel arithmetic: `handle_popup_click/6`
(`:339-427`) is ~90 lines of literal bounds tests
(`local_x >= @popup_width - 70 and local_x <= @popup_width - 40 and …` is the
Edit button). TodoMe's `TodoCard` moduledoc calls this out by name as "the ~130
lines of pixel arithmetic that merlinex paid for not doing this"
(`lib/gui/widgets/todo_card.ex:14-18`).

**What it writes.** `save_day_content/2` (`:465-506`) — the only write. If a
`#DAY` tidbit exists for the day it `Memelex.My.Wiki.save/1`s an updated copy;
otherwise, if the content is non-blank, it creates one with
`%{title: format_day_title(day), data: content, tags: ["#DAY"]}`. It never
writes a TODO; TODO dates are read-only from the calendar's point of view.

**What it reads.** Two unguarded full scans of the wiki in `init/3`, wrapped in
`try/rescue/catch` (`:1085-1121`):

- `fetch_day_tidbits/0` — `Wiki.all()` filtered on a `#DAY`-ish tag.
- `fetch_todos_by_date/0` — `Wiki.all()` filtered on `#TODO`, rejecting
  `done`/`cancelled`, flat-mapped over `{due_date, todo}` and
  `{planned_date, todo}`, grouped by `%Date{}`.

There is **no subscription**: the grid is a snapshot taken at `init` and never
refreshed except by its own save. Create a TODO elsewhere and the calendar does
not notice.

**How it is hosted** (`R/merlinex/lib/gui/scenes/root/root_scene_renderizer.ex:648-658`):

```elixir
|> MyCalendar.add_to_graph(%{frame: frame}, id: :my_calendar, translate: {tx, ty})
```

Full-screen, one param, `MyTodos` gets the same treatment plus
`pending_todo_uuid`. `{:navigate_to_todo, uuid}` lands in
`root_scene.ex:682-689`, which sets `state.pending_todo_uuid`; the renderizer
passes it into `MyTodos` (`:638`), whose `init` auto-selects it
(`my_todos.ex:169-171`). Navigation is therefore one-directional through the
root scene by way of a param, not an event a store hears.

**Verdict:** implemented, complete as a feature, and structurally a dead end —
no store, no refresh, title-keyed identity, and dispatch by pixel bounds.
Everything it *knows* is worth keeping; almost nothing it *is* should be
copied.

### 1.2 `Merlinex.RadixCache.CalendarStore` — the model, extracted

`R/merlinex/lib/radix_cache/calendar_store.ex`, 444 lines. **Implemented,
and the best thing in the inventory.** A GenServer publishing one retained
snapshot on `:radix_calendar`:

```elixir
%{day_notes:        %{title_string => %{uuid:, title:, body:}},
  todos_by_date:    %{"YYYY-MM-DD" => [%{uuid:, title:, priority:, status:}]},
  briefings_by_date:%{"YYYY-MM-DD" => [%{uuid:, title:, author:}]},
  dated_by_date:    %{"YYYY-MM-DD" => [%{uuid:, title:, tags:}]},
  last_updated:     DateTime.t()}
```

Things it already got right that a new calendar should inherit outright:

- **Four buckets, classified most-specific-first** — briefing, then day-note,
  then todo, then the ISO-date-tag catch-all (`:5-11`).
- **Gated recompute.** `:tidbit_saved` only triggers work if
  `calendar_relevant?/1` — a `day` tag, a `#todo` tag, a `daily_briefing` tag,
  an ISO date tag, or `meta.due_date` / `meta.planned_date` (`:271-274`).
  Unrelated churn is a no-op.
- **`#`-tolerant ISO tag normalisation** (`:281-284`): a user-typed
  `#2026-05-04` and Moneypenny's `2026-05-04` canonicalise to the same key.
- **Planned-week spreading** (`:406-418`): a `planned_date` of
  `%{"the_week_beginning_on" => iso}` expands to all seven dates, so a
  week-planned TODO appears on all seven cells. TodoMe's `Core.Dates` collapses
  the same shape to the *first* day only (`lib/core/dates.ex:43-48`) — a real
  behavioural difference between the two apps that a shared library would have
  to resolve.
- **Loading is `nil`, not empty.** Subscribers distinguish "no data yet" from
  "no items" (`:44-45`, `:68`).

Its moduledoc also names its own successor (`:24-28`): *"When a dedicated
TodoStore lands, the todo half here can be deleted and a read-through to that
store substituted."* That store now exists — in this repository.

**And nothing in Scenic consumes it.** Its only reader is
`R/merlinex/lib/web/ws_handler.ex:186`, which forwards it to the browser as
`{"type": "store:calendar"}` (subscribed at `:32`, folded into the init
snapshot at `:64,:72`). The model was extracted *for the web*, and the Scenic
component was left behind on its own `Wiki.all()`. That split is the strongest
single piece of evidence in this document for the shape being proposed: the
projection is host-agnostic and already proven against a completely different
front-end, and the drawing is not.

The design doc says so outright.
`R/merlinex/docs/web_frontend_design.md:22,40` lists the web front-end's data
sources — and `Memelex.My.Calendar` **is not among them**. The browser calendar
was always intended to go through a store projection rather than the memelex
API. That decision is the one this proposal generalises.

### 1.2b The browser calendar — the second grid

`R/merlinex/priv/static/app.js:5280-5502` (~220 lines). **Implemented.**
Nav entry at `priv/static/index.html:26`. It is a full second calendar:

| Line | Function |
|---|---|
| `:5280-5298` | `getCalendarDayNotes/TodosByDate/DatedByDate/BriefingsByDate` — four reads off `stores.calendar` |
| `:5304` | `renderCalendarView()` — 6×7 grid, Sunday-start via `startDay.setDate(1 - firstDay.getDay())` |
| `:5344` | day-cell dots: green = note, gold "B" = briefing, orange = TODO count, blue = dated count |
| `:5370-5386` | `calendarNav(dir)` with year rollover; `calendarToday()` |
| `:5387-5482` | `selectCalendarDay`, `renderCalendarPopup` — note body + briefings + TODOs + dated + comments |
| `:5483-5502` | `startCalendarEdit`, `saveCalendarNote` |

Reactive by subscription (`app.js:1005-1009`, commented *"This is the canonical
path"*) and with **no optimistic update**: a save round-trips through
`wiki:update` → `:tidbit_saved` → `CalendarStore` recompute → `store:calendar`
push → re-render. That is the store line, in JavaScript, and it is the
behaviour the Scenic pane should match.

Two things it proves and one it warns about:

- It confirms the snapshot shape is genuinely host-agnostic — the same map
  drives a browser view with no Elixir in it.
- **The write path creates a `#DAY` tidbit with `title: "May 5, 2026"` and
  `tags: ['#DAY']` — and no ISO date tag** (`:5490-5502`). So every day-note
  the web UI has ever created is invisible to `Memelex.My.Calendar`, whose
  entire API queries the ISO tag (§2.3). This is not a hypothetical
  incompatibility; it is in the data.
- `day_notes` is keyed by the *localised* `"May 5, 2026"` while
  `todos_by_date`, `dated_by_date` and `briefings_by_date` are keyed by ISO,
  so `renderCalendarView` computes both per cell to bridge them. Worse, it
  computes the ISO key with `d.toISOString().slice(0,10)` on a local-midnight
  `Date`, which rolls back a day for any viewer west of UTC.

Note also the asymmetry in the transport: the calendar is **read-only** over a
PubSub broadcast — there are no `calendar:*` dispatch verbs — while the journal
has three dedicated ones (`ws_handler.ex:1008-1039`). Calendar writes are
laundered through generic `wiki:new` / `wiki:update`.

### 1.2c `Merlinex.GUI.Components.MyJournal`

`R/merlinex/lib/gui/components/my_journal/my_journal.ex`, 647 lines.
**Implemented.** A scrollable entry list (newest first), Yesterday/Today/
Tomorrow buttons (`:244-254`), and — relevant here — a `DatePicker` for
jumping to a date, handling `{:date_selected, :journal_date_picker, date}`
(`:223`) and `{:date_cleared, …}` (`:228`) with `picker_date` in its state
(`:71`). `fetch_journal_entries/0` (`:553`) tolerates both `"my_journal"` and
`"#my_journal"` because memelex writes the un-hashed form — the same
`#`-prefix ambiguity the CalendarStore normalises for ISO tags.

It is the closest thing in the constellation to a second host for a date
widget, and it is the reason the calendar library's `DatePicker` needs to stay
usable standalone (§7).

### 1.3 `ScenicWidgets.DatePicker`

`R/scenic-widget-contrib/lib/components/date_picker/date_picker.ex`, 449
lines. **Implemented, used by TodoMe today.**

`use Scenic.Component, has_children: false` — one process, zero children, all
primitives, its own hit-testing on `[:cursor_button, :cursor_pos]`. Params
`%{frame:, id:, selected: Date.t() | nil, placeholder:}`; events
`{:date_selected, id, %Date{}}` and `{:date_cleared, id}` (`:20-22`). A
compact button that opens a 240×260 dropdown.

The dropdown **is a month grid**: same Sunday-first 6×7 layout
(`get_calendar_weeks/1`, `:424-447`, always `0..41`), same prev/next-month
header, same today/selected/other-month cell colouring as `MyCalendar` —
reimplemented from scratch. It is also the only date widget in
`scenic-widget-contrib`: a targeted grep for `calendar|DatePicker|day_of_week|
strftime` across the other components returns nothing.

Two defects worth recording, because a shared library fixes both by
construction:

- **Month navigation is day arithmetic, not calendar arithmetic.** Prev is
  `Date.add(display_month, -30) |> Date.beginning_of_month()` and next is
  `Date.add(display_month, 32) |> …`. From 1 March in a non-leap year, `-30`
  lands on 30 January, whose beginning-of-month is 1 January: **February is
  skipped.** `MyCalendar` gets this right (`my_calendar.ex:291-313` uses
  `Date.days_in_month/1`), which is exactly the kind of divergence two copies
  produce.
- **`handle_update/3` exists and is dead.** Lines `:102-118` are written
  specifically to update the selected date *without recreating the component*
  — and every call site in the constellation defeats it (§5.1).

TodoMe uses two of them, in `TodoDetailsPane.prefix/3`
(`lib/gui/components/todo_details_pane.ex:347-376`), added through
`NamedComponent` — the only three correctly-named `DatePicker` call sites that
exist. merlinex has three more that are not (§5.1). merlinex also has a whole
spex file about it,
`R/merlinex/test/spex/my_todos/01_datepicker_edit_mode_spex.exs` (143 lines),
whose stated goals are *"entering edit mode doesn't crash"* and *"date dropdown
buttons are clickable"* — tests asserting the absence of a crash rather than
the presence of behaviour. The symptom was known; the cause was found here.

### 1.4 `Memelex.My.Calendar`

`R/memelex/lib/api/my_calendar.ex`, 186 lines. **Implemented.** See §2.

### 1.4b flamelex — the ancestor, and the only evidence of a view switcher

- `R/flamelex/lib/api/diary_api.ex`, 56 lines, **100% commented out**. Its
  moduledoc is the historical record of the split: *"I have now completely
  moved Memelex out to it's own application… I just renamed the file
  diary_api.ex, because the memex view is going to end up being called the
  Diary view."* **Dead.**
- `R/flamelex/lib/gui/components/menus/main_menu/main_menu.ex:78-92` — **live
  menu wiring against an API that was never built:**

  ```elixir
  {:sub_menu, "my Calendar", [
    {"today",      fn -> Memelex.My.Calendar.open(%{"date" => Date.utc_today(), "view" => "day"}) end},
    {"this week",  fn -> Memelex.My.Calendar.open(%{"date" => …, "view" => "week"}) end},
    {"this month", fn -> Memelex.My.Calendar.open(%{"date" => …, "view" => "month"}) end}]},
  ```

  **`Memelex.My.Calendar.open/1` does not exist** — there is no `open` among
  its sixteen public functions. Clicking "my Calendar → today" raises
  `UndefinedFunctionError`. The Journal arm beside it works fine.

  That broken call is the most useful artefact in the inventory, because
  **`"view" => "day" | "week" | "month"` is the only surviving evidence
  anywhere in the constellation of a planned view switcher.** Nobody ever built
  day or week. It is worth honouring the shape — `Calendex.Store.show_month/1`
  is deliberately one of a family that `show_week/1` and `show_day/1` can join
  (§6).
- `R/flamelex/lib/gui/components/memex/rapid_selector/lens/rapid_selector_lens.ex:65-73,165`
  — a live `:journal_today` button calling `Memelex.My.Journal.today()`.
  **Implemented.**
- `R/flamelex/lib/gui/components/memex/my_todos/todo_hypercard/todo_details_renderizer.ex:24-47`
  — the commented-out wishlist that `PRODUCT_REQUIREMENTS.md` already cites:
  reminders, *"Kanban board or calendar integration"*, *"Sync with calendars
  (Google, Outlook, etc.)"*. **Doc-only.**
- `R/flamelex/lib/gui/components/memex/sidebar/memex_sidebar.ex:69-77`,
  `main_menu.ex:331-334,681-686,769-772`,
  `.../user_input_handler.ex:147,158` — four more commented-out generations of
  the same Diary/Journal menu. **Dead**, and collectively the clearest signal
  that this feature has been attempted and abandoned more than once.

### 1.4c What does not exist anywhere

`grep -rn 'agenda|week_view|day_view'` across `R/merlinex/lib` returns **zero
hits**. There is no agenda view, no week view and no day view in any Scenic app
in the constellation — despite `Memelex.My.Calendar.agenda/1` existing
(`my_calendar.ex:180`) and flamelex's menu asking for a week view. Month grid
only, in all three implementations.

`R/merlinex/MERLINEX_PLAN.md:240-241` still carries both boxes unticked:

```
- [ ] Implement Diary view (tidbits by date)
- [ ] Implement Calendar view
```

The Calendar box is merely stale — it shipped. The Diary box never did.

### 1.5 `Memelex.My.Journal` and `Memelex.My.Meetings`

`R/memelex/lib/api/my_journal.ex`, 128 lines. **Implemented, and on a
completely different track from `My.Calendar`.** A journal entry is a
`{:external, :textfile}` tidbit tagged `my_journal`, whose `data.file_path`
points at `memex/journal/<year>/<Month>/<dd-Ddd>.txt` — an actual file on disk
that the module creates (`:94-119`). Identity is again the *title string*
(`journal_page_title/1`, `:85-91`), found by scanning `Wiki.all()` (`:47-57`).
No date tag, no `#DAY` tag, no `meta` date. So today the memex has **three
unrelated ways to say "this belongs to a day"**: a `#DAY`-tagged note keyed by
title, a `my_journal` textfile keyed by title, and an ISO date tag. A calendar
has to reconcile those or pick one.

`R/memelex/lib/api/my_meetings.ex`, 25 lines. **Barely implemented.** `new/1`,
`record/1` (an alias), and a `list/0` that filters on `tidbit.type` containing
`"my_meetings"` — but `new/1` applies `my_meetings` as a **tag**
(`TidBitUtils.apply_tag/2`, `:9`), so `list/0` matches the wrong field and
returns `[]` for everything it creates. There is no date field anywhere in it.
Meetings are not a calendar source today in any usable sense.

### 1.6 `Memelex.My.Reminders`

`R/memelex/lib/api/my_reminders.ex` — **0 bytes.** An empty file, committed.
`IDEAS.md:106-107` already flags it: *"`Memelex.My.Reminders` exists as an
empty file — the intent is older than any implementation."*

It has a companion:
`R/memelex/lib/agents/system_agents/reminder_agent.ex` — **200 lines, zero of
them live.** Entirely commented out, and worth reading as a specification: it
encodes `@default_reminder_time_in_minutes 15` (`:9`), `pending_reminders/0`
(`:21`), an `ack_reminder/1` that *"changes tag from `reminder` to
`ackd_reminder`"* (`:25-27`), a ten-second poll
(`Process.send_after(self(), :check_reminders, :timer.seconds(10))`, `:64`),
re-nagging on unacked reminders, and the string `"This reminder is in the
past!"` (`:114`). The whole reminder model was designed and none of it runs.

Together these are the clearest marker in the constellation that the time
dimension was always meant to be first-class and never was.

### 1.7 In this repository

| Thing | Path | State |
|---|---|---|
| `TodoMe.Core.Dates` | `lib/core/dates.ex` (87 lines) | Implemented. Defensive parse, `due_date/1`, `planned_date/1`, `action_date/1`, `overdue?/2`, and `week_range` / `month_range` / `next_days_range` |
| Date filters | `lib/core/query.ex:41-46, 102-108` | Implemented. `:overdue`, `:this_week`, `:this_month`, `:next_30_days`, all via `Dates.action_date/1` |
| Date writes | `lib/memex/todos.ex:79-85, 181-187` | Implemented. `set_due_date/2`, `set_planned_date/2`, merged into `meta` |
| Store actions | `lib/gui/radix_cache/todo_store.ex:129-134` | Implemented |
| Any calendar view | — | **Absent.** `PRODUCT_REQUIREMENTS.md:81-83` marks PR-DATE-04/05/06 absent; `:370` ranks the cluster **priority 1** |
| Date-*tag* awareness | — | **Absent.** `PRODUCT_REQUIREMENTS.md:83`: "TodoMe knows only `meta` dates, never date tags" |

`IDEAS.md:47-56` records the 2026-08-18 decision — calendar is *"the largest
single gap in the TODO feature itself"*, *"arguably in scope rather than a
separate app"*, sitting *"behind the sturdiness work, not in front of it"*.
This proposal agrees with the priority and disagrees with the packaging, for
the reason in §0: the projection is already duplicated across two front-ends
before TodoMe has written a line of it.

---

## 2. What the store already gives us

### 2.1 The doctrine

`Memelex.My.Calendar`'s moduledoc (`:4-18`) is the whole of the design intent:

> Per memex doctrine, anything tied to a specific calendar day is tagged with
> `YYYY-MM-DD` ISO date strings. **No separate calendar database — the tag IS
> the calendar entry.**
> Recurring series → one tidbit per occurrence, each with its own date tag.
> Multi-day items → one tag per day in the range.
> Items genuinely calendar-shaped (events, lessons, appointments, trips) pair
> the date tag with the `calendar_event` tag.

That last sentence is load-bearing: `calendar_event` is what separates "an
appointment at 3pm" from "a journal entry that happens to be dated". A
calendar showing events and a calendar showing everything dated are different
products, and the tag already distinguishes them.

### 2.2 The API surface

| Function | `my_calendar.ex` | Notes |
|---|---|---|
| `today/0`, `this_week/0`, `this_month/0`, `next_month/0` | `:36-67` | Sunday-first weeks. `today/0` carries a `# TODO use my current timezone` — everything is UTC |
| `tidbits_for_date/1` | `:95-102` | `Wiki.find_all(tagged: iso)`. Accepts `%Date{}` or a string |
| `tidbits_today/0`, `_tomorrow/0`, `_yesterday/0` | `:79-87` | |
| `upcoming/1`, `recent/1`, `between/2` | `:108-131` | `between/2` is `Date.range |> flat_map(&tidbits_for_date/1) |> uniq_by(:uuid)` |
| `events_only/1`, `events_today/0` | `:143-149` | Filters on the `calendar_event` tag |
| `by_date/1` | `:159-171` | `[tidbit] → %{Date.t() => [tidbit]}`, parsing each tag with `Date.from_iso8601/1`; multi-day items appear under each tag |
| `agenda/1` | `:180-185` | `upcoming |> events_only |> by_date |> sort` — the agenda view already exists as a *query* |

### 2.3 What it does not give us, and this matters

**a) The only query the backend supports is `tagged:`.**
`Memelex.WikiSqlite.find_all/1` has exactly two clauses:

```elixir
def find_all(tagged: tag) when is_binary(tag), do: …   # :49
def find_all(_), do: []                                # :58
```

Everything else silently returns `[]`. So `My.Calendar` is entirely built on
tag lookups, and:

- **`between/2` is one SQL query per day.** A month grid needs 42 days ⇒ 42
  round trips, plus a join each. A year view would be 365. Fine at a desk with
  a small memex; not a foundation.
- **A `meta.due_date` TODO is invisible to `My.Calendar`.** TodoMe writes dates
  into `meta` and never as tags (`lib/memex/todos.ex:181-187`), so
  `tidbits_for_date/1` will not return a single TodoMe TODO. The calendar API
  and the TODO app currently describe two disjoint sets of things. This is the
  single most important gap in the whole document.

**b) There is no date column and no date index — the schema is all strings.**
`R/memelex/lib/memelex/schemas/tidbit.ex:6-22`:

```elixir
schema "tidbits" do
  field :data,       :string, default: "{}"
  field :meta,       :string, default: "{}"
  field :created,    :string      # not :utc_datetime
  field :modified,   :string
  field :deleted_at, :string
end
schema "tags" do field :tidbit_uuid, :string; field :tag, :string end
```

So a date query is either a string lookup against the `tags` table or a
full-table `Wiki.all()` scan. Both the CalendarStore and `MyCalendar` chose the
scan. That is the honest answer at present scale and should be recorded as a
deliberate strategy rather than rediscovered. The `%TidBit{}` struct's only
acknowledgement of dates is the comment on `meta: []` —
*"a place to put extra data, e.g. `due_date`"* (`tidbit.ex:59`).

**c) `Memelex.My.Calendar` is not a public module.** `R/memelex/lib/memelex.ex:4-13`
exports `My.Wiki, My.Agents, My.Collections, My.Journal, My.Settings,
My.Projects, My.Books, My.Chat` — `My.Calendar`, `My.Meetings`, `My.Reminders`
and `My.TODOs` are all **absent from the Boundary exports**. Journal is a
first-class citizen; Calendar is not. It also has no test:
`R/memelex/test/api/` holds `my_passwords_test.exs`, `my_people_test.exs`,
`my_todos_test.exs`, `my_wiki_test.exs` and no calendar, journal or meetings
test at all. Building on `My.Calendar` means either widening that export list
or not depending on it — a decision to take deliberately.

**d) memelex has 125 lines of date *formatting* and zero lines of date
*parsing*.** `R/memelex/lib/utils/stringify_datetimes.ex` formats
(`"journal_format"` → `"07-Thu"`, `"day_xx_of_month"`, `"year_as_XXXX"`, …,
with a mix of atom and string format keys), and every consumer re-implements
`Date.from_iso8601` inline. `TodoMe.Core.Dates` (`lib/core/dates.ex`) is
already the best parsing layer in the constellation. `Calendex.Core` should
absorb it, and memelex should get it back.

**e) Three incompatible day-identity conventions**, per §1.5: `#DAY` + title
string, `my_journal` + title string + a file on disk, and the ISO tag. The two
halves of the system do not overlap at all: **`"#DAY"` appears nowhere in
memelex, and `"calendar_event"` appears nowhere in merlinex.** `merlinex/lib`
never mentions `Memelex.My.Calendar`; `memelex/lib` never mentions `#DAY`.

A calendar has to pick. **Recommendation: the ISO date tag is canonical** — it
is the documented doctrine, it is the only machine-parseable one, and the
CalendarStore already normalises `#`-prefixed variants of it. `#DAY` notes get
read by title for compatibility and written with *both* a title and an ISO tag,
so the convention converges without a migration. Note that this makes every
day-note the web UI has already created (title-only, no ISO tag,
`app.js:5490-5502`) a backfill candidate — small, and better done knowingly.

**f) No time-of-day, anywhere.** Every date in the constellation is a `%Date{}`
or an ISO date string. There is no start time, no end time, no duration and no
timezone (`My.Calendar.today/0` has the TODO admitting it). A month grid does
not need any of that. A week or day view with laid-out hour rows needs all of
it, and that is a storage change, not a rendering change.

**g) No recurrence.** The doctrine answers the *data* shape — one tidbit per
occurrence, each date-tagged (`my_calendar.ex:14`) — and nothing implements the
expansion. `PRODUCT_REQUIREMENTS.md:85` calls recurring tasks *"the motivating
feature of the whole lineage"* and marks it absent.

**h) `Memelex.My.Reminders` is an empty file.** No notifications, no alarms.

---

## 3. The embedding boundary

### 3.1 How quillex does it

Four mechanisms, all documented in `R/quillex/docs/ARCHITECTURE.md` and
`R/quillex/AGENTS.md`:

**1. A runtime mode chosen by config, not inferred.**
`config :quillex, runtime_mode: :standalone | :headless`
(`R/quillex/lib/app.ex:31-71`). Standalone starts the perf monitor, the stores,
the buffer supervisor, the file syncs, the close coordinator, the CLI *and*
Scenic. Headless starts only the stores and the buffer supervisors — no
viewport, no CLI, no lifecycle coordinator. The moduledoc is explicit that in
headless mode *"the caller retains the process-wide working directory, owns
VM/application lifetime"*, and `start/2` only calls `CLI.chdir!()` under
standalone. An unknown mode raises at boot rather than defaulting.
`README.md:187-190` adds the rule that makes this work at all: *"Quillex no
longer infers host identity."*

**2. A store line that raw input never crosses.** Everything going down is a
semantic action (a cast); everything coming up is a whole retained snapshot
(`ARCHITECTURE.md:164-183`). Stores are the API — there is no second write
path behind them.

**3. Immutable identity and read types.** `Quillex.Buffer.Ref` for identity and
`Quillex.Buffer.Snapshot` for reads; internal GenServer state is explicitly not
part of the contract (`ARCHITECTURE.md:20-23`). The `Boundary` declaration in
`lib/quillex.ex:44-59` enforces the export list, with a moduledoc that
distinguishes "visible across a boundary" from "a stable API".

**4. A pane the host adds to its own graph.** `flamelex` is the proof it
works — a git dep with `runtime: false`, booted by the host
(`R/flamelex/mix.exs:44`, `flamelex_app.ex:242-248`), and then:

```elixir
{:ok, buf_ref} = Quillex.Buffer.open(%{mode: {:kommander, :insert}})    # kommander_state.ex:62

graph
|> Quillex.GUI.Components.BufferPane.add_to_graph(
     %{frame: frame, buf_ref: buf_ref, font: state.font, active?: …},
     id: {layout, {:buffer_pane, buf_ref.uuid}}, translate: frame.pin.point)
                                                     # qlx_wrap_renderizer.ex:57-66
```

with events coming back to the host's `handle_event/3` tagged by the widget
module:

```elixir
{Quillex.GUI.Components.BufferPane, :enter_pressed,  buf_ref, text}   # kommander.ex:73
{Quillex.GUI.Components.BufferPane, :escape_pressed, buf_ref}         # kommander.ex:86
{Quillex.GUI.Components.BufferPane, :action,         buf_ref, [action]} # kommander.ex:99
```

and the host driving the pane by calling the backend, never the widget:

```elixir
Quillex.Buffer.BufferManager.call_buffer(buf_ref, {:action, [:empty_buffer]})  # kommander.ex:129
```

**The four-part shape, then: mode · ref · pane · events.** The host owns the
viewport, the supervision tree and the layout; the library owns the state and
the drawing.

This repository already implements the same shape for TODOs — `ARCHITECTURE.md`
§Embedding, and `lib/todo_me.ex:29-39` exporting exactly six modules with
`test/architecture/public_boundary_test.exs` asserting the list literally. The
calendar should be the third instance of it, not a new idea.

### 3.2 The equivalent shape for a calendar

```
                                 THE STORE LINE
   FRONTEND (raw input lives here)      ║      BACKEND (semantic only)
                                        ║
  ┌──────────────────────────────────┐  ║   ┌──────────────────────────────┐
  │  Calendex.GUI.CalendarPane       │  ║   │  Calendex.Store              │
  │  ONE Scenic component            │  ║   │  source: :radix_calendar     │
  │                                  │  ║   │                              │
  │  • grid   ─ pure draw/2          │  ║   │  owns %Calendex.Month{}:     │
  │  • cells  ─ 42 primitives, ids   │  ║   │    weeks, day_marks,         │
  │  • popup  ─ pure draw/2          │  ║   │    items_by_date, cursor,    │
  │                                  │  ║   │    visible_month, revision   │
  │  hit-test by primitive id,       │  ║   │                              │
  │  never by pixel bounds           │  ║   │  one publish/2 commit point  │
  └────┬──────────────────────▲──────┘  ║   └───────┬───────────▲──────────┘
       │ actions (casts)      │snapshot ║           │           │
       └──────────────────────┴─────────╫───────────┘           │
                                        ║                       │
  ┌──────────────────────────────────┐  ║   ┌───────────────────┴──────────┐
  │  HOST (TodoMe / merlinex)        │  ║   │  Calendex.Source behaviour   │
  │  • owns viewport + layout        │  ║   │   ├ Sources.Memelex (default)│
  │  • adds the pane to its graph    │  ║   │   └ host-supplied module     │
  │  • handles {Calendex, :…} events │  ║   │  fetch(range) → [%Entry{}]   │
  └──────────────────────────────────┘  ║   └──────────────────────────────┘
```

**The headless core** — no Scenic dependency beyond `Scenic.PubSub` for
transport (the same compromise quillex and TodoMe already make):

- `Calendex.Core.Grid` — pure. `weeks_for(month, week_start)` → the 42
  `{%Date{}, :in_month | :outside}` tuples. Nothing else in the constellation
  should ever compute this again; there are two copies today.
- `Calendex.Core.Entry` — the normalised thing that lands on a day:
  `%Entry{uuid, date, kind, title, badge, source, meta}` where `kind` is
  `:todo | :day_note | :event | :briefing | :journal | :dated`. This is the
  CalendarStore's four buckets, generalised into one struct with a
  discriminator, so a host can add a kind without changing the snapshot shape.
- `Calendex.Core.Projection` — pure. `[%Entry{}] → %{Date.t() => [Entry]}`,
  plus the per-day mark summary (`%{has_content?: bool, counts: %{kind => n}}`)
  that a cell needs to draw dots without touching the entry list.
- `Calendex.Source` — a behaviour, `fetch(range, opts) :: [%Entry{}]`. This is
  the seam that makes it embeddable rather than merlinex-shaped.
  `Calendex.Sources.Memelex` is the default and lifts the CalendarStore's
  classification wholesale, including the `#`-tolerant tag normalisation
  (`calendar_store.ex:281-284`) and the planned-week spread (`:406-418`).
- `Calendex.Store` — one GenServer, one retained source, one `publish/2`,
  publishing `nil` while loading. Recompute is gated by a
  `relevant?/1` predicate the source supplies.

**The Scenic layer:**

- `Calendex.GUI.CalendarPane` — one component. Hydrates from
  `Scenic.PubSub.get/1`, builds, `push_graph`, *then* subscribes (this repo's
  invariant, `AGENTS.md:41`). Owns hover and the open popup locally; those are
  one-consumer state and per `AGENTS.md:39` do not belong in a store.
- `Calendex.GUI.Widgets.MonthGrid`, `DayCell`, `DayPopup`, `AgendaList` — all
  pure `draw/2`, on the `TodoCard` model. §5 explains why this is mandatory
  and not a preference.

**What the host passes in:** `%{frame: %Widgex.Frame{}, source: atom | pid,
theme: map, kinds: [atom] | :all}` plus an optional `on_select` shape. What
comes back out, tagged by module in the flamelex style:

```elixir
{Calendex.GUI.CalendarPane, :day_selected,   %Date{}}
{Calendex.GUI.CalendarPane, :entry_selected, %Calendex.Core.Entry{}}
{Calendex.GUI.CalendarPane, :month_changed,  %Date{}}   # first of month
{Calendex.GUI.CalendarPane, :entry_dropped,  %Calendex.Core.Entry{}, %Date{}}  # deferred
```

`:entry_selected` carrying the whole `%Entry{}` rather than a bare uuid is the
one deliberate departure from merlinex's `{:navigate_to_todo, uuid}`. The host
gets `kind` and `source` with it, so a host embedding several kinds routes on
the entry instead of guessing what a uuid refers to.

---

## 4. Proposed API

```elixir
# ── boot ────────────────────────────────────────────────────────────────
config :calendex, runtime_mode: :headless      # :standalone | :headless
config :calendex, source: Calendex.Sources.Memelex

# ── the store IS the API (quillex/TodoMe doctrine) ──────────────────────
Calendex.Store.get_state()          # snapshot | nil while loading
Calendex.Store.sync()               # synchronous read that flushes casts
Calendex.Store.refresh()

Calendex.Store.show_month(%Date{})  # any date; normalised to beginning_of_month
Calendex.Store.next_month()
Calendex.Store.prev_month()
Calendex.Store.today()              # jump back to the current month
Calendex.Store.set_kinds([:todo])   # which Entry kinds are visible
Calendex.Store.select_day(%Date{} | nil)

Calendex.Sources.sources()          # %{calendar: :radix_calendar}

# ── pure core, callable without any process ─────────────────────────────
Calendex.Core.Grid.weeks_for(~D[2026-08-01], week_start: :sunday)
Calendex.Core.Projection.by_date([%Entry{}, …])
Calendex.Core.Projection.marks(by_date_map)

# ── the widget a host adds to its graph ─────────────────────────────────
NamedComponent.add(graph, Calendex.GUI.CalendarPane,
  %{frame: frame, source: Calendex.Sources.calendar(), theme: TodoMe.GUI.Theme.calendar()},
  id: :main_pane, name: "main_pane_calendar", translate: frame.pin.point)
```

**The snapshot:**

```elixir
%{
  visible_month: %Date{},            # always beginning_of_month
  weeks:         [[{%Date{}, :in_month | :outside}, …7], …6],
  entries:       %{Date.t() => [%Calendex.Core.Entry{}]},
  marks:         %{Date.t() => %{has_content?: boolean(), counts: %{atom() => pos_integer()}}},
  selected_day:  %Date{} | nil,
  today:         %Date{},
  kinds:         [atom()] | :all,
  revision:      pos_integer(),
  last_error:    String.t() | nil
}
```

`weeks` and `marks` are precomputed in the store rather than derived in the
component, for the same reason `TodoStore` keeps the collection and the query
in one snapshot (`ARCHITECTURE.md:36-45`): a torn frame becomes impossible, and
the renderer stays arithmetic-free.

**How TodoMe would host it.**

1. `mix.exs`: `constellation_dep(:calendex, "calendex", …)` alongside
   `scenic_widget_contrib`.
2. `TodoMe.App` starts `Calendex` headless with a source that reads
   `TodoStore`'s existing snapshot rather than the memex — no second read path,
   exactly the read-through the CalendarStore moduledoc predicted
   (`calendar_store.ex:24-28`).
3. `ViewStore` gains `:calendar` as a third mode beside `:list` and `:kanban`
   (`lib/gui/radix_cache/view_store.ex:26,47-48`).
4. `Renderizer.main_pane/3` gains a clause — and, critically, a **third
   `name:`**, `"main_pane_calendar"`, for the reason the existing two carry
   the mode in the name (`root_scene_renderizer.ex:177-183`): a name that
   survives while the module changes leaves the old pane running.
5. `GUI.Commands` gains one entry (`{:key_c, []}` is free) so the help overlay
   and the keymap stay in sync from one table.
6. `RootScene.handle_event({Calendex.GUI.CalendarPane, :entry_selected, entry})`
   → `TodoStore.set_cursor(entry.uuid)` + `ViewStore.open_details(entry.uuid)`.
   That is PR-DATE-05's two-way navigation, in two lines, through the stores
   rather than through a param threaded down a renderizer.

**How merlinex would host it.** Same pane, `Calendex.Sources.Memelex`,
`{:entry_selected, %Entry{kind: :todo}}` mapping to its existing
`pending_todo_uuid` path and `%Entry{kind: :day_note}` opening its editor.
`CalendarStore` is then deletable, and `ws_handler.ex:186` re-points at
`Calendex`'s source — the browser keeps working with no change to the wire
format if `Entry` serialises to the shape the JS already reads.

---

## 5. The two hard Scenic constraints

Both learned in this repository on 2026-08-30 and written up in
`USER_STORIES.md`. They are not advice; a calendar violates them harder than
anything else in the constellation, because 42 cells is the largest child count
any component here would have.

### 5.1 Every child component needs an explicit stable name

`Scenic.Component.add_to_graph/3` builds a `{module, param}` pair and
`Scenic.Primitive.Component.validate/1` fills in the third element itself with
`:crypto.strong_rand_bytes/1` (`lib/gui/named_component.ex:8-20`). A fresh
random name per call. `Scenic.Scene` matches running children **by that name**:
`start_children` is every unseen name, `stop_children` every running name the
new graph lacks, and only an exact match gets `{:_update_, param, opts}`.

So two structurally identical renders share no names, every full rebuild stops
and restarts every child, and a stop landing inside a start logs

```
Scene exited or crashed before it was done initializing.
```

which `fail_on_error_logs` turns into a failure in whichever spex was running
— an intermittent that moved between `Button`, `TextField` and `DatePicker` as
each was touched and cost most of a day (`USER_STORIES.md:394-413`; proved, not
reasoned: two identical `DatePicker.add_to_graph/3` calls produced
`4lvjx6FTpOjuepWohgVZNQ` and `GzIFjKxgz8JNnNSfLLHOmQ`).

**Consequences for the calendar, stated as rules:**

- `Calendex.GUI.CalendarPane` is added by the host through
  `NamedComponent.add/4` (or the identical three-tuple form), never bare
  `add_to_graph/3`. The proposal ships `Calendex.GUI.NamedComponent` so a host
  without TodoMe's copy still has it, and the moduledoc points at TodoMe's.
- **If any child component ever appears inside the calendar** — a `DatePicker`
  in a month-jump control, a `TextField` in the day-note editor — its name is
  derived from a *stable* id, and for anything per-day that id must be the
  **ISO date string**, never the grid index. A cell's index changes when the
  month changes; its date does not.
- **Every existing call site in the constellation gets this wrong.** Not one of
  them passes a name:

  | Call site | What it adds |
  |---|---|
  | `R/merlinex/.../my_todos/my_todos.ex:1874-1892` | **two** `DatePicker`s per render, only `translate:` |
  | `R/merlinex/.../my_journal/my_journal.ex:383-388` | one `DatePicker`, only `translate:` |
  | `R/merlinex/.../root_scene_renderizer.ex:648-658` | `MyCalendar`, `id:` but no name |
  | `R/flamelex/.../qlx_wrap/qlx_wrap_renderizer.ex:57` | quillex's `BufferPane`, `id:` but no name |

  The `id:` inside a widget's *data map* labels its **events**; it does not
  stabilise its **process**. That distinction is the whole bug, and it is why
  `DatePicker.handle_update/3` — written precisely to update in place
  (`date_picker.ex:102-118`) — has never once been reached in production. An
  open dropdown snaps shut and `display_month` resets on any unrelated parent
  re-render. Do not copy a call site just because the pattern around it is
  right.

- The correct shape is already documented elsewhere in the family.
  `R/todo_app/lib/gui/components/live_clock.ex:1-25`: *"On every parent
  re-render, ScenicDiff assigns a deterministic name based on position and key.
  `manage_children` matches the running process by name, so the clock stays
  alive with its timer running."* `NamedComponent` is the same idea reached
  from the other direction, and it works on stock Scenic.

### 5.2 Prefer pure `draw/2` widgets for anything stateless

`lib/gui/widgets/todo_card.ex:1-27` is the reference. Pass 1 made every card a
component — ~200 processes for a board, a fresh set on every snapshot
(`DEEP_DIVE.md` D3/D14). A card needs no state and no lifecycle; it needs to be
clickable, and Scenic gives that free through `input:` on a primitive.

**A 42-cell month grid must be 42 primitives, not 42 processes.** With
`NamedComponent` it would at least survive rebuilds, but 42 GenServers to draw
a rounded rect, a number and up to two 4px dots is indefensible, and the
component churn on a month change would be total.

The rules that come with it, all already paid for in this repo:

- `id:` and `input:` go on a **shape**, never on a group.
  `Scenic.Primitive.Group` implements no `contains_point?/2`, so a group is
  never hit-tested and silently ignores every click (`AGENTS.md:51-53`).
- Each cell's background `rrect` carries `id: {:calendar_day, ~D[…]}` and
  `input: [:cursor_button]`. **The pane routes clicks by matching that id.**
  This is the entire fix for merlinex's 90 lines of pixel arithmetic in
  `handle_popup_click/6` — and it also makes the grid testable, because
  `click_element` can address a day by name.
- A pane whose primitives carry `input:` must **not** also
  `request_input(:cursor_button)`, or every click arrives twice
  (`AGENTS.md:70-71`). Hover still needs `request_input(:cursor_pos)`, which
  is fine — that is one type, requested once.
- Act on the **press** (`{:btn_left, 1, _, _}`); only the press goes to the
  primitive under the cursor (`AGENTS.md:55-57`).

**The correction that goes with the rule** (`USER_STORIES.md:268-278`): "make
everything pure" is *wrong* as a generalisation. `TextField` and `DatePicker`
hold real state — text, a cursor, a calendar month — and reimplementing that in
a parent is a worse app. Nothing is wrong with a Scenic component; what is
wrong is destroying and recreating one. So: cells and dots pure, and if the
day-note editor ever wants a real text field, it gets a `TextField` with a
stable name and is not begrudged its process.

**One more, specific to a pane that hovers.** `MyCalendar` rebuilds and pushes
its entire graph on every hover change (`my_calendar.ex:151-183`). With 42 pure
cells that is cheap and acceptable. The moment the pane owns a single child
component it stops being acceptable, because without stable names every hover
would churn every child. `Calendex` should therefore either stay
child-component-free in the hovering region, or route hover through
`CoalescedRender` (`lib/gui/coalesced_render.ex`) — and the name rule makes
that a belt-and-braces measure rather than the fix.

---

## 6. Scope

### Version one — a read-only month grid

**In:**

- The 6×7 month grid, Sunday-first, prev/next/today navigation.
- Per-day marks: content dot and per-kind count dots, on the merlinex model
  (`my_calendar.ex:637-660`) but driven by the snapshot's `marks` rather than
  recomputed.
- Day selection → a day panel listing that day's entries.
- Click an entry → `{:entry_selected, %Entry{}}` to the host.
- `Calendex.Sources.Memelex` reading `meta.due_date` / `meta.planned_date`
  (including the week spread) **and** ISO date tags **and** `#DAY` notes.
- Live refresh: gated recompute on tidbit-saved/deleted
  (`calendar_store.ex:105-116`), which is the one thing `MyCalendar` never had.
- Keyboard: arrows move the day cursor, `PgUp`/`PgDn` the month, `t` for today,
  `Enter` selects. TodoMe already has the table for this
  (`lib/gui/commands.ex`).

**Explicitly deferred:**

| Deferred | Why |
|---|---|
| Week and day views with hour rows | Needs time-of-day in storage. Nothing in the memex has it (§2.3f) |
| Writing day notes from the calendar | `MyCalendar` can do this; it needs a `TextField` inside the pane, which is where §5's constraints bite hardest. Ship the read path first |
| Drag a TODO onto a day | Nice, and the whole `:entry_dropped` event is sketched above so the shape is not painted into a corner. Needs drag support in the pane |
| Recurrence | `PRODUCT_REQUIREMENTS.md:85`. Doctrine says one tidbit per occurrence; expansion is a *memelex* feature, not a calendar-widget feature |
| Reminders and notifications | `My.Reminders` is a 0-byte file |
| External sync (Google/Outlook) | `PRODUCT_REQUIREMENTS.md:87` — "candidate for the 'not ours' list but no ruling recorded" |
| Meetings as a source | `My.Meetings` has no date field and a broken `list/0` (§1.5) |
| Journal as a source | Its identity is a title string and a file on disk (§1.5). Reconcile the conventions before wiring it in |
| Multi-calendar / colours-by-source | One `Entry.kind` discriminator is enough for two hosts |

### Recommended first milestone

**M1 — "See my TODOs on a month grid", in this repository, as a library from
day one.**

The temptation is to build the grid inside `lib/gui/components/` and extract it
later. Don't: the extraction never happens, and merlinex is standing right
there as the proof — its projection got extracted for the web and the Scenic
component was left behind for a year (§1.2).

But also don't start with a new repo and a new source behaviour. Start with the
**smallest thing that is honestly a library**:

1. `Calendex.Core.Grid` and `Calendex.Core.Entry` and
   `Calendex.Core.Projection` — pure, fully unit-tested, no Scenic, no memelex.
   This is a few hundred lines and it deletes duplicate month arithmetic from
   two existing files.
2. `Calendex.Store`, with a single source implementation that reads
   `TodoStore`'s existing snapshot. No memex access, no boundary widening, no
   new write path.
3. `Calendex.GUI.CalendarPane` + pure cell/grid widgets, hosted as TodoMe's
   third view mode.
4. `Calendex.Sources.Memelex` (lifted from `CalendarStore`) lands in M2, when
   merlinex adopts it and the second host proves the seam.

**Done when:** `test/spex/todo_me/13_calendar_spex.exs` presses `c`, asserts the
current month renders, clicks a day known to carry a seeded TODO, clicks that
TODO in the day panel, and asserts `ViewStore` has it open in the details
pane — driving the controls, not just asserting a label
(`AGENTS.md:78-81`) — with zero `Scene exited or crashed before it was done
initializing` in the log.

That single spex closes PR-DATE-04 and PR-DATE-05, the priority-1 row of
`PRODUCT_REQUIREMENTS.md:370`.

---

## 7. Where `DatePicker` should live

**Move it to the calendar library.** `Calendex.Widgets.DatePicker`, re-exported
from `scenic-widget-contrib` as a deprecated alias for one release so nothing
breaks.

The reasons, in order of weight:

1. **It already contains a month grid, and it has already drifted.** Its
   dropdown is the same Sunday-first 6×7 layout with the same prev/next header
   and the same today / selected / other-month colouring as `MyCalendar`,
   written out a second time — and its month navigation is
   `Date.add(display_month, -30)`, which skips February, while `MyCalendar`'s
   uses `Date.days_in_month/1` and does not (§1.3). That is not a hypothetical
   drift argument; it is a live bug that exists *because* there are two copies.
   Once `Calendex.Core.Grid` exists, the picker's dropdown *is* a `MonthGrid`
   in compact mode with a different click handler, and there is one place to
   fix week-start, locale, and which month a `nil` selection opens to.
2. **Cohesion beats generality.** `scenic-widget-contrib` is the right home for
   things with no domain: `Button`, `TextField`, `Scrollable`. A date picker is
   a *calendar* widget, and the moment the calendar library exists, that is
   where a reader looks for it.
3. **It is the right shape already** — `has_children: false`, one process, all
   primitives, events out by `send_parent_event`. It needs no rewrite to move,
   only a namespace change and a re-point at the shared grid.

**The argument against, honestly.** A host that wants only a date field would
have to depend on a calendar library. That is a real cost — but it is small,
because the library's core is pure and its store is opt-in: adding `:calendex`
to fetch a date picker starts no processes. And `scenic-widget-contrib` is a
path/git dep in every constellation app already, so nobody is paying a
packaging cost either way. It is also worth noting that the picker has **no
design doc anywhere** — `scenic-widget-contrib` has ~20 handover and plan
documents at its root and not one of them mentions it. It is not a load-bearing
part of that library's identity.

**And there is a real second consumer.** `MyJournal` uses one
(`my_journal.ex:383-388,223-228`) and merlinex's `MyTodos` uses two
(`my_todos.ex:1874-1892`). Moving it means fixing four call sites in merlinex —
which they need anyway, because all four are missing names (§5.1). Bundling the
move with the name fix makes one careful commit out of two overdue ones.

**The migration is not free**, and this repository is the one that would pay
it: `TodoDetailsPane` has two pickers whose lifecycle has already cost a day
(`USER_STORIES.md:280-347`, including a refactor that took the suite from 12/14
to 1/14 and was reverted). **Do the move after M1 ships and the suite is
green**, not during it, and change only the module name in the first commit.

---

## 8. Risks and open questions

**Risks**

1. **The `meta`-date vs date-tag split is a fork in the road, not a detail.**
   TodoMe writes dates to `meta`; `Memelex.My.Calendar`'s entire API reads date
   *tags*; `WikiSqlite.find_all/1` can only query by tag; the web UI writes
   day-notes with neither. Version one can paper over it by scanning in Elixir
   (all existing implementations do), but the question "which is canonical" has
   to be answered before recurrence or any date index — and answering it means
   a backfill over real user data. **Never against
   `/home/jedi/Telamon/telamon-home-backup/memex/JediLuke`** without a backup
   and an explicit decision.
2. **This feature has been abandoned before.** flamelex has four
   commented-out generations of the Diary/Journal menu, a fully dead
   `diary_api.ex`, a live menu calling a function that does not exist, a
   0-byte `my_reminders.ex` and a 200-line fully-commented `reminder_agent.ex`;
   `MERLINEX_PLAN.md` still has the box unticked. That is five previous
   attempts at the time dimension across two repos. The failure mode is
   visible in the wreckage: each one started at the *view* and never got a
   model. Starting at `Calendex.Core` is the direct response to that, and is
   the reason M1 puts pure modules before pixels.
3. **Scale.** Every implementation so far pulls `Wiki.all()` and buckets in
   memory. That is honest at today's size and is why a `Source` behaviour is in
   the design — the point where it stops working should be a swap of one
   module, not a rewrite. Nobody has measured it.
4. **The `DatePicker` init-crash class is not fully understood.**
   `USER_STORIES.md:329-347` documents a fix that should have worked and made
   things ten times worse, and the reason is still unknown even after the
   naming root cause was found. A calendar is the component most likely to
   surface it again. Treat a green suite after M1 as evidence, not proof.
5. **A third view mode changes `layer_set`.** Switching to `:calendar` triggers
   a full rebuild of every layer (`root_scene_renderizer.ex:53-60`). That is
   correct and intended, but it is also the situation where the `TextField` in
   the tools bar has been seen dying (`USER_STORIES.md:305-308`, unconfirmed).
   Adding a mode adds a third way to hit it.
6. **Two hosts, one week-spread semantic.** merlinex spreads a
   `the_week_beginning_on` planned date across all seven days
   (`calendar_store.ex:406-418`); TodoMe collapses it to the first
   (`lib/core/dates.ex:43-48`). Both are defensible. A shared library must pick
   one and one host's behaviour changes.
7. **Repo sprawl.** This is a seventh checkout in a constellation that is
   already hard to build. Mitigated by starting it *inside* this repo under a
   `Calendex` namespace with its own boundary, and splitting it out when
   merlinex actually adopts it — the boundary test is what makes that split
   mechanical rather than archaeological.

**Open questions**

1. **Is the calendar a view of TODOs, or a view of the memex?** Version one as
   scoped is the former for TodoMe and the latter for merlinex, which the
   `Source` behaviour accommodates — but the *product* answer decides whether a
   journal entry, a meeting and a daily briefing are peers of a TODO on the
   same grid, or a different app. §1.5 shows the memex cannot currently answer
   it: three incompatible day conventions.
2. **Sunday or Monday?** Everything in the constellation is Sunday-first —
   `MyCalendar` (`:990-1009`), `DatePicker`, `My.Calendar.this_week/0`
   (`:41-49`), `TodoMe.Core.Dates.week_range/1` (`:28-31`). Consistent, and
   consistently unconfigurable. Make it an option in `Core.Grid` from the
   start, because retrofitting it means touching every caller.
3. **Timezone.** `My.Calendar.today/0` carries `# TODO use my current timezone
   here (but save everything in UTC or unix time)` (`:37`). Everything is
   `Date.utc_today()`. For a user east or west of UTC this already means the
   calendar's "today" is wrong for part of every day. Cheap to fix now, and it
   becomes a data-migration question the moment times are stored.
4. **Should `Calendex` own the *agenda* too?** `My.Calendar.agenda/1` already
   returns the sorted grouped list (`:180-185`). An agenda list is a different
   widget over the same projection, and would close `PR-VIEW-12` (daily /
   weekly / monthly time-bucketed views) nearly for free. It is deferred here
   only to keep M1 small — but if the grid and the agenda ship together, the
   `Source` seam gets exercised by two consumers immediately, which is the
   fastest way to find out whether it is the right seam.
5. **Does merlinex actually adopt it?** The whole "library, not a feature"
   argument rests on a second host. If merlinex is not going to be touched
   again, this is a TodoMe feature wearing a library's clothes — still worth
   the pure `Core` modules, not worth the separate repo. Worth asking before
   step 4 of M1.
