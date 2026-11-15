# Charters: the coverage map

Each charter takes one or two shifts of hands-on exploration with
`qa/bin/qa`. Work them top to bottom: the order is by risk. Each has an
`§n` reference to the matching section of `qa/INVENTORY.md`, which lists
controls, rules and code-level suspicions, all **unverified** until you
reproduce them.

**Status:** `todo` · `active` (shift id) · `explored` (bugs filed; open
work remains) · `done` (explored; nothing open at S1–S3) · `pass2`.

When you finish a charter, set its status and the shift id, list the bugs it
produced, and note what you did **not** get to. A charter isn't done because
the checklist is ticked; the list is a starting point. Follow what you see.

**Focus (the user's direction, INBOX U-004; see PROMPT §2):** core
charters first, in this order: C-01, C-04, C-05, C-06, C-13, C-07, C-08,
C-09, C-12, then C-02 for the core text fields. Go deep (pass-2 angles) on
the core before C-03, C-10, C-11, C-14 and C-15, which are marked `later`.
Tags are the first deepening target (U-004 lists the checks).

**Mouse first (INBOX U-009, 2026-10-14):** TodoMe is driven by mouse.
Weight mouse gestures (clicks, drags, double-clicks, the wheel, presses
on layered things) over keyboard polish when choosing charters, pass-2
angles and bugs. A keyboard route that loses data is still a real bug; a
missing shortcut for something the mouse already does is low priority
(Q-021 is "mouse-only for now").

## Pass 1: every area once

### C-01 · Keyboard routing while typing (INVENTORY §0.3, §0.4)
Status: explored twice (pass 2 done shift 20261017-185001) · Shifts: 20261017-185001 (pass 2, both Tags fields with the band open: B-359, B-360 fixed), 20261017-181001 (pass 2, lower fields: clean), 20261013-082001, 20261013-095001, 20261013-101001 · Bugs: B-002, B-007, B-008, B-015, B-009, B-016, B-017 (all fixed); B-011 (U-002) fixed; B-359, B-360 (pass 2, fixed)
Not yet: key repeat in the kanban (`h`/`l` repeat by design now).
Pass 2 (shift 20261017-181001, by hand on `:77`, no bugs): `n?e x c/jk
hl<>` typed with `qa type` into "↳ make subtask of…", "+ blocked by…"
and "+ add a subtask…" lands whole in each (no dialog, mode, cursor or
store change); Tab, Home, End, PgUp, PgDn, Delete and Enter there leave
focus, mode and cursor alone (Enter in the subtask field adds the title
exactly, focus kept). Phantom-subtask try: Esc out of the subtask field,
type "ab" + Enter: no subtask, focus `:list`. A half-typed "+ blocked
by…" query, then a click on another row: field emptied, candidates gone,
`j` moves. New TODO dialog's Tags field: `n?e/jk<>` lands whole, Up/Down
with no matching label do nothing, Enter keeps the dialog, Ctrl+Enter
stores `tags=["n?e/jk<>"]`. Still for pass 2: the editor's Tags field
with the label band open (Up/Down, `?`, Tab), and the dialog's Tags
field with the band open (B-020/B-068 territory).
Pass 2, shift 20261017-185001 (band open, by hand + spex 246/247):
`?jk` typed into the editor's Tags lands as text (no Help, no mode);
Down clamps on the last label, Up past the first returns to the typed
text; Home/End/PgUp/PgDn and Enter on an empty field with nothing lit do
nothing; Esc closes the band, then the dialog, and the draft (title and
half-typed label) is back on `n`; Tab off a lit label drops it and keeps
the typed text. Found **B-359** (S3): Ctrl+Enter / Ctrl+S saved the
typed fragment under a lit label (mouse Create kept the lit one 3/3 once
fixed). Found **B-360** (S1): Enter with text selected crashed the
Tags fields and "+ add a subtask…" for the session (contrib keeps the
selection across a text put). Both fixed. Still untried: Ctrl+Down /
Alt+Down in Tags (the band walk ignores modifiers; Shift+Down lit a
label and kept the selection, harmless since B-360).
- [x] Type every shortcut character (`n e x c / ? j k h l < >`, space, Tab,
      Enter, Delete, Home/End, PgUp/PgDn) into **each of the 7 text fields**
      (§0.1), with real keys (`qa type`/`qa key`). Record which ones leak, in
      a matrix in the bug entry. (The matrix is in B-002. All 7 fields are
      fixed and covered by spex 33 and keymap_test; field 7 was B-007.)
- [x] Details editor: does Enter in the title cancel the edit or open another
      TODO? Does Tab switch views? (Both did, via the keymap. Fixed by B-002.)
- [x] Subtask field: does typing fire list shortcuts? After Esc, is the
      hidden field still focused (phantom subtasks)? (B-007, fixed. Esc now
      blurs it. A phantom-subtask repro by hand is still worth one try.)
- [x] **New suspicion:** `tools_bar.ex` ignores `{:focus_lost, _}`. Click
      the search bar, then click a list row: is focus stuck at `:search`, so
      that `j`/`k`/`n` are dead until Esc? (Yes, clicking empty list space:
      B-015, fixed in shift 20261013-095001, spex 33. Clicking a *row* while
      the bar is focused is fine: it opens the TODO and `e` edits it.)
- [x] `/` then typing fast: nothing lost at 0–200 ms after `/`, and none
      with `/` and the next key rolled over. (Only a zero-hold burst
      faster than any keyboard lost text.)
- [x] Caps Lock on: GLFW never reports lock mods, so it's harmless today;
      a driver that did would have switched every shortcut off. B-016, fixed.
- [x] Key repeat: holding Enter in the title made one TODO, but the repeats
      opened an unrelated TODO; holding space flipped completion per tick.
      B-017, fixed: only movement repeats (spex 34).

### C-02 · Clipboard and text editing in every field (§0.1, §0.2)
Status: explored twice; pass 3 on the pane's foot fields done (shifts 20261017-222001, 20261017-224002), on the editor's description (shifts 20261019-062001, 20261019-064001, 20261019-070001) · Shifts:
20261013-164001, 20261013-171001 (bump, first paste checks), 20261014-051001 (search and tag paste), 20261014-055001 (cut, subtask and editor-tag paste), 20261014-062001 (editor refusal by mouse, paste reach), 20261014-064001 (dialog over editor, selection, failure path) · Bugs: B-001,
B-021, B-069, B-070, B-071, B-110, B-112, B-113, B-114, B-115, B-116, B-117,
B-118, B-119, B-120, B-450..B-455
- Shift 20261013-171001: the bump is in. Ctrl+V checked by hand in the
  dialog's title and description, the search bar, and the details editor's
  title and description: all paste. A click below the last line puts the
  caret at the start (B-070, upstream). Ctrl+A, Ctrl+C out to `qa clip-get`
  works in the title. Two lines pasted into the title stored a newline
  (B-071, fixed app-side). Not yet: tag and subtask fields, Ctrl+X, a newline
  pasted into the tag or search field, Home/End and Shift+arrows on the bump.
- Shift 20261013-164001: the Q-001 bump changes how fields take text (a
  focused TextField *captures* `:codepoint`). Explore this charter on the
  bumped tree, not on af27f6f; spex 56 (paste) is parked in
  `qa/patches/contrib-bump/`.
- Shift 20261014-051001: two lines pasted into the search bar kept the
  newline (B-112, fixed: the store flattens a search, spex 56); into the
  dialog's Tags field they made a label with a newline (B-113, fixed in
  `TagEditor.add/2`, spex 56). Ctrl+Home / Ctrl+End do nothing in the description
  (B-110, upstream). Still untried: the subtask field and the details
  editor's tag field with a two-line paste, Ctrl+X, the rest of the list
  below.
- Shift 20261014-055001: two lines pasted into the subtask field store one
  line (the field overprints them until Enter: B-071's upstream half); into
  the details editor's Tags field, one chip `alpha beta` (B-113 holds).
  **Ctrl+X** updated no draft anywhere (B-114, S2, fixed: spex 73): an
  emptied title still created the old one. Replaying it found B-115 (S3,
  fixed: spex 05): a refused mouse Create left no field focused. Not yet:
  the details editor's blank-title Save by mouse (same focus question as
  B-115), Ctrl+X in the subtask field (safe by design: its text comes with
  Enter), Shift+arrows, double-click, the copy/cut error path.
- Shift 20261014-062001: the editor's blank-title Save **by mouse** left
  no field focused (B-116, S3, fixed: spex 38), checked refused from the
  title, description, Tags field and with nothing focused. Ctrl+V in the
  editor title pastes there only (search bar and description untouched).
  Once in 5, `e` right after `qa reset` opened the editor with no field
  focused (B-117, fixed the same shift: the root's `:focus` could beat
  the pane's queued build; reproduced on demand by suspending the pane). Not yet: Ctrl+V reach with the New
  TODO dialog open over the details pane, Shift+arrows, double-click, the
  copy/cut error path.
- Shift 20261014-064001: Ctrl+V into the New TODO dialog opened over the
  details editor lands in the dialog only; the editor keeps its draft and
  gets the keyboard back after Create. Shift+Left selection, Ctrl+C, and
  typing over a selection all work (saved "…leaking pipe"). Double-click
  and drag select nothing in any field (B-118, S3, upstream: direct mode
  has neither). A refused copy, cut or paste said nothing (B-119, S3,
  fixed: an error status line; spex 74). A blurred field keeps drawing
  its selection, even over the placeholder after Ctrl+A then × (B-120,
  S4, upstream). Home/End fine; unicode stored right (glyphs: B-027);
  title and tags trimmed, description indent kept; a 320-character word
  as a title is ellipsised on the card, heading and history line; Ctrl+A
  + Ctrl+C copies from the search bar and the editor's Tags field, and a
  cut Tags draft adds no chip. Pass 2 left: Ctrl+C/X in the subtask
  field, held keys (repeat) in each field, paste while a dropdown is open.
- Shift 20261014-110001 (pass 2): subtask field Ctrl+A/C copies, Ctrl+X
  empties (Enter then adds nothing), Ctrl+V + Shift+Left cut + Enter adds
  the right text. Held keys (press + N repeats, `Keyboard.hold/2` via `qa
  eval`) land exactly N+1 times in the subtask field, search bar, dialog
  title (spaces, `n`), dialog description (`x`, Enter: 4 newlines
  stored), editor title (`e`, `c`), editor description; held Backspace
  stops at the chips in both Tags fields (Backspace never removes a chip);
  held Enter in the subtask field adds one subtask. Paste with a list open
  (dialog Priority, toolbar Sort, pane Status, menubar TODO over the
  editor) closes the list and pastes nowhere; a letter with a menubar menu
  open is swallowed too, and the editor gets the keyboard back. No bugs.
- [x] Ctrl+V / Ctrl+C / Ctrl+X / Ctrl+A in each field, using
      `qa clip-set`/`clip-get`. (Ctrl+A + Ctrl+X done in the search bar,
      dialog title and description, editor description: B-114. Ctrl+A +
      Ctrl+C in the title works.)
- [x] Does one Ctrl+V paste into **every** live field (no `focused` guard)?
      Check the search bar and the parked dialog fields with `qa todos`.
- [x] Multi-line paste into single-line fields: are newlines embedded in the
      title? (yes: B-071, fixed in the store; tags and search untried)
- [x] Home/End, Shift+arrows, click to place the caret, double-click, very
      long text, unicode/emoji/RTL, leading and trailing whitespace.
- [x] Copy and cut failure paths: is an error ever shown to the user?
      (no: B-119, fixed)
Shift 20261016-005001: two lines pasted into the New TODO dialog's Title and Tags overprinted until Create (**B-257**, S4, fixed; spex 160; "Make subtask of…" shares the fix, not tried by hand). The details editor's title and Tags did the same: fixed under B-257, spex 161.
Shift 20261016-014001 (by hand, closes B-257's leftover): "Plan the\ncobalt" pasted (Ctrl+V) into the dialog's "Make subtask of…" reads "Plan the cobalt" on one line, lists "Plan the cobalt expedition"; Enter picks it, Ctrl+Enter creates the subtask under it with "Created "X" as a subtask of "Y"". Nothing to file.
Shift 20261017-222001 (pass 3, the fields added since pass 2: the pane's
"+ blocked by…" and "↳ make subtask of…"): **B-371** (S3) found by reading
the handlers: Ctrl+X in the pane's three foot fields never reached the pane
(B-114's clause named only the editor's fields), so a query cut empty kept
its candidates for Enter and a cut subtask draft still refused other rows.
Spex 254 (red first, see B-371). Spex 253 guards shortcut characters
(`x?<>jke `, and a space inside the picked query) typed into both pick
fields. Read, not driven: Tab there is halted (Esc leaves), Ctrl+S is a
no-op outside the editor, paste reports `text_changed`. By hand: a
300-character paste ("cobalt " + x's) still lists cobalt (Similar drops a
last word that bites nothing: by design, B-195/B-263); "Plan the\ncobalt"
pasted is one line and Enter links it; after the long paste, Ctrl+A,
Backspace, the next text sits scrolled off the left (B-289's family,
noted there); Ctrl+Z after a cut gives "cobal" back (B-161, upstream).
On the fixed build, a cut in "make subtask of…" drops its candidates and
Enter changes nothing; Ctrl+Backspace in "+ blocked by…" takes a word and
the candidates follow. The New TODO dialog's "Make subtask of…": "cobalt" typed (side
box lists cobalt), Ctrl+A, Ctrl+X: the box goes, Enter picks nothing,
Ctrl+Enter creates "Cut probe" with no link. Untried: Ctrl+Delete and a
held key in the pick fields.
Shift 20261017-224002 (those leftovers, by hand on `:77`, shots
`qa/.runtime/shots/20261017-2258*`/`2259*`): in both pick fields, "zzzz
water" (or "zzzz cobalt") lists nothing; Home, Ctrl+Delete takes "zzzz "
and the box follows ("Water the plants" / cobalt); End, Backspace held (8
repeats) empties it and the box goes, and Enter then links or moves
nothing; "cobalt" and Enter held (12 repeats) makes one link (one
"Blocked by", one "Parent" History line), the field emptied with the
keyboard kept. No log errors. Nothing to file. Found on the way:
blocked-by and make-subtask-of both accept the same TODO, so a subtask can
wait on its own parent (**Q-066**). Pass 3 of the pane's foot fields is
done; the dialog's "Make subtask of…" Ctrl+Delete was not driven (same
contrib path, same `text_changed` handler as typing).

Shift 20261019-052001 (by reading while spex quarter upper-a held `:77`,
then driven): a paste the app cleans (two lines, a tab, a control
character) into the **middle** of a one-line field put the caret at the
field's end, so the next letter landed after the text: the New TODO
title, tags and parent fields, the editor's title and tags, the subtask
field and both foot pickers (**B-448**, S3, fixed: `FieldText.put_cleaned/4`
keeps the caret, as the description already did; the search bar too;
spex 322). Not tried: a pasted
invisible format character (U+200B, U+FEFF) inside a title still draws
a box (B-027's; B-226 refuses one only when it is all there is).

Shift 20261019-062001 (pass 3 on the details editor's description, by
hand on `:77`): a 400-character paste (one 300-letter word) wraps cleanly;
Ctrl+Z takes it out in one step; a paste the pane cleans (a tab, a
U+200B) undoes in one step too, and Ctrl+Shift+Z brings back the clean
text, which Save stores. A click on a wrapped continuation line places
the caret where pressed; Up/Down keep the column by drawn line. Home/End
act on the whole paragraph (**B-452**, S4, upstream). A 60-line paste
scrolls to the caret, but the caret's line is cut by the bottom border
(**B-451**, S4, upstream). Ctrl+A, Backspace, Save stores `""`, and the
pane then drew a blank box, as for every TODO made with no description
(**B-450**, S4, fixed: spex 324). Ctrl+Backspace is word-wise now;
Ctrl+Left/Right still per character (B-036 note). The New TODO dialog's
Ctrl+Z is still dead (B-160's upstream half). Not tried: Shift+Down
selection over wrapped lines, a paste into a selection spanning lines,
the `[[` picker after a paste.

Shift 20261019-064001 (pass 3 leftovers, the editor's description, by
hand on `:77`): a 4-line paste, then a click mid-line 2 and Shift+Down
×2 selects across hard lines exactly; a 2-line paste over it replaces
the selection and Ctrl+Z restores all of it. `[[` typed right after a
paste opens the picker, and a press on its row links. Ctrl+Z after a
pick **by mouse** went to `[[co`, not `[[cob` (**B-453**, S4, fixed:
spex 325); an Enter pick was right. The dialog's picker has the same
shape, unseen while its Ctrl+Z is dead (note on B-160). Over **wrapped**
lines (80 words, 4 drawn lines): Shift+Down ×2 from mid-row 1 selects to
the same column two rows down, typing replaces it and the text rewraps;
Shift+Up ×2 then Ctrl+X copies exactly that span and Ctrl+S stores the
rest. A paste ending in `[[cob` opens the picker as typing it would; a
pick, then Ctrl+Z twice, steps back to `ref [[cob`, then to before the
paste. Shift+Down on the last drawn line and Shift+Up on the first
select nothing (**B-454**, S4, upstream: a convention). Not tried: a
selection spanning a link's own text, then a pick; Shift+Down through a
link's text.

Shift 20261019-070001 (pass 3 leftovers, by hand on `:77`): a `[[cob`
pick typed at the start of "Old idea"'s description (a press below the
text puts the caret there, B-070) left the paragraph starting with a
space; it wrapped, and the drawn row lost the space, the caret was drawn
2 columns right of where X landed, contrib's bracket boxes too, and a
press before the drawn "X" put Q inside the link's uuid (`…f4Q3)`).
Same in the New TODO dialog's description ("  - an indented bullet…"
drawn without its indent). An indented paragraph of numbered words: a
press at drawn row 2's start typed `wZ20` (**B-455**, S3, upstream:
contrib `Wrapping.word/3` swallows a paragraph's leading spaces while
`segment_source_starts/2` and `source_offset_after/2` count from 0;
patch `qa/patches/b455_wrap_indent.patch`, parked spex 326, green on a
patched `/tmp` copy). The viewer keeps the indent (its own wrap and
`draw_line/4`). Still not tried: a selection over a link's own text,
then a pick; Shift+Down through a link; a tab-indented paragraph (tabs
are turned to spaces by the pane: B-442).

### C-03 · Calendar view (§9, §2)
Status: explored (shift 20261017-021001: the checklist done; B-309 and B-308 fixed, spex 205, 206) · Shifts: 20261016-212001 (B-296 by reading), 20261017-011001, 20261017-014001, 20261017-021001 · Bugs: B-296 (S3, fixed), B-307 (S4, fixed), B-308 (S3, fixed), B-309 (S3, fixed)
- [x] `j k ↑ ↓ Home End PgUp PgDn` in Calendar: suspected RootScene crash
      loop. Since B-296 (shift 20261017-011001) they translate to nothing
      there (unit-tested); `j` by hand: no log errors.
