# Pass 2 kickoff — execute `PLAN_PASS2.md` end to end

You are implementing pass 2 of TodoMe, an Elixir + Scenic TODO app backed by
memelex, in this repository (`/home/jedi/workbench/flx/dateme_todome_dumpme`,
OTP app `:todo_me`, namespace `TodoMe`). The plan is already written and
approved: **`PLAN_PASS2.md` is the contract; this file tells you how to run
it.** Read this file, then `PLAN_PASS2.md` in full, then `DEEP_DIVE.md`
(the assessment the plan answers), before touching code. Do not re-plan.

## 0. Goal, in one paragraph

Take the repository from the current `main` HEAD (a working-but-broken one-shot
build with a correct store line) to Checkpoint D of `PLAN_PASS2.md`: the
quillex-conformant topology and boundaries; the rendering contract that never
rebuilds a focused component; pure `draw/2` cards; a working create dialog and
details editor; keyboard navigation from a `Commands` table; a meaningful
Kanban board with set-status-from-card; the launcher running a prod release
that actually boots; twelve spex that drive the UI; docs that tell the truth.
Every ticket lands as a commit on `main`. Stop only when Checkpoint D holds or
you are genuinely blocked on something only the user can decide.

## 1. Environment — read before running anything

- Elixir is not on `PATH` by default. Every `mix` command needs:
  ```sh
  export PATH="$HOME/.asdf/shims:$HOME/.asdf/bin:$PATH" \
         ASDF_ERLANG_VERSION=28.1 ASDF_ELIXIR_VERSION=1.20.2-otp-28
  ```
  (P0.1 adds `.tool-versions` so this becomes automatic; until then, export.)
- Sibling repositories live under
  `/home/jedi/Telamon/telamon-home-backup/workbench/flx/` — **not** `../`.
  quillex (the house pattern), scenic-widget-contrib, memelex, scenic and
  scenic_driver_local forks, spex (sexy_spex), scenic_mcp_experimental,
  flamelex, merlinex, todo_app. Read them; **never modify them** (memelex
  exception in §4).
- memelex is always a *path* dependency (`mix.exs` `@deps_base`); everything
  else is a pinned git ref by default, or a sibling path when
  `TODOME_LOCAL_DEPS=1`. Use the pinned default unless a ticket says otherwise.
- Port **9995** is the dev scenic_mcp port; the user closes their own dev
  instance before starting you and it was verified free at kickoff. If 9995
  is busy at any point, it is *not* yours — do not kill it; skip that live
  check and say so. Test runs use port **9985** and window title
  "TodoMe (test)".
- A display exists (`DISPLAY=:1`), so spex can run. They need
  `SCENIC_LOCAL_TARGET=glfw MIX_ENV=test`, via `scripts/run_spex.sh` /
  `scripts/run_spex_quiet.sh` (P3.2 brings them to quillex parity; until
  then the current one-liners work).
- Scratch files go under the session scratchpad directory the harness gives
  you, never into the repo.

Commands you will run constantly:
```sh
mix format && mix compile                       # boundary compiler must stay quiet
MIX_ENV=test mix test --no-start                # ExUnit; run 3x before calling anything green
scripts/run_spex_quiet.sh                       # spex; failures + summary only
git add -A && git commit                        # per ticket; see §5
```

## 2. The rules that are not negotiable

From `AGENTS.md`, quillex's `AGENTS.md`, and `PLAN_PASS2.md` §3.3:

1. The store line is absolute. GUI code sends semantic actions to
   `TodoStore`/`ViewStore` and reads retained snapshots. Raw input never
   crosses it. Only `TodoMe.Memex.*` calls memelex; the boundary compiler
   enforces this once P0.2 lands — keep it quiet, and never "fix" a boundary
   warning by widening `deps`.
2. Sources are minted in `TodoMe.RadixCache.Sources` only. Snapshots are
   whole maps. One private `publish/2` per store. `sync/0` for tests.
3. Scenes and components: hydrate from `Scenic.PubSub.get`, build,
   `push_graph`, register, **then** subscribe. Explicit `:data`, `:registered`,
   `:unregistered` clauses. Never a catch-all `handle_info` on
   `{{Scenic.PubSub, _}, _}` above them.
4. Renderizer owns z-order. Delete-all + rebuild bottom-to-top **only** when
   the layer set changes; geometry-only changes go through
   `update_or_create` + `handle_put({:update_frame, f})` + `move_component`.
   A component that owns a focused input widget is never rebuilt while it may
   be focused.
5. Any parent hosting a `LukesDropDown` implements
   `handle_cast({:focus, id}, scene)`. Any child root talks to implements
   `handle_put/2`. Buttons: match `{:click, id}` only, never `:btn_pressed`.
   Never `request_input(:cursor_button)` on a pane that also puts
   `input: [:cursor_button]` on primitives (double delivery).
