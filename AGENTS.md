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

## Scenic gotchas

Translated child frames must become local `{0,0}` frames inside their parent group. Positional primitive input is not a component event. Avoid requesting global cursor-button input for cards. Rebuilding a dialog recreates text-field caret/focus; preserve keyed fields or keep drafts locally when modifying this flow. Boundary warnings are architecture failures, not lint noise.
