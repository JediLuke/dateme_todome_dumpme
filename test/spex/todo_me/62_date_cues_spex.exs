defmodule TodoMe.DateCuesSpex do
  @moduledoc """
  A date says what it means today, the same way on the card and in the
  details pane: "due today" in the accent colour, "Overdue" on the pane's Due
  tile as on the card, Modified never "—", and a Planned tile.

  From QA B-080 (Q-013, answered 2026-10-13): a TODO due today read "due
  2026-10-13" in the grey of any later date, the pane's Due tile never said
  overdue, Modified read "—" until the first write, and the pane had no
  Planned tile.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  # Window points at 1680×1005 (BUGS.md B-080): the Due picker's button. Its
  # calendar puts day cells 32px apart, the first row's first cell (Sunday)
  # at (-61, 88) from the button — the same grid spex 47 clicks.
  @due_button {945, 336}
  @first_cell_offset {-61, 88}
  @cell 32
  @prev_month_offset {-62, 36}
  @next_month_offset {132, 36}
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

  spex "Date cues",
    description: "due today and overdue read the same on card and pane",
    tags: [:dates] do
    scenario "today picked as the Due date in the details pane" do
      when_ "a TODO with no dates is given today as its Due date", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewportResizer.resize(1680, 1005)
        Process.sleep(600)

        today = AppReset.todos().today
        todo = AppReset.todo!("Plan the cobalt expedition")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        Process.sleep(400)

        pick_day(today)

        assert AppReset.wait_for_todos(fn todos ->
                 Date.to_iso8601(today) in tags_of(todos, todo.uuid)
               end),
               "today never reached #{todo.title}"

        {:ok, Map.merge(context, %{todo: todo, today: today})}
      end

      then_ "its card says due today, and the pane's tile says so too", context do
        assert AppReset.wait_for_text?("due today"), "no \"due today\" on the card"
        refute ScenicMcp.Query.text_visible?("due " <> Date.to_iso8601(context.today))
        assert AppReset.wait_for_text?("Due today"), "no \"Due today\" tile in the pane"
        {:ok, context}
      end
    end

    scenario "an overdue TODO opened, never edited" do
      when_ "the overdue TODO is opened", context do
        AppReset.reset!()
        AppReset.reset_view!()
        Process.sleep(400)

        todo = AppReset.todo!("Fix the leaking tap")
        AppReset.click_todo!(todo.title)
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == todo.uuid end)
        # The fixture's due date is relative to today: read it, never a literal.
        due =
          Enum.find(
            tags_of(AppReset.todos(), todo.uuid),
            &match?({:ok, _}, Date.from_iso8601(&1))
          )

        {:ok, Map.merge(context, %{todo: todo, due: due})}
      end

      then_ "the pane's Due tile says Overdue, and Modified and Planned have values",
            context do
        assert AppReset.wait_for_text?("overdue #{context.due}"), "the card lost its overdue"
        assert AppReset.wait_for_text?("Overdue"), "the pane's Due tile doesn't say Overdue"
        assert planned_tile?(), "no Planned tile"

        assert tile_value("Modified") =~ ~r/^\d{4}-\d{2}-\d{2}$/,
               "Modified reads #{inspect(tile_value("Modified"))}, not a date"

        {:ok, context}
      end
    end
  end

  # The calendar shows whole weeks from Sunday. It opens on the month it was
  # last left on (B-081, upstream), so step to the day's month first, by the
  # arrows a user would press.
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
    shown = shown_month()
    target = Date.beginning_of_month(day)

    case shown && Date.compare(shown, target) do
      :eq ->
        :ok

      nil ->
        flunk("no calendar month heading on screen")

      later_or_earlier ->
        {dx, dy} = if later_or_earlier == :gt, do: @prev_month_offset, else: @next_month_offset
        Probes.click(bx + dx, by + dy)
        Process.sleep(300)
        step_to_month(day, tries - 1)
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

  # A tile draws its label, then its value: the next text in the script
  # (the scripts carry no usable positions for the pane's text).
  # The Planned picker's placeholder reads "Planned" too, and is drawn even
  # parked (QA B-172); the tile follows Modified's and Due's (which reads
  # "Overdue" when it is).
  defp planned_tile? do
    ScenicMcp.Query.rendered_text_list()
    |> Enum.chunk_every(5, 1, :discard)
    |> Enum.any?(&match?(["Modified", _modified, _due, _due_value, "Planned" <> _], &1))
  end

  defp tile_value(label) do
    texts = ScenicMcp.Query.rendered_text_list()

    case Enum.find_index(texts, &(&1 == label)) do
      nil -> nil
      index -> Enum.at(texts, index + 1)
    end
  end

  defp tags_of(todos, uuid) do
    todo = Enum.find(todos.all, &(&1.uuid == uuid))
    (todo && todo.tags) || []
  end
end
