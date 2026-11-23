defmodule TodoMe.StatusBarShortQuerySpex do
  @moduledoc """
  When the status bar is full, the search count keeps up to six characters
  of its query as its floor: a short query stays whole (`1 matching
  "pipe"`) and a long one keeps its first five and "…" (`0 matching
  "plumb…"`), never `"…"` alone (shell spec §2 "When the bar is full" item
  2, §7 item 6 "Short query kept").

  From QA's plan feedback on T-162 (shift 20261123-152401) and T-165: at 960
  a 4-character search under a "Created …" message read `1 matching "…"`,
  so the "1" had nothing to say what it counted, and cutting "pipe" gave the
  title only three characters more. The search is typed after a press on
  the search field and each TODO is made through New TODO's Create; the
  checks read the drawn text, and every item of the bar must fit the window
  16 px apart, worked out from the drawn widths alone (as spex 358 does).
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  @short "pipe"
  @long "plumber about the boiler pressure valve again before Friday"
  @title ~s(Buy a 12" length of copper pipe and two elbow joints from the hardware shop on Thursday)
  # Theme: font_size(:small), space(:md), space(:status_gap).
  @small 12
  @pad 12
  @gap 16
  @width 960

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

  spex "A full status bar keeps a short query whole",
    description: "the count label's floor is up to six characters of the query, not \"…\"",
    tags: [:status_bar, :query, :layout, :resize] do
    scenario "960 wide, `pipe` searched, a long title created" do
      given_ "960 wide and `pipe` typed in the search field", context do
        search!(@short)
        {:ok, context}
      end

      when_ "a TODO with a long quoted title is created through New TODO", context do
        create!(@title)
        {:ok, context}
      end

      then_ "the bar reads `1 matching \"pipe\"` whole and the title is cut instead", context do
        assert AppReset.wait_for_text_matching?(~r/^Created "Buy/), "no Created message drawn"
        message = drawn_starting("Created \"Buy")
        assert String.contains?(message, "…"), "the title was not cut: #{message}"
        # The count comes with the store's next snapshot, not the message's:
        # under load the message is drawn first, beside `0 matching`.
        assert AppReset.wait_for_text_matching?(~r/^1 matching "/), "the count never read 1"
        label = drawn_starting("1 matching \"")
        assert label == "1 matching \"pipe\"", "the query was cut: #{inspect(label)}"
        assert_fits!([label | counts()] ++ [message, date()])
        {:ok, context}
      end
    end

    scenario "960 wide, a 58-character search, the new TODO hidden by it" do
      given_ "960 wide and the long search typed", context do
        search!(@long)
        {:ok, context}
      end

      when_ "the same title is created through New TODO", context do
        create!(@title)
        {:ok, context}
      end

      then_ "the label keeps `plumb…` and the message its whole reason", context do
        # Posted without its reason, amended a snapshot later: wait for that.
        assert AppReset.wait_for_text_matching?(~r/^Created "Buy.*": hidden/u),
               "no Created message with a reason drawn"

        message = drawn_starting("Created \"Buy")

        assert String.ends_with?(message, "\": hidden by the search"),
               "the reason was lost: #{inspect(message)}"

        label = drawn_starting("0 matching \"")
        [_all, shown] = Regex.run(~r/^0 matching "(.*)"$/u, label)

        kept_whole? = shown == @long
        cut? = String.ends_with?(shown, "…") and String.length(shown) >= 6

        assert kept_whole? or cut?,
               "the label is below `0 matching \"plumb…\"`: #{inspect(label)}"

        assert String.starts_with?(@long, String.replace_suffix(shown, "…", "")),
               "the query was cut in its middle: #{inspect(label)}"

        assert_fits!([label | counts()] ++ [message, date()])
        {:ok, context}
      end
    end
  end

  defp search!(query) do
    AppReset.reset!()
    AppReset.reset_view!()
    ViewportResizer.resize(@width, 640)
    Process.sleep(500)
    assert AppReset.wait_for_todos(&(length(&1.visible) > 1)), "the list never filled"
    AppReset.focus_field!(:search_field)
    Keyboard.type(query)
    assert AppReset.wait_for_todos(&(&1.search == query)), "the search was not typed"
  end

  defp create!(title) do
    AppReset.press_element!(:new_todo)
    assert AppReset.wait_for_view(&(&1.dialog == :new_todo)), "the button opened no dialog"
    assert AppReset.wait_for_on_screen?([:cancel_todo, :create_todo]), "no dialog on screen"
    Process.sleep(400)
    AppReset.focus_field!(:title_field)
    Keyboard.type(title)
    Process.sleep(300)
    Keyboard.chord(:key_enter, [:ctrl])

    assert AppReset.wait_for_todos(&Enum.any?(&1.all, fn t -> t.title == title end)),
           "Create stored nothing for #{inspect(title)}"
  end

  defp drawn, do: ScenicMcp.Query.rendered_text_list()

  defp drawn_starting(prefix) do
    found = Enum.find(drawn(), &String.starts_with?(&1, prefix))
    assert found, "nothing drawn starts #{inspect(prefix)}: #{inspect(drawn())}"
    found
  end

  defp counts, do: Enum.filter(drawn(), &(&1 =~ ~r/^\d+ (open|late|due today)$/))

  defp date do
    found = Enum.find(drawn(), &(&1 =~ ~r/^\w+day \d+ \w+( · .+)?$/u))
    assert found, "the date is not drawn whole: #{inspect(drawn())}"
    found
  end

  defp text_width(text) do
    {:ok, {Scenic.Assets.Static.Font, metrics}} = Scenic.Assets.Static.meta(:ibm_plex_mono)
    FontMetrics.width(text, @small, metrics)
  end

  # The bar draws its items left to right from `pad`, the date right-aligned
  # at `W − pad`, each `gap` apart: they overprint exactly when their widths
  # and gaps add up to more than the window.
  defp assert_fits!(items) do
    total = Enum.sum(Enum.map(items, &text_width/1)) + @gap * (length(items) - 1) + 2 * @pad

    assert total <= @width + 0.5,
           "the status bar needs #{round(total)} px in #{@width}: #{inspect(items)}"
  end
end
