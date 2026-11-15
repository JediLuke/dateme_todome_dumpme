defmodule TodoMe.ListShowsCursorAfterShrinkSpex do
  @moduledoc """
  A window that shrinks keeps the list's cursor row in view.

  From QA B-352 (shift 20261017-160001): with the cursor on the last of
  the fixture's 9 rows at 1680×1005, shrinking the window to 1100×560
  left the list at its top, rows 1-7 drawn and the highlighted row below
  the status bar, so space ("space done" in the hints) completed a TODO
  nobody could see. The board keeps its cursor's card in view on a shrink
  (QA B-237); the list only clamped its offset. Here at 800×400; the check
  is a press on the list's bottom row slot, which must open the cursor's
  TODO.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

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

  spex "The list keeps its cursor in view when the window shrinks",
    tags: [:list, :scroll, :resize] do
    scenario "the cursor on the last row, then the window shrinks" do
      given_ "the list at 1680×1005 under Default, the cursor on its last row", context do
        ViewportResizer.resize(1680, 1005)
        Process.sleep(800)
        TodoStore.set_sort(:default)
        assert AppReset.wait_for_todos(&(&1.sort == :default))
        last = AppReset.todos().visible |> List.last()
        TodoStore.set_cursor(last.uuid)
        assert AppReset.wait_for_todos(&(&1.cursor == last.uuid))
        Process.sleep(400)
        {:ok, Map.put(context, :last, last)}
      end

      when_ "the window shrinks to 800×400", context do
        ViewportResizer.resize(800, 400)
        Process.sleep(1_000)
        assert AppReset.todos().cursor == context.last.uuid
        {:ok, context}
      end

      then_ "a press on the list's bottom row slot opens the cursor's TODO", context do
        # The list runs from y 108 to the status bar at 374; its last 60 px
        # row slot is 314-374.
        Probes.click(300, 344)

        assert AppReset.wait_for_view(fn view -> view.selected_uuid == context.last.uuid end),
               "the bottom slot opened #{inspect(AppReset.view().selected_uuid)}, not " <>
                 "#{inspect(context.last.title)}: the shrink left the list at its top, the " <>
                 "cursor's row out of view"

        {:ok, context}
      end
    end
  end
end