- [x] Do space, `< >`, `x`, `e` and Enter act on an invisible list cursor?
      Yes: B-296 (shift 20261016-212001; space completed a hidden TODO).
      Fixed shift 20261017-011001: in the calendar only `c`, Tab, `n`, `/`
      and Esc act (with the pane open, `e`/`x` on the pane's TODO); the
      bar says "c back to list   n new   / search". Spex 203.
- [x] Esc in the calendar; `c` and Tab back; the day panel; "+ TODO on this
      day"; ‹ › months; out-of-month days. (Shift 20261017-021001: Esc
      with nothing open does nothing, and the hints promise no more; ›
      shows November with the panel kept on Oct 18; a press on Dec 1 in
      November's grid selects it without changing month; "+ TODO on this
      day" there made a TODO due 2026-12-01 with a dot on that cell.)
- [x] Changing a due date: does the TODO stay on its old day as "tagged"?
      No: Dec 1 → Dec 30 in the pane's picker replaced the ISO tag
      (`["#TODO", "2026-12-30"]`), Dec 1's panel read "nothing on this
      day", History recorded it.
- [x] The details pane open alongside the calendar: is the day panel
      clickable through it? Yes, at 1200×800 (B-308, now S3, fixed shift
      20261017-021001, spex 206: the panel narrows to 200 px, then the
      grid, so both stay in the frame).
- [x] A long title in a day-panel row: ran over "due" and off the
      window (B-307, fixed shift 20261017-014001, spex 204).
- [x] The panel in a narrow frame (pane open, window < ~1520 px): slid
      under the details pane and its hidden parts took presses (B-308,
      fixed shift 20261017-021001).
- [x] A day with many entries: 28 of 40 listed, the rest unreachable
      (B-309, fixed shift 20261017-021001: rows that fit, "N earlier" /
      "+ N more", the wheel, not under a dialog; spex 205).
- Left for a pass 2: a TODO with both due and planned on one day (two
      rows or one?); a cancelled TODO in the panel (B-129, S4, open);
      800×500 with the pane open, the grid at its 140-px floor (cell
      counts poke out of 20-px cells: calendex's drawing).

### C-04 · New TODO dialog (§17, §14)
Status: explored twice (pass 2: shifts 20261014-134001, 20261014-140001 and 20261014-170001; B-147, B-148, B-149; pass 2 complete; pass 3 started shift 20261017-231001: B-372; continued 20261017-233001: B-373, B-374; finished 20261018-000001: spex 258, Q-067) · Shifts: 20261013-092001 (dropdown Esc only), 20261013-101001 (tags), 20261013-103001 (tags: keyboard pick, overflow, long labels), 20261013-105001 (the rest of the checklist), 20261013-111001 (B-024), 20261014-124001 (B-144 only), 20261015-090001 (B-201/B-202's dialog half: Tags kept its keyboard after a blank-panel or chip-× press; spex 77) · Bugs: B-251 (S4, fixed shift 20261015-230001, found from B-250: after a long title was created, the next New TODO's empty title field kept its scroll and showed no caret; spex 151), B-144 (S3, fixed shift 20261014-124001: after a label picked from the band by mouse nothing had the keyboard; spex 27), B-002, B-005, B-012 (dialog lists fixed: Esc used to close the dialog and lose the draft), B-018 (fixed: half-typed tag dropped by Create), B-019 (fixed: chips wrap to three rows + "+N more"), B-020 (fixed: Down/Up/Enter pick a suggestion), B-021 (upstream, S2: long text garbled in every single-line field; fixed by Q-001's contrib bump), B-022 (fixed: long chip text shortened), B-023 (fixed 20261013-190001: the status line says "hidden by the … filter" / "the search", spex 59), B-024 (fixed 20261013-111001: Tab reaches Priority/Status, keys work the lists; Due waits on B-014), B-025 (short window overflow), B-026 (Q-006: click outside loses the draft), B-027 (emoji tofu), B-125 (S4, fixed shift 20261014-082001: a press on the empty panel blurred the field and dropped what was typed next; spex 77); Q-003 (tags not editable after create), Q-004 (tag case/commas) · Feature, shift 20261015-040001: Q-025 b1 added a fourth text field, "Make subtask of…" (beside Cancel/Create, last in Tab order, spex 103); hostile input and Esc order explored shift 20261015-043001 (B-188, B-189, B-190 fixed; spex 103); narrow windows and Tab order still to do · Shift 20261015-134001 (long labels, scale of label text): B-005 ruled by design (the gap is the band); B-216 (S3, fixed: the band cut every label to 150 px, so two sharing a long prefix were one bubble) and B-217 (S3, fixed: the same for chosen chips beside the field), spex 125. Still to try: many long chosen labels to reach "+N more" with wide chips; a label wider than the band in the 800×500 dialog · Shift 20261015-141002 (the full spex run's 26 min, so `TagEditor`'s layout probed from a copied build): "+N more" is placed right (sixteen labels: 12 chips + "+4 more", nothing past the row) but was sized by the old estimate, so 8 px left, ≈20 px right: B-218 (S4, fixed, spex 126). A label wider than the band can't depend on the window: the panel is a fixed 560 px, so the band is 520 px at 800×500 too (only B-025's vertical overflow differs). Latent: a details pane under ≈210 px gives chosen chips negative widths (window < ≈420 px). Full spex run 123/123 the same shift. Shift 20261015-170001 (those leftovers): Enter held in the title (press + 12 repeats) makes one TODO and no errors; the highlight stays where it was after a create (by design, USER_STORIES S2). Tab ring: title → description → Tags → Priority → Status → make subtask of… → title, Shift+Tab wraps back to make subtask of… with its popup; Due is skipped (B-111, upstream). At 800×500 make subtask of… falls back to "Enter picks: …" and works; the panel hung 28 px off both edges with the new subtask heading's × on the top edge: **B-025** (S4, fixed: the label band gives up to 28 px in a short window; spex 134). The Due calendar (and the pane's Due/Planned) drops past a 500 px window's bottom: **B-229** (S3, upstream: contrib DatePicker only opens downward; patch sketched). Still to try: a 3-chip-row band at 800×500 (8 px sliver, latent); the dialog under ≈700 px wide
Shift 20261017-231001 (pass 3, short window): the label band with three
chip rows at 800×500 was 8 px (**B-372**, S4: 84 − 28 squeeze − 56 + 8),
its labels a 2 px sliver; found in code, unit test red, spex 255. The
suggestion chips hit-test below the band but end 6 px above the controls
row, so no press is misrouted. The details editor's band is never
squeezed. Still untried: the dialog under ~960 px wide is out of spec
(Q-009: fits to ≈960), so not a lead.
Shift 20261017-233001 (pass 3, presses on the tag widgets' own rects,
by reading which ids each host handles, then by hand + spex): a press on
"+N more" in the dialog took the keyboard from Tags and the next label
vanished (**B-373**, S3, fixed, spex 256; the editor already kept typing,
B-218). A press on the label band's empty space closed the band and did
the same, in the dialog and the editor (**B-374**, S3, fixed, spex 257;
the band now keeps its half-typed query). Not yet: × on a visible chip at
800×500 bringing a hidden one in; 800×500 keyboard-only with chips.
Shift 20261018-000001 (pass 3, those leftovers): B-374's editor half now
has **spex 258** (red without the pane's clause). At 800×500 the dialog
draws 7 of 13 labels and "+6 more"; × on a visible chip brings the next
in, a label typed after it goes behind "+6 more", and Create stores all
13 exactly. The editor at 800×500 keyboard-only (`j`×9, Enter, `e`, Tab
Tab, a label, Enter, Ctrl+S) adds it (6 drawn, "+7 more"). No bugs. No
key removes a chip, and a label behind "+N more" can be removed only by
removing visible ones first: **Q-067**. C-04 pass 3 is done.
Shift 20261015-163001 (hostile input): a pasted lone U+200B / U+200F+U+FEFF title made a tofu TODO (B-226, S4, fixed: `Validate.blank?/1` in the dialog, the editor's title, the subtask field and tag labels; spex 132).
Pass 2, shift 20261014-134001 (keyboard only): `n`, title, Tab, a two-line
description, Tab, a label + Enter, Tab to Priority (Enter, Down, Down,
Enter: P2), Tab to Status (Enter, Down, Enter) all work with no mouse. But
nothing created once the title was left: B-147 (S3, fixed: Ctrl+Enter now
creates from any field, the hint says so; spex 36). Also fine the same
shift: Shift+Tab walks title → Status → Priority → Tags → description and
every value lands; a 300-char single-word title (field scrolls; list and
status line end in "…"); labels `<b>&amp;` (trimmed) and Hebrew (stored
right, drawn as tofu: B-027); all survive `qa restart`; Ctrl+Enter with
Priority open (the highlight is dropped, like Esc) and with the Due
calendar open (closes, creates, clicks still land). Paste into every
field: two lines into the title store one line (but the field overprints
both: B-071, upstream); a pasted tab was deleted, gluing words: B-148
(S3, fixed; spex 56); a padded label is trimmed. Not yet in pass 2: Enter held in the title (B-017 says held
keys are fine), the similar-titles column at 300 TODOs, 800×500 with the
keyboard (B-025).
Pass 2, shift 20261014-140001 (scale, keyboard): at 300 TODOs the
similar-titles column ranks an exact duplicate first ("Bulk row 150"), a
click opens it with the list scrolled to it, and `n` brings the draft
back. But the resumed draft's title had no caret (or a flickering one):
B-149 (S3, fixed app-side; root cause in contrib's TextField, patch in the
entry; spex 84). A one-character last word ("Bulk row 1") is ignored by
design (two letters or more). 800×500 keyboard-only: title, description,
a label, Priority by keys, Ctrl+Enter from Status all land (the panel
still overflows top and bottom: B-025). A held Tab in the description
moves one field and leaves no tab behind (stored `one`). Not yet: Enter
held in the title.
Shift 20261013-161001: user ANSWERs unblocked B-023 (Q-005: say "hidden by the … filter") and B-026 (Q-006: park the draft); B-026 fixed (spex 54; the draft parks on Esc/click-outside; `ViewStore.discard_new_todo_draft/0` resets it for spex). New feature B-067 (U-005: similar titles while typing). Tag editing in the details editor is B-068 (Q-003).
Shift 20261013-195001 (feature): B-067 built: similar titles beside the panel while the title is typed; a click opens the old TODO (draft parked), revealing it if the search/filter hid it; the dialog now owns its Esc (hides the similar rows first, then closes). Spex 61. Not yet explored: the rows at 300 TODOs by hand, a narrow window (no room → none), Esc with a dropdown and the rows both open.
Done in 20261013-105001: opened by `n`, the button and the TODO menu (all
work; calendar "+" not tried); every field set (keyboard + mouse) reaches the
store and survives `qa restart` (guarded by new spex 35); whitespace-only
title refused with the draft kept; leading/trailing spaces trimmed; quotes,
backslash, `<>&`, accents and shortcut characters stored exactly; clicking
away from the tag field keeps the half-typed text (Create then takes it,
B-018); Tab order is title → description → tags → title (B-024); click
outside cancels and loses the draft (B-026); the "Top priority" suspicion
is real (B-023); 800×500 overflows (B-025). Still not done: calendar "+",
Enter held down by hand, the Due picker below the panel (B-014 territory),
the pass-2 angles.
Done in 20261013-103001: keyboard pick (Down/Up highlight, Enter takes it,
Up from the first returns to the typed text; band scrolls to it), 11 long
tags (three chip rows, "+N more", removing one brings the next in), the
band pushed under extra chip rows, a 30–36 character label (chip shortened
with "…"; the field itself shows nothing while typing, and a 90-character
title draws garbled: B-021). Not yet:
clicking away from the tag field; Esc with a label highlighted (closes the
whole dialog; arguably should drop the highlight first: ask before
changing); holding Down (repeat is handled, not driven by hand).
Done in 20261013-101001: a new label, case variants, commas, spaces, `#`,
a half-typed tag + Create / title Enter / Esc, chip overflow, narrowing
by a fragment (works, case-insensitive), keyboard pick (none: B-020), the
vocabulary after `qa restart` (kept). Not yet: a very long label;
clicking away from the tag field; every other checklist line below.
Suspicion: after a restart the default filter is "Top priority", so a
TODO created with no priority vanishes from the list right after
"Created". Check it against USER_STORIES S2 and DEVIATIONS before filing.
Not yet: the whole checklist below, and U-004's tags checklist. The Due picker's Esc is B-014 (upstream); its open calendar also overflows the panel and covers Create.
- [ ] Every way to open it (`n`, the button, the TODO menu, calendar "+").
- [x] Create with every field set; check the store (`qa todos`) for each
      value.
- [x] Blank or whitespace title, a very long title, Enter held down.
      → shift 20261014-170001: Enter held (press + 8 repeats) in the title
      creates one TODO and opens nothing (B-017's fix holds); held in the
      Tags field it adds one chip; Ctrl+Enter held from Tags creates one;
      Enter held on the delete confirm deletes one and opens nothing.
- [ ] Tab/Shift+Tab order, Esc, clicking outside, a date picker hanging
      below the panel.
- [ ] Tags: vocabulary, narrowing, chips that overflow (are they saved
      unseen?), tags with spaces, ISO-looking tags, case variants.
- [ ] The layout gap (B-005); a short window (under 556px tall).
- [ ] **Tags (U-004), in the dialog:** create a brand-new label; find an
      existing one by typing part of it; pick it with the mouse, and with
      the keyboard; remove a chip; duplicates, case variants, spaces,
      commas, a very long label; the half-typed tag when you click away,
      press Esc, or press Create; does a new label reach the vocabulary at
      once, and after `qa restart`? Guard what works with spex 27; don't
      redesign it.

Shift 20261015-043001 (QA, Q-025 b1's "Make subtask of…" field): shortcut
characters, `#tag`, quotes, `\`, `<>` and ☕ all type into it (no command,
no error); a query matching nothing shows no list and no word (left: a
"no TODOs match" line would help, S4, not filed). Found and fixed
**B-188** (S3: Create with a query typed but no row picked made a
top-level TODO silently; now refused with a message), **B-189** (S4: Esc
cleared the field only while it listed TODOs, else closed the dialog),
**B-190** (S3: after a mouse pick no field had the keyboard). Spex 103
gained two scenarios and a step. Still to check: the field at 1100×720
and 800×500 (B-187), a parked draft's query (reopening seeds the field
empty: the query is dropped, the picked parent kept), a parent deleted
while picked. Checked fine: Tab from it with candidates up wraps to the
title, the list stays, typing lands in the title.
Shift 20261015-120001 (QA, those leftovers): **B-187** fixed (S4: the
candidates' heading overran its 246 px column at 1100×720; the column
now draws the first heading that fits, "Subtask of — click one"; spex
119 measures both headings with the app font). **B-211** found and
fixed (S3: at 800×500 the column has no room and drew nowhere, yet
Enter picked its first row unseen; a line over Cancel/Create now says
"Enter picks: <title> (+N more)"; spex 120). **B-212** found and fixed
(S4: a draft parked by a click outside kept its half-typed tag but wiped
the parent query; spex 121). Checked fine: a parent picked, the draft
parked, the parent deleted, the draft reopened → plain "New TODO",
Create makes a top-level TODO with no links. C-04's leftovers are now
done; still unexplored: a parent deleted by another memex client while
the dialog is open (B-041 territory: needs a second client), the
similar titles at 800 px (none shown, by design: no key acts on them).
Feature, shift 20261015-233001: the description's `[[` link picker (B-075
leftover; list in the similar titles' column, press or Enter picks, Esc
closes only it; none at 800 px, where Enter stays a newline; spex 152).
Still to try on it: a pick after Tab away and back, `[[` mid-line in a
multi-line description, a draft parked with `[[que` open.
Feature, shift 20261016-003001: Down/Up light a row of the dialog's
picker and Enter picks it, on a description's second line too (spex
157); at 800 px (no column) the arrows stay the field's. Still to try:
the lit row when a second client changes the matches, a parked draft
with a row lit.
Shift 20261016-050001 (qa, pass 2 hostile input in the `[[` box,
description): `[[cob` lists Plan the cobalt expedition; `]]` closes the
box and Backspace over it reopens it; `[[cob)` still matches (words) and
Enter replaces the whole `[[cob)` with a well-formed link, so the `)` is
eaten (judged fine: it was in the query); `🦀 «quote» \ <a&b> [x](y)`
typed after it is stored exactly, Create gives one `mentions` link (the
non-memex `[x](y)` makes none) and the pane draws it all (emoji tofu,
B-027). A 300-char `[[cobalt…` shows "No match"; Enter there is a
newline and closes the box. Paste: a pasted `cobalt` after `[[` opens the
picker and a mouse pick works; a two-line paste after `[[` ends the query
and closes the box. No bugs. Still to try: the same in the details
editor's `[[` box (spex 107 covers basics), Ctrl+Z straight after a pick
(known gap, B-075).

Shift 20261018-040001 (qa, long titles in the dialog's lists): a TODO
listed for its 31st word read "Filler word Filler word…" under Similar
TODOs, Make subtask of…, `[[` and the 800 px "Enter picks:" line
(**B-385**, S4, fixed, spex 268: each now reads "…Zanzibar spice
order"). Still untried here: a lit `[[` row (Down) on a cut-from-match
title; an RTL title matched deep inside.

Shift 20261018-231001 (qa, the deferred-hand-over family's last read):
the dialog's `:keep_typing`/`:keep_tag_typing` (`new_todo_dialog.ex:312-347`)
are guarded: a list opened inside the 120 ms sets `focused_field` to
itself, a field's `focus_gained` sets its own, and a close or reopen
resets `open?`/`blurred_field`. The Due picker sends the dialog no event,
but a press on it lands on the panel, so the title takes the keyboard back
120 ms later and keeps it through the calendar (the pick is captured). By
hand: `n`, "Duecheck", Due, the 23rd, `Z`, Enter → "DuecheckZ" due
2026-10-23, dialog shut, no log errors. Also clean: the list pane's
`:edge_pull` and ViewStore's `:clear_status` (both ref-stamped). Nothing
filed; the family is read through everywhere.

### C-05 · Details pane: viewer and editor (§10, §11)
Status: explored twice (pass 2 finished shift 20261018-053001: the editor keyboard-only with shortcut letters at 1000×800, Q-070; shift 20261018-050001: the 300-character blocker/parent leftovers done, B-386 fixed); earlier (shift 20261016-063001: the `[[` box's leftovers, B-267 fixed (S3: an emoji composed as two codepoints, 👍 + skin tone, left its line no `[[` picker; editor and dialog; spex 171); held Down driven by hand (a press + 10 repeats over `[[pla`'s two rows stops on the last, the caret stays at the query's end, Enter links that row, stored exact); a shrinking box reads safe in code (the lit row and Enter both clamp to the rows drawn), not driven; `[[the` says no match by design (`Similar`'s stop words); RTL queries untried (shift 20261016-070001: a Hebrew `[[לקנ` lists its TODO, Enter links it, the stored text exact, the link opens it; a lit second row survives a shrink to 800×500 and Enter links that row: the `[[` leftovers are done); shift 20261016-043001: B-263 fixed, a space after a part-word in either picker is read as a slip even when the other words match, spex 168; shift 20261016-032001: the `[[` picker's order at 300 TODOs, B-262 fixed (a done TODO typed in full was left off both pickers), B-263 filed (S4, a trailing space after a part-word); shift 20261016-025001: links at 300 TODOs, B-261; shift 20261014-114001: focus race, editor tags; shift 20261014-124001: editor tags at 800×500, mouse picks; shift 20261014-170001: History paging and short window; shift 20261014-172001: the editor box mouse-led, Ctrl+Z) · Shifts: 20261013-111001, 20261013-114001, 20261013-120001, 20261013-123001, 20261014-073001 (B-123), 20261014-114001 (pass 2), 20261014-124001 (pass 2), 20261015-082001 (`[[` picker: B-199, B-200 fixed; B-201 open), 20261015-090001 (Tags focus: B-201 fixed, B-202 found and fixed, dialog too; `[[` leftovers: two links on one line and a 300-char query fine, B-070 seen landing typing inside a link; resize with the box up still untried), 20261015-095001 (resize with the `[[` box up: the box follows the Tags field and keeps its match, but any resize wiped the editor's typing from all three fields and took the keyboard, B-203; the New TODO dialog is safe, its panel is fixed-size; still to check: a half-typed subtask or "make subtask of…" query through a resize in the viewer), 20261015-122001 (that resize leftover: both keep text, caret and keyboard through 1680×1005 → 1500×900 → back, and Enter adds/moves; a shrink to 800×500 hid the "make subtask of…" field yet its Enter moved the TODO under an unseen TODO, B-213 fixed), 20261015-145001 (refused pane presses and day chips: B-219, B-221 fixed, B-220 upstream; spex 127) · Bugs: B-219 (S3, fixed shift 20261015-145001: a link or Subtasks row pressed with a half-typed subtask was refused but moved the list highlight; spex 127), B-221 (S3, fixed shift 20261015-145001: the dialog's similar-title press, refused, cleared the search and said "Opened"; spex 127), B-220 (S3, upstream: a press in the subtask field's lower half puts the caret at column 0), B-213 (S3, fixed shift 20261015-122001: after a shrink hid "make subtask of…", Enter moved the TODO under a TODO nobody could see; the hidden-subtasks note now names it, spex 122), B-203 (S2, fixed shift 20261015-095001: a resize wiped the editor fields' typing and keyboard; the next key replaced the draft; spex 111), B-199 (S3, fixed: `[[` inside a link's text nested a link), B-200 (S3, fixed: the `[[` box outlived the description's focus), B-201 (S3, fixed shift 20261015-090001: a press on blank editor or dialog space after Tags left no field the keyboard, Ctrl+S deaf; spex 77), B-202 (S3, fixed shift 20261015-090001: a chip's × did the same, editor and dialog; spex 77), B-160 (S3, fixed shift 20261014-172001: Ctrl+Z/Ctrl+Shift+Z did nothing in any field; the editor and search bar now forward them to the field; the dialog waits on a contrib patch, its fields keep history across drafts; spex 89), B-161 (S4, upstream: a Ctrl+X is not undoable), B-158 (S3, fixed shift 20261014-170001: History's "+ N earlier" was inert, older entries unreachable; spex 64), B-159 (S4, fixed shift 20261014-170001: a short window dropped History without a word; spex 44), B-142 (S3, fixed shift 20261014-124001: at 800×500 the editor's label band ran under the hint and Cancel/Save, so a press on a label's lower edge pressed Cancel and lost the typed title; spex 83), B-143 (S3, fixed shift 20261014-124001: after a label picked by mouse nothing had the keyboard; spex 58), B-138 (S3, fixed shift 20261014-114001: Enter on a label already chosen left it in the field, so the next label merged into it, "Workwork"; dialog too; spex 27, 58), B-139 (S3, fixed shift 20261014-114001: Esc with labels showing under Tags cancelled the whole edit, or closed the dialog; now it closes only the band (U-003); the root leaves the editor's Esc to the pane; spex 27, 58), B-125 (S4, fixed shift 20261014-082001: a press on empty editor space left no field typing; spex 77), B-123 (S2, fixing: shift 20261014-185001 built Q-031's guard, a row/card click with unsaved editor text or a half-typed subtask is refused with "Unable to switch TODO: editing in progress", spex 93/45; Q-033's pane-follows-cursor built shift 20261014-200001, spex 94; Q-027 still to do), B-168 (S3, fixed shift 20261014-193001: the refused click left the field without the keyboard; now every held open hands it back to the title, description, Tags or subtask field it blurred; spex 93, 45), B-102 (S4, fixed shift 20261014-024001 with B-075 piece 2: the reader dropped an indented line's leading spaces, spex 69; the reader now also draws description links, spex 69), B-075 piece 4 (feature, shift 20261014-040001: the description box's foot names the TODOs that link here, each pressable, "+ N more" past the width; hidden in a one-line box; spex 70), B-095 (S3, fixed shift 20261014-005001: Created/Modified/History showed the UTC day; unit `clock_test.exs`), B-096 (S3, upstream: the date pickers' "today" is UTC; Q-024), B-097 (S4, upstream: Clear covers two calendar cells), B-038 (fixed: a long title ran under the × and off the window), B-039 (fixed: Enter now confirms a delete), B-040 (fixed: × on "no longer here"), B-041 (S3, upstream memelex: external deletes never announced), B-042 (S4, fixed shift 20261014-103001: the TODO menu greys the rows that would do nothing; spex 82), B-030 (fixed, S2: the second `e` gave the title no keyboard), B-028 (Q-007: Priority not keyboard-settable on an existing TODO), B-031 (fixed, S2: blank-title save threw the draft away, and the store never published its refusal), B-032 (fixed: Tab/Shift+Tab ring title ⇄ description), B-033 (fixed: "+ N more lines" marker in the viewer), B-034 (fixed: an unbroken long word ran off the window), B-035 (fixed, shift 20261013-130001: Subtasks/History dropped in a short window instead of overlapping; spex 44), B-036 (S4, upstream: no word-wise Ctrl+arrows/Ctrl+Backspace)
Shift 20261019-072001 (fresh-eyes walk of the core loop at 1680, mouse
first): New TODO by the button with tags `Home`, `home`, `a,b`, `#urgent`
(all kept as typed: Q-004), Ctrl+Enter; `/` `tag:` lists all four;
a mouse pick of `tag:home` leaves one row; the row pressed opens it; Edit,
the `home` chip's ×, Save: History "Tags: -home", the list says `No TODOs
match "tag:home "` and the status line "no longer visible" (clean). The
editor names its title ("Editing") and Tags but not the description: an
empty TODO's Edit shows a large unnamed box (**B-456**, S4, spex 327).
Noted, not filed: typing `tag:` letter by letter moves the cursor off
"Water the plants" at `ta` (it hides Water) onto the first match, and it
stays there once `tag:` shows every row again, and after Esc clears the
search (B-123's rule, closed pane): **Q-077**. After the fix: the label
fits at 800×500; a press on it mid-edit keeps the description typing
(B-125's panel; "abcd" stored whole). Due date (soonest), a checkbox
ticked: the row drops to the done group, and a person's double-click
(200 ms) on the checkbox the next row slid under ticks nothing more
(B-232's guard holds). No log errors. Then the TODO menu with a TODO
open: Open/Edit/Complete/Delete greyed and a press on Edit TODO did
nothing, after a resize 800×500 → 1680 (**B-457**, S3: the IconMenu is
re-initialised from the rows as first built; spex 328).
Shift 20261018-105001 (qa, B-400's family: the viewer's mid-edit states
when another client deletes the open TODO): a half-typed "+ add a
subtask…" kept `focus: :subtask` and `pane_unsaved?` for a field parked
on the missing page, so `n` typed into it and every row press was
refused as "editing in progress" (**B-401**, S3, fixed: the pane lets
go of the parked fields' text, focus and an open list's capture, and the
status line names the subtask not added; spex 290). The open Status
list's capture ate the next press the same way (same fix). Driven by
hand after the fix: a "make subtask of…" query (`Pay`) lets go too
(focus `:list`, `j` moves the cursor, nothing moved). An open Due date
picker still eats one press (**B-402**, S4, upstream, patch in `qa/patches/`: contrib's DatePicker
has no close put). Untried: "+ blocked by…" (same code path as "make
subtask of…"), and the board/calendar when their TODO vanishes.
Shift 20261018-020001 (qa, pass 2, History with a deleted parent):
B-378's cousin. A move away from a parent another client deleted logged
`Parent: <bare uuid> → …`, cut inside the uuid under ~1300 px (**B-379**,
S4, fixed: the writer names a deleted parent by title, and the pane
shortens a bare inner uuid in lines already written; unit + spex 263).
Then "Just this one" on a TODO whose own parent was deleted linked its
subtasks to the deleted TODO (**B-380**, S4, fixed in the store; unit).
A parent missing outright is unreachable: Memelex drops a link to an
unknown uuid. Still untried here: "+ blocked by…" with a 300-char
blocker title.
Shift 20261017-231001 (qa, pass 3, emoji/RTL `[[` leftovers): by hand
in the editor's description: `[[☕ bu` lists "☕ Buy coffee beans" (made
in the dialog by keys), Enter links it and ` after` lands after the link,
stored exact; `[[☕☕☕` says `No TODO matches "☕☕☕"` (emoji are never
words to `Similar`, so a title of emoji alone can't be linked or picked:
seen, not filed); `[[wat [[cob` follows the last `[[`, Enter links
cobalt and leaves `[[wat ` as typed. RTL was done (shift
20261016-070001). Read, not filed: after a skin-tone emoji typed
mid-line, the field's columns drift (B-267's upstream caret fault), so a
`[[` there would eat a character after the caret; the contrib patch in
B-267 fixes both. C-05's `[[` leftovers are done.
Shift 20261017-192001 (qa, pass 2): B-360's cousins first: every
`FieldText.put/3` caller (the dialog's draft refill after a Create with
a selection in Title, Description or Tags; the search bar's sync via
Filter → All with a selection) is safe on `:77`: put is followed by a
caret move that drops the selection before any full render; only
`clear_field/2`'s `{:update_settings, %{}}` drew it (B-360). Then by
hand, clean: editor Save/Esc with a selection, multi-line paste into the
editor title (flattened), Due 10-31 and Planned 11-01 (persist through
`qa restart`), "make subtask of" its own child (excluded, by design),
a 300-char subtask (truncated cleanly in list, pane, editor), the
complete confirm swallowing `x j n`, a double-click on Complete (one
Done), Delete + Enter (cursor to the next row), ticking the edited
TODO's checkbox mid-edit (draft kept, Save keeps Done), Esc on a lit
label then Ctrl+S (saves the visible text). Found and fixed **B-361**
(S4: a rename from a long title never showed the new one in History;
spex 248). Seen, not filed: Planned may be later than Due, no warning.
Still untried: "+ blocked by…" with a 300-char blocker title, History
"Moved under"/"Parent:" lines with two long names.
Shift 20261016-022001 (qa, pass 2): the pane's Subtasks rows by status.
An In progress or Blocked child was drawn exactly like an untriaged one
(**B-260**, S4, fixed: the box edge wears the status colour, blue/amber,
as the list's accent bar does; spex 165). A press on the edged box still
marks it Done. At 309 TODOs a row clicked after a wheel scroll opened the
right TODO and the pane drew it whole. Still not tried: a long
description with several links at 300 TODOs (link resolution is a linear
`Enum.find` per link: fine at 300 in theory, unmeasured).
Shift 20261016-025001 (qa, pass 2): that leftover. At 309 TODOs, five
links typed with the `[[` picker (exact title first) into "Old idea",
wrapping over two lines; after scrolls, each press opened the right TODO
and scrolled the list to it (row 001 from the bottom, and back through
"Linked from"); no lag seen, no log errors. Deleting a link target left
its link drawn live, and a press said "That link is to a memex note"
(**B-261**, S3, fixed: the store publishes `gone_links`; spex 166). Asked
**Q-047** (should the delete confirm mention backlinks?). Seen, not
filed: a link to a done or cancelled TODO looks like any other (no status
cue); the picker's rows after an exact match are alphabetical, so
`[[Bulk row 15` may list 001-004 before 151 (check what it lists).
Shift 20261015-001001 (qa): Q-028 built (B-072): every ISO-day tag is an editor chip, the Due day's included; × + Save drops the tag, Due stays; a day typed into the editor's Tags field is now kept (it vanished on Save). B-178: spex 58's chip and band presses missed (the field's click point is its corner); geometry fixed, but its old remove-then-pick-back steps still can't fail. Not tried: a Planned day's chip, a day typed in the editor then Due set to it (two chips? one?), the History line by eye.
Shift 20261014-185001 (feature): B-123's guard; probed by hand: the subtask field refusal, View → Kanban mid-edit then a card click (refused, cursor and storage unchanged). Code review found a press on the edited TODO's own row closed the editor and dropped the draft; now a no-op while unsaved (spex 93). Not tried: the calendar entry route, links, "↳ parent" while dirty.
Shift 20261014-193001 (qa): B-168 fixed; by hand all four fields (title, description, Tags, subtask) keep typing after a refused row press, and Ctrl+S / Enter act. Still not tried: the calendar route, a description link or "↳ parent" press while dirty (same store guard, so the refocus should follow), a refused **board card** press after B-168.
Shift 20261015-145001 (qa, pass-2 leftovers): a **description link**
pressed with a half-typed subtask was refused and the field kept its text
and keyboard, but the list highlight jumped to the link's target, so the
highlight and the pane named different TODOs (**B-219**, S3, fixed: the
pane's one open clause, shared by links, Subtasks rows, "Linked from" and
"↳ parent", now asks `switch_refused?/1` first). Its sibling in the New
TODO dialog: a similar-title press, refused the same way, cleared the
user's search, moved the highlight and said "Opened …" (**B-221**, S3,
fixed). Spex 127 (three scenarios). Every `open_details/1` caller is now
guarded. Found **B-220** (S3, upstream: a press in the lower half of the
12 px subtask field puts the caret at column 0; contrib's row maths, patch
in the entry, on B-118's list). Checked fine: a Planned day's chip shows
in the editor; a day typed into Tags, then Due set to it, is one tag;
clearing Due drops it (Q-010), but not when Planned is on the same day;
the Planned chip's × + Save drops the tag and keeps Planned (Q-028).
Still not tried: a refused **board card** press (peripheral), the
calendar route by hand.
Shift 20261014-183001: Q-034 built (B-166): History lines read "2026-10-14 18:43  Status: …" in the Settings zone. Mouse: a double-click on a word in the editor's title selects nothing (B-118, now Q-035 for the next contrib bump).
Done so far: open by click; `e` + type + Ctrl+S, twice, and after Esc; Edit, Save and Cancel buttons by mouse (Cancel discards, reopen shows the stored text); Ctrl+A + type replaces the title; blank-title save (B-031); click into the description, End, type, Enter for new lines; Tab and Shift+Tab, click-then-Shift+Tab, Tab then Esc, Tab in a second edit session (B-032); a 23-line description and a 300-char unbroken word in the viewer (B-033, B-034); the viewer at 800×500 (B-035); open by `j`×3 + Enter; Home, End, Shift+Left ×3 + type replaces the selection, Unicode (é ☕ Hebrew; glyphs are B-027) in the title; Ctrl+Left/Right and Ctrl+Backspace (B-036). Shift 20261013-123001: a 300-char title (B-038), keyboard delete (B-039), the open TODO deleted elsewhere (B-040, B-041), open by the TODO menu (B-042). Still open: tags in the details editor (there is no tag editing there: Q-003); pass-2 angles (restart persistence of an edit, mouse-only, 300 TODOs).
- [x] Open by click, Enter and the menu; close with × and Esc. (Menu: works
      with a cursor; with none its rows are silently dead, B-042.) Cursor vs
      open TODO: after a keyboard delete the cursor moves to the next row and
      the pane closes (shift 20261013-123001).
- [x] A 300-char title: list row ellipsised; details heading ran off, B-038,
      fixed (spex 41). In the editor it's B-021 (upstream).
- [x] Delete from the keyboard: `x` then Enter couldn't confirm, B-039,
      fixed (spex 42).
- [ ] Editor: Save button, Ctrl+S, Cancel, Esc. Blank-title save (is the
      edit discarded?) → yes, B-031, fixed. Unicode and long text.
      → pass 2, shift 20261014-170001 (persistence): Ctrl+A over the
      title, `Café — naïve “quotes” <b>&amp; \back`, Tab, a two-line
      description with an indented second line and ☕, Ctrl+S, `qa
      restart`: title, description (indent kept) and three history lines
      (Created, Renamed from…, Description edited) all survive; the pane
      draws them right (☕ is B-027's tofu). Shift 20261014-172001: the
      whole edit mouse-led (row click, Edit, click at the title's end,
      type `— résumé ☕ "q" <a&b> \x`, click in the description, type,
      Save): stored and drawn right, three history lines; a click below the
      description's text puts the caret at its start (B-070, upstream).
      Ctrl+Z did nothing anywhere (B-160, fixed, spex 89); Ctrl+Z after
      Ctrl+X can't restore (B-161, upstream); a paste is undoable. Esc
      discards the edit by design (the hint says so; Q-031 covers parking).
      The search bar got Ctrl+Z too; the dialog's was reverted (a fresh dialog's Ctrl+Z brought back the last draft: upstream). Ctrl+Z in the subtask field and "↳ make subtask of…": did nothing (B-228, S4, fixed shift 20261015-163001, spex 133).
- [x] Is typing straight after `e` received (focus race)? Yes: `e` and
      ` race` in one burst, then Ctrl+S, stored "Old idea race" (pass 2,
      shift 20261014-114001).
- [x] A long description in the viewer (silently clipped?) → B-033, and
      a long word → B-034, both fixed (spex 40). History truncation: a
      line was cut at 60 characters with no "…" → B-084, fixed shift
      20261013-220001 (spex 64). History is written since B-048 (same shift).
      → shift 20261014-170001: "+ N earlier" was inert text, so entries
      past the four newest could never be seen (B-158, S3, fixed: it and
      "N newer" page, an edit while paged back returns to the newest page,
      opening another TODO resets; spex 64). Exactly four entries: no
      pager. In a 1000×700 window History was dropped without a word
      (B-159, S4, fixed: "history hidden: window too short"; spex 44).
      Still open: no keyboard route to either pager; stamps show the day
      only, so a day's edits can't be told apart (Q-034).
- [x] The open TODO deleted elsewhere: "no longer here" shows, Esc closes it,
      the × was missing (B-040, fixed, spex 43). A delete by another memex
      client never reaches the UI until some save (B-041, upstream).
- [ ] **Tags (U-004), in the details editor:** the same list as C-04's
      tags, plus: does the list row, the details viewer and storage show
      the same tags after an edit, and after `qa restart`? Waits on B-068
      (feature). Steps 1-2 done in 20261013-174001: the store side
      (`update_todo(uuid, %{tags: …})`, `Core.Tags`) survives a restart and
      keeps `#TODO` and date tags. Found B-072 (dialog accepts `todo` and
      ISO days as labels, Q-020). Shift 20261013-183001: the editor UI
      landed (B-068 steps 3-4, spex 58): typed + Enter, × chips, band pick
      by keyboard and mouse, half-typed kept on Save, Cancel discards; list,
      storage and `qa restart` agree. Pass 2 (shift 20261014-114001):
      a repeat merged into the next label (B-138, fixed); case variants
      are separate chips (Q-004, by design); Esc with the band open
      cancelled the edit (B-139, fixed: closes only the band). Still to
      explore: a short window (the description gives up 160px), wheel
      (B-074). Long labels in the editor's chip row are fine (shift
      20261014-121001: a 50-character word and a spaced label shorten
      with "…", seven chips wrap to a second row, the band moves down;
      shot 20261014-123241-long-labels-editor.png). Typing
      after the band's Esc now reopens it, as in the dialog (B-140, shift
      20261014-121001, spex 58). Shift 20261014-124001: at 800×500 the
      band ran under the hint and Cancel/Save (B-142, fixed: the band is
      drawn on top, spex 83); after a mouse pick nothing had the keyboard
      (B-143, fixed, spex 58; the dialog's twin B-144, fixed, spex 27).
      Shift 20261014-131001: after the band's Esc, Down (both hosts) and
      a click in the focused field (editor) didn't bring it back (B-145,
      fixed, spex 58, 27); back in a field still holding text, by click or
      Tab, the band offered every label, not the matches (B-146, fixed,
      spex 58). Still to explore: the band's wheel (B-074, blocked); a
      press on the band's empty space closes it (the field blurs: by
      design?); Up with the band hidden (does nothing; fine?).
      Shift 20261015-070001 (feature, B-075 piece 3): the description's
      `[[` link picker, under the Tags field (spex 107). Checked by hand:
      `[[cob` + Enter on line 2 of a description (link, no stray newline,
      `!` after it); a press on the box's heading keeps the description
      typing. Still to explore as QA: hostile `[[` input (`[[` inside an
      existing link's text, a title with `]` or `(`, two `[[` on one
      line, a 300-char query), the picker open while the window is
      resized, Tab out with the box up, and Ctrl+Z after a pick.
      Shift 20261015-163001: a title with `[` `]` `(` `)` ("Zap [bracket]
      (paren)") is picked as `[Zap (bracket) (paren)](memex://…)`, drawn
      with its real title, and its click opens it; two `[[` picks on one
      line both store, text after the second kept. Still open: `[[`
      inside an existing link's text, a 300-char query, resize, Tab out.
      Shift 20261015-082001 (QA): `[[` inside an existing link's text
      opened the picker and a pick nested a link, breaking the old one
      (B-199, fixed, spex 107); Tab or a click out of the description
      left the box up over the tag band, its rows still linking (B-200,
      fixed, spex 107); a press on blank editor space after Tags leaves
      Ctrl+S deaf (B-201, open). Checked fine: a title with `[` `]` `(`
      `)` (listed and picked; the link turns `[]` into `()`), Enter in
      Tags with the box up adds the tag, not the link. Still to explore:
      two `[[` on one line, a 300-char query, the box during a resize,
      Ctrl+Z after a pick (known), the box's 2-px row gaps (nothing under
      them but blank pane; harmless now).
      Feature, shift 20261016-003001 (B-075 leftover): Down/Up light a
      row (stopping at the ends) and Enter picks it; the caret is put back
      at the query (spex 156). Checked by hand: Shift+Up with the box up
      leaves the lit row and Enter still picks it; Down after Esc leaves
      the box shut (unlike the tag band, B-145: by design, since in a
      multi-line description Down after Esc is a real caret move). Still
      to explore as QA: arrow repeat held down, the lit row after a resize
      shrinks the box.
      Shift 20261016-053001 (QA, pass 2 hostile input): a 44-character
      `[[` query with no match ran "No TODO matches …" 80 px out of
      the box (B-266, fixed, spex 170: the query is shortened inside its
      quotes). Checked fine: `]]` after a query closes the box, `[[cob)`
      says no match, a pasted `[[cobalt` opens it and Enter links it;
      stored text exact, one link. Still to explore: arrow repeat held
      down, the lit row after a resize shrinks the box, emoji/RTL queries.
      Shift 20261017-224002: Down held (12 repeats) over a two-row box
      ("[[pla") stops on the last row and Enter links it; read: draw and
      Enter both clamp the lit row to the rows shown (`min/2`, l.1630 and
      l.3127), so a resize that shrinks the box can't lose it. ("[[the"
      lists nothing: "the" is a stopword, by design.) Still: emoji/RTL.

- [x] Pass 2, mouse-only at 800×500 with long values (shift
      20261018-010001): Edit, a 164-character title (one unbroken word)
      and a 44-character label typed and saved; the title scrolls inside
      its field, the chip is cut with its × intact, the store has both,
      no errors. A second label that didn't fit was dropped from the
      viewer's tag row and from rows with no sign (**B-377**, S4, fixed;
      unit + spex 261). A press on the viewer's description does nothing
      and leaves the keyboard on the list, so typing runs shortcuts
      (space ticked the TODO Done): **Q-069**. Not yet: 1000×1000 with
      the same values; long values in History and the date tiles.
- [x] Pass 2, long values in History (shift 20261018-013001, by code
      while `:77` ran quarter upper-a, then spex): a move between parents
      writes `Parent: "Old" (uuid) → "New" (uuid)`, and under ~1300 px
      the edge cut inside the old parent's uuid, so the new parent was
      cut or never named (**B-378**, S3, fixed; spex 262 red then
      green; by hand at 1000×800 both parents are named). Read clean: "Blocked
      by: ±" lines (one trailing uuid, B-364), renames (B-361), the
      "+ blocked by…" candidates and the foot's name lines (all shortened
      to their room); the date tiles hold only short stamps ("week of"
      moves up when narrow). Still: a 1000×1000 pass by hand with the
      164-character title and long labels; a parent that was deleted
      (its line names the bare uuid).
- [x] Pass 2, "+ blocked by…" with a 300-char blocker (shift
      20261018-023001, by hand at 1000×1000, 800×500, 800×1000): typed
      in the New TODO dialog and created by mouse (stored whole, 300);
      picked in Water's field by click. The candidate row, the foot's
      "Blocked by" name with its ×, the History line (`Blocked by: +
      "Blocker word…"…`) and the status line all fit. The foot capped a
      **lone** name at a third of the line ("Blocks Water the plan…" at
      800 px; **B-381**, S4, fixed, spex 264). Seen, not filed: a match
      deep in a long title ("word40") is listed but the cut row doesn't
      show why it matched; below ~950 px the menubar icons sit past the
      window edge (Q-009's answer: by design). Still: the 1000×1000 pass
      with the 164-character title and long labels in the editor.
- [x] Pass 2, 1000×1000 with long values (shift 20261018-030001, by
      mouse): the editor's title field scrolls a 164-letter word (text
      right up to its inner edge, as at 800), a 44-char label's chip is cut
      with its × intact, Save stores both (164, the label); the viewer's
      heading, tag chip, list row ("Supercali…", "longlabellon…") and the
      foot's "Blocked by" name fit. History's rename line read `to
      "Superca……`, its quote gone (**B-383**, S3, fixed: a line that fits
      is no longer shortened again; spex 266). The "word40" lead filed and
      fixed: a picker row shows the word it matched ("…Zanzibar spice
      order"; **B-382**, S4; spex 265). C-05 pass 2 is done. Left: the New
      TODO dialog's picker rows (same class as B-382, wider box); **B-384**
      (S4, open): B-383's quirk in every other shortened label, so a title
      exactly as wide as its row loses its last letter. Shift
      20261018-033001 fixed B-384 in the core shorteners (list rows and
      cards, the pane's heading, picker rows and links, the dialog's
      picker rows; spex 267); ten peripheral callers left (B-384 entry).

Shift 20261018-040001 (qa, B-384's core leftovers): a subtask title
exactly as wide as the Subtasks row's 232 px strip, and a parent title
exactly as wide as the "↳ parent" line's half, each lost its last letter
(B-384 follow-up, fixed, spex 269). So did a search query exactly as
wide as the empty state's `No TODOs match "…"` (C-07's area; spex 270).

Shift 20261018-050001 (qa, pass 2 leftovers, 1000×800 by mouse and real
keys): B-384 in the delete and complete confirms (a 52-glyph title that
fit drew 51 + "…"; fixed, spex 271). "+ blocked by…" with a 300-character
blocker: `zebra` lists "…Zebra end", Enter links it (stored whole,
"waiting on 1", the foot's "Blocked by" name cut cleanly, Default moves
the row, the status line quotes it); "↳ make subtask of…" with the same
TODO, then a move to a second 300-character parent. All right except
History: each link line ended in a lone "…" after its quote, `"Plan the
cobalt expedition…"…` (**B-386**, S4, fixed: an unreadable uuid is
dropped; spex 272). Both of shift 20261017-192001's untried items are now
done. Still untried in C-05: the editor keyboard-only with every shortcut
letter typed into title and description at 1000×800.
Shift 20261018-053001 (that angle, 1000×800, real keys only: `j`, Enter,
`e`): `n e x c / ? j k < > [ ] h l q` and spaces typed into the title, Tab,
the same into the description, Ctrl+S: every letter landed in its field
and was stored exactly; nothing ran a list shortcut; no log errors. After
the save the viewer keeps `focus: :details`, `j` steps to the next TODO,
Esc closes the pane to `focus: :list`. Tab ring title → description →
Tags (typing lands in Tags). Tab into the description puts the caret at
its **start** (known, B-110's notes; browsers' textareas do the same).
Esc from Tags with `zz` typed (no label band) cancels the whole edit,
title draft included: the editor's documented "esc cancels" (only a
showing band takes the first Esc, B-139), so not filed. Enter in the
title does nothing (no save, no newline), while the dialog's Enter
creates: **Q-070** (consistency, low). Also B-384's status-bar callers
fixed (spex 273) and its tag chip (spex 274). **C-05 pass 2 is done.**
Shift 20261018-063001 (another client mid-gesture, B-388's shape): the
`[[` picker's lit row was a number looked up in the live store, in the
editor and the dialog, so after another client's write Enter (or, in the
editor, a press) linked a TODO other than the one drawn (**B-390**, S3;
spex 278, 279). Still to look at: the dialog's "↳ subtask of" column,
where a press reads `parent_choices/1` from the live store by row number
and the snapshot doesn't redraw it while a parent query is typed.
Shift 20261018-070001: it was stale: after another client renamed a TODO
to "Pla", the column kept Water, Plan while a press on row 0 made the
draft a subtask of Pla (**B-391**, S3, fixed; spex 280: a snapshot with a
parent query typed now redraws the dialog, the field kept). The details
pane's own "make subtask of…" and "+ blocked by…" pickers are drawn only
in the viewer, which redraws on every snapshot: not affected. This shape
(a row picked by number from live data) is now closed in the dialog and
the editor.

### C-06 · Metadata: status, priority, dates (§12, §15)
Status: explored twice (pass 2 shift 20261014-142001; pass 3 openers 20261017-195001; pass 4 mouse only 20261018-043001) · Shifts: 20261013-092001 (Status/Priority Esc only), 20261013-130001 (pickers' click-through), 20261013-132001 (B-045 guard; Planned picker, month nav, labels), 20261013-135001 (status routes, legacy status, short window), 20261013-142001 (date labels, tiles, day rollover), 20261013-180001 (B-045 guard removed, B-047 fixed), 20261013-202001 (B-050 fixed), 20261013-211001 (Q-013 date cues built as B-080; B-081 found), 20261013-220001 (B-048 history), 20261014-142001 (pass 2: persistence, hostile dates and priorities, time boundaries; B-150, B-151) · Bugs: B-004, B-012 (details lists fixed), B-013 (S4, alignment), B-044 (fixed: subtask draft followed to the next TODO), B-045 (S1, fixed: calendar clicks fell through to subtask rows; the picker's capture alone holds since shift 25), B-046 (fixed: Planned-only date labelled "due"), B-047 (S3, fixed shift 25, spex 57: Clear/change left the old ISO date tag), B-073 (S4, upstream: Clear chip over the sixth week's Fri/Sat), B-048 (S3, fixed shift 20261013-220001 per Q-011: every write, delete included, logs a history line; the timeline is newest first to the second; spex 64), B-049 (S2, fixed: Untriaged / No priority picks dropped), B-050 (S3, fixed 20261013-202001 per Q-012: the column is the status; spex 08), B-051 (S3, fixed: Priority list off the top in short windows), B-052 (S3, fixed: midnight never reached the store; spex 49); Q-013 (due-today cue, no overdue cue in details, "Modified —"; done as B-080, spex 62), B-081 (S3, upstream: a picker reopens on the month last browsed to, even for another TODO), B-134 (S3, fixed shift 20261014-103001: an off-ladder priority (P144 from flamelex, P4, P0) left the pane's Priority blank while the card showed it; spex 81), B-150 (S2, upstream, shift 20261014-142001: the calendar's sixth week takes a click only on its top 10px, so Jan 31 2027 / Aug 30-31 2026 can't be picked; patch + parked spex 85; Q-024), B-151 (S4, fixed shift 20261014-142001: a replaced week plan was logged as a plain day, or not at all)
Pass 4 (shift 20261018-043001, mouse only, at 1000×1000 and 1000×650,
under the Active, This week and Overdue presets; shots
`qa/.runtime/shots/20261018-0447*-s256-*` and `…0448*`, `…0449*`): **no
bugs**. Cancelled on a parent with two open subtasks (no question, as
designed): under Active it becomes a dimmed context row over them, moved
to its first match's place, "8 matching". Done on it asks "It has 2 open
subtasks."; Complete all ticks all three, the pane stays on the now
hidden parent, the status line says "…and 2 subtasks; it is no longer
visible…". A person's double-click (200 ms) on P89 picks once and the
second press is held. Due by calendar: Sat Oct 24 joins This week (tag,
History "Due set to"), Sun Oct 25 leaves it (old tag swapped, "The TODO
you are viewing is no longer visible…"), Clear logs "Due cleared (was
2026-10-25)"; Planned Oct 17 (yesterday) puts it under Overdue, the
Planned tile in the overdue colour. At 1000×650 the Priority list fits
neither way and is pinned over its control; "No priority" over the
control picks. All of it survived `qa restart` (subtasks done too). By
reading: Status ↔ Priority switch with one press; a press that closes a
list or a calendar is swallowed (platform-like); the editor parks the
pickers; the dialog's lists open up and fit down to 500 px tall.
A done subtask opened from its Done parent's pane and set In progress
by its Status list: the parent stays Done and reads "1/2" (as after
"Just this one"; shot `…045108-s256-sub-reopened`), consistent, not filed.
Not tried: the board's columns (peripheral).
Pass 3 (shift 20261017-195001, mouse on the pickers' openers, by reading
then on `:77`): contrib's `DatePicker` toggles on every press of its
button, so a person's double-click (200 ms) on the pane's Due date or
Planned, or the dialog's Due, opens the calendar and shuts it (**B-362**,
S3, upstream: patch `qa/patches/B-362-datepicker-double-click-open.diff`,
spex 249 parked, Q-063). Same patch: Clear lit for any pointer right of and
below the open calendar. Planned later than Due draws nothing: **Q-062**.
Planned double-clicked by hand: the same (shot `…-201044-planned-dclick`).
Clean: the pane's Status control double-clicked stays open; with 49 rows
and Planned's calendar open, the wheel over the list scrolls the list (the
calendar stays), over the calendar it scrolls nothing. Not tried by hand:
the dialog's Due (spex 249 drives it); a key while a calendar is open
(closes it and is re-sent, by design).
Pass 2 (shift 20261014-142001): **persistence**: status (`>` twice),
Due 2027-01-31, Planned set then cleared all survive `qa restart`, with
their tags. **Mouse**: Clear on Due works and logs "Due cleared (was …)";
Due and Planned on one day share one tag and clearing Planned keeps it; an
out-of-month cell is inert (contrib design). **Hostile dates** from
another client (`2026-02-30`, `tomorrow`, `""`, `2026-13-01`, an integer
`20261020`): no crash anywhere (cards, pane, pickers, `due:<7d`,
`date:this_month`, Default sort, calendar); each reads as no date ("—"),
and a pick over one logs "Due set to …". **Hostile priorities** (`"high"`,
`"3"`, `2.5`, `-1`): no crash; non-integers read as none and sort last;
-1 shows "P-1" and ranks first (B-134's rule for off-ladder values).
**Time boundaries**: B-150 (month ends in the sixth week); week plans
label "planned/overdue week of …" correctly, `planned:overdue` finds last
week's plan; replacing one: B-151. **Contrast**: "due today" (accent) on
the cursor row measures ≈2.9:1, muted dates ≈2.8:1, a plain card ≈3.2:1:
the small-text palette as a whole, not a cursor-row defect (not filed).
**Keyboard only**: the details pickers and lists stay mouse-only (Q-007,
deferred by the user).
Still open: the date pickers have no keyboard; a week-plan picker shows
the Sunday as a day ("Oct 11, 2026"); string priorities like `"3"` from
other clients are ignored rather than read.
Not yet: drag between board columns (peripheral), priority from the keyboard (B-028/Q-007); a short-window spex for B-051; the date pickers' Esc is B-014 (upstream, Q-002). Then pass-2 angles (persistence across `qa restart`, keyboard only).
- [x] Every status → every status, through each route (dropdown, `< >`,
      drag, checkbox, space, menu). → shift 20261013-135001: `< >` walk all
      five in the list and with the pane open; Complete/Reopen, checkbox,
      menu "Complete / reopen" agree with the pane. The dropdown could not
      pick Untriaged or No priority: B-049, fixed (spex 08). A legacy
      `meta["status"]` makes the card disagree: B-050 / Q-012. Drag is the
      board's (C-10, later). The TODO menu has no `< >` entries (noted only).
- [x] Reopen after done: is the previous status lost? Toggling a cancelled
      TODO. → yes, B-029 / Q-008 (shift 20261013-111001).
- [ ] Due and Planned pickers in details, including Clear. Do clicks pass
      through the popup to the rows underneath? → **yes**, and the date
      lands on the subtask: B-045 (shift 20261013-130001; guarded
      app-side 20261013-132001, spex 46). The Planned picker and "next
      month" work (spex 47). Clear clears `meta` but leaves the ISO date
      tag, and a changed date leaves the old one: B-047 / Q-010. → shift
      20261013-180001: B-047 fixed (spex 57); the app-side guard is gone
      and spex 46 also drives a day over a subtask checkbox. Still untried:
      Clear on **Due** by mouse (only Planned is in spex 57), the Planned
      week plan (`the_week_beginning_on`) changed from TodoMe, and dates
      across `qa restart`.
- [x] The overdue, today and planned labels ("due" shown for planned
      dates? → **yes**, B-046, fixed: now "planned"); card colours; a
      passed planned date reads "overdue" (PR-DATE-03, kept). → shift
      20261013-142001: due-today looks like any future date and the details
      pane never says overdue (Q-013); Modified fills in after an edit,
      "—" before (Q-013). Midnight never reached the store (B-052, fixed,
      spex 49). A past Planned-only date reads "overdue" (kept); week plans
      label and overdue correctly but read as one day (Q-013).
      → shift 20261013-211001: all four done (B-080, spex 62). Browsing a
      calendar's month leaks to the next TODO's picker (B-081, upstream).
      Still unexplored: the accent "due today" on the highlighted (cursor)
      card is low-contrast; a week plan by hand on `:77`.
- [x] The priority dropdown direction on short windows. → B-051, fixed
      (shift 20261013-135001; unit tests, no spex yet).

### C-07 · Search and query language (§3, §4)
Status: explored three times (pass 2 shift 20261014-112001; pass 3 shifts 20261017-162001 to 20261018-060001) · Shifts: 20261018-060001 (pass 3: B-387, B-388, B-389, Q-071), 20261017-202001 (the `tag:` popup's 8-row cap: B-363), 20261017-181001 (the popup under the same forms: B-358), 20261017-174001 (every value form: B-357 fixed, Q-060), 20261013-150001, 20261013-152001, 20261013-154001, 20261013-161001 (Q-004: `tag:` vs tags as typed), 20261013-190001 (B-058 attempt), 20261013-193001 (B-058 landed), 20261013-202001 (B-062, B-078), 20261014-030001 (B-103 fix; hostile queries), 20261014-110001 (B-079, B-135), 20261014-112001 (pass 2: popup after a space or a pick), 20261015-224001 (Q-032 built: `+ add a filter`, spex 149), 20261015-230001 (B-250), 20261016-060001 (scale: B-133 fixed, the field and store no longer bounce a search at 1009 TODOs; × then typing in the same millisecond can still lose letters, a machine-speed race), 20261016-070001 (pass 2 leftovers: week plans on `planned:overdue`, a pick and the × with the pane and the editor open), 20261016-073001 (pass 2 leftovers: `random:` reshuffles; the bar's Esc, Enter, a pick and a row press with the editor open) · Bugs: B-271 (S2, fixed shift 20261016-073001: Esc in the bar threw the editor's draft away; spex 174), B-272 (S4, fixed shift 20261016-073001: whitespace in the bar redrew a `random:` sample; spex 175), B-273 (S3, fixed shift 20261016-073001: Enter in the bar mid-edit left the keyboard nowhere; spex 174), B-274 (S3, open: a refused row press from the bar mid-edit leaves the keyboard nowhere), B-268 (S3, fixed shift 20261016-070001: `planned:overdue`/`date:overdue` listed this week's plan; unit), B-269 (S2, fixed shift 20261016-070001: with the editor open a press on the search bar sent the typing to the title; spex 172), B-270 (S3, fixed shift 20261016-070001: the × mid-edit left the keyboard nowhere; spex 173), B-133 (S4, fixed shift 20261016-060001, by hand at 1009 TODOs), B-250 (S4, fixed shift 20261015-230001: after a pick a narrow field hid its caret; every app put into the field now scrolls to the caret, `FieldText.put/3`; spex 150), B-214 (S4, fixed shift 20261015-130001: a long `tag:` label ran past the popup's edge; spex 124), B-136 (S3, fixed shift 20261014-112001: every typed space reopened all eight facets over the results; spex 28; the pick half is Q-032), B-137 (S4, fixed shift 20261014-112001: `due:2026-10-19`, a bare ISO day, was silent free text; spex 28), B-079 (S4, fixed shift 20261014-110001: a whole token echoed as the popup's one row; spex 28), B-135 (S4, fixed shift 20261014-110001: a label holding `"` was unsearchable; spex 53), B-103 (S4, fixed shift 20261014-030001: plain search matched a description link's `memex://` markup, not the title the pane shows; spex 69), B-057 (fixed), B-058 (fixed: Esc on the list clears an active search, spex 60), B-059 (fixed), B-060 (fixed), B-061 (triage), B-062 (fixed: `<Nd` = open and due before today+N, overdue in; spex 28), B-063 (fixed), B-064 (fixed), B-066 (fixed: a spaced tag was unsearchable; `tag:"deep work"` and `"phrase"` now work), B-078 (fixed: `date:` ranges match either date, Q-018; spex 28)
Shift 20261013-161001: `tag:` is exact and case-sensitive (agrees with Q-004).
Shift 20261017-162001 (by reading, during the full spex run): the popup
had no row for `oldest:` or `random:`, so "ol"/"ra" offered nothing
(**B-354**, S4, unit test + spex 241). Not filed: `status:"in progress"`
(quoted, as the card reads) is free text; `is:cancelled` isn't a value.
Shift 20261017-181001 (by reading, during spex quarter lower-b): the
popup matched a value only lower case and unquoted, so `status:D`,
`Status:d`, `status:"` and `status:"In p` offered nothing (**B-358**,
S4, unit test + spex 245). Still unexplored here: `-term` and `#tag`
(the language has neither: are they silent free text a user expects to
work? cf. Q-060), and the popup's 8-row cap under a long tag vocabulary.
Shift 20261017-202001 (pass 3, by reading during spex quarter lower-b):
the 8-row cap cut `tag:` too, so with 12 labels the 9th-12th were
unreachable by mouse, nothing said so, and the wheel over the popup
scrolled the list behind it (**B-363**, S3, fixed: the popup scrolls,
"1-8 of 12"; spex 250). Left: `-term`/`#tag` (cf. Q-060).
Shift 20261018-060001 (pass 3, by reading and core probes while spex
quarter upper-b held `:77`, then on `:77`): `-term`, `-tag:home` and
`#home` are literal free text, and free text never searches labels:
**Q-071** (recommend `-` = not, `#x` = `tag:x`). The popup offered a
facet only for a lower-case start (`T`, `St`, `IS` gave nothing; B-358
had fixed values only): **B-387** (S4; unit test + spex 275). A lit
popup row was kept by number when another client's write redrew the
popup (B-131), so a removed label left it past the end and Tab crashed
the bar: **B-388** (S1, fixed: the lit row follows its suggestion; spex
276). The Tags band had the same shape: a label lit with Down was looked
up by number in the live vocabulary, so another client's new label made
Enter add a label never drawn: **B-389** (S3, fixed: the highlight is the
label; spex 277). C-07 pass 3 is done; open: Q-060, Q-061, Q-071.
Shift 20261019-055001 (hostile input, by reading during the full run):
a zero-width space inside a stored word hid the TODO from search
("cobalt" missed "co\u200Bbalt") and a pasted one was kept and drawn as
a box: **B-449** (S4, fixed: paste drops U+200B/U+2060/U+FEFF, free text
ignores every `\p{Cf}`; spex 323). Joiners and direction marks: Q-076.
Still compared raw: the similar-titles band, `[[` picker and tag
suggestions (with Q-045).
Shift 20261014-030001: hostile queries on the fixture, typed in the bar:
`"foo`, `a\b`, `(*[`, `☕ é`, `:` match nothing; `tag:`, `priority:`,
`status:`, `""` keep all 9; `due:<abc` and `tag:"` blank the list (a
half-typed value, like `tag:de`); `fern"`, `"the fern"`, `FERN`, ` fern `
find Water the plants. No log errors. A link's target renamed: searching
the new title finds the linking TODO too.
Shift 20261014-110001: a `#hash` label (`#urgent`) picked from the popup
finds its TODO. A label holding a `"` (`say "hi"`) could not be found at
all, even by its own suggestion (B-135, S4, fixed: spex 53); a label
with an odd number of quotes still breaks the tokenizer (noted there).
A whole token is no longer echoed as the popup's one row (B-079, fixed:
spex 28). A DateTime due (`2026-10-14T23:30:00Z`, another client) reads
as the local Oct 15 on the card, tile, picker, `due:<2d` and
`date:this_week`.
Shift 20261014-112001 (pass 2): a quote typed mid-query works (`water
"the pl` finds Water the plants, also once closed); `status:in` still
blanks mid-word (B-057 notes). Every typed space reopened the full facet
list over the results (B-136, fixed: spex 28); after a *picked* value it
did too, by design, until Q-032's answer: since shift 20261015-224001 a
pick shows the results under one `+ add a filter` row that opens the
facets (spex 149). At 800×500 the row and the facets work; the 110 px
field then shows the query's start, not its caret (B-250, triage).
Untried: a pick with the details pane open. The status bar says "tab
complete" when nothing is offered (S4, noted in B-136).
An exact day (`due:`/`planned:`/`date:2026-10-19`) was free text (B-137,
fixed: spex 28). Still untried in pass 2: legacy week-planned TODOs on
`planned:overdue` vs `is:overdue`; search with the details pane open
beyond B-061.
Done in shift 20261013-154001: `random:` under writes (B-064, fixed);
`planned:`/`date:` today/overdue/<7d/none/this_week/this_month and
`has:planned` all match their definition; `date:` ranges match either
date since B-078 (Q-018; `overdue`/`none` keep due-else-planned), and
`<Nd` is open-only with overdue in since B-062; a 309-TODO free-text search
is quick and right. Not yet (pass 2): a *partial* value (`status:in`)
blanks the list mid-word (B-057 notes); paste into the bar (B-001); exact
dates (`due:2026-10-18`) were silent free text (B-137, fixed); legacy week-planned TODOs
(`the_week_beginning_on`) on `planned:overdue` vs `is:overdue` (code says
they disagree; no fixture). Search + details pane open: tried once (B-061).
Shift 20261015-151001 (pass 2, hostile input): paste into the bar works (Ctrl+V; two lines join with a space). A 392-character pasted query ran the empty list's `No TODOs match "…"` off both sides and pushed the status bar's hint out (**B-222**, S4, fixed: both cut the query with "…" inside its quotes; spex 128); with the pane open a 60-character query did it too. `a\b`, `"water`, `water"`, `<>&`, `priority:abc`, `due:2026-02-30`, `due:<-3d`, `tag:#`, `-water`, `:`, `::` all match loosely or nothing, no log errors; `status:open status:done` is empty (tokens AND, as documented). Esc in the bar keeps the search (hint "enter/esc back to list"); a second Esc clears it (the empty state's hint).
Shift 20261015-160001 (code fuzz, no app: the full spex run held `:77`): `QueryLang.parse/1`, `suggest/1` and `apply/4` on 40 hostile queries loaded from `_build/test` beams. No crash: huge numbers (`priority:9999…`, `top:9999…`, `due:<99999999999d`, a date in year 273 million) match nothing or everything harmlessly; Arabic-Indic and full-width digits (`top:３`, `priority:٣`) are free text; `tag:"unclosed` takes the rest as the tag; RLM and NBSP are handled. The font's missing-glyph width is the notdef's 600 units, the same advance as every other glyph, so tofu (Hebrew, CJK, emoji) is measured correctly by every `FontMetrics.shorten` site.
Shift 20261016-070001 (qa, pass 2 leftovers, on `:77`): a legacy week
plan for this week (`the_week_beginning_on` 2026-10-11, written through
memelex) was listed by `planned:overdue` and `date:overdue` while its card
and `is:overdue` call it on time (**B-268**, S3, fixed in `QueryLang`:
`overdue` asks `Dates`' card rule; unit). A popup pick with the pane open
(`status:blocked` over an in-progress TODO) keeps the pane, lights no row
(Q-027), Enter then `j` opens the one match, the × keeps the open TODO in
view: clean. With the **editor** open, a press on the search bar drew it
focused but the typing went into the title (**B-269**, S2, fixed: the
pane's `:open_held` hand-back now needs `focus: :details`; spex 172), and
the × then left the keyboard nowhere (**B-270**, S3, fixed: the × gives
it back to the editor; spex 173). Shortcut letters typed back in the
title after a search stay there. Still untried: `random:` reshuffles; a
pick while the editor is open (the popup's rows over the list).
Shift 20261016-073001 (qa, pass 2 leftovers, on `:77`): `random:3`
held through a completion, a title edit, a New TODO under it (kept out,
"hidden by the search") and a sort change; but a space typed and deleted
in the bar drew a new sample each time (**B-272**, S4, fixed: reseed on
token change; spex 175). A popup pick with the **editor** open puts the
pick in the bar, keeps the editor, and further typing goes to the bar:
clean. Leaving the bar mid-edit: Esc shut the editor and threw its draft
away (**B-271**, S2, fixed: spex 174); Enter (nothing lit) left the keys
nowhere (**B-273**, S3, fixed: spex 174); a press on another row is
refused but leaves the keys nowhere (**B-274**, S3, fixed shift
20261016-103001: the bar re-takes the keys after a refused or empty press
that blurred it mid-edit; spex 176). From the bar, a press back into the
description typed there but a refused row press then lost the keys
(**B-276**, S3, fixed: an editor field's press claims `:details`; spex
177). C-07's pass-2 leftovers are now all tried.
- [x] Every facet and value form in §4, including malformed ones (are they
      treated as free text silently?). Seen in passing (shift
      20261013-095001): `priority:high` matches 0 with no hint that `high`
      is not a priority value. Check what the bar says for bad values.
      (Shift 20261013-150001: still "No TODOs match \"priority:high\""
      and nothing more; no hint. Worth a Q if it bites.)
      → shift 20261017-174001: every value form probed through
      `QueryLang.parse/1`. **B-357** (S3, fixed): `status:"In progress"`,
      what the cards print, and any quoted value but `tag:`'s were free
      text; spex 244. The silent near misses (`priority:high`,
      `is:cancelled`, `due:tomorrow`, `has:tags`, `top:0`…) are **Q-060**.
- [x] Clicking outside the bar: is focus stuck on `:search`? Does the popup
      linger? (Both, B-015; fixed in shift 20261013-095001.)
- [x] Fast typing, and editing in the middle of a query: echo and cursor
      jumps? (Mid-query edits scattered: B-059, fixed. Fast typing fine.)
- [x] The suggestion popup, clicking a facet then typing (B-057, fixed);
      [ ] `random:` reshuffles.
- [x] Does the empty-state hint's "esc clears" claim hold? (No: B-058, Q-016. Fixed shift 20261013-193001, spex 60. Clearing keeps the cursor's TODO in view, like the ×.)
- [x] The popup from the keyboard: Down/Up highlight, Tab completes the
      highlighted (or first) row, Enter on a highlight completes and keeps
      the bar (B-060, fixed in shift 20261013-152001, spex 28).

### C-08 · Filter, sort and view dropdowns (§5)
Status: explored three times (B-421 follow-up: shift 20261018-191001; B-420 follow-up: shift 20261018-183001; B-419 follow-up: shift 20261018-180001; B-417/B-418 follow-up: shift 20261018-173001; pass 3: shift 20261017-205001; pass 2: shifts 20261014-142001, 20261014-144001, 20261014-160001, 20261016-113001, 20261016-121001) · Shifts: 20261013-085001, 20261013-092001, 20261013-154001, 20261013-161001 (every preset), 20261013-202001 (Next 30 days, This week, This month after B-062/B-078), 20261013-231001 (every sort's ties, short window, keyboard in an open list), 20261014-231001 (the new Due date sort: label fit, date edits while sorted, 300 rows, board, 800×500), 20261015-010001 (B-175: pane writes at 309 rows) · Bugs: B-421 (S4, fixed shift 20261018-191001: a press in the search box with a list open focused it but left the caret where the field kept it; spex 304), B-420 (S4, fixed shift 20261018-183001: a press on a menubar icon with a list open only shut it, the menu took a second press; spex 303), B-419 (S3, fixed shift 20261018-180001: a press in the search box with a list open shut it but the box took no typing; spex 302), B-417 (S4, fixed shift 20261018-173001: a second press on an open list's own box left it open; spex 301), B-418 (S4, fixed shift 20261018-173001: the clear × pressed with a list open left it open; spex 301), B-365 (S4, fixed shift 20261017-205001: This month left out a week plan whose week began the month before; unit test), B-366 (S4, fixed: spex 98's box check could not fail), B-367 (S4, fixed: spex 09's), Q-064 (open: This week/This month list done TODOs), Q-065 (open: re-picking Random 20 keeps the sample), B-279 (S3, open on Q-049, shift 20261016-121001: on the board a search or Filter preset changes nothing while the bar, the box and the status bar say it applies), B-280 (S4, fixed shift 20261016-121001: the bar's hint said "back to list" on the board and calendar; spex 180), B-277 (S4, fixed shift 20261016-113001: Title A-Z put "item 10" before "Item 2" and "ß" after Z; unit test), B-278 (S3, fixed shift 20261016-113001: the wheel over an open toolbar list or menu scrolled the rows behind; spex 178), B-174 (S3, fixed: Q-030's Due date sort; spex 98), B-175 (S4, fixed shift 20261015-010001 (Q-037): a pane write follows the open row, or says it left the filter; spex 100), B-179 (S4, open: B-175's line replaces "Completed X and N" under Active), B-176 (S4, open on Q-038, peripheral: the board ignores the Sort box), B-155 (S3, fixed shift 20261014-160001: a double-clicked option also clicked what the list covered; spex 87), B-010 (fixed), B-012 (fixed: toolbar, details, dialog lists and menubar close on Esc and nothing else; date pickers are B-014, upstream), B-064 (fixed), B-065 (fixed), B-078 (fixed: This week left out a TODO planned this week), B-086 (S3, fixed: in a 500px window the Filter list ran past the status bar and the window edge; spex 65), B-100 (S3, fixed: a list opened and closed while editing took the editor's keyboard), B-101 (S4: "Priority (high first)" ran under the Sort box's ▾; spex 03), B-103 (S3, fixed shift 20261014-033001: the box read "All" after a preset and "Top priority" over a search; spex 03), B-104 (S3, fixed shift 20261014-033001: Q-019's ruling had never been applied; spex 03), B-152 (S3, fixed: a list or menu closing sent the keyboard to the title, not the description; spex 68), B-153 (S2, fixed: a View switch mid-edit threw the draft away; spex 68); Q-019 (answered, applied as B-104)
Shift 20261018-173001 (qa, B-417, B-418): a second press on an open Filter or
Sort list's own box now shuts it; a press on the other box while one is
open now goes through the close-then-open switch, so the root hears the
first list shut (spex 301). A press on New TODO with Sort open: the
dialog opens, the list is gone, typing and Cancel work (by hand). A press
on the clear × with Sort open cleared the search and left the list open:
**B-418** (S4, fixed; spex 301 s3). Unexplored: a press in the search box
with a list open (its hit-tested clause sits above the captured one too).
Shift 20261018-180001 (qa, B-419): that press shut the list but the box
took no typing (a captured press never reaches the field's
`request_input`), so letters went to the list as shortcuts: **B-419**
(S3, fixed; spex 302). Unexplored: the caret under such a press (goes to
the field's old spot), a menubar icon pressed with a list open (two
presses to open its menu, by reading).
Shift 20261018-183001 (qa, B-420): confirmed (Sort open, the TODO icon
pressed: the list shut, no menu). Fixed: the press is re-sent to the
viewport after the release, so Filter or Sort to the TODO or View menu
is one press (spex 303, which also guards the reverse). Unexplored: the
caret under B-419's press (the same re-send would place it).
Shift 20261018-191001 (qa, B-421): B-419's leftover confirmed (water, Sort
open, a press ahead of the "w", `z`: "waterz"). Fixed by re-sending the
press after the release, as B-420 does, so the field places the caret
(spex 304; by hand mid-text with Filter open: "zw-ater"). Re-checked: a
press on New TODO with Sort open opens the dialog in one press, list
shut, title takes "abc", Esc leaves nothing saved. Every bar control
pressed over an open list is now covered.

Shift 20261018-170001 (qa, focus angle, B-415's leftover): Filter and
Sort lists opened from the search box and dismissed (Esc, a press outside)
now hand the box its keyboard back (spex 300). Found **B-417** (S4: a
second press on an open list's own box leaves it open). A letter typed
with a list open is lost (Q-073). Unexplored here: Filter's own-box press,
the View list from the box by hand.

Shift 20261017-205001 (qa, pass 3: time boundaries and spex honesty,
by core probes in a build copy while `:77` ran spex quarter upper-b, then
replayed by mouse): a legacy week plan for the week of Sep 27 (Sep 27 -
Oct 3) was missing from **This month** in October while a plan for Oct 2
was listed: the range compared only the plan's Sunday (**B-365**, S4,
fixed: plans match ranges on overlap; unit test). This week and This
month list done and cancelled TODOs while Next 30 days hides them:
**Q-064**. Spex honesty: spex 03's labels ("Needs triage", "Top
priority", "All") are drawn only by the closed box, so it can fail; spex
98's "Due date" was drawn all the time by two date pickers' placeholders
(**B-366**, S4, fixed). A sweep of every spex's positive `wait_for_text?`
literal against the 57 strings drawn at rest found 52 hits, all titles or
backed by a check that can fail, except spex 09's "naming the TODO"
(**B-367**, S4, fixed: `AppReset.wait_for_text_count?/3`). Re-picking
Random 20 at 49 TODOs draws the same sample: **Q-065**. Left alone:
`date:today` and `date:<ISO day>` don't take a week plan for the current
week (a week is not a day). Not yet tried: a preset picked while a
`[[` picker or the tag band is open; Sort at 800×500 with the pane open.
→ shift 20261018-000001: in the editor, Filter → Needs triage with `ga`
half-typed in Tags (no band: no label matched) and Filter → All with the
description's `[[cob` box open: each pick applies (`is:untriaged`, then
""), the editor stays open, and the field keeps its text, its keyboard
and its `[[` box (`garden` and the cobalt link stored after Ctrl+S). No
errors. With the tag band open (`gar` offering a seeded "gardening"),
Filter → Active: `is:open` applies, Tags keeps `gar` and its keyboard
(`den` lands) and the band comes back. Sort → Title Z-A at 800×500
with the pane open: the list fits over the pane, the open TODO is
followed to the top row, no errors. Seen there: **B-375** (S4, the
pane's date tiles). C-08 pass 3's leftovers are done.
→ shift 20261018-003001: **B-375** fixed (1 px theme border, centred
lines; pixel spex 259).
Shift 20261016-121001 (qa, the leftovers): the New TODO dialog's
Priority list at 800×500 opens up over the label band, but opening it
blurs Tags, so the band closes first: the wheel over the list has nothing
to scroll behind it (clean, by construction). The board with 13 hostile
titles under Default and Title A-Z picked by mouse: every column in the
B-277 fold, the long title ellipsised, the highlight kept (clean). Filter →
High priority and a `zzzz` search on the board change nothing on it
(PLAN.md D3) while the bar, the box and "0 matching" say otherwise:
**B-279**, asked as **Q-049**. The bar's hint there said "back to list":
**B-280** (S4, fixed; spex 180). Left: nothing in C-08 but Q-049.
Shift 20261016-113001 (qa, pass 2, hostile titles by mouse): 13 titles
(`item 10`/`Item 2`, `☕`, Hebrew, `ß`, `ü`, `"Quoted"`, `#tag`, `_`,
`1st`, a one-letter `a`) through Title A-Z and Z-A from the Sort box.
Digits compared as text and ß left after Z (**B-277**, S4, fixed in
`Sort.fold/1`; also orders tag lists). Symbols before letters, Hebrew
and emoji after Z: left as is. The emoji draws as tofu (B-027). At 309
rows, Newest 20 under Title A-Z is right; Random 20 is seeded (B-064).
The wheel over the open Filter list, or an open menubar menu, scrolled
the rows behind it (**B-278**, S3, fixed: the toolbar captures the wheel
while one is open; spex 178). Read, not driven: a string priority reads
as none in both sort and badge, and a malformed date as undated in sort
and label (consistent). Not yet tried: the wheel over the New TODO
dialog's Priority list where it opens up over the label band (800×500),
the wheel over the search suggestion popup (anchored to the bar, so
judged harmless), Sort/Filter in the board view with hostile titles.
Shift 20261015-211001 (qa; the app was busy with the full spex run, so
by code and core probes): the two leftovers are clean by reading. A sort
change mid-drag can't come from the user (a live drag captures the
keyboard; Esc only), and another client's write mid-drag only moves the
outline's row until the next pointer move, the release recomputing the
target. A sort with the open TODO a subtask under a shut caret keeps the
pin (no row lit, list at its top), Q-027's rule. Probing the core at the
week boundary found **B-247** (S3): under "Due date (soonest)" a plan for
the current week (memelex's `the_week_beginning_on`) sorted at its past
Sunday, above every overdue TODO; fixed in `Sort.apply(:due_soonest)`.
55 hostile queries through `QueryLang.run/3` (huge `<Nd`, year 9999,
`-0001`, bare `:`/`"`/`\\`, 5000 chars, ß/İ): no crash, all sane. Search,
the `[[` picker and tag suggestions are accent-sensitive while the sorts
fold accents: **Q-045**. B-247 replayed by hand on `:77` (a week plan
written through memelex, then Sort → Due date by mouse): overdue first.
Shift 20261015-202001 (qa, Q-039 answered): a **sort** change now starts
at the top: with no TODO open the highlight goes to the new first row and
the list shows its top; with a TODO open the highlight stays on it and the
list scrolls to its row (**B-180**, S3, fixed in the store's `set_sort`;
spex 142, three unit tests). Checked by hand at 69 rows: Active then Title
Z-A opens on "Write TodoMe spex", highlighted; "Old idea" open, then Title
A-Z, scrolls to it. Re-picking the sort in force moves nothing; the board
keeps its card. Still to check: a sort change mid-drag (the list's held
row), a sort with the cursor on a subtask under a shut caret.
Shift 20261015-200001 (feature turn, the user's Q-042/Q-043 answers):
Priority (both ways) and Due date now put done and cancelled TODOs after
the open ones (B-242, spex 03/98); the tag lists (New TODO band, pane
editor, search `tag:` popup) sort like titles (B-243, spex 141). Not yet
built: Q-041 (subtasks follow the sort, done-last per level), Q-039
(B-180: a sort starts at the top), Q-038 (B-176: the board follows Sort).
Shift 20261014-160001 (mouse only, double-clicks): a double-clicked option
in **every** host's list (toolbar Sort, pane Status, dialog Priority) also
clicked what the list had covered: a TODO row opened, the Due calendar
opened, the description took the caret (B-155, S3, fixed: a 500 ms
pointer hold after a pick; spex 87). Filter → a preset replacing a typed
search is by design (USER_STORIES.md:675: the bar is the single source of
filtering truth). Shift 20261014-170001: a triple-click (3 presses, 90 ms apart) on an
option in toolbar Sort, pane Status (over the description) and dialog
Priority (over the description) picks once, logs one history line, and
reaches nothing underneath: clean, no bug.
Shift 20261014-163001 (mouse only, double-clicks, continued): a
double-clicked closed Filter, Sort or View opens its list and keeps it
open (no bug). A double-clicked **menubar** icon (TODO, View, Settings,
Help) opened its menu and the second press closed it (B-156, S3, fixed:
the same 500 ms hold, over the opening icon; spex 88).
Pass 2 (shift 20261014-142001, a few minutes): filter and sort reset to
Top priority / Default on `qa restart` (PR-TID-05: preferences are
**Absent** by design, not a bug). Nine rapid clicks on Filter leave it open
and Overdue still applies (`is:overdue`, 1 row); Sort then Filter shows
only Filter. At 309 TODOs, High priority + Priority (high first) gives
305 rows in order, no errors. Sort and the Filter presets have no keys (the query bar
covers filtering); not asked, as Q-007 ruled the lists mouse-only. Still
to do: a preset with the pane
open on a TODO it hides (Q-027), View switching mid-edit.
Shift 20261014-144001 (pass 2 finished): View → Calendar mid-edit with the
caret in the description keeps the editor and draft, but the next key went
to the **title**; the same for Sort + Esc and a menubar menu + Esc: **B-152**
(S3, fixed, spex 68). Chasing it found **B-153** (S2, fixed, spex 68): a
View switch re-ran the details pane's `init/3`, so Save after it saved
nothing. The preset-hides-the-open-TODO case is Q-027
(unanswered). C-08 is explored twice; what is left is Q-027's ruling.
Shift 20261014-021001: every toolbar list while the details editor is
open: Sort + a choice, Filter + Esc, View + a click away, a sibling switch,
Tab through an open list (still moves to the description), View → Kanban
mid-edit (the editor stays), Filter → Needs triage mid-edit (the bar takes
the query, the title keeps the keyboard). Shift 20261014-030001: High
priority while editing "Old idea" (which it hides): the bar takes
`priority:<=8`, the pane and editor stay on Old idea, typing lands in its
title, Ctrl+S saves it hidden; the list cursor sits on the row that took
its place (B-061, triage). `j` after the save moves the list cursor, not
the pane, the same as with no filter.
Shift 20261013-231001: all seven sorts on the fixture again. Ties keep
creation order in both priority directions (P1 Water before P1 Shipped, P2
Fix before Pay, either way), "no priority" last both ways, Newest/Oldest
mirror, Default = Oldest first (by design, `Sort.canonical/1`, B-065). Picking
any sort with no cursor puts the cursor on a row (Water): harmless, not
chased. Short window: B-086 (Filter list off the bottom at 500px; fixed,
lists now pin between the window top and the status bar). Keyboard in an
open toolbar list: any key but Esc closes it and routes as usual (Down moves
the TODO cursor). The details pane's lists do the same; the dialog's lists
take Down/Up/Enter (B-024). Left as is: Q-007's answer deferred keyboard
lists on existing TODOs as "really not a high priority".
Over 309 TODOs (`qa bulk 300`), Random 20 left the cursor on the sample's
first row with the list at the top: the old "cursor on the last row,
scrolled to the bottom" sighting did not reproduce
(shot -232828-filter_open_300).
Shift 20261013-161001, every preset on the fixture (Tue 2026-10-13): Top
priority `top:25` 6 (open, prioritised); All 9; Active `is:open` 7 (blocked
in); High priority `priority:<=8` 7, done and cancelled included (Q-019);
Next 30 days `date:<30d` 1 (overdue out, Q-017); This week 0 (Sun 11 – Sat
17; the bill is due Sun 18; the calendar grid also starts on Sunday, so they
agree); This month 2; Overdue 1; Needs triage `is:untriaged` 1; Newest and
Oldest 20 all 9; Done 1; Cancelled 1. The Filter control read "All" each
time. No log errors. Seen, peripheral: the calendar draws date dots that the
search excludes (`status:cancelled` showed dots on the 10th and 18th).
Shift 20261013-154001: all seven sorts checked on the fixture (priority
both ways park "no priority" last; newest/oldest mirror; title both ways);
ties were decided by the memex's status grouping (B-065, fixed). Still to
do: every Filter preset vs its label; ties after B-065 under each sort
(creation order now); a done TODO tops "Priority (high first)" under All
(by design? worth a look); after picking a preset the cursor sat on the
last row with the list scrolled to the bottom (seen once, Random 20 over
309: not chased). Read in code, not yet driven: presets go through the bar
(`tools_bar.ex:833`), and two differ from `Core.Query`'s own filters (still
used when the bar is empty, e.g. the saved default): "Active" is `is:open`
(blocked included) vs `:active` (blocked excluded); "Needs triage" is
`is:untriaged` (no status *and* no priority) vs `:needs_triage` (no
priority, any open status). "Next 30 days" is `date:<30d`, so overdue is
out (as B-062/Q-017).
- [x] Every preset: does the result match the label? Does the Filter control
      read "All" afterwards? (Seen: yes, it reads "All" and the query goes
      in the bar; INVENTORY lists it as known item 9.) Are the semantics of
      Needs triage and Active changed?
      Shift 20261014-033001: all 14 presets driven on the fixture; the box
      now names the preset in the bar (B-103), High priority is open work
      (B-104); the rest match their labels (Next 30 days / This month: tap
      + bill, This week / Overdue: tap, Needs triage: Old idea, the three
      limits 9/9). Active = `is:open` (blocked in) and Needs triage =
      `is:untriaged` still differ from `Core.Query`'s `:active` /
      `:needs_triage`, but nothing in the UI sets those filters any more
      (only the boot default `{:top_priority, 25}` and `:all`): not filed.
- [x] Every sort, including ties and missing values (shift 20261013-231001).
- [x] Due date (soonest), shift 20261014-231001 (B-174): fits the list
      and the closed box once shortened from "…soonest first)"; a due set
      or cleared in the pane re-sorts at once and the highlight follows;
      at 309 rows it sorts instantly, but an edit can send the open row
      off screen (B-175, Q-037); the board keeps its own priority order
      (B-176, Q-038); the 8-row list fits an 800×500 window.
- [x] A pane write that re-sorts or drops the open TODO (B-175, fixed
      shift 20261015-010001, spex 100): at 309 rows a due set in the pane
      follows the row to row 1; a due moved out of Overdue drops the row,
      keeps the pane and says so on the status line; delete still says
      "Deleted …". Left: a Title A-Z rename through the editor at scale;
      `x`/space on the open row under Active (same path, not tried);
      "Complete all" under Active loses its own line (B-179).
- [x] Open a dropdown, then let a status message expire 4 seconds later.
      Was dead but still drawn: B-010, fixed (spex 26).
- [x] Reopen the same dropdown after a choice (Filter, Sort): it works on
      `:77` (spex 26).
- [x] Esc while a toolbar list is open closed the details pane and left
      the list open. B-012: fixed for the toolbar (spex 26).
- [x] Keyboard use while a list is open: any key but Esc now closes the list
      and then acts (Tab switches the view, spex 30). Arrow keys and Enter
      don't navigate the list; same as the details pane, deferred with Q-007.
- [x] Opening near the window's bottom edge: B-086 (fixed, spex 65).
- [ ] The toolbar option hover fill is faint against the list background.
      Check it on a real monitor before filing.
Shift 20261015-160001 (code fuzz, no app): `Sort.apply/2` with accented
titles: Title A-Z filed "Écrire", "Öl", "Ångström", "über" after "Zebra"
(**B-227**, S4, fixed: `title_key/1` folds accents, a unit test). Tag
lists sort by raw codepoint (capitals first, accents last): **Q-043**.

### C-09 · List pane: scale, scroll and hit-testing (§7)
Status: explored; pass 3 under way (1000+ rows, shift 20261017-213001: B-368; keyboard, shifts 20261018-070001/073001: B-392 fixed; held key, shift 20261018-080001: B-394 fixed, B-393 filed; held `k`/PgDn, shift 20261018-083001: spex 283, B-395 filed; B-395 fixed shift 20261018-090001, spex 284); pass 2 done for scale/short windows (shift 20261014-051001), hostile titles and keyboard-only at scale (shift 20261014-174001), the tree + sorts at scale (shift 20261015-221001), time boundaries and carets at depth (shift 20261016-121001) · Shifts: 20261013-235001, 20261014-033001 (empty states), 20261014-051001 (800×500 and 1000×1000 with the pane, 309 rows, Shift+wheel), 20261014-174001 (pass 2), 20261015-221001 (tree + sorts at 316 and 135 rows), 20261017-004001 (via C-10) · Bugs: B-355 (S3, fixed shift 20261017-165001: after Complete in the pane hid the open TODO under "Active", `j` or a tick on another row threw the cursor and a 306-row list's scroll back to row 1; spex 242), B-305 (S3, fixed shift 20261017-004001: back from the board the list opened at its top, the cursor's row out of view; spex 201), B-281 (S3, fixed shift 20261016-121001: during a search, shutting a context parent's caret moved the highlight off the still-drawn match onto that dimmed parent; spex 181), B-248 (S4, fixed shift 20261015-221001: a tick that re-sorted the hovered row took its hover fill away from the resting pointer; spex 147), B-249 (S4, fixed the same shift: a search could land the highlight on a dimmed context parent, so Enter, Enter opened a non-match; spex 148), B-164 (S3, fixed shift 20261014-174001: a tick with the cursor wheeled off screen jumped the list back to it, so the next click hit another TODO; spex 91), B-163 (S4, fixed shift 20261014-174001, latent: End with no cursor went to row 1; unit), B-088 (S3, fixed: the scrollbar was never painted), B-089 (S3, fixed: the wheel scrolled the list behind the New TODO dialog), B-090 (S4, fixed: hover rode away with its row on scroll), B-109 (S4, fixed: Shift+wheel turbo was dead code; spex 02), B-180 (S3, open on Q-039, shift 20261015-013001: Filter → Active then Sort → Title Z-A opens the list on its last screen, chasing the highlight the filter put on row 1)
Shift 20261017-213001 (pass 3, 1000+ rows, mouse): 1009 TODOs (1000 written as another client in 0.7 s). Wheel/clicks were exact at this size before (P2-05); this time the **hover**: each hover change rebuilt all 1009 rows (175-450 ms, 5 ms at 9), so a 10-row pointer sweep left a press waiting 1.5 s to open its row (107 ms at rest): **B-368** (S3, fixed, spex 251: a hover change now re-fills two rows, 17-36 ms; sweep-then-press 45 ms). The press always opened the row under the pointer. Spex can now seed and clean 1000 rows in seconds (`MemexSeeder.write_many_as_another_client!/2`, `delete_prefixed_as_another_client!/1`). Left: the wheel with a hover set at 1009 (it takes `scroll_to`'s rebuild path once); the board's hover at 1000 cards (peripheral).
Shift 20261018-000001: the wheel with a hover set at 1010 rows (10 wheel
events with the pointer resting on a row, then a 5-row sweep and a
press; again with the pane open): each press opened the row under the
pointer, no errors. A press on the 4 px gap between two rows opens
nothing (the list background, as before). Left: the board at 1000 cards.
Shift 20261018-083001 (pass 3, held `k` and Page Down at 1009 rows, pane
open): both keep up since B-394's one push per mailbox pass. Spex **283**:
End, hold `k` through 30 repeats, press the row below the cursor (drawn
at the list's top); then hold PgDn through 30 repeats from row 1 and
press the row above the cursor (at the foot). Green; on the pre-B-394
pane it was red ("meant for 0970, opened 0986"; the PgDn scenario wasn't
reached). By hand at 800×500: Page Down moves a fixed 10 rows though the
help says "one screenful", so with 6 rows on screen the second press
skips rows that are never drawn (**B-395**, S4, open, fix sketched).
Left in C-09: B-393 (the full rebuild), the board at 1000 cards.
Shift 20261018-090001: **B-395 fixed** (Page Down now moves the rows the
list draws whole: 6 at 800×500, 14 at 1680×1005; spex 284 presses the
list's top row after two pages; spex 283's PgDn landing follows). The
board still pages 10 cards and skips in a short window: **B-396** (S4,
peripheral, filed).
Shift 20261018-080001 (pass 3, held `j` at 1009 rows, pane open): the
store keeps every repeat, but the list fell 14-22 rows behind and a press
right after the release opened a TODO far above the row under the pointer
(**B-394**, S3, fixed, spex 282: one push per mailbox pass; a press 80 ms
after the release now opens the right row in 44 ms). Profiled the full
rebuild (**B-393**, S4, open): 139 ms of row building at 1009, nearly all
Scenic's per-primitive option checks; a push is ≈10 ms warm. Fix sketch
there (draw only rows near the viewport). A sort change with the cursor
deep at 1009 is clean: pane closed, End then Title A-Z puts the list at its
top and the highlight on row 1 (Q-039); pane open on Scale row 0500, Title
Z-A follows it to row 504 at the foot with highlight and outline, and a
press on the row above opens 0501 (`…082401-sortdeep-closed2`,
`…082422-sortdeep-open`). Left: held `k`/PgDn at 1009.
Shift 20261018-073001 (pass 3, B-392 fixed): a cursor-only snapshot now
re-fills two rows and a view snapshot re-strokes two (or none), so at
1009 rows with the pane open a `k` is drawn in the first grabbed frame
(78 ms; 306-372 before) and ten fast `k`s end with fill, bar and outline
on the store's row (spex 281). Left: holding `j` (key repeat; `qa key`
can't hold), a sort change with the cursor deep, and the 170-230 ms full
rebuild that ticks, writes and sorts still pay (`Subtasks.progress/2`
per row is O(n²) but only 32 ms of it: profile first).
Shift 20261018-070001 (pass 3, keyboard at 1009 rows): End lands on the
last row, in view (≈0.6 s with two evals); Enter opens it; ten fast `k`
all land in the store and the pane, but the list's highlight trails by
seconds: a move is drawn 170-230 ms after the key (pane closed), 310-370
ms (pane open), against ≤78 ms at 9 rows, as every snapshot rebuilds all
rows (**B-392**, S3, open). Home, PgDn ×2 (10 rows each, the cursor's
row kept in view) and `space` on Scale row 0012 (done, ticked, the cursor
kept; 0.4 s to the store) are clean. Left: holding `j` (key repeat), a
sort change with the cursor deep.
Shift 20261017-171001 (pass 2, B-355's lead: a *search*-hidden open TODO, mouse only, 60 bulk rows scrolled): pane × then a tick, or Delete in the pane, landed the cursor on row 1 and the list chased it to the top from under the pointer (**B-356**, S3, fixed; spex 243: the pane follows a cursor change only from a drawn row or a pure move). Still to check: Enter after × reopens the closed, hidden TODO (keyboard, low); a filter (not search) hiding the open TODO goes the same path, not tried by hand.
Shift 20261017-165001 (pass 2, the cursor through a shrink with the pane open and a search): search "the", pane on a row, Delete → the next match, pane closed (clean); renaming the open TODO so "the" no longer matches keeps the pane and cursor on it with the "no longer visible" line (clean); deleting that hidden TODO → row 1 (B-123's rule for a query-hidden cursor, noted in B-355). 306 rows under Active, scrolled to 094-108: Complete 099 in the pane keeps the scroll; ×, then `j` → row 1 (**B-355**); with the pane closed, a tick on another row → row 1 and the list at its top (B-355's worse half). Both fixed. Left: deleting a query-hidden open TODO in a scrolled list (row 1, by B-123). (The "you are viewing" line after × was the Complete's note, 0.7 s old: not a bug.)
Shift 20261016-121001 (pass 2, time boundaries and the tree's leftovers): TODOs due the 15th, 16th and 17th, with the day rolled back and forward by the zone setting (Honolulu ↔ Perth, setup only): the rows' "overdue"/"due today" labels and accent bars, `due:today`, the Overdue preset and the open pane's Overdue chip all follow the roll, the highlight and pane staying put (clean). Hover after a Filter pick at 69 rows: the list starts at the top and hover follows the next move (clean). A context row's caret at depth during a search: open shows its misses dimmed (Q-036), shut threw the highlight onto the dimmed parent (**B-281**, fixed). Left: 1000+ rows; persistence of the tree's carets across a restart (U-010: start collapsed, by design).
Shift 20261016-005001 (qa, the `FontMetrics.shorten` sites B-241 left): the delete and complete confirms cut "…insurance paper …" (**B-255**, S4, fixed; spex 158, also the dialog's similar/`[[`/parent lists, the status bar and the list's `No TODOs match "…"`); the shrunken search hint read "search — try tag: status: …" at 1184 px, and a squeezed dropdown "Due …" and a long chip "a very long … x" at unit level (**B-256**, S4, fixed; spex 159, units in `dropdown_test.exs`, `tag_editor_test.exs`). Only `kanban_pane.ex` `header_label/3` is left (peripheral). At 800 px the menubar icons sit past the window's edge: by design (Q-009, fits to ≈950 px).
Shift 20261015-221001 (pass 2, the tree + sorts at scale): 316 rows (`qa bulk 300`, two deep parents with 4 and 3 subtasks). Pane open on a subtask at row 153, Sort → Title Z-A: the list follows it (Q-039), and a click after that auto-scroll opens the right row. Board with the pane open, Title Z-A ↔ A-Z: the Untriaged column (312 cards) keeps the cursor's card in view (shift 143's change; works). Pane closed, Priority (low first): starts at the top, highlight on row 1; unprioritised subtasks keep creation order among their ties (by design: stable on canonical order). Thumb drag to the middle, tick a subtask: right row, done filed after its siblings, but the hover fill went with it (**B-248**). 135 rows: search "child" draws two dimmed parents (ordered by their first match: the documented rule) and put the highlight on one (**B-249**); a matched subtask opened from the search stays highlighted under its opened parent after ×; a caret collapsed deep in the list keeps the scroll, and the row that slides up opens on a click. Seen, not filed: with the pane open at 1680 px the board's cards read "Bulk…" for every bulk row (title cut by the P badge at ≈158 px; peripheral, B-233's area); `qa reset` after 316 rows timed out once (harness: `TodoStore.sync` 5 s), a second reset finished. After the B-249 fix: a dimmed context parent's checkbox during a search asks "It has 1 open subtask."; Just this one completes it, it stays drawn as context and the highlight stays on the match. Left: 1000+ rows; hover after a filter pick that keeps the offset; a context row's caret at depth.
Shift 20261015-192001 (code level, beside the full spex run): ellipsised text. A title cut at a space read "Pay …" on rows and cards, and a tag chip "deep …": **B-241** (S4, fixed in `TodoCard.shorten/3` and `TagsRow.cut/4`; units `todo_card_test.exs`, `tags_row_test.exs`). The details pane's own cuts (heading, Subtasks strip, ↳ parent) still keep the gap: spex 140 parked in `qa/patches/`. Not checked: the other dozen `FontMetrics.shorten` sites (B-241's list).
Shift 20261015-013001: chased B-179's "every row press is dead" after spex 100 scenario 2 (60 bulk rows): not dead. The list was scrolled to its end (B-180) and the probe points fell in the 3-px gaps between rows. A press in a gap does nothing, by design (`todo_list_pane.ex:476`). Pressing rows at y 375 and 403 opened the right rows. B-179 fixed in the list pane (spex 100 scenario 3).
Shift 20261014-174001 (pass 2): hostile titles made through the dialog: `   padded   ` is stored trimmed; 150 and 210 unbroken W's ellipsize before the P badge, full width and with the pane open; `x <b>&amp; "q" \ 'z' #tag` stored and drawn literally, no tag made; RTL, a zero-width space and Hebrew draw as boxes (B-027); a one-letter title is fine. Searching `\`, `"q"`, `#tag`, `<b>`, `&amp;`, `'z'`, `x <b>` each finds that row; a lone `"` matches all (an empty phrase: fine). Keyboard-only at 309 rows: End (B-163), End, PgUp ×2, PgDn, Home: right rows, each scrolled into view. Fast search typing at 309 rows keeps every key. USER_STORIES S2 at 310 rows (wheel deep, click row 33, `n`, create "Bulk row 033b"): scroll, cursor and sort position kept. Noted, not filed: the "No TODOs match" hint says "esc … clears the search"; from the bar that takes two Escs (Q-016, by design). Mouse-only at 309 rows, pane open and closed: wheel, row click (scroll kept as the pane opens), checkbox ticks (B-164). Shift 20261014-183001 (mouse only, 69 rows, pane open): thumb drag to the middle (rows 033-046), row click opens the right TODO, tick then untick at one spot hits the same row with no jump, drag past the lane's end clamps with the last row whole, last-row click opens it; no errors. Left: 1000+ rows.
Shift 20261014-051001: at 800×500 with the pane open the bar sits at x≈391, a thumb drag moves the rows and a click after it opens the right row; the wheel scrolls 30px a notch; 1000×1000 keeps the offset; 309 rows: the thumb keeps a ≈28px minimum, a drag to the bottom shows the last row whole and clickable, `k k` from it is right. Shift+wheel now goes 100px a notch (B-109). Left: Shift+wheel on the user's desktop (a compositor may turn it into a horizontal scroll), 1000+ rows.
Not yet: Shift+wheel "turbo" (INVENTORY says dead code; the PRD calls it
Met); the scrollbar at 800×500 and with the details pane at odd widths;
a thumb drag under a dialog (shift 20261014-030001: with 309 rows the
press lands on the dim, which closes New TODO and parks the draft (Q-006),
and the list doesn't move: fine); the wheel under Help (shift
20261014-030001: ignored, and the same wheel scrolls ≈210px once Help is
closed; under the delete confirm it is ignored too, checked by hand; B-092
seen there); "No TODOs yet" (needs every TODO deleted by hand); "Nothing in
this filter" is only reachable with the bar empty and a non-All store filter,
i.e. the boot default Top priority with no open prioritised TODO (shift
20261014-033001: every preset goes through the bar, so an emptied preset says
`No TODOs match "status:done"`, checked by unticking the only done TODO
under Done: no errors); 1000+ rows (`qa bulk` timed out at 300 on the store's
per-create refresh, harness only).
- [x] `qa bulk 300`: the wheel, the scrollbar, and clicking accurately after
      a scroll. (Clicks and the checkbox land on the right row after 200
      ticks; the bar was invisible: B-088.)
- [x] Rows scrolled under the tools bar: are they still clickable? (No:
      toolbar blank, title, status bar, and the checkbox column at y 60,
      100, 990 all hit nothing.)
- [x] Does the wheel scroll while a modal is open? (It did, even over the
      dialog's description: B-089.)
- [x] Checkbox versus row click targets; hover; cursor auto-scroll; empty
      states. (`j` ×12 keeps the cursor row whole at the bottom; hover went
      stale: B-090; "No TODOs match" is right.)

### C-10 · Kanban (§8)
Status: **explored** (shift 20261017-011001: the hover leftover, B-306 fixed; started shift 20261015-174001) · Shifts: — (seen in passing, shift 20261013-233001), 20261015-174001 (narrow cards, the card checkbox), 20261015-180001 (B-233, code level beside the full spex run), 20261015-184001 (keyboard scroll: B-234, B-235), 20261015-190001 (hidden cards, drags at the edges: B-238..B-240), 20261016-012001 (B-076 board Esc; B-258) · Bugs: B-258 (S3, fixed shift 20261016-012001: a board drop with the editor open left its field deaf; spex 163), B-087 (S3, fixed shift 20261015-174001: a card with subtasks lost its title beside the pane; unit `todo_card_test.exs`), B-128 (S3, fixed the same shift: "Done" + "due …" read "Bone2026-10-20"; the status gives way to the date on a narrow card), B-232 (S2, fixed the same shift: a double-clicked card checkbox completed the card that slid up into its place too; list as well; spex 136), B-176 (S4, fixed shift 20261015-214001 on Q-038: columns follow the Sort box, Default keeps priority; spex 146), B-233 (S3, fixed shift 20261015-180001: ≈90 px cards at 1000×700 with the pane drew text over text and off the card; the priority badge now moves to the second line below 148 px, dates shorten then drop, headers keep their count; unit `todo_card_test.exs`), B-234 (S3, fixed shift 20261015-184001: `j`/`k` walked the cursor off screen; the cursor's column now scrolls to show its card on a move, a column change and when the board opens; spex 137), B-235 (S3, fixed the same shift: a scrolled column's header was drawn under its cards, and a press there opened the hidden card; spex 137), B-236 (S4, fixed the same shift: End with no cursor went to the first card; unit), B-237 (S4, fixed the same shift: a column scrolled to its foot stayed past its end after the window grew; spex 137), B-238 (S3, fixed shift 20261015-190001: `>` on a card the list's search hides threw the board's cursor onto a list row, and back on the list Enter opened a hidden TODO; spex 138), B-239 (S1, fixed the same shift: a drag near the board's left or top edge crashed the board; spex 139), B-240 (S3, fixed the same shift: a release off the board set the column under x; spex 139) · Shift 20261015-184001 also checked by hand: `k` back up, `>`/`<` on a scrolled card. Shift 20261015-190001 checked: a drag after a column scroll moves the right card and keeps the scroll; space on a hidden card keeps the cursor on it; a pane opened on a hidden card stays pinned through View → List. Still to try: hover (none, INVENTORY:347), the 800 px board, a drag onto a scrolled column's foot, `h`/`l` landing on a column scrolled away
Shift 20261018-111001 (by B-403's twin): a card held in a drag when
another client deletes its TODO wrote the drop column's status onto the
deleted record (**B-404**, S4, fixed, spex 292).
Shift 20261015-174001: beside the pane (cards ≈158 px) a card with no priority gives its empty slot to the n/m pill ("Old i… 1/1"); a P3 parent's pill moves to the second line ("Write… P3" / "0/1"); a done card with a date reads "due 2026-10-20" alone. The wide board puts a priority-less pill at the right edge too. The card checkbox double-clicked now completes once. A refused **card** press (half-typed subtask "half", then another card): status line "Unable to switch TODO: editing in progress", same TODO, the field keeps the keyboard ("half done" typed on), no stray TODO, no errors. Drags on the wide board: Untriaged → In progress and In progress → Done land (status written, no ask without subtasks); a card dropped over the open details pane changes nothing (same status, same TODO open, no errors). Still to try: drops at the column edges, a drag after a column scroll, `h j k l` / `< >`, column scroll, 800 px wide board, an overdue label on a P-less narrow card.
Shift 20261015-180001: B-233 fixed in `todo_card.ex` / `kanban_pane.ex`; a sweep of six awkward cards at every width 54-240 px in a build copy found no text off a card or over another (below ≈52 px only the title's "W…" spills, a width no window gives). Code read: the board has no ensure-visible (INVENTORY line 346), so `j` in a long column likely walks the cursor off screen: confirm on `:77` and file (keyboard: low priority).
- [x] Drag to each column, drop at the edges, drop over the details pane, a
      click without movement.
- [x] `h j k l`, `< >` on cards hidden by the list filter (does the cursor
      jump?); keyboard walking off-screen in a long column.
- [ ] Column scroll; card order. (The checkbox on a card: B-232, done.)
Shift 20261015-214001 (feature turn, Q-038): card order now follows the
Sort box. Untried: a sort change with the cursor deep in a 300-card
column (the column should scroll to it); Due date's undated cards'
order on the board.
Shift 20261016-012001 (feature turn, B-076): Esc cancels a card drag
(spex 162). A live drag now captures the keyboard, so no other key
reaches the root mid-drag (`x` used to ask to delete the cursor's TODO).
Checked by hand: a cancelled drag with the editor open hands the title
its keyboard back (typing + Ctrl+S saved). Untried: the wheel turned
mid-drag (the board has no edge auto-scroll; does the ghost's column
outline follow a scrolled column?); a drag with a dirty editor (B-123's
guard: does the drop go through?). Checked: a drop with a dirty editor
goes through (status set, editor kept, draft kept), but left the field
deaf: **B-258** (S3, fixed, spex 163).
Shift 20261016-230001 (QA, peripheral after P2-09): C-16's last item,
the board's drag into Done on a waiting TODO: asks "It's blocked by 1
open TODO." (Cancel keeps it in Blocked; Complete anyway sets done, the
link kept, the card to Done). Due date (soonest) on the board: dated
first, undated by title, as the list (Q-030's ruling). Default's
Untriaged puts Pay above Fix (both P2): priority then newest, as
documented. 800×500: the menubar runs past the window (B-043's accepted
floor ≈960); every card title is 3-5 letters (**B-301**, S4, a layout
call); with the pane open the "In progress" header read "In …"
(**B-300**, S4, fixed, spex 198). `h`/`l` into a scrolled column keep
the row index and scroll it into view (clean). A drop on a scrolled
column's foot set the status but left the card under the header when
the cursor was elsewhere (**B-302**, S4, fixed, spex 199).
Shift 20261017-004001 (QA, after C-18's last item): a sort change with
the cursor deep in a 300-card column, by mouse. The cursor on "Bulk row
160" (wheeled ≈155 cards down, pane open): Oldest first, then (pane
closed) Title Z-A each kept the card highlighted and scrolled its column
to it, and a press after that scroll opened the card pressed ("Bulk row
153"). With the cursor in another column, Untriaged kept its old offset
through a new sort, opening mid-order ("Bulk row 163" under A-Z, no
scrollbar to say so): **B-304** (S4, fixed, spex 200). Back on the
list after the board, the list opened at its top with the cursor's row
out of view (space would complete it unseen): **B-305** (S3, fixed, spex
201; the list's twin of B-234). Hover: a card under a resting pointer
gets no fill, while a list row does (INVENTORY's suspicion holds; not
filed yet: S4 polish, `hover` is wired in `todo_card.ex` but never set).
Beside the pane every 300-card title reads "Bulk…" (≈158 px cards;
known, B-301's layout call). Still untried: the wheel mid-drag (needs a
held button; `qa` has none).
Shift 20261017-011001 (QA, C-10's last item): board hover filed as
**B-306** (S4) and fixed (spex 202, red first): the card under a resting
pointer is lit, as a list row. Checked by hand: the pointer over the open
details pane lights nothing; an open Sort list captures the pointer (the
card under it stays dark); the New TODO dialog's scrim lights nothing; a
wheel turn that slides the cards drops the hover (B-090's rule) and an
already-bottomed column keeps it; a card dragged to Blocked landed with
no card left lit. C-10 is **explored**. Still untried: the wheel
mid-drag (no held button in `qa`).

### C-11 · Menubar and settings (§6, §20)
Status: explored · Shifts: 20261017-023001, 20261018-163001 (keys around an open menu) · Bugs: **B-415** (S3, fixed but for Q-073, spex 300: a menubar menu, or a Filter/Sort/View list (shift 20261018-170001), opened from the search box and dismissed by Esc or a press outside gives the box its keyboard back; a letter typed with one open is Q-073), B-156 (S3, fixed
shift 20261014-163001, spex 88), B-157 (S4, upstream), **B-310** (S3,
fixed, spex 207: re-picking the zone/view in force unticked it),
**B-311** (S4, upstream: a menubar icon reacts through a dialog's
scrim), **B-312** (S3, fixed, spex 208: the Settings menu ran off a
short window), **B-313** (S4, open: the wheel can't scroll a clamped
menubar menu)
- [x] Every TODO, View and Settings item; clicking an already-ticked
      toggle (B-310); hover-switching menus (works); Esc (spex 32).
      TODO menu: New/Open/Edit (caret in the title, typing lands)/
      Complete/reopen (reopen → Untriaged, by design Q-008)/Delete →
      Keep; cursor rows greyed with no match (B-042 holds).
- [x] Clicks on the menubar through a dialog's scrim: B-311.
- [x] Time zone change plus save; `qa restart`; persists (Asia/Kolkata).
- [x] Hand-edited settings: truncated JSON, a JSON list, "Mars/Base",
      an off-list valid zone (America/Sao_Paulo) all fall back to the
      system clock, warned in the log where malformed; no crash. Save
      rewrites the file with `time_zone` only (documented intent).
- [x] Short window: B-312 (fixed). Under ~950 px wide the menubar is past
      the right edge: Q-009's accepted floor.
- [x] Shift 20261018-161001: a key typed with any menubar menu open shut
      the menu and was lost (**B-413**, S3, fixed, spex 299: `n`, `/` +
      search); the greyed-row press in B-413's repro was a red herring.
      Tab with the View menu open shows the board; a letter typed with
      the TODO menu open over the editor lands in the title. A greyed row
      lights up on hover: **B-414** (S4, upstream).
Not yet: the Help menu's row; keyboard inside an open menu (arrows,
Enter); a read-only config dir ("Could not save settings: …"); the zone
change around midnight; B-313's wheel.

### C-12 · Delete, complete and confirm (§15, §16)
Status: explored three times (pass 3, the blocked-by confirms: shift 20261017-220001); pass 4 **done** (B-397 fixed, shift 20261018-095001) (scale, shift 20261018-090001; another client and the deep menu Complete, shift 20261018-092001: B-397) · Shifts: 20261014-003001, 20261014-011001, 20261014-030001, 20261014-043001, 20261014-154001, 20261015-172001 (confirm leftovers), 20261015-174001 (B-232 via C-10) · Bugs: B-369 (S3, fixed shift 20261017-220001: Complete all on a parent finished an open subtask still waiting on an open TODO elsewhere, and the question never said so; spex 252), B-370 (S4, fixed the same shift: a blocker's "Blocks" line named a finished waiter like a waiting one; spex 212), B-232 (S2, fixed shift 20261015-174001: under `is:open` a double-clicked list checkbox also completed the row that slid up under the pointer; spex 136), B-230 (S2, fixed shift 20261015-172001: after the pane's Status list, or a confirm it or Complete opened, a half-typed subtask had lost the keyboard; `n` opened New TODO and Enter made a stray TODO; spex 135), B-231 (S3, fixed the same shift: the same for a "make subtask of…" query, whose box stayed up; spex 135), B-154 (S3, fixed: a double-click on New TODO / the pane's Delete / Help's row opened the modal and its second press closed it; spex 86), Q-033 (space vs `x` targets with the cursor moved off the open TODO; built shift 20261014-200001 as B-123's "pane follows the cursor": with the pane open a move opens where it lands, so the targets can't part; spex 94), B-105 (S4, fixed: a long status message overprinted the count; spex 72), B-106 (S2, fixed: Tab under a confirm over the editor lost the draft on Esc; spex 68), B-092 (S4, fixed: `x` with no pane opened the pane and Keep left it), B-094 (S4, fixed: the cursor after Delete all skipped the parent's neighbour), B-098 (S3, fixed: a confirm over the editor left it without the keyboard, and Keep clicked the description), B-099 (S3, fixed: a menubar menu dismissed while editing did the same; spex 68), B-100 (S3, fixed shift 20261014-021001: a toolbar list did too; spex 68)
Done (shift 20261014-003001): `x`, Delete key, the TODO menu's "Delete TODO" from the list with no pane (now asks without opening anything), Esc and Keep both return to the bare list, Enter deletes the cursor's TODO; a parent with 2 subtasks from the list (three buttons, hint "enter just this one"), Delete all and its status line; the cursor after a one-row delete and after Delete all (B-094). Keyboard confirm was B-039 (spex 42).
- [x] Every delete route. Is there a keyboard-only confirm? Esc, Keep.
- [x] Deleting a parent with subtasks, the cursor after delete, the status
      message.
      Also by hand: a scrim click on the delete confirm (cancels, no pane),
      deleting the first row (cursor → the next) and the last (cursor → the
      new last row).
- [x] Delete while the editor is open (`x` there types an x; the route is
      the TODO menu): the draft survives, but the editor lost the keyboard
      and Keep's click focused the description (B-098, fixed, spex 68).
- [x] The complete side (shift 20261014-011001): ticking a subtask row
      that has an open child of its own asks ("It has 1 open subtask.")
      and Complete all ticks the grandchild; the pane's Complete + Enter is
      Just this one; Complete all then reopening the parent leaves every
      child done; all of it survives `qa restart`; the cursor after Complete
      all under Top priority lands on the row that followed the parent.
- [x] Shift 20261014-030001: `x` with search "cobalt" (the only match,
      no pane): confirm names it, Enter deletes, "No TODOs match" with
      "Deleted …" on the status line, focus `:list`; `j k space x e enter`
      on the empty list do nothing, no log errors; Esc clears the search.
      Same from the open pane (Enter → pane opens, `x`, Enter): pane closes.
      The complete confirm over the editor (TODO menu → Complete / reopen
      while editing a parent with an open child): Complete all by mouse over
      the description box ticks both, the draft (" DRAFT") survives, the
      next key lands in the title, Ctrl+S keeps status done; reopen there
      doesn't ask. A list checkbox click while editing blurs the title (keys
      go nowhere, no shortcut fires; a click on the title brings it back):
      conventional, not a bug. The two-button confirm's empty band above
      the buttons is ordinary dialog whitespace: looked at, not filed.
- [x] Shift 20261014-043001: the delete confirm at 800×500 (two- and
      three-button, from the list and over the open pane): fits, Keep and
      Delete by mouse, Esc, a scrim click over the pane's own Delete button
      (cancels, nothing passes through), Just this one by mouse (children
      promoted, status line, cursor to the next row). A long title's status
      message overprinted the count: **B-105** (S4, fixed, spex 72). The
      complete confirm over the editor: a scrim click over the description
      cancels and the next key lands in the title. Tab under a confirm over
      the editor walked the fields behind it and the Esc then cancelled the
      edit: **B-106** (S2, fixed, spex 68). Tab under a confirm from the
      list, or over the pane in view mode, does nothing; Esc returns.
- [x] Shift 20261017-174001 (B-356's path under a *filter*): 60 bulk
      rows, Water open, Filter "Newest 20" (Water hidden, no row lit),
      wheel to row 057, pane ×, two ticks at one spot: both hit "Bulk row
      055" (done, then open), list stayed at 057, no log errors. The
      pane's Delete variant not repeated (same code path as the search).
- [ ] Not yet: no keyboard route to Complete all / Delete all (Q-022; Tab
      between a confirm's buttons would be the convention).
- [x] Pass 2 (shift 20261014-154001). Rapid: `x enter` ×3 from row 1
      deleted exactly rows 1-3, cursor to the next; `x enter enter` deletes
      then opens the next row's pane (the list's Enter); `space enter` on a
      parent with 2 open children = Just this one ("2 subtasks still
      open"); space inside the confirm is inert; `space space` and `space
      ×3` on a leaf end right (no stale-snapshot race; a reopened Blocked
      TODO lands on Untriaged, Q-008). Persistence: `x enter` (Just this
      one) on that parent, `qa restart`: 6 TODOs, the children top-level
      with no ↳ badge. Mouse: a double-click on New TODO, the pane's
      Delete, Help's "Keyboard shortcuts" row, or a parent's checkbox
      opened the modal and the second press closed it: **B-154** (fixed,
      spex 86); after the fix all four stay open, typing reaches the
      title, a later press outside still closes. A double-click on the
      pane's Complete toggles twice (toggle semantics, not filed). `x` and
      Delete typed into the subtask field and the search bar edit text, no
      confirm. Cursor moved off the open TODO with `j`: `x`/`e` act on the
      open one, space/Enter on the highlighted one: **Q-033**.
- [x] Keyboard route to Complete all / Delete all (shift
      20261014-203001, **B-169** = Q-022, fixed): a Tab / Shift+Tab ring on
      both confirms, Enter presses it, starting where Enter always
      answered; spex 66 and 67 drive it. Delete confirm says "counting
      theirs" when the count reaches grandchildren (B-167, spex 66).
- [ ] Still open: pass 2's keyboard-only walk of the rings (held Tab, Tab
      then a mouse press on another button, Tab in a confirm opened over
      the editor by hand: spex 68 green, not tried by hand); hostile titles
      (300 chars, RTL) in the confirms beyond B-121.
Shift 20261015-151001 (pass 2, mouse only): a double-click on the pane's Complete, or on a list checkbox, completed the TODO and at once reopened it (**B-223**, S3, fixed: a second press on the same TODO within 500 ms is ignored; spex 129); the pane's subtask-row checks did it too (fixed the same shift, spex 129's third scenario). Still to do: a board card's checkbox (peripheral), other double-clicked toggles (the list caret, Reopen in the TODO menu).
Shift 20261015-154001 (pass 2, mouse only, the rest of the double-clicks): TODO menu → "Complete / reopen" double-clicked reopened the TODO, then the second press fell through the closed menu and opened the list row behind it (**B-224**, S3, fixed: the toolbar holds the pointer over a picked menu's area for 500 ms; spex 130; View → Calendar double-clicked checked too); a list caret double-clicked opened and at once shut its parent (**B-225**, S3, fixed: `last_caret`, as B-223's checkbox; spex 131); the New TODO dialog's "↳ parent" × double-clicked is fine (idempotent: the draft stays, typing goes on in the title). The core's double-click sweep is done; left: the board card's checkbox (peripheral), the other menubar rows double-clicked by hand (same fix, untried).
Shift 20261015-160001 (code review only: the full spex run held `:77` all shift): `confirm_delete.ex` and `confirm_complete.ex` read for the open box. Tab and Enter act on the press only (`{:key_tab, 1, _}`), so a held key's repeats (action 2) fall to the catch-all and cannot spin the ring; a mouse press on any button answers that button whatever is ringed; the ring is reset to `first_focus/1` on every open. Nothing to file. **Still by hand** (next shift with the app): `qa eval 'QaDriver.raw({:key, {:key_tab, 2, []}})'` ×5 after one Tab, then a shot; Tab to Delete all then a press on Keep (nothing deleted); Tab in a confirm opened over the editor.
Shift 20261015-163001 (by hand, closes the box): delete confirm on a parent with 2 subtasks: one Tab rings Delete all, five raw `{:key_tab, 2, []}` repeats leave it there (`confirm_tab_repeat`); a mouse press on Keep with Delete all ringed keeps all 11 TODOs and the pane; TODO menu → Delete over the editor holding " draft": three Tabs cycle Just this one → Delete all → Keep → Just this one inside the dialog, the draft untouched; Esc keeps the editor and the next key lands at the title's end. Complete confirm: Tab rings Complete all, Esc completes nothing. Nothing to file.
Shift 20261016-014001 (pass 2, the rest: hostile, scale, persistence, time): a 320-character one-word title and an RTL/emoji/`<b>&amp;`/`\n` subtask title in both confirms: the title shortened with "…", nothing overflows (RTL and emoji draw as tofu: B-027). Complete all then `qa restart`: parent and child stay done. 309 TODOs: the last row deleted from the pane (cursor to the row above, scroll held), the last row completed by its checkbox under Active (row leaves, scroll held). An overdue TODO completed: "overdue" in red becomes a muted "due". `x enter` ×9 down to 0 TODOs: "No TODOs yet"; `x space enter e j k` and the TODO menu's greyed rows then do nothing. A cancelled child: the complete confirm counts 1 open of 2, Complete all leaves it cancelled, the delete confirm counts 2; but the pane drew the cancelled row exactly like an open one under "1 of 1 done": **B-259** (S3, fixed; spex 164). Just this one on a middle TODO, `qa restart`: the grandchild stays under the top parent, its History names both. Complete all from a parent's list checkbox under Active: the subtree leaves, the cursor goes to the next row. A confirm open through a resize to 800×500 stays centred (the menubar past 960 px is Q-009's accepted limit). The pass is done; left: nothing core.

Shift 20261017-220001 (qa, pass 3: the blocked-by confirms, read while the spex quarter held `:77`): every route to Done reaches `Commands.complete/2` or `set_status/3`, so the confirm is one place. Found **B-369** (S3): Complete all on a parent whose open subtask waits on an open TODO outside it said only "It has 1 open subtask." and finished the waiting subtask without a word (the complete side of B-303). Fixed: "Its subtasks are blocked by N open TODOs." (blockers Complete all finishes too are not counted; the panel grows a line); spex 252. By hand: the three-line confirm (its subtasks, its own blocker, theirs) at 1680×1005 and 800×500, one Tab to Complete all + Enter, Cancel by mouse; under `is:waiting`, Complete anyway on the subtask then space + Complete anyway on the parent empties the list cleanly ("No TODOs match", `j`/space inert). The delete confirm for a blocker whose only waiter is done has no "It blocks" line (right), but the pane behind it read "Blocks <waiter>" like a waiting one: **B-370** (S4, fixed: "(done)", as B-320 marks "Blocked by"; spex 212), kept after `qa restart`. Untried: a subtask blocked by its own parent (not counted, by the code), the Status dropdown's Done on such a parent (same confirm), a 300-character title on the three-line confirm.
Shift 20261018-000001: a 297-character title on the three-line confirm
(one open subtask, one open blocker), by checkbox at 1680×1005 and by
`j` + space at 800×500: the title line ends in "…" inside the panel at
both, the two lines and three buttons clear; Cancel and Esc change
nothing. Clean.

→ shift 20261018-003001 (by mouse, `:77`): the pane's Status dropdown →
Done on "Water the plants" with an open subtask *and* an open blocker
asks the same confirm as the other routes ("It has 1 open subtask." /
"It's blocked by 1 open TODO.", Cancel / Just this one / Complete all),
writing nothing while it asks. Cancel keeps In progress; Complete all
finishes it and its subtask and leaves the blocker open. No errors.

Shift 20261018-090001 (pass 4 begun, scale): at 1009 rows with the cursor
on row 1003, the pane's Delete then Enter deleted it, the cursor went to
the next row, the pane closed, the scroll held, and the status line said
"Deleted …". Space on a deep row completed it in place. A parent at row
999 with 2 open subtasks: the pane's Complete asked "It has 2 open
subtasks." (Cancel / Just this one / Complete all); Complete all finished
all three, the pill read 2/2, the pane showed Reopen and the History
line, and the scroll held. The same parent's Delete → "It has 2
subtasks." → Delete all removed all three ("Deleted … and 2 subtasks"),
the cursor on the next row in place, the pane closed. No bugs, no log
errors. Mouse only, no pane, cursor on row 1002: TODO menu → Delete TODO
asked (Keep / Delete) and its Delete removed it, the cursor on the next
row in place. Left for pass 4: a confirm answered while another client
writes, and the menu's Complete on a deep parent.
Shift 20261018-092001 (pass 4, by reading while a spex quarter held
`:77`): "a confirm answered while another client writes" is already
covered: P2-04 pass 2 (shift 20261017-042001) drove it, B-319 fixed (a
subtask added mid-Delete moves up), **B-321** open on **Q-055** (Delete
all / Complete all take a subtask added mid-question and miscount it;
same race in `complete_all`). Both confirms read their target once, by
design (`confirm_delete.ex` ~75). Then driven on `:77`: another client
**deleting** the target while the *complete* confirm asks: the confirm
keeps asking over "This TODO is no longer here", and Complete anyway
writes Done and a History line onto the deleted record and says
`Completed "Water the plants"` (**B-397**, S4, open, fix sketched). The
TODO menu's Complete on a deep parent (row 1003 of 1010, reached by the
thumb, opened by a press, mouse only): asked "It has 1 open subtask.",
Complete all finished both, pill 1/1, scroll held, no log errors. Left:
the delete confirm when another client deletes the target first (a
second "Deleted" History line, by reading).
Shift 20261018-095001 (pass 4 finished): B-397 fixed for **both**
confirms (spex 286, mouse: a press on Complete anyway / Delete after
another client deleted the target writes nothing; status line `"X" was
deleted elsewhere`). The delete case was real: the old code logged a
second `Deleted` line (286 red on it). Found replaying it: `x` on the
vanished pane asked about "(no TODO selected)" (**B-398**, S4, fixed the
same shift, spex 287; the TODO menu greys Delete TODO there too).
**C-12 pass 4 is done.** Left: the menu's Open, Edit and Complete rows,
still live on a vanished pane.
Shift 20261018-102001 (the vanished pane's menu rows): Edit (`e` or the
menu) started editing with no editor drawn and swallowed every shortcut
until Esc (**B-399**, S3, fixed, spex 288; the menu greys Edit TODO
there now). Open and Complete stay live on purpose: the cursor resolves
to the neighbour row, which is highlighted, and both act on it, as the
menu's text says. Then the **editor** open on a draft when another
client deletes the TODO: Save and Ctrl+S do nothing and say nothing
(**B-400**, S3, fixed the same shift, spex 289: Save now says `"X" was
deleted elsewhere` and keeps the draft up). Left: the pane's other
mid-edit states (half-typed subtask, picker queries, open lists) when
the TODO vanishes.
### C-13 · Subtasks (§13)
Status: explored twice (pass 2 done; the last leftovers closed shift 20261016-050001: B-265, drags at 300 rows) · Shifts: 20261013-142001 (adds, blank adds, 5+ children), 20261013-144001 (B-053 fix, facets, persistence, completing from list and pane, Esc), 20261013-213001 (parent line: depth, tags beside it, deleted parent, 1000×700), 20261014-045001 (pass 2: cascades, 50+ children, cancelled child, restart, paste, short windows), 20261016-000001 (one-line fields: B-252..B-254) · Bugs: B-053 (S3, fixed: children past the fourth), B-054 (S3, fixed: B-076 piece 3b's delete half, spex 66), B-055 (S3, fixed: B-076 piece 2, spex 63), B-056 (S4, fixed: `j` from a hidden cursor skipped row 1), B-082 (S4, open: a parent's long title runs under its pill; the ↳ badge has no "…"), B-107 (S3, fixed: the wheel pages a long Subtasks list, spex 50), B-108 (S4, fixed: pager reads back then forward, spex 50); Q-029 (cancelled children in the progress)
Shift 20261019-003001 (B-432's lead): the pane's "↳ make subtask of…"
picker, a Done TODO's "+ add a subtask…" and its "New subtask…" each put
an open TODO under a finished parent without a word, where the drag
warns "drop: its parent is done" (Q-040): **Q-074**. Not driven: the New
TODO dialog's "Make subtask of…" field (presumably the same).
Shift 20261016-000001 (qa, beside the lower-half full run): the pane's
"make subtask of…" with a 45-character query (wider than its 260 px):
after Esc, and after Enter picks, the emptied field stayed scrolled and
its hint sat off its left edge; the editor's Tags after a long label was
Entered, the same (**B-252**, S4, fixed; spex 153). A long two-line
paste there showed the flattened query's start, the caret off its right
edge (**B-253**, S4, fixed; spex 154). The subtask field drew a two-line paste's
lines over each other (**B-254**, S4, fixed; spex 155). Untried: the
same paste into the editor's Tags and the dialog's one-line fields.
Shift 20261015-214001 (feature turn, Q-040): a drop onto a Done or
Cancelled row says "drop: its parent is …" before the release (spex 145).
Untried: the note on a narrow row beside the pane, with a long title.
Shift 20261015-200001 (replaying B-241): the strip's long titles now cut
"…and…" with no gap (spex 140). Found **B-244** (S4, open): Enter a
subtask wider than the field and "+ add a subtask…" never shows again on
any TODO until a restart (contrib `handle_put(text)` keeps the old
horizontal scroll; app-side workaround untried). Untried here: the same
on `:parent_pick_field` and the dialog's parent/tag fields.
Shift 20261015-104001: B-196 fixed (spex 114): make subtask of… has its own focus and hint ("enter move under first    esc clear"); pressing from it to New subtask… hands the keyboard over. Still open here: B-195 (trailing space, triage), B-194's 2-px overlap with Delete.
Shift 20261014-183001: U-010's "did the Subtasks list refresh?" check: not reproduced (rows drawn within 0.4 s, three adds, two TODOs); spex 29 now presses the new row straight after Enter. Q-029's count half (B-167): a cancelled child leaves the pill. The tree list is B-165 (four pieces, not started).
Shift 20261014-203001: B-167 finished: spex 95 cancels a child through its pane's Status dropdown and checks the pill and header (and no pill when all are cancelled).
Shift 20261014-215001: B-165 piece 1, the tree flattening (`lib/core/tree.ex`, 14 unit tests: carets, nesting, dimmed parents with hidden counts, loops, depth 10). No UI yet. Once piece 3 lands, test it here: collapse/expand by mouse, search for a child, a "↻" row, an 11-deep chain on `:77`, 300 TODOs with parents.

Shift 20261014-224001: B-165 piece 2a, the store's side: `TodoStore` publishes `expanded` and `rows`, `toggle_expanded/1`, a new subtask opens every row above it (checked by the pane's field on `:77`). The list still draws flat; `visible` switches with piece 3's carets. Piece 3's pane sites and the spex it breaks (66's B-094 scenario) are surveyed in B-165.
Done so far: blank and whitespace-only Enter add nothing (spaces stay in the field, no feedback); shortcut characters, `:`, `?`, emoji and trailing spaces in subtask titles all land intact (trimmed). Deleting a parent orphans the children (B-054). Six children: paging, ticking from the pane (rows hold their place), completing from the list (`is:subtask`, space) updates the parent's progress; `is:subtask`, `has:subtasks`, `is:subtask is:open` right; no `-facet` negation (documented). Children and done state survive `qa restart`. Esc in the field blurs and keeps the draft; a second Esc closes the pane (the draft goes with the TODO, B-044).
Since B-076 piece 1: a child is stored as one `subtask_of` link (no meta key); older meta-only children are migrated at boot, add-only. Pass 2 should check: a migrated child shows its ↳ badge and pill after `qa restart`; a child whose parent was deleted shows as top-level, with no badge.
Since B-076 piece 3a (shift 20261013-223001): the store can complete a subtree, delete one, or delete one TODO and move its children up (unit-tested; no UI until 3b). Once 3b lands, pass 2 should check: complete-all then un-complete the parent (children stay done?), delete-just-this-one on a middle TODO (grandchildren keep their parent), and both after `qa restart`.
3b's delete half landed (shift 20261013-233001; spex 66 drives a middle Just this one, a top Enter and a Delete all). Checked by hand the same shift: the kanban's `x` and the TODO menu's "Delete TODO" route (same confirm, "It has 3 subtasks." with a done child counted), Delete all on that mixed subtree, and the result after `qa restart`. Still to check: a cancelled child in the subtree; Just this one followed by `qa restart`.
3b's complete half landed (shift 20261014-001001; spex 67 drives space + Complete all, the pane's Complete + Just this one + reopen, and the list checkbox with Esc, Cancel, Enter and a leaf). Checked by hand: the TODO menu's Complete / reopen, a panel click, `j x n space` under the dialog, a scrim click, the board's checkbox + Enter. Still to check: complete-all then reopen the parent (children stay done), ticking a subtask row that has open children of its own, and the Status dropdown / `>` / drag into Done (they don't ask: Q-023).
Piece 4a, detach, landed (shift 20261014-005001; spex 63's second scenario presses the × on "↳ parent" and checks storage and history). Checked by hand: a child opened from its row, ×, badge and parent count gone; a middle TODO detached keeps its own child, and both survive `qa restart` (no re-attach at boot). Still to check: a misclick risk (the × sits right after the parent label, no confirm: history keeps the old parent, and 4b's picker will be the way back).
Shift 20261014-040001 applied Q-015's hint: the empty subtask field reads "+ add a subtask…" (contrib `placeholder:`), gone while typing, back after Enter; spex 29's new scenario. The focused caret draws over the hint's "+" (cosmetic, contrib).
Pass 2, shift 20261014-045001, all through the UI on a three-level tree: a subtask row with open children of its own asks (Complete all completes it and its two, "Completed "X" and 2 subtasks"); reopening that child, or the top parent after its Complete all, leaves the children done (history shows both lines). A child ticked in the list with the parent's pane closed: the parent reads 1/3 when reopened. 52-53 children: "0/52" pill, ticking on page 2 holds the window, an add jumps to the last page, the wheel now moves the window (B-107) and the pager reads back-then-forward (B-108). Delete with a cancelled child: "It has 4 subtasks." (descendants) beside "0 of 3 done" (direct children) and the cancelled child counted in the total: Q-029. Just this one on the top: children top-level, the grandchild keeps its parent, all of it after `qa restart` (no re-attach). Paste of two lines into the subtask field joins them with a space; a 320-character title elides with "…" and focus stays. 800×500 hides the section ("52 subtasks hidden: window too short"); 1100×720 shows four rows, pager and field above the buttons.
Not yet: keyboard-only subtasks (no route at all; Q-021 option 2 covers it), a failed add (store error) surfacing (not forceable from the UI).
Shift 20261014-212001: Q-023 built (B-171): the Status dropdown, `>` and a drop into Done ask like Complete; spex 97. Checked by hand: the drag + Cancel on `:77`. Still to check: `>` in the **list** view on a Blocked parent, the TODO menu has no `< >` rows (so no route there), and a Done chosen while the subtask field holds a draft.
Shift 20261014-233001: B-165 piece 3a, the list draws the tree (carets, indent, dimmed parents, "N subtasks hidden"); spex 99. Checked by hand: caret shut/open by mouse, a search for a child, a press in a childless row's caret slot opens the row. Still to check: an 11-deep chain on `:77` ("N more levels"), 300 TODOs with parents (scroll, then a caret press), a caret press with the editor dirty or a subtask draft, `j`/`k` over an open parent, Q-036's search opening once 3b lands. A "↻" row can't be made through the app (both write paths refuse a loop).
Shift 20261015-003001: B-165 piece 3b, Q-036's search opening (spex 99 scenario 3). Checked by hand: a matching parent opens to its matching subtask with "1 subtask hidden"; its caret shows the rest dimmed and is kept after ×; a parent opened before the search still shows only the match; a matching parent whose subtasks all miss gets ▸. Still to check: a cursor on a dimmed parent as a search starts, a 300-TODO search with many parents, typing more letters after a caret press mid-search (the press is kept until the search is empty).
Shift 20261015-015001: Q-025 piece a, the pane's **New subtask…** button (spex 101). Checked by hand: button → "New subtask ↳ parent ×" dialog, Enter creates under the opened parent; Esc parks the draft with its parent (toolbar New TODO reopens it as a subtask); × → top-level, typing goes on. Also by hand: from a child (the grandchild nests, "Created as a subtask" in its history), 1100×720 (button above the action row, fits), a 130-character parent (ellipsised beside the heading, × inside the panel). A filter that hides the new child lost the "hidden by" note, and a parent deleted by a second client stayed named in the open dialog (both fixed the same shift, spex 101). Still to check: a parent renamed by a second client while the dialog is open, a parked subtask draft whose parent is then completed, keyboard reach (no key or TODO menu row yet: low priority, U-009).
Shift 20261015-022001 (qa): "a caret press with the editor dirty": the caret turned but blurred the editor, so typing and Ctrl+S went nowhere, and a half-typed subtask's keyboard went to the list (B-181, fixed: `ViewStore.keep_typing/0`, spex 102). The list checkbox mid-edit does the same (B-182, open, one-line fix in the entry). Still to check: an 11-deep chain, 300 TODOs with parents then a caret press, `j`/`k` over an open parent, the scrollbar pressed mid-edit (same blur?), the board's checkbox mid-edit.
Shift 20261015-025001 (qa + feature): B-182 fixed (the list's and the board's checkbox mid-edit; spex 102 scenarios 3-4); a tick that opens "Complete this TODO?" mid-edit hands the keyboard back after both Esc and Enter (by hand). The scrollbar pressed mid-edit blurred the editor too: **B-183**, fixed (thumb and track presses; spex 102 scenario 5). The blank list area under the rows does it too: **B-184**, open. Feature: Q-025 piece b0 (`parent_candidates/4` for a TODO not made yet), plan for b1 in B-076. Still to check: an 11-deep chain, 300 TODOs with parents then a caret press, `j`/`k` over an open parent, other presses that open nothing mid-edit (the "N subtasks hidden" note, the pane's own blank areas).
Shift 20261015-031001 (qa): B-184 fixed (a press on the blank list under the rows, or in a gap between rows, keeps the editor typing: the list's background rect hears it; spex 102 scenario 6). Probed blank presses across the window mid-edit: the details pane's own blanks were already fine; the status bar and the tools bar's far end were deaf too (**B-185**, both fixed, spex 102 scenario 8); the title band (y≈30) is still deaf (B-185 left: root scene). `j`/`k` over an open parent walk the drawn tree and skip a shut one's children (right); shutting a parent with the highlight on its child threw the highlight to the next unrelated row (**B-186**, fixed: it goes to the parent; spex 102 scenario 7). Still to check: an 11-deep chain, 300 TODOs with parents then a caret press, a caret shut on a grandchild's highlight two levels up (should land on the shut one), the "N subtasks hidden" note pressed mid-edit.
Shift 20261015-033001 (qa): the owed full spex run (100/100), then B-185's title band fixed: the root scene's window-wide background hears any press no layer claims and hands the keyboard back (spex 102 scenario 8 now presses the title band too). So every bare chrome press mid-edit is covered; the "N subtasks hidden" note is drawn in the list, over its background, so it should be too (not tried by hand). Still to check: an 11-deep chain, 300 TODOs with parents then a caret press, a caret shut on a grandchild's highlight two levels up.
Shift 20261015-050001 (feature): Q-025 piece c, the pane's "↳ make subtask of…" field right of New subtask… (spex 104): 3+ letters list up to four candidates above it; a press or Enter moves the open TODO under one; `set_parent/2` now opens the new parent in the same publish (the list used to call the moved TODO "no longer visible"). Checked by hand: a top-level TODO moved, a loop query ("old id" in its parent's pane: "No TODO matches"), Esc. Found B-191 (no field under ~1230 px wide). Still to check: hostile input in the field, a child moved between parents (unit-tested only), a parent deleted while listed, focus after a mouse pick (the press blurs the field: is that right here?), 300 TODOs, a query left typed when the pane loses focus.
Shift 20261015-054001 (qa): the owed full spex run (102/102), then B-191 fixed: in a pane 470-590 px wide (1100×720 gives 530) "↳ make subtask of…" sits right of the subtask rows, level with the first, its candidates opening under it (spex 105, by hand at 1100×720). Still to check: the narrow place with 4+ subtasks drawn (rows and pager beside the field) and with 4 candidates over New subtask… (a press in a 2-px row gap reaches the button), 1000×1000, hostile input, a parent deleted while listed, 300 TODOs, a query left typed when the pane loses focus.
Shift 20261015-061001 (feature): Q-025 piece d, drag a list row onto another (spex 106): past 8 px the held row dims and the row under the pointer is outlined ("drop to make it a subtask", or amber with why not); the release moves it through `set_parent/2`; a press let go in place is still the click (rows now open on **release**, as board cards do). Checked by hand: a top-level drop, the parent dragged onto its own subtask (refused, status line), a click still opening. Still to check: a drag after scrolling (300 TODOs), the wheel turned mid-drag, a drop while the pane holds a subtask draft or a dirty editor ("editing in progress"), a drag with the pane open (narrower list), a drag onto a "↻" leaf or a dimmed context row, a press released over the checkbox/caret of another row, a drop that the filter then hides, plus piece c's leftovers above.
Shift 20261015-084001 (feature): piece d's edge auto-scroll (spex 109): a held row within 40 px of the list's top or bottom edge, or past it, pulls the list (6-30 px per 40 ms tick), only toward the edge the pointer moved to; the outline follows the rows. Checked by hand: 39 rows scrolled to the end, a row parked at the top edge slid the list to Bulk row 001 and dropped there. Still to check: 300 rows (speed: ~750 px/s at most, a long trip), the pull with the pane open (narrower list), the pointer past the pane's bottom (over the status bar), a snapshot arriving mid-pull, plus the leftovers in the line above.
Shift 20261015-064001 (qa): piece d's leftovers. The wheel turned mid-drag slid the rows but left the outline on the old row, and the release dropped onto another (**B-192**, fixed, spex 106 scenario 4). A drop refused for a half-typed subtask (or a dirty editor) left the field deaf, the next keys lost (**B-193**, fixed: a drag's release hands the keyboard back; spex 106 scenario 5). Checked by hand, all right: a drop after scrolling 10 rows with a cursor set holds the list's place (with a nil cursor the requery puts the highlight on row 1 and the list jumps to its top: B-180's family); the dirty editor's refused drop then typing + Ctrl+S saved; a release over another row's checkbox drops and ticks nothing; a drop onto the TODO open in the pane updates its Subtasks at once; a release over the details pane cancels silently; the open TODO dragged under another while its editor is open but clean: the drop goes through, the editor keeps the keyboard, and a Save after it keeps the new parent (history shows both lines, `…-065253-clean-editor-drop.png`); a drop onto a Done TODO is allowed (Q-040), and Filter → Active then draws the done parent dimmed with its open child. Still to check: a "↻" leaf as a target (can't be made through the app), Esc / auto-scroll (not built), a press then the wheel without moving (opens the pressed row, now maybe off screen), plus piece c's leftovers (narrow place with 4+ subtasks, hostile input, a parent deleted while listed).
Shift 20261015-072001 (qa): piece c's leftovers in "↳ make subtask of…". Shortcut characters (`n?x e/jk <>`) all land in the field; Enter on "No TODO matches" does nothing; a candidate deleted by a second client leaves the box at once ("No TODO matches"); a query left typed when a pane press blurs the field keeps its box, and a press on a row still moves the TODO. Found: at 1100×720 four candidates cover New subtask…, and a press between two rows opened the New subtask dialog (**B-194**, fixed, spex 105 scenario 2); a two-line paste overprinted in the field (**B-197**, fixed, spex 104 scenario 4); "cob " (trailing space) matches nothing (**B-195**, S4 triage); the status bar hints "enter add" there (**B-196**, S4 open). Twin in the dialog: a press on the candidate column's heading closes the whole dialog and loses the query (**B-198**, fixed, spex 103's last scenario). Still to check: the box's 2-px overlap of Delete (B-194 "Left"), the `[[` picker's box for the same fall-through (its background has no `input:` either; under it is the editor panel, which keeps typing, so probably fine), 300 TODOs, a press then the wheel without moving (piece d).
Shift 20261015-093001 (feature): piece d's Esc (spex 110): Esc mid-drag cancels it (outline and dimming go, an edge pull stops, the release moves and opens nothing) and does nothing else: the open pane stays, the next Esc closes it. The pane captures `:key` for the life of a live drag, so other keys (bar Shift) are swallowed until the release. Checked by hand: with the pane open; at 69 rows mid-pull; from a focused search (the press already leaves the search for the list, as every list press does; not new); with the editor's title dirty (" now"), drag, Esc, release, then `!` and Ctrl+S saved "Water the plants now!" and wrote no link; a parent held over its own subtask (amber), Esc, release: the outline went and no "Can't move" line showed (`…/shots/20261015-094043-amber.png` → `…-094044-amber-esc.png`). Still to check: holding Esc (repeats after the cancel reach the root; `:escape` isn't a repeat command, so likely nothing), plus the leftovers above.
Shift 20261015-074001 (feature): B-165 piece 4, the tree's keys (spex 108): → / `l` opens the parent under the highlight, ← / `h` shuts it or climbs from a subtask to its parent (with the pane open, the parent opens too); `j` steps over a shut parent's subtasks. List mode only: the board keeps h/l. Checked by hand on `:77`, no errors. Still to check (keyboard, low priority): ← on a dimmed context parent during a search, ← with unsaved pane text (status line), → / ← on a "↻" row's TODO, a held ← (acts once).
Shift 20261015-102001 (qa, pass 2 at depth and scale): an 11-deep chain on `:77` draws ten levels, the tenth with no caret and "2 more levels"; a press on the note opens it, and its pane lists the eleventh, which opens with no row highlighted. Beside the pane the note was cut to "2 more leve…" (**B-204**, S4, fixed, spex 112). 300 rows with three parents: the wheel to row 151, a caret press opens Bulk row 152 in place (no jump); shutting it with its child's pane open keeps the pane and highlights nothing (Q-027). A search over the subtasks, then its ×, threw the highlight from a now-hidden subtask to an unrelated row 140 rows down (**B-205**, S3, fixed: it goes to the nearest drawn ancestor, as B-186's shut; spex 113). During a search a dimmed parent's caret toggles all subtasks / matches only (the documented limit). Still to check: the cursor off screen after a resize (1680→1000×700 left the highlighted Deep 09 below the fold: C-15, not filed), a "↻" row (can't be made through the app), the note pressed mid-edit (switch guard, should be fine).
Shift 20261015-111002 (qa): the owed full spex run (112/112), then B-194's leftover fixed (the "make subtask of…" box's foot 4→2 px, so four rows under the field end above Delete; spex 115) and B-203's "make subtask of… through a resize": a resize that changed the pane's width emptied the field while its candidates stayed up (**B-206**, S3, fixed: `parent_field_text`, spex 116). Still to check: the viewer's subtask field through a resize (fixed 240-px frame: probably safe, not tried), the `[[` box near the editor's buttons in a short window (its `fit` allows it to reach `h - 6`), B-195.
Shift 20261015-114001 (qa): C-13's resize leftovers. The viewer's subtask field through 1680→1100×720 keeps its text, caret and focus, and Enter adds (fine); at 800×500 the section hides but the field keeps the keyboard unseen, typing landing in it (**B-208**, S4 triage: nothing is lost). The `[[` box in a short editor (800×500) reaches over Cancel and Save, and a press on its foot pressed Cancel, draft gone (**B-209**, S3, fixed: the box's background holds presses; spex 117). Also found: at one line of room the viewer's description showed only "+ 2 more lines" (**B-207**, S4, fixed: first line + "… +N more line"; spex 118); a click under a wrapped description's text puts the caret at the start of the last row (**B-210**, S3, upstream contrib, patch in `qa/patches/`). Still to check: B-195 (triage), Save/Cancel hidden under the open `[[` box in a short window (Ctrl+S works).
Shift 20261015-151001 (qa, pass-2 leftovers): a parked "New subtask" draft whose parent is then completed reopens still headed "↳ <parent>" (allowed, as Q-040's drop); once the parent is deleted it reopens as a plain New TODO with its title kept (right). A search ("cactus") started with the highlight on a parent that only shows as dimmed context keeps the highlight there (visible, so fine); its caret mid-search shows every subtask dimmed and survives more typing and Backspace. A press, the wheel, then a release in place opens the **pressed** row and scrolls back to it (its intent; not filed). Under Title A-Z subtasks keep creation order ("Water the fern, Water the cactus, Mist the orchid"): U-010's stated default, asked as **Q-041**. B-195 was already fixed (STATE was stale). Still to check: a held Esc mid-drag, a "↻" row (can't be made through the app).
Shift 20261015-172001 (qa, C-12/C-13 confirm leftovers): `>` in the **list** view on a Blocked parent with an open subtask asks "Complete this TODO?" (Esc keeps Blocked; Enter is Just this one, "1 subtask still open"); `<` from Done goes back to Blocked. Status → Done with a half-typed subtask asks and keeps the draft, but after Esc (or any pick, or Complete → Cancel) the keyboard was on the list: **B-230** (S2, fixed; spex 135). A "make subtask of…" query did the same through a Status pick (**B-231**, S3, fixed; spex 135). Checked by hand after the fixes: the Priority list over a subtask draft hands it back (P3 written, "Priority" filed); the TODO menu's icon never takes the draft's keyboard, and Esc closes only the menu. Still to check: a held Esc mid-drag, a "↻" row (can't be made through the app).
Shift 20261015-202001 (qa): after a subtask wider than the field was
Entered, "+ add a subtask…" drew blank on every TODO (**B-244**, S4,
fixed app-side: clearing a field also sends `{:update_settings, %{}}`,
which clamps contrib's stale scroll; spex 143; contrib patch in the
entry, `upstream`). Its twin in the New TODO dialog: the Tags field lost
its caret after a long tag was added (**B-245**, S4, fixed the same way;
spex 143 scenario 2). Only the pane's two fields draw contrib placeholders.
Shift 20261015-204001 (feature, Q-041): the list's subtask rows now follow
the Sort box, each level on its own, creation order breaking ties, done
last under Priority/Due (**B-246**; `Core.Tree.rows/4` `sort:`; units in
`tree_test.exs`, spex 144). The pane's Subtasks list stays in creation
order (B-053), asked as **Q-044**. Still to check by hand on `:77`: a
sort change with the cursor on a subtask under a shut caret, and ticking
a subtask in the list under Priority (its row moves to the end of its
siblings, as at top level).
Shift 20261016-035001 (qa, C-13 pass 2 leftovers): checked fine by hand:
a sort change (Default → Priority) with the pane open on a subtask under a
shut caret keeps the cursor on it, and reopening the caret shows the
subtasks in priority order with the highlight back on it; ticking a
subtask's checkbox under Priority moves it to the end of its siblings
(cursor follows, counter 1/3); at 300 rows with a 20-subtask parent, a
checkbox tick and a caret shut after the wheel keep the list's place, the
pane's Complete follows the row to the done group, a double press on
Reopen writes one history line, and Title Z-A with the pane open follows
the open subtask (Q-037). Found: `j`/`k` from an open subtask its parent's
caret hid jumped to row 1 and swapped the pane (**B-264**, S3, fixed:
`Core.Cursor.hidden_under/3` + `move/4`; spex 167). After the fix, an
11-deep chain: Level 10 opened from Level 9's pane (behind "2 more
levels"), `j` went to the row after Level 9 (`…/shots/20261016-040320-l10-j.png`).
Still to check: `←` from that hidden subtask (does nothing; could climb),
a drag after the wheel at 300 rows with parents.
Shift 20261016-050001 (qa, C-13's last leftovers): `←`/`h` from that
hidden open subtask did nothing (**B-265**, S4, fixed: climbs onto the
shut row, pane following; spex 169). At 300 rows (Title A-Z, Bulk row 150
open over 151-155), by hand: after the wheel, a row dropped onto a subtask
row lands under it ("Moved … under \"Bulk row 153\""); a wheel turned
*mid-drag* moves the outline with the rows and the drop lands on the
outlined row; the edge auto-scroll then a drop mid-list lands on the
outlined row; a parent dropped onto its own subtask is amber, moves
nothing, and says "Can't move … under its own subtask …". A drop whose row
leaves from above the viewport shifts the rows up one (the moved row ends
under the pointer): judged fine. C-13 has no leftovers now.
Shift 20261018-111001 (qa, the vanish family B-397..B-402 on drags): a
row held in a drag when another client deletes its TODO went on dragging
nothing, silently, and a press in waiting opened the deleted TODO on its
release (**B-403**, S4, fixed, spex 291); the board's card drag wrote the
drop column's status onto the deleted record (**B-404**, S4, fixed, spex
292). The calendar has no drag. Untried: the *target* row deleted at the
very moment of the release (the release recomputes it from the snapshot,
so by reading it is safe), and a held parent whose subtask is deleted.
"+ blocked by…" half-typed, then the TODO deleted elsewhere: clean by hand.
Shift 20261018-113001 (qa): another client's write sliding the rows under
a held row's still pointer (a TODO added above, or one above deleted):
the outline and its note rode away with their row while the release
dropped onto the row under the pointer (**B-405**, S3, fixed, spex 293;
B-192's shape for a snapshot). Both directions replayed by hand. Untried:
a write that re-sorts the *held* row itself away from the pointer, and
a slide during an edge pull.
Shift 20261018-120001 (qa): those two are clean by reading (retarget and
the release both read the row under the pointer; an edge tick retargets
on its own scroll). The same handler's **chase** was not: with the pane
open, a write re-sorting the open TODO off screen scrolled the list after
it from under a held row; the outline went off with its row and the
release dropped nothing (**B-406**, S3, fixed, spex 294). Untried: the
chase during a scrollbar-thumb drag (cosmetic, the next move corrects
it); the board's twin (a card's target is a column: none expected).
Shift 20261018-140001 (qa): the scrollbar-thumb chase was not cosmetic
only: a still release (the button alone, as GLFW sends it) left the list
chased, so the next press hit a deep row (**B-409**, S4, fixed, spex 296).
`Probes.mouse_up/2` sends a move first, which hid it: for a still release
send the button through `ScenicMcp.Tools.driver_state/0`. Untried: a
content-height change (another client adds rows) mid-hold re-scales the
drag's track-to-content ratio, so the next move jumps by delta × the
change (cosmetic); the board's twin.
- [x] Add, complete, open a child, more than 4 children, deleting a parent,
      `has:subtasks` and `is:subtask`, blank adds. Failed adds: not forced.

### C-14 · Help, status bar and app shell (§1, §18, §19)
Status: explored (first pass, shift 20261017-030001, beside the full
run's upper half) · Shifts: 20261017-030001 · Bugs: B-314 (S4, fixed:
the Help panel ran off a 500-px window; spex 209), B-315 (S4, fixed:
README's key table had no `c`), B-316 (S4, open: Esc on the calendar does
nothing, though Help's `esc` says "Back"; patch in the entry)
- [x] Does Help cover every key that works? It lists the root keymap
      only (21 lines, from `Commands`); context keys (Ctrl+S, Ctrl+Enter,
      Tab in dialogs, field keys) are the status bar's hints, query syntax
      the search popup's. Not filed: by design so far.
- [x] Help over another dialog: only reachable through B-311 (a press on
      the `?` icon through the New TODO scrim closes the dialog and opens
      the menu); the draft is parked and comes back whole on `n`.
- [x] Status bar: `last_error` and long text are C-17's ground (B-294,
      B-104, B-222, B-298); not repeated.
- [x] Boot "database is locked": absent from the last 12 spex logs and
      both app logs (gone since the memex boots without its agents).
- Still to try: Help at 800 px wide (the menubar is past the edge under
  ≈950 px, Q-009, so only `qa eval` opens it there); the title bar and
  window close (`on_close: :stop_system`); `bin/todome --help` by
  reading the script only (never run it: it is the dev build).

### C-15 · Resize and layout (§21)
Status: later (U-004) · Shifts: 20261015-124001 (B-043 only, the toolbar), 20261017-033001 (1000×1000 pass), 20261017-040001 (B-317 fix) · Bugs: B-043 (S3, fixed shift 20261015-124001 per Q-009: the toolbar now squeezes search, then Filter/Sort, and fits to ≈960 px; spex 123), B-317 (S3, fixed shift 20261017-040001: the field takes its own row above the foot under 1060 px when History fits; spex 183), B-318 (S3, fixed shift 20261017-040001: a shrink that parks the focused field now names what Enter links; spex 210)

Shift 20261015-124001: the toolbar at 1000 and 960 (every control and
menu icon inside, Sort's list full width, Help's menu right-aligned by
contrib), typing in the search through a resize either way. Still to do
for C-15: the dialog and details pane at 960×700 and below (B-025 is
the dialog's 500-px height), and every item below.
Shift 20261017-033001 (beside the full run's lower half): at 1000×1000
list, pane, editor, New TODO dialog, board and calendar all fit; the
pane's foot has no "+ blocked by…" (**B-317**, S3, open); board titles
squeeze to "Pay the e…" (B-301's family). **1920×1080 can't be checked
here:** `qa resize` only sends a reshape, and the QA window is fixed at
1680×1005 (`config/test.exs` `test_window_size`, which the spex rely on),
so a bigger size is drawn but cut by the window. 1205×700 is clean
(pane with "history hidden: window too short" and "+ blocked by…",
editor, dialog centred; shots `…/20261017-03550[5-9]*`, `…-035512-*`).
Still to do: the gestures below.
Shift 20261017-040001: B-317 fixed (the field's own row above the foot,
History down to 2 lines there). Left: a narrow **and** short window
(under ≈1060 wide and ≈788 tall) still has no "+ blocked by…", as it has
no subtasks; not filed, same rule as B-191. A shrink into that size
with a query typed left Enter linking an unseen TODO (**B-318**, fixed:
the note line names it, as B-213). Text and focus survive a resize that
moves the field from the foot to its own row (checked by hand).
Shift 20261018-143001 (the core at **1366×768**, the commonest laptop
screen, untried before): list, toolbar, pane, editor fit; the viewer's
description box was one line ("… +3 more lines") over ~100 px of empty
pane, as in every window 678-787 tall (**B-410**, S4, spex 297). The
toolbar keeps its 1680 layout (search ~260 px, ~150 px free at the right):
not filed. After the fix, by mouse at 1366×768: the New TODO dialog
fits (Similar beside it); the pane's Due picker opens downward clear of
"+ add a subtask…", a pick stores 2026-10-23 (tile, chip, row cue
follow); the Status list fits, Blocked stored; "+ blocked by…" typed +
Enter links, the "Blocked by" line sits at the taller box's foot and its
× removes the link. No log errors. Left at 1366×768: Priority list,
Planned picker, a 5+ subtask pager, "Linked from", the editor's label
band and `[[` picker, the board and calendar.
Shift 20261018-145001 (the rest of the core at 1366×768, by mouse):
the Priority list opens down to y≈657, its last row (P89) just above
"+ add a subtask…", and a press on P89 stores 89 (row chip follows); the
Planned picker opens clear of the subtask field, Oct 31 stores
`planned_date` (tile, chip, row cue follow); six subtasks typed + Enter
page as 4 + "+ 2 more" / "2 earlier", the link tight above the field but
unclipped, and both presses page; "Blocked by" (with ×) and "Linked
from" sit together at the taller box's foot and the name opens its TODO;
the editor's `[[` picker (under Tags) and the dialog's (right of the
dialog, ending at x≈1353) fit, a click stores `[Title](memex://uuid)`;
the editor's label band fits; an editor draft survives New TODO opened
and created over it. No log errors, nothing filed (`home, garden` as one
label is Q-004's answer). Then P2-04 / P2-01 on those writes at 1366×768:
the board puts the waiting cobalt in Blocked (counts sum to 16; Untriaged
by priority then newest, DEVIATIONS 2026-10-15), the calendar dots the
15th/23rd/31st and the 31st's panel lists cobalt "planned"; after `qa
restart` P89, planned, labels, both links, 6 subtasks and History's
Blocked by / Planned / Priority lines are all back. Clean.
P2-05 at 1366×768 (`qa bulk 300`): a wheel scroll then a press opens the
row under the pointer (Bulk row 017), the thumb dragged to the foot then
a press opens Bulk row 300, a scrolled row's checkbox stores done with
the highlight and scroll kept. Clean.
- [x] Use `qa resize` at 800×500 (earlier shifts), 1000×1000, 1205×700
      (shift 20261017-033001) and ~~1920×1080~~ (not possible in this
      harness). Check every view and every dialog at each size.
- [ ] Resize during an edit, with a dropdown open, mid-drag, with the date
      popup open. **Mid-drag (list row) done** shift 20261018-151001: a
      shrink that put the cursor's row below the foot scrolled the list
      from under the held row and the drop missed: **B-411** (S3, fixed,
      spex 298). Still to drive: a shrink with the thumb held (same
      `held?`, read only), a board card drag, a toolbar list open, the
      Priority list and Planned popup. **Driven clean** the same shift:
      the pane's Status list open through 1680×1005 → 1000×700 follows the
      pane and its "Blocked" press stores `blocked`
      (`…153053-s279_status_open_after_shrink.png`); the Due calendar
      open through 1000×700 → 1680×1005 follows the pane and its 23rd
      stores `2026-10-23` (`…153106-s279_due_open_after_grow.png`). No
      log errors.

## Pass 2: across features (start when every pass-1 charter is at least `explored`)

### P2-01 · Persistence
Every mutation, then `qa restart`, then check that it is all still there. A
second memex client writing while the app is open (§22).
Status: explored three times (core; pass 3 shift 20261019-005001, shutdown) · Shifts: 20261014-091001, 20261015-151001, 20261017-104001 (pass 2), 20261019-005001 (pass 3), 20261019-021001 (pass 3 leftovers) · Bugs: B-434 (S3, blocked on Q-075), B-435 (S3, fixed, spex 314), B-436 (S2, fixed, spex 315), B-437 (S3, fixed, spex 316), B-438 (S3, fixed, spex 317), B-127 (S2, fixed:
the editor's Save reverted another client's description and labels; spex 78).
Done, all by mouse, each then `qa restart` and a `qa todos` diff (identical):
create (dialog), title + description (editor), priority and status (pane
dropdowns), subtask add, complete (list checkbox), delete (pane + confirm),
a label (editor), a due date (picker); history lines and the subtask link
survive too. Second client (`TodoMe.Memex.TODOs` / `Memelex.My.Wiki` on the
app node): priority and status writes show live on the card and survive a
later Save; description and label writes mid-edit were undone by Save
(B-127, fixed). Not yet: planned date and reparent/detach after restart
(C-13 pass 2 did detach), an external write while the New TODO dialog is
open, external delete (B-041, upstream).
Shift 20261015-151001: a planned date (pane picker) and a reparent (row drag) survive `qa restart`, history lines included (`qa eval` snapshot diff: identical). A second client renaming a TODO shown in the New TODO dialog's similar list, and creating another that matches, updates the list live; the title field keeps its text and keyboard. Only B-041 (external delete, upstream) is left here.

Shift 20261017-104001 (pass 2: what was built since pass 1), by mouse and
real keys, `qa/patches/persist_snapshot.exs` before and after `qa restart`
(every TODO's status, meta, tags, data, links by title, deleted?, history
without times): **identical** both times. Covered: two subtasks typed in
the pane (one titled `Sub A ünïcode`); Delete → **Just this one** (both
children move to top level, kept after restart); two subtasks then
Complete → **Complete all** (all three done); two "+ blocked by…" links
(Enter on the first candidate) and one removed by its × (only the other
kept, "waiting on 1"); editor: a label `café☕` added, a new label `zap`
removed by its chip × (stays gone), a `[[cobalt` link picked into the
description (the target's backlink survives). Then Delete → **Delete all**
on a parent with a subtask: both stay gone after restart. A second
client, mid-edit: a `blocked_by` link added while the editor is open shows
"waiting on 1" live and survives Save; a link removed mid-edit is not
resurrected by Save; a description rewritten while "+ add a subtask…"
holds typed text keeps the text, and Enter makes the subtask. After a
restart the list opens on Top priority, sort Default: TodoStore's boot
default; only the time zone persists, on "Save Settings as Default"
(`settings_file.ex`; PR-TID-05 says preferences are Absent). Not filed: a
New TODO draft parked with Esc doesn't survive a restart (drafts are
component-local by AGENTS.md). Left: B-041 (external delete, upstream).

Shift 20261019-005001 (pass 3: shutdown). New `qa close` (`qa/lib/xclose.py`)
sends the window's × (`WM_DELETE_WINDOW`), the real `on_close:
:stop_system` path. **A close with typed text in the details editor or the
New TODO dialog quits at once and the draft is gone: B-434 (S3), Q-075.**
Clean: a write made at a person's pace before the close is stored: a list
checkbox then × 150 ms later at 1009 TODOs; "Complete all" on a parent with
40 subtasks (1049 TODOs) then × 300 ms later (all 41 done; at 0-60 ms the
press itself is lost, nothing half-written); Ctrl+S in the editor then ×
150 ms later (saved). × with the delete confirm up deletes nothing.
`Process.exit(:kill)` on TodoStore mid-edit: the supervisor restarts it,
the editor keeps its draft, Save and a checkbox write; the filter falls
back to Top priority (in-memory, expected after a crash). On ViewStore:
the New TODO dialog closes and its parked draft is gone (needs a crash
first; not filed). A parent with 105 subtasks: the "0/105" counter fits
beside P1 with the pane shut and open; the pane pages them ("+ 101 more").
A write the memex refuses (another program holding its write lock:
`MemexSeeder.hold_write_lock_as_another_client!/0`, or `BEGIN EXCLUSIVE`
from python on `/tmp/todome_test_memex/wiki.db`): refused cleanly, box
stays clear, but the status bar drew the SQL as a cut-off second line:
**B-435** (S3, fixed, spex 314). The editor's Save under the lock is
refused and **closes the editor, losing the edit: B-436** (S2, open,
sketch in the entry). Creates wait the lock out and land (the dialog's
Create, "+ add a subtask…"). The pane's Status dropdown under the lock:
refused, the box still reads "In progress", the error one line (clean).
Not tried under the lock: Priority/date writes, "+ blocked by…", the
delete confirm, a drag (`qa/patches/busy_lock.py N &`).
Left: whatever Q-075 decides (a spex driving `qa close` must restart the
app, so it can't be an ordinary spex: drive the `on_close` callback).

Shift 20261019-011001 (pass 3, during the full run's lower-b quarter):
**B-436 fixed** (spex 315, `2b153d1`): the editor's Save now waits for the
store's `last_write` ack, so a Save the busy memex refuses keeps the editor
and its draft, by Ctrl+S and by the Save button; the same gesture after the
lock stores it. Still not tried under the lock: Priority/date writes,
"+ blocked by…", the delete confirm, a drag, and an editor Save **while the
lock is held for under 2 s** (the write waits it out: the editor should
close once it lands, a beat late).

Shift 20261019-014001 (pass 3, during the full run's lower-a quarter), by
reading the store's write path for the leftovers: Priority/date writes,
"+ blocked by…", the delete confirm and a drag all go through `write/4` and
are refused cleanly (nothing half-written: `each_write` stops at the first
refusal). But every gesture that names its own success on the status bar
("No longer blocked by …", "Now blocked by …", "Deleted …", "Completed …",
"Moved … under …") says it at once, and a **second** refusal in the same
words was never published, so that line stood its full 4 s: **B-437**
(S3, **fixed**, spex 316, `a381f00`). Still not tried by hand under the lock: the date picker,
the Priority dropdown, and an editor Save under a lock held < 2 s.

Shift 20261019-021001 (pass 3's last leftovers, during the full run's
upper-a quarter): **a date picked while the memex is busy stayed on the
Due button after the refusal** (the picker's own state; the pane's graph
data never changed, so Scenic sent it nothing): **B-438** (S3, **fixed**,
spex 317, `0c4d355`). An editor Save under a lock held 1.2 s waits it out:
the editor closes ~0.8 s late, the rename and its history line stored,
no error (clean). The Priority and Status dropdowns are drawn by the pane
from the snapshot, so a refusal leaves the stored value (by reading;
Status driven in shift 20261019-005001). **Pass 3 under the lock is done.**
Left: Q-075 (B-434), B-041 (upstream); a refused Clear on a dated TODO
and a refused Planned pick take B-438's path but were not driven.

Shift 20261019-044001 (after the full run's lower-b quarter), by mouse on
`:77` under `qa/patches/busy_lock.py 9`: **a refused Clear** on "Pay the
electricity bill" (due Oct 24): "! Database busy", the Due button back on
"Oct 24, 2026", `due_date` still stored; **a refused Planned pick** (Oct
20 shown at once, then back to "Planned", nothing stored). No log errors.
Clean: B-438's path covers both. **Pass 3 complete.** Left only Q-075
(B-434) and B-041 (upstream).

### P2-02 · Keyboard only
Complete every user story in `USER_STORIES.md` without the mouse. Note every
dead end.
Shift 20261014-051001, the core loop keyboard only: n → title (hostile
characters, ☕) → Tab description (Shift+Enter) → Tab tag + Enter → Tab
Priority / Status (Down, Enter) → Shift+Tab, Enter creates; `j j Enter`,
`e`, End + type, Tab, Ctrl+S, `>`, Esc, space, `qa restart` (all kept), `/`
search + Enter, `x`, Enter deletes. Dead ends: Due (B-111, upstream picker
has no keys; Q-007's ruling), Ctrl+Home/End (B-110). After a create the
cursor stays where it was (USER_STORIES S2 asks for that).
Shift 20261018-204001 (B-356's lead, the list's keys after the pane
shuts on a TODO a search hid): **B-425** (S3, fixed, spex 308): no row
lit, but space, `<>`, Enter, `x` and `e` acted on the hidden TODO and the
hints offered them; now they act on nothing (the TODO menu greys them
too) until `j`/`k` step onto a row. Also by hand: a cursor a shut caret
hides (open "Kid row", press Water's caret, ×): space and Enter do
nothing, `←` climbs onto Water (B-265). Left: Filter-preset hiding (same
`visible` path), Page Down/Home from such a cursor.
Shift 20261018-211001, by reading: both closed. A Filter preset hides
through the same `visible` list `unseen?/1` reads; Page Down/Up, Home
and End from a cursor the list doesn't draw land on the first (End: the
last) row, as `j` does (`Cursor.move/3`'s `step/3`). Nothing left here.
Shift 20261019-001001, both **driven** on `:77`: Water open, Filter →
Done, the pane's ×: short hints; space, `>`, `<`, Enter, `x`, `e` acted
on nothing; Page Down/Home/End/Page Up landed on the one drawn row. A
shut caret hiding "Kid row", ×: short hints, space inert, Page Down and
End → last row, Home → first, `←` → Water. No log errors. Over the done
row it landed on, the hints said "space done" though space reopens it:
**B-432** (S4, fixed, spex 313).

### P2-03 · Mouse only
The same stories without the keyboard, except for typing text.
Status: explored three times (core; pass 3, right/middle buttons, shift 20261018-123001: clean; pass 2 shifts 20261017-050001 to -083001, one leftover: the dialog's Due calendar, B-336) · Shifts: 20261014-085001, 20261014-091001, 20261017-050001, 20261017-053001, 20261017-060001, 20261017-062001, 20261017-064001, 20261017-070001, 20261017-073001, 20261017-080001, 20261017-083001 · Bugs: B-126, B-323, B-324, B-325, B-326, B-327, B-328, B-329, B-330, B-331, B-332, B-333, B-334, B-335, B-336, B-337
Done: S1 (triage) by mouse: Filter → Needs triage, then row → Priority →
P5 six times in a row: each row leaves the filter, the dropdown opens
every time, no log errors (the pane staying on a TODO the filter dropped
is B-061). Also: a tag typed without Enter survives a mouse Create (dialog)
and a mouse Save (editor). S6 by mouse: three list checkboxes complete,
one reopens (Untriaged), pane Delete + the confirm's Delete removes one
(cursor lands on the row that took its place, status line says so),
Delete + Keep changes nothing (rev unchanged, pane stays). After a mouse
open or Keep, focus is `:list` with the pane open; Esc still closes it.
Shift 20261014-091001: S2 by mouse on 309 TODOs (Filter Active, Sort
Title Z-A, wheel deep, click row 158, New TODO, type, Create): filter,
sort, scroll, cursor and open pane all kept; the new row lands where Z-A
puts it. Found B-126 there (S3, fixed: "Similar TODOs" missed the
near-duplicate when the last word is new; unit + spex 61). S5 by mouse
(click search, type `fern`, click the row, Edit, click into title and
description, Save, ×): saved, two history lines, pane stays. S3 by mouse
(planned and due via the pickers, Filter This week / Next 30 days /
Overdue): every bucket as Q-017/Q-018 rule. Search suggestions by click
work (`sta` → `status:` → `status:blocked`); the popup then covers the
match (note on B-079). Clearing a search that hid the open TODO leaves two
highlights (note on B-061).
Status: explored (core) · Shifts: 20261014-085001, 20261014-091001.
Pass 2 started shift 20261017-050001 (post-10-14 features, double-clicks):
a blocker's × double-clicked removed the next blocker too: **B-323** (S3,
fixed, spex 214). Shift 20261017-053001: a tag chip double-clicked (editor
and New TODO dialog) removed the next label too: **B-324** (S3, fixed,
spex 215). Shift 20261017-060001: a caret double-clicked at the list's
scrolled bottom shut a second parent (the list clamps, a caret 5 rows up
slides under the pointer): **B-325** (S3, fixed, spex 216); a pane subtask
check double-clicked at 1280×800 answered the 3-way confirm it opened
("Just this one" lies under the checks): **B-326** (S3, fixed, spex 217).
ConfirmDelete's Delete can't lie under the pane's Delete or the TODO menu
at 1000 wide and up (geometry, checked). Shift 20261017-062001: a "+
blocked by…" candidate double-clicked at 1000×800 paged History back over
the new line: **B-327** (S4, fixed, spex 218); a "Blocks" name
double-clicked opened the waiting TODO and the second press hit its "Blocked
by" ×, removing the link: **B-328** (S3, fixed for every pane press that
opens a TODO, spex 219; subtask rows checked by hand). By geometry: the
complete confirm's buttons lie under no board checkbox that opens it (only
Done's line up with Complete all, and they reopen); the pane's Complete and
Delete are never under a confirm's buttons (y H−55 vs H/2+38..70); at 800
wide ConfirmDelete's Delete (W/2+96..196) misses the pane's Delete
(W/2+240..330). The menubar past the edge under 960 wide is B-043/Q-009's
known limit. Complete anyway by mouse on the board: a waiting card's
checkbox double-clicked leaves the confirm asking (scrim guard), and its
Complete anyway finishes only that TODO (link and blocker kept, status
line). Shift 20261017-064001: Complete anyway by mouse from the list checkbox,
the pane's Complete and the Status dropdown's Done: Cancel (single and
double-clicked) changes nothing and the dropdown reads Untriaged again;
Complete anyway double-clicked finishes only that TODO (link kept, status
line), its second press on the pane's description does nothing. History's
pager by mouse at 1680 and 1000×800: "N newer" at x, "+ N earlier" at
x+120, so neither lies under the other; a double-click pages twice (as a
button should). The confirm's Delete double-clicked on a blocker, then the
waiting TODO's "(deleted TODO) ×" double-clicked: one link removed, status
line "No longer blocked by a deleted TODO". "↳ parent" double-clicked:
opens the parent, link kept. Found: text typed in "+ add a subtask…" was
dropped by **New subtask…** beside it and then held the pane "editing in
progress": **B-329** (S3, fixed, spex 220); a dialog "Make subtask of…"
row double-clicked closed the dialog on the scrim: **B-330** (S4, fixed,
spex 221); a similar-title row double-clicked opened its TODO's Planned
picker: **B-331** (S4, fixed, spex 221). An unpicked parent query +
Create is refused with a message (by design). Still to try by mouse: a
double-click on Complete anyway over a board column with 6+ cards, a
description `[[` link double-clicked in the pane (held, not driven),
History's pager at 1280.

Shift 20261017-070001 (full run's lower half, then by reading): neither
confirm held the pointer after a mouse answer, so a double-clicked Delete
(or any answer) opened the list row the panel covered: **B-332** (S3,
fixed, spex 222). The pane `[[` link is held already (B-328's clause).
Still unexplored: the complete confirm's answers by hand and over the
board, History's pager at 1280, the board's Complete anyway over 6+ cards.

Shift 20261017-073001 (full run's upper half, then by reading): the New
TODO dialog's Create and Cancel, and the details editor's Save and Cancel,
held nothing after a press: a double-clicked Create opened the list row
behind the dialog, and at 1280 wide the editor's Save put the keyboard in
"+ blocked by…": **B-333** (S3, fixed, spex 223). Still unexplored: the
same three as above; the pane's Complete/Edit/Delete double-clicked (Edit
opens the editor under the pointer: what lies under Edit's spot then?),
the toolbar's New TODO double-clicked over an open dialog's fields.

Shift 20261017-080001 (full run's lower half, then by reading): both of
shift 211's suspicions clear. Edit's second press lands on the editor's
panel rect (`:editor_panel`, keep typing): the editor parks its pickers,
its tag row is never under Edit (H−276 vs H−44), and Cancel/Save sit
W−220 and right. New TODO's second press lands on the dialog's scrim,
which is time-guarded; the panel reaches the toolbar's y only under ~520
px tall, where the press meets its own title field. Found: a search-bar
suggestion double-clicked picks the row the popup redraws under the
pointer (`status:` → `status:untriaged `, "+ add a filter" → `tag:`):
**B-334** (S3, spex 224). The search's × is a button always drawn
beside the field, so a double-click clears twice (harmless). Still
unexplored: the complete confirm's answers over the board, History's
pager at 1280, Complete anyway over a board column of 6+ cards.

Shift 20261017-083001 (by hand, then B-334's family by reading): over a
Blocked column of 7 cards, a waiting card's checkbox opens the confirm;
Complete anyway double-clicked (`qa dclick`, 60 ms) finishes only that TODO
and opens nothing (Triage me 05 under the button just hovers); Cancel
double-clicked changes nothing. History's pager at 1280: by geometry as
at 1680/1000 (the two links 120 px apart). Found: a label double-clicked
in the band under Tags (dialog and editor) adds it and then the label
the band redraws under the pointer: **B-335** (S3, spex 225). B-334's
family otherwise clear by reading: the editor's `[[` rows close onto the
editor panel (`:keep_typing`), the dialog's are held (B-330), Filter and
Sort picks are held (B-155), "↳ parent ×" redraws the heading only.
Note: `qa dclick` is 60 ms apart and can beat a redraw; drive a person's
double-click with `qa eval 'QaDriver.click(X, Y); Process.sleep(200);
QaDriver.click(X, Y)'`.
Then a day double-clicked in the pane's Planned calendar at 1280×700
set the date and pressed **New subtask…**, which the closed calendar
uncovered: **B-336** (S3, fixed, spex 226; at 1680 the calendar covers
only the description). Its last row is drawn under the subtask fields:
**B-337** (S4, open, cause known). Pass 2 is done but for the New TODO
dialog's Due calendar double-clicked in a short window (B-336's note).

Shift 20261018-123001 (pass 3, the other buttons; never tried before):
right- and middle-presses (`qa click X Y right|middle`, real
`:btn_right`/`:btn_middle` through scenic_mcp) on a row's checkbox and
body, New TODO, the Filter and Sort boxes, the TODO menu icon and the
search field; with the pane open on Complete, Edit, Delete, Status,
Priority, Due, × and New subtask…; with a New TODO draft typed on the
scrim, Create and Cancel. Every one inert: store revision, cursor,
open TODO, focus and dialog unchanged, the draft and its caret kept,
the next letter still reached Title, a left Create then made exactly one
TODO; no log errors (shots `20261018-124308-s273-rc-pane.png`,
`-124330-s273-rc-dialog.png`). By reading, every app clause pins
`:btn_left` and the shields swallow any button; the driver maps side
buttons to `:unknown`, which nothing matches. Nothing filed. A right and a
middle press *during* a held row drag (one `qa eval` of `Probes`
`mouse_down`, moves, `Tools.handle_mouse_click(%{"button" => "right"})`,
`mouse_up`): ignored, the left release made exactly one `subtask_of`.
The wheel over the New TODO dialog's and the delete confirm's scrims
with 69 rows behind: the list doesn't move (shots byte-identical; the
control without a dialog scrolls). Not tried: the board and the
calendar (peripheral).

### P2-04 · Cross-view consistency
After each kind of write, do the list, kanban, calendar, details pane,
counts and status bar agree?
Status: explored three times (core; pass 3 at 1366×768 shift 20261018-145001: clean, notes under C-15; pass 2 shift 20261017-042001) · Shifts: 20261014-094001, 20261017-042001, 20261018-145001 · Bugs: B-319 (S3, fixed, spex 211), B-320 (S4, fixed, spex 212), B-321 (S3, open, Q-055), B-431 (S4, Q-055), B-128 (S3,
peripheral kanban, open), B-129 (S4, peripheral calendar, open), B-130 (S3,
fixed, spex 79), B-131 (S4, fixed, spex 80).
Done: due date via the pane picker (list chip and cue, pane tiles,
history, calendar dot and day panel, live while the day panel shows it);
title via the editor in calendar mode (day panel follows); complete from
the pane in calendar and board views; a rename that drops the open TODO
out of the search (list empties, pane keeps it, "0 matching"); list
checkbox complete with the pane open; Done filter + Reopen from the pane
(count 3 → 2); priority under Priority sort (row re-sorts, pane stays);
subtask add / complete from the list / delete (pill 0/1 → 1/1 → gone,
"0 of 1 done", count, cursor); tag add/remove under a `tag:` search;
"+ TODO on this day" create (calendar, list, count). Another client's
writes: "Similar TODOs" (B-130, fixed) and the search popup (B-131,
fixed) went stale; the parent line and list badge follow a parent rename.
Found peripheral: board cards squeeze status over date with the pane open
(B-128); the calendar shows done TODOs as open (B-129).
Delete under the High priority filter: "4 matching", cursor on the row
that took its place, status line. Not yet: kanban drag and the board's own
writes against the list and pane; the status bar after an external
delete (B-041); the delete/complete confirms' title when another client
renames mid-confirm.
**Pass 2** (shift 20261017-042001; B-319, B-320 found and fixed, spex
211, 212; B-321 filed on Q-055):
- [x] Another client renames the TODO under an open delete confirm: the
      dialog keeps the old title (by design: "read once when it opens";
      the uuid acted on is right); the status line then names the old
      title. Noted in B-319, not filed.
- [x] Another client adds a subtask under an open 2-button delete
      confirm: Delete left the child pointing at the deleted parent with
      no history line: **B-319** (S3, fixed: plain Delete moves late
      children up a level).
- [x] The board's own writes against the list and pane, pane open: a
      card drag to Blocked (pane Status, History, counts follow), the
      card checkbox to Done (pane Reopen), the pane's Reopen (Untriaged,
      Q-008's ruling), back to the list by Tab (cursor and pane kept).
- [x] A blocker dragged into Done on the board: the waiter's badge goes
      and its card leaves Blocked, but the pane's "Blocked by" named the
      finished blocker like an open one: **B-320** (S4, fixed: "(done)").
- [x] A subtask added in the pane on the board, then ticked on its card:
      the parent card's pill 0/1 → 1/1, the pane's "1 of 1 done".
- [x] A late subtask under an open 3-button delete confirm, then Delete
      all: all three went, the dialog said "It has 1 subtask." and the
      status line "and 1 subtask": **B-321** (S3, open on Q-055; Complete
      all has the same race by reading).
- [x] (shift 20261018-194001, pass 3) The open TODO deleted by another
      client: the list highlighted the row that slid into its place while
      the pane said "no longer here", and space completed it unseen:
      **B-422** (S3, fixed, spex 305; no highlight, space and `<`/`>` do
      nothing there, `j` opens a row; an in-app delete still moves the
      highlight to the next row).
- Left: "Complete anyway?" while another client writes; the status bar
  after an external delete (B-041, upstream); the status bar's "space
  done" hint over a vanished pane (**B-423**, S4, fixed, spex 306).
- [x] (shift 20261018-234001) "Complete anyway?" while another client
      finishes the blocker: the list behind drops "waiting on 1", the
      dialog still says "It's blocked by 1 open TODO." (**B-431**, S4,
      blocked on Q-055's recount); Complete anyway then completes the TODO,
      no log errors. Its write is safe by reading: `mark_complete` (no
      toggle), a target deleted elsewhere caught (B-397); Complete all
      taking a late subtask is Q-055's own case.
- [x] (shift 20261018-201001) The board's open card deleted by another
      client: no card highlighted, space and `>` write nothing, `l`/`j`
      open the first card; the hints still offered "<> status   space
      done   enter open": **B-424** (S4, fixed, spex 307).

### P2-05 · Scale and speed
300 and 1000 TODOs: boot time, typing latency in search, scroll smoothness,
drag on a big board.
Status: explored four times (core; scale 0, shift 20261019-025001: B-439 (S4, fixed, spex 318), B-440 (S4, fixed, spex 319); pass 4, the details pane at scale, shift 20261019-003001: B-433 (S4, upstream); pass 3 at 1366×768 shift 20261018-145001: clean, notes under C-15; pass 2 shift 20261017-044001) · Shifts: 20261014-100001, 20261014-103001, 20261017-044001, 20261018-145001, 20261019-003001 · Bugs: B-433 (S4, upstream), B-322 (S3, fixed: a search reordered a chain of waits; spex 213), B-132 (S3,
fixed: a burst of memex writes queued one full reload each and froze the
store for minutes), B-133 (S4 latent, open: the search field and the
store can bounce a search forever when two outside searches race), B-134
(S3, fixed: an off-ladder priority (P144, P4, P0) showed on the card but
left the pane's Priority blank; spex 81).
Done: 1000 external writes (another client) land in ~3 s with the store
answering in 1 ms; typing a 12-character search at 1009 TODOs lands whole.
`fetch_all` is 165 ms at 1009, paid twice per store write (B-132 notes).
New TODO dialog at 309 TODOs: `Bulk row 12 water` (17 keys, 717 ms) landed
whole, similar list right; then ` and fern` typed while another client
wrote 200 TODOs (509 total): title intact, list right, no errors. The list
behind the dialog followed its cursor row as rows sorted in above it (fine).
Shift 20261014-103001, 1009 TODOs (another client wrote 1000 in ~25 s,
queue 0 after): wheel-scrolled 45 rows, a click on "Scale row 0052"
opened exactly it; scrolled to the end (rows end flush above the status
bar), clicks on rows there exact, a press in the 4px gap between rows
does nothing (fine). Boot (`qa restart`) 3.6 s, no errors. The New TODO
dialog at 1009: 20 keys landed whole in 822 ms, "Scale row 0777" first
in Similar. The `qa reset` from 1009 still times out (harness, B-132
notes): poll the store's queue, then `qa reset` again.
Left: drag on a big board (peripheral).
Pass 2, shift 20261017-044001 (the post-10-14 features at scale: 349
TODOs, 8 parents with 5 subtasks each, a 60-long blocked-by chain Bulk
row 101..160, all written as another client, `/tmp/qa_scale.exs`):
found **B-322** (S3, fixed, spex 213): a search hiding the middle of a
chain of waits let the chain's end jump above its start. Measured:
`Tree.rows/4` 3 ms, a store search round trip 5 ms, the list pane's
re-render of all 349 rows <= 120 ms (`:sys.get_state` on its pid after
`set_search`); the screen on `:77` trails typing by up to ~1.5 s, which is
the software driver, not the app (no bug filed; recheck on a GPU if the
user reports lag). 59 chain writes from another client: 4 s, all heard.
Typing "Bulk row 15" (11 keys) landed whole in 602 ms. A click on a kid
row after wheel scrolling an expanded tree opened exactly it.
`is:waiting` at scale: 59, in chain order; ticking the chain's head by
its checkbox took it to 58. `qa restart` at 349 with links: 5 s, store
intact, no errors (boot filter is Top priority 25).
A held row drag at 349 (press/move/hold through `qa eval` with
`ScenicMcp.Tools.handle_mouse_down`/`_up` and QaDriver's `move/2`):
"Old idea" pulled to the bottom edge auto-scrolled ~80 rows; moved to
mid-list, the outlined row (Bulk row 100) is the one it landed under;
parent opened, status line "Moved "Old idea" under "Bulk row 100"", no
errors. After the drop the rows below slide up one (the held row left
from above), so the target sits a row higher than the pointer: noted,
not filed (a list losing a row above behaves so).
Left: 1000 TODOs with links, the board at scale (peripheral).
Shift 20261018-133001 (a mailbox-order race, not a person's speed):
**B-407** fixed (S4, spex 295): a press on "+ add a subtask…" while the
blocked-by box was up lost the keyboard to "+ blocked by…" ~1 in 10
when the pane was busy (`:open_held` on a stale snapshot raced the
press's settle). Lead for the same angle: other pane timers that read the
retained snapshot right after a `ViewStore` cast (`:keep_picking_*`,
`:refocus_title`) could race the same way under load; none seen.
Shift 20261018-211001 (that lead, by reading, then spex): **B-426**
fixed (S3, spex 309): a press missing every row of the "make subtask
of…" or "+ blocked by…" box, or on blank editor space, then the search
bar inside the 120 ms hand-back: the picker (or the editor's field) took
the keyboard back and the search text went into it. `:keep_picking_*`,
`:keep_typing`, `:keep_tag_typing` now ask the view's focus first. Left:
`:refocus_title` (same shape; its flag needs clearing on a failed guard).
Shift 20261018-214001 (that leftover, by reading, then spex): **B-427**
fixed (S3, spex 310): Save refused on a blank title while the search bar
had the keys, then the bar pressed again inside 150 ms: `:refocus_title`
gave the title the keyboard and the search text went into it. It now asks
the view's focus and clears its flag when it yields. A press on the
description in the same window was suspected, but is green on the old
code. Left (lead, by reading): `{:settle_field_press, …}` (a field press
under a pane box, settled 120 ms on) grants the field without asking
whether the search bar took the keys since.
Shift 20261018-221001 (that lead, by reading, then spex): **B-428**
fixed (S3, spex 311): with the blocked-by box up, "+ add a subtask…"
pressed then the search bar inside the 120 ms settle: the settle gave the
subtask field the keyboard and the search text went into it. It now asks
the view's focus. Left (lead, by reading, the mirror case): the tools
bar's `:refocus_search` (80 ms after a suggestion or `+ add a filter`
press, `tools_bar.ex:310`) focuses the bar unconditionally, so a pane
field pressed inside that window would lose the keys to the bar.
Shift 20261018-224001 (that lead, by reading, then spex): **B-429**
fixed (S3, spex 312): a bar suggestion pressed, then "+ add a subtask…"
40 ms later: `:refocus_search` gave the bar the keyboard back and the
subtask's text went into the search. It now refocuses only while the
view's focus is `:list` or `:search`. Read and clean (no deferred
hand-over left unasked): the pane's `:open_held` (both clauses ask the
focus), `:focus_title`/`:focus_editor` (sent at once, not deferred).
Left (unread): the New TODO dialog's `:keep_typing`/`:keep_tag_typing`
(`new_todo_dialog.ex:839-1008`), likely safe while the dialog is modal.
Shift 20261019-003001 (pass 4, the **pane** at scale, driven): Water
with 30 subtasks: the pane shows 4 and "+ 26 more"; the pager pages
("4 earlier", "+ 22 more"), keeps its page through a tick on page 2, and
jumps to the end to show a 31st added there (field keeps focus). Complete
→ "It has 30 open subtasks." → Complete all: all 31 writes in ≈0.6 s,
`Completed "Water the plants" and 30 subtasks`. Delete → "It has 31
subtasks." → Enter (Just this one): 30 moved to the top level, "its
subtasks moved up a level". A pager on its last page (offset 8 of 12)
when another client deleted 10: clamps to the two left. A 40-line
description: the viewer's "+ 30 more lines", the editor scrolls by wheel
to line 40, a press past line 35's end + `Z` + Ctrl+S stored exactly
"line 35 of the planZ"; the editor's 16-px pitch against the viewer's
20 px is **B-433** (S4, upstream). Also (P2-03 angle) a person's
double-click (200 ms) on the pane's Complete, a list checkbox, a pane
subtask checkbox, the dialog's Create and the delete confirm's Delete:
each acted once, no second press leaked. No log errors.

Shift 20261019-025001 (scale **0**, by keyboard and mouse): all 9
fixture TODOs deleted (`j`, `x` Enter ×9): "No TODOs yet / press n to
make the first one", status "no TODOs yet"; `qa restart` on the empty
memex boots clean on Top priority with the same empty state. The first
TODO by mouse (New TODO, a brand-new tag `garden` with no vocabulary:
nothing offered, Enter makes the chip; Create) lands and opens; its
pane's "+ blocked by…" and "↳ make subtask of…" say "No TODO matches"
and never offer the TODO itself. Found **B-439** (S4, fixed, spex 318):
the dialog's "Make subtask of…" drew nothing for an unmatched query, so
Create's "Pick a parent from the list" named no list. Not filed: a new
tag with no match shows no "Enter adds" hint (the user says tag entry
works well). Then on the empty store: Title A-Z → Due soonest by
mouse, `j k space e enter`: nothing happens, no errors; Filter →
Random 20 says `No TODOs match "random:20"` (**B-440**, S4, fixed, spex
319). No log errors. Left at 0: the editor's `[[` picker, the
board and calendar (peripheral).

Shift 20261019-032001 (scale **1**): the fixture cut to one TODO by
keyboard. The editor's `[[` picker never offers the TODO itself: `[[Wri`
says `No TODO matches "Wri"`, bare `[[` says "Link a TODO: type 3+
letters", Enter is a newline and shuts it, Esc shuts only it, Ctrl+S
stores the brackets literally. Its subtask by "+ add a subtask…", then
Delete → Just this one: **B-441** (S4, fixed, spex 66: "its subtasks
moved up a level" for one). Top priority on one unprioritised TODO:
`No TODOs match "top:25"` (by design: `top:` takes prioritised open
ones). Scale 0/1 is done for the core.

### P2-06 · Hostile input
Every text field with the nastiest strings you can think of, and rapid
mixed input during transitions.
Status: explored three times (core; pass 3's last bits, shift 20261019-041001: B-445 (S1, fixed, spex 320), B-446 (S1, fixed, spex 321); pass 3, pasted tabs and two-line pastes in the pane's fields, shift 20261019-032001: B-442 (S3, fixed, spex 56); pass 3 leftover, other pasted control characters, shift 20261019-034001: B-443 (S3, fixed), B-444 (S4, fixed); pass 2 on the post-10-14 fields shift
20261017-085001) · Shifts: 20261014-071001 (core), 20261014-073001
(core: rapid input), 20261014-085001 (held keys, RTL), 20261017-085001
(pass 2: "+ blocked by…", "make subtask of…", `[[`), 20261017-092001
(the dialog's `[[` picker) · Bugs: B-338 (S3,
upstream: a wrapped line's leading spaces), B-339 (S4, fixed: brackets
before a link), B-121 (S4, fixed: the delete/complete confirms
cut a long title at 52 characters with no "…"; spex 75), B-123 (S2, open
on Q-031: another TODO opened mid-edit drops the draft).
Done: a 300-char unbroken title (dialog-typed) through the list row, status
line, details heading, similar-titles list, delete confirm (pane button and
the list's Delete key), complete confirm; a CJK + emoji + Hebrew title
(tofu, B-027) in the same places; the query language with hostile tokens
(`due:<99999999999d`, `top:` with 20 digits, `due:<2026-02-30`,
`due:<-5d`, `tag:""`, a lone `"`, `status:"done"`): no crash, no error;
`status:"done"` (quoted keyword) falls back to free text and matches
nothing (noted, not filed). Also fine with a 300-char subtask title: its
row in the parent's Subtasks list (shortened to the 240px strip by design),
the list's "↳ parent" badge and the grandchild pane's "↳ parent ×" line
(all "…").
Shift 20261014-073001, rapid mixed input (each a single `qa eval` burst,
no gaps): `n` + typing (all lands in the title); Enter (create) + `n` +
typing; click row + `e` + typing + Ctrl+A; type over + Ctrl+S + `e` +
type + Ctrl+S ("New name2" stored); Space Space (Done then Untriaged, both
in history); Delete + Enter; `n` + type + Esc + `n` (draft parked and
back); `/` + type + Down + Enter (same as slow: Down only drives the
suggestion popup, Enter returns to the list); three subtasks with Enter
between; j j j Enter e End type Ctrl+S Esc j Enter Space. All right, no
log errors, except: **B-123** (a row or card click mid-edit drops the
draft; View → Kanban, New TODO + Esc and the menus keep it). A click on
the subtask field followed by a key within ~30 ms loses that key (100 ms
and 200 ms lose nothing): not human-reachable, not filed. Double-click on
a row checkbox = two toggles (both in history); on a row = opens it. A
click on the dim under the delete confirm = Keep, selection unchanged.
Also: the 300-char title in "Linked from" (each name capped at a third of
the line, "…", by design; a click opens it) and on the kanban card
("Loooo…"); Ctrl+C / Ctrl+X in the subtask field (copied; a cut field
adds nothing on Enter); a three-line paste there folds to one line;
whitespace-only Enter adds nothing (silently); Ctrl+V with the Status list
open closes the list and pastes nowhere.
Shift 20261014-085001: held keys (press, repeats, release via `qa eval
raw/1`) in every core field: dialog title (held Backspace ×6, held Left ×3
then `X` → "aXbcd"), description (Backspace ×4, Home, Delete ×2), tags,
search (Backspace ×3, a held `a` ×4, all reach the store), editor title
(saved "Shipped"), subtask field (Backspace ×2; a held Enter adds exactly
one subtask). All right; spex 34 now guards the text-field case (held
Backspace in the dialog title, red when it holds one repeat fewer).
Mixed Hebrew/Latin in the title: the caret moves in logical order,
consistent with the (tofu, B-027) glyphs drawn; no bidi, nothing filed.
P2-06 is done for the core.
Pass 2, shift 20261017-085001 (the fields added since 10-14): **"+ blocked
by…"**: `nex c/?jk<>"\` all land in the field (no shortcut, focus stays),
"No TODO matches", Enter does nothing (the bar's "enter blocked by first"
hint is static per focus, as "make subtask of…"'s: not filed); its own
title is never offered; `  COBALT ` matches (trimmed, any case); a
three-line paste folds to one line and matches; Enter links, the row
moves under its blocker, "waiting on 1", History line; the same blocker
isn't offered twice; the reverse pick (a loop) is offered by design
(`blocker_candidates/4`'s doc) and refused with a red line that stays
while that TODO is open (B-283's design). **"↳ make subtask of…"**:
shortcut characters and a 300-char unbroken word: field scrolls, "No TODO
matches", no log errors. **`[[` picker** (editor): Esc closes only the
picker, draft kept; a pick mid-text replaces only the `[[query`; a pick
on a line that wraps showed **B-338** (leading spaces not drawn, caret
off); `[[[[wat` picks the innermost `[[` and the viewer hid the other two
(**B-339**, fixed). Done shift 20261019-003001 (driven, New TODO
dialog's description): `[[` opens "Link a TODO: type 3+ letters…";
`<>&"\ x` after it reads `No TODO matches "<>&"\ x"` (quoted intact);
a hand-typed `]]` shuts the picker (contrib's bracket match lights the
pair); `[[` then Enter puts a newline and shuts it, so `cob` on the next
line opens nothing. No log errors. Nothing left untried here.
Shift 20261017-092001, the **New TODO dialog's `[[` picker**: `a "q" <&>
? n x / [[pla` all land in the description (no Help, no shortcut, focus
stays), the picker takes the similar list's place level with the field;
Down + Enter picks row 2, typing goes on after the link; a hand-typed
`[[Wat]]` closes the picker (the field's bracket-pair boxes show) and two
Backspaces reopen it; a Ctrl+V of "pasted one\npasted two [[cob" opens it
on the paste's last line and a click picks; Ctrl+Enter stored the text
exactly (quotes, `<&>`, two links to cobalt kept as one `mentions` link,
cobalt's backlinks got it). At 800 px (no column) Enter after `[[wat`
is a plain newline, nothing linked; Esc ×3 parks the draft, the restore
after a resize shows no stale picker. Nothing filed, no log errors.
(The menubar icons past x 800 at 800 px are Q-009's answer: fit to
~950, menus don't move.) P2-06 pass 2 is done.

Shift 20261019-032001 (pass 3, pasted control characters in the details
pane): a tab pasted into the editor's title, description or "+ add a
subtask…" was stored and drawn as a box in the row, pane title and
History, though the New TODO dialog makes it a space (B-148): **B-442**
(S3, fixed in all three, plus the editor's Tags; spex 56, caret kept in
the description). Two lines pasted into "+ blocked by…" and "↳ make
subtask of…" read as one and list the match; a trailing newline picks
nothing. Left: other control characters (U+0000-U+001F besides tab and
newline, e.g. a pasted `\r` alone or `\e`) in every field; a tab
typed by a held Tab in the editor's title (caret goes to the end via
`FieldText.put/3`).
Shift 20261019-034001 (pass 3 leftover, other control characters, by
paste): ESC, BEL, BS, DEL, SOH in the dialog's title were stored raw and
drawn as boxes (`\r`, VT, FF already became spaces there); a `\r\n` or
lone `\r` in the dialog's description drew its lines over each other and
was stored: **B-443** (S3, fixed: `Validate.printable/1` in the dialog's
and the pane's cleaners and the pane's two foot pickers; spex 56, four
scenarios, caret kept in the editor's description). The search bar kept
an ESC (box, matched nothing): **B-444** (S4, fixed in `tools_bar.ex`,
spex 56). Not tried: NUL (bash can't
put one on the clipboard: `qa clip-set` truncates at it; try
`ScenicWidgets.Clipboard.adapter().copy("a\0b")` in a `qa eval`), C1
controls by paste, a held Tab in the editor's title.
Shift 20261019-041001 (pass 3's last bits): a pasted NUL (set with
`ScenicWidgets.Clipboard.System.copy("nul\0here")`) is dropped ("nulhere
x" stored). A paste that isn't UTF-8 (`bad\xffbyte\xc3(x`) killed the
New TODO title's field for good (dead after Cancel + `n`; the search
bar's came back after Esc): **B-445** (S1, fixed: an app clipboard
adapter reads stray bytes as Latin-1; spex 320). A title stored as
invalid UTF-8 by a raw sqlite write crash-looped the list pane and closed
the window (Memelex itself refuses the write): **B-446** (S1, fixed on
the memex read path; spex 321). A held Tab in the editor's title (press,
4 repeats, release) moves to the description once, as one Tab does; the
repeats add nothing. C1 controls by paste are covered by
`Validate.printable/1` (U+0080-U+009F go, U+0085 is a newline): not
driven. Left: invalid UTF-8 in a tidbit's `meta` (a date string) from a
raw write; a TODO's tags stored invalid (fixed by the same read path, not
driven).

### P2-07 · Time boundaries
Overdue, today, this week and this month around midnight and Sunday. The
settings time zone ahead of and behind the system zone.
Status: explored three times (core; pass 3: a **live** local midnight, Sun→Mon, shift 20261018-234001: clean; pass 2: hostile date queries shift 20261017-104001, the Sunday week edge shift 20261018-130001) · Shifts: 20261014-071001, 20261014-073001, 20261015-122001, 20261016-224001, 20261017-104001 (pass 2), 20261018-130001 (pass 2, Sunday), 20261018-234001 (pass 3, real midnight) · Bugs: Q-072 (week plan and `today`), B-408 (S4, upstream, peripheral); B-096 reconfirmed (and its fix seen holding a day ahead)
(the pickers' UTC "today"; refiled by mistake as B-122, now a duplicate
holding a ready diff in qa/patches).
Shift 20261016-121001 (the list, by a zone change as a day roll, Perth ↔ Honolulu): TODOs due the 15th/16th/17th relabel overdue ↔ "due today" ↔ dated with their accent bars, `due:today` and the Overdue preset follow, the open pane's Overdue chip too; highlight and pane kept. Clean.
Done: Settings zone System → America/Denver with a TODO due today (local):
row "due today" → "due 2026-10-14", the Due tile, Created/Modified and the
history's days all re-dated at once, no errors; back to System clock.
Also (by picker and the search bar, today Wed 2026-10-14): due Oct 31 and
Nov 1 (Nov 1 picked after ›; the dimmed trailing "1" in October's grid is
inert, read as disabled, not filed): `date:this_month` has Oct 31 not
Nov 1; `due:<18d` has Oct 31, `due:<17d` doesn't (strict, as documented);
`due:<2026-11-01` likewise; `date:this_week` includes Sunday Oct 11;
`is:overdue` / `due:overdue` / `due:today` right. Year end: Dec 31 2026
and Jan 1 2027 picked (the picker's Nov → Dec → Jan and back are right;
it opened on November, then January: B-081); `due:<2027-01-01` and
`due:<79d` exclude Jan 1, `<2027-01-02` and `<80d` include it; cards read
"due 2027-01-01". No sort orders by due date: Q-030.
Shift 20261014-073001: Settings → Pacific/Auckland at 07:38 AWST (12:38
NZDT, the same day): today stays 2026-10-14, tiles, row labels and the
Due picker agree, no errors; back to System clock. A zone that is a day
*ahead* of Perth only happens from 19:00 AWST (Auckland is +5 h; the
menu's furthest-ahead zone); a shift in that window should repeat it with
a TODO due tomorrow (local), which should read "due today" there.
Shift 20261015-122001 (Thu 2026-10-15, 12:28 AWST), all through the
details pane's pickers: a TODO due Oct 14 (Perth: "overdue", Overdue
tile) under America/Los_Angeles (21:28 Oct 14) reads "due today", tile
"Due today", `due:today` has it and `is:overdue` doesn't; Created and
History re-dated to Oct 14 21:28. Back to System clock **with**
`due:today` still in the box: the result re-evaluates to 0 at once, the
tile reads Overdue again. Week edge (weeks start Sunday): Planned Sun
Oct 18 is out of `date:this_week`, Sat Oct 17 in, and a pane change from
18 to 17 with the search up adds the row live, highlighted. "Next 30
days" writes `date:<30d` into the box (same results as typing it;
overdue in, Q-017): Planned Nov 13 in, Nov 14 out (strict), and moving
the open TODO to Nov 14 says it left the filter. Nothing filed. Still
open: only the zone-ahead case (Auckland, from 19:00 AWST).
Shift 20261016-224001 (Fri 2026-10-16 22:40 AWST = Sat 17 03:40 NZDT),
the zone-ahead case: due 16 / due 17 / planned 17 set by the pane's
pickers in Perth, then Settings → Pacific/Auckland: `today` 2026-10-17;
Water (due 17) reads "due today" with the pane's "Due today" tile, Write
(due 16) "overdue 2026-10-16"; Created/Modified/History re-dated to the
17th 03:40; both pickers' green today is the 17th (B-096's fix holds);
`due:today` → Water; `is:overdue` and the Overdue preset → Fix + Write;
`date:this_week` stops at Sat 17 (a TODO due Sun 18, made in the New TODO
dialog whose picker also marked the 17th, is out), `due:<1d` takes the
17th, `<2d` the 18th, `date:this_month` all six. Back to System clock
with `due:today` in the box: Water swaps for Write at once, the open
pane's tile and History go back to the 16th, 22:40. A planned-today
TODO reads "planned 2026-10-17", not "today": Q-013's cue is due-only.
The day poll (`:day_check`, 60 s) reads `Core.Clock.today/0`, so a roll
in the chosen zone lands within a minute. Nothing filed.

Shift 20261017-104001 (pass 2, hostile date queries typed into the search
box): `due:2027-02-29`, `due:2026-13-01`, `due:<0d`, `due:<-3d`, `due:`,
`due:<`, `due:<d`, `date:this_year`, `due:tomorrow`, `due:>2026-10-15`
all fall to free text and match nothing, as `query_lang.ex`'s contract
says (no `>` in the grammar; `<Nd` needs N > 0, so `<0d` is text: use
`due:overdue`); `due:<99999999999d` doesn't crash (2 rows); no errors.
Nothing filed.


Shift 20261018-130001 (pass 2, **Sunday** 2026-10-18 = the first day of
the week, by mouse and real keys on `:77`): 13 TODOs dated around the
edges (due/planned Sat 17, Sun 18, Sat 24, Sun 25, Oct 31, Nov 1; legacy
week plans of the 11th, 18th, 25th; set up by `qa eval`, the dates
being setup) plus the fixture. Row cues right ("overdue 2026-10-17",
"due today", "overdue week of 2026-10-11", "planned week of
2026-10-18"). Filter → This week: Sun 18 to Sat 24 and the week of 18,
nothing from the 17th or 25th; This month: Nov 1 out, the week of 25 in;
Overdue: Fix, both Sat 17s, the week of 11 (late from today); Next 30
days: all 16 dated open TODOs. Typed: `due:<7d` stops before the 25th;
`date:today` lists Sun 18 due, Sun 18 plan **and the week of 18**, and
`planned:2026-10-20` lists nothing: a week plan is "today" only on its
Sunday (**Q-072**, ready patch `qa/patches/q072_week_plan_day_match.patch`,
red then `test/core` 269/269 in a `/tmp` copy). The pane's Due picker
puts today in the Su column; a pick of Sat 24 joins This week, and a
move to Sun 25 under This week drops the row, keeps the pane and says
"no longer visible with the current filters"; History logs both. Sort →
Due date (soonest): overdue first, then by day, same day by title
(Q-030). The New TODO dialog's picker: today picked → stored
2026-10-18, "due today". The calendar draws no dot for a week plan
(calendex; noted in Q-072), and today's green cell hides its count
(**B-408**, S4, upstream, peripheral). No log errors. Left: a day roll
at midnight Saturday→Sunday live (a shift running 23:59-00:01 AWST on a
Saturday), and `planned:<Nd` with a week plan mid-week (reads the
Sunday, which is right for "before").
Shift 20261018-234001 (pass 3, a **real** local midnight, Sun 18 →
Mon 19 AWST, 1680×1005; no zone trick): stage at 23:59 was Water due the
18th open in the pane, Write due the 19th, cobalt planned the 19th,
`due:today` in the search box and the pane's Due calendar **open**. The
store's `today` flipped 0.38 s after 00:00:00 (`day_check_ms` 250 in
test). The list swapped Water for Write ("due today", accent), with no
highlight since the open TODO left the result (Q-027); the pane kept Water
and its tile turned red "Overdue 2026-10-18"; the status bar still "1
matching"; the open calendar stayed open (the publish didn't rebuild it).
Its green "today" stayed off the 19th until the pointer moved over the
grid, then marked the 19th (contrib redraws on input only; it heals at
once under the pointer, so noted, not filed). A pick of the 25th after
midnight stored 2026-10-25, History "2026-10-19 00:00 Due: 2026-10-18 →
2026-10-25", Modified 2026-10-19. Search cleared: Fix overdue, Write due
today, Pay due 23, cobalt "planned 2026-10-19" (Q-013: due-only cue). No
log errors. Shots `qa/.runtime/shots/*-s296_m_*.png`; script
`qa/.runtime/s296/midnight.sh`. Left: Saturday→Sunday live (the week
edge), and a month edge live (Sat Oct 31 → Sun Nov 1).

### P2-08 · Spex honesty
Re-run each existing spex's scenario by hand with real key events. Wherever
the spex passes but real input fails, the spex is lying: file a bug and fix
the spex.
Status: explored three times (core; pass 3 code reads: 229-297 shift 20261018-151001, 298-321 shift 20261019-044001, B-447; pass 2 finished shift 20261017-104001: every spex 152-228 hand-replayed) · Shifts: 20261014-075001, 20261014-082001, 20261014-085001, 20261014-222001, 20261017-095001 (pass 2), 20261017-102001 (pass 2), 20261017-104001 (pass 2) · Bugs: B-124 (fixed), B-125 (fixed), B-170 (fixed), B-172 (fixed), B-173 (fixed).
Done: spex 04, 05, 06, 07, 09, 21, 23 replayed by hand on `:77` with
`qa key` / `qa type` / `qa click` (edit " (revised)" + Save, Cancel;
create, blank Create, Esc-parked draft; `/` cobalt, ×, zzzznothing; New
TODO button capture; j Enter Esc x; the Due picker from the pane): real
input works everywhere, storage as claimed. Two assertions could not fail
(spex 05 "says why" = the "Title" label; spex 23 "the pane shows the date"
= the "Due" tile label), spex 08's "pane showing that TODO" was text only:
all three fixed (B-124). Typing and letter shortcuts in 03-07, 09, 11, 21,
23, 27, 28, 29, 31, 35, 36 now go through `Keyboard.type` (press,
codepoint, release); `Probes.send_keys("n")` sends **no** codepoint and
`send_text` **no** key press, so neither is a real keystroke. A scan of
every `then_` whose only evidence is screen text found nothing else in
the core (12's "TODOs" is peripheral, noted in B-124).
Shift 20261014-082001: 09, 26, 33, 34, 49, 51, 52, 60, 69, 71, 72 now
open with real keystrokes too (`n`/`e`/`/`/space/`j` through
`Keyboard.type`, Esc through `chord`): 11/11 green, so no lie was hiding
there (a real `n`/`/` carries a codepoint, and none leaked into the field
it opened). Left with `send_keys` letters: peripheral 10 (`<`/`>`), 24
(`c`, and `send_text`). Mouse side: `click_element` clicks the **centre**
of the id's screen bounds (not its origin); for create/cancel_todo,
save_todo, cancel_edit, new_todo, filter/sort_select, clear_search and
icon_menu_todo the point sits on the drawn control, and `qa click` at the
drawn corners of Create/Cancel (2px in) works, so those spex press what a
user would. `close_details` still resolves to (1653, 136) while the editor
hides the ×; a press there does nothing (stale semantic entry, harmless).
That probe found **B-125** (blank-space press left no field typing).
Shift 20261014-085001, the rest of the mouse side, each pressed 2px inside
opposite drawn corners and checked in the store: the pane's Complete
(both ways), Edit, Delete; the editor's Cancel and Save; the delete
confirm's Keep/Delete and its subtree form's Keep/Delete all; the complete
confirm's Cancel/Just this one/Complete all; a subtask row's check box
(both corners) and the far end of its title strip (opens the child); the
list checkbox (16px rrect: 3px in works, the very corner pixel falls to
the card, as drawn); the TODO menu's rows (hit area = the drawn hover
highlight, 4px inside the menu; the padding does nothing, honestly). All
honest; nothing filed. `click_todo!` ignores scroll (honest: every caller
asserts the opened uuid). P2-08 is done for the core, apart from
peripheral spex 10 and 24's `send_keys` letters.
Shift 20261014-222001: **parked text** is the other lie. Closed modals
are parked, not emptied, and dropped buttons stay in the semantic table
at their old spots, so a label check (`wait_for_text?`) or a lone button
id can pass with nothing open. `AppReset.wait_for_on_screen?(ids)` (a
row, in order, led by an always-drawn id) now guards spex 05, 09, 29,
40, 41, 42, 66, 67, 75, 86, 87; 62 reads the Planned tile by position.
Strings that read visible with nothing open (fixture, 1680x1005):
"New TODO", "Title", "Description", "Tags", "Priority", "Status", "Due",
"Cancel", "Create", "Planned", "+ add a subtask…", the confirms' labels;
in list mode also "In progress", "Blocked", "Done", "Cancelled" (pills).
The board's spex (10, 30, 32) now match its "Untriaged  5" headers
(`AppReset.wait_for_text_matching?/2`, B-173). A grep of every
`wait_for_text?` of those strings found no others but 08:35 "Status"
(beside a view check) and 44:109 "Subtasks" (honest). Unexplored:
`text_visible?`/`in rendered_text_list()` refutes, and calendar labels.
Shift 20261017-095001 (pass 2, by reading only: the full run's lower
half held `:77`): spex 150-228 grepped for `send_text`, `send_keys` and
store actions in place of a gesture: none in the core (only
`Probes.send_mouse_move`, honest; 182's loop scenario links its setup
through `TodoStore.add_blocker`, commented as setup). 182, 192, 218 and
220 read through: real presses and `Keyboard.type`, store-side asserts.
Two spex timings a person doesn't share: the double-clicks (218-226) are
60 ms apart, but the hold they guard lasts 500 ms (`dropdown.ex`
`@double_click_ms`), so a slower one is covered by reading. **Open lead**:
192 and 177 sleep 500 ms after pressing the search box because keys typed
at once were dropped ("is" lost from "is:waiting" with focus already
`:search`); 210 needed 200 ms for the blocker field. Nobody has measured a
person's click-to-type gap (50-150 ms) by hand. Probe ready:
`qa/patches/typeahead_probe.exs` (search box, gaps 0-200 ms, "cobalt" and
"check" — the latter shows whether an early `c` reaches the list keymap
and opens the calendar). Not yet replayed by hand: 179-192, 152/157,
218-228.
Shift 20261017-102001 (the lead, closed: **not a bug**): real `QaDriver`
keys after a press, gap = press to first key press. Search box, the
pane's subtask, "make subtask of…" and "+ blocked by…" fields all drop
the keys typed in the first ~40 ms (gap 0: "cobalt" → "balt"; 30 ms:
"heck"; 50-60 ms and up: intact) and never leak them: an early `c` opens
no calendar, `e` no editor. A press's own release comes ~80 ms later, so
no person types inside that window; the spex' 200-500 ms sleeps are
craft, not a hidden bug. Keyboard openers lose nothing at 0 ms: `/` then
"cobalt", `n` then "check". Fast typing across fields too: the dialog's
title, Tab, description, Tab, tag at 0/30/60 ms; three subtasks with
Enter between at 0/40/100 ms (all three saved, focus stays `:subtask`).
Editor Tab into the description puts the caret at its start (typing
prefixes): the choice B-032 recorded, not filed. A burst "/cob⏎⏎" or
"/pla⏎j⏎" at 0/40 ms opens the right TODO. Probes:
`qa/patches/typeahead_{probe,keys_probe,pane_probe,tab_probe,enter_probe,burst_probe}.exs`.
Same shift, **hand replays** with `qa click`/`type`/`key`, each checked in
the store and a shot: 182 (a candidate press links, status line, "Blocked
by" + ×, badge, History; the loop pick refused with the reason; Esc
empties the field, focus `:list`; Enter takes the first row), 179 (the ×
unlinks, "No longer blocked by…"; the blocker's "Blocks" line), 186-187
(badge; Default puts both waiters after cobalt), 190 (list checkbox asks
"blocked by 1 open TODO", Esc keeps it, space asks again, Enter completes
only it), 191 ("It blocks 1 open TODO." counting only open ones; Keep),
192 (`is:waiting` lists only the open waiter; the pane keeping a TODO the
search hides is Q-033/B-123's design), 152 (`[[lea`, press the row, " X",
Ctrl+Enter: stored link + " X"), 157 (second line, `[[pla`, Up, Down,
Enter: the second row on the second line), 228 (`[[[[wat` at the start
in the editor: storage and viewer keep the `[[`), and at a **person's**
double-click (150/250/350 ms, not the spex' 60) 224 (`status:` picked
once, nothing opened) and 222 (the delete confirm's Delete: one TODO
gone, nothing opened), 223 (Create double-clicked over a list row, three
TODOs added first: one TODO made, nothing opened; the highlight staying
put is user story S2). All honest; nothing filed. Not replayed: 218-221,
225 (needs non-date labels: the fixture's band is empty), 226-227.

Shift 20261017-104001 (pass 2, the last replays), real `qa click`/`type`/
`key`, double-clicks at a person's pace through `QaDriver.click` 200-300
ms apart, each checked in the store and a shot: **218** (1000×800, five
History lines: the "+ blocked by…" candidate over "+ 3 earlier"
double-clicked: one link, History on its newest page, no "N newer"),
**219** (link made by hand; the "Blocks" name double-clicked at its far
end opens the waiter and keeps the link; one later press there is the ×
and removes it: the geometry is real), **220** (typed subtask title goes
with New subtask…, field emptied, Create links it, the next row click
opens), **221** (dialog "Make subtask of…" row double-clicked: parent
picked, dialog kept, Create links it; the similar-title row double-clicked
120 px left of centre opens that TODO, no Planned picker), **225**
(labels added by hand in the editor; the band's first label
double-clicked adds one label, in the dialog and in the editor), **227**
(1280×700: the Planned calendar drawn over both subtask fields; a day
pressed over "+ add a subtask…" sets the date, focus stays `:list`; a
Due day double-clicked there sets it once, no field focused). All honest;
nothing filed. Also at 200 ms, openers with no spex of their own: the
pane's Complete on an In-progress TODO (done once, one History line, not
reopened to Untriaged), a list checkbox (one toggle), the toolbar's New
TODO (dialog stays open), the TODO menu icon (menu stays open). The menu's
New TODO row hides its `n` under the icon's tooltip: B-157, already filed.

Shift 20261018-151001 (pass 3, by **code read** of spex 229-297, two
reviewers while the upper-b quarter had `:77`; nothing run red for it):
**B-412** (S4, open): 243 never checks its wheel scrolled, 238 checks the
store's focus but never types the `j` B-351 was about, 288 scenario 1 is
a lone refute with both presses unchecked (verified by reading); 255
(`:tag_band` bounds may be the editor's stale entry) and 290 scenario 2
(the Status list's opening proven only by a stale-able entry) reported,
not verified. Weak but able to fail: 237, 247, 253, 257, 276, 277, 286,
291-293, 296. The other 50-odd read honest. Not hand-replayed: 229-297.

Shift 20261018-154001 (B-412's fixes): 243 now refutes its first tick
hit the unscrolled third row; 238 types `k`/`j` after the Enter and
waits for the cursor to move; 288 s1 shows the same menu presses edit a
TODO that is here before the vanish, then checks `n`; 290 s2 waits for
one more "Cancelled" (option labels are drawn only while a list is
open). 255 verified by reading (`:tag_band` is registered by both tag
band hosts; `find_clickable_elements` keeps one per id): sketch in B-412,
not changed. 243, 238, 290 green; 243 seen red with its wheel removed;
288 s1 now red on a real bug: **B-413** (S3, the next key lost after a
press on the TODO menu's greyed Edit TODO).

Shift 20261018-163001 (pass 3 done): B-412's last spex, 255, reads the
band and its label from the dialog's own scene (the semantic index and
table keep any scene's stale `:tag_band`); red with B-372 reverted ("the
label band is 8 px tall"), green after. B-412 closed. Still weak but
carried by store assertions: 276, 277, 286, 296 (see B-412).

Shift 20261019-044001 (pass 3 extended, by **code read** of spex
298-321, one reviewer while lower-b had `:77`): 19 honest, none hollow,
five weak: **B-447** (S4). 317's "Due date" check was the parked dialog's
placeholder; 312 never checked its suggestion press; 319 looked once; 309
(a stale `:blocker_pick_0` and an unchecked heading press) and 316 (a
deadline from first sight, so a busy machine passes it). All five fixed
this shift (`5d3a663`): 317 (count of "Due date" runs: one fewer after
the pick, back after the refusal), 312 (search must read
`status:in_progress…`), 319 (watches 1.2 s for the bad line), 316
(deadline from the press), 309 (candidate title drawn twice). Left: 309's
heading press (picks nothing, so unobservable). Not hand-replayed:
298-321.

### P2-09 · The highlight's rules: tree, search, pin and writes
*Explore where the list's highlight goes, with a 3+-level tree, a search
that draws context parents, and the pane open and shut, to discover a
highlight that lands on a row nobody aimed at (Enter/space/`x` then act on
the wrong TODO).* Written shift 20261016-121001 from the bugs that keep
recurring here: B-186 (a shut hid the cursor), B-249 (a search lit a
context parent), B-281 (a shut during a search moved it off a drawn
match), B-238 (the board's cursor), Q-027 (the pane's pin), B-164/B-180
(ticks and sorts).
Status: **explored** (mouse cases; the keyboard leftovers shift
20261016-230001, clean) (shifts 20261016-141001, 20261016-152001,
20261016-172001, 20261016-182001, 20261016-185001, 20261016-192002,
20261016-195001, 20261016-224001, 20261016-230001).
Found B-286 (fixed,
spex 148's second scenario), B-290 (fixed, spex 189), B-291 (fixed, spex
193).
- [~] Every caret (open, shut, at depth 0-3) with the highlight above,
      on, inside and below the parent; with and without a search; pane
      open (the pin) and shut. Done: a 4-level tree (spex → guide → idea
      → cobalt), the highlight at depth 3, the root shut: it goes to the
      root (right). A search then demoting the highlighted root to
      context kept it there: B-286. A click on a context row during the
      search stays; × then goes to the shut ancestor. Shift
      20261016-152001: pane open on cobalt (depth 3), the depth-1 caret
      (guide) shut: the pin holds (no row lit, pane unchanged), `j` →
      Shipped it, `k` → guide, the pane following (right). Not yet:
      the depth-2 caret, highlight above/below the parent.
      Shift 20261016-224001: search "id" over Pay ▾ {Old idea, cobalt}:
      Home/End/PgUp/PgDn and `j`/`k` walk the drawn rows (Read, Pay
      context, Old idea), the context parent included, as before. `→` on
      Pay (held open, "1 subtask hidden") did nothing while its caret
      shows the miss: **B-299** (S4, fixed, spex 189). `←` on a held-open
      top-level parent stays a no-op (B-290's ruling).
- [~] `←`/`→`/`h`/`l` and `j`/`k` over context parents during a search.
      Shift 20261016-172001: Root → Mid → "Deep grandkid zebra", search
      "zebra", Esc: `←` climbed to Mid, then stuck there (B-290, fixed:
      now Mid → Root; at the root `←` and `l`/`h` do nothing). Then
      search "mid" (a match whose subtasks all miss, ▸): `→` shows both
      dimmed, `j` `j` step onto them, `←` climbs, shuts, climbs to Root;
      the same with the pane open, the pane following each step
      (`…174111-p209-pane-root.png`). All right. Not yet: `k` up from
      a match onto context rows past a shut caret, Page Up/Down and
      Home/End during a search.
- [~] A write under the highlight (complete, delete, reparent by drag,
      "make subtask of…") while a search draws context rows: where does
      it land, and does Enter open a match? Shift 20261016-182001:
      "is:open", the highlight on a parent with one open subtask, space +
      Just this one: the done parent stayed lit as a context row and the
      next space reopened it (B-291, fixed: now the subtask). Not yet:
      delete (`x`) of a match with context rows above, a drag reparent,
      "make subtask of…", Complete all, and the same under a Filter
      preset that hides done TODOs (no search; the parent may be shut).
      Shift 20261016-185001: the Filter-preset case, parent shut, is a
      unit test now ("moves to the subtask when a filter write leaves its
      shut parent as context", green first time: the highlight lands on
      the subtask); by hand it was spoiled by the lead below. From the
      code: a drag or "make subtask of…" during a search keeps the moved
      row drawn (`open_matches`), and `open_under/2` opens the new parent
      in `expanded` for after the search. Shift 20261016-192002, by hand
      and as two store unit tests (green first time): `x` + Enter on
      "Quilt the beds" under cobalt (search "beds", cobalt context) →
      Air, not cobalt (`…194103-p209-x-after.png`); × then keeps Air lit
      under the opened cobalt. Complete all on cobalt under "is:open" →
      both gone, highlight on the row before (Pay). Search "the", drag
      the lit "Fix the leaking tap" onto cobalt: Fix drawn under cobalt,
      still lit, "Moved … under …" (`…194255-p209-drag-after.png`); ×
      keeps cobalt open and Fix lit. All right. Shift 20261016-195001:
      search "tap", Fix open in the pane, "↳ make subtask of…" → cobalt:
      cobalt drawn dimmed above Fix, Fix still lit, pane on Fix, "Moved …
      under …" (`…195109-p209-mso-after.png`); × then shows cobalt open
      with Fix lit (`…195116-p209-mso-cleared.png`). All right.
- [~] How soon after a press on the search box does a key land (B-275
      piece 7's lead)? Shift 20261016-185001: `qa eval 'click(140, 82);
      Process.sleep(N); type("is:open")'`: N=0 → ":open", 20 → "s:open",
      40/60/80/100/300 → "is:open". QaDriver's click is press+release
      back to back, so no person types inside 40 ms of it: not filed.
      Spex must leave ≥ 50 ms (177 and 192 leave 500).
      **Lead, not yet reproduced by a user route:** after those runs
      (Esc Esc, then a *store-side* `set_search("")`, and `qa reset`),
      the store said `""` but the field still showed "is:open", and the
      next presses elsewhere (a caret, the Filter box) put "is:open" back
      in the store (`…191033-b291-filter-before.png`). Suspect the bar's
      `echoes` (a "" the gap-0 run sent still pending, so the store's ""
      was taken for its own echo and never put into the field). A user
      route that clears the search store-side: `reveal` (a link or
      "↳ parent" click on a TODO the search hides sets `search: ""`).
      Checked the same shift after `qa restart`: "cobalt" typed at a
      person's pace, then the same store-side clear: the field empties
      and a later press brings nothing back (`…191202-lead-normal-typing.png`).
      So the stale text needs the gap-0 run first: low priority.
      Shift 20261016-224001: the one user route to `reveal`, by mouse:
      "water" typed in the bar, New TODO, "Plan the cob", a press on the
      similar row: the field empties, cobalt lit, "Opened … the list was
      hiding it"; presses on the Filter box, the bar and a row bring
      nothing back. (Blocked by / Blocks names open a hidden TODO in the
      pane without `reveal`, by design, as subtask rows do.)
- [x] Search edits that drop or add the highlighted match's parent chain
      (type, backspace, ×, Esc), and Default ↔ Title sorts at depth.
      Shift 20261016-195001: Fix (depth 1/2) lit, "leak" → "leakz" (0
      rows, cursor nil) → Backspace: back on Fix. Pay lit, "p" → "pl"
      (Pay drops; highlight to cobalt) → Backspace: stays on cobalt, Pay
      not restored: that is Q-039's ruling (search changes keep the
      highlight where the narrowing put it; "remember who moved it" was
      option 3, not chosen): not filed. Pay (shut) lit, search "tap"
      (Pay, cobalt context) → Fix lit; × → back to the shut Pay, as the
      earlier × case. Sort with the highlight on Fix at depth 1, pane
      shut → Title A-Z puts it on row 1 (Q-039); pane open → Title Z-A
      keeps Fix lit. Pane open on Fix, search "cobalt" (Fix hidden): no
      row lit (Q-027); cobalt's ▸ pressed → Fix drawn dimmed and lit
      (`…195312-p209-pane-caret.png`). All right.
- [x] Keyboard leftovers (low, U-009), shift 20261016-230001, all clean
      on the 4-level tree (spex → guide → idea → cobalt): `j`×4 to idea,
      `h` shuts it, `h` climbs to guide, `h` shuts guide; `l` reopens it
      with idea still shut, `j`/`k` step over the shut caret. Search
      `cobalt` with the root shut: the path opens, `k` walks cobalt →
      idea → guide → spex (context rows are steppable, never lit by the
      search itself, B-249). `h` on the held-open root does nothing, as
      its ▾ press does on screen (Q-036's limit); that press is kept, so
      a root shut before the search comes back open after it (documented
      in B-165 piece 3b, not refiled). `priority:<=8`: guide ▸ (idea and
      cobalt miss), `j` steps past it, `l` opens it dimmed, `l` on idea,
      `h`×4 climbs and shuts back; cleared, both stay shut (the presses
      kept) and the root returns to its pre-search shut. Pane open: every
      `h`/`j`/`k`/`l` landing opens that TODO in the pane. PgUp/PgDn/
      Home/End over context rows: shift 20261016-224001.

### C-16 · Blocked-by links: the pane's lists and picker (B-275)
*Explore the details pane's "+ blocked by…" picker and its "Blocked by" /
"Blocks" lines, with loops, deleted blockers, long titles and odd window
sizes, to discover a link that is wrongly saved, refused, or lost, or a
field that keeps the keyboard where it shouldn't.* Written shift
20261016-125001 (feature turn) when piece 3b landed (spex 179, 182).
Core: it is part of the details pane. Status: **explored twice** (shift
20261016-132001; second pass shift 20261016-162001; pieces 6-7 and the
↻ mark shift 20261016-195001, B-292). Found B-282 (fixed, spex 183), B-283 (S4, fixed shift 20261016-200001 under C-17, spex 194),
B-284 (fixed, unit test), B-289 (S4, upstream); the delete confirm's "blocks N" (U-011) was in
no piece: built with piece 6 (shift 20261016-175001, spex 191). Shift
20261016-195001 drove pieces 6-7's leftovers: the TODO menu's Complete on
a waiting TODO asks, Esc cancels (status kept); a waiting subtask's
checkbox in its parent's pane asks, Cancel keeps it, Complete anyway
finishes only it (`…195414-c16-subtask-done.png`); the pane's Status
dropdown → Done asks, and Cancel leaves the dropdown on Untriaged;
Overdue preset + " is:waiting" lists the waiting TODO whose blocker the
preset hides. Typing a term straight after a preset glues it on
("is:overdueis:waiting"): **B-292** (S4, Q-052). The
board's drag into Done: explored shift 20261016-230001 (asks; Cancel
and Complete anyway both right).
- [x] Shortcut letters `nexc/?jk ` and Ctrl+A stay in the field; a
      pasted two-line text is flattened to one line. "the" alone lists
      nothing (stopword, by design). Not tried: 300 chars, emoji, Ctrl+Z.
- [x] A half-typed query, then a row press, the pane's ×, `j` + Enter:
      query cleared, focus `:list`. Switching to the board by the View
      dropdown blurs the field (border plain, board hints) but keeps the
      query and its box; `x` then asks to delete, by the blur rule.
- [x] A depth-3 loop (spex→guide→idea, then idea blocked by spex):
      refused with the reason, nothing written (but B-283). A deleted
      blocker reads "(deleted TODO) ×"; a done blocker links and reads
      like an open one (noted for piece 4).
- [x] Narrow: 1100 wide had **no field** (B-282, fixed). Short (800
      tall): the "Blocked by" line hides, as documented.
- [x] Presses in the 2-px gap between candidate rows keep typing; a
      wheel over the box does nothing.
- [x] The "waiting on N" badge (piece 4b) on a tagged row with a date,
      at depth 0 and 3, 420-840 px wide: chips ran over the date at 640
      px (pane open, 1280 window): B-287 (shift 20261016-152001, fixed).
- [x] Shift 20261016-162001: emoji and Arabic stay in the field (boxes:
      the font, as documented) and "cobalt ☕ 🚀 عربي" still lists cobalt;
      shortcut letters and space stay in it. A 300-char paste reads "No
      TODO matches"; Ctrl+Z restores the text but leaves the field
      scrolled past it: **B-289** (S4, upstream). Enter keeps the field
      (chain picks); a mouse pick, accepted or refused, leaves focus on
      `:list` (the press blurs it, as in "make subtask of…"): noted, not
      filed (mouse-first). 300 rows: the pick moved row 1 to 259 and the
      list followed it; the × moved it back and the list followed.
- [ ] Left: the TODO menu has no route to the picker (a call, not a bug).
- [x] The "↻ loop" mark, shift 20261016-195001: a 3-TODO top-level
      loop (Write→Read→Old→Write) marks only Write, the oldest, and orders
      Write, Old, Read; a 2-subtask loop under cobalt marks only Sub
      alpha; completing Sub beta leaves "↻ loop" alone on alpha (no
      "waiting on"): consistent with "finishing doesn't move anything
      back". 800×600 with the pane open: the marked row with three tags
      and a date reads "waiting on 1 ↻ loop erran… due …", no overlap.
      Under `is:waiting` a context parent (Pay) is drawn first because
      it takes its first match's place (`tree.ex` moduledoc): by design.
- [x] (was) The "↻ loop" mark (piece 5b, shift 20261016-165001, spex 188;
      checked by hand only on a two-TODO top-level loop at 1680 wide):
      a 3-TODO loop, a loop among subtasks, a loop under a filter or a
      search that hides one member (top level: no mark, only matches are
      ordered; subtasks are ordered whole, so the mark stays), a done member,
      a tagged and dated marked row at 800 wide with the pane open.
- [x] Hostile titles in the pickers (shift 20261018-010001, by code and
      unit test while a spex quarter held `:77`): a title of emoji or
      punctuation alone ("☕☕☕", "???") was unfindable by all three
      pickers (**B-376**, S4; unit test, spex 260). Still unfindable: a
      1-2 character title and a title of stopwords alone (**Q-068**).
      By code, the Status dropdown's Done on a parent with open subtasks
      and blockers opens the same `ConfirmComplete` as the checkbox, so
      its "Just this one" is the same `TodoStore.mark_complete/1`.
- [x] Both pane pickers under another client's write (B-390/B-391's
      shape, never driven here; shift 20261018-234001, 1680×1005):
      "+ blocked by…" with `pla` typed (Plan), "Fix the leaking tap"
      renamed "Pla" elsewhere: the list redraws (Pla, Plan) and a press on
      the drawn Plan row stores exactly Plan ("Now blocked by …"). "↳ make
      subtask of…" with `pla` (Pla, Plan), "Pla" renamed away: redrawn to
      Plan alone. Clean (the pane rerenders on every snapshot outside the
      editor). History's blocker uuid is Q-054.

### C-17 · The status line's messages: who sets them, who clears them
*Explore every core action that puts a line on the status bar (store
refusals in `last_error`, ViewStore's transient messages, the hints) with
the 9-TODO fixture and blocked-by loops, to discover a message that
outlives what it was about, speaks about the wrong TODO, hides the hints
it shouldn't, or claims a success that didn't happen.* Written shift
20261016-200001 from B-283 (STATE's "fragile areas"). Core: it is the
list's and the pane's voice. Status: **explored** (shifts 20261016-200001
to 20261016-222001).
- Done: a refused blocked-by pick, then another row, the pane's ×, and a
  delete confirm (B-283, fixed: a refusal now goes when another TODO
  opens or the pane shuts, once it is 1 s old); a refused blank-title
  Save, then Esc or Cancel (B-293, fixed: both drop it); the New TODO
  dialog's blank title (refused in the dialog, no store error: fine).
  After the docs: a whitespace-only subtask + Enter does nothing and says
  nothing (no store error, field kept); a list checkbox completion sets no
  message, and New TODO opened over the pane shows its own hints
  ("ctrl+enter create  esc cancel"): fine.
- Shift 20261016-202001 (short: the owed full run's upper half took the
  rest): a refused blank-title Save, then a click on another row: the
  switch is refused (right) but its "Unable to switch TODO" is hidden
  under the older `last_error` (B-294). Esc then drops the refusal and
  keeps the title (B-293's fix holds). "Now blocked by…" over a New TODO
  opened right after: the message replaces the dialog hints for its 4 s,
  then they return (fine). The pane's "make subtask of…" picker leaves
  out every descendant (`Subtasks.parent_candidates/4`), so its
  unconditional "Moved X under Y" can't follow a loop refusal: fine.
- Shift 20261016-205001 (after the owed lower half): B-294 fixed, spex
  194's 5th scenario. By reading, the same fix covers a refused drop or
  loop pick made while an older `last_error` is up: every `put_status` is
  stamped, so any newer line wins (not driven).
- Shift 20261016-212001 (after the owed upper half): a TODO another
  client left untitled (`""`, read back as `nil`) is "Untitled" in its
  row, pane and delete confirm, but the line said `Deleted ""` (B-295,
  fixed, spex 195; the complete confirm and `announce_dropped` too).
  By reading the keymap for the hints: in Calendar view the list keys
  act on the hidden cursor (B-296, filed under C-03, peripheral).
- Shift 20261016-215001 (after the owed lower half): an untitled TODO
  through the board, sort, search and the pickers, by reading: the card,
  sort keys and search haystack take `nil`; the New subtask dialog's
  "↳" line and its Created line did not (B-297, fixed, spex 196; driven
  by hand). No picker or search can find an untitled TODO by typing
  "untitled": Q-053. Two ViewStore messages in a row, by reading: each
  stamps a fresh ref, the first's timer is dropped: fine.
- Shift 20261016-222001: a refused drag (parent onto its own subtask)
  while a loop refusal's `last_error` was up: the drop's warning wins the
  line (B-294's fix holds for drags). An untitled TODO as a list drop
  target: "drop to make it a subtask" and `Moved "Pay…" under
  "Untitled"`; an untitled card with a subtask dragged into Done: the
  confirm names "Untitled", `Completed "Untitled"; 1 subtask still open`.
  Long lines at 800×500: `Created "<70 chars>"` fits; `Moved "<70
  chars>" under "Plan…` lost the parent (B-298, fixed, spex 197: the
  longest quoted title shortens first). The menubar past 800 px is
  Q-009's accepted limit (≈960). Two messages in a row, driven: a
  refusal 1.8 s after a Moved line was still up 4 s after the first,
  then went (the older timer doesn't clear it). **C-17 explored.**
- Bugs: B-283 (S4, fixed, spex 194), B-293 (S4, fixed, spex 194), B-294
  (S4, fixed, spex 194), B-295 (S4, fixed, spex 195), B-296 (S3, open,
  C-03), B-297 (S4, fixed, spex 196), B-298 (S4, fixed, spex 197).
- Still to try: nothing core. (Done shift 20261016-222001: the drag
  refusal over a `last_error`, two messages in a row, 800 px lines, an
  untitled TODO dragged.) The hints per focus were
  read against the keymap (shift 20261016-212001): list, board, pane,
  pickers, editor and dialogs match; Calendar is B-296.

### C-18 · Persistence of what came after P2-01 (links, history, order)
*Explore every write built since P2-01 (blocked-by links and their ×,
a deleted blocker, renames, `[[` links, the ↻ loop from another client,
subtasks with links) with the 9-TODO fixture, `qa restart` and a second
memex client, to discover anything that changes, is lost or is misreported
across a restart or a delete.* Written shift 20261016-233001 (QA; the core
was explored twice everywhere). Core: it is the store and the pane.
Status: **explored** (shifts 20261016-233001, 20261017-001001,
20261017-004001) · Bugs: B-303 (S3, fixed, spex 191).
- Done shift 20261016-233001, all by mouse, each then `qa restart` and a
  full snapshot diff (titles, status, meta, data, links, history lines,
  deleted?: identical twice): two "+ blocked by…" picks, a × on one, a
  `[[cobalt` link saved in the editor (the blocked-by link kept), a chain
  (Write waits on Water), the blocker deleted (confirm "It blocks 1 open
  TODO."; Water's pane "(deleted TODO) ×" before and after restart; its ×
  then says "No longer blocked by a deleted TODO" and the history names
  the old title), a renamed blocker (the waiter's line shows the new name;
  history "Renamed from … to …"), another client's blocked-by link written
  while the editor held a draft (Save kept it: B-127's angle for links), a
  loop from another client (↻ on the oldest, identical after restart;
  "Complete anyway" leaves "Done ↻ loop", by design per piece 5b). Delete
  all on a parent whose subtask blocks an open TODO said nothing about it
  (**B-303**, S3, fixed, spex 191). After the fix: a subtask that blocks
  Pay moved under "Old idea" by the pane's "make subtask of…", then
  `qa restart`: storage identical (Pay's link and child A's `subtask_of`
  kept; the open caret is not persisted, as documented).
- Done shift 20261017-001001 (after the full run's lower half): 309
  TODOs, a 60-long chain (each "Bulk row" 241-299 waits on the next one up)
  plus one TODO waiting on 5, then `qa restart` (7 s): every title,
  status, blocked-by link, waiting flag and board column identical; the
  Default order identical under the same filter (240, 300, 299 … 241: each
  after what it waits on). The visible rows differed only because a
  restart starts on the "Top priority 25" filter, not "All" (by design).
  The search "row 29" draws "waiting on 1" on 299-290 in chain order. No
  log errors. Setting the 65 links through `TodoStore.add_blocker` in one
  burst overran the 5 s `sync` (a setup artefact, not a gesture; not
  filed). The board's Blocked column after restart is covered by that
  diff.
- Done shift 20261017-004001, all by mouse: a child waiting on its own
  parent (the "+ blocked by…" picker offers the parent and takes it). The
  confirm says "It has 1 subtask. / It blocks 1 open TODO." **Just this
  one**: "Deleted "Old idea"; its subtasks moved up a level", the child
  top-level, its badge gone, its pane "Blocked by (deleted TODO) ×",
  history "Parent: … → top level". Then a parent blocking its own subtask
  and an outside TODO: "It blocks 2 open TODOs.", the same two names as
  its pane's "Blocks" line; **Delete all** took both, the outside TODO
  kept its link in storage and stopped waiting, the cursor went to the
  next row. Snapshot (titles, status, links, waiting) identical across
  `qa restart`; no log errors. Not filed: "It blocks N" counting the
  TODO's own subtask is a true fact about it, matches the pane, and is
  what Just this one leaves; only Delete all makes it moot.
- Already known, not refiled: a click below the last wrapped line of the
  description puts the caret at the last *visual* row's start, inside a
  link (B-070, upstream); Ctrl+End is End (B-110, upstream).
Shift 20261017-162001: a link picked by mouse, `qa restart` (no reset),
then 900×600: Default order and "waiting on 1" kept. Clean.

### C-19 · The pane's dropdowns and narrow windows, at a person's pace
*Explore the details pane's Status and Priority dropdowns, the search
popup's rows and every pane control, double-clicked at a person's pace
(150-300 ms) and in narrow windows (1000×800, 1280×700), with the
9-TODO fixture, to discover second presses landing on what a closed list
uncovers, and controls that overlap or can't be reached.* Written shift
20261017-110001 (QA; every core charter explored twice; from the B-323 to
B-337 family). Core: the details pane and the search bar.
Status: **explored twice** (first pass, shifts 20261017-110001 to -130001;
pass 2 short/narrow windows -133001, -135001, -142001) · Bugs: B-229 (widened, Q-057), B-344 (S3, fixed, spex 232), B-345, B-346 (S3, fixed, spex 233, 234), Q-058, B-347 (S3, fixed shift 20261017-145001, spex 235), B-348 (S4, open: a one-line box drops its second foot line), B-340
(S2, upstream + Q-056; app-side fixed shifts 20261017-112001 and
-115001), B-341 (S4,
fixed shift 20261017-112001: the pane's Priority hints, box 170 wide).
- Done shift 20261017-145001: B-347 fixed (a one-line description box
  now keeps one foot line; the 40 px floor box grows 3 px). Probed by
  mouse at 1060×800 and 1060×740 (the {:subtasks} layout): pick, line, ×
  all work. Found **B-348** (S4): the second foot line ("Blocks") is
  still dropped silently in a one-line box. Then "+ blocked by…" at
  1080×800 and 1100×800: typed "cob", mouse pick stored the link, status
  "Now blocked by …", focus `:list`, line + × inside the box, no errors.
  C-19's listed widths are all probed.
- Done shift 20261017-142001: "+ blocked by…" at 1060×800, its
  narrowest (160 px, right of Delete): typed "cobalt", heading and the
  shortened title fit, mouse pick stored the link. Found **B-347**: the
  pane then shows no "Blocked by" line at all (the description box has
  one line). Still unprobed: 1080/1100 wide, the {:subtasks} layout
  (≈680-790 tall) where the box covers New subtask…'s right 50 px.
- Done shift 20261017-110001, every double-click at 200-250 ms by
  `QaDriver.click`, store + `qa view` + shots: the pane's **Status** list
  (In progress over the Due picker, Blocked over the description) and
  **Priority** list (P1 over the Planned picker) at 1680×1005; Priority
  P34 over **New subtask…** at 1000×800; P89 over **Delete** at
  1280×700 (crop confirmed the overlap); Status **Done** on a TODO with
  an open subtask at 1280×700, whose confirm puts **Complete all**
  exactly under the pointer: all held (no dialog, no picker, confirm
  left asking, nothing completed). Search popup at 1000×800: `status:`
  then `status:in_progress ` double-clicked: held, Water not opened.
- Found on the way: no caret in the narrow search field after a pick;
  the cause is contrib re-running `TextField.init/3` on every param change
  and stacking blink timers (**B-340**): the search field per resize, the
  pane's two pickers per TODO opened. Probes:
  `qa/patches/blink_rate.exs`, `qa/patches/field_state.exs`, and
  `qa/patches/crop.py` (zoom a shot; no PIL on this machine).
- Also done: the New TODO dialog at 1000×800: its Status and Priority
  lists open **upward**, clear of Cancel/Create; P3 double-clicked over
  the Description held (no focus moved; a stray `k` went nowhere).
- Shift 20261017-112001: B-340's app-side half. Traced (`qa/patches/
  update_trace.exs`): a switch between open TODOs re-inits nothing; the
  pane's pickers re-inited twice per pane open from closed and per
  resize, the search field per toolbar layout change. Now one fixed
  param, sized in place: 0 re-inits, 4-5 flips everywhere. The editor's
  four fields still re-init on a resize while editing (B-203 path).
- Shift 20261017-115001: the editor's title, description and tag
  fields too: born size fixed per edit session, sized in place; spex 231
  (19 caret changes in 3 s before, passes after). Full spex upper half
  98/99 (147 a flake). B-342 (S4) filed: unpinned `offset` in 5 spex.
- Shift 20261017-130001 (the leftovers, core done): the pane's Due
  month arrows double- and triple-clicked at 200-250 ms (2 and 3 months,
  nothing written); a pane day double-clicked (one write, one History
  line); the dialog at 1280×700 and 1000×800 (fits; a resize keeps the
  draft); a dialog Due day double-clicked at 1000×800 (one date, the second
  press on the dim does nothing); the editor's tag band at 1000×800 (a
  label double-clicked at 200 and 300 ms adds one chip, the second press on
  the label that slid under it adds none; 12 chips in three rows clear of
  the hint and Save; a tag written by another client under an open editor
  survives Save). Found: **B-229 is wider than filed**: the dialog's Due
  calendar runs past the window's foot in any window under ≈975 px tall
  (1280×700: from the 18th on; 1000×800: the last row half, Clear off);
  ready contrib + app patches, **Q-057**.
- Same shift, pass 2: the pane's "+ blocked by…" rows at 1000×800: a
  press on a row lying over "+ add a subtask…" also focuses that field
  (**B-344**, S3, fixed the same shift, spex 232; a single press did it,
  not just a double-click).
- Shift 20261017-133001 (pass 2, short windows): "↳ make subtask of…"
  at 1000×800 (its rows drop beside the subtask rows, over New subtask…;
  a press on a row over the button moves the TODO and opens no dialog)
  found **B-345** (S3): the moved TODO landed on the list's last,
  4-px-shown row and wasn't followed (fixed, spex 233). At 1280×700 the
  "+ blocked by…" box rises over "↳ make subtask of…": **B-346** (S3), the
  pick focused that field too, and B-344's guard refused a press on "+ add
  a subtask…" beside the box, its typing going to "+ blocked by…" (both
  fixed, spex 234). 800×500: the pickers are hidden by design ("subtasks
  hidden: window too short"). 1150×750: "↳ make subtask of…" beside the
  rows; its box ends at y≈679 and "+ blocked by…" starts at 680, and the
  blocker box tops out at 548 under the parent field's 547: clear, by
  1 px each (shot qa/.runtime/shots/20261017-134628-p1150.png).
- Shift 20261017-135001 (pass 2, the switch widths): "↳ make subtask
  of…" moves from beside New subtask… to beside the rows below 1180 px
  wide (1178 vs 1182: no clipping either side, 160-px field fits). A
  query typed at 1170 survives a resize to 1230 and back (text, focus,
  box follows the field); picks by mouse land at 1230×800, 1170×680
  (4th row, box ends 3 px above the foot) and 1170×700. B-191's noted
  2-px gap between rows over New subtask… is now inert (y 601 at
  1170×700: nothing opens, focus stays). At 1170×640 the section hides
  and the field keeps the keyboard with "Enter moves under: …" (by
  design). No bugs. Asked **Q-058**: under 1060 wide and ≈680-790 tall
  the pane draws the subtasks but no "+ blocked by…", and no note
  (B-317 left that band parked).
- Unexplored: the board's checkbox double-clicked (peripheral); "+
  blocked by…" picks at 1060-1100 wide (where it is right of Delete
  with ≤ 200 px).

### C-20 · The pane's lower half in short windows, with everything on it
*Explore the details pane's lower half (description foot lines, Subtasks
rows and pager, "+ add a subtask…", New subtask…, "↳ make subtask of…",
"+ blocked by…", Complete/Edit/Delete) in short and narrow windows
(800×500, 800×560, 1000×720, 1060×720/740, 1280×600) with a TODO that has
five subtasks, a blocker, a TODO waiting on it and a description link to
it, to discover controls dropped without a word, text running out of its
box, and gestures that miss.* Written shift 20261017-151001 (QA; from
the B-317 / B-347 / B-348 family). Core: the details pane.
Status: **explored** (first pass, shifts 20261017-151001, -153001, -160001) · Bugs:
B-348 (S4, fixed: spex 236; its first fix overflowed at 800 wide, caught
here and fixed), Q-059 (the `:hidden` layout's empty space), B-349 (S3,
fixed: spex 237; no "+ blocked by…" in a narrow `:hidden` pane), B-350
(S4, fixed: spex 236; the trailer ran into "+ 1 more"), B-351 (S3,
fixed: spex 238; a parked pick field kept the keyboard after Enter).
- Done shift 20261017-151001, by mouse: 1060×720 `{:subtasks}` layout
  with 4-5 subtasks: a pane checkbox completes the child (store), a
  subtask typed with `? j k / n x` lands verbatim (no shortcut fired,
  focus stays `:subtask`), the "1 earlier" pager (8 px above the field)
  and "+ 1 more" page correctly. Foot note forms at 800×560, 1000×720,
  1060×720/740: inside the box. 1280×600 and 800×500 (`:hidden`): no
  subtask controls, note on the Description line (Q-059).
- Done shift 20261017-153001, by mouse: 1000×650 (B-349: field now on
  its own row; four-row box clears the date pickers; shrink to 590 parks
  it with B-318's note, regrow restores text and box; 800×620 fits).
  "Blocks" first with a long squeezed name and "+ 1 more" (B-350). The
  pager at 300 subtasks (1060×720): "+ 296 more" pages by four, "8
  earlier" appears, 100 wheel ticks move 100 rows, a checkbox on a paged
  row stores done and the page holds. "Linked from" with "+ N more" and a
  trailer can't co-occur: it is always the last foot line.
- Also done: the `:hidden` notes while a pick field holds the keyboard
  (1300×740 → 640): "Enter moves under: Water the plants" and the foot
  trailer both read right; Enter moved the TODO but kept the keyboard in
  the parked field (B-351, fixed).
- Done shift 20261017-160001, by mouse: 800×900 → 800×560 with "wat"
  typed in "+ blocked by…": the field parks, the Description line reads
  "Enter adds blocked by: Water the pla…", Enter stores the link and the
  keyboard goes to the list (B-351 holds); "cob" (already linked) says "No
  TODO matches". The shrink left the list's highlighted row under the
  status bar (B-352, S3, fixed: spex 239). 800×700 `:subtasks`: "New
  subtask…" ran to the window's edge (B-353, S4). The menubar icons past
  the window below ≈950 are Q-009's agreed floor, not a bug.
- Still unexplored: the `:subtasks` band (≈678-787 tall) under 1060 wide
  beyond the parked "+ blocked by…" (that is Q-058); this charter's
  first pass is otherwise done.
- Also done: 900×600 (`:hidden`), all three foot lines: "Blocked by
  Plan the co… × + Blocks: 1, Linked from: 1" inside the box
  (`qa/.runtime/shots/20261017-152450-c20-900pane.png`). At 800×560
  the squeezed first name "Plan the cobal…"
  pressed by mouse (x≈560) opens the blocker; its link rect follows the
  shortened name (a press at x 500, left of it, rightly did nothing).
