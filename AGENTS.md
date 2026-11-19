# Repository guidance

## Structure

Production code is under `lib/core` (pure domain), `lib/memex` (the only
Memelex callers), and `lib/gui` (everything Scenic, including the RadixCache
stores — they are frontend state). Unit tests mirror that layout under
`test/`; black-box Scenic scenarios are in `test/spex`.

`PLAN.md` is the pass-1 contract and `PLAN_PASS2.md` the pass-2 one;
`DEEP_DIVE.md` is the assessment between them and `ARCHITECTURE.md` describes
what shipped. `DEVIATIONS.md` records every departure from a plan, with the
reason — read it before assuming a difference is an oversight.

## Commands

`.tool-versions` pins erlang 28.1 / elixir 1.20.2-otp-28; a shell without the
version manager's shims on PATH will use the wrong Elixir.

```sh
mix format && mix compile          # the boundary compiler must stay quiet
MIX_ENV=test mix test --no-start   # unit tests, no viewport
scripts/run_spex_quiet.sh          # spex against a real window; failures only
bin/todome -f                      # run it
```

Set `TODOME_LOCAL_DEPS=1` to build against the sibling constellation
checkouts instead of the pinned revisions. calendex is pinned by revision
from its local repository, `/home/jedi/workbench/flx/calendex`;
`CALENDEX_PATH=<dir>` (or `TODOME_LOCAL_DEPS=1`) builds against a working
copy instead. Moving its pin is `mix.exs` plus
`MIX_ENV=test mix deps.update calendex`.

## State architecture rules

- GUI modules never call Memelex. Use store actions and retained snapshots.
  The boundary compiler enforces this; widening a `deps` list to silence it is
  never the fix.
- Raw input stays in scenes and components; only semantic actions reach
  stores, and a store must not be able to tell which key or click produced one.
- `TodoStore` is the single collection/query commit point; `ViewStore` owns
  chrome. Each publishes whole snapshots through one private `publish/2`.
- Drafts, scroll, hover and dropdown guards stay component-local. If it has
  one consumer and no meaning outside it, it does not belong in a store.
- Hydrate from `Scenic.PubSub.get`, build, `push_graph`, *then* subscribe.
- Match PubSub `:data`, `:registered` and `:unregistered` explicitly; never a
  catch-all above them.
- `GUI.RootScene.Renderizer` alone owns layer order. Rebuild only when the
  layer set changes; otherwise message the surviving children.
- Cards are pure `draw/2`, not components. The pane owns their clicks.
- Tests never read `Scenic.PubSub.get/1` straight after a cast — `publish/2`
  is asynchronous. Use `sync/0` or poll.

## Scenic gotchas — learned the hard way

- Put `id:` and `input:` on a **shape**, never on a group.
  `Scenic.Primitive.Group` has no `contains_point?/2`, so a group is never
  hit-tested: the thing renders and silently ignores every click.
- Act on the cursor-button **press** (`{:btn_left, 1, _, _}`). Only the press
  is delivered to the primitive under the cursor; the release goes to whoever
  captured input.
- A widget's *event* id may come from its data map rather than from the graph
  option — `ScenicWidgets.TextField` does. Pass `id:` in both, or its events
  arrive as `{:text_changed, nil, text}` and match nothing.
- Widget position comes from the parent's `translate`; the frame supplies size
  only. A pinned frame alone draws the widget at the component's origin.
- Scenic button themes must contain `:focus` as well as text, background,
  border, active and thumb. Use `TodoMe.GUI.Theme.widget_theme/1`.
- `handle_event/3` returning `{:cont, scene}` is a GenServer stop. The
  three-element `{:cont, event, scene}` is the continue.
- Key atoms are the driver's, not the key's name: Escape is `:key_esc` and `>`
  is `:key_dot` with `[:shift]`. See `scenic_driver_local/lib/from_port.ex`.
- Any parent hosting a `LukesDropDown` needs `handle_cast({:focus, id}, scene)`
  or it dies when the list opens.
- Never `request_input(:cursor_button)` in a component whose primitives already
  carry `input:` — every click arrives twice.
- Do not rebuild a component's graph in response to a reframe that only moved
  it: the parent's translate has already moved it, and rebuilding recreates
  every child widget, including any that hold focus.

## Testing rules

- Every rendered control has a spex that *drives* it. A spex that only asserts
  a label is visible proves nothing — that is how pass 1 shipped a create
  dialog that could not create.
- Spex assert against the store or storage wherever that is the thing that
  matters, and against the screen only for what is genuinely visual.
- Spex are black-box: the `TodoMe.Spex` boundary cannot see `Core` or `GUI`.
  Compute what you need from the snapshot.
- Reset through the stores, never by clicking. A reset that depends on the UI
  working cannot run before a test of the UI.
- Tests must never fall back to the programmatic API to paper over a failed
  gesture.
- `test/known-red` lists the tests already red on `develop`, so the gate fails
  only on new failures. A fix removes its line; no branch adds one to go green.

## QA loop

`qa/` holds an autonomous QA programme: cron starts a headless shift every
~10 minutes that follows `qa/PROMPT.md`, drives a test-mode instance on a
private Xvfb display through `qa/bin/qa`, and records its state in
`qa/STATE.md`, `qa/BUGS.md`, `qa/CHARTERS.md` and `qa/QUESTIONS.md`. Unless
`qa/PAUSE` exists, a shift may be editing this tree. See `qa/README.md`.
`qa/bin/qa` is also the quickest way to drive the app by hand in a session:
`qa/bin/qa up`, `type`, `key`, `click`, `shot`, `todos`.
