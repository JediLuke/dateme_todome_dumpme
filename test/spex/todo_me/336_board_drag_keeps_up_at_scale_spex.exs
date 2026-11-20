defmodule TodoMe.BoardDragKeepsUpAtScaleSpex do
  @moduledoc """
  On a board of 300 cards a dragged card keeps up with the pointer: once the
  button comes up, the card is in the column it was dropped on within a few
  seconds, however many moves the pointer sent on the way.

  From QA F-011 (T-76): every pointer move of a live drag redrew the whole
  board, every card in every column, and the moves were drawn one by one in
  the order they came. At 309 cards a 60-move drag left the ghost a third of
  the way across at the release, and the card landed 2 to 5 s later. The
  list's row drag at the same size never trailed.

  Timed from the release to the card's new status, not by frames, so a busy
  machine does not turn it red (U-115's lesson): before the fix the release
  waited behind every queued move's redraw (about 75 ms each at 309 cards,
  so 150 moves is over ten seconds), after it the moves the board could not
  draw are dropped and the release is drawn at once.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder, ViewportResizer}

  @prefix "Drag336 row"
  @rows 300
  @moves 150
  @settle_ms 3_000
  @width 1680
  @height 1005

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  # A failure stops before the end; 300 rows left behind slow every later
  # spex's reset (QA B-416).
  setup do
    on_exit(fn -> MemexSeeder.delete_prefixed_as_another_client!(@prefix) end)
    :ok
  end

  defp untriaged do
    {_key, _title, items} =
      Enum.find(AppReset.todos().board, fn {k, _t, _i} -> k == :untriaged end)

    items
  end

  # The middle of the In progress column (the second of five, the pane
  # closed), well below its cards.
  defp in_progress_point do
    {@width / 5 * 1.5, 56 + 52 + 400}
  end

  defp drawn(title) do
    ScenicMcp.Query.text_with_positions() |> Enum.count(&(&1.text == title))
  end

  defp elapsed_until(fun, deadline_ms, started) do
    cond do
      fun.() -> System.monotonic_time(:millisecond) - started
      System.monotonic_time(:millisecond) - started > deadline_ms -> nil
      true -> Process.sleep(25) && elapsed_until(fun, deadline_ms, started)
    end
  end

  spex "A card dragged across a 300-card board lands at the release",
    description: "150 pointer moves faster than the board draws, then a release over In progress",
    tags: [:kanban, :mouse, :scale] do
    scenario "the card is in its column within seconds of the release" do
      given_ "309 TODOs on the board, 300 of them untriaged", context do
        ViewportResizer.resize(@width, @height)
        AppReset.reset!()
        AppReset.reset_view!()
        MemexSeeder.write_many_as_another_client!(@rows, @prefix)
        TodoStore.set_sort(:default)

        assert AppReset.wait_for_todos(
                 &(&1.filter == :all and length(&1.visible) == 9 + @rows),
                 10_000
               ),
               "the store never listed all #{9 + @rows} TODOs"

        ViewStore.show_kanban()
        assert AppReset.wait_for_view(&(&1.mode == :kanban))
        assert length(untriaged()) >= @rows
        Process.sleep(1_500)
        {:ok, Map.put(context, :held, hd(untriaged()))}
      end

      when_ "its first untriaged card is pressed, moved #{@moves} times and released over In progress",
            context do
        {from_x, from_y} = AppReset.element_point!({:todo_card, context.held.uuid})
        {to_x, to_y} = in_progress_point()
        Probes.send_mouse_move(from_x, from_y)
        Process.sleep(80)
        Probes.mouse_down(from_x, from_y)
        Process.sleep(80)

        # Faster than a real mouse (125 a second): far faster than a board of
        # 300 cards can be redrawn, which is the point.
        Enum.each(1..@moves, fn i ->
          Probes.send_mouse_move(
            from_x + (to_x - from_x) * i / @moves,
            from_y + (to_y - from_y) * i / @moves
          )

          Process.sleep(2)
        end)

        Probes.mouse_up(to_x, to_y)
        {:ok, Map.put(context, :released_at, System.monotonic_time(:millisecond))}
      end

      then_ "within #{@settle_ms} ms it is In progress and the ghost has gone", context do
        uuid = context.held.uuid
        title = context.held.title

        landed =
          elapsed_until(
            fn ->
              AppReset.todos().all |> Enum.find(&(&1.uuid == uuid)) |> Map.get(:status) ==
                "in_progress"
            end,
            @settle_ms,
            context.released_at
          )

        assert landed,
               "#{inspect(title)} was not In progress #{@settle_ms} ms after the release: " <>
                 "the board was still drawing the drag's moves"

        IO.puts("\n  spex 336: #{inspect(title)} landed #{landed} ms after the release")

        assert elapsed_until(fn -> drawn(title) == 1 end, @settle_ms, context.released_at),
               "#{inspect(title)} was still drawn twice (its card and a ghost) after the release"

        {:ok, context}
      end
    end
  end
end
