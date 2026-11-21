defmodule TodoMe.GUI.TodoListPaneTest do
  @moduledoc """
  The list pane's pure geometry. Page Up/Down's step is the rows the pane
  draws whole (QA B-395): a fixed ten skipped rows in a short window.
  """
  use ExUnit.Case, async: true

  alias TodoMe.GUI.Components.TodoListPane
  alias TodoMe.GUI.RootScene.Renderizer

  defp main(width, height, selected_uuid \\ nil) do
    frame = Widgex.Frame.new(%{pin: {0, 0}, size: {width, height}})
    Renderizer.frames(%{frame: frame, view: %{mode: :list, selected_uuid: selected_uuid}}).main
  end

  describe "page_rows/1" do
    test "is the rows drawn whole: seven at 800x500, fifteen at 1680x1005" do
      # Under the band and above the status bar (78 px of chrome since the
      # title bar went, T-95 part 2), 422 px of list holds seven 56 px rows on
      # a 60 px pitch; 927 px, fifteen.
      assert TodoListPane.page_rows(main(800, 500)) == 7
      assert TodoListPane.page_rows(main(1680, 1005)) == 15
    end

    test "counts a row whose 4 px gap falls past the foot" do
      # Seven rows end at 6 * 60 + 56 = 416 px: a 416 px list draws them all.
      assert TodoListPane.page_rows(main(800, 416 + 78)) == 7
      assert TodoListPane.page_rows(main(800, 415 + 78)) == 6
    end

    test "is the same with the details pane open, which takes width only" do
      assert TodoListPane.page_rows(main(1680, 1005, "abc-123")) == 15
    end

    test "is at least one, so Page Down still moves in a window too short for a row" do
      assert TodoListPane.page_rows(main(800, 140)) == 1
      assert TodoListPane.page_rows(main(800, 10)) == 1
    end
  end
end
