defmodule TodoMe.PlannedLabelSpex do
  @moduledoc """
  A card names the date it shows: "planned" for a TODO that only has a
  Planned date, "due" once it has a Due date.

  From QA B-046 (shift 20261013-132001): the card drew the action date (due,
  else planned) with a fixed "due " prefix, so a Planned-only TODO claimed a
  due date while the details pane showed Due "—".
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  # Window points at 1680×1005 (BUGS.md B-046): each picker's button, and
  # from it its calendar's "next month" arrow and the fourth week's Tuesday
  # and Thursday, which are always inside the month shown. Next month keeps
  # both dates in the future, so neither can read "overdue".
  @due_button {945, 336}
  @planned_button {1135, 336}
  @next_month_offset {132, 36}
  @tuesday_offset {3, 184}
  @thursday_offset {67, 184}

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

  spex "Planned date label", description: "the card says planned, not due", tags: [:dates] do
    scenario "a Planned date, then a Due date, picked in the details pane" do
      when_ "a TODO with no dates is given a Planned date next month", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewportResizer.resize(1680, 1005)
        Process.sleep(600)

        todo = AppReset.todo!("Plan the cobalt expedition")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(400)

        pick_next_month(@planned_button, @thursday_offset)

        assert AppReset.wait_for_todos(fn todos -> iso_tags(todos, todo.uuid) != [] end),
               "no date reached #{todo.title}"

        [planned] = iso_tags(AppReset.todos(), todo.uuid)
        {:ok, Map.merge(context, %{todo: todo, planned: planned})}
      end

      then_ "its card says planned, and nothing says due", context do
        assert AppReset.wait_for_text?("planned " <> context.planned),
               "no \"planned #{context.planned}\" on screen"

        refute ScenicMcp.Query.text_visible?("due " <> context.planned)
        {:ok, context}
      end

      when_ "it is also given a Due date", context do
        pick_next_month(@due_button, @tuesday_offset)

        assert AppReset.wait_for_todos(fn todos ->
                 length(iso_tags(todos, context.todo.uuid)) == 2
               end),
               "the due date did not reach #{context.todo.title}"

        [due] = iso_tags(AppReset.todos(), context.todo.uuid) -- [context.planned]
        {:ok, Map.put(context, :due, due)}
      end

      then_ "the card shows the due date as due", context do
        assert AppReset.wait_for_text?("due " <> context.due),
               "no \"due #{context.due}\" on screen"

        {:ok, context}
      end
    end
  end

  defp pick_next_month({bx, by}, {dx, dy}) do
    {nx, ny} = @next_month_offset
    Probes.click(bx, by)
    Process.sleep(500)
    Probes.click(bx + nx, by + ny)
    Process.sleep(400)
    Probes.click(bx + dx, by + dy)
    Process.sleep(600)
  end

  # Setting a date also files its ISO day as a tag, which the snapshot carries.
  defp iso_tags(todos, uuid) do
    todo = Enum.find(todos.all, &(&1.uuid == uuid))
    Enum.filter((todo && todo.tags) || [], &(&1 =~ ~r/^\d{4}-\d{2}-\d{2}$/))
  end
end
