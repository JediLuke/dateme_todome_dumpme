# TodoMe Product Requirements

Archaeology pass over the four ancestor applications and the memelex platform,
verified against source on **2026-08-23**. This document turns the inherited
feature spectrum into testable requirements and reports each one's status
against TodoMe as it ships today (branch `main`, 0.2.0-unreleased).

Statuses: **Met** / **Partial** (what's missing is stated) / **Absent** /
**Deliberately excluded** (with the ruling cited). Provenance distinguishes
*implemented* (code read), *stubbed* (skeleton or commented-out code), and
*doc/wishlist only*. `R` = `/home/jedi/Telamon/telamon-home-backup/workbench/flx`.

---

## 1. Sources

| Ancestor | Path | Read for this pass | How far it got |
|---|---|---|---|
| flamelex | `R/flamelex` | `lib/gui/components/memex/my_todos/` (checklist + todo_hypercard, all 11 files), `hypercard/`, `hyper_line/neo_hypercard.ex` (grep), `docs/memex_features_spec.md`, `docs/todo_system_analysis.md`, `docs/todo_keyboard_navigation_plan.md`, `docs/TODO_FEATURE_COMPLETE_SUMMARY.md` | List + split detail view with filters, multi-select status filter, sorts, create dialog, Fibonacci ladder to 610; keyboard nav planned but never shipped; timeline and sub-tasks were placeholder tiles |
| merlinex | `R/merlinex` | `lib/gui/components/my_todos/my_todos.ex` (2495 lines), `my_calendar/my_calendar.ex`, `my_journal/my_journal.ex`, `memex_settings/`, `dialogs/` (link_search, open_memex, new_memex), `hyper_card/`, `my_agents/`, `agent_huddle/`, `shared/`, `lib/gui/scenes/root/` | The furthest GUI: working search, detail popup with inline edit + timeline, calendar with TODO cross-navigation, link dialog + link chips, memex open/create dialogs, full agent management |
| merlinex-web | `R/merlinex-web` | `lib/web/` (router, ws_handler, serializer, supervisor), `docs/web_frontend_design.md`, `docs/flamelex-my-todos.md` | Bandit + WebSocket browser front-end, local-first by design; serves **agents and memex management only** — TODOs never reached the wire |
| todo_app | `R/todo_app` | `lib/api/todo_app_api.ex`, `lib/core/` (state/reducer), `lib/gui/components/` (todo_item, live_clock), `lib/gui/scenes/root/root_scene.ex` | Minimal, not memelex-backed: quick-add input, all/active/completed filter tabs, clear-completed, live clock |
| memelex | `R/memelex` | `lib/structs/memex_concepts/tidbit.ex` (837 lines, full read), `lib/memelex/schemas/tidbit.ex`, `lib/memelex/wiki_sqlite.ex`, `lib/api/my_wiki.ex` (full read), `lib/api/my_todos.ex`, all 24 other `lib/api/my_*.ex`, `lib/utils/` (wiki_search, link_parser, link_sync, backups, sync), `lib/memelex/doctor.ex`, `lib/memelex/import.ex`, `lib/agents/system_agents/reminder_agent.ex`, `lib/structs/memex_concepts/` (project v01/v02, collection) | The shared store. Far more capability than any GUI has surfaced: comments, typed links, computed collections, calendar-by-tag, fuzzy search, settings-in-memex |
| TodoMe (baseline) | this repo | `README.md`, `ARCHITECTURE.md`, `DEVIATIONS.md`, `CHANGELOG.md`, `DEEP_DIVE.md` (§6), `PLAN.md` (scope sections), `PLAN_PASS2.md` (§7b), `IDEAS.md`, all of `lib/`, `test/core/sort_test.exs` | — |

---

## 2. Requirements

### 2.1 Capture (PR-CAP)

| ID | Requirement | Provenance | Status |
|---|---|---|---|
| PR-CAP-01 | A modal dialog creates a TODO with title (required, validated), description, priority, status and dates. | flamelex `todo_list.ex` reducer `:create_todo`, dialog spec `R/flamelex/docs/memex_features_spec.md:123-131`; merlinex `my_todos.ex:2218` (`render_new_todo_popup`) | **Met** — `lib/gui/components/new_todo_dialog.ex`, spex 05 |
| PR-CAP-02 | A TODO can be captured by typing into an always-visible input and pressing Enter — no dialog round-trip. | todo_app, implemented: `R/todo_app/lib/gui/scenes/root/root_scene.ex:110-135` (codepoint buffer) + `lib/api/todo_app_api.ex:11` | **Absent** — TodoMe's fastest capture is `n` → dialog → Create |
| PR-CAP-03 | A note/thought can be appended to a TODO without opening the editor. | memelex, implemented: `My.TODOs.add_note/2`, `append_description/2` (`R/memelex/lib/api/my_todos.ex:76-100`); no ancestor GUI | **Absent** (IDEAS §4) |
| PR-CAP-04 | A TODO can carry named next actions distinct from its description. | memelex, implemented: `add_action/2` (`my_todos.ex:71-74`), meta `"actions"` list (`tidbit.ex:319-341`) | **Absent** — never rendered or written by any GUI |
| PR-CAP-05 | Natural-language capture ("Meet John on Friday at 3 PM") parses dates from the title. | wishlist only: `R/flamelex/.../todo_details_renderizer.ex:57-59` head comment | **Absent** |
| PR-CAP-06 | Context-aware creation: from selected text, from a `# TODO` code comment. | wishlist only: `R/flamelex/docs/todo_system_analysis.md` §Advanced | **Absent** — host-dependent by nature (cf. IDEAS §2.7 decision) |
| PR-CAP-07 | TODO templates for recurring shapes of work. | wishlist only: `todo_system_analysis.md` §Advanced | **Absent** |
| PR-CAP-08 | Creating a TODO is exactly one storage write and one `:tidbit_saved` event. | TodoMe decision (`DEVIATIONS.md` P0.4) | **Met** — `lib/memex/todos.ex` `create/1` |

### 2.2 Viewing, filtering, search (PR-VIEW)

| ID | Requirement | Provenance | Status |
|---|---|---|---|
| PR-VIEW-01 | The filter vocabulary covers the union of every ancestor's: all, top-priority-N, active, high-priority, this week, this month, next 30 days, overdue, needs-triage, newest/oldest/random N, done, cancelled. | flamelex 11 filters `R/flamelex/.../checklist/todo_list.ex:246-265`; merlinex 12 `R/merlinex/.../my_todos.ex:72-85` | **Met** — 14 filters, `lib/gui/components/tools_bar.ex:27-42`, `lib/core/query.ex` |
| PR-VIEW-02 | Sorts: default, priority both directions, created-date both directions, title both directions; "high first" puts the most urgent (lowest Fibonacci number) at the top. | flamelex 5 sorts `todo_list.ex:280-287`; merlinex 6 incl. title, and explicitly "High priority first = lower numbers first" (`my_todos.ex:1195-1198`) | **Partial** — all 7 exist (`lib/core/sort.ex`) but the priority direction is inverted vs. the ancestor semantics: `:priority_high` sorts by `-priority` (`sort.ex:11-18`), and `test/core/sort_test.exs:16` enshrines P8 before P1 under "high first", although TodoMe's own dialog labels P1 "now" and P13 "someday" |
| PR-VIEW-03 | Statuses can be filtered as a multi-select, combinable with the main filter (e.g. show in-progress + blocked only). | flamelex, implemented: `LukesMultiSelect` status filter, `todo_list.ex:270-277` | **Absent** — TodoMe has no in-progress/blocked list filter at all; not recorded in IDEAS.md |
| PR-VIEW-04 | Live search over title + description of the **whole** collection, with a clear affordance. | merlinex, implemented: `my_todos.ex:1095-1102`, input handling `:310-330`, clear `:447-453`; flamelex had only an unwired button (`memex_features_spec.md` §Unimplemented) | **Met** — `Core.Query.search/2`, whole-collection rule in `CHANGELOG.md`, spex 04 |
| PR-VIEW-05 | Fuzzy search (similarity-ranked, typo-tolerant). | memelex, implemented: Jaro-distance search with cutoff, `R/memelex/lib/utils/wiki_search.ex:60-82` | **Absent** — TodoMe search is substring-only |
| PR-VIEW-06 | Filter by tag, including any-of / all-of combinations, with the tag vocabulary offered from the store. | memelex, implemented: `My.TODOs.all(tagged:)` (`my_todos.ex:144-156`), `tag_search` any_of/all_of/untagged (`wiki_search.ex:108-120`), `My.Wiki.all_tags/0` (`my_wiki.ex:99-103`) | **Absent** — `Widgets.TagsRow` displays, nothing filters (IDEAS §2.3) |
| PR-VIEW-07 | A Kanban board over the whole collection, one column per status, with counts, derived from `all` not `visible`. | no ancestor had one for TODOs (only `My.Projects.for_kanban/1`, `R/memelex/lib/api/my_projects.ex:95`) | **Met** — `lib/core/kanban.ex`, `kanban_pane.ex`, spex 10 |
| PR-VIEW-08 | Cards visually encode status colour, priority badge, overdue, tags and completion, with title ellipsis. | flamelex spec `memex_features_spec.md:107-120`; merlinex `my_todos.ex:1717-1761` | **Met** — `lib/gui/widgets/todo_card.ex`, `lib/core/colors.ex` |
| PR-VIEW-09 | A visible count ("N of M" / "N match"). | merlinex header `my_todos.ex:1463` | **Met** — `status_bar.ex` |
| PR-VIEW-10 | Empty states name the filter or search that produced them. | merlinex `my_todos.ex:1620` | **Met** — asserted in spex 03/04/06 (`PLAN_PASS2.md` §7b) |
| PR-VIEW-11 | Scrollable list with scrollbar and turbo scroll (hold Shift). | flamelex `todo_list_user_input_handler.ex:15-20`; merlinex scrollbar `my_todos.ex:1763` | **Met** — `todo_list_pane.ex:39-146` |
| PR-VIEW-12 | Daily / weekly / monthly time-bucketed views. | wishlist only: renderizer head comment §Custom Views | **Absent** |
| PR-VIEW-13 | Progress indicators, streaks, daily goals. | wishlist only: same comment §Gamification | **Absent** |
| PR-VIEW-14 | Saved/smart views: a named, computed collection (by tag query, search, or backlinks) usable as a filter. | memelex, implemented: `My.Collections.resolve/1` for `ordered_list` / `tag_query` / `backlinks` / `search` collections, `R/memelex/lib/api/my_collections.ex:149-195` | **Absent** in every GUI — the *backend* exists, contra IDEAS §3 (see §5.3) |

### 2.3 Editing (PR-EDIT)

| ID | Requirement | Provenance | Status |
|---|---|---|---|
| PR-EDIT-01 | Details pane edits status, priority, due and planned dates via dropdowns/pickers that save immediately. | flamelex `todo_details_renderizer.ex:475-565`; merlinex detail edit mode `my_todos.ex:849-1086` | **Met** — `todo_details_pane.ex:139-160` |
| PR-EDIT-02 | Title and description edit together with explicit Save/Ctrl+S/Cancel; the draft is immune to incoming snapshots. | flamelex `tidbit_reducer` edit lifecycle (scope-ruled down, `PLAN.md:496-505`); merlinex `detail_edit_form` | **Met** — spex 07; `ARCHITECTURE.md` §what is not in a store |
| PR-EDIT-03 | The priority ladder offers the full Fibonacci sequence to 610. | flamelex, implemented: `todo_details_renderizer.ex:550-565` | **Deliberately excluded** — capped per `DEVIATIONS.md` T14 / IDEAS §2.2. NB the documents say the cap is 89 but the shipped ladders stop at **21** (`todo_details_pane.ex:36-44`) and **13** (`new_todo_dialog.ex:31-39`) — see §4.1 |
| PR-EDIT-04 | One-gesture priority bump ("more urgent"). | memelex, implemented: `modify(%{priority: :higher})`, `R/memelex/.../tidbit.ex:587-604` | **Absent** |
| PR-EDIT-05 | Description renders as light markdown with clickable inline `memex://` links (headers, bullets, bold, code spans). | merlinex, implemented: `hyper_card/content_parser.ex:56`, `hyper_card/renderizer.ex:347-356` | **Absent** — TodoMe renders plain text |
| PR-EDIT-06 | Tags can be added, removed and replaced from the UI. | memelex, implemented: `modify` `add_tags`/`remove_tags`/`replace_tags` (`tidbit.ex:259-278`), `My.Wiki.tag/2` (`my_wiki.ex:126-130`); no ancestor TODO GUI shipped it ("Tags/labels management" unimplemented, `memex_features_spec.md` §Unimplemented) | **Absent** |
| PR-EDIT-07 | A field the editor did not touch can never be cleared by Save; validation failure leaves the record untouched. | TodoMe rule | **Met** — `lib/memex/todos.ex` `update_details/2` |

### 2.4 Dates and time (PR-DATE)

| ID | Requirement | Provenance | Status |
|---|---|---|---|
| PR-DATE-01 | Due date and planned date, including the week-based planned form (`the_week_beginning_on`), parsed defensively. | all ancestors; memelex `tidbit.ex:698-711` | **Met** — `lib/core/dates.ex:41-49` |
| PR-DATE-02 | One-keystroke "do this week" (planned date without a picker). | memelex, implemented: `schedule_this_week/1`, `my_todos.ex:572-585` | **Absent** (IDEAS §4) |
| PR-DATE-03 | Overdue and date-range filters operate on the action date (due, else planned), week-planned handled. | memelex `action_date_passed?/1` (`my_todos.ex:518-546`) | **Met** — `dates.ex:54-79`, `Query` `:overdue`/ranges |
| PR-DATE-04 | A month-grid calendar view: per-day cells, a dot for days with content and a dot for days with TODOs, day selection showing that day's TODO list. | merlinex, implemented: `my_calendar.ex` (`#DAY` tidbits `:5-9`, dots `:29-30,637-641`, day TODO list `:345-366`) | **Absent** — IDEAS §2.1 decision 2026-08-18: in scope, behind the sturdiness work |
| PR-DATE-05 | Calendar and TODO views navigate to each other: clicking a TODO on the calendar opens it in the TODO view; a dated TODO is visible on the calendar. | merlinex, implemented: `{:navigate_to_todo, uuid}` (`my_calendar.ex:450`) consumed via `pending_todo_uuid` (`root_scene_renderizer.ex:638`, `my_todos.ex:109-171`) | **Absent** |
| PR-DATE-06 | The date-tag doctrine is usable: a TODO tagged `YYYY-MM-DD` participates in agenda queries (`tidbits_for_date`, `upcoming/agenda(n)`, `calendar_event`). | memelex, implemented: `My.Calendar` (`my_calendar.ex:1-33, 79-180`) | **Absent** — TodoMe knows only `meta` dates, never date tags |
| PR-DATE-07 | Reminders with notify, acknowledge and snooze. | stubbed only: `My.Reminders` is a 0-line file (`R/memelex/lib/api/my_reminders.ex`); a full ReminderAgent skeleton (pending/ack/snooze/check loop) exists entirely commented out (`R/memelex/lib/agents/system_agents/reminder_agent.ex`); the oldest TidBit struct had `remind_me_datetime`/`ack_reminder` (commented, `tidbit.ex:774-800`) | **Absent** — the intent is older than any implementation |
| PR-DATE-08 | Recurring tasks with a schedule. | wishlist only: "Life Admin Automations: repeated tasks" (`todo_details_renderizer.ex:9`); memelex doctrine already answers the data shape — one tidbit per occurrence, each date-tagged (`my_calendar.ex:14`) | **Absent** — the motivating feature of the whole lineage |
| PR-DATE-09 | A live clock ("now") in the chrome; date filters are relative to it. | todo_app, implemented: `live_clock.ex` | **Absent** |
| PR-DATE-10 | External calendar sync (Google/Outlook). | wishlist only: renderizer head comment §Integration | **Absent** — candidate for the "not ours" list but no ruling recorded |

### 2.5 Task structure and memex relationships (PR-STRUCT)

| ID | Requirement | Provenance | Status |
|---|---|---|---|
| PR-STRUCT-01 | Sub-tasks: a TODO can have child TODOs, visible and completable from the parent's details. | placeholder only in flamelex (`todo_details_renderizer.ex:281` — "Sub-tasks / No sub-tasks" tile); **the storage already exists**: the SQLite `links` table carries a `kind` column (`R/memelex/lib/memelex/wiki_sqlite.ex:795-818`), so `kind: "subtask"` links are storable today | **Absent** |
| PR-STRUCT-02 | Link a TODO to any tidbit via a search dialog (recent tidbits by default, filter-as-you-type). | merlinex, implemented: `dialogs/link_search_dialog.ex`, wired to `Memelex.My.Wiki.link/2` in `root_scene.ex:632-649` | **Absent** |
| PR-STRUCT-03 | Display link and backlink chips on an open TODO; clicking one is a navigation event the host resolves (standalone: renders as an inert reference). | merlinex, implemented: chips with outgoing/incoming colours (`hyper_card/renderizer.ex:63`), click navigation (`hyper_card.ex:275`) | **Absent** — host-dependent resolution per IDEAS §2.7 decision 2026-08-18; the chip display itself has no host dependency |
| PR-STRUCT-04 | `memex://` links typed into a description are parsed and kept in sync with the `links`/`backlinks` fields automatically. | memelex, implemented: `My.Wiki.sync_links/1` (`my_wiki.ex:306`), `Utils.LinkParser` / `Utils.LinkSync` | **Absent** — TodoMe writes descriptions without ever calling it |
| PR-STRUCT-05 | Comment threads on a TODO: append a comment, read the ordered thread. | memelex, implemented: `My.Wiki.add_comment/3` + `comments_for/1` — each comment is a first-class tidbit tagged `tidbit_comment`, ordered by `parent.meta.comments` (`my_wiki.ex:157-208`) | **Absent** in every GUI ever built; not recorded in IDEAS.md |
| PR-STRUCT-06 | A TODO can belong to a project; the project view groups its tasks (kanban by `status_*` tag; V02 keeps a `tasks` uuid list, plus status/health/budget/done_when). | memelex, implemented: `My.Projects` `for_kanban/1`, `summary/1`, `active/0` (`my_projects.ex:65-131`); `V02.Project` struct (`v02/project.ex:20-35`) | **Absent** |
| PR-STRUCT-07 | A TODO can be added to an ordered collection, and its memberships shown. | memelex, implemented: `My.Collections.add_to/2` (`my_collections.ex:102-123`), `member_of_these_collections` meta (`tidbit.ex:607-664`) | **Absent** |
| PR-STRUCT-08 | Tag inheritance from a parent tidbit. | wishlist only: `todo_system_analysis.md` §Advanced | **Absent** |
| PR-STRUCT-09 | Walk the neighbourhood of a TODO: a bounded links+backlinks graph view. | memelex, implemented: `My.Wiki.graph_walk/2` BFS returning `{uuid, title, depth, link_count, backlink_count, tags}` (`my_wiki.ex:234-280`) | **Absent** |

### 2.6 Lifecycle (PR-LIFE)

| ID | Requirement | Provenance | Status |
|---|---|---|---|
| PR-LIFE-01 | One canonical status vocabulary shared by every memex client; `nil` is untriaged. | flamelex `todo_details_renderizer.ex:475-482`; memelex `tidbit.ex:427-434` + migration 20260816000001 | **Met** — `lib/core/status.ex` sourced from `Memelex.TidBit.todo_statuses/0` |
| PR-LIFE-02 | Complete / reopen in one gesture (Space, checkbox, button). | flamelex reducer `{:mark_todo_complete, uuid}`; merlinex; todo_app `toggle_todo` | **Met** — spex 09 |
| PR-LIFE-03 | Step a TODO through the status pipeline (`<` / `>`). | TodoMe innovation | **Met** |
| PR-LIFE-04 | Delete is soft (`deleted?`/`deleted_at`) and always confirmed. | flamelex reducer `{:delete_todo, uuid}`; `My.Wiki.delete` | **Met** — `confirm_delete.ex`, `todos.ex` `delete/1` |
| PR-LIFE-05 | Soft-deleted TODOs can be listed and restored (a trash). | store-only: `deleted?`/`deleted_at` fields exist and `WikiSqlite.all/1` "excludes deleted by default" (`wiki_sqlite.ex:38-46`), implying the inclusive read; no GUI ever built one | **Absent** |
| PR-LIFE-06 | Bulk "clear completed". | todo_app, implemented: `todo_app_api.ex:35-39` | **Absent** (IDEAS §2.9) |
| PR-LIFE-07 | Multi-select and bulk operations generally (Shift+arrows select, act on many). | wishlist only: `todo_system_analysis.md` Phase 4; `todo_keyboard_navigation_plan.md` next steps | **Absent** — also "Explicitly not in this pass", `PLAN_PASS2.md` §7b |
| PR-LIFE-08 | A history timeline on the open TODO, newest first, malformed entries tolerated, truncation announced. | merlinex, implemented: `my_todos.ex:2008-2059`; flamelex only a placeholder tile (`todo_details_renderizer.ex:280`) | **Met** — `lib/core/history.ex`, details pane |
| PR-LIFE-09 | TodoMe writes its own history entries for meaningful actions, so the timeline records intent, not just saves. | memelex, implemented: `My.TODOs.log/2` → `Wiki.rec_history/2` (`my_todos.ex:102-107`, `my_wiki.ex:132-134`) | **Absent** (IDEAS §4) |
| PR-LIFE-10 | Convert a completed TODO into a journal entry. | wishlist only: `todo_system_analysis.md`; the journal substrate is implemented (`My.Journal`, `R/memelex/lib/api/my_journal.ex`; merlinex `my_journal.ex` list+detail+today button) | **Absent** |
| PR-LIFE-11 | Export/import of TODOs (CSV / JSON / PDF). | wishlist only: renderizer head comment §Data Backup | **Absent** — nb memelex `Import` is memex-to-memex migration (`import.ex:180-547`), a different thing |

### 2.7 Keyboard and interaction (PR-KEY)

| ID | Requirement | Provenance | Status |
|---|---|---|---|
| PR-KEY-01 | Full keyboard operation: j/k/arrows, h/l columns, Home/End, PgUp/PgDn, Enter, Space, x/Delete (confirmed), n, /, Tab, Esc, `?`. | flamelex *planned only* (`todo_keyboard_navigation_plan.md`; shipped handler had just Shift-turbo and Escape, `todo_list_user_input_handler.ex`) | **Met** — `lib/gui/commands.ex`, spex 11 |
| PR-KEY-02 | One table binds keys, documents them, and renders the help overlay; a binding cannot exist undocumented. | TodoMe innovation | **Met** — `GUI.Commands` + `help_overlay.ex` |
| PR-KEY-03 | The cursor is a uuid that survives filter/search/external-write recomputes; completing under the cursor lands on the next row. | flamelex failure lesson (`ARCHITECTURE.md` §The cursor) | **Met** — `lib/core/cursor.ex` |
| PR-KEY-04 | User-customisable keybindings. | wishlist only: `todo_system_analysis.md` Phase 4 | **Absent** — `GUI.Commands` is the one table that would become data-driven (IDEAS §3); `My.Settings` `__system__:` tidbits are the natural store (PR-TID-05) |
| PR-KEY-05 | A TODO can be opened by uuid from outside the GUI (host, agent, CLI). | merlinex, implemented: `pending_todo_uuid` auto-select (`my_todos.ex:109-171`) | **Met** — `TodoMe.open/1` (`lib/todo_me.ex:52-53`); IDEAS §2.4 claims this is absent — see §4.2 |
| PR-KEY-06 | Full mouse parity: click select/open, checkbox complete, dropdowns, hover states. | all ancestors | **Met** — spex 06/09/10 |
| PR-KEY-07 | Drag a Kanban card to another column. | wishlist only (`DEEP_DIVE.md` §6 "drag-to-column later") | **Absent** — deferred by `PLAN_PASS2.md` §7b ("Explicitly not in this pass") |

### 2.8 Memex integration and environment (PR-MEMEX)

| ID | Requirement | Provenance | Status |
|---|---|---|---|
| PR-MEMEX-01 | A TODO is any `#TODO`-tagged TidBit; every other memex client sees the same records. | all ancestors | **Met** |
| PR-MEMEX-02 | All writes go through canonical Memelex setters, preserving tags, history and events. | memelex | **Met** — `lib/memex/todos.ex` (deviations recorded where a setter can't express the write, `DEVIATIONS.md` P0.4) |
| PR-MEMEX-03 | External writes (another client, an agent) refresh the UI live via the event bus. | memelex `:tidbit_saved`/`:tidbit_deleted` (`memelex_event_listener.ex:42-43`) | **Met** — `lib/memex/event_listener.ex`, headless test |
| PR-MEMEX-04 | Switch memex environments in-app: scan available memexes, open one, close it. | merlinex, implemented: `dialogs/open_memex_dialog.ex:36-81`; merlinex-web `memex:list_available`/`load`/`close` over WS (`ws_handler.ex:136-157`) | **Absent** — TodoMe needs `TODOME_MEMEX_DIR` + restart (IDEAS §2.5, which misattributes the ancestor UI — see §4.6) |
| PR-MEMEX-05 | Create a new memex in-app. | merlinex, implemented: `dialogs/new_memex_dialog.ex` | **Absent** — not recorded in IDEAS.md |
| PR-MEMEX-06 | Nothing at the storage boundary raises; malformed data surfaces in the status bar. | TodoMe rule (`ARCHITECTURE.md` invariants) | **Met** — `todos.ex` `safely/1`, `last_error` |
| PR-MEMEX-07 | The GUI publishes "the TODO I am working on" back to the platform (`My.TODOs.current/selected`). | memelex stubs returning nil with a comment that a GUI must own selection (`my_todos.ex:112-127`) | **Absent** — ViewStore is exactly that owner (IDEAS §4); MEMELEX_PROPOSALS candidate |
| PR-MEMEX-08 | Memex health and maintenance are reachable: doctor diagnose/treat, backup, sync, cross-memex import preview. | memelex, implemented: `doctor.ex:114-126, 367-380`; `utils/backups.ex`; `utils/sync.ex` (push/pull); `import.ex:180-547` | **Absent** from all GUIs — arguably a host concern, no ruling recorded |

### 2.9 Extensibility and hosting (PR-HOST)

| ID | Requirement | Provenance | Status |
|---|---|---|---|
| PR-HOST-01 | TodoMe embeds headlessly in a host that owns Memelex: stores + sources + panes are the public API. | TodoMe design (`ARCHITECTURE.md` §Embedding) | **Met** — 6-module boundary, `test/architecture/` |
| PR-HOST-02 | A local-first browser front-end: same Elixir backend, WebSocket bridge, serializer; hosted mode later adds only auth. | merlinex-web, implemented *for agents and memex management only* — `lib/web/{router,ws_handler,serializer}.ex`; TODOs were never serialized (`serializer.ex:10-16`); doctrine in `docs/web_frontend_design.md:5-13` | **Absent** for TODOs — the design intent stands, the TODO wire format was never built (see §4.5) |
| PR-HOST-03 | Agent-managed work: an agent can pick up, triage, comment on or complete TODOs; users see agent activity. | merlinex GUI (my_agents PPAA timeline, agent_huddle tabs incl. Tasks/Goals); memelex `My.Agents` run controls, goals with horizons, `remove_task`, agent DM channels (`my_agents.ex:321-575`), `My.Chat` (`my_chat.ex`) | **Absent** — "the whole reason merlinex existed" (IDEAS §2.8); no scope ruling either way is recorded |
| PR-HOST-04 | Collaboration, task assignment, sharing, cloud sync, E2E encryption, mobile. | wishlist source: renderizer head comment | **Deliberately excluded** — IDEAS §3 "Deliberately not ours" |

---

## 3. TidBit capability surface: what the store offers that the GUI does not

TodoMe is built around `%Memelex.TidBit{}` — yet `lib/` references the
`links`, `backlinks` and `type` fields **zero times** (verified by grep,
2026-08-23). This section inventories the whole struct and platform surface
and marks what TodoMe uses.

### 3.1 The struct, field by field

Source: `R/memelex/lib/structs/memex_concepts/tidbit.ex:24-60`.

| Field | What it carries | TodoMe today |
|---|---|---|
| `uuid`, `title`, `data` | identity, title, body | Used |
| `created`, `modified` | timestamps | Shown as tiles (`todo_details_pane.ex:358-360`) |
| `creator`, `modifier` | *who* created/last changed it — meaningful once agents write | **Unused** → PR-TID-01 |
| `type` | `["text"]`, `["struct", Module]`, `["external", "textfile"]` | **Unused** → PR-TID-02, PR-TID-03 |
| `tags` | incl. `#TODO`, date tags, membership tags | Read (filter to `#TODO`, display); never written → PR-EDIT-06, PR-VIEW-06 |
| `links`, `backlinks` | typed references; SQLite `links` table has a `kind` column (`wiki_sqlite.ex:795-818`) | **Unused** → PR-STRUCT-01..04, 09 |
| `status` | canonical column since migration 20260816000001 | Used |
| `history` | append-only log entries | Read (timeline); never written → PR-LIFE-09 |
| `deleted?`, `deleted_at` | soft delete | Written via delete; never read back → PR-LIFE-05 |
| `meta` | open map: `priority`, `due_date`, `planned_date`, `actions` list (`tidbit.ex:319-341`), `comments` uuid list (`my_wiki.ex:153-156`), `member_of_these_collections` (`tidbit.ex:607-664`) | Only priority + the two dates used → PR-CAP-04, PR-STRUCT-05, PR-STRUCT-07 |

### 3.2 Wiki operations over any TidBit

Source: `R/memelex/lib/api/my_wiki.ex` (full read).

| Operation | Lines | Surfaced by TodoMe? |
|---|---|---|
| `new/save/get/update/modify/delete` | 25-97, 296-303 | Yes (via `My.TODOs` + `Wiki.update`) |
| `all_tags/0` | 99-103 | No → PR-VIEW-06 |
| `find_all` by tag / by title, fuzzy `find` (Jaro cutoff) | 42-124; `utils/wiki_search.ex:60-120` | No → PR-VIEW-05/06 |
| `tag/2` (add tags) | 126-130 | No → PR-EDIT-06 |
| `rec_history/2` (write a log line) | 132-134 | No → PR-LIFE-09 |
| `link_string/1` — `[title](memex://uuid)` reference format | 140-142; `tidbit.ex:118-121` | No → PR-TID-04 |
| `add_comment/3`, `comments_for/1` | 157-208 | No → PR-STRUCT-05 |
| `backlinks_for/1`, `link/2`, `sync_links/1` | 222-232, 286-294, 306-308 | No → PR-STRUCT-02/03/04 |
| `graph_walk/2` (BFS neighbourhood) | 234-280 | No → PR-STRUCT-09 |

### 3.3 The `My.*` API sweep — all 25 modules

For each: what it offers over the same TidBit substrate, and the verdict for a
TODO GUI. "Stub" marks intent with no implementation.

| Module | What it provides | Verdict for TodoMe |
|---|---|---|
| `My.TODOs` (664) | the TODO domain: new/add_action/add_note/note/set_*/schedule_this_week/log/current/selected/filters | Core; unused parts drive PR-CAP-03/04, PR-DATE-02, PR-LIFE-09, PR-MEMEX-07 |
| `My.Wiki` (309) | §3.2 above | Core substrate |
| `My.Calendar` (186) | date-tag doctrine, `tidbits_for_date`, `upcoming/recent/between`, `events_only`, `agenda(n)` (`my_calendar.ex:1-33, 79-180`) | Directly in scope → PR-DATE-04/05/06; the calendar *API* already lives in memelex, not just in merlinex's GUI |
| `My.Journal` (128) | day-keyed journal entries as external-file tidbits, today/yesterday/relative | In scope for PR-LIFE-10 (convert to journal), and merlinex treated it as sibling of TODOs |
| `My.Collections` (221) | ordered + **computed** collections: `tag_query`, `backlinks`, `search`; `add_to/2` | In scope → PR-VIEW-14, PR-STRUCT-07 |
| `My.Projects` (131) | V01/V02 projects, `active/summary/for_kanban`; V02 has `tasks` uuid list, status/health/budget/done_when (`v02/project.ex:20-35`) | In scope → PR-STRUCT-06. NB a second task-like species exists: tidbits tagged `"task"` with structured data `{description, created_in_cycle, plans_at_creation, history}` (`doctor.ex:349-357`) — TodoMe should eventually state a position on TODO-vs-project-task unification |
| `My.Reminders` (0) | **empty file** | The oldest unpaid intent → PR-DATE-07 |
| `My.Agents` (648) | create/activate/deactivate, run controls (pause/step/walk/run/nudge/skip/approve), goals with horizons, `remove_task`, DM channels | → PR-HOST-03 |
| `My.Chat` (184) | channels/DMs/messages between members (users and agents), unprocessed-message tracking | Substrate for PR-HOST-03; out of standalone TODO scope |
| `My.Settings` (132) | per-memex settings as `__system__:` tidbits: `get/put/list_settings` | In scope as *the* store for TodoMe preferences (custom keys PR-KEY-04, saved filters) → PR-TID-05 |
| `My.People` (21) | person records | Out of TODO scope; a TODO linked to a person is expressible via links |
| `My.Meetings` (25) | meeting records | Same as People |
| `My.Bills` (49) | bill records (tag wrapper) | Out of scope; recurring-bills adjacency noted for PR-DATE-08 |
| `My.Books` (165) / `My.Literature` (29) / `My.Blog` (47) / `My.Docs` (26) | reading/writing domains | Out of scope, one-line: same tag-wrapper pattern |
| `My.Notes` (1) | a single comment: "abstract this one out into a behaviour" — stub | Intent marker only |
| `My.Snippets` (42) | external-textfile tidbits | Shows the `["external","textfile"]` type in real use → PR-TID-02 |
| `My.Images` (127) | save or link an image file into the memex as a tidbit | Attachment substrate: "attach an image to a TODO" is expressible today via links; recorded, no requirement raised |
| `My.VoiceMemos` (89) | record + transcribe voice memos as tidbits | Same — voice capture of a TODO is expressible; recorded only |
| `My.Music` (37) / `My.Passwords` (66) | stubs (bodies commented out) | Out of scope |
| `My.Info` (29) | nickname, timezone, current_time | Trivial; timezone is relevant to PR-DATE-09/date filters |

Platform, non-API: `Memelex.Doctor` (diagnose/treat data shapes), `Import`
(cross-memex preview/import), `Utils.Backups`, `Utils.Sync` → PR-MEMEX-08.

### 3.4 Requirements raised directly by the store surface

| ID | Requirement | Provenance | Status |
|---|---|---|---|
| PR-TID-01 | The details pane shows creator and modifier alongside created/modified — provenance matters once agents and other clients write TODOs. | struct fields `tidbit.ex:30-38` | **Partial** — timestamps shown (`todo_details_pane.ex:358-360`), authorship not |
| PR-TID-02 | TODOs whose `type` is `["external", "textfile"]` are recognised: body read from the file, "open externally" offered. | memelex, implemented: `TidBit.open/1` → `open_external_textfile` (`tidbit.ex:97-99`); `My.Snippets` creates them | **Absent** — TodoMe assumes `data` is inline text |
| PR-TID-03 | A non-text `data` payload (struct-typed tidbit tagged `#TODO`) must degrade gracefully, never crash query or render. | struct-typed tidbits are first-class (`tidbit.ex:295-306`) | **Absent** — `Core.Query.search/2` interpolates `todo.data` into a string (`query.ex:88`), which raises for map/struct data; nothing filters non-text TODOs out first |
| PR-TID-04 | Copy a TODO's memex reference (`[title](memex://uuid)`) to paste into any other tidbit. | memelex, implemented: `Wiki.link_string/1` (`my_wiki.ex:140-142`) | **Absent** |
| PR-TID-05 | TodoMe preferences (keybindings, default filter/sort, saved searches) persist in the memex itself as `__system__:` settings, so they travel with the data. | memelex, implemented: `My.Settings.get/put` (`my_settings.ex:16-40`) | **Absent** — TodoMe stores no preferences at all today |

---

## 4. Corrections to IDEAS.md

1. **§2.2 — the priority cap is not 89.** IDEAS (and `DEVIATIONS.md` T14)
   record a deliberate cap at 89. The shipped ladders stop at **21** in the
   details pane (`lib/gui/components/todo_details_pane.ex:36-44`) and **13** in
   the create dialog (`lib/gui/components/new_todo_dialog.ex:31-39`). Either
   the code drifted below the decided cap or the documents are stale; as
   written, the cap *is* an accident — the exact thing IDEAS said it must not
   be.
2. **§2.4 — "jump to a TODO by uuid from outside" is not absent.**
   `TodoMe.open/1` exists (`lib/todo_me.ex:52-53`) and drives
   `ViewStore.open_details/1`; `PLAN_PASS2.md` §7b lists "UUID deep-link
   (`TodoMe.open/1`)" as kept. What merlinex additionally had was *boot-time*
   pending selection (`my_todos.ex:109-171`); the runtime capability IDEAS
   declares missing is shipped. PR-KEY-05 is **Met**.
3. **§3 — smart collections are not "built nowhere".**
   `Memelex.My.Collections.resolve/1` implements computed collections of type
   `tag_query`, `backlinks` and `search`, plus recorded `ordered_list`
   (`R/memelex/lib/api/my_collections.ex:149-195`). No GUI surfaces them, but
   the backend is real — this moves the item from "product design work" (§3)
   to "platform capacity already paid for" (§4).
4. **§3 — links and backlinks are not "built nowhere".** merlinex shipped a
   complete link UI for tidbits: `LinkSearchDialog`
   (`R/merlinex/lib/gui/components/dialogs/link_search_dialog.ex`), a link
   button and clickable link/backlink chips on the hyper_card
   (`hyper_card/hyper_card.ex:250,275`, `hyper_card/renderizer.ex:63`), and
   the write path via `Memelex.My.Wiki.link/2`
   (`lib/gui/scenes/root/root_scene.ex:632-649`). It lived in the story-river
   view rather than the TODO popup, but "never existed in any of the five
   codebases" is wrong.
5. **§2.6 — the browser front-end never served TODOs.** merlinex-web's
   serializer and WS handler carry agents and memex management only
   (`R/merlinex-web/lib/web/serializer.ex:10-16`, `ws_handler.ex:77-179`);
   there is no TODO message type. The local-first doctrine IDEAS cites is
   accurate (`docs/web_frontend_design.md:5-13`), but "browser as a second
   view" of the *TODO list* is design intent, not built ancestry.
6. **§2.5 — wrong component credited for memex switching.** `memex_settings/`
   + `profile_editor.ex` edit *worker profiles* (its moduledoc,
   `memex_settings.ex:1-10`). The shipped environment-switching UI is
   `dialogs/open_memex_dialog.ex` (scan + open) and
   `dialogs/new_memex_dialog.ex` (create), plus merlinex-web's
   `memex:load`/`memex:close` (`ws_handler.ex:141-157`). The feature claim
   stands; the citation was wrong, and in-app *creation* went unrecorded.

Verified-accurate claims worth confirming: merlinex's 12 filters / 6 sorts and
flamelex's 5 sorts with no title sort (§1); the kanban being new for TODOs;
`My.Reminders` being an empty file; the `current/selected` nil stubs; the
`for_kanban` project grouping.

## 5. New findings — in the ancestors or the platform, never recorded in IDEAS.md

1. **Comments on any TidBit** — `My.Wiki.add_comment/3` / `comments_for/1`
   (`my_wiki.ex:157-208`): first-class comment tidbits with canonical thread
   order. A TODO discussion thread is storable today; no GUI anywhere has
   surfaced it. (PR-STRUCT-05)
2. **Typed relationships already storable** — the SQLite `links` table has a
   `kind` column (`wiki_sqlite.ex:795-818`). Sub-tasks — a §3 "built nowhere"
   item — are representable as `kind: "subtask"` links with no schema work.
   Meanwhile TodoMe's `lib/` references `links`/`backlinks`/`type` zero times.
   (PR-STRUCT-01)
3. **flamelex's status multi-select filter** — `LukesMultiSelect` over
   in-progress/done/cancelled, combinable with the main filter
   (`todo_list.ex:270-277`). TodoMe has no status filtering outside the board.
   (PR-VIEW-03)
4. **Automatic body-link sync** — `sync_links/1` + `Utils.LinkParser` parse
   `memex://` links out of `data` and maintain `links`/`backlinks`
   (`my_wiki.ex:306`). (PR-STRUCT-04)
5. **`graph_walk/2`** — bounded BFS over links+backlinks (`my_wiki.ex:234-280`):
   "walk from a TODO into the memex" already has its query. (PR-STRUCT-09)
6. **Fuzzy and tag search** — Jaro-similarity search with cutoff and
   `tag_search` any_of/all_of/untagged (`wiki_search.ex:60-120`), plus
   `all_tags/0` for a filter vocabulary (`my_wiki.ex:99-103`). (PR-VIEW-05/06)
7. **merlinex's markdown + inline-link description rendering** — headers,
   bullets, bold, code spans, clickable `memex://` chips
   (`hyper_card/content_parser.ex`, `renderizer.ex:347-356`). (PR-EDIT-05)
8. **todo_app's quick-add** — type into an always-visible buffer, Enter to
   create (`root_scene.ex:110-135`). Fastest capture in the lineage; TodoMe's
   is slower. (PR-CAP-02)
9. **Calendar↔TODO navigation shipped** — merlinex's calendar lists the
   selected day's TODOs and emits `{:navigate_to_todo, uuid}`
   (`my_calendar.ex:345-366,450`), landing in `pending_todo_uuid`. And the
   calendar *query* API (date tags, `agenda(n)`, `calendar_event`) is in
   memelex itself (`my_calendar.ex:1-33,180`), not just the merlinex GUI —
   the port is thinner than IDEAS implies. (PR-DATE-04/05/06)
10. **Reminder intent is old and detailed** — a fully sketched (commented-out)
    ReminderAgent with pending/ack/snooze and a check loop
    (`reminder_agent.ex`), and `remind_me_datetime` + `ack_reminder` on the
    oldest TidBit struct (`tidbit.ex:774-800`). (PR-DATE-07)
11. **One-gesture priority bump** — `modify(%{priority: :higher})`
    (`tidbit.ex:587-604`). (PR-EDIT-04)
12. **Settings live in the memex** — `My.Settings` `__system__:` tidbits
    (`my_settings.ex`): the natural home for TodoMe preferences and custom
    keybindings. (PR-TID-05, PR-KEY-04)
13. **A second task species** — tidbits tagged `"task"` with structured data
    `{description, created_in_cycle, plans_at_creation, history}` used by
    projects/agents (`doctor.ex:349-357`; `V02.Project.tasks`,
    `v02/project.ex:20-35`). TodoMe's data model has an unstated relationship
    to it. (PR-STRUCT-06)
14. **Maintenance surface** — `Doctor.diagnose/treat` (+ task-shape variants),
    memex-to-memex `Import.preview/preflight/import_all`, `Backups`,
    `Sync.push/pull_in` (`doctor.ex`, `import.ex`, `utils/backups.ex`,
    `utils/sync.ex`). (PR-MEMEX-08)
15. **Attachment substrates** — `My.Images` (save/link image files as
    tidbits) and `My.VoiceMemos` (record + transcribe). "Attach an image or
    voice memo to a TODO" is expressible via links today; recorded, no
    requirement raised yet.
16. **Commented-out filter wishlist** — flamelex's dropdown carries disabled
    entries `:next_month`, `:most_urgent`, `:top_ten`, `:soonest`,
    `:un_prioritized` (`todo_list.ex:248-263`), and memelex implements
    `filter(list, :next_month)` (`my_todos.ex:485`). Cheap vocabulary
    extensions when wanted.
17. **A live defect candidate: inverted priority sort.** merlinex's "Priority
    Hi-Lo" put lower numbers first, with a comment saying so
    (`my_todos.ex:1195-1198`). TodoMe's `:priority_high` puts the *highest*
    number first (`sort.ex:11-18`) and `test/core/sort_test.exs:16` locks
    that in — yet P1 is labelled "now" and P13 "someday"
    (`new_todo_dialog.ex:33-38`), and `:high_priority` filters `1..8`
    (`query.ex:18-24`). Under TodoMe's own semantics, "Priority (high first)"
    shows the least urgent work first. (PR-VIEW-02)
18. **`My.TODOs.note/1`** — "add a note to the currently selected TODO" from
    the REPL, blocked only on the `current/selected` stubs TodoMe's ViewStore
    could fill. (PR-CAP-03 + PR-MEMEX-07)

---

## 6. Gap summary

Every Absent/Partial requirement, ranked by how much of the TODO product it
carries. "Storage exists" = memelex already persists what the feature needs.

| Rank | Requirement(s) | Gap | Size | Storage exists? |
|---|---|---|---|---|
| 1 | PR-DATE-04/05/06 | Calendar/agenda: month grid, day dots, day's TODO list, two-way navigation | Large | Yes — meta dates + date-tag doctrine + `My.Calendar` API |
| 2 | PR-STRUCT-02/03/04 | Links: create via search dialog, show chips, auto-sync body links; navigation host-delegated | Medium | Yes — links table, `Wiki.link`, `sync_links`; merlinex UI as model |
| 3 | PR-STRUCT-01 | Sub-tasks on the details pane | Medium | Yes — typed links (`kind` column); UI + convention only |
| 4 | PR-VIEW-06 (+PR-VIEW-03) | Tag filtering (+ status multi-select) | Small | Yes — `all(tagged:)`, `all_tags`, `tag_search` |
| 5 | PR-VIEW-02 | Fix the inverted "Priority (high first)" sort (and its test) | Small | n/a — correctness |
| 6 | PR-DATE-07/08 | Reminders and recurring tasks — the lineage's founding motivation | Large | Partially — date-tag doctrine gives recurring a shape; reminders have only stubs |
| 7 | PR-CAP-02 | Quick-add capture without the dialog | Small | Yes |
| 8 | PR-CAP-03/04 + PR-LIFE-09 + PR-DATE-02 | The unused `My.TODOs` verbs: add-note, named actions, app-written history, schedule-this-week | Small each | Yes — all implemented in memelex |
| 9 | PR-STRUCT-05 | Comment thread on a TODO | Medium | Yes — `add_comment`/`comments_for` complete |
| 10 | PR-LIFE-06/07 | Clear-completed, then multi-select bulk operations | Small / Medium | Yes (bulk = N canonical writes) |
| 11 | PR-MEMEX-04/05 | Memex switching and creation in-app | Medium | Yes — `load_env`; merlinex dialogs as model |
| 12 | PR-EDIT-05 | Markdown + clickable `memex://` links in descriptions | Medium | Yes — content is already stored; merlinex parser as model |
| 13 | PR-VIEW-14 + PR-STRUCT-07 | Computed collections as saved views; collection membership | Medium | Yes — `Collections.resolve` |
| 14 | PR-STRUCT-06 | Project membership + project kanban | Medium | Yes — `My.Projects`, V02 struct |
| 15 | PR-HOST-03 | Agent-managed TODOs | Large | Yes (agents, chat, tasks) — needs a scope ruling first |
| 16 | PR-LIFE-05 | Trash: list + restore soft-deleted | Small | Yes — `deleted?`/`deleted_at` |
| 17 | PR-TID-01/02/03/04 | Store-fidelity gaps: authorship display, external-file TODOs, non-text-data safety, copy-reference | Small each | Yes |
| 18 | PR-KEY-04 + PR-TID-05 | Custom keybindings, preferences stored in the memex | Medium | Yes — `My.Settings` |
| 19 | PR-DATE-09 | Live clock in the status bar | Small | n/a |
| 20 | PR-HOST-02 | Browser front-end for TODOs | Large | Backend yes; wire format never built |
| 21 | PR-LIFE-10 | Convert completed TODO → journal entry | Small | Yes — `My.Journal` |
| 22 | PR-VIEW-05 | Fuzzy search | Small | Yes — `wiki_search` |
| 23 | PR-STRUCT-09 | Graph-walk neighbourhood view | Medium | Yes — `graph_walk/2` |
| 24 | PR-MEMEX-07 | Publish current selection to `My.TODOs.current` | Small | Stubs waiting |
| 25 | PR-MEMEX-08 | Doctor/backup/sync/import surface | Medium | Yes — likely host concern; needs a ruling |
| 26 | PR-VIEW-12/13, PR-CAP-05/06/07, PR-STRUCT-08, PR-LIFE-11, PR-KEY-07, PR-DATE-10 | Pure wishlist: time-bucket views, streaks, NL/context capture, templates, tag inheritance, export, drag-to-column, calendar sync | Design work | No |

### Status totals

| Status | Count |
|---|---|
| Met | 29 |
| Partial | 2 (PR-VIEW-02, PR-TID-01) |
| Absent | 50 |
| Deliberately excluded | 2 (PR-EDIT-03, PR-HOST-04) |
| **Total** | **83** |

Deviations recorded in `DEVIATIONS.md` are decisions, not gaps, and are cited
inline where they bound a requirement (T14 cap, P0.4 write paths, the "pending"
status removal, permanent-layer rendering).
