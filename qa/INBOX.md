# QA inbox: reports and requests from the user

The user writes here; shifts read it at the start of every shift. Add a
report as a new `## U-nnn` section, in your own words. Nothing else is
needed.

A shift that takes an item adds a `→` line under it: the bug it was filed
as, the shift id, and later the outcome. A shift never edits or deletes the
user's own text. An item with no `→` line has not been picked up yet.

---

## U-001 — 2026-10-13 — Toolbar dropdowns stop working after the first use

> "one of the most annoying bugs I think has to do with using the dropdowns -
> when I use the dropdown to change the filters, it works the first time, but
> after that if I hover over it it also highlights the list in the background
> and doesnt pick up the mouseover in the dropdown"

The user rates this as one of the most annoying bugs in the app. It was seen
on the real desktop with the Filter dropdown; check Sort and View too.
Existing spex 26 covers hover only on a first open, which is presumably why
it passes.

Leads from the setup session (not verified):
- INVENTORY §5, "an open toolbar dropdown can go dead while still drawn":
  a view snapshot releases the capture and sets `open_dropdown: nil` without
  re-rendering (`tools_bar.ex:161-184`). Does choosing a filter post a status
  message, or cause some other view snapshot, that lands while the menu is
  open the second time?
- INVENTORY §7: the list pane's hover is suppressed while a dialog is up, but
  apparently not while a toolbar dropdown is open. That would explain "it
  highlights the list in the background". Check whether the capture taken
  on open (`tools_bar.ex:565-568`, `620-623`) is really held on the second
  open.

→ B-010, shift 20261013-082001: filed, not yet reproduced. Next shift's first task.
→ B-010, shift 20261013-085001: fixed. Reproduced on `:77` by letting a status message clear while Sort was open; any view snapshot during an open list killed it. Spex 26 now opens a list twice and through a status clear. Please confirm on the desktop.

## U-002 — 2026-10-13 — `?` should never open Help; Help belongs in the menubar

> "I think pressing the key `?` should basically never bring up help btw - it
> should be available as a dropdown in the menubar"

This is a product decision, not a question. Remove the `?` key binding for
Help everywhere, not only inside text fields: `lib/gui/commands.ex`, the
`:help` command, `keys: [{:key_slash, [:shift]}]`. Help is already reachable
from View → "Keyboard shortcuts" (`tools_bar.ex:704-705`). The user's words
ask for a menubar dropdown, so give Help its own menubar menu with
"Keyboard shortcuts" in it. Keep the overlay itself.

The commands table says a binding cannot exist without help text. Check what
a command with no key looks like in the overlay and the menus, and in the
keymap tests. Update spex 12 (help) and any spex or unit test that presses
`?`, including spex 33 from shift 20261013-082001, which uses `?` as a leak
probe. Swap its probe to another shortcut rather than dropping the case.

→ B-011, shift 20261013-082001: filed. This shift's B-002 fix already stops `?` opening Help inside text fields; removing the binding is next.
→ B-011, shift 20261013-095001: fixed. `?` opens nothing anywhere; Help is a fourth menubar menu (the `?` icon after Settings) holding "Keyboard shortcuts", which opens the same overlay. The row left the View menu and the status bar no longer offers `? help`. Spex 12 presses a real `?` and then opens Help by mouse. Please confirm on the desktop.

## U-003 — 2026-10-13 — Esc closes whichever dropdown is open

> "however pressing escape should get us out of any dropdowns if they're
> active"

This is part of the same decision as U-002. Every dropdown should close on
Esc: the toolbar's Filter, Sort and View; the three menubar menus; the
details pane's Status and Priority; the New TODO dialog's dropdowns; and the
date pickers. Today the toolbar dropdowns ignore Esc (INVENTORY §5). The
menubar menus close on Esc, but the root also runs Escape at the same time,
closing the details pane, the editor or the dialog underneath (INVENTORY
§2, line 162).

Expected (the second half is the setup session's reading, not the user's
words): Esc closes only the open dropdown and does nothing else. A second Esc
then does the usual Back. Write one spex that walks every dropdown with real
key events.

→ B-012, shift 20261013-082001: filed, not yet reproduced.
→ B-012, shift 20261013-085001: toolbar Filter/Sort/View fixed (Esc closes only the open list; other keys close it and still act, so Tab still switches the view). Details Status/Priority works by hand but has no honest spex yet; the New TODO dialog, date pickers and menubar are still to do.
→ B-012, shift 20261013-092001: details Status/Priority and the New TODO dialog's Priority/Status fixed, with spex. In the dialog, Esc on an open list used to close the whole dialog and lose the typed draft. The date pickers do the same (and lose the dialog's draft): filed as B-014, upstream (contrib DatePicker), Q-002. The menubar was fixed later the same shift (Esc closes only the open menu; spex 32). B-012 is fixed apart from the pickers (B-014). Please confirm on the desktop.

## U-004 — 2026-10-13 — Focus QA on the core: list, details, New TODO, search and filter

> "I want most of the QA effort to be focussed on this first pane btw - the
> TODO list itself, plus the "TODO details" when we click on something, and
> the "new todo" flow - we should be able to add new labels aswell as search
> for old ones (that is actually working pretty well now) - but all the TODO
> editing stuff and making new TODOs plus searching/filtering, thats the
> bread and butter of the entire app"

This is a direction about how to work, so it needs no B-entry. `qa/PROMPT.md`
§2 already carries it: it defines the core charters and their order, and
tells shifts to go deep on them before any peripheral charter. To apply it:

- Add a short "Focus" note at the top of `qa/CHARTERS.md` that points to
  PROMPT §2, and mark C-03, C-10, C-11, C-14 and C-15 as `later`.
- Rewrite STATE.md "Next up" to follow the core order. It currently points
  at C-03, Calendar.
- Deepen the core charters' checklists where they are thin. Tags first,
  because the user named them, in both the New TODO dialog and the details
  editor:
  - create a brand-new label;
  - find an existing one by typing part of it;
  - pick it with the mouse, and with the keyboard;
  - remove a chip;
  - duplicates, case variants, spaces, commas, very long labels;
  - what happens to the typed text when you click away, press Esc, or press
    Create with a half-typed tag;
  - do new labels show up in the vocabulary immediately, and after a
    restart?
- In the core, "works" means it works with the keyboard alone, the mouse
  alone, and both mixed, survives a restart (it is persisted), and shows the
  same thing in the list, the details pane and storage.

→ applied, shift 20261013-082001: Focus note and `later` marks in CHARTERS.md, and STATE.md Next up rewritten to the core order. The tags deepening is not yet written into the C-04/C-05 checklists.
→ applied, shift 20261013-101001: the tags checklist is now in C-04 (dialog) and C-05 (details editor).

## U-005 — 2026-10-13 — New TODO: show similar existing titles while typing, to avoid duplicates

