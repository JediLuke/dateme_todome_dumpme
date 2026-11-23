defmodule TodoMe.LongSearchFitsSpex do
  @moduledoc """
  A long search that matches nothing keeps the empty list's headline inside
  the list, the query cut with "…" inside its quotes. The status bar's count
  carries the whole query, cut only where the bar's room runs out, never at
  a fixed share of it (shell spec §2 "When the bar is full", §7 item 6
  "Whole query"; T-162).

  From QA B-222 (shift 20261015-151001): the headline `No TODOs match "…"`
  was drawn at full length and centred, so a long query ran it off both
  sides of the list; the status bar's count carried the whole query too and
  ran to the window's edge. B-222 capped the count at half the bar to keep
  room for a key hint; the hints went with T-98, and at 960 the cap left a
  58-character query cut with ~220 px of bare bar before the date, while
  the search field shows only its tail (QA 20261123-132001, T-162).

  Typed with real key presses into the bar; the search itself is asserted
  against the store, the bar's fit from the drawn text alone.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  # One word, so the bar's facet popup never opens; it matches no fixture TODO.
  @query String.duplicate("zq", 100)
  # T-162's acceptance 1: matches nothing in the fixture.
  @sentence "plumber about the boiler pressure valve again before Friday"
  @created "Spex 128 created"
  # Theme.font_size(:heading) and (:small); space(:md), space(:status_gap).
  @heading 20
  @small 12
  @pad 12
  @gap 16
  @narrow 960

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    original = ViewportResizer.viewport_size()

    on_exit(fn ->
      AppReset.reset!()

      case original do
        {width, height} -> ViewportResizer.resize(width, height)
        _unknown -> ViewportResizer.resize(1680, 1005)
      end
    end)

    :ok
  end

  defp window_width do
    {:ok, %Scenic.ViewPort{size: {width, _height}}} = Scenic.ViewPort.info(:main_viewport)
    width
  end

  defp text_width(text, size) do
    {:ok, {Scenic.Assets.Static.Font, metrics}} = Scenic.Assets.Static.meta(:ibm_plex_mono)
    FontMetrics.width(text, size, metrics)
  end

  defp drawn, do: ScenicMcp.Query.rendered_text_list()

  defp drawn(prefix), do: Enum.find(drawn(), &String.starts_with?(&1, prefix))

  defp counts, do: Enum.filter(drawn(), &(&1 =~ ~r/^\d+ (open|late|due today)$/))

  defp date do
    found = Enum.find(drawn(), &(&1 =~ ~r/^\w+day \d+ \w+( · .+)?$/))
    assert found, "the date is not drawn: #{inspect(drawn())}"
    found
  end

  # The bar draws its items left to right from `pad`, the date right-aligned
  # at `W − pad`, each `gap` apart: the room left over is what the window
  # has beyond their widths and gaps.
  defp slack(items, width) do
    needed =
      Enum.sum(Enum.map(items, &text_width(&1, @small))) + @gap * (length(items) - 1) +
        2 * @pad

    width - needed
  end

  spex "A long search fits the empty list and the status bar",
    description: "the headline cuts the query with …; the bar's count keeps all it has room for",
    tags: [:query, :layout, :status_bar] do
    scenario "a 200-character search that matches nothing" do
      given_ "the whole list with the search bar pressed", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_todos(&(length(&1.visible) > 1)), "the list never filled"
        AppReset.focus_field!(:search_field)
        {:ok, context}
      end

      when_ "the long query is typed", context do
        Keyboard.type(@query)
        {:ok, context}
      end

      then_ "the store searches the whole query and finds nothing", context do
        assert AppReset.wait_for_todos(&(&1.search == @query and &1.visible == [])),
               "the search was not the whole query: #{inspect(AppReset.todos().search)}"

        {:ok, context}
      end

      then_ "the headline fits the list, its query cut with … inside the quotes", context do
        assert AppReset.wait_for_text_matching?(~r/^No TODOs match/), "no empty-list headline"
        headline = drawn("No TODOs match")
        width = window_width()

        assert text_width(headline, @heading) <= width - 16,
               "the headline is #{round(text_width(headline, @heading))} px " <>
                 "in a #{round(width)} px list"

        assert String.ends_with?(headline, "…\""), "the headline was not cut: #{headline}"
        {:ok, context}
      end

      then_ "the bar's count is cut only where the room runs out, past half the bar", context do
        count = drawn("0 matching")
        assert count, "no match count in the status bar"
        assert String.ends_with?(count, "…\""), "the count was not cut: #{count}"
        width = window_width()

        assert text_width(count, @small) > width / 2,
               "the count is still cut at half the bar: #{inspect(count)}"

        # Fits with every gap, and the cut leaves less than two characters
        # (7.2 px each at 12) of bare bar beside it.
        left = slack([count | counts()] ++ [date()], width)
        assert left >= -0.5, "the bar overprints by #{round(-left)} px: #{inspect(count)}"
        assert left < 2 * 7.2 + 0.5, "the count was cut #{round(left)} px short of its room"
        {:ok, context}
      end
    end

    scenario "960 wide: a 59-character query reads whole, gives way to a message, comes back" do
      given_ "960 wide, the list, the search bar pressed", context do
        AppReset.reset_view!()
        ViewportResizer.resize(@narrow, 640)
        Process.sleep(500)
        assert AppReset.wait_for_todos(&(length(&1.visible) > 1)), "the list never filled"
        assert AppReset.wait_for_todos(&(&1.time_zone == :system)), "a zone is picked"
        AppReset.focus_field!(:search_field)
        {:ok, context}
      end

      when_ "the sentence is typed", context do
        Keyboard.type(@sentence)
        assert AppReset.wait_for_todos(&(&1.search == @sentence)), "the search was not typed"
        {:ok, context}
      end

      then_ "the bar reads the whole query, then the counts and the date, all fitting",
            context do
        whole = "0 matching \"#{@sentence}\""

        assert AppReset.wait_for_text_matching?(~r/^0 matching "#{@sentence}"$/),
               "the count is not the whole query: #{inspect(drawn("0 matching"))}"

        assert slack([whole | counts()] ++ [date()], @narrow) >= -0.5,
               "the bar overprints: #{inspect(drawn())}"

        {:ok, context}
      end

      when_ "a TODO is created through New TODO with the search on", context do
        AppReset.press_element!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the button opened no dialog"
        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo]), "no dialog on screen"
        Process.sleep(400)
        AppReset.focus_field!(:title_field)
        Keyboard.type(@created)
        Process.sleep(300)
        Keyboard.chord(:key_enter, [:ctrl])

        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @created end)),
               "Create stored nothing"

        {:ok, context}
      end

      then_ "the query gives way to the message, never below `0 matching \"…\"`", context do
        assert AppReset.wait_for_text_matching?(~r/^Created/), "no Created message drawn"
        count = drawn("0 matching \"")
        message = drawn("Created")
        assert count && message, "drawn: #{inspect(drawn())}"
        assert String.ends_with?(count, "\""), "the count lost its quote: #{count}"
        assert count != "0 matching \"#{@sentence}\"", "the query did not give way: #{count}"

        assert slack([count | counts()] ++ [message, date()], @narrow) >= -0.5,
               "the bar overprints: #{inspect(drawn())}"

        {:ok, context}
      end

      then_ "with the message gone the query is whole again", context do
        assert AppReset.wait_for_todos(&(&1.search == @sentence)), "the search went"

        assert wait_until(fn -> drawn("Created") == nil end, 8_000),
               "the Created message never cleared"

        assert AppReset.wait_for_text_matching?(~r/^0 matching "#{@sentence}"$/),
               "the query did not come back whole: #{inspect(drawn("0 matching"))}"

        {:ok, context}
      end
    end
  end

  defp wait_until(fun, ms) when ms <= 0, do: fun.()

  defp wait_until(fun, ms) do
    if fun.() do
      true
    else
      Process.sleep(100)
      wait_until(fun, ms - 100)
    end
  end
end
