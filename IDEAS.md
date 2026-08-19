# Ideas

What the ancestors did, wanted, or wrote down — so that no product idea is lost
just because the code that held it was not ported.

Sources, all read on 2026-08-18:

| Ancestor | Path |
|---|---|
| todo_app | `R/todo_app` |
| flamelex | `R/flamelex` (`lib/gui/components/memex/my_todos/`, `docs/`) |
| merlinex | `R/merlinex` (`lib/gui/components/my_todos/my_todos.ex`, 2495 lines) |
| merlinex-web | `R/merlinex-web` (merlinex + `lib/web/`) |
| memelex | `R/memelex/lib/api/my_*.ex` |

`R` = `/home/jedi/Telamon/telamon-home-backup/workbench/flx`.

---

## 1. Where TodoMe already exceeds every ancestor

Nothing here needs doing; it is recorded so the comparison is honest.

- **The filter and sort vocabulary is a superset.** `Core.Query` implements all
  twelve of merlinex's filters and `Core.Sort` all six of its sorts, plus
  `:high_priority` and `:active`. flamelex shipped five sorts and no title sort.
- **The Kanban board is new.** No ancestor had one for TODOs. The only prior
  "kanban" is `Memelex.My.Projects.for_kanban/1`, which groups *project tasks*
  by a `status_*` tag — a different data model (see §4).
- **Full keyboard operation.** flamelex's `docs/todo_keyboard_navigation_plan.md`
  specifies j/k, Home/End, PgUp/PgDn, Enter, Space, delete, `n`, `/` as *missing*
  features. All of them exist here, and `GUI.Commands` is the single table that
  binds them, documents them and drives the `?` overlay.
- **Search is wired.** flamelex's `docs/memex_features_spec.md` lists it under
  "Unimplemented/Placeholder: search functionality (button exists, not wired)".
- **The history timeline is real.** Same doc lists "Timeline view (placeholder in
  detail view)". `Core.History` + the details pane render it.
- **The rendering contract.** Permanent layers, no component churn, spex that
  drive the real window. flamelex's equivalent was a 1150-line renderizer.

---

## 2. Built in an ancestor, absent here

Ranked by how much of the TODO product they carry.

1. **Calendar / agenda view** — merlinex `MyCalendar` (1215 lines): a month grid
   where each day is a `#DAY` tidbit, with a green dot for days that have content
   and an orange dot for days that have TODOs. TodoMe stores `due_date` and
   `planned_date` and can filter on them, but has no view that puts a TODO on a
   calendar. This is the largest single gap in the TODO feature itself.

   *Decided 2026-08-18:* arguably in scope rather than a separate app. TODOs,
   diary and calendar are one personal-organiser concern, and a TODO with a
   `planned_date` and no calendar to see it on is half a feature. Sits behind
   the sturdiness work, not in front of it.
2. **Priority ladder above 89** — flamelex used the Fibonacci sequence to 610.
   Capped at 89 here deliberately (`DEVIATIONS.md`, T14). Recorded so the cap
   stays a decision rather than an accident.
3. **Tag filtering.** `Widgets.TagsRow` *displays* tags; nothing filters by them.
   `Memelex.My.TODOs.all(tagged: tag)` already exists and is unused.
4. **Jump to a TODO by uuid from outside.** merlinex's `MyTodos` accepts
   `pending_todo_uuid` and auto-selects on open — the hook that let another
   screen (or an agent, or a CLI) say "show me this one".
5. **Memex environment switching in-app** — merlinex `memex_settings/` +
   `profile_editor.ex`. TodoMe needs `TODOME_MEMEX_DIR` and a restart.
6. **A browser front-end** — merlinex-web: Bandit + WebSocket + `lib/web/serializer.ex`,
   same Elixir backend, browser as a second view. Its design doc is explicit that
   this is local-first (browser to localhost), not SaaS, with a hosted version as a
   later option that only adds auth. TodoMe is Scenic-only.
