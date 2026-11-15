defmodule TodoMe.GUI.Widgets.RoundedTile do
  @moduledoc "Draws a two-line rounded information tile."

  import Scenic.Primitives

  def draw(graph, %{frame: frame, line1: line1, line2: line2} = params) do
    margin = Map.get(params, :margin, 10)
    radius = Map.get(params, :radius, 10)
    font_size = Map.get(params, :font_size, 16)
    text_color = Map.get(params, :text_color, TodoMe.GUI.Theme.color(:text_inverse))
    border_color = Map.get(params, :border_color, TodoMe.GUI.Theme.color(:border))
    inner_width = frame.size.width - margin * 2
    inner_height = frame.size.height - margin * 2
    inner_x = frame.pin.x + margin
    inner_y = frame.pin.y + margin
    text_x = inner_x + inner_width / 2
    # Text sits on an alphabetic baseline, its glyphs centred about 0.36 em
    # above it (as `Button` sets its label), so each line's baseline is half
    # a line pitch from the middle plus that. The plain `∓ font_size / 2`
    # set the pair 12 px from the top and 20 px from the foot (QA B-375).
    pitch = font_size + 4
    text_y_line1 = inner_y + inner_height / 2 - pitch / 2 + font_size * 0.36
    text_y_line2 = inner_y + inner_height / 2 + pitch / 2 + font_size * 0.36

    # A 1 px theme border, as on every other box; it was a 3 px black frame.
    styles =
      [stroke: {1, border_color}, translate: {inner_x, inner_y}]
      |> maybe_fill(Map.get(params, :fill_color))

    graph
    |> rrect({inner_width, inner_height, radius}, styles)
    |> text(to_string(line1),
      font_size: font_size,
      fill: text_color,
      font: :ibm_plex_mono,
      translate: {text_x, text_y_line1},
      text_align: :center
    )
    |> text(to_string(line2),
      font_size: font_size,
      fill: text_color,
      font: :ibm_plex_mono,
      translate: {text_x, text_y_line2},
      text_align: :center
    )
  end

  defp maybe_fill(styles, nil), do: styles
  defp maybe_fill(styles, color), do: Keyword.put(styles, :fill, color)
end
