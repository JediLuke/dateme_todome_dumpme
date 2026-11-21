defmodule TodoMe.TypedDayTagSpex do
  @moduledoc """
  A day typed as a tag in the New TODO dialog is kept as typed, and a Due
  date moved on or off it follows Q-010: only the date's own old day goes.

  From QA B-072 (Q-020, answered 2026-10-13: keep a typed day as typed) and
  Q-010 (answered: on a change or Clear, untag the old ISO day unless the
  other date still uses it). A typed day is indistinguishable from a date's
  tag, so one typed on the Due day goes when Due moves — the answer accepted
  that. A typed day on no date's day must survive every move and the Clear.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @title "Typed day probe"
  # Never picked: the calendar only ever steps to next month here.
  @far_day "2031-01-02"

  # Window points at 1680×1005, as spex 62: the Due picker's button, its
  # grid (32px cells, Sunday first, the first cell at (-61, 88) from the
  # button), its month arrows, and the Clear chip a dated picker draws
  # (spex 57's offset; the Planned picker is the same widget).
  @due_button {945, 280}
  @first_cell_offset {-61, 88}
  @cell 32
  @prev_month_offset {-62, 36}
  @next_month_offset {132, 36}
  @clear_offset {121, 285}
  @months ~w(January February March April May June July August September October November December)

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

  spex "Typed day tags",
    description: "a typed day stays as typed; a Due date moving takes only its own old day",
    tags: [:dates, :tags, :create] do
    scenario "two typed days, then Due set on one, changed, and cleared" do
      when_ "a TODO is created by keyboard with two days typed as tags", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewportResizer.resize(1680, 1005)
        Process.sleep(600)

        # Days in next month, read from the app's today, never a literal.
        today = AppReset.todos().today
        next_month = Date.add(Date.end_of_month(today), 1)
        due_day = Date.add(next_month, 11)
        moved_day = Date.add(next_month, 14)

        Keyboard.type("n")
        assert AppReset.wait_for_view(fn view -> view.dialog == :new_todo end)
        Process.sleep(600)

        Keyboard.type(@title)
        Keyboard.chord(:key_tab)
        Keyboard.chord(:key_tab)

        for label <- [Date.to_iso8601(due_day), @far_day] do
          Keyboard.type(label)
          Keyboard.chord(:key_enter)
          Process.sleep(300)
        end

        Probes.click_element("create_todo")

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @title))
               end),
               "no #{inspect(@title)} was created"

        todo = AppReset.todo!(@title)

        {:ok,
         Map.merge(context, %{
           todo: todo,
           due_iso: Date.to_iso8601(due_day),
           due_day: due_day,
           moved_iso: Date.to_iso8601(moved_day),
           moved_day: moved_day
         })}
      end

      then_ "both typed days are stored as typed, with no date set", context do
        tags = tags_of(AppReset.todos(), context.todo.uuid)

        assert context.due_iso in tags,
               "the typed #{context.due_iso} was not kept: #{inspect(tags)}"

        assert @far_day in tags, "the typed #{@far_day} was not kept: #{inspect(tags)}"
        {:ok, context}
      end

      when_ "the details pane sets Due to the first typed day", context do
        AppReset.click_todo!(@title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == context.todo.uuid end)
        Process.sleep(400)
        pick_day(context.due_day)
        {:ok, context}
      end

      then_ "the day is tagged once, and the other typed day is untouched", context do
        assert AppReset.wait_for_todos(fn todos ->
                 due_date_of(todos, context.todo.uuid) == context.due_day
               end),
               "the Due pick never reached #{@title}"

        tags = tags_of(AppReset.todos(), context.todo.uuid)
        assert Enum.count(tags, &(&1 == context.due_iso)) == 1, "#{inspect(tags)}"
        assert @far_day in tags, "setting Due took the other typed day: #{inspect(tags)}"
        {:ok, context}
      end

      when_ "Due is changed to a later day", context do
        pick_day(context.moved_day)
        {:ok, context}
      end

      then_ "the new day is tagged, the old one goes (Q-010), the other typed day stays",
            context do
        assert AppReset.wait_for_todos(fn todos ->
                 due_date_of(todos, context.todo.uuid) == context.moved_day and
                   context.due_iso not in tags_of(todos, context.todo.uuid)
               end),
               "after the change: " <> inspect(tags_of(AppReset.todos(), context.todo.uuid))

        tags = tags_of(AppReset.todos(), context.todo.uuid)
        assert context.moved_iso in tags, "the new Due day was not tagged: #{inspect(tags)}"
        assert @far_day in tags, "changing Due took the other typed day: #{inspect(tags)}"
        {:ok, context}
      end

      when_ "Due is cleared", context do
        {bx, by} = @due_button
        {cx, cy} = @clear_offset
        Probes.click(bx, by)
        Process.sleep(500)
        Probes.click(bx + cx, by + cy)
        {:ok, context}
      end

      then_ "no date's day is left, and the far typed day still is", context do
        assert AppReset.wait_for_todos(fn todos ->
                 due_date_of(todos, context.todo.uuid) == nil and
                   context.moved_iso not in tags_of(todos, context.todo.uuid)
               end),
               "Clear left the Due day: " <>
                 inspect(tags_of(AppReset.todos(), context.todo.uuid))

        tags = tags_of(AppReset.todos(), context.todo.uuid)
        assert @far_day in tags, "clearing Due took the other typed day: #{inspect(tags)}"
        assert "#TODO" in tags
        {:ok, context}
      end
    end
  end

  # The calendar shows whole weeks from Sunday. It opens on the month it was
  # last left on (B-081, upstream), so step to the day's month first, by the
  # arrows a user would press. (As spex 62.)
  defp pick_day(day) do
    {bx, by} = @due_button
    {fx, fy} = @first_cell_offset
    Probes.click(bx, by)
    Process.sleep(500)
    step_to_month(day, 12)

    first = Date.beginning_of_month(day)
    grid_start = Date.add(first, -(Date.day_of_week(first, :sunday) - 1))
    index = Date.diff(day, grid_start)
    Probes.click(bx + fx + rem(index, 7) * @cell, by + fy + div(index, 7) * @cell)
    Process.sleep(600)
  end

  defp step_to_month(_day, 0), do: flunk("the calendar never reached the day's month")

  defp step_to_month(day, tries) do
    {bx, by} = @due_button
    target = Date.beginning_of_month(day)

    case shown_month() do
      nil ->
        flunk("no calendar month heading on screen")

      shown ->
        case Date.compare(shown, target) do
          :eq ->
            :ok

          later_or_earlier ->
            {dx, dy} =
              if later_or_earlier == :gt, do: @prev_month_offset, else: @next_month_offset

            Probes.click(bx + dx, by + dy)
            Process.sleep(300)
            step_to_month(day, tries - 1)
        end
    end
  end

  # The calendar's heading, "October 2026", as that month's first day.
  defp shown_month do
    Enum.find_value(ScenicMcp.Query.rendered_text_list(), fn text ->
      with [_all, name, year] <- Regex.run(~r/^([A-Z][a-z]+) (\d{4})$/, text),
           month when is_integer(month) <- Enum.find_index(@months, &(&1 == name)) do
        Date.new!(String.to_integer(year), month + 1, 1)
      else
        _not_a_heading -> nil
      end
    end)
  end

  # Memelex keeps `meta` as a list of maps; the date may be a Date or ISO.
  defp due_date_of(todos, uuid) do
    case Enum.find(todos.all, &(&1.uuid == uuid)) do
      %{meta: [meta | _rest]} when is_map(meta) ->
        case Map.get(meta, "due_date") do
          %Date{} = date ->
            date

          iso when is_binary(iso) ->
            with {:ok, date} <- Date.from_iso8601(iso), do: date, else: (_bad -> nil)

          _missing ->
            nil
        end

      _no_meta ->
        nil
    end
  end

  defp tags_of(todos, uuid) do
    todo = Enum.find(todos.all, &(&1.uuid == uuid))
    (todo && todo.tags) || []
  end
end
