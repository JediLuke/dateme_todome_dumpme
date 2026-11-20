defmodule TodoMe.GUI.Widgets.KanbanColumn do
  @moduledoc "Draws one clipped Kanban column and its card components."

  import Scenic.Primitives

  def draw(graph, %{frame: frame, title: title, count: count, items: items}) do
    group(
      graph,
      fn g ->
        g =
          g
          |> rect(frame.size.box, fill: TodoMe.GUI.Theme.color(:surface))
          |> rect({frame.size.width, 28}, fill: TodoMe.GUI.Theme.color(:surface_raised))
          |> text("#{title} (#{count})",
            font_size: TodoMe.GUI.Theme.font_size(:heading),
            font: :ibm_plex_mono,
            fill: TodoMe.GUI.Theme.color(:text),
            translate: {6, 21}
          )

        Enum.reduce(items, g, fn {module, args}, acc ->
          module.add_to_graph(acc, args)
        end)
      end,
      translate: frame.pin.point,
      scissor: frame.size.box
    )
  end
end