> "I have a new feature request - when we make a todo, when we start typing
> the title, could we have similar looking titles show up, this way we can
> potentially try to reduce duplicate TODOs - if I click it, it just opens
> the old one"

This is a feature, and it's approved: the user asked for it. File it as a
B-entry (feature) and give it its own shifts after the current core work in
progress. The ~6-file limit doesn't apply.

The user's spec: while typing the New TODO title, similar existing titles
appear. Clicking one opens that existing TODO.

Defaults from the setup session; these are not the user's words, so change
them if they turn out wrong in use:
- **Matching:** case-insensitive, on words. Start showing after about 3
  typed characters, show at most 5, closest first, and never let it slow
  typing; there may be hundreds of TODOs (`qa bulk 300`). Match against
  every TODO, done and cancelled included, since a done duplicate is worth
  knowing about. Show each one's status, so "Done" stands out.
- **Clicking a suggestion:** the dialog closes and the old TODO opens in the
  details pane. The draft is parked, as in Q-006's answer, so nothing typed
  is lost. It must work even when the current filter or search hides the old
  TODO; don't leave the user on a TODO the list doesn't show, which is
  B-055's dead end.
- **The dialog stays usable:** the suggestions must not cover the
  description, tags or Create, must not take keyboard focus, and must not
  break Tab, Enter or Esc. Esc with suggestions showing should hide only
  them, as U-003 does for dropdowns. Keyboard selection of a suggestion is
  optional; the user has said keyboard routes are low priority (Q-007).
- **Visual:** it should look like the search bar's suggestion popup, which
  is the app's existing pattern.
- **Tests:** a spex that types a near-duplicate title with real keys, sees
  the suggestion, clicks it, and asserts that the old TODO is open in the
  details pane and no new TODO was created.

→ B-067, shift 20261013-161001: filed as a feature with a plan; queued behind B-068 (Q-003's approved tag editing), per "after the current core work in progress". The draft parking it relies on (Q-006, B-026) landed the same shift.
→ B-067, shift 20261013-195001: built. Typing a title lists up to 5 similar existing TODOs (done and cancelled included, with their status) beside the dialog; a click parks the draft and opens the old TODO; Esc hides only the list. Spex 61. A TODO the search or filter hides is brought back into the list (search cleared, then the filter set to All if needed) and the status line says so. Please try it on the desktop.

## U-006 — 2026-10-13 — Subtasks: hold new work until the design is discussed

> "Also we should discuss the idea of subtasks - its a big piece actually,
> because theres the underlying data model (how do we model it in the memex)
> and then how do we show it in the UI"

The user is designing subtasks, both the memex data model and the UI, in an
interactive session. Until a later INBOX item says the design is settled:
- don't add or change subtask behaviour, and don't start C-13 pass 2;
- Q-014 and Q-015 are on hold;
- fix only crashes and data loss in subtasks.

Everything you know about subtasks so far (B-053 to B-056, Q-014, Q-015, the
C-13 notes) is useful input to that design, so keep it accurate.

→ applied, shift 20261013-164001: subtask work is on hold (Q-014, Q-015 and C-13 pass 2 parked) until an INBOX item says the design is settled; only subtask crashes and data loss get fixed meanwhile. Noted in STATE.md.

## U-007 — 2026-10-13 — Hyperlinks: type `[[` to link a TODO; links target uuids

> "Lets also start the discussion about hyperlinking - I think the memex
> already had some kind of convention ... but we want some kind of
> tiddlywiki-like syntax to allow hyperlinking, as well as the (admittedly
> complicated) rendering situation - because we do want links to show up
> like hyperlinks"

> "Yes thats a good interface (the [[ gesture) - and keep the uuids as link
> targets."

This is an approved feature. File it as a B-entry (feature) and queue it
after B-067 (U-005) and U-008's piece 1 (the subtask model), taking feature
turns under the usual alternation. The ~6-file limit doesn't apply.

**The user's decisions:**
- Typing `[[` in a description opens a title picker, and picking a title
  inserts a link.
- A link is stored in the memex's existing form, `[Title](memex://<uuid>)`.
  The uuid is the target, so links survive renames; merlinex and
  memelex_mcp already read and write this form.

**Already done (interactive session, about 18:50).** memelex was changed in
the user's checkout, which is uncommitted and which TodoMe compiles through
its path dependency:
- A link's `kind` now survives load and save.
- Hydrated `links` and `backlinks` are `%{uuid, title, kind, created}`,
  where `title` is the other end's current title.
- `Memelex.My.Wiki.sync_links/1` rebuilds only the `"mentions"` links from
  the body and leaves structural links (`subtask_of`) alone. It no longer
  re-saves the tidbits it links to.
- Saving skips a link to a tidbit that doesn't exist instead of crashing.
  Before, a mistyped memex:// uuid lost the whole save.
- Tests are in memelex's `test/api/wiki_links_test.exs`.

What this means for shifts:
- TodoMe's `subtask_of` links now keep their kind. Correct any note that
  says they get stripped: the NOTE above `also_subtask_link` in
  `lib/memex/todos.ex`, and B-053 to B-056 where relevant. The subtask hold
  (U-006) still applies.
- Never edit memelex. If a memelex change is needed, write it into the bug
  entry as a proposed patch.

**Defaults from the interactive session** (not the user's words; change them
if they turn out wrong in use):
1. **Sync:** after every description save, `lib/memex` calls
   `Memelex.My.Wiki.sync_links/1` on the saved tidbit. Do it every time, not
   only when the text contains `memex://`; otherwise deleting the last link
   leaves a stale mention. merlinex and memelex_mcp have exactly that bug.
2. **View mode** (the details pane, not editing):
   - Each `[t](memex://uuid)` is drawn as the target's **current** title in
     link colour, underlined, and wraps with the text around it.
   - TodoMe draws the description itself (`wrapped_text` in
     `todo_details_pane.ex`). Make each link clickable with an invisible
     rect **shape** carrying `input:`, one per wrapped segment. Never put it
     on a group, and act on the press (see AGENTS.md).
   - A link whose target is gone shows its stored text, dimmed, and can't
     be clicked.
3. **Clicking:**
   - A link to a TODO opens that TODO in the details pane, even when the
     current filter or search hides it. Don't strand the user (the same
     rule as B-067 and B-055).
   - A link to a tidbit that isn't a TODO does nothing in standalone TodoMe
     (PR-STRUCT-02/03/04), and the status line says so.
4. **Edit mode:** the markup stays as raw text in the TextField. Styled
   spans inside the editor need contrib work, so they come later, outside
   the loop.
5. **The `[[` picker** (in the description editor):
   - Typing `[[` opens a popup that looks like the search bar's
     suggestions and B-067's. It lists TODO titles matching what follows
     `[[`; reuse B-067's matching.
   - A click or Enter replaces `[[query` with `[Title](memex://uuid)`.
   - Esc closes only the picker and keeps the typed text (U-003).
   - It lists TODOs only, because the store holds nothing else.
   - First find out whether the TextField reports the caret position and
     lets the app set text and caret. If it doesn't, write a proposed
     contrib patch in the B-entry and a QUESTIONS entry; don't hack around
     it.
