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

  describe "empty_text/2" do
    # Merlinex M-398 (F-314): with no memex open there is nothing to press n
    # for (New TODO says "No memex is open"), so the list says that instead.
    test "with no memex open says so, whatever the search" do
      assert {"No memex is open", hint} =
               TodoListPane.empty_text(%{memex?: false, all: [], search: ""}, 600)

      assert hint =~ "Open Memex"
      refute hint =~ "press n"

      assert {"No memex is open", _} =
               TodoListPane.empty_text(%{memex?: false, all: [], search: "abc"}, 600)
    end

    test "with a memex open and no TODOs still invites n" do
      assert {"No TODOs yet", "press n to make the first one"} =
               TodoListPane.empty_text(%{memex?: true, all: [], search: ""}, 600)
    end
  end

  describe "draw_empty_text/3" do
    # Merlinex M-399 (F-315): the Board draws the List's lines with no memex.
    test "draws the no-memex headline and hint" do
      frame = Widgex.Frame.new(%{pin: {0, 0}, size: {600, 400}})
      todos = %{memex?: false, all: [], search: ""}

      texts =
        Scenic.Graph.build()
        |> TodoListPane.draw_empty_text(frame, todos)
        |> Scenic.Graph.reduce([], fn
          %{module: Scenic.Primitive.Text, data: text}, acc -> [text | acc]
          _, acc -> acc
        end)

      assert "No memex is open" in texts
      assert "File \u2192 Open Memex or New Memex" in texts
    end
  end

  describe "the Calendar's + TODO on this day" do
    # Merlinex M-399 (F-315): muted with no memex open, as + New TODO.
    test "is default with a memex open and disabled with none" do
      assert TodoMe.GUI.Components.CalendarPane.add_variant(%{memex?: true}) == :default
      assert TodoMe.GUI.Components.CalendarPane.add_variant(%{memex?: false}) == :disabled
    end
  end

  describe "the tools bar's + New TODO" do
    # Merlinex M-398 (F-314): with no memex open the button is drawn muted.
    test "is primary with a memex open and disabled with none" do
      assert TodoMe.GUI.Components.ToolsBar.new_todo_variant(%{memex?: true}) == :primary
      assert TodoMe.GUI.Components.ToolsBar.new_todo_variant(%{memex?: false}) == :disabled
    end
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
