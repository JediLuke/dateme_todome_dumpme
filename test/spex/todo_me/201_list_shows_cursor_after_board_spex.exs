defmodule TodoMe.ListShowsCursorAfterBoardSpex do
  @moduledoc """
  Back from the board, the list shows the cursor's row.

  From QA B-305 (shift 20261017-004001): with 309 TODOs, "Bulk row 288"
  (row 22) pressed in the list, then Tab to the board and Tab back, the
  list came back at its top with the highlighted row out of view, so
  space ("space done" in the hints) completed a TODO nobody could see.
  The board already scrolls to a cursor kept from the list (QA B-234); the
  list didn't for one kept from the board. Here at 800×400, where the
  fixture's 9 rows overflow; the check is a press on the list's bottom row
  slot, which must open the cursor's TODO.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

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

  spex "The list shows its cursor after the board", tags: [:list, :kanban, :scroll] do
    scenario "the cursor on the last row, then Tab to the board and back" do
      given_ "the list at 800×400 under Default, the cursor on its last row", context do
        TodoStore.set_sort(:default)
        assert AppReset.wait_for_todos(&(&1.sort == :default))
        ViewportResizer.resize(800, 400)
        Process.sleep(800)
        last = AppReset.todos().visible |> List.last()
        TodoStore.set_cursor(last.uuid)
        assert AppReset.wait_for_todos(&(&1.cursor == last.uuid))
        Process.sleep(400)
        {:ok, Map.put(context, :last, last)}
      end

      when_ "Tab opens the board and Tab brings the list back", context do
        Keyboard.chord(:key_tab)
        assert AppReset.wait_for_view(fn view -> view.mode == :kanban end)
        Process.sleep(600)
        Keyboard.chord(:key_tab)
        assert AppReset.wait_for_view(fn view -> view.mode == :list end)
        Process.sleep(800)
        assert AppReset.todos().cursor == context.last.uuid
        {:ok, context}
      end

      then_ "a press on the list's bottom row slot opens the cursor's TODO", context do
        # The list runs from y 108 to the status bar at 374; its last 60 px
        # row slot is 314-374.
        Probes.click(300, 344)

        assert AppReset.wait_for_view(fn view -> view.selected_uuid == context.last.uuid end),
               "the bottom slot opened #{inspect(AppReset.view().selected_uuid)}, not " <>
                 "#{inspect(context.last.title)}: the list came back at its top, the cursor's " <>
                 "row out of view"

        {:ok, context}
      end
    end
  end
end
