defmodule TodoMe.DragAutoscrollSpex do
  @moduledoc """
  A row held near the top or bottom edge of the list scrolls the list that
  way, so a TODO can be dropped onto a row that was off screen when the drag
  began. The pull starts only toward the edge the pointer moved to (a row
  grabbed at an edge doesn't run away), and the drop target follows the rows
  as they slide under a still pointer.

  From QA Q-025 piece d's "not done" (auto-scroll at the list's edges while
  dragging). Driven with real pointer presses, moves and releases.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @x 300
  # Inside the pane, a few pixels from its bottom (the status bar starts at
  # 979) and its top (the band ends at 52; T-95 part 2 took the title bar).
  @bottom_edge_y 968
  @top_edge_y 58

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp long_list! do
    MemexSeeder.reset_with_bulk!(30)
    AppReset.reset_view!()
    assert AppReset.wait_for_text?("Bulk row 001")
    Process.sleep(300)
  end

  # Press on one row and move, in steps as a hand does, until over `to_y`,
  # then keep the pointer still for `still_ms`.
  defp hold_and_park!(from_y, to_y, still_ms) do
    Probes.send_mouse_move(@x, from_y)
    Process.sleep(80)
    Probes.mouse_down(@x, from_y)
    Process.sleep(80)

    Enum.each(1..10, fn i ->
      Probes.send_mouse_move(@x, from_y + (to_y - from_y) * i / 10)
      Process.sleep(20)
    end)

    Process.sleep(still_ms)
  end

  defp release!(y) do
    Probes.mouse_up(@x, y)
    Process.sleep(400)
  end

  defp parent_uuid(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(Map.get(link, :kind)) == "subtask_of", do: Map.get(link, :uuid)
    end)
  end

  defp stored(uuid), do: Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

  defp title_of(nil), do: "nothing"
  defp title_of(uuid), do: inspect(stored(uuid).title)

  # The uuid drawn at row `index` of the tree, counted from the top or, for a
  # negative index, from the bottom.
  defp row_uuid(index) do
    rows = Enum.reject(AppReset.todos().rows, & &1.loop?)
    Enum.at(rows, index).uuid
  end

  spex "Drag a row to the list's edge",
    description: "a held row at the top or bottom edge scrolls the list",
    tags: [:subtasks, :list] do
    scenario "parked at the bottom edge, the list scrolls down to its last row" do
      given_ "a list too long for the window, at its top", context do
        long_list!()
        last = row_uuid(-1)
        held = row_uuid(1)
        {:ok, Map.merge(context, %{last: last, held: held})}
      end

      when_ "the second row is held and parked at the list's bottom edge", context do
        {_x, from_y} = AppReset.row_point(1)
        hold_and_park!(from_y, @bottom_edge_y, 3_000)
        {:ok, context}
      end

      then_ "the release there drops the TODO onto the list's last row", context do
        release!(@bottom_edge_y)

        assert AppReset.wait_for_todos(fn _todos ->
                 parent_uuid(stored(context.held)) == context.last
               end),
               "the list did not scroll to its end under a held row: the drop went onto " <>
                 title_of(parent_uuid(stored(context.held))) <>
                 ", not the last row #{title_of(context.last)}"

        {:ok, context}
      end
    end

    scenario "parked at the top edge of a scrolled list, it scrolls back to the first row" do
      given_ "a list too long for the window, scrolled ten rows down", context do
        long_list!()
        {_x, y} = AppReset.row_point(5)
        # 20 wheel steps of 30 px: whole rows, so `row_point/1` still lands
        # on a row rather than in the gap between two.
        AppReset.scroll_list(-20, x: @x, y: y)
        Process.sleep(300)
        {:ok, Map.put(context, :first, row_uuid(0))}
      end

      when_ "a row near the bottom is held and parked at the list's top edge", context do
        {_x, from_y} = AppReset.row_point(10)
        hold_and_park!(from_y, @top_edge_y, 3_000)
        {:ok, context}
      end

      then_ "the release there drops the TODO onto the list's first row", context do
        release!(@top_edge_y)

        moved =
          Enum.find(AppReset.todos().all, fn todo -> parent_uuid(todo) != nil end)

        assert moved, "the drop moved nothing"

        assert parent_uuid(moved) == context.first,
               "the list did not scroll back to its top under a held row: the drop went " <>
                 "onto #{title_of(parent_uuid(moved))}, not the first row " <>
                 title_of(context.first)

        {:ok, context}
      end
    end

    scenario "a row grabbed at the bottom edge and moved up does not scroll the list" do
      given_ "a list too long for the window, at its top", context do
        long_list!()
        {:ok, Map.put(context, :target, row_uuid(10))}
      end

      when_ "the bottom row is held at the edge, nudged up, kept there, then moved up",
            context do
        # A 12 px nudge is past the drag threshold but still inside the edge.
        hold_and_park!(@bottom_edge_y, @bottom_edge_y - 12, 1_200)
        {_x, to_y} = AppReset.row_point(10)
        Probes.send_mouse_move(@x, to_y)
        Process.sleep(300)
        release!(to_y)
        {:ok, context}
      end

      then_ "the drop lands on the row that was under the pointer", context do
        moved = Enum.find(AppReset.todos().all, fn todo -> parent_uuid(todo) != nil end)
        assert moved, "the drop moved nothing"

        assert parent_uuid(moved) == context.target,
               "the list scrolled under the held row: the drop went onto " <>
                 "#{title_of(parent_uuid(moved))}, not #{title_of(context.target)}"

        {:ok, context}
      end
    end
  end
end
