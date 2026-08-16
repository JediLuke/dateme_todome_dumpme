defmodule TodoMe.GUI.Widgets.StatusPill do
  @moduledoc """
  A small coloured dot and label for a TODO's status.

  Untriaged (`nil`) draws nothing: an app whose default state is a label
  saying "untriaged" on every row is mostly labels. The dot appears when a
  TODO has actually been triaged.
  """

  import Scenic.Primitives

  alias TodoMe.GUI.Theme

  def draw(graph, %{status: nil}), do: graph

  def draw(graph, %{status: status, at: {x, y}} = params) do
    label = Map.get(params, :label, status)

    graph
    |> circle(4, fill: Theme.status_color(status), translate: {x + 4, y + 6})
    |> text(label,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {x + 14, y + 10}
    )
  end
end
