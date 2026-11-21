defmodule TodoMe.CursorKeepsUpAtScaleSpex do
  @moduledoc """
  A long list keeps up with the keyboard: a press right after ten `j`s
  opens its row at once.

  From QA B-392 (shift 20261018-070001, C-09 pass 3): at 1009 TODOs every
  cursor move rebuilt every row (170-230 ms), and with the details pane
  open the selection's view snapshot rebuilt them all again (310-370 ms a
  move). Ten fast `k`s left the drawn highlight seconds behind the store
  and the pane. The pane handles its messages one at a time, so a press
  made after the keys waits behind every one of those rebuilds: timing it
  is timing the lag.

  With the pane open a `j` that outruns the root's snapshot is absorbed:
  the landing is worked out from the snapshot, so two keys that see the
  same one land on the same row (`Commands.follow/2`, QA Q-033). That is
  the product's promise, not a lost key, so the ten `j`s are a
  precondition here, not the thing timed: if the cursor settles short of
  the eleventh row, `j` is pressed again, one at a time, until it is
  there, and the spex says how many were absorbed. What it times is the
  press after the last `j` (T-79, INBOX U-121).
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @prefix "Scale281 row"
  @rows 1000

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

  spex "The list keeps up with the keyboard",
    description: "press j ten times with the details pane open on a 1009-TODO list, then a row",
    tags: [:list, :keyboard, :scale] do
    scenario "the pressed row opens within half a second" do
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
        # A precondition, not what is timed: the press waits for the first
        # row to be drawn under it (T-79; a busy machine drew 1,009 rows late).
        first = Enum.at(TodoStore.sync().visible, 0)
        AppReset.open_row_at!(first, {400, 140}, "281 (the first row)")

        # Let the open TODO's renders settle before the timed part.
        Process.sleep(1_500)
        {:ok, Map.put(context, :first, first)}
      end

      when_ "j is pressed ten times, then the twelfth row", context do
        visible = TodoStore.sync().visible
        eleventh = Enum.at(visible, 10)
        twelfth = Enum.at(visible, 11)
        Keyboard.type("jjjjjjjjjj")

        # The store has every key long before the screen does (B-392).
        at_eleventh? = fn -> TodoStore.sync().cursor == eleventh.uuid end

        {absorbed, extra} =
          if wait_until(at_eleventh?, 2_000), do: {0, 0}, else: catch_up(eleventh, context)

        if absorbed > 0,
          do:
            IO.puts(
              "281: #{absorbed} of the ten j presses absorbed by a stale snapshot " <>
                "(Q-033); #{extra} more pressed alone to reach the row"
            )

        # Rows are 60 px apart from y 52 (no title bar since T-95 part 2):
        # y 714 is the twelfth. Ten j's
        # don't scroll the list, so the row is drawn there from the start: a
        # wait on the hit test, as 282's, measures nothing here (T-79).
        started = System.monotonic_time(:millisecond)
        Probes.send_mouse_click(400, 714)
        {:ok, Map.merge(context, %{started: started, twelfth: twelfth})}
      end

      then_ "the press opened the twelfth row within 500 ms (QA B-392)", context do
        opened =
          Enum.find_value(1..600, fn _try ->
            if ViewStore.sync().selected_uuid == context.twelfth.uuid,
              do: System.monotonic_time(:millisecond) - context.started,
              else: Process.sleep(10) && nil
          end)

        MemexSeeder.delete_prefixed_as_another_client!(@prefix)

        assert is_integer(opened),
               "the press on #{inspect(context.twelfth.title)} opened nothing within 6 s"

        assert opened <= 500,
               "the press opened its row #{opened} ms after it: the list was still " <>
                 "repainting the ten cursor moves, one whole-list rebuild each (and a " <>
                 "second for each move of the open TODO)"

        {:ok, context}
      end
    end
  end

  # Polls `fun` every 10 ms for up to `ms`.
  defp wait_until(fun, ms) do
    Enum.find_value(1..div(ms, 10), fn _try -> fun.() or (Process.sleep(10) && nil) end) ||
      false
  end

  # Where the cursor and the open TODO are, by place in visible.
  defp places do
    snap = TodoStore.sync()
    selected = ViewStore.sync().selected_uuid
    place = fn uuid -> Enum.find_index(snap.visible, &(&1.uuid == uuid)) end
    {snap, place.(snap.cursor), place.(selected)}
  end

  # The cursor stopped short of the eleventh row after ten `j`s, and every
  # key the store was going to see has had 2 s. Press `j` alone until the
  # cursor is there, up to ten more: each may move it one row or, if it too
  # outran the root's snapshot, none. A lone press that moves it two rows or
  # more (past the row or not), backwards, or leaves the open TODO behind is
  # a key doubled or the pane parted from the cursor, which the product
  # doesn't allow (Q-033): red. The cursor may also have reached the row in
  # the moment between the 2 s running out and this reading it: then there
  # is nothing to catch up.
  defp catch_up(eleventh, context) do
    case places() do
      {_snap, 10, 10} -> {0, 0}
      {snap, at, selected_at} -> catch_up(eleventh, context, snap, at, selected_at)
    end
  end

  defp catch_up(eleventh, context, snap, at, selected_at) do
    title_of = fn place -> place && Enum.at(snap.visible, place).title end

    describe =
      "after ten j presses and 2 s the cursor is at place #{inspect(at)}, " <>
        "#{inspect(title_of.(at))}; the open TODO is at place #{inspect(selected_at)}, " <>
        "#{inspect(title_of.(selected_at))} (the first row, #{inspect(context.first.title)}, " <>
        "opened before the keys; the target #{inspect(eleventh.title)} is place 10)"

    unless is_integer(at) and at in 1..9 and selected_at == at,
      do: flunk("ten j presses didn't settle short of their row: " <> describe)

    Enum.reduce_while(1..10, at, fn extra, at ->
      Keyboard.type("j")
      # Its set_cursor and open_details go to two stores: wait for both.
      wait_until(
        fn ->
          {_snap, now, sel} = places()
          now != at and sel == now
        end,
        2_000
      )

      {_snap, now, selected_now} = places()
      one_row_or_none? = is_integer(now) and (now - at) in 0..1 and selected_now == now

      cond do
        one_row_or_none? and now == 10 ->
          {:halt, {:reached, extra}}

        one_row_or_none? ->
          {:cont, now}

        true ->
          flunk(
            "j pressed alone (#{extra} after the ten) moved the cursor from place " <>
              "#{at} to #{inspect(now)}, the open TODO to #{inspect(selected_now)}; " <>
              "before them, " <> describe
          )
      end
    end)
    |> case do
      {:reached, extra} -> {10 - at, extra}
      _ -> flunk("ten more j presses alone didn't reach place 10; " <> describe)
    end
  end
end
