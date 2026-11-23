defmodule TodoMe.StatusBarFullSpex do
  @moduledoc """
  When the status bar is full, the date with its zone and the counts are
  never cut, and the rest gives way: the hints first, then the query in the
  count label (never below `N matching "…"`), then the message (shell spec
  §2 "When the bar is full", §7 item 6 "Full bar").

  From QA F-043 / T-157 (shift 20261123-094801): at 960 wide, with a TODO
  due today, a picked zone and a 58-character search, the left end ran
  under the date and "1 due tod" was drawn over "Monday …". The search is
  typed with real key presses and the TODO is made through New TODO's
  Create; the zone and the due-today TODO are setup through the store.
  What is checked is that every item the bar draws fits the window, 16 px
  apart, worked out from the drawn text alone.

  At 930 a long title's "Created" message keeps its reason whole: its title
  goes down to `"…"` before "hidden by the search" is cut, and the cut
  message sits 16 to 24 px after the counts (shell spec §2 item 3, §7 item
  6 "Reason kept"; T-158, from QA's plan feedback on T-157, where it read
  `Created "Ring the plumbe…": hidden…`). The count label beside it reads
  `0 matching "…"`: the query's first five characters would cost the reason,
  so it drops to `"…"` in one step (T-165).
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @query "a very long search phrase that matches nothing at all here"
  @zone "Australia/Melbourne"
  @probe "Spex 358 due today"
  # Theme: font_size(:small), space(:md), space(:status_gap).
  @small 12
  @pad 12
  @gap 16
  @width 960
  @narrow 930
  @long_title "Ring the plumber about the upstairs bathroom leak before the weekend comes"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      TodoStore.set_time_zone(:system)
      File.rm("/tmp/todome_test_settings.json")
      AppReset.reset!()

      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  spex "A full status bar gives way without overprinting",
    description: "date and counts whole; hints, then the query, then the message are cut",
    tags: [:status_bar, :query, :layout, :resize] do
    scenario "F-043 at 960: a due-today TODO, a picked zone, a long search, then a create" do
      given_ "960 wide, a picked zone and a TODO due today", context do
        AppReset.reset_view!()
        ViewportResizer.resize(@width, 640)
        TodoStore.set_time_zone(@zone)
        assert AppReset.wait_for_todos(&(&1.time_zone == @zone)), "the zone was not set"
        TodoStore.create_todo(%{title: @probe, due_date: TodoStore.today()})
        assert AppReset.wait_for_text_matching?(~r/^\d+ due today$/), "nothing is due today"
        {:ok, context}
      end

      when_ "the long search is typed", context do
        AppReset.focus_field!(:search_field)
        Keyboard.type(@query)
        assert AppReset.wait_for_todos(&(&1.search == @query)), "the search was not typed"
        assert AppReset.wait_for_text_matching?(~r/^0 matching "/), "no match count drawn"
        {:ok, context}
      end

      then_ "every item fits, the query is cut and the hints gave way", context do
        label = drawn_starting("0 matching \"")
        assert String.starts_with?(label, "0 matching \"a very long"), "label: #{label}"
        assert String.ends_with?(label, "…\""), "the query was not cut: #{label}"
        refute Enum.any?(drawn(), &String.starts_with?(&1, "enter/esc")), "a hint is drawn"
        assert_fits!([label | counts()] ++ [date()])
        {:ok, context}
      end

      when_ "a TODO is created through New TODO with the search on", context do
        AppReset.press_element!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the button opened no dialog"
        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo]), "no dialog on screen"
        Process.sleep(400)
        AppReset.focus_field!(:title_field)
        Keyboard.type("Spex 358 created")
        Process.sleep(300)
        Keyboard.chord(:key_enter, [:ctrl])

        assert AppReset.wait_for_todos(
                 &Enum.any?(&1.all, fn t -> t.title == "Spex 358 created" end)
               ),
               "Create stored nothing"

        {:ok, context}
      end

      then_ "the message shows between the counts and the date, and all of it fits", context do
        assert AppReset.wait_for_text_matching?(~r/^Created/), "no Created message drawn"
        label = drawn_starting("0 matching \"")
        message = drawn_starting("Created")
        assert String.starts_with?(label, "0 matching \"") and String.ends_with?(label, "\"")
        assert_fits!([label | counts()] ++ [message, date()])
        {:ok, context}
      end
    end

    scenario "Reason kept at 930: a 75-character title's Created message ends whole" do
      given_ "930 wide, a picked zone, a TODO due today and the long search", context do
        ViewportResizer.resize(@narrow, 640)
        Process.sleep(500)
        assert AppReset.wait_for_todos(&(&1.time_zone == @zone)), "the zone is not set"
        assert AppReset.wait_for_text_matching?(~r/^\d+ due today$/), "nothing is due today"
        assert AppReset.wait_for_todos(&(&1.search == @query)), "the search is not on"
        {:ok, context}
      end

      when_ "a TODO with a 75-character title is created through New TODO", context do
        AppReset.press_element!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the button opened no dialog"
        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo]), "no dialog on screen"
        Process.sleep(400)
        AppReset.focus_field!(:title_field)
        Keyboard.type(@long_title)
        Process.sleep(300)
        Keyboard.chord(:key_enter, [:ctrl])

        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @long_title end)),
               "Create stored nothing"

        {:ok, context}
      end

      then_ "the message ends in the whole reason, its title cut instead", context do
        # The message is posted without its reason and amended once the
        # tools bar sees the store's next snapshot (`announce_created/2`):
        # wait for the amended one, or a loaded run reads the first.
        assert AppReset.wait_for_text_matching?(~r/^Created ".*": hidden/u),
               "no Created message with a reason drawn"

        message = drawn_starting("Created \"R")
        assert String.ends_with?(message, "\": hidden by the search"), "message: #{message}"
        assert String.contains?(message, "…"), "the title was not cut: #{message}"
        # The query's five characters would cost the reason, so the label
        # drops in one step to `"…"`, never a sliver (T-165's ruling).
        label = drawn_starting("0 matching \"")
        assert label == "0 matching \"…\"", "label: #{inspect(label)}"
        items = [label | counts()] ++ [message, date()]
        assert_fits!(items, @narrow)

        # Right-aligned against the date, so the room it leaves over is the
        # extra on its left gap: no more than 8 px past the 16.
        slack = @narrow - needed(items)
        assert slack <= 8.5, "the message starts #{round(16 + slack)} px after the counts"
        {:ok, context}
      end
    end
  end

  defp drawn, do: ScenicMcp.Query.rendered_text_list()

  defp drawn_starting(prefix) do
    found = Enum.find(drawn(), &String.starts_with?(&1, prefix))
    assert found, "nothing drawn starts #{inspect(prefix)}: #{inspect(drawn())}"
    found
  end

  defp counts, do: Enum.filter(drawn(), &(&1 =~ ~r/^\d+ (open|late|due today)$/))

  defp date do
    found = Enum.find(drawn(), &(&1 =~ ~r/^\w+day \d+ \w+ · Australia\/Melbourne$/))
    assert found, "the date and zone are not drawn whole: #{inspect(drawn())}"
    found
  end

  defp text_width(text) do
    {:ok, {Scenic.Assets.Static.Font, metrics}} = Scenic.Assets.Static.meta(:ibm_plex_mono)
    FontMetrics.width(text, @small, metrics)
  end

  # The bar draws its items left to right from `pad`, the date right-aligned
  # at `W − pad`, each `gap` apart: they overprint exactly when their widths
  # and gaps add up to more than the window.
  defp assert_fits!(items, width \\ @width) do
    total = needed(items)

    assert total <= width + 0.5,
           "the status bar needs #{round(total)} px in #{width}: #{inspect(items)}"
  end

  defp needed(items),
    do: Enum.sum(Enum.map(items, &text_width/1)) + @gap * (length(items) - 1) + 2 * @pad
end
