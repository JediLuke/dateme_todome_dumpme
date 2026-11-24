defmodule TodoMe.ThemeSwitchKeepsCalendarSpex do
  @moduledoc """
  A Day / Night switch changes colour only (T-177 part 4, QA F-050; shell
  spec §4, §7 item 11). The switch rebuilds every layer, and the month the
  calendar shows and the day picked in it lived only in the calendar pane,
  so a calendar moved on two months, with a day picked there, came back on
  this month and today after Day.

  All by mouse, as Luke works: the view switch's Calendar, the month's `>`
  twice, a day cell, ⋯, Day. The check is what is drawn: the month's title
  and the day panel's heading.

  The view says day before the root has rebuilt the layers, and the old pane
  draws the old month until then, so a read straight after the press would
  pass on the old pane (377's lesson, reviewer 20261124-183601 nit 1). The
  spex first waits for the pane to draw by day (the panel's add button
  changes colour), and only then looks for the month.
  """
  use SexySpex

  alias Calendex.Core.Grid
  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, Png, ViewportResizer}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    ViewportResizer.resize(1680, 1005)
    Process.sleep(900)

    on_exit(fn ->
      ViewStore.set_theme(:night)
      ViewStore.show_list()
      AppReset.reset!()
    end)

    :ok
  end

  spex "A theme switch keeps the calendar's month and picked day",
    description: "a month moved to and a day picked stay drawn through Day (T-177 part 4)",
    tags: [:menubar, :mouse, :theme, :calendar] do
    scenario "two months on, a day picked, then ⋯ → Day" do
      given_ "night, the calendar moved two months on, the 15th picked", context do
        start!()
        today = AppReset.todos().today
        this_month = Grid.for_month(today, today)
        assert AppReset.wait_for_text?(Grid.title(this_month)), "the calendar shows no month"

        later = this_month |> Grid.next_month(today) |> Grid.next_month(today)

        AppReset.press_element!({:cal_next, this_month.month})
        AppReset.press_element!({:cal_next, Grid.next_month(this_month, today).month})

        assert AppReset.wait_for_text?(Grid.title(later)),
               "the month's > did not move the calendar two months on"

        day = %{later.month | day: 15}
        AppReset.press_element!({:cal_day, day})
        heading = Calendar.strftime(day, "%A, %B %-d")
        assert AppReset.wait_for_text?(heading), "the press on the 15th did not pick it"

        {:ok, Map.merge(context, %{this_month: this_month, later: later, heading: heading})}
      end

      when_ "⋯ opens the menu and Day is pressed", context do
        night = add_button_pixel()
        press_day!()
        assert wait_for_pixel_change(night), "the calendar never drew by day"
        {:ok, context}
      end

      then_ "the calendar still shows that month with that day picked", context do
        assert AppReset.wait_for_text?(Grid.title(context.later), 5_000) and
                 AppReset.wait_for_text?(context.heading, 2_000),
               "the switch lost the calendar's place: it shows " <>
                 inspect(drawn_titles(context))

        refute ScenicMcp.Query.text_visible?(Grid.title(context.this_month)),
               "the calendar came back on this month after Day"

        {:ok, context}
      end

      and_ "a press on the next month still steps on from there", context do
        AppReset.press_element!({:cal_next, context.later.month})
        today = AppReset.todos().today
        next = Grid.next_month(context.later, today)

        assert AppReset.wait_for_text?(Grid.title(next)),
               "the month's > after the switch did not step on from the kept month"

        ViewStore.set_theme(:night)
        assert AppReset.wait_for_view(&(&1.theme == :night)), "the theme did not go back to night"
        {:ok, context}
      end
    end
  end

  defp start! do
    AppReset.reset!()
    AppReset.reset_view!()
    assert AppReset.wait_for_view(&(&1.theme == :night)), "the reset left the app by day"
    # The reset rebuilds the layers; let it settle before the first press.
    Process.sleep(900)
    AppReset.press_element!(:view_seg_calendar)
    assert AppReset.wait_for_view(&(&1.mode == :calendar)), "the press did not show the calendar"
    Process.sleep(600)
  end

  defp press_day! do
    {x, y} = AppReset.element_point!(:main_menu_button)
    Probes.click(x, y)
    assert AppReset.wait_for_text?("Keyboard shortcuts"), "the dots opened no menu"
    Process.sleep(300)

    {x, y} = AppReset.element_point!({:main_menu_theme, :day})
    Probes.click(x, y)
    assert AppReset.wait_for_view(&(&1.theme == :day)), "the press on Day did not switch"
  end

  defp wait_for_pixel_change(before, tries \\ 60) do
    cond do
      add_button_pixel() != before -> true
      tries == 0 -> false
      true -> Process.sleep(150) && wait_for_pixel_change(before, tries - 1)
    end
  end

  # The day panel's add button, near its right end: its fill, clear of the
  # label, which is `surface_raised` by night and by day a light one.
  defp add_button_pixel do
    {x, y} = AppReset.element_point!(:cal_add_todo, {0.97, 0.5})
    path = "/tmp/spex378_calendar.png"
    TodoMe.TestHelpers.Screenshot.take!(path, 200)
    Png.pixel(Png.decode!(path), round(x), round(y))
  end

  defp drawn_titles(context) do
    [context.this_month, context.later]
    |> Enum.map(&Grid.title/1)
    |> Enum.filter(&ScenicMcp.Query.text_visible?/1)
  end
end
