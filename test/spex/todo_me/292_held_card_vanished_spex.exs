defmodule TodoMe.HeldCardVanishedSpex do
  @moduledoc """
  A board card held in a drag, when another client deletes its TODO, lets
  go: the ghost goes, the status line says why, and the release over
  another column writes nothing to the deleted record.

  From QA B-404 (shift 20261018-111001), the board's twin of B-403: the
  ghost vanished but the drag went on, and the release over Blocked wrote
  status "blocked" and a History line onto the deleted record, as B-397's
  confirm did.

  Driven with real pointer presses, moves and releases; the delete is
  another memex client's.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  @moved "Old idea"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  # As spex 162: the board sits under the band (52; no title bar since T-95 part 2),
  # and has the whole width while no pane is open.
  defp board_geometry do
    {:ok, %Scenic.ViewPort{size: {width, _height}}} = Scenic.ViewPort.info(:main_viewport)
    {width, 52}
  end

  defp card_point!(title, column) do
    {width, top} = board_geometry()
    {column * (width / 5) + width / 5 / 2, top + card_top!(AppReset.todo!(title).uuid) + 32}
  end

  # The middle of a column, well below its cards.
  defp column_point(column) do
    {width, top} = board_geometry()
    {column * (width / 5) + width / 5 / 2, top + 400}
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

  defp hold_and_move!({from_x, from_y}, {to_x, to_y}) do
    Probes.send_mouse_move(from_x, from_y)
    Process.sleep(80)
    Probes.mouse_down(from_x, from_y)
    Process.sleep(80)

    Enum.each(1..10, fn i ->
      Probes.send_mouse_move(from_x + (to_x - from_x) * i / 10, from_y + (to_y - from_y) * i / 10)
      Process.sleep(20)
    end)

    Process.sleep(300)
  end

  # The held card is drawn twice: in its slot, and as the ghost.
  defp drawn(title) do
    ScenicMcp.Query.text_with_positions() |> Enum.count(&(&1.text == title))
  end

  defp wait_for_drawn?(title, count, tries \\ 30) do
    cond do
      drawn(title) == count -> true
      tries > 0 -> Process.sleep(100) && wait_for_drawn?(title, count, tries - 1)
      true -> false
    end
  end

  defp logs(tidbit),
    do: Enum.map(tidbit.history || [], &(Map.get(&1, :log) || Map.get(&1, "log")))

  defp status_text, do: get_in(AppReset.view(), [:status_message, :text])

  spex "A held board card whose TODO another client deletes",
    description: "ends the drag, says why, and writes nothing to the deleted record",
    tags: [:kanban, :mouse, :memex, :status] do
    scenario "mid-drag over Blocked" do
      given_ "#{@moved}, untriaged, held over the Blocked column", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewStore.show_kanban()
        assert AppReset.wait_for_view(&(&1.mode == :kanban))
        Process.sleep(500)
        uuid = AppReset.todo!(@moved).uuid
        assert is_nil(AppReset.todo!(@moved).status)
        hold_and_move!(card_point!(@moved, 0), column_point(2))
        assert wait_for_drawn?(@moved, 2), "no ghost card while a card is held"
        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "another client deletes #{@moved}, the button still down", context do
        # Setup, not the gesture under test: another client's delete.
        MemexSeeder.delete_prefixed_as_another_client!(@moved)

        assert AppReset.wait_for_todos(fn todos ->
                 not Enum.any?(todos.all, &(&1.uuid == context.uuid))
               end)

        {:ok, context}
      end

      then_ "the ghost goes, and the status line says why", context do
        assert wait_for_drawn?(@moved, 0), "#{@moved} is still drawn"

        assert AppReset.wait_for_view(fn view ->
                 match?(%{text: text} when is_binary(text), view.status_message) and
                   view.status_message.text =~ ~r/^"#{@moved}" was deleted elsewhere/
               end),
               "status: #{inspect(status_text())}"

        {:ok, context}
      end

      when_ "the button is released over Blocked", context do
        {x, y} = column_point(2)
        Probes.mouse_up(x, y)
        Process.sleep(800)
        {:ok, context}
      end

      then_ "the deleted record is untouched, and nothing opened", context do
        stored = MemexSeeder.stored_as_another_client!(context.uuid)

        assert is_nil(stored.status),
               "the drop wrote to the deleted TODO: status #{inspect(stored.status)}, " <>
                 "history #{inspect(logs(stored))}"

        assert AppReset.view().selected_uuid == nil, "the release opened a TODO"
        AppReset.reset!()
        AppReset.reset_view!()
        {:ok, context}
      end
    end
  end
end
