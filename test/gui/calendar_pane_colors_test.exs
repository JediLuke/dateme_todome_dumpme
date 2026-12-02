defmodule TodoMe.GUI.Components.CalendarPaneColorsTest do
  @moduledoc """
  Today's cell on the calendar holds the day number, the TODO count and the
  mark's dot like any other day, so each must read on today's fill as it
  does on a plain cell: text 4.5:1, the dot 3:1, in both modes (Merlinex
  M-419, F-334: the count's grey on done's green could hardly be read).
  """
  # put_mode/1 sets the mode for the whole node.
  use ExUnit.Case, async: false

  alias TodoMe.GUI.Components.CalendarPane
  alias TodoMe.GUI.Theme

  test "the day number, the count and the dot read on today's fill, in both modes" do
    before = Theme.mode()

    try do
      for mode <- Theme.modes() do
        Theme.put_mode(mode)
        colors = CalendarPane.month_colors()

        for {fg, floor} <- [text: 4.5, text_muted: 4.5, mark: 3.0] do
          r = ratio(Map.fetch!(colors, fg), colors.today)

          assert r >= floor,
                 "#{fg} on today's fill (#{mode}) reaches #{Float.round(r, 2)}, under #{floor}"
        end
      end
    after
      Theme.put_mode(before)
    end
  end

  defp ratio(a, b) do
    [la, lb] = Enum.map([a, b], &luminance/1)
    (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
  end

  defp luminance({r, g, b}) do
    [r, g, b]
    |> Enum.map(fn c ->
      s = c / 255
      if s <= 0.03928, do: s / 12.92, else: :math.pow((s + 0.055) / 1.055, 2.4)
    end)
    |> then(fn [r, g, b] -> 0.2126 * r + 0.7152 * g + 0.0722 * b end)
  end
end
