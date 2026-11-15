defmodule TodoMe.SearchHintNoGapSpex do
  @moduledoc """
  The empty search field's hint, cut to a shrunken field, ends in "…"
  straight after a whole word: "search — try tag: status:…", never
  "search — try tag: status: …".

  From QA B-256 (shift 20261016-005001): the search field gives up width
  below about 1230 px (B-043), and its hint was cut with
  `FontMetrics.shorten/5`, which cuts at a character and kept the space
  before the "…" (B-241's pattern). At 1184 px wide the hint's room cuts
  it just after "status: ".
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, ViewportResizer}

  @width 1184
  @height 1005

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

  spex "A cut search hint has no gap before its …",
    description: "the shrunken search field's hint is cut after a word, not a space",
    tags: [:search, :layout] do
    scenario "a window narrow enough to shrink the search field" do
      given_ "an empty search field", context do
        AppReset.reset_view!()
        assert AppReset.wait_for_text_matching?(~r/^search — try/u), "no search hint drawn"
        {:ok, context}
      end

      when_ "the window is narrowed to #{@width} px", context do
        ViewportResizer.resize(@width, @height)

        assert AppReset.wait_for_text_matching?(~r/^search — try.*…$/u),
               "the hint is not drawn cut: #{inspect(hints())}"

        Process.sleep(300)
        {:ok, context}
      end

      then_ "the hint ends in a word and its …", context do
        gapped = Enum.filter(hints(), &(&1 =~ ~r/\s…$/u))
        assert gapped == [], "cut with a gap before the …: #{inspect(gapped)}"
        {:ok, context}
      end
    end
  end

  defp hints do
    ScenicMcp.Query.text_with_positions()
    |> Enum.map(& &1.text)
    |> Enum.filter(&String.starts_with?(&1, "search"))
  end
end
