defmodule TodoMe.HeldRowRowsSlideSpex do
  @moduledoc """
  A list row held over another, when another client's write slides the
  rows under the still pointer, outlines the row the pointer is over now:
  the outline and its "drop to make it a subtask" note never sit on a row
  the release would not drop onto.

  From QA B-405 (shift 20261018-113001): the wheel and the edge pull work
  the drop target out again when rows slide under the pointer (QA B-192),
  but a snapshot never did. A TODO another client added above them pushed
  every row down one; the outline rode down with its row while the
  release, which reads the row under the pointer, dropped elsewhere.
  As spex 106's wheel scenario, the slide brings the held row itself back
  under the pointer, where there is nothing to outline.

  Driven with real pointer presses, moves and releases; the new TODO is
  another memex client's, as B-403's delete.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @held "Old idea"
  @target "Pay the electricity bill"
  @prefix "Aaa slid in"
  @x 300

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  # As spex 106: the screen y of the row drawing `title`.
  defp row_y(title) do
    uuid = AppReset.todo!(title).uuid
    index = Enum.find_index(AppReset.todos().rows, &(&1.uuid == uuid and not &1.loop?))
    assert index, "#{inspect(title)} is not drawn as a row"
    {_x, y} = AppReset.row_point(index)
    y
  end

  # The TODO whose row is drawn at screen y `y`.
  defp title_at(y) do
    todos = AppReset.todos()

    todos.rows
    |> Enum.with_index()
    |> Enum.find_value(fn {row, index} ->
      {_x, row_y} = AppReset.row_point(index)
      if row_y == y and not row.loop?, do: Enum.find(todos.all, &(&1.uuid == row.uuid))
    end)
  end

  defp parent_of(uuid) do
    todo = Enum.find(AppReset.todos().all, &(&1.uuid == uuid))

    Enum.find_value(todo.links || [], fn link ->
      if to_string(Map.get(link, :kind)) == "subtask_of", do: Map.get(link, :uuid)
    end)
  end

  spex "A held list row when another client's write slides the rows",
    description: "outlines the row under the pointer, not the one carried away",
    tags: [:subtasks, :list, :memex] do
    scenario "a TODO added above the target pushes every row down one" do
      given_ "#{@held} held over #{@target}", context do
        AppReset.reset!()
        AppReset.reset_view!()
        assert AppReset.wait_for_text?(@target)
        Process.sleep(300)

        from = row_y(@held)
        to = row_y(@target)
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

        {:ok, Map.merge(context, %{held: AppReset.todo!(@held).uuid, at: to})}
      end

      when_ "another client adds a TODO that sorts above them all", context do
        # Setup, not the gesture under test: another client's write.
        MemexSeeder.write_many_as_another_client!(1, @prefix)
        Process.sleep(400)

        under = title_at(context.at)
        assert under, "no row is drawn under the pointer after the write"

        refute under.title == @target,
               "the write did not slide the rows: #{@target} is still under the pointer"

        {:ok, Map.put(context, :under, under)}
      end

      then_ "no row is outlined: the held row itself is under the pointer", context do
        assert context.under.uuid == context.held,
               "the write slid #{inspect(context.under.title)} under the pointer, not #{@held}"

        assert AppReset.wait_for_no_text?("drop to make it a subtask"),
               "the outline rode away with #{@target}, off the row under the pointer"

        {:ok, context}
      end

      when_ "the button is released where it was held", context do
        Probes.mouse_up(@x, context.at)
        Process.sleep(400)
        {:ok, context}
      end

      then_ "nothing moved", context do
        moved = Enum.filter(AppReset.todos().all, &parent_of(&1.uuid))
        assert moved == [], "the drop moved #{inspect(Enum.map(moved, & &1.title))}"
        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
