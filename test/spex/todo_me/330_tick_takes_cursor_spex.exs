defmodule TodoMe.TickTakesCursorSpex do
  @moduledoc """
  QA F-001 (T-52, shift 20261115-094358): ticking a row's checkbox left the
  cursor where it was, often on a row the wheel had scrolled out of sight,
  so the next `space` completed that TODO and nothing on screen changed.
  With no cursor at all, the tick sent it to row 1, just as far away.

  A tick takes the cursor to the ticked row, as a click on the row does,
  without opening it; `space` then acts on the TODO the user just touched.
  The ticked row is under the pointer, so nothing scrolls (QA B-164).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @bulk 60
  @checkbox_x 16

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    # As spex 02: a publish during the tools bar's boot kills its dropdowns.
    Process.sleep(3_000)
    MemexSeeder.reset_with_bulk!(@bulk)
    :ok
  end

  spex "A checkbox tick takes the cursor, so space acts on what was ticked",
    description: "the cursor off screen, or none; tick a row, press space",
    tags: [:list, :scroll, :complete, :mouse, :keyboard] do
    scenario "the cursor on row 1, scrolled out of sight" do
      given_ "the cursor on the first row, and the wheel past it", context do
        AppReset.reset_view!()
        AppReset.scroll_list(400)
        Keyboard.chord(:key_home)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.cursor == hd(todos.visible).uuid
               end),
               "Home did not put the cursor on the first row"

        first = AppReset.todos().cursor
        AppReset.scroll_list(-12)
        Process.sleep(400)
        {:ok, Map.merge(context, %{first: first, done_before: done_uuids()})}
      end

      when_ "the user ticks the third row on screen", context do
        {:ok, Map.put(context, :ticked, tick_third_row!(context.done_before))}
      end

      then_ "the cursor is on the ticked TODO, and space reopens it", context do
        assert_space_acts_on_ticked!(context)
        refute context.first in done_uuids(), "space completed the off-screen first row"
        AppReset.reset_view!()
        {:ok, context}
      end
    end

    scenario "no cursor at all" do
      given_ "the list scrolled and the cursor cleared", context do
        AppReset.reset_view!()
        AppReset.scroll_list(-12)
        TodoStore.set_cursor(nil)
        assert AppReset.wait_for_todos(&is_nil(&1.cursor)), "the cursor did not clear"
        Process.sleep(400)

        {:ok,
         Map.merge(context, %{first: hd(AppReset.todos().visible).uuid, done_before: done_uuids()})}
      end

      when_ "the user ticks the third row on screen", context do
        {:ok, Map.put(context, :ticked, tick_third_row!(context.done_before))}
      end

      then_ "the cursor is on the ticked TODO, not on row 1, and space reopens it", context do
        assert_space_acts_on_ticked!(context)
        refute context.first in done_uuids(), "space completed row 1"
        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end

  defp tick_third_row!(done_before) do
    meant = AppReset.drawn_row!(2)
    {x, y} = AppReset.row_point!(meant, @checkbox_x)
    Probes.click(x, round(y))

    assert AppReset.wait_for_todos(fn _ ->
             MapSet.size(MapSet.difference(done_uuids(), done_before)) == 1
           end),
           "the checkbox click completed nothing"

    [ticked] = MapSet.to_list(MapSet.difference(done_uuids(), done_before))

    title = Enum.find_value(AppReset.todos().all, &(&1.uuid == ticked && &1.title))

    assert title == meant, "the press meant for #{inspect(meant)} ticked #{inspect(title)}"
    ticked
  end

  defp assert_space_acts_on_ticked!(context) do
    assert AppReset.wait_for_todos(&(&1.cursor == context.ticked)),
           "the tick left the cursor on #{inspect(AppReset.todos().cursor)}, " <>
             "not on the ticked #{context.ticked}"

    # The pane stays shut: the tick opens nothing.
    assert AppReset.wait_for_view(&is_nil(&1.selected_uuid)), "the tick opened the TODO"

    Process.sleep(800)
    Keyboard.chord(:key_space)

    assert AppReset.wait_for_todos(fn _ -> done_uuids() == context.done_before end),
           "space did not reopen the ticked TODO (done now: " <>
             "#{inspect(MapSet.to_list(done_uuids()))}, ticked: #{context.ticked})"
  end

  defp done_uuids do
    AppReset.todos().all
    |> Enum.filter(&(to_string(&1.status) == "done"))
    |> MapSet.new(& &1.uuid)
  end
end
