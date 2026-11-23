defmodule TodoMe.MovedOpenTodoSaysWhereSpex do
  @moduledoc """
  T-161 part 1 (list spec §4 "An edit that re-sorts the open TODO", designer
  20261123-123201): since T-160 a pane edit that re-sorts the open TODO
  moves its row and leaves the list where it was. When the row lands out of
  view, the status line says where it went: `Moved "X" down to row N` or
  `Moved "X" up to row N`, N counting the rows as drawn from 1. A re-sort
  that keeps the row in view says nothing.

  Driven by mouse: a row press opens the TODO, the pane's Priority dropdown
  re-sorts it. Asserted against the stores (the status line's text in the
  view snapshot, the row's index in the todo snapshot).
  """
  use SexySpex

  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @bulk 60
  # The pane's Priority options: No priority, P1, P2, P3, P5, P8, P13, …
  @p13 6
  @no_priority 0

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    # As spex 02: a publish during the tools bar's boot kills its dropdowns.
    Process.sleep(3_000)
    MemexSeeder.reset_with_bulk!(@bulk)
    :ok
  end

  spex "A re-sort that takes the open TODO out of view says where it went",
    description: "Moved \"…\" down/up to row N when the row leaves view; nothing when it stays",
    tags: [:list, :status, :details, :sort, :mouse] do
    scenario "P13 under Priority (high first) moves it down out of view" do
      given_ "a row above P13 opened from mid-screen under Priority (high first)", context do
        {:ok, Map.merge(context, open_mid_row(:priority_high))}
      end

      when_ "its Priority is set to P13 in the pane", context do
        pick_p13!(context.uuid)
        {:ok, context}
      end

      then_ "the status line says it moved down, to its row as drawn", context do
        assert_moved!(context, "down")
        assert AppReset.row_y!(context.above) == context.above_y, "the list scrolled after it"
        {:ok, context}
      end
    end

    scenario "P13 under Priority (low first) moves it up out of view" do
      given_ "a row below P13 opened from mid-screen under Priority (low first)", context do
        {:ok, Map.merge(context, open_mid_row(:priority_low))}
      end

      when_ "its Priority is set to P13 in the pane", context do
        pick_p13!(context.uuid)
        {:ok, context}
      end

      then_ "the status line says it moved up, to its row as drawn", context do
        assert_moved!(context, "up")
        # Going up, the rows above its old place each shift down one and the
        # row below stays (T-160 as built; Q-114 may change this).
        assert AppReset.row_y!(context.below) == context.below_y, "the list scrolled after it"
        {:ok, context}
      end
    end

    # Reviewer 20261123-191602: the line names the row of the *last* re-sort.
    # A second edit inside the first line's few seconds must not leave it
    # naming the row the TODO has just left.
    scenario "a second re-sort at once replaces the first line with its own row" do
      given_ "a row opened from mid-screen under Priority (high first), moved by P13", context do
        context = Map.merge(context, open_mid_row(:priority_high))
        pick_p13!(context.uuid)
        {:ok, Map.put(context, :first, assert_moved!(context, "down"))}
      end

      when_ "its Priority is set at once to No priority in the pane", context do
        AppReset.choose_option!(:priority_select, @no_priority)

        assert AppReset.wait_for_todos(fn todos ->
                 AppReset.priority_of(Enum.find(todos.all, &(&1.uuid == context.uuid))) == 0
               end),
               "the pane's Priority dropdown did not clear the priority"

        {:ok, context}
      end

      then_ "the status line names the row it now has, not the first one", context do
        todos = AppReset.todos()
        to = Enum.find_index(todos.rows, &(&1.uuid == context.uuid))
        p13_row = context.first |> String.split(" to row ") |> List.last()
        assert Integer.to_string(to + 1) != p13_row, "No priority left it on the P13 row"
        way = if to + 1 > String.to_integer(p13_row), do: "down", else: "up"
        expected = ~s(Moved "#{context.title}" #{way} to row #{to + 1})

        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: ^expected}, view.status_message)
               end),
               "wanted `#{expected}` (status: #{inspect(ViewStore.sync().status_message)})"

        {:ok, context}
      end
    end

    scenario "a re-sort that keeps the row in view says nothing" do
      given_ "a nine-row search under Priority (high first), its first P1 row open", context do
        AppReset.reset_view!()
        TodoStore.set_sort(:priority_high)
        TodoStore.set_search("Bulk row 00")

        assert AppReset.wait_for_todos(fn todos ->
                 todos.sort == :priority_high and todos.search == "Bulk row 00" and
                   length(todos.rows) == 9
               end),
               "the search did not narrow the list to Bulk row 001-009"

        # The last scenario's pick holds the pointer for 500 ms (B-154).
        Process.sleep(600)
        # The first of the nine an earlier scenario did not already make P13.
        todos = AppReset.todos()

        title =
          Enum.find_value(todos.rows, fn row ->
            todo = Enum.find(todos.all, &(&1.uuid == row.uuid))
            AppReset.priority_of(todo) < 13 && todo.title
          end)

        AppReset.click_todo!(title)
        uuid = AppReset.todo!(title).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the press opened nothing"
        from = Enum.find_index(AppReset.todos().rows, &(&1.uuid == uuid))
        ViewStore.clear_status()
        {:ok, Map.merge(context, %{uuid: uuid, from: from})}
      end

      when_ "its Priority is set to P13 in the pane", context do
        pick_p13!(context.uuid)
        {:ok, context}
      end

      then_ "it has moved down the nine, still in view, and no Moved line is shown", context do
        todos = AppReset.todos()
        # An earlier scenario may have left another of the nine at P13.
        to = Enum.find_index(todos.rows, &(&1.uuid == context.uuid))
        assert to > context.from, "P13 did not re-sort the open row down the nine"

        refute AppReset.wait_for_view(
                 fn view -> match?(%{text: "Moved " <> _}, view.status_message) end,
                 1_000
               ),
               "a row still in view was announced: #{inspect(ViewStore.sync().status_message)}"

        AppReset.reset_view!()
        TodoStore.set_search("")
        TodoStore.set_sort(:default)
        {:ok, context}
      end
    end
  end

  defp open_mid_row(sort) do
    AppReset.reset_view!()
    TodoStore.set_search("")
    TodoStore.set_sort(sort)
    assert AppReset.wait_for_todos(fn todos -> todos.sort == sort and todos.search == "" end)

    # The last scenario's pick holds the pointer for 500 ms (B-154).
    Process.sleep(600)
    # A negative count wheels down the list (as spex 330).
    AppReset.scroll_list(-10)
    {x, y} = AppReset.row_point(4)
    uuid = AppReset.row_owner_at({x, round(y)})
    assert is_binary(uuid), "the press at row 4 opened nothing"
    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the row's pane did not open"

    todos = AppReset.todos()
    todo = Enum.find(todos.all, &(&1.uuid == uuid))
    # P13 has to re-sort it: under high first it goes down, under low first up.
    priority = AppReset.priority_of(todo)
    assert priority < 13, "row 4 is P#{inspect(priority)} under #{sort}"

    index = Enum.find_index(todos.rows, &(&1.uuid == uuid))
    above = title_of(todos, Enum.at(todos.rows, index - 1).uuid)
    below = title_of(todos, Enum.at(todos.rows, index + 1).uuid)
    ViewStore.clear_status()

    %{
      uuid: uuid,
      title: todo.title,
      index: index,
      above: above,
      above_y: AppReset.row_y!(above),
      below: below,
      below_y: AppReset.row_y!(below)
    }
  end

  defp pick_p13!(uuid) do
    AppReset.choose_option!(:priority_select, @p13)

    assert AppReset.wait_for_todos(fn todos ->
             AppReset.priority_of(Enum.find(todos.all, &(&1.uuid == uuid))) == 13
           end),
           "the pane's Priority dropdown did not store P13"
  end

  # The line is read once, from the snapshot the wait saw: it clears after
  # 4 s, and under a full run's load a second read can land after that
  # (FULLRUN 2026-11-24 read nil there).
  defp assert_moved!(context, way) do
    prefix = ~s(Moved "#{context.title}" #{way} to row )
    text = moved_line(prefix, System.monotonic_time(:millisecond) + 3_000)

    assert text, "no `#{prefix}N` line (status: #{inspect(ViewStore.sync().status_message)})"

    todos = AppReset.todos()
    to = Enum.find_index(todos.rows, &(&1.uuid == context.uuid))
    if way == "down", do: assert(to > context.index), else: assert(to < context.index)

    assert text == prefix <> Integer.to_string(to + 1), "the row number is not its row as drawn"
    text
  end

  defp moved_line(prefix, deadline) do
    case ViewStore.sync().status_message do
      %{text: text} when is_binary(text) ->
        if String.starts_with?(text, prefix), do: text, else: moved_line_later(prefix, deadline)

      _ ->
        moved_line_later(prefix, deadline)
    end
  end

  defp moved_line_later(prefix, deadline) do
    if System.monotonic_time(:millisecond) >= deadline do
      nil
    else
      Process.sleep(50)
      moved_line(prefix, deadline)
    end
  end

  defp title_of(todos, uuid), do: Enum.find_value(todos.all, &(&1.uuid == uuid && &1.title))
end
