defmodule TodoMe.LaptopWindowDescriptionLinesSpex do
  @moduledoc """
  In a 1366×768 window, the commonest laptop screen, the details pane shows
  a four-line description whole.

  From QA B-410 (shift 20261018-143001, C-15 at 1366×768): with History left
  out for height, the Subtasks section starts 110 px lower than the
  description's reserve assumed, but the box stayed one line: "the fern by
  the window is looking sorry for itself… +3 more lines" over about 100 px
  of empty pane.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  @title "Water the plants"
  @description "the fern by the window is looking sorry for itself\nline two of the note\nline three of the note\nline four: the end"
  @two_lines "the tap under the sink\nthe second line of the note"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  spex "A laptop-sized window shows a short description whole",
    description: "the description box takes the room History leaves",
    tags: [:details, :resize, :layout] do
    scenario "1366×768: a four-line description, opened by a press on its row" do
      given_ "a 1366×768 window and Water the plants with a four-line description",
             context do
        ViewportResizer.resize(1366, 768)
        Process.sleep(900)
        AppReset.reset!()
        TodoStore.set_sort(:default)
        todo = AppReset.todo!(@title)
        # Setup, not the gesture under test: the description by the store.
        TodoStore.update_todo(todo.uuid, %{description: @description})

        assert AppReset.wait_for_todos(fn _todos ->
                 AppReset.todo!(@title).data == @description
               end),
               "the store did not take the description"

        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "its row is pressed", context do
        AppReset.click_todo!(@title)

        assert AppReset.wait_for_view(&(&1.selected_uuid == context.uuid)),
               "the TODO did not open"

        {:ok, context}
      end

      then_ "all four lines are drawn, with no \"more lines\" marker", context do
        assert AppReset.wait_for_text_matching?(~r/^line two of the note$/),
               "the pane did not draw the description's second line"

        assert AppReset.wait_for_text_matching?(~r/^line four: the end$/),
               "the pane did not draw the description's last line"

        refute Enum.any?(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/more lines?$/)),
               "the pane still says the description has more lines"

        {:ok, context}
      end
    end
  end

  # QA F-002 (T-62): from 788 px tall History is drawn, and the box fell back
  # to its reserve while the Subtasks section under it was empty: at
  # 1280×800 a two-line description showed one line, "… +1 more line".
  spex "A 1280-wide window from 788 to 810 tall shows a two-line description whole",
    description: "the description takes the room an empty Subtasks section leaves",
    tags: [:details, :resize, :layout] do
    scenario "1280 wide at 788, 800 and 810 tall: a two-line description" do
      given_ "Water the plants with a two-line description and no subtasks", context do
        ViewportResizer.resize(1280, 800)
        Process.sleep(900)
        AppReset.reset!()
        TodoStore.set_sort(:default)
        todo = AppReset.todo!(@title)
        # Setup, not the gesture under test: the description by the store.
        TodoStore.update_todo(todo.uuid, %{description: @two_lines})

        assert AppReset.wait_for_todos(fn _todos ->
                 AppReset.todo!(@title).data == @two_lines
               end),
               "the store did not take the description"

        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "its row is pressed", context do
        AppReset.click_todo!(@title)

        assert AppReset.wait_for_view(&(&1.selected_uuid == context.uuid)),
               "the TODO did not open"

        {:ok, context}
      end

      then_ "both lines are drawn at every height, with no \"more line\" marker", context do
        for height <- [788, 800, 810] do
          ViewportResizer.resize(1280, height)
          Process.sleep(900)

          assert AppReset.wait_for_text_matching?(~r/^the second line of the note$/),
                 "1280×#{height}: the pane did not draw the description's second line"

          refute Enum.any?(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/more lines?$/)),
                 "1280×#{height}: the pane still says the description has more lines"
        end

        {:ok, context}
      end
    end
  end
end
