defmodule TodoMe.HeldKAndPageDownKeepUpAtScaleSpex do
  @moduledoc """
  A long list keeps up with the other held moves: holding `k` up from the
  foot, and holding Page Down from the top, then pressing a row at once,
  opens the row under the pointer.

  From C-09 pass 3 (shift 20261018-083001): spex 282 holds `j`, whose chase
  leaves the cursor at the list's foot. `k`'s chase scrolls the other way and
  leaves it at the top, and Page Down moves a screenful a repeat (B-395:
  the rows the list draws whole, 14 at 1680×1005), so each repeat is a
  whole new screenful of rows. B-394's fix (one push per mailbox pass)
  was only driven for `j`; these are the same lag by other routes.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, ViewportResizer}

  @prefix "Scale283 row"
  @rows 1000
  @repeats 30
  # The window the press points below assume. `ViewPort.info/1` keeps the
  # size the viewport started at after a reshape, so a size an earlier file
  # left behind can't be read back: set it (QA B-416).
  @width 1680
  @height 1005

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  # A failure stops before `assert_opened!/1` deletes the rows, and 1000 left
  # behind time out every later spex's reset (QA B-416).
  setup do
    on_exit(fn -> MemexSeeder.delete_prefixed_as_another_client!(@prefix) end)
    :ok
  end

  spex "The list keeps up with a held k and a held Page Down",
    description:
      "hold k, then Page Down, through 30 repeats with the details pane open on 1009 TODOs, then press a row",
    tags: [:list, :keyboard, :scale] do
    scenario "held k from the foot: the press opens the row under the pointer" do
      given_ "1009 TODOs under All, the last row open in the details pane", context do
        seed!()
        open_first_row!()
        visible = TodoStore.sync().visible
        last = List.last(visible)
        Keyboard.chord(:key_end)

        assert wait_until(fn -> ViewStore.sync().selected_uuid == last.uuid end),
               "End with the pane open didn't open the last TODO"

        Process.sleep(1_500)
        {:ok, Map.put(context, :visible, visible)}
      end

      when_ "k is held through #{@repeats} repeats, then the row below the cursor is pressed",
            context do
        count = length(context.visible)
        landing = Enum.at(context.visible, count - 1 - (@repeats + 1))
        below = Enum.at(context.visible, count - 1 - @repeats)
        Keyboard.hold("k", @repeats)
        assert_cursor_on!(context.visible, landing, "holding k")
        drawn = time_until_drawn(below, {400, 200})

        Process.sleep(150)
        started = System.monotonic_time(:millisecond)
        # k's chase leaves the cursor's row at the list's top (y 112-168, as
        # the first row at rest): the row below it is drawn at y 172-228.
        Probes.send_mouse_click(400, 200)
        {:ok, Map.merge(context, %{started: started, target: below, drawn: {"k", drawn}})}
      end

      then_ "the press opened that row within 500 ms", context do
        assert_opened!(context)
        {:ok, context}
      end
    end

    scenario "held Page Down from the top: the press opens the row under the pointer" do
      given_ "1009 TODOs under All, the first row open in the details pane", context do
        seed!()
        open_first_row!()
        {:ok, Map.put(context, :visible, TodoStore.sync().visible)}
      end

      when_ "Page Down is held through #{@repeats} repeats, then the row above the cursor is pressed",
            context do
        landing = Enum.at(context.visible, (@repeats + 1) * page_rows())
        above = Enum.at(context.visible, (@repeats + 1) * page_rows() - 1)
        Keyboard.hold(:key_pagedown, @repeats)
        assert_cursor_on!(context.visible, landing, "holding Page Down")
        drawn = time_until_drawn(above, {400, 885})

        Process.sleep(150)
        started = System.monotonic_time(:millisecond)
        # The downward chase leaves the cursor's row at the list's foot (y
        # 919-975): the row above it is drawn at y 859-915, as in spex 282.
        Probes.send_mouse_click(400, 885)
        {:ok, Map.merge(context, %{started: started, target: above, drawn: {"Page Down", drawn}})}
      end

      then_ "the press opened that row within 500 ms", context do
        assert_opened!(context)
        {:ok, context}
      end
    end
  end

  defp seed! do
    ViewportResizer.resize(@width, @height)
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
  end

  defp open_first_row! do
    first = Enum.at(TodoStore.sync().visible, 0)
    Probes.send_mouse_click(400, 140)

    assert wait_until(fn -> ViewStore.sync().selected_uuid == first.uuid end),
           "a press on the first row didn't open it"

    Process.sleep(1_500)
  end

  defp assert_opened!(context) do
    target = context.target
    report_drawn(context.drawn)

    opened =
      Enum.find_value(1..600, fn _try ->
        case ViewStore.sync().selected_uuid do
          uuid when uuid == target.uuid ->
            {:ok, System.monotonic_time(:millisecond) - context.started}

          _other ->
            Process.sleep(10) && nil
        end
      end)

    selected = ViewStore.sync().selected_uuid
    title = Enum.find_value(TodoStore.sync().all, &(&1.uuid == selected && &1.title))
    MemexSeeder.delete_prefixed_as_another_client!(@prefix)

    assert match?({:ok, _ms}, opened),
           "the press meant for #{inspect(target.title)} opened #{inspect(title)} " <>
             "instead: it was hit-tested against a list still repainting the held key's moves"

    {:ok, ms} = opened

    assert ms <= 500,
           "the press opened its row #{ms} ms after it: the list was still " <>
             "repainting the held key's moves"
  end

  # For the record (T-79, INBOX U-122 item 4): how long after the store's
  # cursor arrived the list had drawn `row` under `point`, by the viewport's
  # own hit test, which is what routes the press. Polled beside the spex,
  # so the press keeps its own timing; it measures, it doesn't assert.
  # Spex 282 has the same pair.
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

  defp report_drawn({held, task}) do
    [load | _] = "/proc/loadavg" |> File.read!() |> String.split()

    IO.puts(
      "283 (held #{held}): the list drew the row under the pointer " <>
        "#{inspect(Task.await(task, 6_000))} ms after the store's cursor arrived " <>
        "(1-min load #{load})"
    )
  end

  # Waits up to 10 s for the held key's last move to reach the store, and
  # names the row it reached if it never does.
  defp assert_cursor_on!(visible, landing, held) do
    deadline = System.monotonic_time(:millisecond) + 10_000

    reached =
      Stream.repeatedly(fn -> TodoStore.sync().cursor end)
      |> Enum.find(fn cursor ->
        cursor == landing.uuid or System.monotonic_time(:millisecond) > deadline or
          (Process.sleep(20) && false)
      end)

    if reached != landing.uuid do
      at = Enum.find_index(visible, &(&1.uuid == reached))
      wanted = Enum.find_index(visible, &(&1.uuid == landing.uuid))
      title = Enum.find_value(visible, &(&1.uuid == reached && &1.title))

      flunk(
        "#{held} didn't take the cursor to row #{wanted} (#{inspect(landing.title)}) " <>
          "in 10 s: it is on row #{inspect(at)} (#{inspect(title)})"
      )
    end
  end

  # The rows the list draws whole: its height (the window less the title,
  # tools and status bars) over a 56 px row and its 4 px gap (B-395).
  defp page_rows, do: div(@height - 56 - 52 - 26 + 4, 60)

  defp wait_until(fun) do
    Enum.find_value(1..300, fn _try -> fun.() or (Process.sleep(10) && nil) end)
  end
end
