defmodule TodoMe.GUI.Widgets.PriorityBadge do
  @moduledoc """
  The compact priority mark on a card.

  Priority is a Fibonacci integer where lower is more urgent — one scale,
  enforced at the facade. Legacy string priorities (`"high"`) exist in old
  memex data but `Core.Query.int_priority/1` reports them as unassigned, so
  they arrive here as `nil` and draw nothing rather than inventing a rank for
  them. The mark is text, not a coloured chip (T-53): colour means status,
  and red means late.
  """

  import Scenic.Primitives

  alias TodoMe.GUI.Theme

  @width 46
  @height 18

  def width, do: @width

  def draw(graph, %{priority: nil}), do: graph

  # `right:` ends the mark at `x` (a board card's), where `at:` centres it in
  # the badge's slot (a list row's, so marks line up).
  def draw(graph, %{priority: priority, right: {x, y}}) do
    text(graph, label(priority),
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: mark_color(priority),
      text_align: :right,
      translate: {x, y + @height - 5}
    )
  end

  def draw(graph, %{priority: priority, at: {x, y}}) do
    text(graph, label(priority),
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: mark_color(priority),
      text_align: :center,
      translate: {x + @width / 2, y + @height - 5}
    )
  end

  # Red means late, and only late (DESIGN.md "Components", Priority): the
  # P-mark is plain text, P1 in `text`, every other rank in `text_muted`.
  # Which ranks are drawn at all is the list's redesign (T-104).
  defp mark_color(1), do: Theme.color(:text)
  defp mark_color(_), do: Theme.color(:text_muted)

  @doc "The mark's text: `P1`, `P13`, …"
  def label(priority) when is_integer(priority), do: "P#{priority}"
end
