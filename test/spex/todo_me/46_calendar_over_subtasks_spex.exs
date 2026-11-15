defmodule TodoMe.CalendarOverSubtasksSpex do
  @moduledoc """
  A day clicked in the details pane's Due calendar dates the TODO whose
  calendar it is, even where the open calendar covers that TODO's subtask
  rows.

  From QA B-045 (shift 20261013-130001): the contrib DatePicker watches clicks
  without capturing them, so the same press also landed on the subtask row
  underneath. The pane jumped to the subtask and the date was written to the
  subtask instead. Any window below ≈950px tall puts rows under the calendar.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  # Window points at 1680×860, measured by hand on `:77` (BUGS.md B-045): the
  # Due picker's button, and a day cell in the calendar's fourth week (always
  # in the month shown) that sits over the first subtask row.
  @due_button {945, 336}
  @day_over_row {948, 520}
  # The Sunday column of that week, over the first subtask's checkbox.
  @day_over_checkbox {872, 526}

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

  spex "Calendar over subtask rows",
    description: "the date goes to the TODO whose calendar it is",
    tags: [:details, :subtasks, :dates, :resize] do
    scenario "days picked where the calendar covers a subtask row, then its checkbox" do
      when_ "a TODO with two subtasks is open in a short window", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewportResizer.resize(1680, 860)
        Process.sleep(600)

        parent = AppReset.todo!("Old idea")
        AppReset.click_todo!(parent.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == parent.uuid end)
        Process.sleep(400)

        AppReset.focus_point!(subtask_field_point())
        Process.sleep(300)
        Keyboard.type("sub one")
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        Keyboard.type("sub two")
        Keyboard.chord(:key_enter)
        Process.sleep(400)
        Keyboard.chord(:key_esc)
        Process.sleep(300)

        assert AppReset.wait_for_todos(fn todos -> length(children(todos, parent)) == 2 end),
               "the two subtasks were not filed under #{parent.title}"

        assert AppReset.view().selected_uuid == parent.uuid
        {:ok, Map.put(context, :parent, parent)}
      end

      when_ "the Due calendar is opened and a day over the first subtask row is clicked",
            context do
        {bx, by} = @due_button
        Probes.click(bx, by)
        Process.sleep(500)
        {dx, dy} = @day_over_row
        Probes.click(dx, dy)
        Process.sleep(800)
        {:ok, context}
      end

      then_ "the open TODO gets the date, the subtasks don't, and the pane stays put",
            context do
        parent = context.parent

        assert AppReset.wait_for_todos(fn todos -> dated?(find(todos, parent.uuid)) end),
               "#{parent.title} got no due date; tags: " <>
                 inspect(find(AppReset.todos(), parent.uuid).tags)

        todos = AppReset.todos()

        for child <- children(todos, parent) do
          refute dated?(child),
                 "subtask #{inspect(child.title)} was dated: #{inspect(child.tags)}"
        end

        assert AppReset.view().selected_uuid == parent.uuid,
               "the pane left #{parent.title} for another TODO"

        {:ok, context}
      end

      # The second covered route: `{:subtask_check, _}` completes the
      # subtask (shift 20261013-180001, when the pane's own guard went and the
      # picker's capture alone had to hold).
      when_ "the Due calendar is opened and a day over the first checkbox is clicked",
            context do
        before = due_tags(find(AppReset.todos(), context.parent.uuid))
        {bx, by} = @due_button
        Probes.click(bx, by)
        Process.sleep(500)
        {dx, dy} = @day_over_checkbox
        Probes.click(dx, dy)
        Process.sleep(800)
        {:ok, Map.put(context, :before, before)}
      end

      then_ "the open TODO gets the new date and no subtask is completed", context do
        parent = context.parent

        assert AppReset.wait_for_todos(fn todos ->
                 due_tags(find(todos, parent.uuid)) -- context.before != []
               end),
               "#{parent.title} got no new due date; tags: " <>
                 inspect(find(AppReset.todos(), parent.uuid).tags)

        for child <- children(AppReset.todos(), parent) do
          refute child.status == "done", "subtask #{inspect(child.title)} was completed"

          refute dated?(child),
                 "subtask #{inspect(child.title)} was dated: #{inspect(child.tags)}"
        end

        assert AppReset.view().selected_uuid == parent.uuid,
               "the pane left #{parent.title} for another TODO"

        {:ok, context}
      end
    end
  end

  defp find(todos, uuid), do: Enum.find(todos.all, &(&1.uuid == uuid))

  defp children(todos, parent) do
    Enum.filter(todos.all, fn todo ->
      Enum.any?(todo.links || [], &(&1.uuid == parent.uuid))
    end)
  end

  # Setting a date also files its ISO day as a tag, which the snapshot carries.
  defp dated?(nil), do: false
  defp dated?(todo), do: due_tags(todo) != []

  defp due_tags(todo), do: Enum.filter(todo.tags || [], &(&1 =~ ~r/^\d{4}-\d{2}-\d{2}$/))

  # As spex 45: the field's origin may come back in the pane's coordinates.
  defp subtask_field_point do
    {x, y} = AppReset.element_origin!(:subtask_field)
    {:ok, %Scenic.ViewPort{size: {w, _h}}} = Scenic.ViewPort.info(:main_viewport)

    {sx, sy} = if x < w / 2, do: {x + w / 2, y + 108}, else: {x, y}
    {sx + 120, sy + 16}
  end
end
