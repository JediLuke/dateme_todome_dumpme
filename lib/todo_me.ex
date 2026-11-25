defmodule TodoMe do
  @moduledoc """
  TodoMe is a Scenic TODO manager backed by a Memelex memex.

  ## The public surface

  Boundary `exports` are architectural visibility rules, not a promise of a
  stable API — but this list is deliberately short, and each entry earns its
  place:

  * `RadixCache.Sources` — a host that embeds TodoMe subscribes to these
    Scenic.PubSub sources to observe TODO and view state.
  * `RadixCache.TodoStore` / `RadixCache.ViewStore` — the stores *are* the
    headless API. Every semantic action a host can take is a function on one
    of them, and `sync/0` is how tests observe a burst of casts.
  * `GUI.Components.{TodoListPane, KanbanPane, TodoDetailsPane}` — a host
    that owns its own viewport composes these into its own scene.
  * `GUI.Components.Workspace` — or takes the whole of TodoMe as one
    component: the standalone root scene drawn in the host's frame, bars,
    dialogs and keymap included (Merlinex's Todos view).

  Nothing else is exported. In particular `Memex.TODOs` is not: storage is
  reached through store actions, so a host cannot open a second write path
  behind the stores' backs. Neither is `GUI.RootScene`: it owns the standalone
  window, which an embedding host provides itself. `Core` stays internal
  because its shapes follow `%Memelex.TidBit{}` and are free to change.

  `test/architecture/public_boundary_test.exs` asserts this list literally, so
  widening it is a deliberate act rather than a side effect.
  """

  use Boundary,
    top_level?: true,
    deps: [],
    exports: [
      RadixCache.Sources,
      RadixCache.TodoStore,
      RadixCache.ViewStore,
      GUI.Components.TodoListPane,
      GUI.Components.TodoDetailsPane,
      GUI.Components.KanbanPane,
      GUI.Components.Workspace
    ]

  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @doc "The TODOs currently passing the filter/search/sort query."
  def todos, do: TodoStore.sync().visible

  @doc "Re-read every TODO from the memex."
  def refresh, do: TodoStore.refresh()

  @doc "Create a TODO from a form map (`:title` required)."
  def create(attrs), do: TodoStore.create_todo(attrs)

  @doc "Open a TODO's details by uuid."
  def open(uuid) when is_binary(uuid), do: ViewStore.open_details(uuid)

  @doc "The Scenic.PubSub sources a host can subscribe to."
  def sources, do: %{todos: Sources.todos(), view: Sources.view()}
end
