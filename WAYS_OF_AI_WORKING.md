# Ways of AI working

How TodoMe was built with Claude, written down so the same setup can be
repeated in another project. Quillex is the first target; §6 is the port
checklist, and it ends with a prompt to paste into a Quillex session.

Written 2026-10-14, after about 90 QA shifts. The numbers in §4 are as of
that evening.

---

## The short version

1. **Plan in writing, get sign-off, then build.** The plan names modules,
   files and order of work, and it is specific enough for someone else to
   follow.
2. **Assess what was built with evidence, then re-plan.** Read every file,
   run every suite, drive the live app, and write down what is wrong.
3. **Keep one short file of rules every session reads** (`AGENTS.md`). Add
   to it each time something is learned the hard way.
4. **Tests drive the real gesture.** They assert against the store and are
   seen to fail first. A test that only checks a label is visible proves
   nothing.
5. **Then hand the app to an autonomous loop.** Cron starts a fresh session
   every ten minutes. Each one remembers nothing, reads its state from plain
   files, works one unit, writes the state back and exits. It never touches
   real data and never commits.
6. **The human steers through two files.** `INBOX.md` takes reports and
   directions; `QUESTIONS.md` takes decisions. An interactive session beside
   the loop does the jobs the loop is barred from.

---

## 1. The phases

| When | Phase | What it produced |
|------|-------|------------------|
| 2026-08-15 | Kickoff and plan | `FABLE_KICKOFF_PROMPT.md`, `PRODUCT_REQUIREMENTS.md`, `USER_STORIES.md`, `PLAN.md` |
| 2026-08-15 | One-shot build | The baseline commit `82c0ce9`; `DEVIATIONS.md` started the same day |
| 2026-08-16 | Deep dive | `DEEP_DIVE.md`: an evidence-based assessment of the build |
| 2026-08-16 to 23 | Pass 2 | `PLAN_PASS2.md` (the contract) and `PASS2_KICKOFF.md` (how to run it); tickets P0.1 to P3.3 as commits, checkpoints A to D |
| 2026-08-30 | Proposals | `SEARCH_AND_SUBTASKS_PROPOSAL.md`, `CALENDAR_PROPOSAL.md`, `MEMELEX_PROPOSALS.md`; `IDEAS.md` as the backlog |
| 2026-10-13 onward | The QA loop | `qa/`: about 90 shifts, B-001 to B-173, features in between |

### Kickoff and plan

The kickoff prompt framed the first build as an experiment: plan the whole
app, then build it in one pass. Its rules are worth copying:

- **Plan first, and stop.** Get the plan signed off before writing app code.
- **The plan is a deliverable.** Module names, file paths, the store
  inventory, the action vocabulary, the order of work.
- **Don't discover the architecture as you go.** It already existed in a
  sibling (quillex), so the job was to apply it.
- **Ask rather than guess.** Anything expensive to unwind goes in the plan
  as an open question.

### The deep dive

`DEEP_DIVE.md` was an assessment, not a plan. It read every source file,
test, config and script. It ran the suite and drove the live dev app with
screenshots and graph inspection. It also compared the code against what
quillex does *today* and against four earlier TODO apps. The plan came after
the user made the decisions it raised.

The one-shot build had a create dialog that could not create, and its tests
passed anyway, because they only asserted that labels were visible. Most of
the testing rules below come from that.

### Pass 2

`PLAN_PASS2.md` was the contract. `PASS2_KICKOFF.md` was a single-file brief
for executing it: environment setup, "do not re-plan", every ticket a commit
on `main`, and "stop only when Checkpoint D holds or you are blocked on
something only the user can decide". `DEVIATIONS.md` recorded every
departure from either plan with its reason, so a later session doesn't
"fix" a decision it doesn't understand.

### Proposals before big features

A large feature gets a written proposal before any code: the options, the
trade-offs, a recommendation. The user picks, and the pieces enter the loop
as INBOX items and feature units.

---

## 2. The documents, and the job of each

| File | Job |
|------|-----|
| `AGENTS.md` | Read by every session. Structure, commands, state-architecture rules, **Scenic gotchas learned the hard way**, testing rules, a pointer to the QA loop. About 100 lines |
| `PLAN.md`, `PLAN_PASS2.md` | The contracts each build pass executed |
| `DEEP_DIVE.md` | The assessment between the passes |
| `DEVIATIONS.md` | Every departure from a plan, with the reason |
| `ARCHITECTURE.md` | What actually shipped (kept true by the loop) |
| `PRODUCT_REQUIREMENTS.md`, `USER_STORIES.md` | Oracles: what the app claims to do |
| `*_PROPOSAL.md`, `IDEAS.md` | Designs waiting on a decision; the backlog |
| `qa/` | The loop (§3) |

