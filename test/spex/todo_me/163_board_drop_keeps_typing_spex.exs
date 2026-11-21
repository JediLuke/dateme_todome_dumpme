defmodule TodoMe.BoardDropKeepsTypingSpex do
  @moduledoc """
  A card dropped on another column while the details editor is open leaves
  the editor's field with the keyboard: what is typed next lands in the
  draft, and Ctrl+S saves it.

  From QA B-258 (shift 20261016-012001), the board's twin of B-193: the
  press on a card blurs the field being typed in, and a drop opens nothing
  that would hand the keyboard back. The draft stayed drawn, but the next
  keys and Ctrl+S went nowhere.

  Real pointer press, moves and release; real key presses.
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

  # As spex 162: the board sits under the band (52; no title bar since T-95 part 2),
  # in the whole window, or its left half beside the details pane.
  defp board_geometry(share) do
    {:ok, %Scenic.ViewPort{size: {width, _height}}} = Scenic.ViewPort.info(:main_viewport)
    {width * share, 52}
  end

  defp card_point!(title, column, share) do
    {width, top} = board_geometry(share)
    {column * (width / 5) + width / 5 / 2, top + card_top!(AppReset.todo!(title).uuid) + 32}
  end

  defp column_point(column) do
    {width, top} = board_geometry(0.5)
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

  defp drag!({from_x, from_y}, {to_x, to_y}) do
    Probes.send_mouse_move(from_x, from_y)
    Process.sleep(80)
    Probes.mouse_down(from_x, from_y)
    Process.sleep(80)

    Enum.each(1..10, fn i ->
      Probes.send_mouse_move(from_x + (to_x - from_x) * i / 10, from_y + (to_y - from_y) * i / 10)
      Process.sleep(20)
    end)

    Process.sleep(200)
    Probes.mouse_up(to_x, to_y)
    Process.sleep(500)
  end

  spex "A board drop keeps the editor typing",
    description: "the field being typed in gets the keyboard back after a card drop",
    tags: [:kanban, :mouse, :edit, :focus] do
    scenario "a card dropped on Blocked while a title is half edited" do
      given_ "the board, a TODO open in the editor, and a few letters typed", context do
        AppReset.reset!()
        AppReset.reset_view!()
        ViewStore.show_kanban()
        assert AppReset.wait_for_view(&(&1.mode == :kanban))
        Process.sleep(500)

        {x, y} = card_point!(@open, 1, 1)
        Probes.click(x, y)
        uuid = AppReset.todo!(@open).uuid

        assert AppReset.wait_for_view(&(&1.selected_uuid == uuid)),
               "#{inspect(@open)} did not open"

        Process.sleep(400)

        Keyboard.type("e")
        assert AppReset.wait_for_view(& &1.editing?), "e did not open the editor"
        Process.sleep(500)
        Keyboard.type(" DRAFT")

        assert AppReset.wait_for_text?("#{@open} DRAFT"),
               "the typed letters did not reach the title"

        {:ok, Map.put(context, :uuid, uuid)}
      end

      when_ "another card is dragged onto Blocked and dropped", context do
        drag!(card_point!(@moved, 0, 0.5), column_point(2))

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(todos.all, &(&1.title == @moved and &1.status == "blocked"))
               end),
               "the drop did not land"

        {:ok, context}
      end

      then_ "the next letter lands in the title, and Ctrl+S saves it", context do
        # A person's pause: the field gets the keyboard back a moment after
        # the release (the pane's `@keep_typing_ms`), and a cold first run
        # once typed ahead of it.
        Process.sleep(400)
        Keyboard.type("X")
        Process.sleep(300)
        Keyboard.chord(:key_s, [:ctrl])

        assert AppReset.wait_for_todos(fn todos ->
                 Enum.any?(
                   todos.all,
                   &(&1.uuid == context.uuid and &1.title == "#{@open} DRAFTX")
                 )
               end),
               "after the drop the title had no keyboard: stored #{inspect(Enum.find(AppReset.todos().all, &(&1.uuid == context.uuid)).title)}"

        {:ok, context}
      end
    end
  end
end
