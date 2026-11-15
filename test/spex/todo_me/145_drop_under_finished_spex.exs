defmodule TodoMe.DropUnderFinishedSpex do
  @moduledoc """
  Dragging an open TODO onto a Done or Cancelled one is allowed, but the
  drop note says so before the release: "drop: its parent is done" (or
  "cancelled") in place of "drop to make it a subtask". The release moves
  it at once, with no confirm, and neither TODO's status changes.

  From QA Q-040 (the user's answer: "Option 2. Allow the drop, but warn
  before the release"). Driven with real pointer presses, moves and
  releases, as spex 106.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.AppReset

  @moved "Water the plants"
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
    assert AppReset.wait_for_text?(@moved)
    Process.sleep(300)
  end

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

  defp drop_onto!(parent_title, note) do
    fresh!()
    parent = AppReset.todo!(parent_title)
    to_y = row_y(parent_title)
    hold_and_move!(row_y(@moved), to_y)

    assert AppReset.wait_for_text?(note),
           "no #{inspect(note)} while #{inspect(@moved)} is held over #{inspect(parent_title)}"

    refute AppReset.wait_for_text?("drop to make it a subtask", 300),
           "the plain drop note is drawn over a #{parent.status} row"

    assert parent_uuid(stored(@moved)) == nil, "holding alone wrote something"
    release!(to_y)

    assert AppReset.wait_for_todos(fn _todos -> parent_uuid(stored(@moved)) == parent.uuid end),
           "#{inspect(@moved)} was not moved under #{inspect(parent_title)}"

    assert get_in(AppReset.view(), [:status_message, :text]) ==
             ~s(Moved "#{@moved}" under "#{parent_title}")

    assert AppReset.wait_for_no_text?(note)
    assert stored(@moved).status == "in_progress"
    assert stored(parent_title).status == parent.status
  end

  spex "Drop under a finished TODO",
    description: "the drop note warns before a release under a done or cancelled TODO",
    tags: [:subtasks, :list] do
    scenario "held over a Done row, the note warns; the release moves it with no confirm" do
      given_ "the fixture list", context do
        {:ok, context}
      end

      then_ "dropping onto \"Shipped it\" warns, then moves", context do
        drop_onto!("Shipped it", "drop: its parent is done")
        {:ok, context}
      end
    end

    scenario "held over a Cancelled row, the note names cancelled" do
      given_ "the fixture list", context do
        {:ok, context}
      end

      then_ "dropping onto \"Cancelled thing\" warns, then moves", context do
        drop_onto!("Cancelled thing", "drop: its parent is cancelled")
        {:ok, context}
      end
    end
  end
end
