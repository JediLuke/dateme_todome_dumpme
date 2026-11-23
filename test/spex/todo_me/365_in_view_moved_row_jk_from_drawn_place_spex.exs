defmodule TodoMe.InViewResortStepsFromDrawnPlaceSpex do
  @moduledoc """
  T-168 (list spec §4 "j/k after it", §7 item 11, designer 20261123-212402):
  T-161 part 2's old-place rule holds only when a pane edit's re-sort took the
  open TODO's row out of view (when the status line says `Moved "…"`). When
  the row stays wholly in view, `j`/`k` step from the row as drawn, as from
  any row. Before, a one-place move down (Fix the leaking tap, P2 → P3 under
  Priority high first) made `j` send the highlight *up*, to the row now drawn
  above it (QA 20261123-211602, item 5 on T-161).

  Driven by mouse and key on the nine-TODO fixture, which fits the window: a
  row press opens the TODO, the pane's Priority dropdown re-sorts it, `j`/`k`
  are typed, the pane's × shuts it. Asserted against the stores: the open
  TODO, the cursor, the row order and the status line.
  """
  use SexySpex

  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @title "Fix the leaking tap"
  # The pane's Priority options: No priority, P1, P2, P3, P5, P8, P13, …
  @p3 3
  @p13 6

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    # As spex 02: a publish during the tools bar's boot kills its dropdowns.
    Process.sleep(3_000)
    :ok
  end

  spex "j/k after an in-view re-sort of the open TODO step from where it is drawn",
    description: "the old-place rule is only for a row the re-sort took out of view",
    tags: [:list, :details, :sort, :cursor, :mouse] do
    scenario "j after a one-place move down opens the row drawn below it" do
      given_ "Fix the leaking tap opened under Priority (high first), moved by P3", context do
        {:ok, Map.merge(context, open_and_pick!(@p3))}
      end

      when_ "j is pressed", context do
        Keyboard.type("j")
        {:ok, context}
      end

      then_ "the row drawn below its new place opens", context do
        assert_opened!(context.below_now, context)
        {:ok, context}
      end
    end

    scenario "k after a one-place move down opens the row drawn above it" do
      given_ "Fix the leaking tap opened under Priority (high first), moved by P3", context do
        {:ok, Map.merge(context, open_and_pick!(@p3))}
      end

      when_ "k is pressed", context do
        Keyboard.type("k")
        {:ok, context}
      end

      then_ "the row drawn above its new place opens", context do
        assert_opened!(context.above_now, context)
        {:ok, context}
      end
    end

    scenario "k after a several-place move that stays in view opens the row drawn above it" do
      given_ "Fix the leaking tap opened under Priority (high first), moved by P13", context do
        {:ok, Map.merge(context, open_and_pick!(@p13))}
      end

      when_ "k is pressed", context do
        Keyboard.type("k")
        {:ok, context}
      end

      then_ "the row drawn above its new place opens", context do
        assert_opened!(context.above_now, context)
        {:ok, context}
      end
    end

    scenario "with the pane shut after the edit, j steps from where the row is drawn" do
      given_ "Fix the leaking tap moved by P3, then the pane's × pressed", context do
        context = Map.merge(context, open_and_pick!(@p3))
        # The pick holds the pointer for 500 ms (B-154).
        Process.sleep(600)
        AppReset.click_element_at!(:close_details)
        assert AppReset.wait_for_view(&is_nil(&1.selected_uuid)), "the × shut nothing"
        {:ok, context}
      end

      when_ "j is pressed", context do
        Keyboard.type("j")
        {:ok, context}
      end

      then_ "the cursor is on the row drawn below its new place", context do
        wanted = AppReset.todo!(context.below_now).uuid

        assert AppReset.wait_for_todos(&(&1.cursor == wanted)),
               "wanted the cursor on #{inspect(context.below_now)}; on: " <>
                 inspect(title_of(AppReset.todos(), AppReset.todos().cursor))

        {:ok, context}
      end
    end
  end

  defp open_and_pick!(option) do
    AppReset.reset!()
    AppReset.reset_view!()
    TodoStore.set_sort(:priority_high)
    assert AppReset.wait_for_todos(&(&1.sort == :priority_high and &1.search == ""))

    # The last scenario's pick holds the pointer for 500 ms (B-154).
    Process.sleep(600)
    AppReset.click_todo!(@title)
    uuid = AppReset.todo!(@title).uuid
    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the row's pane did not open"
    was = neighbours(AppReset.todos(), uuid)

    AppReset.choose_option!(:priority_select, option)

    assert AppReset.wait_for_todos(fn todos -> neighbours(todos, uuid) != was end),
           "the pane's Priority pick did not re-sort #{inspect(@title)}"

    todos = AppReset.todos()
    {above, below} = neighbours(todos, uuid)
    # Both neighbours changed: the move T-161 part 2 records.
    {was_above, was_below} = was
    assert above != was_above and below != was_below, "not a move: #{inspect({was, above})}"
    assert is_binary(above), "the row went to the top of the list"

    # The row stayed wholly in view, so nothing is said (list spec §4).
    refute AppReset.wait_for_view(
             fn view -> match?(%{text: "Moved " <> _}, view.status_message) end,
             500
           ),
           "the re-sort was announced: #{inspect(ViewStore.sync().status_message)}"

    %{uuid: uuid, above_now: title_of(todos, above), below_now: title_of(todos, below)}
  end

  defp assert_opened!(title, _context) do
    wanted = AppReset.todo!(title).uuid

    assert AppReset.wait_for_view(&(&1.selected_uuid == wanted)),
           "wanted #{inspect(title)} open; open: " <>
             inspect(title_of(AppReset.todos(), ViewStore.sync().selected_uuid))

    assert AppReset.todos().cursor == wanted
  end

  defp neighbours(todos, uuid) do
    index = Enum.find_index(todos.rows, &(&1.uuid == uuid))
    at = fn i -> if i >= 0, do: todos.rows |> Enum.at(i) |> then(&(&1 && &1.uuid)) end
    {at.(index - 1), at.(index + 1)}
  end

  defp title_of(todos, uuid), do: Enum.find_value(todos.all, &(&1.uuid == uuid && &1.title))
end