6. Tests never assert on `Scenic.PubSub.get` right after a cast —
   `publish/2` is asynchronous. Use `sync/0` or poll.
7. No rendered control without a spex that drives it. No spex may assert only
   that a label is visible. Tests never fall back to the programmatic API to
   paper over a failed UI gesture.
8. Docs are updated in the ticket that changes the behaviour, not at the end.
   Anything you do differently from `PLAN_PASS2.md` goes into
   `DEVIATIONS.md` with a date and a reason, in the same commit.
9. Keep `SCENICDIFF_ASSESSMENT.md` honest: every place the quillex rendering
   pattern costs you a `put_child`/`handle_put` you would rather not have
   written, add a dated line.

## 3. Decisions already made (do not reopen)

| topic | decision |
|---|---|
| Rendering | quillex's pattern applied correctly (`PLAN_PASS2.md` §3). No scenic_diff. |
| Cards | pure `draw/2` rows; the pane owns clicks by primitive id (§3.4). |
| Status | memelex column (`tidbits.status`, migration `20260816000001`, already applied in the memelex tree). `nil` = untriaged. Vocabulary via `TodoMe.Core.Status`. No sidecar tables, ever. |
| Board scope | set-status-from-card via `<`/`>` and the details dropdown. No drag. |
| Delete | `x`/Delete/button → `ScenicWidgets.ConfirmDialog` → `TodoStore.delete_todo/1`. No `dd`. |
| Keyboard | `TodoMe.GUI.Commands` table (quillex's shape + `keys` + `scope`) drives `TodoMe.GUI.Keymap`; root scene dispatches from it. |
| Theme direction | **quillex's theme**: purple/blue `:medium_slate_blue` content surfaces, darker chrome (`{35,37,47}`, `{45,45,45}`), blue highlights (`{100,160,220}`, `{0,150,255}`) for cursor/selection — the exact tokens are listed in `PLAN_PASS2.md` §7c. Tokens first (P0.5); the judgement/aesthetic pass is **not** part of this run. |
| Contrib pin | `scenic_widget_contrib` at `af27f6f316ae82f40c9aa9c1bb58483cbd3c37e2` — quillex's pin; on `origin/nice_module_attributes`, so the default git build resolves. Do not bump alone. |
| Topology | move `lib/radix_cache/` → `lib/gui/radix_cache/` now, keeping module names `TodoMe.RadixCache.*`; `TodoMe.RootScene` → `TodoMe.GUI.RootScene`. |
| Search | over `all`, not the filtered subset (§2.3). |
| Cursor | lives in `TodoStore`; `move_cursor(dir, mode)` takes the mode from the caller (§10.4). |
| Widgets | `ScenicWidgets.TextField` for every text input, `LukesDropDown`, `DatePicker`, `ModalShell`, `ConfirmDialog`, `PopupModal`, `Widgex.Scrollable`; **not** `VerticalList`. |
| Autonomy | **confirmed by the user**: run P0 → P3 straight through with full autonomy; commit per ticket; stop only at Checkpoint D or when blocked on a user-only decision. |

## 4. memelex — hands off, with one exception

- The status change is **committed** in memelex as `81c9a3e` on branch
  `agent-runtime-refactor` (schema, `to_row`/`hydrate`, `TidBit.modify/2`
  guard, `TidBit.todo_statuses/0`, migrations). The user's own WIP sits
  uncommitted beside it. Do not commit, revert, or "clean up" anything there.
- If you need something else from memelex (e.g. `:embedded?` instead of
  `:started_by_flamelex?`, LLM opt-out for embedders, the `set_status/2`
  catch-all clause, `ConstructorLogic.construct/1` accepting `meta:`), write it
  as a proposal in `MEMELEX_PROPOSALS.md` in this repo with the exact diff you
  would apply, and work around it in TodoMe. Do not apply it.

## 5. Working method

- **Order**: exactly `PLAN_PASS2.md` §9 — P0.1 … P0.5, Checkpoint A; P1.1 …
  P1.6, Checkpoint B; P2.1 … P2.4, Checkpoint C; P3.1 … P3.3, Checkpoint D.
  Within a phase you may reorder if a dependency demands it; say so in the
  commit message.
- **Per ticket**: read the relevant quillex/contrib code the plan cites
  (paths and line numbers are in `PLAN_PASS2.md` and `DEEP_DIVE.md`); write
  the tests the ticket needs; implement; `mix format`; `mix compile` with the
  boundary compiler quiet; `MIX_ENV=test mix test --no-start` three times;
  the spex named for the ticket green via `scripts/run_spex_quiet.sh`; update
  the docs the ticket touches; commit.
- **Commit messages**: imperative title ≤ 72 chars, a body that says what
  changed and why (the reasoning is the valuable part), the ticket id
  (`P1.2`) in the body, and end with
  `Co-Authored-By: Claude <noreply@anthropic.com>`. Never `--amend` a pushed
  commit (there is no remote; still, keep history linear).
- **Checkpoints**: at each one, run the whole ExUnit suite three times and
  the whole spex suite once, launch the app for real
  (`MIX_ENV=dev mix run --no-halt` on port 9995 only if the user's instance
  is not running; otherwise skip the live check and say so), and write a
  short dated entry in `CHANGELOG.md` under `0.2.0 (unreleased)`. Take one
  screenshot per checkpoint via scenic_mcp
  (`{"action":"take_screenshot","format":"path","filename":"…"}` to the test
  port; the file lands asynchronously) and keep it under the scratchpad, not
  the repo.
- **When something in the plan turns out to be wrong** (a widget API differs,
  a boundary can't be satisfied, a Scenic behaviour bites): do the smallest
  thing that keeps the plan's *intent*, log it in `DEVIATIONS.md` in the same
  commit, and carry on. Do not silently drop a feature; if you must defer one,
  say which and why in `DEVIATIONS.md` and in the final report.
- **When you are blocked** on something only the user can decide (a
  destructive action outside this repo, a memelex change you cannot work
  around, a real conflict between two plan sections): stop, state the
  question and your recommendation, and end the turn. Everything else, decide
  and log.

## 6. Verification protocol for "done" (Checkpoint D)

All of the following, in this order, with output pasted into the final report:

1. `mix format --check-formatted` clean; `mix compile` with **zero**
   TodoMe warnings and no boundary output (memelex's upstream warnings are
   not yours).
2. `MIX_ENV=test mix test --no-start` — green **five** runs in a row.
3. `scripts/run_spex_quiet.sh` — all twelve spex green in one run.
4. `bin/todome --rebuild` builds the prod release; `bin/todome` (detached)
   boots it against `~/.todome/memex/TodoMeDev` and the log shows the memelex
   migration and TodoStore loading; `bin/todome -f` foreground works; the
   staleness warning fires after touching a file under `lib/`.
5. Live check on the running app through scenic_mcp: open the dialog, type
   20 characters, confirm all 20 land and `inspect_viewport` script count is
   stable before/after cancel; toggle Kanban with the real data and confirm
   the board has non-empty status columns; `j`×5, Enter, Esc round-trip.
6. `git log --oneline` from `17bc6cc` to HEAD reads as the ticket list.
7. `ARCHITECTURE.md`, `AGENTS.md`, `TodoMe-BasePrompt.md`, `README.md`,
   `CHANGELOG.md`, `DEVIATIONS.md`, `SCENICDIFF_ASSESSMENT.md` describe the
   code as it now is. Grep them for "sidecar", "VerticalList", "pending",
   "process component" and fix any stale claim.

## 7. Final report

End with a report the user can read cold: what shipped per checkpoint, the
verification output from §6, every entry added to `DEVIATIONS.md`, the
`MEMELEX_PROPOSALS.md` list, what you deferred and why, and the three things
you would do first in the aesthetic pass. Keep it factual; if something is
not green, say so with the output.

## 8. Reference map

| need | read |
|---|---|
| the contract | `PLAN_PASS2.md` |
| why each item exists | `DEEP_DIVE.md` (defect ids D1–D18 are referenced throughout the plan) |
| the house pattern | `quillex/ARCHITECTURE.md`, `quillex/AGENTS.md`, `quillex/lib/gui/radix_cache/*`, `quillex/lib/gui/scenes/root/qlx_root_scene_renderizer.ex:120-235, 506-580`, `quillex/lib/utils/commands.ex`, `quillex/test/app_runtime_mode_test.exs`, `quillex/test/architecture/public_boundary_test.exs`, `quillex/test/support/test_helpers/app_reset.ex`, `quillex/bin/qlx`, `quillex/rel/env.sh.eex`, `quillex/scripts/run_spex*.sh` |
| widgets | `scenic-widget-contrib/lib/components/{text_field/text_field.ex, spare_parts/lukes_drop_down.ex, date_picker/date_picker.ex, modal_shell.ex, confirm_dialog.ex, popup_modal.ex, tab_bar/tab_bar.ex}`, `scenic-widget-contrib/lib/widgex/{structs/frame.ex, utils/frame_utils.ex, scroll/scrollable.ex}`, `scenic-widget-contrib/WIDGEX_GUIDE.md` |
| feature reference | `merlinex/docs/flamelex-my-todos.md`, `flamelex/docs/todo_keyboard_navigation_plan.md`, `todo_app/lib/gui/scenes/root/root_scene.ex` (moduledoc: function vs process components, double-input rule) |
| data layer | `memelex/lib/api/my_todos.ex`, `memelex/lib/structs/memex_concepts/tidbit.ex`, `memelex/lib/memelex/wiki_sqlite.ex`, `memelex/priv/repo/migrations/` |
| pass-1 history | `PLAN.md`, `FABLE_KICKOFF_PROMPT.md`, `DEVIATIONS.md` |
