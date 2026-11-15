defmodule TodoMe.TitleThatFitsIsWholeSpex do
  @moduledoc """
  A title exactly as wide as its room is drawn whole, in the list row and
  in the details pane's heading.

  From QA B-384 (shift 20261018-030001): at 1000 px a 90-character title
  drew as 89 letters and "…", 90 glyphs, which in the monospace UI font is
  exactly the whole title's width. `FontMetrics.shorten/5` keeps room for
  its "…" even when the text fits, so a title within one "…" of its room
  lost its last letter.

  Black-box: a 300-character title shows how many glyphs each place has
  room for (the cut keeps all it can), then the TODO is renamed to exactly
  that many. In a monospace font every drawn run of it must then be the
  whole title or fewer glyphs than it: a cut as long as the title means
  the title fit.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, MemexSeeder, ViewportResizer}

  @title "Water the plants"
  @prefix "Fit probe "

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

  defp probe(length), do: @prefix <> String.duplicate("x", length - String.length(@prefix))

  defp probe_runs,
    do: Enum.filter(ScenicMcp.Query.rendered_text_list(), &String.starts_with?(&1, @prefix))

  # Glyph counts of every place drawing the probe, once each has drawn.
  defp capacities(title, places) do
    Enum.find_value(1..30, fn _try ->
      runs = probe_runs()
      counts = runs |> Enum.map(&String.length/1) |> Enum.uniq()

      if length(runs) >= places and Enum.all?(runs, &String.ends_with?(&1, "…")),
        do: counts,
        else: Process.sleep(100) && nil
    end) || flunk("#{inspect(title)} was never drawn cut: #{inspect(probe_runs())}")
  end

  # Renames the TODO to a probe `length` glyphs long, then checks every run.
  # Every probe is "Fit probe xxx…", so a stale cut reads like a fresh one:
  # wait for the whole title to show, then judge what is drawn.
  defp assert_fits_whole(current, length, places) do
    title = probe(length)
    MemexSeeder.rename_as_another_client!(current, title)
    Process.sleep(500)

    Enum.find(1..30, fn _try ->
      runs = probe_runs()

      (length(runs) >= places and Enum.all?(runs, &(&1 == title))) ||
        (Process.sleep(100) && false)
    end)

    runs = probe_runs()
    cut_as_long = Enum.filter(runs, &(&1 != title and String.length(&1) >= length))

    assert cut_as_long == [],
           "a #{length}-glyph title that fits was cut to as many glyphs: #{inspect(runs)}"

    assert Enum.any?(runs, &(&1 == title)),
           "the #{length}-glyph title is drawn whole nowhere: #{inspect(runs)}"

    title
  end

  spex "A title exactly as wide as its room keeps its last letter",
    description: "a title that fits is drawn whole, not cut to its own width",
    tags: [:list, :details, :resize] do
    scenario "a title renamed to exactly its room, in its row and in the pane" do
      given_ "\"#{@title}\" renamed to 300 characters in a 1000×1000 window", context do
        AppReset.reset!()
        ViewportResizer.resize(1000, 1000)
        Process.sleep(800)
        assert AppReset.wait_for_text?(@title)
        long = probe(300)
        MemexSeeder.rename_as_another_client!(@title, long)
        [room] = capacities(long, 1)
        {:ok, Map.merge(context, %{long: long, room: room})}
      end

      then_ "a title of exactly that many glyphs is drawn whole in its row", context do
        title = assert_fits_whole(context.long, context.room, 1)
        {:ok, Map.put(context, :current, title)}
      end

      when_ "it is renamed back to 300 characters and opened in the pane", context do
        MemexSeeder.rename_as_another_client!(context.current, context.long)
        Process.sleep(300)
        AppReset.click_todo!(context.long)
        uuid = AppReset.todo!(context.long).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
        rooms = capacities(context.long, 2)
        {:ok, Map.merge(context, %{rooms: rooms, current: context.long})}
      end

      then_ "a title as long as the heading's room, or the row's, is drawn whole there",
            context do
        current =
          Enum.reduce(context.rooms, context.current, fn room, current ->
            assert_fits_whole(current, room, 2)
          end)

        {:ok, Map.put(context, :current, current)}
      end
    end
  end
end
