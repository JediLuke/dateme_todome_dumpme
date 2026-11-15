defmodule TodoMe.EmptySearchQueryThatFitsSpex do
  @moduledoc """
  The list's empty state quotes a search query exactly as wide as its
  room whole: `No TODOs match "<query>"`, not the query less its last
  letter and a "…".

  From QA B-384 (shift 20261018-040001, the last core caller): the
  headline's `quoted/4` called `FontMetrics.shorten/5` directly, which
  keeps room for its "…" even when the text fits.

  Black-box, as spex 267: a 300-character query shows how many glyphs the
  headline has room for (the cut keeps all it can); the query is then
  typed at exactly that many, and the quoted text must be all of it.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @headline "No TODOs match \""
  @prefix "Fit probe "

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    on_exit(fn -> AppReset.reset!() end)
    :ok
  end

  defp probe(length), do: @prefix <> String.duplicate("x", length - String.length(@prefix))

  # The quoted query of the drawn headline, or nil.
  defp quoted do
    Enum.find_value(ScenicMcp.Query.rendered_text_list(), fn run ->
      if String.starts_with?(run, @headline),
        do: run |> String.replace_prefix(@headline, "") |> String.replace_suffix("\"", "")
    end)
  end

  defp wait_for_quoted(pred) do
    Enum.find_value(1..30, fn _try ->
      q = quoted()
      if q && pred.(q), do: q, else: Process.sleep(100) && nil
    end)
  end

  # Typed into the search bar as a person does, over whatever it held.
  defp search!(text) do
    AppReset.reset_view!()
    assert AppReset.wait_for_on_screen?([:search_field])
    Process.sleep(300)
    AppReset.click_element_at!(:search_field)
    Process.sleep(300)
    Keyboard.chord(:key_a, [:ctrl])
    Keyboard.type(text)
  end

  spex "A search query exactly as wide as the empty state's room is quoted whole",
    description: "No TODOs match \"<query>\" keeps a query that fits",
    tags: [:search, :list] do
    scenario "a query typed at exactly the headline's room" do
      given_ "a 300-character query that matches nothing", context do
        search!(probe(300))
        cut = wait_for_quoted(&String.ends_with?(&1, "…"))
        assert cut, "the headline never quoted the long query cut: #{inspect(quoted())}"
        {:ok, Map.put(context, :room, String.length(cut))}
      end

      when_ "a query of exactly that many glyphs is typed instead", context do
        title = probe(context.room)
        search!(title)
        wait_for_quoted(&(&1 == title))
        {:ok, Map.put(context, :title, title)}
      end

      then_ "the headline quotes all of it", context do
        assert quoted() == context.title,
               "a #{context.room}-glyph query that fits was cut: #{inspect(quoted())}"

        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end
end
