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
    test "is the rows drawn whole: six at 800x500, fourteen at 1680x1005" do
      # 366 px of list holds six 56 px rows on a 60 px pitch; 871 px, fourteen.
      assert TodoListPane.page_rows(main(800, 500)) == 6
      assert TodoListPane.page_rows(main(1680, 1005)) == 14
    end

    test "counts a row whose 4 px gap falls past the foot" do
      # Seven rows end at 6 * 60 + 56 = 416 px: a 416 px list draws them all.
      assert TodoListPane.page_rows(main(800, 416 + 134)) == 7
      assert TodoListPane.page_rows(main(800, 415 + 134)) == 6
    end

    test "is the same with the details pane open, which takes width only" do
      assert TodoListPane.page_rows(main(1680, 1005, "abc-123")) == 14
    end

    test "is at least one, so Page Down still moves in a window too short for a row" do
      assert TodoListPane.page_rows(main(800, 140)) == 1
      assert TodoListPane.page_rows(main(800, 10)) == 1
    end
  end
end
