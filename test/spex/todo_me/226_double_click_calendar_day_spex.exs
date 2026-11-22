defmodule TodoMe.DoubleClickCalendarDaySpex do
  @moduledoc """
  A double-click on a day in the details pane's Planned calendar sets that
  date and nothing else, even where the closed calendar uncovers a control.

  From QA B-336 (shift 20261017-083001, P2-03 pass 2): at 1280×700 the
  calendar's last row lies over "New subtask…". The first press picked the
  day and closed the calendar; the second, 200 ms later, pressed New
  subtask… and opened the dialog. B-045 was the same press clicking
  through; this is the double-click's tail.

  Since the title bar went (T-95 part 2) the pane starts 56 px higher while
  its foot stays put, so the window is 1280×644: there the calendar's last
  row lies over New subtask… as it did at 1280×700 before (spex 227 moved
  the same way).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  @title "Water the plants"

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

  defp screen_centre!(id) do
    case ScenicMcp.Tools.hover_element(%{"element_id" => to_string(id)}) do
      {:ok, %{position: %{x: x, y: y}}} -> {x, y}
      other -> raise "could not find #{inspect(id)}: #{inspect(other)}"
    end
  end

  defp size!(id) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    Enum.find_value(elements, fn element ->
      if (Map.get(element, "raw_id") || Map.get(element, :raw_id)) == to_string(id) do
        b = Map.get(element, "bounds") || Map.get(element, :bounds)
        {Map.get(b, "width") || Map.get(b, :width), Map.get(b, "height") || Map.get(b, :height)}
      end
    end) || raise "no bounds for #{inspect(id)}"
  end

  # DatePicker's grid (see spex 23): the calendar 2 px under the 32 px
  # control, a 35 + 20 px header, 30 px cells 2 px apart, inset 10, Sunday
  # first, six rows. Returns each cell's centre for the month shown.
  defp cell_centre({ox, oy}, row, col),
    do: {ox + 10 + col * 32 + 15, oy + 32 + 2 + 35 + 20 + row * 32 + 15}

  defp cell_date(month_day, row, col) do
    first = Date.beginning_of_month(month_day)
    grid_start = Date.add(first, -rem(Date.day_of_week(first), 7))
    Date.add(grid_start, row * 7 + col)
  end

  # A write stores a `%Date{}`, a reload an ISO string (see spex 23).
  defp planned_of(%{meta: [meta | _rest]}) when is_map(meta) do
    case Map.get(meta, "planned_date") do
      %Date{} = date -> date
      iso when is_binary(iso) -> with {:ok, date} <- Date.from_iso8601(iso), do: date
      _none -> nil
    end
  end

  defp planned_of(_todo), do: nil

  spex "A double-clicked calendar day sets the date and presses nothing under it",
    description: "the second press is held, not sent to what the calendar uncovered",
    tags: [:dates, :details, :double_click, :resize] do
    scenario "at 1280×644, Planned's last-row day over New subtask… double-clicked" do
      given_ "a 1280×644 window and \"#{@title}\" open with its Planned calendar down",
             context do
        ViewportResizer.resize(1280, 644)
        Process.sleep(1_200)
        AppReset.reset!()
        AppReset.click_todo!(@title)
        Process.sleep(700)
        origin = AppReset.click_element_at!(:planned_date)
        Process.sleep(600)
        {:ok, Map.put(context, :origin, origin)}
      end

      when_ "the last-row day lying over New subtask… is double-clicked 200 ms apart",
            context do
        {bx, by} = screen_centre!(:new_subtask)
        {_w, bh} = size!(:new_subtask)
        button_top = by - bh / 2

        col = Enum.min_by(0..6, fn c -> abs(elem(cell_centre(context.origin, 5, c), 0) - bx) end)
        {cx, cy} = cell_centre(context.origin, 5, col)
        # Inside the cell (±15) and inside the button below it.
        y = round(max(cy - 12, button_top + 3))

        assert y <= cy + 12 and y >= button_top,
               "no point lies in both the last row (#{cy}) and New subtask… (top #{button_top})"

        Probes.click(cx, y)
        Process.sleep(200)
        Probes.click(cx, y)
        Process.sleep(900)
        {:ok, Map.put(context, :want, cell_date(Date.utc_today(), 5, col))}
      end

      then_ "Planned holds that day and no dialog opened", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @title and planned_of(&1) == context.want))
               end),
               "planned: #{inspect(planned_of(AppReset.todo!(@title)))}, want #{context.want}"

        assert AppReset.view().dialog == nil,
               "the second press opened #{inspect(AppReset.view().dialog)} under the calendar"

        {:ok, context}
      end
    end
  end
end
