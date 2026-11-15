defmodule TodoMe.HeldRowOpenTodoChasedSpex do
  @moduledoc """
  A list row held over another, with the details pane open, stays over
  that row when another client's write re-sorts the open TODO off screen:
  the list does not chase the open TODO from under the held pointer, and
  the release drops onto the row the outline marked.

  From QA B-406 (shift 20261018-120001), next to B-405's fix: a write that
  takes the open TODO's row out of view scrolls the list after it (QA
  B-175, Q-037), on the grounds that the pointer is in the details pane.
  During a row drag it is in the list. The chase ran after the drop target
  was worked out, so the outline rode away with its row, and the release,
  which reads the row under the pointer, made the held TODO a subtask of a
  row nobody had outlined.

  Driven with real pointer presses, moves and releases; the rename is
  another memex client's, as B-405's write.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @open "Read Widgex guide"
  @renamed "Zzzz Read Widgex guide"
  @held "Old idea"
  @target "Pay the electricity bill"
  @prefix "Zz filler"
  @x 300

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  # As spex 293: the screen y of the row drawing `title`, list unscrolled.
  defp row_y(title) do
    uuid = AppReset.todo!(title).uuid
    index = Enum.find_index(AppReset.todos().rows, &(&1.uuid == uuid and not &1.loop?))
    assert index, "#{inspect(title)} is not drawn as a row"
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

  spex "A held list row when a write re-sorts the open TODO off screen",
    description: "the list stays put under the pointer; the drop lands on the outlined row",
    tags: [:subtasks, :list, :memex] do
    scenario "the open TODO is renamed to sort last, below the fold" do
      given_ "#{@open} open, and #{@held} held over #{@target}", context do
        AppReset.reset!()
        AppReset.reset_view!()
        # Setup: enough rows that the last one is below the fold.
        MemexSeeder.write_many_as_another_client!(20, @prefix)
        assert AppReset.wait_for_text?("#{@prefix} 0001")
        Process.sleep(300)

        open = AppReset.todo!(@open).uuid
        AppReset.click_todo!(@open)

        assert AppReset.wait_for_view(&(&1.selected_uuid == open)),
               "the press on #{@open}'s row did not open it"

        assert AppReset.wait_for_todos(&(&1.cursor == open)),
               "the cursor is not on #{@open}, so no write to it is chased"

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

      when_ "another client renames the open TODO so it sorts last", context do
        # Setup, not the gesture under test: another client's write.
        MemexSeeder.rename_as_another_client!(@open, @renamed)
        Process.sleep(600)

        assert List.last(AppReset.todos().rows).uuid == AppReset.todo!(@renamed).uuid,
               "the rename did not sort the open TODO last"

        {:ok, context}
      end

      then_ "the drag is still live", context do
        # The note is drawn even when scrolled out of view, so this proves
        # only that the write did not end the drag; the drop below is the
        # check that matters.
        assert AppReset.wait_for_text?("drop to make it a subtask"),
               "the write ended the drag"

        {:ok, context}
      end

      when_ "the button is released where it was held", context do
        Probes.mouse_up(@x, context.at)
        Process.sleep(500)
        {:ok, context}
      end

      then_ "#{@held} is a subtask of #{@target}, the row it was held over", context do
        parent = title_of(parent_of(context.held))

        assert parent == @target,
               "the drop made #{@held} a subtask of #{inspect(parent)}: " <>
                 "the list chased the open TODO from under the held pointer"

        MemexSeeder.delete_prefixed_as_another_client!(@prefix)
        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
