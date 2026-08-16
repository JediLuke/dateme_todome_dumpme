defmodule TodoMe.GUI.Widgets.StatusPill do
  @moduledoc "Draws a TODO status label."

  import Scenic.Primitives

  def draw(graph, %{status: nil}), do: graph

  def draw(graph, %{status: status, at: {x, y}}) do
    text(graph, "Status: #{status}",
      font_size: 12,
      font: :ibm_plex_mono,
      fill: color(status),
      translate: {x, y + 12}
    )
  end

  defp color(status) when status in [:done, "done"], do: :dark_green
  defp color(status) when status in [:in_progress, "in_progress"], do: :dark_blue
  defp color(status) when status in [:blocked, "blocked"], do: :orange
  defp color(status) when status in [:cancelled, "cancelled"], do: :grey
  defp color(_), do: :black
end
