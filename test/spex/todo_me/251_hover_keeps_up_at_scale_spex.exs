defmodule TodoMe.HoverKeepsUpAtScaleSpex do
  @moduledoc """
  A long list keeps up with the pointer: a press right after a sweep over
  the rows opens its row at once.

  From QA B-368 (shift 20261017-213001, C-09 pass 3): at 1009 TODOs every
  hover change rebuilt every row (175-450 ms), so a pointer swept over ten
  rows left a press waiting 1.5 s to open its row, against 107 ms with the
  pointer at rest. The press still opened the right row: it was lag.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @prefix "Scale251 row"
  @rows 1000

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  spex "The list keeps up with a pointer sweep",
    description: "sweep the pointer over ten rows of a 1009-TODO list, then press one",
    tags: [:list, :hover, :scale] do
    scenario "the pressed row opens within half a second" do
      given_ "1009 TODOs under All, nothing open, the pointer off the list", context do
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

        Probes.send_mouse_move(1200, 40)
        Process.sleep(1_500)
        {:ok, context}
      end

      when_ "the pointer sweeps down ten rows and presses the last", context do
        for y <- Enum.to_list(140..770//63) do
          Probes.send_mouse_move(700, y)
          Process.sleep(30)
        end

        started = System.monotonic_time(:millisecond)
        Probes.send_mouse_click(700, 714)
        {:ok, Map.put(context, :started, started)}
      end

      then_ "the pane opens that row within 500 ms (QA B-368)", context do
        opened =
          Enum.find_value(1..300, fn _try ->
            case ViewStore.sync().selected_uuid do
              nil -> Process.sleep(10) && nil
              uuid -> {uuid, System.monotonic_time(:millisecond) - context.started}
            end
          end)

        assert {uuid, ms} = opened, "the press after the sweep opened nothing within 3 s"
        title = Enum.find_value(TodoStore.sync().all, &(&1.uuid == uuid && &1.title))
        # Rows are 60 px apart from y 52 (no title bar since T-95 part 2):
        # y 714 is the twelfth.
        on_row = Enum.at(TodoStore.sync().visible, 11).title

        MemexSeeder.delete_prefixed_as_another_client!(@prefix)

        assert title == on_row,
               "the press opened #{inspect(title)}, not the row under it (#{inspect(on_row)})"

        assert ms <= 500,
               "the press opened its row #{ms} ms after it: the list was still " <>
                 "repainting the sweep's hover changes, one whole-list rebuild each"

        {:ok, context}
      end
    end
  end
end
