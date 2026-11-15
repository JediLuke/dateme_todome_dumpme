defmodule TodoMe.EscCancelsRowDragSpex do
  @moduledoc """
  Esc during a list-row drag cancels it: the drop outline goes, and the
  release that follows moves nothing and opens nothing. The Esc belongs to
  the drag alone: the details pane the user had open stays open, as it
  would not if the root's own Esc had run too. Once the drag is cancelled,
  Esc and dragging work as before.

  From QA Q-025 piece d's leftover ("Esc to cancel a drag"). Driven with real
  pointer presses, moves and releases, and a real Esc key press and release.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @parent "Plan the cobalt expedition"
  @moved "Old idea"
  @open "Water the plants"
  @x 300

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    :ok
  end

  defp fresh! do
    AppReset.reset!()
    AppReset.reset_view!()
    assert AppReset.wait_for_text?(@parent)
    Process.sleep(300)
  end

  # As spex 106: the screen y of the row drawing `title`.
  defp row_y(title) do
    uuid = AppReset.todo!(title).uuid
    index = Enum.find_index(AppReset.todos().rows, &(&1.uuid == uuid and not &1.loop?))
    assert index, "#{inspect(title)} is not drawn as a row"
    {_x, y} = AppReset.row_point(index)
    y
  end

  defp hold_and_move!(from_y, to_y) do
    Probes.send_mouse_move(@x, from_y)
    Process.sleep(80)
    Probes.mouse_down(@x, from_y)
    Process.sleep(80)

    Enum.each(1..10, fn i ->
      Probes.send_mouse_move(@x, from_y + (to_y - from_y) * i / 10)
      Process.sleep(20)
    end)

    Process.sleep(300)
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

  defp stored(title), do: Enum.find(AppReset.todos().all, &(&1.title == title))

  defp status_text, do: get_in(AppReset.view(), [:status_message, :text])

  defp open_pane! do
    AppReset.click_todo!(@open)
    uuid = AppReset.todo!(@open).uuid
    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "#{inspect(@open)} did not open"
    Process.sleep(300)
    uuid
  end

  spex "Esc cancels a list-row drag",
    description: "Esc while a row is held over another drops nothing",
    tags: [:subtasks, :list, :keyboard] do
    scenario "Esc mid-drag cancels it, and the open pane stays open" do
      given_ "a TODO open in the pane, and a row held over another", context do
        fresh!()
        open = open_pane!()
        hold_and_move!(row_y(@moved), row_y(@parent))

        assert AppReset.wait_for_text?("drop to make it a subtask"),
               "no drop-target note while a row is held over another"

        {:ok, Map.put(context, :open, open)}
      end

      when_ "Esc is pressed with the button still down", context do
        Keyboard.chord(:key_esc)
        Process.sleep(300)
        {:ok, context}
      end

      then_ "the drop note goes, and the pane is still open", context do
        assert AppReset.wait_for_no_text?("drop to make it a subtask"),
               "the drop note is still drawn after Esc"

        assert AppReset.view().selected_uuid == context.open,
               "Esc during the drag also closed the details pane"

        {:ok, context}
      end

      when_ "the button is released over the other row", context do
        release!(row_y(@parent))
        {:ok, context}
      end

      then_ "nothing moved, nothing else opened, and no move is reported", context do
        Process.sleep(300)
        assert parent_uuid(stored(@moved)) == nil, "the cancelled drag still moved the TODO"
        assert AppReset.view().selected_uuid == context.open, "the release opened a TODO"
        refute (status_text() || "") =~ "Moved", "status line: #{inspect(status_text())}"
        {:ok, context}
      end
    end

    scenario "after a cancelled drag, Esc and dragging work as before" do
      given_ "a drag cancelled with Esc and released", context do
        fresh!()
        open_pane!()
        hold_and_move!(row_y(@moved), row_y(@parent))
        assert AppReset.wait_for_text?("drop to make it a subtask")
        Keyboard.chord(:key_esc)
        Process.sleep(300)
        release!(row_y(@parent))
        {:ok, context}
      end

      when_ "Esc is pressed again", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "it closes the pane, as Esc does", context do
        assert AppReset.wait_for_view(&(&1.selected_uuid == nil)),
               "Esc no longer reaches the app after a cancelled drag"

        {:ok, context}
      end

      when_ "the row is dragged onto the other again and released", context do
        hold_and_move!(row_y(@moved), row_y(@parent))
        assert AppReset.wait_for_text?("drop to make it a subtask")
        release!(row_y(@parent))
        {:ok, context}
      end

      then_ "this drop goes through", context do
        parent = AppReset.todo!(@parent).uuid

        assert AppReset.wait_for_todos(fn _todos -> parent_uuid(stored(@moved)) == parent end),
               "a drag after a cancelled one did not move the TODO"

        {:ok, context}
      end
    end
  end
end
