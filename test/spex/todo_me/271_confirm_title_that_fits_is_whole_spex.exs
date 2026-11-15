defmodule TodoMe.ConfirmTitleThatFitsIsWholeSpex do
  @moduledoc """
  The delete and complete confirms draw a title exactly as wide as their
  line whole, not cut to its own width.

  From QA B-384 (shift 20261018-030001; the confirms fixed shift
  20261018-050001): `FontMetrics.shorten/5` keeps room for its "…" even
  when the text fits, so a title within one "…" of the confirm's line
  lost its last letter. Spex 267 covers the row and the pane's heading.

  Black-box, as spex 267: a 300-character title shows how many glyphs the
  confirm has room for (the cut keeps all it can), then the TODO is renamed
  to exactly that many and the confirm opened again. In the monospace UI
  font every drawn run must then be the whole title or fewer glyphs than
  it. Each confirm gets its own prefix, so a parked confirm still holding
  the other's title can't be read as this one's.
  """
  use SexySpex

  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @title "Water the plants"
  @child "Probe the soil"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    on_exit(fn -> AppReset.reset!() end)
    :ok
  end

  defp probe(prefix, length), do: prefix <> String.duplicate("x", length - String.length(prefix))

  defp probe_runs(prefix),
    do: Enum.filter(ScenicMcp.Query.rendered_text_list(), &String.starts_with?(&1, prefix))

  # Glyph counts of every place drawing the probe cut, once `places` have.
  defp capacities(prefix, places) do
    Enum.find_value(1..30, fn _try ->
      runs = probe_runs(prefix)

      if length(runs) >= places and Enum.all?(runs, &String.ends_with?(&1, "…")),
        do: runs |> Enum.map(&String.length/1) |> Enum.uniq(),
        else: Process.sleep(100) && nil
    end) ||
      flunk("the probe was never drawn cut in #{places} places: #{inspect(probe_runs(prefix))}")
  end

  defp open_confirm(button, dialog) do
    Process.sleep(300)
    AppReset.click_element_at!(button)
    assert AppReset.wait_for_view(&(&1.dialog == dialog)), "#{button} did not ask"
  end

  defp close_confirm do
    Keyboard.chord(:key_esc)
    assert AppReset.wait_for_view(&(&1.dialog == nil)), "Esc did not cancel the confirm"
  end

  # With the confirm closed: renames the TODO to a probe `length` glyphs
  # long, opens the confirm again and checks every run, the confirm's too.
  defp assert_fits_whole(prefix, current, length, {button, dialog}) do
    title = probe(prefix, length)
    MemexSeeder.rename_as_another_client!(current, title)
    Process.sleep(300)
    open_confirm(button, dialog)

    # The confirm may first show the cut it parked with: wait for it to
    # draw this title (a narrower row or heading still cuts it shorter).
    cut_as_long = fn runs ->
      Enum.filter(runs, &(&1 != title and String.length(&1) >= length))
    end

    Enum.find(1..30, fn _try ->
      runs = probe_runs(prefix)

      (length(runs) >= 3 and cut_as_long.(runs) == [] and Enum.member?(runs, title)) ||
        (Process.sleep(100) && false)
    end)

    runs = probe_runs(prefix)

    assert cut_as_long.(runs) == [],
           "a #{length}-glyph title that fits was cut to as many glyphs: #{inspect(runs)}"

    assert Enum.member?(runs, title),
           "the #{length}-glyph title is drawn whole nowhere: #{inspect(runs)}"

    close_confirm()
    title
  end

  # Renames the TODO to 300 characters, measures the confirm's room, and
  # checks a title of exactly each room the confirm added.
  defp check_confirm(context, prefix, confirm = {button, dialog}) do
    long = probe(prefix, 300)
    MemexSeeder.rename_as_another_client!(context.current, long)
    Process.sleep(300)
    closed = capacities(prefix, 2)
    open_confirm(button, dialog)
    open = capacities(prefix, 3)
    close_confirm()

    rooms =
      case open -- closed do
        [] -> open
        added -> added
      end

    Enum.reduce(rooms, long, fn room, current ->
      assert_fits_whole(prefix, current, room, confirm)
    end)
  end

  spex "A confirm draws a title exactly as wide as its line whole",
    description: "Delete this TODO? and Complete this TODO? keep a fitting title's last letter",
    tags: [:confirm, :delete, :complete] do
    scenario "a TODO with an open subtask, renamed to each confirm's room" do
      given_ "\"#{@title}\" has an open subtask and is open in the pane", context do
        AppReset.reset!()
        assert AppReset.wait_for_text?(@title)
        MemexSeeder.add_subtask_as_another_client!(@title, @child)
        Process.sleep(300)
        AppReset.click_todo!(@title)
        uuid = AppReset.todo!(@title).uuid
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the pane did not open"
        assert AppReset.wait_for_on_screen?([:delete_todo]), "the pane has no Delete"
        {:ok, Map.put(context, :current, @title)}
      end

      then_ "Delete this TODO? draws a title of exactly its line's room whole", context do
        current = check_confirm(context, "Fit probe ", {:delete_todo, :confirm_delete})
        {:ok, Map.put(context, :current, current)}
      end

      then_ "Complete this TODO? draws a title of exactly its line's room whole", context do
        current = check_confirm(context, "Fit check ", {:complete_todo, :confirm_complete})
        {:ok, Map.put(context, :current, current)}
      end
    end
  end
end
