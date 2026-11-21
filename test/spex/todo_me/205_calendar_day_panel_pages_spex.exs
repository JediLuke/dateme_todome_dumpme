defmodule TodoMe.CalendarDayPanelPagesSpex do
  @moduledoc """
  A day with more TODOs than the calendar's day panel has room for lists
  the rows that fit, with "+ N more" under them; pressing it, or the wheel
  over the rows, reaches every TODO on the day, and the last one opens.

  From QA B-309 (shift 20261017-021001): the panel drew every entry at
  28 px a row with no cap, so of 40 TODOs due one day it showed 28, the
  last touching the status bar, and the other 12 were drawn below the
  window: no count, no pager, the wheel dead. The calendar is opened with
  a real `c`, the pager pressed and the wheel turned by mouse, and the
  open TODO read from the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @count 40
  # Mirrors `CalendarPane`: the panel is 320 px wide at the grid's right;
  # its first row sits 70 px under the pane's padding. The pane's semantic
  # bounds are its own, so a press adds the bars above it (spex 24, 204).
  @pad 20
  @gap 20
  @panel_width 320
  @min_grid_width 380
  # The band above the calendar (no title bar since T-95 part 2).
  @content_top 52
  @first_row_y @pad + 70
  # The status bar under the pane.
  @status_bar_h 26

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset!()
    for i <- 1..@count, do: TodoStore.create_todo(%{title: title(i), description: ""})

    assert AppReset.wait_for_todos(&(length(busy(&1.all)) == @count), 10_000),
           "the #{@count} TODOs were never created"

    today = TodoStore.today()
    for t <- busy(TodoStore.sync().all), do: TodoStore.set_due_date(t.uuid, today)

    assert AppReset.wait_for_todos(&Enum.all?(busy(&1.all), fn t -> t.meta != [] end), 10_000),
           "the #{@count} due dates were never set"

    :ok
  end

  defp title(i), do: "Busy day #{String.pad_leading("#{i}", 2, "0")}"
  defp busy(todos), do: Enum.filter(todos, &String.starts_with?(&1.title, "Busy day"))

  defp drawn_titles, do: Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/^Busy day/))
  defp drawn(regex), do: Enum.find(ScenicMcp.Query.rendered_text_list(), &(&1 =~ regex))

  defp field(map, key), do: Map.get(map, key) || Map.get(map, to_string(key))

  defp window_bounds(match) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})
    element = Enum.find(elements, &(to_string(field(&1, :id)) =~ match))
    assert element, "nothing clickable matches #{inspect(match)}"
    b = field(element, :bounds)
    {field(b, :left), @content_top + field(b, :top), field(b, :width), field(b, :height)}
  end

  defp press_center({left, top, width, height}),
    do: Probes.click(round(left + width / 2), round(top + height / 2))

  defp viewport do
    {:ok, %Scenic.ViewPort{size: size}} = Scenic.ViewPort.info(:main_viewport)
    size
  end

  defp panel_x do
    {width, _height} = viewport()
    @pad + max(width - 2 * @pad - @gap - @panel_width, @min_grid_width) + @gap
  end

  defp open_calendar_on_today! do
    AppReset.reset_view!()
    Keyboard.type("c")
    assert AppReset.wait_for_view(&(&1.mode == :calendar)), "`c` did not open the calendar"
    assert AppReset.wait_for_text?(title(1)), "today's day panel does not list #{title(1)}"
  end

  # Presses "+ N more" until it is gone, gathering every title drawn.
  defp page_through(seen, presses \\ 0) do
    seen = MapSet.union(seen, MapSet.new(drawn_titles()))

    case drawn(~r/^\+ \d+ more$/) do
      nil ->
        {seen, presses}

      more when presses < 10 ->
        press_center(window_bounds("cal_entries_more"))

        assert AppReset.wait_for_no_text?(more),
               "pressing #{inspect(more)} did not move the panel on"

        page_through(seen, presses + 1)

      more ->
        flunk("still #{inspect(more)} after #{presses} presses")
    end
  end

  spex "A crowded day pages in the calendar's day panel",
    description: "40 TODOs due one day: \"+ N more\", the wheel, and every row reachable",
    tags: [:calendar] do
    scenario "pressing \"+ N more\" reaches the 40th TODO" do
      given_ "the calendar, opened with `c`, on today with 40 TODOs due", context do
        open_calendar_on_today!()
        {:ok, context}
      end

      then_ "the panel lists only what fits, with a \"+ N more\" line inside the window",
            context do
        shown = length(drawn_titles())
        more = drawn(~r/^\+ \d+ more$/)

        assert more,
               "no \"+ N more\": the panel draws all #{shown} rows, the last at " <>
                 "y #{@content_top + @first_row_y + (shown - 1) * 28} in a " <>
                 "#{elem(viewport(), 1)} px window"

        assert more == "+ #{@count - shown} more",
               "#{shown} rows drawn but the pager says #{inspect(more)}"

        {_left, top, _width, height} = window_bounds("cal_entries_more")
        {_width, window_h} = viewport()

        assert top + height <= window_h - @status_bar_h,
               "the pager's foot is at y #{top + height}, under the status bar"

        {:ok, context}
      end

      when_ "\"+ N more\" is pressed until it is gone", context do
        {seen, presses} = page_through(MapSet.new())
        {:ok, Map.merge(context, %{seen: seen, presses: presses})}
      end

      then_ "every one of the 40 was listed, and the panel offers the earlier ones", context do
        missing = Enum.reject(1..@count, &MapSet.member?(context.seen, title(&1)))
        assert missing == [], "never listed: #{inspect(Enum.map(missing, &title/1))}"
        assert context.presses > 0
        assert drawn(~r/^\d+ earlier$/), "the last page has no \"N earlier\""
        {:ok, context}
      end

      when_ "the last TODO's row is pressed", context do
        uuid = AppReset.todo!(title(@count)).uuid
        index = Enum.find_index(drawn_titles(), &(&1 == title(@count)))
        assert index, "#{title(@count)} is not drawn on the last page"
        y = @content_top + @first_row_y + index * 28 + 12
        Probes.click(round(panel_x() + @panel_width / 2), y)
        {:ok, Map.put(context, :uuid, uuid)}
      end

      then_ "the details pane opens it", context do
        assert AppReset.wait_for_view(&(&1.selected_uuid == context.uuid)),
               "the press opened #{inspect(AppReset.view().selected_uuid)}"

        {:ok, context}
      end
    end

    scenario "the wheel over the rows moves them a row a notch" do
      given_ "the calendar reopened on today, at its first page", context do
        open_calendar_on_today!()
        assert drawn(~r/^\+ \d+ more$/), "no pager on a fresh calendar"
        refute drawn(~r/^\d+ earlier$/), "a fresh calendar starts past its first page"
        {:ok, context}
      end

      when_ "the wheel turns three notches down over the rows", context do
        Probes.send_scroll(0, -3, panel_x() + @panel_width / 2, @content_top + @first_row_y + 100)
        {:ok, context}
      end

      then_ "the first three rows have gone up and the pager says so", context do
        assert AppReset.wait_for_text?("3 earlier"),
               "no \"3 earlier\" after the wheel: #{inspect(drawn(~r/earlier|more/))}"

        refute title(3) in drawn_titles(), "#{title(3)} is still drawn"
        assert title(4) in drawn_titles(), "#{title(4)} is not drawn"
        {:ok, context}
      end
    end

    scenario "the wheel leaves the panel alone under the New TODO dialog" do
      given_ "the calendar on today's first page, and the dialog opened with `n`", context do
        open_calendar_on_today!()
        refute drawn(~r/^\d+ earlier$/), "a fresh calendar starts past its first page"
        Keyboard.type("n")
        assert AppReset.wait_for_view(&(&1.dialog != nil)), "`n` did not open the dialog"
        {:ok, context}
      end

      when_ "the wheel turns over the dimmed panel beside it", context do
        Probes.send_scroll(0, -5, panel_x() + @panel_width / 2, @content_top + @first_row_y + 100)
        Process.sleep(500)
        {:ok, context}
      end

      then_ "the panel behind the dialog has not moved", context do
        refute drawn(~r/^\d+ earlier$/),
               "the panel paged behind the dialog: #{inspect(drawn(~r/earlier/))}"

        assert title(1) in drawn_titles(), "#{title(1)} scrolled away behind the dialog"
        {:ok, context}
      end
    end
  end
end