The "learned the hard way" list in `AGENTS.md` is the most valuable part.
Each entry was a bug some session lost time to, and once it's written down
no session pays for it again. Examples: put `id:` and `input:` on a shape, never
on a group; act on the button press, not the release; a returned
`{:cont, scene}` stops the GenServer.

The auto-memory directory holds what isn't in the repo: the user's
preferences ("TodoMe is mouse-first"), safety facts ("never touch the real
memex"), toolchain paths.

---

## 3. The QA loop

### 3.1 Its shape

```
cron (*/10) ──► qa/bin/cron.sh ──► claude -p "<deadline> + qa/PROMPT.md"
                  │                   --dangerously-skip-permissions
                  │                   --name qa-<shift id>
                  ├─ flock: shifts never overlap; a busy tick logs "skip"
                  ├─ qa/PAUSE exists → skip
                  ├─ failures → back off 20 min each, up to 3 h
                  ├─ 40-minute budget; hard kill at 50
                  └─ afterwards: qa down (nothing outlives the shift)
```

Every shift follows the same protocol (`qa/PROMPT.md`):

1. **Start (3 minutes).** Stop if `qa/PAUSE` exists. Read `STATE.md`, the
   unpicked `INBOX.md` items, the `BUGS.md` index and new `ANSWER:` lines in
   `QUESTIONS.md`, and skim `CHARTERS.md`. If `STATE.md` says work is in
   progress, the last shift was cut off: resume it. Update `STATE.md` at
   once, because the shift can be killed at any moment.
2. **Choose one unit of work** from a fixed priority list:
   1. anything the loop broke;
   2. work in progress;
   3. INBOX items;
   4. answered questions;
   5. S1, and core S2;
   6. the next core charter;
   7. core S3/S4;
   8. pass-2 angles on the core;
   9. only then the periphery.
3. **Do it.**
   - Explore like a sceptical tester and look at every screenshot.
   - File each bug the moment it reproduces.
   - Fix test-first, at the right layer, and verify.
4. **End (start at 5 minutes left).**
   - Format, compile and unit tests must be green, or revert this shift's
     own edits.
   - Checkpoint.
   - Update CHARTERS, rewrite STATE, append to LOG, then `qa down`.

### 3.2 The files

| File | Job | Format rule that matters |
|------|-----|--------------------------|
| `PROMPT.md` | The contract: safety, protocol, craft, fix workflow, escalation | Safety rules first, numbered, with the reason for each |
| `STATE.md` | The baton | Rewritten every shift. **Under ~80 lines.** In progress, next three, environment notes, last full test run |
| `CHARTERS.md` | The coverage map | "Explore *area* with *resources* to discover *problems*". Status `todo`/`active`/`explored`/`done`/`pass2`. Ordered by risk, core before periphery |
| `INVENTORY.md` | Every control, key, rule and code-level suspicion, with file:line | Built once by reading the code. Grepped by area, never read whole |
| `BUGS.md` | The ledger | Index table on top. Repro steps written as `qa` commands, expected vs actual, evidence, severity S1–S4, root cause, files, spex, checkpoint |
| `INBOX.md` | The user's reports | `## U-nnn`, the user's words quoted. A shift adds `→ B-nnn, shift <id>: <status>` under it. Nobody edits the user's text |
| `QUESTIONS.md` | Decisions only the user can make | Options with a **recommendation** and, where possible, a ready patch. The user answers with an `ANSWER:` line |
| `LOG.md` | One entry per shift, append-only | Each entry has a `kind: qa` or `kind: feature` line; the next shift reads it to know whose turn it is |
| `patches/` | Diffs and spex the loop may not apply itself | For example, fixes that belong in a sibling repo |

### 3.3 The driver: `qa/bin/qa`

One script that the shift, the spex runner and a human all use:

```
lifecycle   up | down | restart | status | time
input       type TEXT | key CHORD... | click X Y | dclick | move | drag | scroll
observe     shot [LABEL] | todos | view | text | clickables | errors | log
state       reset | bulk N | untriaged N | resize W H
clipboard   clip-set TEXT | clip-get          (the QA display's own)
escape      eval 'ELIXIR'
verify      compile | test | spex [FILES]
changes     checkpoint LABEL | changes
```

These were the details that mattered:

- **Real keystrokes.** `qa type` and `qa key` send key press, then
  codepoint, then key release, with Shift held, the way GLFW does.
  scenic_mcp's `send_text` sends bare codepoints. The first test with real
  keys found B-002: typing `?` into a title opened Help and threw away the
  draft.
- **Screenshots from the X server** (`qa/lib/xgrab.py`). Scenic's own
  screenshot reads the GL front buffer, which is black under software GL.
- **`qa errors` after every sequence.** A `FunctionClauseError` in the log is
  a bug even when the screen looks fine.
- **Confirm every gesture landed** with `qa todos` / `qa view` and a new shot.
  If a gesture misses, say so. Never call a store function to make the step
  "work".
- **`qa checkpoint`** snapshots the whole tree into `refs/qa/latest` through
  a temporary `GIT_INDEX_FILE`. It touches no branch and not the real index.
  `refs/qa/baseline` is the tree from before the loop.

### 3.4 Isolation: enforced by tooling, not just by the prompt

| At risk | Protection |
|---------|------------|
| The real data (memex) | `MIX_ENV=test` pins `/tmp/todome_test_memex`, and `runtime.exs` ignores the env override in test. `qa up` checks the app's open files and kills it if the real path appears |
| The user's running app | Shifts never compile `_build/dev`, which the real app loads lazily. They never kill by name or pattern, and never touch its port (9995). `qa down` kills only PIDs it started, after checking they are still its own |
| The display | A private Xvfb on `:77`, unpacked from the Ubuntu package with no sudo |
| The clipboard | `WAYLAND_DISPLAY` unset; `xclip` against the Xvfb display only |
| Git history | Shifts never commit, branch, stash, reset or `git add`. Only `qa checkpoint` |
| Sibling repos | Never edited. The fix goes into the bug entry or `qa/patches/`, marked `upstream` |
| The network | The RPC node listens on 127.0.0.1 with a random cookie. No pushes, no posts |

### 3.5 What a shift may not decide

A shift writes a question, with a recommendation, instead of doing any of
these:

- changing product behaviour or removing a feature;
- changing the data format;
- touching more than about 6 files;
- touching a sibling repo or bumping a dependency;
- contradicting `DEVIATIONS.md`.

A fix that fails twice is marked `blocked`, with what was learned, and the
shift moves on.

### 3.6 Features and QA take turns

Once the user approved features, shifts alternated by the last LOG entry's
`kind:`. After a feature shift comes a QA shift, and the reverse; a broken
build or work in progress goes first on either turn. A feature is split into
units that can finish green in one shift. The subtask tree, for example, went
in as piece 1, then 2a, with piece 3 next, each with its own tests. The user's
condition for subtasks, "as long as you write lots of tests and ensure we
dont delete anything", was written into the INBOX item, so every piece
inherits it.

### 3.7 The human's side

- **Report.** Write a `## U-nnn` in `qa/INBOX.md` in your own words, or tell
  the interactive session and it writes it. The next shift files it ahead of
  all planned work and quotes you. Your description sets the severity.
- **Direct.** A direction about *how to work* also goes in the INBOX, and
  shifts apply it to `CHARTERS.md`, `STATE.md` and `PROMPT.md`. Two such
  directions changed the loop most:
  - U-004 ("focus on the TODO list, details, new todo, search/filtering:
    the bread and butter");
  - U-009 ("a very mouse driven app in practice").
- **Decide.** Answer questions with `ANSWER:` lines, or go through them all
  at once with the interactive session. Fourteen were answered in one
  sitting on 2026-10-14. Each was recorded as the user's words verbatim,
  then "Recorded as:" with the interpretation, and any gap marked "my
  default".
- **Check on your desktop.** Xvfb isn't Wayland. A bug the loop can't
  reproduce (B-001, paste) stays "fixed (pending the user's desktop check)"
  and is never closed as "works for me".
- **Review and commit.** `git diff refs/qa/baseline refs/qa/latest`,
  `git show <checkpoint>`. Commits are yours.
- **Pause while you edit:** `echo "reason" > qa/PAUSE`, then `rm qa/PAUSE`.

### 3.8 The interactive session's job

The session beside the loop is a supervisor, not another worker:

- **"How are the runs going?"**: read `qa/.runtime/cron.log` (starts, ok,
  FAILED, STUCK), `LOG.md` and the `BUGS.md` index, and report the real
  numbers.
- **Turn chat into files.** Bug reports become INBOX items, quoted verbatim;
  answers become `ANSWER:` lines.
- **Do the cross-repo work the loop is barred from, once the user approves.**
  The date-picker and caret fixes, for example, went onto a contrib branch,
  were pushed, and TodoMe's pin was bumped. Pause the loop first, run the
  full suites, checkpoint, record "→ done" under the question, then unpause.
- **Edit safely beside a running loop:**
  - only *add* INBOX items;
  - never edit `STATE.md` or `BUGS.md`;
  - replace a running bash script by writing a new file and renaming it
    over the old one, because bash reads a running script as it goes and an
    in-place edit corrupts the run;
  - pause before touching code.

---

## 4. Results (2026-10-14, 23:10)

- **Shifts:** 91 started since the first one (2026-10-13 08:20). 90 ended
  ok, with no failures and no STUCK. Median about 20 minutes, busy about 80%
  of the time.
- **Bugs:** B-001 to B-173 (B-103 and B-104 are used twice).
  143 fixed, 10 open, 9 upstream, 5 triage, 2 blocked, 2 wontfix. By
  severity: 1 S1, 19 S2, 94 S3, 54 S4, plus 4 feature entries.
- **Turns:** 52 logged QA shifts and 18 feature shifts.
- **Questions:** Q-001 to Q-036. Two are open: Q-035 and Q-036.
- **Tests:** unit 341/341; the full spex suite 95/95, taking about 19
  minutes; boundary warnings held at the baseline of 14.
- **Model:** whatever Claude Code defaults to in `~/.claude/settings.json`
  (here Opus 5.5 at `xhigh` effort). `QA_MODEL=…` on the cron line pins one.

---

## 5. Lessons

**Testing**

- *Real input finds bugs that synthetic input can't.* Build the driver to
  deliver keys and clicks the way the platform does before writing charters.
- *Prove a test can fail.* Write it red first. For a test written after the
  fix, swap one hunk back (from a `/tmp` copy, not git), watch it go red, and
  put the hunk back. One commit's whole point was "Spex that can fail"
  (`fa10255`).
- *Never paper over a missed gesture with the API.* That hides the very bugs
  the loop exists to find.
- *Semantic ids go stale.* Dropped buttons keep their on-screen bounds and
  parked dialogs keep their labels. Wait for the thing to be on screen, not
  just to be known.
- *The full suite gets slower* (4 minutes at the start, 19 now). Run it every
  5 shifts and after any change to shared plumbing, and record the result in
  `STATE.md`.

**The harness**

- *Children inherit the lock.* Xvfb inherited cron's flock descriptor, so
  every tick logged "still running" while nothing ran. Close fd 9 for every
  child (`9>&-`) and add the STUCK check for a lock held past its limit.
- *Unit tests flake straight after a spex run.* `STATE.md` says to rerun,
  and why, so no shift chases it.
- *IDs collide when two writers are busy:* B-103 and B-104 exist twice.
  Leave them. Renumbering breaks every reference.

**State and handoff**

- *The baton bloats.* Cap `STATE.md` at about 80 lines. Notes that get
  dropped stay findable: `STATE.md` lists the checkpoint ids where they
  lived (`git show <ref>:qa/STATE.md`).
- *Files beat memory.* Everything a shift knows comes from `qa/`, and that
  is what makes 90 amnesiac sessions add up to one programme.

**Steering**

- *Direction beats coverage.* Left to its charters, the loop spreads evenly.
  One INBOX line about what the user actually lives in (U-004), and one about
  how they drive it (U-009), refocused everything.
- *Escalation has to be cheap to answer.* Every question carries a
  recommendation and a ready patch, so most answers are one word.
- *Upstream work waits for the human.* The loop wrote contrib patches into
  `qa/patches/`, and an interactive session landed them with approval. The
  hard boundary is what kept the user's data and siblings safe.

---

## 6. Porting this to Quillex

### What is different there

- **The data at risk is the user's own files, anywhere on disk,** plus
  Quillex's config directory (`Quillex.ConfigDir`: `$XDG_CONFIG_HOME/quillex`,
  else `~/.config/quillex`). The QA instance needs:
  - `XDG_CONFIG_HOME` pointed into `/tmp/quillex_qa/`;
  - a fixture tree of files under `/tmp/quillex_qa/files`.

  `qa up` should check `/proc/<pid>/fd` for any open file outside
  `/tmp/quillex_qa` and kill the app if it finds one. Also look for anything
  else Quillex writes under `$HOME` (recent files, session restore, logs) and
  redirect each.
- **The clipboard.** `config/test.exs` already routes copy and paste through
  `/tmp/quillex_test_clipboard`. That is safe, but the real clipboard path is
  never exercised. For an editor, clipboard bugs are core, so consider
  TodoMe's way instead: `xclip` against the Xvfb display, with
  `WAYLAND_DISPLAY` unset.
- **Ports.** Dev uses 9997 and test 9987 (`SCENIC_MCP_TEST_PORT`). Other
  worktrees run spex on 9987, so give the QA instance its own port.
- **The user's running editor.** `qlx` runs the prod release from
  `_build/prod/rel`, which has no port. `MIX_ENV=dev qlx` runs from
  `_build/dev`, so the same rule applies: shifts compile `MIX_ENV=test` only.
- **Other agents work in Quillex** (`quillex-worktrees`). Decide where the
  loop lives:
  - **(a)** in the main checkout with `qa/PAUSE` discipline, as TodoMe does;
  - **(b)** in its own worktree on a `qa/loop` branch that you merge.

  (b) isolates better when several sessions are active.
- **Existing assets to reuse:**
  - 82 spex files in `test/spex/quillex`;
  - `scripts/run_spex_quiet.sh`;
  - `AGENTS.md` (127 lines);
  - the ViewStore `status_message` pattern.
- **The focus is yours to set.** Before charters exist, say what the bread
  and butter is: typing and editing in a buffer, open and save, the file
  tree, search? Say also whether you drive Quillex by keyboard or by mouse.
  For an editor the keyboard probably matters far more than it does for
  TodoMe, and the opposite of U-009 should be written down.
- **Oracles.** TodoMe's prompt says "compare quillex". Quillex's should name
  the editors whose conventions it follows.

### Steps

1. **A setup session, before any cron line exists.**
   1. Copy `qa/bin/cron.sh`, `qa/bin/qa`, `qa/lib/qa_driver.exs`,
      `qa/lib/xgrab.py` and `qa/README.md`. Change paths, ports and the
      app-specific commands: `todos`/`view`/`reset`/`bulk` become something
      like `buffers`, `text`, `reset` (re-seed the fixture files) and
      `bigfile N`. The keyboard half of `QaDriver` carries over unchanged.
   2. **Isolation first, and prove it.** `qa up`, check the open files, try
      to make it touch the real config, `qa down`, and check nothing is left
      running.
   3. Read the code once and write `INVENTORY.md` (every control, key, rule
      and suspicion, with file:line) and `CHARTERS.md` (areas ordered by
      risk, core marked).
   4. Write `PROMPT.md` from TodoMe's. Keep the section structure, and
      rewrite:
      - the safety specifics;
      - the focus;
      - the oracles;
      - the fixture and its coordinates.
   5. Create an empty `BUGS.md` (the index and an entry template),
      `INBOX.md`, `QUESTIONS.md`, `LOG.md`, and a `STATE.md` with
      `shift-count: 0`.
   6. Run a smoke test with
      `QA_PROMPT_FILE=qa/SMOKE.md qa/bin/cron.sh`, where the prompt only
      runs `qa up`, takes one shot and runs `qa down`. Read
      `.runtime/cron.log` and the shift output.
2. **Install the cron line** and read the first two or three shift
   transcripts closely. Fix the harness interactively, pausing first.
3. **Then steer** through `INBOX.md` and `QUESTIONS.md`, and check in with an
   interactive session now and then.

### A prompt for the Quillex setup session

```text
Read /home/jedi/workbench/flx/dateme_todome_dumpme/WAYS_OF_AI_WORKING.md,
then that repo's qa/README.md, qa/PROMPT.md, qa/bin/cron.sh, qa/bin/qa and
qa/lib/qa_driver.exs. We are setting up the same autonomous QA loop for
Quillex, in this repo, following §6 of that document.

Do the setup steps in order and stop before installing the cron line.
Isolation comes first: my real files, ~/.config/quillex and my clipboard
must be unreachable from the QA instance, and `qa up` must prove it. Ask me
before choosing between the main checkout and a dedicated worktree, and
before deciding the core charters: I will tell you what the bread and
butter is. Don't commit; show me the smoke test's output when it passes.
```
