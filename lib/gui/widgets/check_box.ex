defmodule TodoMe.GUI.Widgets.CheckBox do
  @moduledoc """
  The one-click complete affordance on a card.

  Three of the four earlier iterations drew a checkbox that was not clickable
  (merlinex's `render_todo_item/6` draws one, `handle_click_internal/6` has no
  hit test for it), so completing a TODO meant opening it and using a
  dropdown. Here the box carries its own `input:` and its own id, so the pane
  can act on it without knowing where it was drawn.
  """

  import Scenic.Primitives

  alias TodoMe.GUI.Theme

  @size 16

  def size, do: @size

  def draw(graph, %{checked?: checked?, at: {x, y}, id: id}) do
    group(
      graph,
      fn g ->
        g
        # The id and input live on the rectangle, not the group: groups have
        # no geometry and are never hit-tested, so a checkbox whose group
        # carried them would draw fine and never respond.
        |> rrect({@size, @size, 3},
          id: id,
          fill: if(checked?, do: Theme.color(:success), else: :clear),
          stroke: {1, if(checked?, do: Theme.color(:success), else: Theme.color(:text_muted))},
          input: [:cursor_button]
        )
        |> tick(checked?)
      end,
      translate: {x, y}
    )
  end

  defp tick(graph, false), do: graph

  defp tick(graph, true) do
    line(graph, {{3, 8}, {7, 12}}, stroke: {2, Theme.color(:text_inverse)})
    |> line({{7, 12}, {13, 4}}, stroke: {2, Theme.color(:text_inverse)})
  end
end
