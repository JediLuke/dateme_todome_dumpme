# Repository guidance

## Structure

Production code is under `lib/core`, `lib/memex`, `lib/radix_cache`, and `lib/gui`. Unit tests are under `test/core`; black-box Scenic scenarios are under `test/spex`. `PLAN.md` is the original delivery contract and `ARCHITECTURE.md` describes the shipped design.

## Commands

Use the repository's configured Elixir/OTP toolchain. Run `mix format`, `mix compile`, and `mix test --no-start`. Scenic acceptance requires a real GLFW target: `SCENIC_LOCAL_TARGET=glfw MIX_ENV=test mix spex`, or `scripts/run_spex.sh`. Set `TODOME_LOCAL_DEPS=1` when using the local constellation checkouts.

## State architecture rules

- GUI modules never call Memelex application APIs. Use `TodoStore` actions and retained snapshots.
- Raw input stays in Scenic scenes/components; only semantic actions reach stores.
- `TodoStore` is the single collection/query commit point; `ViewStore` owns shared chrome.
- Scroll/turbo/dropdown guard/editor draft stay component-local.
- First render and push, then subscribe to Scenic.PubSub.
- Use explicit PubSub data/registration/unregistration clauses; do not hide them behind catch-alls.
- RootScene.Renderizer alone owns layer ordering. Tools render above panes; modal renders last.
- Cards must remain process components. Do not add `draw/2` to `TodoCard`, because VerticalList will bypass process creation.

## Scenic gotchas — learned the hard way

- Put `id:` and `input:` on a **shape**, never on a group. `Scenic.Primitive.Group` has no `contains_point?/2`, so a group is never hit-tested: the thing renders and silently ignores every click.
- Act on the cursor-button **press** (`{:btn_left, 1, _, _}`). Only the press is delivered to the primitive under the cursor; the release goes to whoever captured input.
- A widget's *event* id may come from its data map rather than from the graph option — `ScenicWidgets.TextField` does. Pass `id:` in both.
- Widget position comes from the parent's `translate`; the frame supplies size only. A pinned frame alone draws the widget at the component's origin.
- Scenic button themes must contain `:focus` as well as text/background/border/active/thumb. Use `TodoMe.GUI.Theme.widget_theme/1` rather than writing the map out.
- `handle_event/3` returning `{:cont, scene}` is a GenServer stop. The three-element `{:cont, event, scene}` is the continue.
- Key atoms are the driver's, not the key's name: Escape is `:key_esc`, `>` is `:key_dot` with `[:shift]`. See `scenic_driver_local/lib/from_port.ex`.
- Any parent hosting a `LukesDropDown` needs `handle_cast({:focus, id}, scene)`, or it dies when the list opens.

## Older Scenic gotchas

Translated child frames must become local `{0,0}` frames inside their parent group. Positional primitive input is not a component event. Avoid requesting global cursor-button input for cards. Rebuilding a dialog recreates text-field caret/focus; preserve keyed fields or keep drafts locally when modifying this flow. Boundary warnings are architecture failures, not lint noise.
