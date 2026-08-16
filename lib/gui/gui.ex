defmodule TodoMe.GUI do
  @moduledoc "Boundary for reusable TodoMe Scenic components and drawing helpers."

  use Boundary,
    deps: [TodoMe.Core, TodoMe.RadixCache, TodoMe.Memex],
    exports: [
      Theme,
      Widgets.RoundedTile,
      Widgets.PriorityBadge,
      Widgets.StatusPill,
      Widgets.TagsRow,
      Widgets.KanbanColumn,
      Components.TodoCard,
      Components.TodoListPane,
      Components.TodoDetailsPane,
      Components.KanbanPane
    ]
end
