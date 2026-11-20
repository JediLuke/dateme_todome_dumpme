defmodule TodoMe.TickKeepsScrollSpex do
  @moduledoc """
  QA B-164 (shift 20261014-174001): with the keyboard cursor scrolled out of
  view by the wheel, ticking a row's checkbox completed the right TODO, then
  the list jumped back to show the cursor. The ticked row slid out from under
  the pointer, so a second click at the same spot ticked a different TODO.

  The pane may only chase the cursor when the cursor moves (or the query
  changes); any other snapshot leaves the scroll where the user put it.
  """
  use SexySpex

  alias ScenicMcp.Probes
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

  spex "Ticking a checkbox leaves the list where it was",
    description: "the wheel parks the cursor off screen; a tick must not scroll back to it",
    tags: [:list, :scroll, :complete, :mouse] do
    scenario "two clicks on the same checkbox spot hit the same TODO" do
      given_ "the cursor on the first row, and the wheel 6 rows past it", context do
        AppReset.reset_view!()
        AppReset.scroll_list(400)
        Keyboard.chord(:key_home)

        assert AppReset.wait_for_todos(fn todos ->
                 todos.cursor == hd(todos.visible).uuid
               end),
               "Home did not put the cursor on the first row"

        AppReset.scroll_list(-12)
        Process.sleep(400)
        done = done_uuids()
        {:ok, Map.put(context, :done_before, done)}
      end

      when_ "the user ticks the third visible row's checkbox", context do
        meant = AppReset.drawn_row!(2)
        {x, y} = AppReset.row_point!(meant, @checkbox_x)
        Probes.click(x, round(y))

        assert AppReset.wait_for_todos(fn _ ->
                 MapSet.size(MapSet.difference(done_uuids(), context.done_before)) == 1
               end),
               "the checkbox click completed nothing"

        [ticked] = MapSet.to_list(MapSet.difference(done_uuids(), context.done_before))

        title = Enum.find_value(AppReset.todos().all, &(&1.uuid == ticked && &1.title))

        assert title == meant, "the press meant for #{inspect(meant)} ticked #{inspect(title)}"
        {:ok, Map.merge(context, %{ticked: ticked, y: round(y)})}
      end

      then_ "a second click on the same spot unticks the same TODO", context do
        Process.sleep(800)
        Probes.click(@checkbox_x, context.y)

        assert AppReset.wait_for_todos(fn _ -> done_uuids() == context.done_before end),
               "the second click at the same spot hit another row: the list moved " <>
                 "under the pointer (done now: #{inspect(MapSet.to_list(done_uuids()))}, " <>
                 "first tick: #{context.ticked})"

        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end

  defp done_uuids do
    AppReset.todos().all
    |> Enum.filter(&(to_string(&1.status) == "done"))
    |> MapSet.new(& &1.uuid)
  end
end
