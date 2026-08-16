defmodule TodoMe.GUI.Widgets.PriorityBadge do
  @moduledoc "Draws the compact priority marker used by TODO cards."

  import Scenic.Primitives

  def draw(graph, %{priority: nil}), do: graph

  def draw(graph, %{priority: priority, at: {x, y}}) do
    {color, label} = badge(priority)

    graph
    |> rect({60, 20}, fill: color, translate: {x, y})
    |> text(label,
      font_size: 12,
      font: :ibm_plex_mono,
      fill: :black,
      text_align: :center,
      translate: {x + 30, y + 14}
    )
  end

  defp badge(p) when is_integer(p) and p <= 3, do: {:red, "P#{p}"}
  defp badge(p) when is_integer(p) and p <= 6, do: {:orange, "P#{p}"}
  defp badge(p) when is_integer(p), do: {:green, "P#{p}"}
  defp badge("high"), do: {:red, "HIGH"}
  defp badge("medium"), do: {:orange, "MED"}
  defp badge("low"), do: {:green, "LOW"}
  defp badge(p) when is_binary(p), do: {:grey, String.upcase(p)}
  defp badge(_), do: {:grey, "?"}
end
