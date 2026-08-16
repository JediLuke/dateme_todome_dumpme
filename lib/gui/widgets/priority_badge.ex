defmodule TodoMe.GUI.Widgets.PriorityBadge do
  @moduledoc """
  The compact priority chip on a card.

  Priority is a Fibonacci integer where lower is more urgent — one scale,
  enforced at the facade. Legacy string priorities (`"high"`) exist in old
  memex data but `Core.Query.int_priority/1` reports them as unassigned, so
  they arrive here as `nil` and draw nothing rather than inventing a rank for
  them. Three colour bands rather than a ramp, because ten shades cannot be
  ranked by eye; the number is on the chip for anyone who needs the value.
  """

  import Scenic.Primitives

  alias TodoMe.GUI.Theme

  @width 46
  @height 18

  def width, do: @width

  def draw(graph, %{priority: nil}), do: graph

  def draw(graph, %{priority: priority, at: {x, y}}) do
    graph
    |> rrect({@width, @height, Theme.radius()},
      fill: Theme.priority_color(priority),
      translate: {x, y}
    )
    |> text(label(priority),
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.chip_text_color(),
      text_align: :center,
      translate: {x + @width / 2, y + @height - 5}
    )
  end

  defp label(priority) when is_integer(priority), do: "P#{priority}"
end
