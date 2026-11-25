defmodule TodoMe.GUI do
  @moduledoc """
  Everything Scenic: the root scene, its renderizer, the RadixCache stores
  (frontend state, hence under `lib/gui/`), and the components and drawing
  helpers.

  This boundary deliberately does **not** depend on `TodoMe.Memex`. That is
  the store line, made a compile error: GUI code that wants data asks a store
  for it, and a store is the only thing that may reach storage. When the
  compiler complains here, the fix is a new store action, never a wider
  `deps` list.
  """

  use Boundary,
    deps: [TodoMe.Core, TodoMe.RadixCache],
    exports: [
      Theme,
      RootScene,
      Widgets.RoundedTile,
      Widgets.PriorityBadge,
      Widgets.StatusPill,
      Widgets.TagsRow,
      Widgets.KanbanColumn,
      Widgets.TodoCard,
      Components.TodoListPane,
      Components.TodoDetailsPane,
      Components.KanbanPane,
      Components.Workspace
    ]
end
