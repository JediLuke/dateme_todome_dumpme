defmodule TodoMe.SubtaskAndParentTitlesThatFitSpex do
  @moduledoc """
  In the details pane, a subtask's title in the Subtasks list and a
  parent's title on the "↳ parent" line are drawn whole when they are
  exactly as wide as their room.

  From QA B-384 (shift 20261018-040001, the core callers shift
  20261018-033001 left): both still called `FontMetrics.shorten/5`
  directly, which keeps room for its "…" even when the text fits, so a
  title within one "…" of its room lost its last letter.

  Black-box, as spex 267: a 300-character title shows how many glyphs each
  place has room for (the cut keeps all it can); the TODO is renamed to
  exactly that many, and every drawn run must then be the whole title or
  fewer glyphs than it.
  """
  use SexySpex

  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @parent "Water the plants"
  @child "Probe child 269"
  @prefix "Fit probe "

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    AppReset.reset!()
    on_exit(fn -> AppReset.reset!() end)
    :ok
  end

  defp probe(length), do: @prefix <> String.duplicate("x", length - String.length(@prefix))

  # The parent line draws "↳ <title>": judge the title alone.
  defp probe_runs do
    ScenicMcp.Query.rendered_text_list()
    |> Enum.map(&String.replace_prefix(&1, "↳ ", ""))
    |> Enum.filter(&String.starts_with?(&1, @prefix))
  end

  # Glyph counts of every place drawing the probe, once each has drawn it cut.
  defp capacities(title, places) do
    Enum.find_value(1..30, fn _try ->
      runs = probe_runs()

      if length(runs) >= places and Enum.all?(runs, &String.ends_with?(&1, "…")),
        do: runs |> Enum.map(&String.length/1) |> Enum.uniq(),
        else: Process.sleep(100) && nil
    end) || flunk("#{inspect(title)} was never drawn cut: #{inspect(probe_runs())}")
  end

  # Renames the TODO to a probe `length` glyphs long, then checks every run.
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

  defp open!(uuid) do
    ViewStore.open_details(uuid)
    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid))
    Process.sleep(800)
  end

  spex "A subtask or parent title exactly as wide as its room keeps its last letter",
    description: "the pane's Subtasks rows and ↳ parent line draw a title that fits whole",
    tags: [:details, :subtasks] do
    scenario "a subtask renamed to exactly its row's room, in its parent's pane" do
      given_ "\"#{@parent}\" open, with a 300-character subtask", context do
        AppReset.reset!()
        long = probe(300)
        MemexSeeder.add_subtask_as_another_client!(@parent, long)
        open!(AppReset.todo!(@parent).uuid)
        rooms = capacities(long, 1)
        {:ok, Map.merge(context, %{long: long, rooms: rooms})}
      end

      then_ "a subtask title as long as each place's room is drawn whole there", context do
        Enum.reduce(context.rooms, context.long, fn room, current ->
          assert_fits_whole(current, room, 1)
        end)

        {:ok, context}
      end
    end

    scenario "a parent renamed to exactly its ↳ line's room, in its subtask's pane" do
      given_ "a subtask of a 300-character parent, open", context do
        AppReset.reset!()
        uuid = MemexSeeder.add_subtask_as_another_client!(@parent, @child)
        long = probe(300)
        MemexSeeder.rename_as_another_client!(@parent, long)
        open!(uuid)
        rooms = capacities(long, 1)
        {:ok, Map.merge(context, %{long: long, rooms: rooms})}
      end

      then_ "a parent title as long as each place's room is drawn whole there", context do
        Enum.reduce(context.rooms, context.long, fn room, current ->
          assert_fits_whole(current, room, 1)
        end)

        AppReset.reset!()
        {:ok, context}
      end
    end
  end
end
