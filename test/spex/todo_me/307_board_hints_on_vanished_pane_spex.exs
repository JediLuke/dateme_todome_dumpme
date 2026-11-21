defmodule TodoMe.BoardHintsOnVanishedPaneSpex do
  @moduledoc """
  On the board, the status bar's hints over a pane whose TODO another client
  deleted offer only the keys that still act there.

  From QA B-424 (shift 20261018-201001), the board's twin of B-423: over
  "This TODO is no longer here" the board still offered "<> status",
  "space done" and "enter open", which B-422 made act on nothing. Space
  and `>` there are driven too: they must write nothing, to the deleted
  record or to any card, and `l` still lands on a card and opens it.

  The card is opened with a real press and the keys are real key events;
  the delete is another memex client's.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder}

  @gone "Old idea"
  @plain ~r/^j\/k move\s+h\/l column\s+<> status\s+space done\s+enter open$/
  @vanished ~r/^j\/k move\s+h\/l column\s+n new\s+\/ search$/

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  # As spex 292: the board sits under the band (52; no title bar since T-95 part 2),
  # and has the whole width while no pane is open.
  defp card_point!(title, column) do
    {:ok, %Scenic.ViewPort{size: {width, _height}}} = Scenic.ViewPort.info(:main_viewport)
    {column * (width / 5) + width / 5 / 2, 52 + card_top!(AppReset.todo!(title).uuid) + 32}
  end

  defp card_top!(uuid) do
    {:ok, %{elements: elements}} = ScenicMcp.Tools.find_clickable_elements(%{})

    element =
      Enum.find(elements, fn e ->
        id = Map.get(e, "raw_id") || Map.get(e, :raw_id)
        id == {:todo_card, uuid} or id == inspect({:todo_card, uuid})
      end) || raise "no card with uuid #{uuid} in the semantic table"

    bounds = Map.get(element, "bounds") || Map.get(element, :bounds)
    Map.get(bounds, "top") || Map.get(bounds, :top)
  end

  defp statuses(todos), do: Map.new(todos.all, &{&1.uuid, &1.status})

  defp hints_drawn,
    do: Enum.filter(ScenicMcp.Query.rendered_text_list(), &(&1 =~ ~r/j\/k/))

  spex "The board's hints over a pane whose TODO another client deleted",
    description: "drop <> status, space done and enter open, which act on nothing there",
    tags: [:status_bar, :kanban, :memex, :hints] do
    scenario "the open card is deleted elsewhere" do
      given_ "the board, with \"#{@gone}\" opened by a press on its card", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewStore.show_kanban()
        assert AppReset.wait_for_view(&(&1.mode == :kanban))
        Process.sleep(500)
        uuid = AppReset.todo!(@gone).uuid
        {x, y} = card_point!(@gone, 0)
        Probes.click(x, y)
        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "the press opened nothing"

        assert AppReset.wait_for_text_matching?(@plain),
               "the board's usual hints are not drawn: #{inspect(hints_drawn())}"

        {:ok, Map.put(context, :gone, uuid)}
      end

      when_ "another client deletes it", context do
        # Setup, not a gesture: another client's write.
        MemexSeeder.delete_prefixed_as_another_client!(@gone)
        assert AppReset.wait_for_text?("This TODO is no longer here")
        {:ok, context}
      end

      then_ "the hints offer only j/k, h/l, n and /", context do
        assert AppReset.wait_for_text_matching?(@vanished),
               "hints drawn: " <> inspect(hints_drawn())

        refute AppReset.wait_for_text_matching?(@plain, 300)
        {:ok, context}
      end

      when_ "space and > are pressed", context do
        before = statuses(TodoStore.sync())
        Process.sleep(200)
        Keyboard.type(" ")
        Process.sleep(300)
        Keyboard.type(">")
        {:ok, Map.put(context, :before, before)}
      end

      then_ "no card's status changes, and the deleted record is untouched", context do
        if AppReset.wait_for_todos(&(statuses(&1) != context.before), 1_000) do
          snap = TodoStore.sync()

          changed =
            for %{uuid: uuid, status: status} = todo <- snap.all,
                status != context.before[uuid],
                do: {todo.title, status}

          flunk("space or > changed #{inspect(changed)}")
        end

        stored = MemexSeeder.stored_as_another_client!(context.gone)

        if stored.status != nil,
          do: flunk("a key wrote status #{inspect(stored.status)} onto the deleted TODO")

        {:ok, context}
      end

      when_ "l is pressed", context do
        Keyboard.type("l")
        {:ok, context}
      end

      then_ "the cursor lands on a card, and the pane opens it", context do
        assert AppReset.wait_for_view(fn view ->
                 is_binary(view.selected_uuid) and view.selected_uuid != context.gone
               end),
               "l opened nothing"

        open = ViewStore.sync().selected_uuid
        assert TodoStore.sync().cursor == open, "the cursor and the pane parted"
        assert Enum.any?(TodoStore.sync().all, &(&1.uuid == open))
        AppReset.reset!()
        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end
end
