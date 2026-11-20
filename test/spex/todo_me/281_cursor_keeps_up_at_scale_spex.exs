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
        first = Enum.at(TodoStore.sync().visible, 0)
        Probes.send_mouse_click(400, 140)

        assert Enum.find_value(1..300, fn _try ->
                 ViewStore.sync().selected_uuid == first.uuid or (Process.sleep(10) && nil)
               end),
               "a press on the first row didn't open it"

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
        reached =
          Enum.find_value(1..200, fn _try ->
            TodoStore.sync().cursor == eleventh.uuid or (Process.sleep(10) && nil)
          end)

        # Say where the cursor stopped, so a red tells no key arriving from
        # nine arriving from a cursor that started elsewhere (INBOX U-115).
        unless reached do
          snap = TodoStore.sync()
          at = Enum.find_index(snap.visible, &(&1.uuid == snap.cursor))
          selected = ViewStore.sync().selected_uuid
          selected_at = Enum.find_index(snap.visible, &(&1.uuid == selected))
          title_of = fn uuid -> Enum.find_value(snap.all, &(&1.uuid == uuid && &1.title)) end

          flunk(
            "ten j presses didn't take the cursor to #{inspect(eleventh.title)} " <>
              "(place 10 in visible): after 2 s it was at place #{inspect(at)}, " <>
              "#{inspect(title_of.(snap.cursor))}; the open TODO is at place " <>
              "#{inspect(selected_at)}, #{inspect(title_of.(selected))} " <>
              "(the first row, #{inspect(context.first.title)}, opened before the keys)"
          )
        end

        started = System.monotonic_time(:millisecond)
        # Rows are 60 px apart from y 108: y 770 is the twelfth.
        Probes.send_mouse_click(400, 770)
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
end
