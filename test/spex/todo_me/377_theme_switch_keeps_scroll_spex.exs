defmodule TodoMe.ThemeSwitchKeepsScrollSpex do
  @moduledoc """
  A Day / Night switch changes colour only (T-177 part 3, QA F-050; shell
  spec §4, §7 item 11). The switch rebuilds every layer, and the list's
  scroll and each board column's scroll lived only in their panes, so a
  list wheeled down to row 40 came back at its top after Day, and a board
  column likewise. The same rows must be drawn after the switch as before.

  All by mouse, as Luke works: the wheel over the list (or over the board's
  column of filler rows), ⋯, Day. The check is the rows a press can reach,
  top to bottom (`AppReset.drawn_rows/0`), before and after.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder, ViewportResizer}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    ViewportResizer.resize(1680, 1005)
    Process.sleep(900)

    on_exit(fn ->
      ViewStore.set_theme(:night)
      ViewStore.show_list()
      AppReset.reset!()
    end)

    :ok
  end

  spex "A theme switch keeps the list's and the board's scroll",
    description: "rows wheeled into view stay drawn through Day (T-177 part 3)",
    tags: [:menubar, :mouse, :theme, :scroll] do
    scenario "the list wheeled down, then ⋯ → Day" do
      given_ "night, the list with 60 filler rows, wheeled well down", context do
        start!()
        top = AppReset.drawn_rows()
        AppReset.scroll_list(-12, x: 400, y: 500)
        rows = wait_for_rows_moved!(top, "the wheel did not scroll the list")
        {:ok, Map.put(context, :rows, rows)}
      end

      when_ "⋯ opens the menu and Day is pressed", context do
        press_day!()
        {:ok, context}
      end

      then_ "the list draws the same rows it drew before the switch", context do
        assert_same_rows!(context.rows, "the list")
        {:ok, context}
      end
    end

    scenario "a board column wheeled down, then ⋯ → Day" do
      given_ "night, the board, the filler rows' column wheeled down", context do
        start!()
        AppReset.press_element!(:view_seg_kanban)
        assert AppReset.wait_for_view(&(&1.mode == :kanban)), "the press did not show the board"
        Process.sleep(900)

        {x, _y} =
          AppReset.element_point!({:todo_card, AppReset.todo!(MemexSeeder.bulk_title(1)).uuid})

        top = AppReset.drawn_rows()
        AppReset.scroll_list(-12, x: round(x), y: 500)
        rows = wait_for_rows_moved!(top, "the wheel did not scroll the board's column")
        {:ok, Map.put(context, :rows, rows)}
      end

      when_ "⋯ opens the menu and Day is pressed", context do
        press_day!()
        {:ok, context}
      end

      then_ "the board draws the same cards it drew before the switch", context do
        assert_same_rows!(context.rows, "the board")
        {:ok, context}
      end
    end
  end

  defp start! do
    AppReset.reset!()
    AppReset.reset_view!()
    assert AppReset.wait_for_view(&(&1.theme == :night)), "the reset left the app by day"
    MemexSeeder.seed_bulk!(60)
    TodoStore.set_cursor(nil)
    assert AppReset.wait_for_todos(&(length(&1.all) >= 60 and &1.cursor == nil), 10_000)
    # The reset rebuilds the layers; let it settle before the first press.
    Process.sleep(900)
  end

  defp wait_for_rows_moved!(top, message) do
    rows =
      Enum.reduce_while(1..20, top, fn _try, _rows ->
        rows = AppReset.drawn_rows()

        if rows != top and rows != [] do
          {:halt, rows}
        else
          Process.sleep(150)
          {:cont, rows}
        end
      end)

    assert rows != top, message
    rows
  end

  defp press_day! do
    {x, y} = AppReset.element_point!(:main_menu_button)
    Probes.click(x, y)
    assert AppReset.wait_for_text?("Keyboard shortcuts"), "the dots opened no menu"
    Process.sleep(300)

    {x, y} = AppReset.element_point!({:main_menu_theme, :day})
    Probes.click(x, y)
    assert AppReset.wait_for_view(&(&1.theme == :day)), "the press on Day did not switch"
  end

  # The view says day before the root has rebuilt the layers, and the old
  # pane still draws the old rows until then: a read straight away would
  # pass on the old pane (it did, red check 181816). So wait out the
  # rebuild first, then poll: it can take seconds under load (reviewer
  # 110402).
  defp assert_same_rows!(before, what) do
    Process.sleep(2_500)

    after_rows =
      Enum.reduce_while(1..60, [], fn _try, _rows ->
        rows = AppReset.drawn_rows()

        if rows == before do
          {:halt, rows}
        else
          Process.sleep(150)
          {:cont, rows}
        end
      end)

    assert after_rows == before,
           "the switch moved #{what}'s scroll: it drew #{inspect(Enum.take(before, 3))}…, " <>
             "after Day #{inspect(Enum.take(after_rows, 3))}…"

    ViewStore.set_theme(:night)
    assert AppReset.wait_for_view(&(&1.theme == :night)), "the theme did not go back to night"
  end
end
