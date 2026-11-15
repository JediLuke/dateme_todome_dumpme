defmodule TodoMe.LongSearchFitsSpex do
  @moduledoc """
  A long search that matches nothing keeps the empty list's headline inside
  the list, the query cut with "…" inside its quotes, and leaves the status
  bar room for its hint.

  From QA B-222 (shift 20261015-151001): the headline `No TODOs match "…"`
  was drawn at full length and centred, so a long query ran it off both
  sides of the list; the status bar's count carried the whole query too,
  ran to the window's edge and pushed the hint out. Typed with real key
  presses into the bar; the search itself is asserted against the store.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  # One word, so the bar's facet popup never opens; it matches no fixture TODO.
  @query String.duplicate("zq", 100)
  # Theme.font_size(:heading) and (:small): the headline's and the bar's.
  @heading 20
  @small 12
  @hint "enter/esc back to list"

  # With the details pane shut the list is the window's whole width.
  defp list_width do
    {:ok, %Scenic.ViewPort{size: {width, _height}}} = Scenic.ViewPort.info(:main_viewport)
    width
  end

  defp text_width(text, size) do
    {:ok, {Scenic.Assets.Static.Font, metrics}} = Scenic.Assets.Static.meta(:ibm_plex_mono)
    FontMetrics.width(text, size, metrics)
  end

  defp drawn(prefix),
    do: Enum.find(ScenicMcp.Query.rendered_text_list(), &String.starts_with?(&1, prefix))

  spex "A long search fits the empty list and the status bar",
    description: "the headline and the count cut the query with …; the hint stays",
    tags: [:query, :layout] do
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
        width = list_width()

        assert text_width(headline, @heading) <= width - 16,
               "the headline is #{round(text_width(headline, @heading))} px " <>
                 "in a #{round(width)} px list"

        assert String.ends_with?(headline, "…\""), "the headline was not cut: #{headline}"
        {:ok, context}
      end

      then_ "the status bar's count is cut and its hint is still drawn", context do
        count = drawn("0 matching")
        assert count, "no match count in the status bar"
        assert String.ends_with?(count, "…\""), "the count was not cut: #{count}"

        assert AppReset.wait_for_text?(@hint),
               "the hint is gone; the bar reads #{inspect(count)}"

        assert text_width(count, @small) + text_width(@hint, @small) < list_width(),
               "the count and the hint overlap"

        {:ok, context}
      end
    end
  end
end
