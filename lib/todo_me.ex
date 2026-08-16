defmodule TodoMe do
  @moduledoc """
  TodoMe is a Scenic TODO manager backed by a Memelex memex.

  Its public embedding API grows with the implementation. Internal Boundary
  exports describe architectural visibility, not a stable API promise.
  """

  use Boundary,
    top_level?: true,
    deps: [],
    exports: [
      Core,
      Core.Query,
      Core.Sort,
      Core.Kanban,
      Core.Dates,
      Core.Validate,
      Memex.Boot,
      Memex.TODOs,
      RadixCache.Sources,
      RadixCache.TodoStore,
      RadixCache.ViewStore,
      GUI.Theme,
      GUI.Components.TodoCard,
      GUI.Components.TodoListPane,
      GUI.Components.TodoDetailsPane,
      GUI.Components.KanbanPane
    ]

  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  def todos, do: TodoStore.sync().visible
  def refresh, do: TodoStore.refresh()
  def create(attrs), do: TodoStore.create_todo(attrs)
  def open(uuid) when is_binary(uuid), do: ViewStore.open_details(uuid)
  def sources, do: %{todos: Sources.todos(), view: Sources.view()}
end
