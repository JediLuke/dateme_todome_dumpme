# The TodoMe QA loop (retired)

**This loop is retired.** Nothing runs it any more; these files are its
archive. The work on TodoMe now comes from `~/workbench/todome-loop` (see
its `README.md`), whose shifts work in their own clones and land reviewed
work on `develop`.

In October 2026, a cron job started a headless Claude Code
session (a *shift*) about every ten minutes. Each shift read where the last
one stopped and exercised the app like a human QA tester. It recorded what
it found and fixed it, each fix with a spex that drove the real gesture.
Shifts never overlapped, and nothing in the loop touched the real memex, the
desktop or the clipboard. The driver, `bin/qa`, still works for driving a
test build by hand.

| File | What it is |
|------|------------|
| `PROMPT.md` | The contract every shift follows: safety rules, protocol, testing craft, fix workflow |
| `STATE.md` | The baton: what's in progress and what's next. Rewritten each shift |
| `CHARTERS.md` | The coverage map: every area of the app and how far it has been explored |
| `INVENTORY.md` | Every control, key, rule and code-level suspicion, with file:line references (built by reading the code) |
| `BUGS.md` | The findings ledger, with an index at the top |
| `INBOX.md` | **Your** bug reports and requests. Add a `## U-nnn` section; the next shift files it and puts it ahead of all other planned work |
| `QUESTIONS.md` | Decisions waiting on **you**. Answer with a line starting `ANSWER:` |
| `LOG.md` | One entry per shift, append-only |
| `bin/qa` | The driver (`qa/bin/qa help`) |
| `bin/cron.sh` | The cron entrypoint |
| `lib/` | The QaDriver module (runs inside the test app), the X screen grabber, and `xclose.py` (the window's ×) |
| `.runtime/` | Ignored by git: pids, app log, screenshots, shift transcripts, unpacked Xvfb/xclip |

## How it was run

```sh
crontab -e
# add:
*/10 * * * * /home/jedi/workbench/flx/dateme_todome_dumpme/qa/bin/cron.sh
```

Optional settings go on the cron line, before the command:

- `QA_SHIFT_MINUTES=40`: the working budget per shift. It is hard-killed
  ten minutes after that.
- `QA_MODEL=…`: the model to use.

Controlling it:

- **Pause:** `echo "working on X myself" > qa/PAUSE`. This was for whenever
  you were editing the repo yourself, because its shifts edited the same tree.
- **Resume:** `rm qa/PAUSE`.
- **Watch:** `tail -f qa/.runtime/cron.log`. Each shift's closing summary is
  in `qa/.runtime/shifts/`. Full transcripts are in Claude Code's usual
  session history, named `qa-<shift id>`.
- **After failures** (usage limits, expired auth), the loop backs off by 20
  minutes per consecutive failure, up to 3 hours, then retries by itself.
- **Overlap:** a tick that finds a shift running logs `skip: a shift is
  still running` and exits; that's the flock on `.runtime/cron.lock`. A
  shift is hard-killed at 50 minutes, so the lock can't legitimately be
  held for more than about 53. Past that, a tick logs `STUCK: …` with the
  processes holding the lock instead. Kill those by PID, and the next tick
  starts a shift.

## Reviewing what it changed

Shifts never commit, branch or stage anything. Instead,
`qa/bin/qa checkpoint` snapshots the whole working tree into `refs/qa/latest`
without touching the real index. `refs/qa/baseline` is the tree as it was
before the loop started.

```sh
git log --oneline refs/qa/latest              # one entry per fix or shift
git diff refs/qa/baseline refs/qa/latest      # everything the loop changed
git show <checkpoint>                         # one fix
qa/bin/qa changes                             # baseline → current working tree, --stat
```

Your own edits made while the loop runs show up in these diffs too, which is
another reason to pause it while you work.

## Isolation, and why each piece exists

- **Memex:** the QA app runs with `MIX_ENV=test`. `config/test.exs` pins
  `/tmp/todome_test_memex`, and `runtime.exs` ignores `TODOME_MEMEX_DIR` in
  test. `qa up` checks the app's open files and kills it if the real memex
  ever shows up.
- **Display:** it uses a private Xvfb on `:77`, unpacked from Ubuntu's
  package into `.runtime/tools`, with no sudo. Nothing appears on your screen
  and nothing steals focus.
- **Clipboard:** `WAYLAND_DISPLAY` is unset for everything the loop runs.
  The app's clipboard is Xvfb's own, through a local `xclip`.
- **Your running TodoMe:** shifts never compile `_build/dev`, which your app
  loads modules from lazily. They never kill by name, and they never touch
  port 9995.
- **RPC:** the QA node listens on 127.0.0.1 only, with a random cookie in
  `.runtime/cookie`.

## Things the harness does that the spex didn't

- **Real keystrokes.** `qa type` and `qa key` send key press, then codepoint,
  then key release, with modifiers held, the way GLFW does. The first test
  with it found B-002 (typing `?` in a title opens Help).
- **Screenshots under Xvfb.** These come from the X server. Scenic's own
  screenshot reads the GL front buffer, which is black under software GL
  (B-006).
- **The window's ×.** `qa close` sends the window the `WM_DELETE_WINDOW`
  message a window manager's close button sends (Xvfb has none), so the
  app's real `on_close` path runs and the app exits; `qa up` brings it
  back. It found B-434 (a close throws away an unsaved draft).
