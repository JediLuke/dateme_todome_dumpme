defmodule TodoMe.BoardDragNearEdgesSpex do
  @moduledoc """
  A card held near the board's left or top edge can still be dragged.

  From QA B-239 (shift 20261015-190001): the dragged card's ghost is drawn
  a quarter of a column left of the pointer and half a card above it, and
  its frame refused a negative corner (`Widgex.Structs.Coordinates.new/1`).
  A card grabbed in the left ≈84 px of Untriaged, or carried up over the
  toolbar, crashed the board on the first move past the drag threshold:
  the pane restarted, the drag was lost, and the drop moved nothing.

  A release outside the board (over the title bar, say) set the status of
  whichever column lay under the pointer's x: carrying a card off the board
  to give up on the drag moved it anyway (QA B-240).

  Real mouse press, moves and release; the drop is read from the store.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.AppReset

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  # The board fills the window under the band (52; no title bar since T-95 part 2) and
  # above the status bar (26), as spex 22 measures it.
  defp board_geometry do
    {:ok, %Scenic.ViewPort{size: {width, height}}} = Scenic.ViewPort.info(:main_viewport)
    top = 52
    {width, top, height - top - 26}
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

  defp move_through!(points) do
    for {x, y} <- points do
      Probes.send_mouse_move(x, y)
      Process.sleep(80)
    end
  end

  spex "A card held near the board's edges drags",
    description: "the ghost may hang off the pane's left or top edge",
    tags: [:kanban, :mouse] do
    scenario "held by its left end, carried over the toolbar, dropped on In progress" do
      given_ "the board, and an untriaged card", context do
        AppReset.reset!()
        ViewStore.show_kanban()
        assert AppReset.wait_for_view(&(&1.mode == :kanban))
        Process.sleep(500)

        todo = AppReset.todo!("Old idea")
        assert is_nil(todo.status)
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "it is pressed 60 px from the window's left edge, moved down, up over the toolbar, then onto In progress",
            context do
        {width, top, height} = board_geometry()
        y = top + card_top!(context.uuid) + 32
        x = 60

        ScenicMcp.Tools.handle_mouse_down(%{"x" => x, "y" => y})
        Process.sleep(150)

        to = {width / 5 * 1.5, top + height / 2}
        move_through!([{x, y + 20}, {x, y + 40}, {x + 40, 40}, {x + 200, 60}, to])

        {to_x, to_y} = to
        ScenicMcp.Tools.handle_mouse_up(%{"x" => to_x, "y" => to_y})
        Process.sleep(500)
        {:ok, context}
      end

      then_ "the card is in progress", context do
        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.uuid == context.uuid and &1.status == "in_progress"))
               end),
               "the drop did not land: the board likely crashed while the ghost hung off its edge"

        {:ok, context}
      end
    end

    scenario "carried off the board and let go over the title bar" do
      given_ "the board, and the in-progress card", context do
        AppReset.reset!()
        ViewStore.show_kanban()
        assert AppReset.wait_for_view(&(&1.mode == :kanban))
        Process.sleep(500)

        todo = AppReset.todo!("Water the plants")
        assert todo.status == "in_progress"
        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      when_ "it is dragged up and released over the title bar, above the Done column",
            context do
        {width, top, _height} = board_geometry()
        x = width / 5 * 1.5
        y = top + card_top!(context.uuid) + 32

        ScenicMcp.Tools.handle_mouse_down(%{"x" => x, "y" => y})
        Process.sleep(150)

        to = {width / 5 * 3.5, 25}
        move_through!([{x, y - 30}, {x + 200, 60}, to])

        {to_x, to_y} = to
        ScenicMcp.Tools.handle_mouse_up(%{"x" => to_x, "y" => to_y})
        Process.sleep(700)
        {:ok, context}
      end

      then_ "nothing moved: it is still in progress", context do
        todo = AppReset.todo!("Water the plants")

        assert todo.status == "in_progress",
               "a release over the title bar set the card to #{inspect(todo.status)}"

        {:ok, context}
      end
    end
  end
end
