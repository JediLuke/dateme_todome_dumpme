defmodule TodoMe.MovedOpenTodoStepsFromOldPlaceSpex do
  @moduledoc """
  T-161 part 2 (list spec §4 "j/k after it", designer 20261123-123201): when
  a pane edit re-sorts the open TODO out of its place, `j` goes to the row
  that followed it before the edit and `k` to the row that preceded it, and
  the list does not scroll. Before, `j` stepped from the row's new place and
  the list jumped after it there: the chase T-160 stopped, one key later. A
  row press ends it: `j` then steps from the pressed row.

  Driven by mouse and key: a row press opens the TODO, the pane's Priority
  dropdown re-sorts it, `j`/`k` are typed. Asserted against the stores (the
  open TODO and cursor) and the rows' drawn y (no scroll).
  """
  use SexySpex

  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @bulk 60
  # The pane's Priority options: No priority, P1, P2, P3, P5, P8, P13, …
  @p13 6

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    # As spex 02: a publish during the tools bar's boot kills its dropdowns.
    Process.sleep(3_000)
    MemexSeeder.reset_with_bulk!(@bulk)
    :ok
  end

  spex "j/k after a re-sort of the open TODO step from the place it left",
    description: "j opens the row that followed it, k the one that preceded it; no scroll",
    tags: [:list, :details, :sort, :cursor, :mouse] do
    scenario "j after P13 opens the row that followed it" do
      given_ "a row opened from mid-screen under Priority (high first), moved down by P13",
             context do
        context = Map.merge(context, open_mid_row())
        pick_p13!(context.uuid)
        {:ok, context}
      end

      when_ "j is pressed", context do
        Keyboard.type("j")
        {:ok, context}
      end

      then_ "the row that followed it opens, and the list has not scrolled", context do
        assert_opened!(context.below, context)
        {:ok, context}
      end
    end

    scenario "k after P13 opens the row that preceded it" do
      given_ "a row opened from mid-screen under Priority (high first), moved down by P13",
             context do
        context = Map.merge(context, open_mid_row())
        pick_p13!(context.uuid)
        {:ok, context}
      end

      when_ "k is pressed", context do
        Keyboard.type("k")
        {:ok, context}
      end

      then_ "the row that preceded it opens, and the list has not scrolled", context do
        assert_opened!(context.above, context)
        {:ok, context}
      end
    end

    scenario "a row press after the re-sort ends it: j steps from the pressed row" do
      given_ "a row moved down by P13, then the row above its old place pressed", context do
        context = Map.merge(context, open_mid_row())
        pick_p13!(context.uuid)
        # The pick holds the pointer for 500 ms (B-154).
        Process.sleep(600)
        AppReset.click_todo!(context.above)
        above = AppReset.todo!(context.above).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == above)), "the press opened nothing"
        {:ok, context}
      end

      when_ "j is pressed", context do
        Keyboard.type("j")
        {:ok, context}
      end

      then_ "the row after the pressed one opens: the row that took the moved one's place",
            context do
        assert_opened!(context.below, context)
        {:ok, context}
      end
    end
  end

  defp open_mid_row do
    AppReset.reset_view!()
    TodoStore.set_search("")
    TodoStore.set_sort(:priority_high)

    assert AppReset.wait_for_todos(fn todos ->
             todos.sort == :priority_high and todos.search == ""
           end)

    # The last scenario's pick holds the pointer for 500 ms (B-154).
    Process.sleep(600)
    # A negative count wheels down the list (as spex 330 and 363).
    AppReset.scroll_list(-10)
    {x, y} = AppReset.row_point(4)
    uuid = AppReset.row_owner_at({x, round(y)})
    assert is_binary(uuid), "the press at row 4 opened nothing"
    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the row's pane did not open"

    todos = AppReset.todos()
    todo = Enum.find(todos.all, &(&1.uuid == uuid))
    priority = AppReset.priority_of(todo)
    assert priority < 13, "row 4 is P#{inspect(priority)}: P13 would not re-sort it"

    index = Enum.find_index(todos.rows, &(&1.uuid == uuid))
    above = title_of(todos, Enum.at(todos.rows, index - 1).uuid)
    below = title_of(todos, Enum.at(todos.rows, index + 1).uuid)

    %{uuid: uuid, title: todo.title, above: above, above_y: AppReset.row_y!(above), below: below}
  end

  defp pick_p13!(uuid) do
    AppReset.choose_option!(:priority_select, @p13)

    assert AppReset.wait_for_todos(fn todos ->
             AppReset.priority_of(Enum.find(todos.all, &(&1.uuid == uuid))) == 13
           end),
           "the pane's Priority dropdown did not store P13"
  end

  defp assert_opened!(title, context) do
    wanted = AppReset.todo!(title).uuid

    assert AppReset.wait_for_view(&(&1.selected_uuid == wanted)),
           "wanted #{inspect(title)} open; open: " <>
             inspect(title_of(AppReset.todos(), ViewStore.sync().selected_uuid))

    assert AppReset.todos().cursor == wanted
    # The row above the moved one's old place is drawn where it was.
    assert AppReset.row_y!(context.above) == context.above_y, "the list scrolled"
  end

  defp title_of(todos, uuid), do: Enum.find_value(todos.all, &(&1.uuid == uuid && &1.title))
end
