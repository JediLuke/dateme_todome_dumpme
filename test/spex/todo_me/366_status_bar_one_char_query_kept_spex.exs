defmodule TodoMe.StatusBarOneCharQueryKeptSpex do
  @moduledoc """
  When the status bar is full, the search count drops from its floor to
  `N matching "…"` only when that is what saves the message's end (shell
  spec §2 item 2, §7 item 6 "Reason kept"; T-167, from reviewer 170401's
  nit 1 on T-165). A one-character query is as wide as `"…"`, so dropping
  it frees nothing: `"q"` is never hidden, and when even `"…"` would leave
  the message cut at its end the label keeps its floor and the message is
  cut instead.

  The state is spex 358's "Reason kept" one with a one-character search:
  930 wide, Australia/Melbourne, a TODO due today, and a 75-character title
  created through New TODO's Create under the search. The zone and the
  due-today TODO are setup through the store; the search is typed and the
  window is resized as a user would. The narrower width is worked out from
  the drawn text alone: the room the message's floor
  (`Created "…": hidden by the search`) needs beside `N matching "…"`, less
  20 px.
  """
  use SexySpex

  alias TodoMe.RadixCache.TodoStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @query "q"
  @zone "Australia/Melbourne"
  @probe "Spex 366 due today"
  @title "Ring the plumber about the upstairs bathroom leak before the weekend comes"
  @reason ": hidden by the search"
  # Theme: font_size(:small), space(:md), space(:status_gap).
  @small 12
  @pad 12
  @gap 16
  @narrow 930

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

  spex "A one-character search is never dropped to \"…\"",
    description: "the count drops to \"…\" only when that saves the message's end",
    tags: [:status_bar, :query, :layout, :resize] do
    scenario "930 wide, `q` searched, a 75-character title created, then narrower" do
      given_ "930 wide, a picked zone, a TODO due today and `q` typed in search", context do
        AppReset.reset_view!()
        ViewportResizer.resize(@narrow, 640)
        Process.sleep(500)
        TodoStore.set_time_zone(@zone)
        assert AppReset.wait_for_todos(&(&1.time_zone == @zone)), "the zone was not set"
        TodoStore.create_todo(%{title: @probe, due_date: TodoStore.today()})
        assert AppReset.wait_for_text_matching?(~r/^\d+ due today$/), "nothing is due today"
        AppReset.focus_field!(:search_field)
        Keyboard.type(@query)
        assert AppReset.wait_for_todos(&(&1.search == @query)), "the search was not typed"
        {:ok, context}
      end

      when_ "a TODO with a 75-character title is created through New TODO", context do
        AppReset.press_element!(:new_todo)
        assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the button opened no dialog"
        assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo]), "no dialog on screen"
        Process.sleep(400)
        AppReset.focus_field!(:title_field)
        Keyboard.type(@title)
        Process.sleep(300)
        Keyboard.chord(:key_enter, [:ctrl])

        assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == @title end)),
               "Create stored nothing"

        {:ok, context}
      end

      then_ "the bar reads `N matching \"q\"` and the message keeps its reason", context do
        # Posted without its reason, amended a snapshot later: wait for that.
        assert AppReset.wait_for_text_matching?(~r/^Created ".*": hidden/u),
               "no Created message with a reason drawn"

        message = drawn_starting("Created \"")
        assert String.ends_with?(message, "\"" <> @reason), "message: #{inspect(message)}"
        label = label!()
        assert label =~ ~r/^\d+ matching "q"$/, "the query was dropped: #{inspect(label)}"
        assert_fits!([label | counts()] ++ [message, date()], @narrow)
        {:ok, Map.put(context, :narrower, narrower(label))}
      end

      when_ "the window narrows until even `\"…\"` would leave the reason cut", context do
        ViewportResizer.resize(context.narrower, 640)
        Process.sleep(500)
        assert AppReset.wait_for_text_matching?(~r/^Created ".*…$/u), "the message was not cut"
        {:ok, context}
      end

      then_ "the label still reads `\"q\"`, the message is cut, and all of it fits", context do
        label = label!()
        assert label =~ ~r/^\d+ matching "q"$/, "the query was dropped: #{inspect(label)}"
        message = drawn_starting("Created \"")
        refute String.ends_with?(message, @reason), "the reason still fits: #{message}"
        assert_fits!([label | counts()] ++ [message, date()], context.narrower)
        {:ok, context}
      end
    end
  end

  # The widest window at which `Created "…": hidden by the search` would not
  # fit beside `N matching "…"`, less 20 px: there dropping the query saves
  # nothing.
  defp narrower(label) do
    dropped = String.replace(label, ~s("q"), ~s("…"))
    floor = ~s(Created "…") <> @reason
    round(needed([dropped | counts()] ++ [floor, date()])) - 20
  end

  defp label! do
    assert AppReset.wait_for_text_matching?(~r/^\d+ matching "/), "no match count drawn"
    found = Enum.find(drawn(), &(&1 =~ ~r/^\d+ matching "/))
    assert found, "no match count drawn: #{inspect(drawn())}"
    found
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
  defp assert_fits!(items, width) do
    total = needed(items)

    assert total <= width + 0.5,
           "the status bar needs #{round(total)} px in #{width}: #{inspect(items)}"
  end

  defp needed(items),
    do: Enum.sum(Enum.map(items, &text_width/1)) + @gap * (length(items) - 1) + 2 * @pad
end
