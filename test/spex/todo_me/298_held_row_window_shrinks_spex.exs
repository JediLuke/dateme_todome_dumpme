defmodule TodoMe.HeldRowWindowShrinksSpex do
  @moduledoc """
  A list row held over another stays over that row when the window
  shrinks under it: the list does not scroll after the cursor's row from
  under the held pointer, and the release drops onto the row the outline
  marked.

  From QA B-411 (shift 20261018-151001, C-15's "resize mid-drag"). A
  resize that leaves the cursor's row below the list's new foot scrolls
  the list to it (QA B-352). B-406 and B-409 stopped every other chase
  while a row or the scrollbar thumb is held; the resize path still
  chased, and never moved the drop target with the rows, so the release
  made the held TODO a subtask of a row the pointer was not over.

  Driven with real pointer presses, moves and releases; the shrink is the
  driver's reshape event, as a tiling window manager sends when another
  window opens beside this one.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder, ViewportResizer}

  @prefix "Zz filler"
  @x 300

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

  defp row_uuid(index), do: Enum.at(AppReset.todos().rows, index).uuid

  defp row_y(index) do
    {_x, y} = AppReset.row_point(index)
    y
  end

  defp parent_of(uuid) do
    todo = Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

    Enum.find_value(todo.links || [], fn link ->
      if to_string(Map.get(link, :kind)) == "subtask_of", do: Map.get(link, :uuid)
    end)
  end

  defp title_of(nil), do: nil

  defp title_of(uuid),
    do: Enum.find_value(AppReset.todos().all, &(&1.uuid == uuid && &1.title))

  spex "A held list row when the window shrinks",
    description: "the list stays put under the pointer; the drop lands on the outlined row",
    tags: [:subtasks, :list, :resize] do
    scenario "the cursor's row near the list's foot, the window made 300 px shorter" do
      given_ "the cursor on row 12, and row 0 held over row 3", context do
        ViewportResizer.resize(1680, 1005)
        AppReset.reset!()
        AppReset.reset_view!()
        # Setup: enough rows that the list scrolls once the window shrinks.
        MemexSeeder.write_many_as_another_client!(20, @prefix)
        assert AppReset.wait_for_text?("#{@prefix} 0001")
        Process.sleep(500)

        cursor = row_uuid(12)
        Probes.click(@x, row_y(12))

        assert AppReset.wait_for_todos(&(&1.cursor == cursor)),
               "the press on row 12 did not put the cursor there"

        Process.sleep(500)

        held = row_uuid(0)
        target = row_uuid(3)
        from = row_y(0)
        to = row_y(3)
        Probes.send_mouse_move(@x, from)
        Process.sleep(80)
        Probes.mouse_down(@x, from)
        Process.sleep(80)

        Enum.each(1..10, fn i ->
          Probes.send_mouse_move(@x, from + (to - from) * i / 10)
          Process.sleep(20)
        end)

        Process.sleep(300)

        assert AppReset.wait_for_text?("drop to make it a subtask"),
               "no drop-target note while a row is held over another"

        {:ok, Map.merge(context, %{held: held, target: target, at: to})}
      end

      when_ "the window shrinks to 705 px tall, the button still down", context do
        ViewportResizer.resize(1680, 705)
        Process.sleep(800)
        {:ok, context}
      end

      then_ "the drag is still live", context do
        assert AppReset.wait_for_text?("drop to make it a subtask"),
               "the shrink ended the drag"

        {:ok, context}
      end

      when_ "the button is released where it was held", context do
        Probes.mouse_up(@x, context.at)
        Process.sleep(500)
        {:ok, context}
      end

      then_ "the held TODO is a subtask of the row it was held over", context do
        parent = parent_of(context.held)

        assert parent == context.target,
               "the drop made #{inspect(title_of(context.held))} a subtask of " <>
                 "#{inspect(title_of(parent))}, not #{inspect(title_of(context.target))}: " <>
                 "the shrink scrolled the list from under the held pointer"

        ViewportResizer.resize(1680, 1005)
        MemexSeeder.delete_prefixed_as_another_client!(@prefix)
        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
