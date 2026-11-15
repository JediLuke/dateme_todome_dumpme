defmodule TodoMe.DateTagCleanupSpex do
  @moduledoc """
  Changing or clearing a date in the details pane takes its old ISO day tag
  with it, so a TODO carries one date chip per date it actually has.

  From QA B-047 (shift 20261013-132001; Q-010 answered option 1): setting a
  date tags the TODO with the ISO day, but a change or a Clear only touched
  meta, so old days piled up as chips on the card and under the details
  heading, and every tag-reading consumer still dated the TODO.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  # Window points at 1680×1005, measured by hand on `:77` (BUGS.md B-047):
  # the Planned picker's button and, from it, its calendar's "next month"
  # arrow, the fourth week's Tuesday and Thursday (always inside the month
  # shown) and the Clear chip a dated picker draws in the corner.
  @planned_button {1135, 336}
  @next_month_offset {132, 36}
  @tuesday_offset {3, 184}
  @thursday_offset {67, 184}
  @clear_offset {121, 285}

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

  spex "Date tag cleanup",
    description: "a changed or cleared date leaves no old day behind",
    tags: [:dates, :details] do
    scenario "a Planned date picked, changed and cleared with the mouse" do
      when_ "a TODO with no dates is given a Planned date next month", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewportResizer.resize(1680, 1005)
        Process.sleep(600)

        todo = AppReset.todo!("Plan the cobalt expedition")
        assert iso_tags(AppReset.todos(), todo.uuid) == []
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(400)

        open_planned()
        click_from_button(@next_month_offset)
        Process.sleep(400)
        click_from_button(@thursday_offset)

        assert AppReset.wait_for_todos(fn todos -> iso_tags(todos, todo.uuid) != [] end),
               "no date reached #{todo.title}"

        [first] = iso_tags(AppReset.todos(), todo.uuid)
        {:ok, Map.merge(context, %{todo: todo, first: first})}
      end

      when_ "the Planned date is changed to another day of that month", context do
        # A dated picker opens on its own month: no "next month" this time.
        open_planned()
        click_from_button(@tuesday_offset)

        assert AppReset.wait_for_todos(fn todos ->
                 tags = iso_tags(todos, context.todo.uuid)
                 tags != [] and tags != [context.first]
               end),
               "the change did not reach #{context.todo.title}"

        {:ok, context}
      end

      then_ "only the new day is tagged", context do
        [second] =
          case iso_tags(AppReset.todos(), context.todo.uuid) do
            [one] -> [one]
            many -> flunk("#{length(many)} date tags after one change: #{inspect(many)}")
          end

        refute second == context.first
        {:ok, Map.put(context, :second, second)}
      end

      when_ "the Planned date is cleared", context do
        open_planned()
        click_from_button(@clear_offset)
        {:ok, context}
      end

      then_ "no date tag is left, and no chip shows the old day", context do
        assert AppReset.wait_for_todos(fn todos -> iso_tags(todos, context.todo.uuid) == [] end),
               "date tags left after Clear: " <>
                 inspect(iso_tags(AppReset.todos(), context.todo.uuid))

        # The History timeline rightly records the cleared day.
        assert AppReset.wait_for_no_text_outside_history?(context.second),
               "#{context.second} is still drawn after Clear"

        {:ok, context}
      end
    end
  end

  defp open_planned do
    {bx, by} = @planned_button
    Probes.click(bx, by)
    Process.sleep(500)
  end

  defp click_from_button({dx, dy}) do
    {bx, by} = @planned_button
    Probes.click(bx + dx, by + dy)
    Process.sleep(600)
  end

  # Setting a date also files its ISO day as a tag, which the snapshot carries.
  defp iso_tags(todos, uuid) do
    todo = Enum.find(todos.all, &(&1.uuid == uuid))
    Enum.filter((todo && todo.tags) || [], &(&1 =~ ~r/^\d{4}-\d{2}-\d{2}$/))
  end
end
