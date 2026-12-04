defmodule TodoMe.GUI.Components.ToolsBarLayoutTest do
  # Merlinex M-614 (F-510): below about 840 px the band ran off the window,
  # + New TODO cut and the ⋯ button past the right edge.
  use ExUnit.Case, async: true

  alias TodoMe.GUI.Components.{MainMenu, ToolsBar}

  defp frame(width), do: Widgex.Frame.new(%{pin: {0, 0}, size: {width, 44}})

  test "the ⋯ button stays inside the band down to 740 px" do
    for width <- [740, 760, 800, 840, 900, 1000, 1600] do
      at = ToolsBar.layout(frame(width))

      assert at.dots_x + MainMenu.button_size() <= width,
             "at #{width} px the dots end at #{at.dots_x + MainMenu.button_size()}"

      assert at.new_x + at.new_width < at.dots_x, "at #{width} px + New TODO meets the dots"
    end
  end

  test "a wide band keeps the full + New TODO label, a narrow one a square +" do
    assert %{new_label: "+ New TODO", new_width: 140} = ToolsBar.layout(frame(1600))
    assert %{new_label: "+ New TODO"} = ToolsBar.layout(frame(900))
    assert %{new_label: "+", new_width: 40} = ToolsBar.layout(frame(760))
  end
end
