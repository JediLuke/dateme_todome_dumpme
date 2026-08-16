defmodule TodoMe.GUI.Widgets.TagsRow do
  @moduledoc """
  Tag chips for a TidBit.

  `#TODO` is filtered out: it is what makes a TidBit a TODO in the first
  place, so showing it on every row would be noise. Chips are clipped to the
  width they are given rather than wrapping onto a card that has no room.
  """

  import Scenic.Primitives

  alias TodoMe.GUI.Theme

  @todo_tags ["#TODO", "TODO", "#todo", "todo"]

  def draw(graph, %{tags: tags, at: {x, y}} = params) do
    max_width = Map.get(params, :max_width, 260)
    font_size = Map.get(params, :font_size, Theme.font_size(:small))

    tags
    |> List.wrap()
    |> Enum.reject(&(to_string(&1) in @todo_tags))
    |> Enum.reduce_while({graph, x}, fn tag, {g, cursor_x} ->
      label = to_string(tag)
      width = String.length(label) * font_size * 0.62 + Theme.space(:sm)

      if cursor_x + width > x + max_width do
        {:halt, {g, cursor_x}}
      else
        {:cont, {chip(g, label, cursor_x, y, width, font_size), cursor_x + width + 4}}
      end
    end)
    |> elem(0)
  end

  defp chip(graph, label, x, y, width, font_size) do
    graph
    |> rrect({width, font_size + 6, 3},
      fill: Theme.color(:surface_raised),
      translate: {x, y}
    )
    |> text(label,
      font: Theme.font_name(),
      font_size: font_size,
      fill: Theme.color(:text_muted),
      translate: {x + Theme.space(:xs), y + font_size + 1}
    )
  end
end
