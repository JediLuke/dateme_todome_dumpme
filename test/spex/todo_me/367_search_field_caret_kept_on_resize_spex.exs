defmodule TodoMe.SearchFieldCaretKeptOnResizeSpex do
  @moduledoc """
  A width change re-fits the search field's sideways scroll to its caret,
  focused or not: a narrower field shows the query's end with the caret at
  its right, a wider one the whole query from its start (search spec §3
  "Long query", designer 20261123-231601; T-169).

  From QA F-046 (shift 20261123-230801): a long query typed at 1280 and a
  resize to 960 kept the 1280 field's offset, so the narrower field showed
  `plumber abo`, a slice from the middle, with the caret out of view until
  the next key.

  Typed with real key presses; the window resized as the driver reshapes it.
  What the field shows is read from its drawn script: its width (the
  scissor), the text's x after the scroll, and the caret's bar.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, ViewportResizer}

  # QA's query: wider than the field at 1280 and at 1680 (260 px).
  @query "the plumber about the leaking"
  # Fits the 1680 field whole (24 × 9.6 px + its 10 px inset and margin).
  @short "call the plumber at nine"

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

  # `%{width:, text_x:, text_end:, caret_x:}` in the field's own pixels, from
  # the script it draws: `scissor {w, h}`, then the scroll's translate, then
  # the text's inset and the text; the caret is a 2-wide rect after it.
  defp field(query \\ @query) do
    {:ok, vp} = Scenic.ViewPort.info(:main_viewport)
    [{_id, script, _owner}] = :ets.lookup(vp.script_table, "search_field")
    {width, _h} = Enum.find_value(script, &(match?({:scissor, _}, &1) && elem(&1, 1)))
    after_scissor = Enum.drop_while(script, &(not match?({:scissor, _}, &1)))
    [{:translate, {scroll_x, _}}, {:translate, {inset_x, _}} | _] = translates(after_scissor)
    size = Enum.find_value(script, &(match?({:font_size, _}, &1) && elem(&1, 1)))
    text_x = scroll_x + inset_x

    caret_x =
      case Enum.split_while(after_scissor, &(not match?({:draw_rect, {2, _, _}}, &1))) do
        {before, [_caret | _]} ->
          {:translate, {dx, _}} = List.last(translates(before))
          scroll_x + dx

        {_all, []} ->
          nil
      end

    %{width: width, text_x: text_x, text_end: text_x + text_width(query, size), caret_x: caret_x}
  end

  defp translates(ops), do: Enum.filter(ops, &match?({:translate, _}, &1))

  defp text_width(text, size) do
    {:ok, {Scenic.Assets.Static.Font, metrics}} = Scenic.Assets.Static.meta(:ibm_plex_mono)
    FontMetrics.width(text, size, metrics)
  end

  # The field once it is no longer `old_width` wide (a resize reaches it a
  # cast later).
  defp field_after_resize(old_width, query \\ @query, tries \\ 40) do
    now = field(query)

    cond do
      now.width != old_width -> now
      tries == 0 -> flunk("the search field stayed #{old_width} px wide: #{inspect(now)}")
      true -> Process.sleep(100) && field_after_resize(old_width, query, tries - 1)
    end
  end

  # The caret blinks: its bar is in the script only half the time.
  defp field_with_caret(query, tries \\ 15) do
    now = field(query)

    cond do
      now.caret_x != nil -> now
      tries == 0 -> flunk("no caret drawn in the focused field: #{inspect(now)}")
      true -> Process.sleep(100) && field_with_caret(query, tries - 1)
    end
  end

  defp assert_end_shown(f, label) do
    assert f.text_end >= 0 and f.text_end <= f.width,
           "#{label}: the query's end is at x #{round(f.text_end)} of a " <>
             "#{f.width} px field: #{inspect(f)}"
  end

  defp type_query_at_1280 do
    ViewportResizer.resize(1280, 800)
    Process.sleep(800)
    AppReset.reset_view!()
    AppReset.focus_field!(:search_field)
    Keyboard.type(@query)

    assert AppReset.wait_for_todos(&(&1.search == @query)),
           "the search was not the query: #{inspect(AppReset.todos().search)}"

    Process.sleep(300)
    f = field()
    assert_end_shown(f, "typed at 1280")
    assert f.text_x < 0, "the query should be scrolled at 1280: #{inspect(f)}"
    f
  end

  spex "A resize keeps the search field's caret in view",
    description: "narrower: the query's end and its caret; wider: the whole query from its start",
    tags: [:search, :field, :caret, :layout] do
    scenario "the field holds the keyboard through 1680 → 960 → 1680" do
      given_ "a query typed into the search field at 1680, drawn whole", context do
        ViewportResizer.resize(1680, 1005)
        Process.sleep(800)
        AppReset.reset_view!()
        AppReset.focus_field!(:search_field)
        Keyboard.type(@short)

        assert AppReset.wait_for_todos(&(&1.search == @short)),
               "the search was not the query: #{inspect(AppReset.todos().search)}"

        Process.sleep(300)
        f = field(@short)
        assert_end_shown(f, "typed at 1680")
        assert f.text_x > 0, "the query should be drawn from its start: #{inspect(f)}"
        {:ok, Map.put(context, :before, f)}
      end

      when_ "the window narrows to 960", context do
        ViewportResizer.resize(960, 640)
        {:ok, Map.put(context, :narrow, field_after_resize(context.before.width, @short))}
      end

      then_ "the field shows the query's end with the caret at its right, before any key",
            context do
        f = field_with_caret(@short)
        assert f.width < context.before.width
        assert_end_shown(f, "at 960")

        assert f.caret_x >= 0 and f.caret_x <= f.width,
               "the caret is at x #{round(f.caret_x)} of a #{f.width} px field: #{inspect(f)}"

        assert AppReset.todos().search == @short
        {:ok, context}
      end

      when_ "the window widens to 1680 again", context do
        ViewportResizer.resize(1680, 1005)
        {:ok, Map.put(context, :wide, field_after_resize(context.narrow.width, @short))}
      end

      then_ "the whole query is drawn from its start", context do
        f = context.wide
        assert f.text_x == context.before.text_x, "drawn from x #{f.text_x}: #{inspect(f)}"
        assert_end_shown(f, "back at 1680")
        {:ok, context}
      end
    end

    scenario "the field let go of the keyboard (Esc) before the resize" do
      given_ "a long query typed at 1280, then Esc", context do
        before = type_query_at_1280()
        Keyboard.chord(:key_esc)

        assert AppReset.wait_for_view(&(&1.focus == :list)),
               "Esc did not leave the field: #{inspect(AppReset.view().focus)}"

        assert AppReset.todos().search == @query, "Esc should keep the query"
        {:ok, Map.put(context, :before, before)}
      end

      when_ "the window narrows to 960", context do
        ViewportResizer.resize(960, 640)
        {:ok, Map.put(context, :narrow, field_after_resize(context.before.width))}
      end

      then_ "the field shows the query's end, not a slice from its middle", context do
        assert_end_shown(context.narrow, "unfocused at 960")
        {:ok, context}
      end
    end
  end
end