7. **The wider memex around the TODO** — flamelex's rapid selector (collections
   mantel / story river / lens), sidebar, hypercards with links and backlinks;
   merlinex's `my_journal` and its "journal today" button. `PLAN.md` §4 rules
   these out of scope on purpose. The idea worth keeping is not the three-panel
   chrome, it is *being able to walk from a TODO into the rest of the memex*.

   *Decided 2026-08-18:* links are **host-dependent**, and that is the design.
   Standalone TodoMe must stay a TODO app — it has nowhere to navigate to, so a
   link renders as a reference and goes nowhere. Embedded in a host that owns
   the rest of the memex, the same link is a navigation event the host handles.
   That means the link data belongs on the TidBit (memelex already has
   `Wiki.link/2` and backlinks), and the *resolution* belongs to the host, not
   to TodoMe. Whatever we build must not assume a navigator exists.
8. **Agent-managed work** — merlinex `my_agents/`, `agent_huddle/`,
   `shared/pipeline_renderer/`, `Memelex.My.Agents`. An agent that picks up,
   triages or completes TODOs is the whole reason merlinex existed.
9. **Bulk "clear completed"** — todo_app had it (`clear_completed/0`); nothing
   since has a bulk operation of any kind.
10. **A live clock** — todo_app's `live_clock.ex`. Trivial, but the status bar is
    the natural home for "now", and every date filter is relative to it.

---

## 3. Wanted everywhere, built nowhere

These have never existed in any of the five codebases. They come from
flamelex `docs/memex_features_spec.md` §"Unimplemented", `docs/todo_system_analysis.md`
§"Missing Features", and the wishlist comment at the head of
`todo_details_renderizer.ex`.

**Task structure**
- Sub-tasks. A placeholder tile has been drawn in flamelex's detail view since
  the beginning and never filled.
- Recurring tasks with a schedule — the file's opening line is "Life Admin
  Automations: repeated tasks", which is the thing that motivated the app.
- Templates; smart collections; tag inheritance from a parent tidbit.
- Links and backlinks between a TODO and the tidbit it came from.

**Time**
- Reminders and notifications. `Memelex.My.Reminders` exists as an **empty file** —
  the intent is older than any implementation.
- Daily / weekly / monthly views; external calendar sync.
- Progress indicators, streaks, daily goals.

**Input**
- Natural-language capture ("Meet John on Friday at 3 PM").
- Context-aware creation: from selected text, from a `# TODO` code comment.
- AI-suggested prioritisation — the obvious use of the memex being local.

**Lifecycle**
- Convert a completed TODO into a journal entry.
- Bulk operations; export/import (CSV / JSON / PDF).
- User-customisable keybindings. `GUI.Commands` is already the one table that
  would need to become data-driven.

**Deliberately not ours** (recorded so it is not re-proposed): collaboration,
task assignment, sharing, cloud sync, end-to-end encryption, mobile. The
wishlist lists them; a single-user local-first memex client does not want them.

---

## 4. Platform capacity already paid for and unused

`Memelex.My.TODOs` exports these; TodoMe calls none of them.

| Function | What it gives us |
|---|---|
| `add_note/2`, `append_description/2` | Append to a TODO without opening the editor — the natural "log a thought against this task" |
| `add_action/2` | A named next action, distinct from the description |
| `log/2` (`Wiki.rec_history/2`) | Write our own history entries; the timeline currently only shows what saves happen to produce |
| `schedule_this_week/1` | One-keystroke "do this week" — planned_date without a date picker |
| `action_date_passed?/1`, `filter(:action_date_passed)` | A third date axis beyond due and planned |
| `all(tagged: tag)` | §2.3 above |
| `current/0` / `selected/0` | "The TODO I am working on right now". Both are stubbed `nil` in memelex with a comment saying a GUI must own the selection — **TodoMe's `ViewStore` is exactly that owner.** Worth a MEMELEX_PROPOSALS entry. |

Other memelex APIs the memex already carries: `My.Projects` (projects with
goals, milestones, participants, resources, a plan and a report; tasks grouped
by `status_*` tag into a kanban), `My.Journal`, `My.Collections`, `My.Calendar`,
`My.People`, `My.Meetings`, `My.Bills`, `My.Books`, `My.Notes`, `My.Snippets`.
A TODO that belongs to a project, or that is linked to a person or a meeting, is
already expressible in the store.

---

## Reading this list

Nothing here is scheduled. Items in §2 are ports with a known shape; items in §3
are product design work; §4 is cheap because the storage already exists. When one
of them is picked up, move it into `PLAN.md` and delete it from here.
