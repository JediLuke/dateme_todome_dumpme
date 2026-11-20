defmodule TodoMe.HeldJKeepsUpAtScaleSpex do
  @moduledoc """
  A long list keeps up with a held key: a press right after holding `j`
  through thirty auto-repeats lands on the row under the pointer, at once.

  From C-09 pass 3 (shift 20261018-080001): spex 281 drives ten typed
  `j`s, a person's pace. A held key repeats every 30-40 ms, faster than
  that, and the pane handles its messages one at a time: a press made
  after the release waits behind every repaint the repeats queued, and is
  hit-tested against whatever the screen showed when it arrived. Timing
  the press, and checking which row it opened, is measuring the lag.

  QA B-394: each held repeat queued up to three whole-graph pushes (the
  cursor's re-fill, the chase's scroll, the open TODO's outline), and the
  pane fell 14-22 rows behind, so the press opened a row far above the one
  drawn under the pointer once the list caught up.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @prefix "Scale282 row"
  @rows 1000
  @repeats 30

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  # A failure stops before the `then_` deletes the rows, and 1000 left behind
  # drown the next spex's reset (INBOX U-115, as 283 for QA B-416).
  setup do
    on_exit(fn -> MemexSeeder.delete_prefixed_as_another_client!(@prefix) end)
    :ok
  end

  spex "The list keeps up with a held key",
    description:
      "hold j through 30 repeats with the details pane open on 1009 TODOs, then press a row",
    tags: [:list, :keyboard, :scale] do
    scenario "the press opens the row under the pointer within half a second" do
      given_ "1009 TODOs under All, the first row open in the details pane", context do
        AppReset.reset!()
        AppReset.reset_view!()
        MemexSeeder.write_many_as_another_client!(@rows, @prefix)
        TodoStore.set_sort(:default)
        TodoStore.set_cursor(nil)

        assert AppReset.wait_for_todos(
                 fn snap -> snap.filter == :all and length(snap.visible) == 9 + @rows end,
                 10_000
               ),
               "the store never listed all #{9 + @rows} TODOs"

        Process.sleep(1_000)
        first = Enum.at(TodoStore.sync().visible, 0)
        Probes.send_mouse_click(400, 140)

        assert Enum.find_value(1..300, fn _try ->
                 ViewStore.sync().selected_uuid == first.uuid or (Process.sleep(10) && nil)
               end),
               "a press on the first row didn't open it"

        Process.sleep(1_500)
        {:ok, context}
      end

      when_ "j is held through #{@repeats} repeats, then the row above the cursor is pressed",
            context do
        visible = TodoStore.sync().visible
        landing = Enum.at(visible, @repeats + 1)
        above = Enum.at(visible, @repeats)
        Keyboard.hold("j", @repeats)

        assert Enum.find_value(1..300, fn _try ->
                 TodoStore.sync().cursor == landing.uuid or (Process.sleep(10) && nil)
               end),
               "holding j didn't take the cursor to #{inspect(landing.title)}"

        drawn = time_until_drawn(above, {400, 885})

        # A person lets go of the key, then presses: 150 ms is quicker than
        # anyone does that. Before B-394 the list was 14-22 rows behind here
        # and took seconds to catch up; after it, under 80 ms.
        Process.sleep(150)
        started = System.monotonic_time(:millisecond)
        # The chase leaves the cursor's row at the list's foot (y 919-975 in
        # the 108-979 list): the row above it is drawn at y 859-915.
        Probes.send_mouse_click(400, 885)
        {:ok, Map.merge(context, %{started: started, above: above, drawn: drawn})}
      end

      then_ "the press opened that row within 500 ms", context do
        opened =
          Enum.find_value(1..600, fn _try ->
            case ViewStore.sync().selected_uuid do
              uuid when uuid == context.above.uuid ->
                {:ok, System.monotonic_time(:millisecond) - context.started}

              _other ->
                Process.sleep(10) && nil
            end
          end)

        report_drawn(context.drawn)
        selected = ViewStore.sync().selected_uuid
        title = Enum.find_value(TodoStore.sync().all, &(&1.uuid == selected && &1.title))
        MemexSeeder.delete_prefixed_as_another_client!(@prefix)

        assert match?({:ok, _ms}, opened),
               "the press meant for #{inspect(context.above.title)} opened " <>
                 "#{inspect(title)} instead: it was hit-tested against a list still " <>
                 "repainting the held key's moves"

        {:ok, ms} = opened

        assert ms <= 500,
               "the press opened its row #{ms} ms after it: the list was still " <>
                 "repainting the held key's moves"

        {:ok, context}
      end
    end
  end

  # For the record (T-79, INBOX U-122 item 4): how long after the store's
  # cursor arrived the list had drawn `row` under `point`, by the viewport's
  # own hit test, which is what routes the press. Polled beside the spex,
  # so the press keeps its own timing; it measures, it doesn't assert.
  # Spex 283 has the same pair.
  defp time_until_drawn(row, point) do
    started = System.monotonic_time(:millisecond)
    uuid = row.uuid

    Task.async(fn ->
      {:ok, viewport} = Scenic.ViewPort.info(:main_viewport)

      Enum.find_value(1..2_500, :not_within_5_s, fn _try ->
        case Scenic.ViewPort.find_point(viewport, point) do
          {:ok, _pid, {_kind, ^uuid}} -> System.monotonic_time(:millisecond) - started
          _other -> Process.sleep(2) && nil
        end
      end)
    end)
  end

  defp report_drawn(task) do
    [load | _] = "/proc/loadavg" |> File.read!() |> String.split()

    IO.puts(
      "282: the list drew the row under the pointer #{inspect(Task.await(task, 6_000))} ms " <>
        "after the store's cursor arrived (1-min load #{load})"
    )
  end
end
