defmodule TodoMe.DragRowIntoRowSpex do
  @moduledoc """
  Dragging one list row onto another makes the held TODO that row's
  subtask: past a small movement threshold the row under the pointer is
  outlined with "drop to make it a subtask", and the release writes the
  `subtask_of` link (and a history line naming the old parent), opens the new
  parent so the moved row stays in view, and says what moved where. A drop
  onto the held TODO's own subtask is refused with a status line; a press
  released in place is still the click that opens the TODO.

  From QA Q-025 piece d (the user's answer: "We should support dragging (so
  drag one "into" another is how we then make it a subtask)"). Driven with
  real pointer presses, moves and releases.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @parent "Plan the cobalt expedition"
  @moved "Old idea"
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

  # The screen y of the row drawing `title`, from the tree's rows (a subtask
  # under an open parent is a row that `visible` does not order the same way).
  defp row_y(title) do
    uuid = AppReset.todo!(title).uuid
    index = Enum.find_index(AppReset.todos().rows, &(&1.uuid == uuid and not &1.loop?))
    assert index, "#{inspect(title)} is not drawn as a row"
    {_x, y} = AppReset.row_point(index)
    y
  end

  # Press on one row and move, in steps as a hand does, until over `to_y`.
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

  defp drag!(from_title, onto_title) do
    to_y = row_y(onto_title)
    hold_and_move!(row_y(from_title), to_y)
    release!(to_y)
  end

  defp parent_uuid(todo) do
    Enum.find_value(todo.links || [], fn link ->
      if to_string(Map.get(link, :kind)) == "subtask_of", do: Map.get(link, :uuid)
    end)
  end

  defp stored(title), do: Enum.find(AppReset.todos().all, &(&1.title == title))

  defp status_text, do: get_in(AppReset.view(), [:status_message, :text])

  # As spex 45 and 102: the field's origin may come back in the pane's
  # coordinates.
  defp subtask_field_point do
    {x, y} = AppReset.element_origin!(:subtask_field)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 108}, else: {x, y}
    {sx + 120, sy + 16}
  end

  spex "Drag a list row into another",
    description: "dropping one row on another makes it that row's subtask",
    tags: [:subtasks, :list] do
    scenario "the row under a held row is outlined, and the drop moves the TODO under it" do
      given_ "two top-level TODOs in the list", context do
        fresh!()
        assert parent_uuid(stored(@moved)) == nil
        {:ok, Map.put(context, :parent, AppReset.todo!(@parent))}
      end

      when_ "one row is held and moved over the other", context do
        hold_and_move!(row_y(@moved), row_y(@parent))
        {:ok, context}
      end

      then_ "the row under the pointer says a drop there makes a subtask", context do
        assert AppReset.wait_for_text?("drop to make it a subtask"),
               "no drop-target note while a row is held over another"

        assert parent_uuid(stored(@moved)) == nil, "holding alone wrote something"
        {:ok, context}
      end

      when_ "the button is released there", context do
        release!(row_y(@parent))
        {:ok, context}
      end

      then_ "storage holds the link and a history line naming the old parent", context do
        assert AppReset.wait_for_todos(fn _todos ->
                 parent_uuid(stored(@moved)) == context.parent.uuid
               end),
               "#{inspect(@moved)} was not moved under #{inspect(@parent)}: " <>
                 inspect(stored(@moved).links)

        assert Enum.any?(stored(@moved).history || [], &(&1.log =~ "Parent: top level")),
               "no history line names the old parent: #{inspect(stored(@moved).history)}"

        {:ok, context}
      end

      then_ "the moved row is still drawn, nothing opened, and the status line says so",
            context do
        moved = AppReset.todo!(@moved).uuid

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.rows, &(&1.uuid == moved))
               end),
               "the moved TODO vanished from the list (its new parent stayed shut)"

        assert AppReset.wait_for_no_text?("drop to make it a subtask")
        assert AppReset.view().selected_uuid == nil, "the drag opened the details pane"
        assert status_text() == ~s(Moved "#{@moved}" under "#{@parent}")
        {:ok, context}
      end
    end

    scenario "a drop onto the held TODO's own subtask is refused" do
      given_ "a TODO with a subtask, made by dragging", context do
        fresh!()
        drag!(@moved, @parent)
        parent = AppReset.todo!(@parent).uuid

        assert AppReset.wait_for_todos(fn _todos -> parent_uuid(stored(@moved)) == parent end),
               "the setup drag did not move #{inspect(@moved)}"

        {:ok, context}
      end

      when_ "the parent is dragged onto its subtask", context do
        hold_and_move!(row_y(@parent), row_y(@moved))
        assert AppReset.wait_for_text?("can't: it is below the held TODO")
        release!(row_y(@moved))
        {:ok, context}
      end

      then_ "nothing is written and the status line says why", context do
        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: _}, view.status_message) and
                   view.status_message.text ==
                     ~s(Can't move "#{@parent}" under its own subtask "#{@moved}")
               end),
               "status line: #{inspect(AppReset.view().status_message)}"

        assert parent_uuid(stored(@parent)) == nil, "the refused drop made a loop"
        {:ok, context}
      end
    end

    scenario "a press with a twitch under the threshold is still a click" do
      given_ "the list", context do
        fresh!()
        {:ok, context}
      end

      when_ "a row is pressed, moved 3 px and released", context do
        y = row_y(@moved)
        hold_and_move!(y, y + 3)
        release!(y + 3)
        {:ok, context}
      end

      then_ "the TODO opens in the pane and nothing moved", context do
        uuid = AppReset.todo!(@moved).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "a press released in place no longer opens the TODO"

        assert parent_uuid(stored(@moved)) == nil
        {:ok, context}
      end
    end

    # QA B-192: the drop target was only worked out again when the pointer
    # moved, so a wheel turned mid-drag slid the rows under a still pointer
    # and left the outline on a row the release would not drop onto. Turned
    # back over the held row itself, there is nothing to outline.
    scenario "the wheel turned mid-drag moves the outline with the rows" do
      given_ "a list long enough to scroll, scrolled three rows down", context do
        MemexSeeder.reset_with_bulk!(30)
        AppReset.reset_view!()
        assert AppReset.wait_for_text?("Bulk row 001")
        Process.sleep(300)
        {_x, y} = AppReset.row_point(0)
        AppReset.scroll_list(-6, x: @x, y: y)
        {:ok, context}
      end

      when_ "the third row on screen is held and moved three rows down", context do
        {_x, from_y} = AppReset.row_point(2)
        {_x, to_y} = AppReset.row_point(5)
        hold_and_move!(from_y, to_y)

        assert AppReset.wait_for_text?("drop to make it a subtask"),
               "no drop-target note while a row is held over another"

        {:ok, Map.put(context, :to_y, to_y)}
      end

      when_ "the wheel brings the held row back under the still pointer", context do
        AppReset.scroll_list(6, x: @x, y: context.to_y)
        {:ok, context}
      end

      then_ "no row is outlined, and the release moves nothing", context do
        assert AppReset.wait_for_no_text?("drop to make it a subtask"),
               "the outline stayed on a row the wheel moved away from the pointer"

        release!(context.to_y)
        moved = Enum.filter(AppReset.todos().all, &parent_uuid/1)
        assert moved == [], "the drop moved #{inspect(Enum.map(moved, & &1.title))}"
        {:ok, context}
      end
    end

    # QA B-193: the press that starts a drag blurs the field being typed in,
    # and a drop refused for that very draft left it deaf: what was typed
    # next went to the list.
    scenario "a drop refused for a half-typed subtask leaves the field typing" do
      given_ "a TODO open in the pane with a subtask half typed", context do
        fresh!()
        open = AppReset.todo!(@moved)
        AppReset.click_todo!(@moved)
        assert AppReset.wait_for_view(&(&1.selected_uuid == open.uuid))
        Process.sleep(400)
        AppReset.focus_point!(subtask_field_point())
        Process.sleep(300)
        Keyboard.type("half a sub")
        Process.sleep(300)
        {:ok, Map.put(context, :open, open)}
      end

      when_ "another row is dragged onto a third", context do
        drag!("Write TodoMe spex", "Water the plants")

        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: _}, view.status_message) and
                   view.status_message.text ==
                     ~s(Unable to move "Write TodoMe spex": editing in progress)
               end),
               "status line: #{inspect(AppReset.view().status_message)}"

        {:ok, context}
      end

      then_ "typing goes on in the field, and Enter files the whole subtask", context do
        Keyboard.type(" more")
        Process.sleep(300)
        Keyboard.chord(:key_enter)

        assert AppReset.wait_for_todos(fn _todos ->
                 match?(%{}, stored("half a sub more")) and
                   parent_uuid(stored("half a sub more")) == context.open.uuid
               end),
               "no \"half a sub more\" subtask: " <>
                 inspect(Enum.map(AppReset.todos().all, & &1.title))

        assert parent_uuid(stored("Write TodoMe spex")) == nil
        {:ok, context}
      end
    end
  end
end