6. **"Linked from":** the details pane lists the TODOs whose descriptions
   mention this one (backlinks of kind `mentions`), clickable like subtask
   rows. The store snapshot has to carry backlinks to support it.
7. **Later, not part of this item:** external http(s) links, and showing a
   typed `[[Foo]]` that matched nothing as a "missing" link that offers to
   create a TODO called Foo.

**Pieces, in order:**
1. **The memex side:** sync after a description save, plus a pure
   `lib/core` parser that splits a description into text and link
   segments, with unit tests.
2. **View-mode rendering and clicking.** Spex:
   - a TODO whose description links another; click the link with a real
     click and assert that the details pane shows the target;
   - the same with the target hidden by the filter.
3. **The `[[` picker.** Spex: type `[[` and part of a title with real keys,
   pick once by click and once by Enter. Assert that the stored description
   has the memex link and that the target's backlinks include a mention.
4. **The "Linked from" section.**

→ B-075, shift 20261013-190001: filed as a feature with the four pieces; queued after B-067. The NOTE above `also_subtask_link` is corrected; B-053 to B-056 said nothing about stripped kinds.
→ B-075, shift 20261014-014001: piece 1 built. A description now splits into text and `[Title](memex://uuid)` links using memelex's own pattern (so the pane will draw exactly what memelex keeps a mention for), and every description save (create, the editor's Save) calls `sync_links`, so a link becomes a `mentions` link and the target's backlink, and editing the last link out clears it; subtask links are untouched. Unit-tested and checked by typing a link into the editor. Next: piece 2, drawing and clicking links in the pane.
→ B-075, shift 20261014-024001: piece 2 built. In the details pane a description's links now read as links: the target's current title, in link blue, underlined, wrapping with the words around it. A press opens the TODO, even one the filter hides; a link to a memex note that isn't a TODO says so on the status line; a link to something gone keeps its stored text, dimmed, and does nothing. An indented line now keeps its indent there too (B-102). Spex 69. Next: piece 3, the `[[` picker.
→ B-075, shift 20261014-032001: piece 3 checked first, as asked. The editor reports its caret, but the app can only put the caret at the end of the text, so a link picked mid-description would throw the caret to the end. A one-clause contrib patch fixes it (`qa/patches/B-075-set-cursor.diff`, tried in the QA app's memory); the question is Q-026. Built the half that doesn't depend on it: finding the `[[query` at the caret, the matching titles (B-067's matching), and the replaced text with its caret. Unit-tested; no UI yet. Also piece 4's half that needs no screen: the list of TODOs whose descriptions link to this one (checked that the store already refreshes those links on save). Next: piece 4's "Linked from" section in the pane; the picker once Q-026 is answered.
→ B-075, shift 20261014-040001: piece 4 built. A TODO's details pane now names the TODOs whose descriptions link to it, on a "Linked from" line at the foot of the description box: each name is a link (current title, link blue, underlined), and a press opens that TODO, even one the filter hides; names past the line's width are counted as "+ N more". A window too short for a two-line description box leaves the line out, as it does Subtasks. Spex 70. All that is left of U-007 is the `[[` picker, which waits on Q-026.
→ B-075, shift 20261015-070001: piece 3 built, which finishes U-007. In the details editor, typing `[[` in the description opens a small box under the Tags field: after three letters it lists up to five TODOs by title, and a click on one (or Enter for the first) replaces `[[query` with `[Title](memex://uuid)`, with the caret just after the link, so you keep typing there, at the end of the text or in the middle. Esc closes only the box and keeps what you typed; typing opens it again. Saving keeps the link and gives the target its "Linked from" mention. Spex 107. Not done: Up/Down through the rows, the picker in the New TODO dialog's description, and Ctrl+Z straight after a pick undoes past it to your last typed key. Please try it on the desktop.
→ B-075, shift 20261015-233001: the `[[` picker now works in the New TODO dialog's description too. Type `[[` and three letters there and the TODOs it could link are listed in the column beside the dialog (where similar titles show); a click on one (or Enter for the first) puts in the link and keeps the caret after it, Esc closes only the list, and Create keeps the link (the target gets its "Linked from"). In a window too narrow for that column (about 800 px) there is no list, so Enter stays a newline. Spex 152. Up/Down through the rows is still not done (keyboard, low). Please try it on the desktop.

## U-008 — 2026-10-13 — Subtasks: the design is settled (lifts U-006's hold)

The user decided four things in the interactive session (AskUserQuestion,
quoted):

- **Data model:** "Typed link only". A child→parent link of kind
  `subtask_of` is the only record. TodoMe migrates today's
  `meta.parent_uuid` into links and stops writing meta.
- **Depth:** "Any depth". A subtask can have subtasks. The details pane
  shows one level down (its children) and one level up (a clickable
  "↳ parent" line). A move that would make a loop is refused.
- **Completing or deleting a parent with open subtasks:** "Ask each time".
  The confirm offers "Complete/delete all" or "Just this one".
- **The main list:** "Flat with ↳ badge", which is today's behaviour. A
  subtask is an ordinary row with "↳ parent" under its title, and every
  filter and sort works unchanged.

**The user's condition, which overrides anything below that conflicts with
it:**

> "Well as long as you write lots of tests and ensure we dont delete
> anything, we should be good."

- **Nothing is ever hard-deleted.** Every delete, "Delete all" included,
  is memelex's soft delete (`deleted: true`), one TODO at a time, through
  the normal store path. Never use a hard delete, a SQL `DELETE`, or
  `rm` on any memex.
- **Record before you overwrite.** Any write that replaces or removes a
  link (reparent, detach, "Just this one") first records the old parent in
  the TODO's history (Q-011), so a person can put it back.
- **The migration only adds** (item 3).
- **Lots of tests.** Every piece lands with unit tests *and* a spex that
  drives the real gesture. The migration has a test that snapshots a
  seeded memex before and after and asserts that nothing disappeared:
  every tidbit, tag, meta key and link from before is still there, so the
  after state is a superset. Running it twice must change nothing.

U-006's hold is lifted. Q-014 and Q-015 are answered (see QUESTIONS), and
C-13 pass 2 can start once piece 1 lands. This is a feature: file one
B-entry (feature) with these pieces. Piece 1 is the next feature turn after
B-067, **ahead of U-007**, because hyperlinks share the same link graph and
B-054/B-055 wait on it. The ~6-file limit doesn't apply.

**memelex is ready.** Since the interactive change (U-007, "Already done"),
a link's `kind` survives load and save. `Memelex.My.TODOs.new/1` passes a
`links:` param straight into the struct, and memelex's create saves links in
the same transaction. So a subtask can be created **with its link in one
write**, with no second best-effort update. Never edit memelex; if something
there turns out wrong, write a proposed patch into the B-entry.

**Defaults from the interactive session** (not the user's words; change them
if they turn out wrong in use):

1. **Reading:**
   - A TODO's parent is the target of its `kind: "subtask_of"` link.
     Derive `parent_uuid` from that in `lib/memex`, so `Core.Subtasks` and
     the store keep working on `parent_uuid` unchanged.
   - Nothing reads `meta.parent_uuid` any more, apart from the migration in
     item 3.
   - A TODO has at most one parent. If it somehow has two `subtask_of`
     links, use the oldest (`created`) and log the others.
2. **Writing:**
   - Create a child as `TODOs.new(%{..., links: [%{uuid: parent, kind:
     "subtask_of"}]})`. Drop `also_subtask_link/2` and the
     `put_meta_key("parent_uuid", …)` write.
   - Change or remove a parent by replacing the child's `subtask_of` link
     in one `Wiki.update(child, %{links: …})`, keeping its other links.
   - When reparenting, refuse a parent that is the TODO itself or one of
     its descendants. That's a pure `lib/core` check, with unit tests.
3. **Migration (runs on the user's real memex on their next restart, so be
   careful). It only adds:**
   - At memex load, for each TODO with a `meta.parent_uuid`, no
     `subtask_of` link and no migration marker, do one save that adds the
     typed link and a marker meta key, `subtask_link_migrated` (an ISO
     timestamp).
   - It removes and replaces nothing. `meta.parent_uuid` stays where it is
     but is never read again. Any untyped (`kind: ""`) link to the same
     parent, left over from older memelex stripping TodoMe's `subtask_of`
     links, stays too.
   - The marker is what stops a later run from re-attaching a child the
     user has since detached.
   - It must be idempotent, and it must log how many TODOs it migrated.
   - If the named parent doesn't exist or is deleted, leave that TODO
     untouched, log it, and let it show as top-level.
   - Unit-test it on a seeded test memex (add the seeds to `MemexSeeder`),
     with the superset test described above.
4. **Child order:** creation order (`created`) for now. Manual reordering
   is later; if it's built, store it as an ordered list on the parent that
   is only a sort hint (unknown uuids are ignored, missing children go
   last), so it can never disagree with the links.
5. **"↳ parent" in the pane (Q-015):**
   - Show a muted, clickable line between the heading and the date tiles.
     A press opens the parent, even when the filter hides it. B-055 then
     closes.
   - Depth shows as one level per pane: open a child, and its own pane
     shows its children and its parent.
6. **Complete a parent that has open descendants (Q-014, the user's "ask
   each time"):**
   - A confirm says "Complete 'X'? It has N open subtasks." with
     **Complete all** (X and every open descendant), **Just this one**, and
     Cancel.
   - Esc is Cancel.
   - With no open descendants, completion is as today, with no confirm.
   - Finishing the last open child never completes the parent by itself.
7. **Delete a parent (B-054):** the same confirm.
   - **Delete all** deletes the whole subtree.
   - **Just this one** moves its direct children up to its own parent, or
     to top level if it had none, before deleting it. Do the children's
     writes first, so a failure midway leaves the parent in place.
8. **History (Q-011):** reparenting, the migration and the cascades record
   history entries the same way as the other setters.
9. **Reparenting UI:** "Make a subtask of…" (a picker reusing B-067's title
   matching) and detaching (an × on the "↳ parent" line). This is the last
   piece; ask in QUESTIONS if its placement is unclear.

(Item 3 and the user's condition were amended at about 19:40, before
anything was built. If a B-entry already copied the old item 3, which
removed the meta key and replaced untyped links, update that entry.)

**Pieces, in order:**
1. **The model.** Read the parent from the link, create atomically, and
   migrate. Units (with the migration) plus a full spex run; spex 29
   (subtasks) must stay green.
2. **"↳ parent" in the pane (B-055).** Spex: open a child that the filter
   hides, click the line, and assert that the parent is open.
3. **The complete/delete confirm with its two choices (B-054).** Spex: one
   per button for complete and for delete, asserting storage (which TODOs
   are done or deleted, and where the children now point).
4. **Reparenting and detaching** (item 9).

→ B-076, shift 20261013-193001: filed as a feature from the amended text (item 3 only adds; the user's condition quoted). Piece 1 is the next feature turn after B-067, ahead of B-075. B-054 and B-055 are unblocked as pieces 3 and 2; the U-006 hold is lifted in STATE.md.
→ B-076, shift 20261013-205001: piece 1 built. A subtask is now only its `subtask_of` link, written in the child's own create; older children get the link (plus a `subtask_link_migrated` marker) from an add-only migration that runs once per boot before the first read and removes nothing. Tested with a before/after superset test and a rerun that changes nothing. History entries wait on B-048. Next: piece 2, "↳ parent" in the pane.
→ B-076, shift 20261013-213001: piece 2 built (closes B-055). A subtask's pane shows a muted "↳ <parent>" line under its title, with its tags after it; a click opens the parent even when the filter hides the child. A TODO in the middle shows both its parent line and its own subtasks; a deleted parent shows no line. Spex 63. A keyboard route to the parent is Q-021. Next: piece 3, the complete/delete confirm.
→ B-076, shift 20261013-223001: piece 3 split in two. 3a built: the store can now complete a TODO with all its open subtasks, soft-delete a whole subtree, or delete just the TODO after moving its children up to its own parent (or top level); every write is one TODO at a time with its own history line, children first, and a moved child's history names the old parent. Unit-tested; no UI yet. Next: 3b, the confirm dialog that offers these.
→ B-076, shift 20261013-233001: 3b's delete half built (closes B-054). Deleting a TODO with subtasks now asks "It has N subtasks." with Keep, **Just this one** (its children move up to its own parent, or top level) and **Delete all** (the whole subtree); Enter is Just this one, never "all". Spex 66. A key for Delete all is Q-022. Next: the complete half of the confirm.
→ B-076, shift 20261014-001001: 3b's complete half built. Completing a TODO that still has open subtasks now asks "Complete this TODO? It has N open subtasks." with Cancel, **Just this one** and **Complete all**, from every complete route (space, the checkboxes in the list and board, the details pane's Complete and subtask rows, the TODO menu). Enter is Just this one; Esc is Cancel; reopening never asks. Spex 67. The Status dropdown, `>` and dragging into Done don't ask yet: Q-023. Next: piece 4, reparenting and detaching.
→ B-076, shift 20261014-005001: piece 4 split in two. 4a built: the "↳ parent" line in a subtask's pane ends in a small ×; pressing it makes the TODO top-level. Only the link goes: both TODOs stay, and the child's history records the old parent ("Parent: "X" (uuid) → top level"), with a status line saying so. Spex 63. Next: 4b, "Make a subtask of…" (the picker).
→ B-076, shift 20261014-014001: 4b's placement is unclear, so it is asked in Q-025 (recommended: a small "Make a subtask of…" dialog, reached from the pane, the TODO menu and a `p` key). Built the half that doesn't depend on placement: the list of TODOs a TODO could hang off, matched by title (never itself, anything below it, its current parent or a deleted TODO; open ones first). Unit-tested; no UI yet.
→ B-076, shift 20261015-015001: Q-025 piece a built. Every TODO's details pane now has a **New subtask…** button beside "+ add a subtask…"; it opens the New TODO dialog headed "New subtask", with "↳ <this TODO>" and a small × beside the heading (the × makes it an ordinary TODO again). Create makes the child in one write, opens its parent in the list so the new row shows, and says "Created "X" as a subtask of "Y"". A draft you leave with Esc keeps its parent, so the toolbar's New TODO reopens it as a subtask until you press the ×. Spex 101. Next: piece b, "Make subtask of…" inside the dialog. Please try it on the desktop.
→ B-076, shift 20261015-040001: Q-025 piece b built. The New TODO dialog has a "Make subtask of…" field beside Cancel and Create; typing 3+ letters lists the TODOs it could hang off beside it, and a press on one (or Enter for the first) makes the new TODO its subtask: the heading becomes "New subtask ↳ X ×", and Create links it. Esc clears the field first. Tab reaches it last, after Status. Spex 103. Next: piece c (the TODO menu / a key for "New subtask…"). Please try it on the desktop.
→ B-076, shift 20261015-050001: Q-025 piece c built (piece c is your "make subtask of" in the details pane; the line above misnamed it). A TODO's details pane now has a "↳ make subtask of…" field right of **New subtask…**; typing 3+ letters lists up to four TODOs it could hang off just above the field (never itself, its own subtasks or its current parent), and a press on one (or Enter for the first) moves the open TODO under it. The history records the old parent, the status line says `Moved "X" under "Y"`, and the new parent opens in the list so the TODO stays in view. Works for a subtask too, moving it to another parent. Esc empties the field. Spex 104. Known gap: in a window under about 1230 px wide the field doesn't fit and isn't drawn (B-191). Next: piece d (drag one row onto another). Please try it on the desktop.
→ B-076, shift 20261015-061001: Q-025 piece d built, the last of the four. In the list, hold a row and move it: past a few pixels it dims, and the row under the pointer gets an outline and "drop to make it a subtask"; let go there and the held TODO becomes that row's subtask (history records the old parent, the new parent opens so the row stays in view, and the status line says `Moved "X" under "Y"`). Over its own subtask the outline is amber with "can't: it is below the held TODO", and letting go there says why and moves nothing; the same for its current parent ("already its parent"). A press let go where it was pressed is still the click that opens the TODO, though a row now opens on the release rather than the press, as board cards already did. Spex 106. Not done: auto-scroll at the list's edges and Esc to cancel a drag. Please try it on the desktop.
→ B-076, shift 20261015-084001: piece d's auto-scroll built. While you drag a row in the list, holding the pointer near the list's top or bottom edge (or just past it) now scrolls the list that way, faster the closer you are to the edge, so you can drop onto a TODO that was off screen when you picked the row up. The outline follows the rows as they slide under the pointer, and the scrolling stops at the end of the list or when you move away from the edge. A row you grab at an edge and pull away from it doesn't set the list moving. Spex 109. Still not done: Esc to cancel a drag (keyboard, low). Please try it on the desktop.
→ B-076, shift 20261015-093001: Esc now cancels a list drag. While you hold a row past the point where it dims, Esc drops the outline, stops any edge scrolling, and the release that follows moves nothing and opens nothing. That Esc does only this: an open details pane stays open, and the next Esc behaves as before. Spex 110. The board's card drag has no Esc yet. Please try it on the desktop.
→ B-076, shift 20261016-012001: Esc now cancels a card drag on the board too. While you hold a card past the point where its ghost appears, Esc drops the ghost and the column outline, and the release that follows changes no status and opens nothing; an open details pane stays open, and the next Esc behaves as before. Other keys pressed mid-drag no longer reach the app (an `x` used to ask to delete the highlighted TODO). Spex 162. Please try it on the desktop.

## U-009 — 2026-10-14 — TodoMe is mouse-first; act on the 14 answers in this order

Interactive session, 2026-10-14 ~17:30. The user answered every open
question, Q-021 to Q-034; the answers are in QUESTIONS.md. Answering Q-033,
they said:

> "the keyboard shortcuts from a ux perspective, not the most important part
> of the app hahaha its a very mouse driven app in practice"

**This is a direction about how to work.** Apply it to CHARTERS.md and
STATE.md:
- Weight mouse gestures over keyboard polish when choosing charters, pass-2
  angles and bugs. Mouse gestures here means clicks, drags, double-clicks,
  the wheel and presses on layered things.
- A keyboard route that loses data is still a real bug.
- A missing shortcut for something the mouse already does is low priority.
  For example, Q-021 is now "mouse-only for now".

**Order for the answers**, a default rather than the user's words:
1. **B-123 (Q-031) together with Q-033, then Q-027.** They're one
   mechanism: while the pane holds unsaved text, nothing switches TODO, and
   a status line says why. Otherwise the pane follows the cursor. This
   comes first because B-123 is S2.
2. **U-010 below**, the subtask tree in the list. It's the next feature
   turn, ahead of Q-025's pieces and the `[[` picker.
3. **Q-025 pieces a-d** (B-076 4b) as feature turns.
4. **The `[[` picker (B-075 piece 3), once the contrib bump lands.** The
   interactive session does Q-024 and Q-026 itself. Shifts don't touch
   contrib or the pin until a `→` line under those questions says the bump
   has landed.
5. **The plain fixes, as QA turns:** Q-022, Q-023, Q-028, Q-029, Q-030,
   Q-032, Q-034.

→ applied, shift 20261014-183001: the mouse-first weighting is in CHARTERS.md's Focus note and STATE.md; the answer order (B-123/Q-033/Q-027, then U-010 as B-165, then Q-025 a-d, the `[[` picker, then the plain fixes as QA turns) is STATE.md's Next up.
→ B-123, shift 20261014-185001: Q-031 built for the mouse. While the details editor holds changes, or the subtask field holds a half-typed title, a click on another list row or board card (tried on `:77`), or any other way of opening a TODO (the calendar, links, "↳ parent": the same store guard, not tried by hand), shows "Unable to switch TODO: editing in progress" on the status line and changes nothing: same TODO, same highlighted row, text kept. An editor left untouched lets the switch go ahead. Spex 93 and 45. Known gap: the field you were typing in loses the keyboard on that click (B-168). Next: Q-033's "pane follows the cursor", then Q-027. Please try it on the desktop.
→ B-123, shift 20261014-200001: Q-033's "pane follows the cursor" built. With the details pane open, `j`/`k` (and the arrows, Home/End, Page Up/Down, and `h`/`l` on the board) open the TODO the highlight lands on, so the pane and the highlight always show the same TODO, and space, Enter, `x` and `e` act on it. While the pane holds a half-typed subtask, a move shows "Unable to switch TODO: editing in progress" and moves nothing, and space, `x`, `e`, `<` and `>` do nothing. (With the editor open, keys other than Esc already go to the editor.) Spex 94. Next: Q-027. Please try it on the desktop.
→ B-123, shift 20261014-205001: Q-027 built, which finishes B-123. With the details pane open, a search or a filter that hides the open TODO no longer moves the list's highlight onto another row: no row is highlighted, Enter reopens the TODO already shown, and `j` steps onto the first row and opens it. Completing the open TODO under a filter that hides done ones does the same. Spex 96. Next: U-010 (B-165) piece 1. Please try it on the desktop.

## U-010 — 2026-10-14 — Subtasks: the list becomes a tree with carets (replaces U-008's "Flat with ↳ badge")

The user was using their own build (started 17:14). They added a subtask
with "+ add a subtask…" and reported:

> "I typed somehting in "add a subtask" now I see 0/1 on the main task, but
> I cant "expand" it any way?"

> "I think the parent does need like a caret or whatever and then in the
> list I can see the tree of subtasks"

> "when I look at the child, I can see the "enter key" character showing
> the parent, thats fine"

Then they chose (AskUserQuestion, quoted):
- **Start state:** "Collapsed (Recommended)".
- **A filter or search that matches a subtask but not its parent:** "Under
  a dimmed parent (Recommended)".

This is a feature, and it changes U-008's list decision. File it as one
B-entry with pieces. **U-008's condition still holds:** lots of tests, and
nothing is ever deleted. Only the list's drawing and navigation change; the
data model stays the same.

**What the user decided:**
1. **A caret.** A TODO with children shows a caret on its row: ▸ when
   collapsed, ▾ when expanded. A click on the caret toggles it. Its 0/1
   pill stays.
2. **Children under their parent.** When expanded, a parent's children are
   drawn indented under it, in creation order (U-008). This works at any
   depth: a child with children has its own caret, one more indent.
3. **Collapsed to start.** What the user opens is remembered until the app
   closes.
4. **Filters and search.** A match whose parent doesn't match is drawn in
   its place under its ancestors, and the ancestors are drawn muted, for
   context, as file trees do when searching. Ancestors of a match are shown
   expanded down to it. A parent's children that don't match aren't shown,
   and the parent's row says how many are hidden. The user's follow-up:
   > "but it should be nested under the parent, and even if only the
   > subtask matches in my search, we can show the parent (we dont need to
   > show ALL children under that subtask, but maybe some text like x tasks
   > hidden on the parent"
   So a parent shown for context gets a muted "N hidden" note on its row
   (for example "2 subtasks hidden"), counting its children the filter
   leaves out.
5. **The child's own pane keeps its "↳ parent" line;** the user is happy
   with it.
6. **Cycles and depth.** The user's words:
   > "what about when we have cycles of subtasks - its theoretically
   > possible! I thikn for now we just keep rendering children (even looped
   > ones) to some depth of like 10, and then (even for the case of tree
   > data) we figure out what the hell do we show if its deeper than 10"

   The user then added: "in practice I dont think it will happen but maybe
   you have some good idea of how to handle cycles". The interactive
   session's idea follows; the user can override it.
   - **A loop is drawn once, then marked.** While drawing a branch, keep the
     path of ancestors drawn so far. A child already on that path isn't
     expanded again. It gets a muted leaf row, "↻ <title> (loops back)",
     with no caret, and a click on it opens that TODO in the pane, where the
     "↳ parent" line's × can break the loop. So a loop never repeats down
     the list, can't hang or crash it, and shows where it closes.
     `TodoStore.set_parent/2` already refuses new loops; only another client
     or old data can make one. The drag (Q-025 d) refuses them too.
   - **Nothing may vanish.** A TODO whose chain of parents never reaches a
     top-level TODO (all of a loop, and anything under it) would otherwise
     have no place in the tree. One member of each loop, the oldest by
     `created`, is drawn as a top-level row, so the whole loop can be
     reached.
   - **Depth.** Draw at most 10 levels. A row at depth 10 that still has
     children gets no caret. Instead it shows a muted "N more levels" note,
     and a click on the note opens that TODO in the pane, which lists its
     children. Raise this in QUESTIONS.md if it feels wrong once it's built.
   - **Tests:**
     - unit tests for a two-TODO loop, a three-TODO loop and a TODO hanging
       off a loop, each reachable from the list and each drawing one "↻"
       row;
     - an 11-deep chain stops at 10 with the note;
     - a spex that clicks a "↻" row and lands on its TODO.

**Defaults, not the user's words** (raise a question if one turns out
wrong):
- **Sort.** The sort orders the top-level rows, as it does today. Children
  stay in creation order under their parent.
- **The badge.** A child drawn under its parent no longer needs the "↳
  parent" badge in the list.
- **Where the expanded set lives.** The cursor, `j`/`k` and the visible
  order all depend on it, so the shift decides between `TodoStore` and
  `ViewStore` by AGENTS.md's state rules. It goes through a semantic action
  (`toggle_expanded(uuid)`).
- **Navigation.** `j`/`k` step over collapsed children. A cursor left on a
  hidden child behaves like B-056's hidden cursor.
- **Keys** (U-009: low priority, after the mouse works): → expands and ←
  collapses, or goes to the parent.
- **Other views.** Kanban and the calendar are unchanged.
- **Drag** (Q-025 piece d, "drag one into another") drops onto a tree row.
- **A new subtask.** Adding one through the pane's field (or Q-025 a/b)
  expands its parent in the list, so the new row is seen.

**Tests.**
- Unit tests for the tree flattening in `lib/core`:
  - collapsed, expanded and nested;
  - a filter that matches only a child (the parent shown for context,
    with the right hidden count);
  - sort among top-level rows;
  - a child whose parent is deleted is top-level.
- Spex that drive the caret click:
  - collapse hides the children;
  - expand shows them indented;
  - a search for a child's title shows it under a dimmed parent, with
    the parent's "N hidden" note;
  - `j` skips collapsed children.

**Also check (a possible bug in the same report).** The user said the
parent's Subtasks list didn't seem to update at once after Enter in "+ add a
subtask…": "Oh I actually do see the list now lol, maybe it didnt
immediately refresh? Worth checking maybe I just missed it". Reproduce on
`:77`: Enter a subtask and assert the row appears in the pane without any
other gesture. Suspect the pane holding back its render while the subtask
field has focus. File it as a bug if it reproduces.

→ B-165, shift 20261014-183001: filed as a feature in four pieces (core flattening, the store's expanded set, the list pane's carets, keys). The "also check" did not reproduce on `:77`: a subtask typed and Entered showed in the parent's pane within 0.4 s, three times, on two TODOs; details in B-165. Building starts after B-123/Q-033/Q-027, per U-009.
→ B-165, shift 20261014-233001: piece 3a built, the first part you can see. The list is now a tree: a parent has a small ▸ / ▾ just right of its checkbox, and pressing it shows or hides its subtasks, drawn indented under it (start state collapsed; a new subtask opens its parent). A search or filter that matches only a subtask draws it under its parent, dimmed, with "N subtasks hidden" on the parent when some were left out; the status bar counts matches, not drawn rows. Every title moved 16 px right to make room for the caret. Spex 99. Next: your Q-036 answer (a search opening a matching parent down to its matching subtasks), then the keys. Please try it on the desktop.
→ B-165, shift 20261015-003001: piece 3b built (your Q-036 answer). While the search box has text, a parent that matches opens down to its matching subtasks, with "N subtasks hidden" for the rest, and pressing its caret shows them all (the misses dimmed); that press is kept, so the parent stays open after the search is cleared. A parent you opened before the search still shows only the match and the note, as U-010 asked. One limit: during a search, the ▾ of a parent whose subtasks all match can't shut it. Spex 99. Next: the keys (piece 4, low priority). Please try it on the desktop.
→ B-165, shift 20261015-074001: piece 4 built, the last one, which finishes U-010. In the list, → (or `l`) opens the parent under the highlight and ← (or `h`) shuts it; on a subtask, ← climbs to its parent, as in a file tree. `j`/`k` step over a shut parent's subtasks. With the details pane open, climbing opens the parent too. The board keeps h/l for its columns, and the help lists both pairs. Spex 108. Low priority per U-009, so keyboard-only; nothing changed for the mouse.

## U-011 — 2026-10-16 — "Blocked by" links between any TODOs, and Default puts siblings in completion order

> "Subtasks - actually even all tasks - might need some kind of "depends
> on" or "blocked by" relationship - and then back to the question of
> subtask ordering, we would order them (by default) in the order that we
> need to complete the tasks"

The interactive session asked four follow-up questions in the same
conversation:
- **The Blocked status.** The user typed:
  > "I think keep the status seperate, but in the UI we should look for
  > subtasks that depend on other things and they would show up in the
  > blocked column aswell"
- **Which levels get the order:** "Every level" (the recommended option).
- **Completing a TODO that is still waiting:** "Ask first" (recommended).
- **Loops:** "Refuse when linking" (recommended).

The design, as recorded by the interactive session. "My default" marks a
gap the user didn't decide. Raise a question if one turns out wrong.

**Data.**
- A typed link on the waiting TODO: `%{uuid: <blocker>, kind:
  "blocked_by"}`. It has the same shape as `subtask_of` (`lib/memex/todos.ex`).
- A TODO can have many such links, to any other TODO, not only a sibling
  or its parent.
- Saving one kind of link keeps every other link, as the `subtask_of`
  save already does (`todos.ex:246-262`).
- This adds to the data format, and the user approved that here.

**Waiting.** A TODO is *waiting* while at least one of its blockers is
open, meaning not done or cancelled. A deleted blocker doesn't count. None
of this ever changes a status: the status stays the user's own.

**Seeing it.**
- A waiting TODO's list row and board card carry a badge. My default
  wording: "⛓ waiting on 2".
- **The board:** a waiting TODO is drawn in the **Blocked** column, with
  the TODOs whose status is Blocked. That is the user's answer.
  - My default: it is drawn there *instead of* its status column, so each
    card has one place, and the card still shows its own status.
  - Dragging a waiting card to another column needs a decision. Raise a
    question when you get there.
- My default: filters and `status:blocked` stay status-only. Add
  `is:waiting` to the query language for the derived state.
- **The details pane** gets two lists, "Blocked by" and "Blocks".
  - Each row opens that TODO, through `ViewStore.switch_refused?/1`.
  - Each "Blocked by" row has a × that removes the link.

**Setting it.**
- In the details pane, a "⛓ blocked by…" picker, with the same search as
  "↳ make subtask of…" (Q-025 c).
- The picker refuses a TODO that would close a loop, and the status line
  says why: "Would make a loop: <B> already waits on <A>".
- My default: no drag gesture yet, because dropping a row on a row
  already makes a subtask. If the mouse needs one, propose it in
  QUESTIONS.md.

**Order.**
- Under the **Default** sort, siblings at every level, the top-level list
  included, go blockers first (a topological order). Creation order
  breaks ties.
- Only links between siblings move them. A blocker elsewhere in the tree
  doesn't reorder a sibling group.
- This changes Default from what Q-041/B-246 built, which is creation
  order. Explicit sorts (Title, Priority, Due…) still follow Q-041.
- A loop arriving from another memex client is broken at its oldest
  member for ordering, and drawn with a ↻ marker, as U-010 does for
  subtask cycles.

**Completing.**
- Completing a waiting TODO asks first: "It's blocked by N open TODOs.
  Complete anyway?" It is the same kind of confirm as completing a parent
  with open subtasks (B-076).
- Every route to Done asks (Q-023): the complete button, the Status
  dropdown, the board's `>`, and a drag into Done.

**Deleting.** U-008's condition holds: "as long as you write lots of tests
and ensure we dont delete anything".
- Deleting a blocker leaves the waiting TODOs' links in storage
  untouched. They just stop counting.
- The delete confirm says how many TODOs the one being deleted blocks.
- My default: the pane shows a link to a deleted TODO as "(deleted TODO)",
  with a × to remove it.

**Suggested pieces.** Each fits one feature shift, with tests that are seen
to fail first:
1. A pure core module: blockers, `waiting?`, the loop check, the sibling
   order with its tie-break.
2. The memex write (add and remove a `blocked_by` link, keeping all
   others), plus the store actions.
3. The pane's picker and its two lists.
4. The badge, and the board's Blocked column.
5. Default order in the list and tree.
6. The complete confirm on every route.
7. `is:waiting`.
→ B-275, shift 20261016-103001: filed as a feature with the seven pieces in your order; no piece built yet. Piece 1 (the pure core module) is the next feature turn.
→ B-275, shift 20261016-110001: piece 1 built, the part with no screen yet. TodoMe can now read "blocked by" links: which TODOs one waits on, whether it is waiting (a blocker still open; a done, cancelled or deleted blocker doesn't count, and a TODO's own status never changes), how many open blockers each TODO has (for the "⛓ waiting on N" badge), which TODOs one blocks, whether a new link would close a loop (so the picker can refuse it), and the Default order for a group of siblings: each TODO after the ones it waits on, older first where nothing links them, with a loop that came from elsewhere broken at its oldest member. Unit-tested only. One choice about that order is Q-048. Next: piece 2, saving and removing a link.
→ B-275, shift 20261016-110001: piece 2 built, still nothing on screen. TodoMe can now save "A is blocked by B" and remove it again. A save adds only that link: a TODO's subtask link and its description's mentions are kept, and a later description save keeps the blocked-by link. Each add or remove leaves a line in the TODO's history naming the blocker. It refuses a TODO waiting on itself, a TODO that no longer exists, and a link that would close a loop ("Would make a loop: "C" already waits on "A""), and then writes nothing. Next: piece 3, the details pane's "⛓ blocked by…" picker and its "Blocked by" and "Blocks" lists.
→ B-275, shift 20261016-115001: piece 3 split; 3a built, the two lists. A TODO's details pane now has a "Blocked by" line at the foot of its description box, naming each TODO it waits on as a link with a small × after it: a press on the name opens that TODO, and the × removes only that link (both TODOs stay; the status line and the TODO's history say which). A blocker that has been deleted reads "(deleted TODO)", dimmed, with its × so the link can still go. A blocker's own pane has a "Blocks" line naming the TODOs waiting on it, each opening that TODO. Names that don't fit are counted ("+ 3 more"). Spex 179. Known gap: in a window under about 850 px tall the description box is one line and the lines aren't drawn (as "Linked from" already behaves). Nothing can set a link from the screen yet: next is 3b, the "⛓ blocked by…" picker.
→ B-275, shift 20261016-125001: piece 3b built, which finishes piece 3: you can now set a link from the screen. A TODO's details pane has a "+ blocked by…" field at its foot, right of Delete. Type three letters and up to four TODOs it could wait on are listed just above it; a click on one (or Enter for the first) makes the open TODO wait on it. The "Blocked by" line and History then show the link, and the status line says "Now blocked by "X"". A pick that would close a loop is refused, the status line says why ("Would make a loop: …") and nothing is saved. Esc empties the field. Spex 182. No ⛓ in the field's placeholder: the app's font has no such glyph and drew a box, so the badge (piece 4) needs another mark. Not done: Up/Down through the list (keyboard, low), and in a window under about 850 px tall the field works but the "Blocked by" line is still hidden. Next: piece 4, the badge and the board's Blocked column. Please try it on the desktop.
→ B-275, shift 20261016-134001: piece 4a built, the board. A TODO waiting on an open blocker is now drawn in the board's **Blocked** column instead of its own, as you asked, and the card still shows its own status ("● In progress" on a card in Blocked); the status itself never changes. When the last blocker is done, cancelled or deleted, the card goes back to its own column (tried by dragging the blocker to Done). A done or cancelled TODO stays in Done or Cancelled even if a blocker is still open: it's finished. Dropping a card back on the column it's drawn in now changes nothing, so a waiting card let go on Blocked can't quietly get status Blocked. Dragging a waiting card *out* of Blocked needs your call: **Q-050** (today a drop on In progress does nothing you can see). Spex 184. Next: piece 4b, the "waiting on N" badge on list rows and cards. Please try it on the desktop.
→ B-285, shift 20261016-141001: fixed a slip in piece 4a. Since waiting TODOs are drawn in Blocked, `>` on a waiting In-progress TODO jumped straight to **Done** (one key completed it) and `<` did nothing. `<` and `>` again step from the TODO's own status, in the list and on the board: `>` sets Blocked, `<` reaches Untriaged. Spex 185. What a drag out of Blocked should do is still Q-050.
→ B-275, shift 20261016-145001: piece 4b built, which finishes piece 4: the badge. A TODO waiting on open blockers now says **waiting on 2** (in the Blocked colour) on its list row and its board card, right after its status ("● In progress  waiting on 2"). It counts only blockers still open, so ticking one done takes it from 2 to 1, and the badge goes when the last is finished. A done or cancelled TODO shows none. No ⛓: the app's font doesn't have it, so the words carry it. On a narrow board card (details pane open) there is room for the status or the badge, not both, and the card keeps its status, since the Blocked column already says it waits. Spex 186. Next: piece 5, Default order. Please try it on the desktop.
→ B-275, shift 20261016-155001: piece 5's main part built: the Default sort now follows the links. Under Default, a TODO is drawn after the TODOs it waits on, at every level (top-level rows and each parent's subtasks), and creation order still decides where nothing links them, so top to bottom is an order you can work in. Only links between siblings move rows: a subtask waiting on a TODO elsewhere stays where it was. Tried on `:77`: picking "Plan the cobalt expedition" in "Water the plants"' "+ blocked by…" field moved Water from the top row to just below cobalt, the highlight and the open pane with it. Finishing a blocker doesn't move anything back (the order is about what depends on what, not what's still open). Other sorts (A-Z, Priority, Due date…) ignore the links. A filter with its own order, like Top priority, keeps it except where a link says otherwise. Spex 187. Not done yet: the ↻ mark on a TODO whose loop of links (from another memex client) had to be broken. Please try it on the desktop.
→ B-275, shift 20261016-165001: piece 5b built, which finishes piece 5: the ↻ mark. If a loop of "blocked by" links reaches the memex from another client (TodoMe itself refuses one), the list under Default breaks it at its oldest TODO, and that row now says so: "↻ loop" after its "waiting on N" ("● In progress  waiting on 1  ↻ loop"). Only that one TODO is marked, at any level of the tree. Pressing the × beside one of its "Blocked by" names in the details pane removes that link, which opens the loop, and the mark goes. Other sorts don't use the links, so they mark nothing; the board has no mark. Spex 188. Next: piece 6, "Complete anyway?" for a waiting TODO on every route to Done, with the delete confirm saying how many TODOs it blocks. Please try it on the desktop.
→ B-275, shift 20261016-175001: piece 6 built. Completing a TODO that still waits on an open blocker now asks first, on every route to Done: the list's checkbox and space, the board's checkbox, the pane's Complete, the TODO menu, the Status dropdown, `>` and a drag into Done. It says "It's blocked by 2 open TODOs." with **Cancel** and **Complete anyway** (Enter is Complete anyway; Cancel or Esc changes nothing). Complete anyway finishes only that TODO: its blockers and its links are untouched. A TODO with open subtasks *and* open blockers gets both lines and the usual three answers (Cancel, Just this one, Complete all). The delete confirm now says how many open TODOs the one being deleted blocks ("It blocks 2 open TODOs."), and deleting it still leaves their links in storage. Spex 190 and 191. Next: piece 7, `is:waiting`. Please try it on the desktop.
→ B-275, shift 20261016-175001: piece 7 built, the last one, which finishes U-011 except Q-050. Typing `is:waiting` in the search box (it's offered as you type `is:`) lists the open TODOs still waiting on an open blocker: not a done or cancelled one, and not one whose blockers are all finished. `is:blocked` still means the Blocked status only. Spex 192. Still open: Q-050, what dragging a waiting card out of the board's Blocked column should do. Please try it on the desktop.
