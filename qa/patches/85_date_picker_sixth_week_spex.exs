defmodule TodoMe.DatePickerSixthWeekSpex do
  @moduledoc """
  A day in the calendar's sixth week can be picked with an ordinary click.

  From QA B-150 (shift 20261014-142001): the contrib DatePicker took a day
  click only above `@dropdown_height - 35`, which cuts through the sixth
  week's row, so only its top 10px of 30 answered. In a month whose last
  days fall in that row (Jan 31 2027, Aug 30-31 2026, May 30-31 2027) a
  click on the day's number did nothing and the calendar stayed open.

  Parked in `qa/patches/` until the contrib bump (Q-024) lands the fix in
  `qa/patches/B-150-datepicker-sixth-week.diff`: red until then.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  # Window points at 1680×1005, measured by hand on `:77` (BUGS.md B-150):
  # the details pane's Due picker button, and from it the calendar's "next
  # month" arrow and the centre of the sixth week's Sunday cell. Columns are
  # 32px apart.
  @due_button {945, 336}
  @next_month_offset {133, 37}
  @sixth_week_sunday_offset {-60, 249}
  @column_width 32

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

  spex "Date picker sixth week",
    description: "a month's last day in the sixth week takes a plain click",
    tags: [:dates, :details] do
    scenario "the Due calendar is browsed to a month that ends in its sixth week" do
      when_ "an undated TODO's Due calendar is opened and moved to that month", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewportResizer.resize(1680, 1005)
        Process.sleep(600)

        todo = AppReset.todo!("Plan the cobalt expedition")
        assert due_date_of(todo) == nil
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(400)

        {months_ahead, last_day, column} = next_sixth_week_month(AppReset.todos().today)

        open_due()

        for _ <- 1..months_ahead do
          click_from_button(@next_month_offset)
          Process.sleep(200)
        end

        {:ok, Map.merge(context, %{todo: todo, last_day: last_day, column: column})}
      end

      when_ "the month's last day is clicked on its number", context do
        {dx, dy} = @sixth_week_sunday_offset
        click_from_button({dx + context.column * @column_width, dy})
        {:ok, context}
      end

      then_ "that day is the TODO's due date", context do
        assert AppReset.wait_for_todos(fn todos ->
                 due_date_of(Enum.find(todos.all, &(&1.uuid == context.todo.uuid))) ==
                   context.last_day
               end),
               "#{context.todo.title} was not given #{context.last_day}: due " <>
                 inspect(due_date_of(Enum.find(AppReset.todos().all, &(&1.uuid == context.todo.uuid))))

        {:ok, context}
      end
    end
  end

  # The first month after today's whose last day falls in the sixth week of
  # a Sunday-first grid: {months ahead, that day, its column}.
  defp next_sixth_week_month(today) do
    Enum.find_value(1..24, fn ahead ->
      first = today |> Date.beginning_of_month() |> Date.shift(month: ahead)
      before = rem(Date.day_of_week(first), 7)
      last = Date.end_of_month(first)
      index = before + last.day - 1

      if index >= 35, do: {ahead, last, rem(index, 7)}
    end)
  end

  defp due_date_of(%{meta: [meta | _rest]}) when is_map(meta) do
    case Map.get(meta, "due_date") do
      %Date{} = date ->
        date

      iso when is_binary(iso) ->
        with({:ok, date} <- Date.from_iso8601(iso), do: date, else: (_ -> nil))

      _missing ->
        nil
    end
  end

  defp due_date_of(_todo), do: nil

  defp open_due do
    {bx, by} = @due_button
    Probes.click(bx, by)
    Process.sleep(500)
  end

  defp click_from_button({dx, dy}) do
    {bx, by} = @due_button
    Probes.click(bx + dx, by + dy)
    Process.sleep(600)
  end
end
