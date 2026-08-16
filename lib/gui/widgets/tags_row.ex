defmodule TodoMe.GUI.Widgets.TagsRow do
  @moduledoc "Draws wrapping tag pills inside a frame."

  import Scenic.Primitives

  def draw(graph, %{frame: frame, tags: tags} = params) when is_list(tags) do
    font_size = Map.get(params, :font_size, 14)
    padding = Map.get(params, :padding, 8)
    gap = 5
    max_x = frame.pin.x + frame.size.width

    {graph, _, _} =
      Enum.reduce(tags, {graph, frame.pin.x, frame.pin.y}, fn tag, {g, x, y} ->
        tag = to_string(tag)
        width = String.length(tag) * font_size * 0.6 + padding
        height = font_size + padding

        {x, y} =
          if x + width > max_x and x > frame.pin.x,
            do: {frame.pin.x, y + height + gap},
            else: {x, y}

        g =
          g
          |> rrect({width, height, 6},
            fill: TodoMe.GUI.Theme.color(:surface_raised),
            translate: {x, y}
          )
          |> text(tag,
            font_size: font_size,
            font: :ibm_plex_mono,
            fill: TodoMe.GUI.Theme.color(:text_muted),
            translate: {x + padding / 2, y + font_size + 1}
          )

        {g, x + width + gap, y}
      end)

    graph
  end
end
