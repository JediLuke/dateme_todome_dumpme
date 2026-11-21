defmodule TodoMe.EscCancelsCardDragSpex do
  @moduledoc """
  Esc during a board card drag cancels it, as it does a list-row drag (spex
  110): the ghost card and the column outline go, and the release that
  follows sets no status and opens nothing. The Esc belongs to the drag
  alone: the details pane the user had open stays open. Before, the root's
  Esc closed the pane, the board widened under the pointer, and the release
  still dropped the card, into whichever column now lay beneath it.

  From QA B-076 ("the board's card drag has no Esc either"). Real pointer
  presses, moves and releases, and a real Esc key press and release.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, Keyboard}

  @moved "Old idea"
  @open "Water the plants"

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  # As spex 139: the board sits under the band (52; no title bar since T-95 part 2).
  # With the details pane open it takes the left half of the window.
  defp board_geometry do
    {:ok, %Scenic.ViewPort{size: {width, _height}}} = Scenic.ViewPort.info(:main_viewport)
    {width / 2, 52}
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

  defp fresh! do
    AppReset.reset!()
    AppReset.reset_view!()
    ViewStore.show_kanban()
    assert AppReset.wait_for_view(&(&1.mode == :kanban))
    Process.sleep(500)

    {x, y} = card_point_full!(@open, 1)
    Probes.click(x, y)
    uuid = AppReset.todo!(@open).uuid
    assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)), "#{inspect(@open)} did not open"
    Process.sleep(500)
    uuid
  end

  # Before the pane opens the board has the whole width.
  defp card_point_full!(title, column) do
    {width, top} = board_geometry()
    width = width * 2
    {column * (width / 5) + width / 5 / 2, top + card_top!(AppReset.todo!(title).uuid) + 32}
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

  defp release!({x, y}) do
    Probes.mouse_up(x, y)
    Process.sleep(500)
  end

  # The held card is drawn twice: in its slot, and as the ghost under the
  # pointer.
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

  defp status_of(title), do: AppReset.todo!(title).status

  spex "Esc cancels a board card drag",
    description: "Esc while a card is held over another column drops nothing",
    tags: [:kanban, :mouse, :keyboard] do
    scenario "Esc mid-drag cancels it, and the open pane stays open" do
      given_ "a TODO open in the pane, and an untriaged card held over Blocked", context do
        open = fresh!()
        assert is_nil(status_of(@moved))
        hold_and_move!(card_point!(@moved, 0), column_point(2))
        assert wait_for_drawn?(@moved, 2), "no ghost card while a card is held"
        {:ok, Map.put(context, :open, open)}
      end

      when_ "Esc is pressed with the button still down", context do
        Keyboard.chord(:key_esc)
        Process.sleep(300)
        {:ok, context}
      end

      then_ "the ghost goes, and the pane is still open", context do
        assert wait_for_drawn?(@moved, 1), "the ghost card is still drawn after Esc"

        assert AppReset.view().selected_uuid == context.open,
               "Esc during the drag also closed the details pane"

        {:ok, context}
      end

      when_ "the pointer moves on and the button is released over Blocked", context do
        {x, y} = column_point(2)
        Probes.send_mouse_move(x + 20, y + 20)
        Process.sleep(200)
        release!(column_point(2))
        {:ok, context}
      end

      then_ "the card kept its status, and nothing else opened", context do
        Process.sleep(300)
        assert is_nil(status_of(@moved)), "the cancelled drag set #{inspect(status_of(@moved))}"
        assert AppReset.view().selected_uuid == context.open, "the release opened a TODO"
        assert drawn(@moved) == 1, "the moves after Esc brought the ghost back"
        {:ok, context}
      end
    end

    scenario "after a cancelled drag, Esc and dragging work as before" do
      given_ "a card drag cancelled with Esc and released", context do
        fresh!()
        hold_and_move!(card_point!(@moved, 0), column_point(2))
        assert wait_for_drawn?(@moved, 2)
        Keyboard.chord(:key_esc)
        Process.sleep(300)
        release!(column_point(2))
        {:ok, context}
      end

      when_ "Esc is pressed again", context do
        Keyboard.chord(:key_esc)
        {:ok, context}
      end

      then_ "it closes the pane, as Esc does", context do
        assert AppReset.wait_for_view(&(&1.selected_uuid == nil)),
               "Esc no longer reaches the app after a cancelled drag"

        Process.sleep(500)
        {:ok, context}
      end

      when_ "the card is dragged onto Blocked again and released", context do
        {width, top} = board_geometry()
        width = width * 2
        to = {2 * (width / 5) + width / 5 / 2, top + 400}
        hold_and_move!(card_point_full!(@moved, 0), to)
        release!(to)
        {:ok, context}
      end

      then_ "this drop goes through", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @moved and &1.status == "blocked"))
               end),
               "a drag after a cancelled one did not set the status"

        {:ok, context}
      end
    end
  end
end
