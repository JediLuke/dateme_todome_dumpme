defmodule TodoMe.BoardCursorStaysOnScreenSpex do
  @moduledoc """
  The board scrolls a column to show the card the keyboard cursor is on.

  From QA B-234 and B-235 (shift 20261015-184001): twenty presses of `j`
  in a long Untriaged column put the cursor on the twentieth card, ≈1,500 px down,
  while the column stayed where it was. The highlight was off screen, and
  space or Enter acted on a card nobody could see. The list pane has always
  chased its cursor (`ensure_cursor_visible/1`); the board never did. Once
  a column scrolled, its header was drawn under the cards: gone from view,
  and a press on it opened the card hidden there (B-235). A column
  scrolled to its foot in a short window stayed scrolled past its end when
  the window grew: cards hidden above, blank pane below (B-237).

  Real `j`/`k` keystrokes; the card's position is read from where the board
  drew its hit rect (pane-local, so it moves with the column's scroll).
  """
  use SexySpex

  alias TodoMe.RadixCache.{TodoStore, ViewStore}
  alias TodoMe.TestHelpers.{AppReset, Keyboard, MemexSeeder, ViewportResizer}

  @untriaged 30
  # The column header and a card, in pixels (`Theme.height/1`).
  @header_h 30
  @card_h 64

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    :ok
  end

  # A failed assert stops before the scenario's own restore, and the window
  # would stay small for every later file (QA B-416).
  setup do
    on_exit(fn -> ViewportResizer.resize(1680, 1005) end)
    :ok
  end

  # The board fills the window under the band (52; no title bar since T-95
  # part 2) and above the status bar (26), as spex 22 measures it.
  defp pane_height do
    {:ok, %Scenic.ViewPort{size: {_width, height}}} = Scenic.ViewPort.info(:main_viewport)
    height - 52 - 26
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

  defp untriaged_column do
    {_key, _title, items} =
      Enum.find(AppReset.todos().board, fn {k, _t, _i} -> k == :untriaged end)

    items
  end

  defp cursor_title do
    todos = AppReset.todos()
    Enum.find_value(todos.all, &(&1.uuid == todos.cursor && &1.title))
  end

  # True once the cursor's card is drawn wholly inside the pane, below the
  # column header. Polled: the board redraws after the snapshot lands.
  defp cursor_card_on_screen? do
    AppReset.wait_for_todos(fn todos -> todos.cursor != nil and on_screen?(todos.cursor) end)
  end

  defp on_screen?(uuid) do
    top = card_top!(uuid)
    top >= @header_h and top + @card_h <= pane_height()
  end

  defp press!(key, times) do
    Enum.each(1..times, fn _ ->
      Keyboard.type(key)
      Process.sleep(40)
    end)

    Process.sleep(300)
  end

  spex "The board keeps the keyboard cursor on screen",
    description: "j/k in a long column scroll it to the highlighted card",
    tags: [:kanban, :keyboard] do
    scenario "walking down and back up a long column" do
      given_ "a board whose Untriaged column runs far past the pane", context do
        MemexSeeder.reset_with_untriaged!(@untriaged)
        AppReset.reset_view!()
        ViewStore.show_kanban()
        assert AppReset.wait_for_view(&(&1.mode == :kanban))
        Process.sleep(500)

        items = untriaged_column()
        twentieth = Enum.at(items, 19)

        assert card_top!(twentieth.uuid) > pane_height(),
               "the twentieth card is already on screen; the column is too short to test"

        {:ok, Map.put(context, :items, items)}
      end

      when_ "j is pressed twenty times", context do
        press!("j", 20)
        {:ok, context}
      end

      then_ "the cursor is on the twentieth card, and that card is drawn on screen", context do
        assert cursor_title() == Enum.at(context.items, 19).title

        assert cursor_card_on_screen?(),
               "the cursor's card is drawn at y=#{card_top!(AppReset.todos().cursor)} " <>
                 "in a #{pane_height()} px pane: the column did not follow the cursor"

        {:ok, context}
      end

      when_ "the scrolled column's header strip is pressed", context do
        # Cards now lie under the header (QA B-235): the header used to be
        # drawn beneath them, so it vanished and a press on it opened a card
        # nobody could see.
        {:ok, %Scenic.ViewPort{size: {width, _height}}} = Scenic.ViewPort.info(:main_viewport)
        ScenicMcp.Probes.click(width / 10, 52 + div(@header_h, 2))
        Process.sleep(500)
        {:ok, context}
      end

      then_ "no card opens", context do
        assert AppReset.view().selected_uuid == nil,
               "a press on the Untriaged header opened " <>
                 inspect(
                   Enum.find_value(AppReset.todos().all, fn t ->
                     t.uuid == AppReset.view().selected_uuid && t.title
                   end)
                 )

        {:ok, context}
      end

      when_ "k is pressed eighteen times", context do
        press!("k", 18)
        {:ok, context}
      end

      then_ "the column has come back up to show the second card", context do
        assert cursor_title() == Enum.at(context.items, 1).title

        assert cursor_card_on_screen?(),
               "the cursor's card is drawn at y=#{card_top!(AppReset.todos().cursor)}: " <>
                 "the column did not scroll back up to it"

        {:ok, context}
      end
    end

    scenario "opening the board on a cursor deep in a column" do
      given_ "the list, with the cursor on the Untriaged column's last card", context do
        ViewStore.show_list()
        assert AppReset.wait_for_view(&(&1.mode == :list))
        last = List.last(untriaged_column())
        TodoStore.set_cursor(last.uuid)
        assert AppReset.wait_for_todos(&(&1.cursor == last.uuid))
        {:ok, Map.put(context, :last, last)}
      end

      when_ "the board is shown", context do
        ViewStore.show_kanban()
        assert AppReset.wait_for_view(&(&1.mode == :kanban))
        Process.sleep(500)
        {:ok, context}
      end

      then_ "it opens with that card in view", context do
        assert cursor_card_on_screen?(),
               "the board opened with the cursor's card at y=#{card_top!(context.last.uuid)}"

        {:ok, context}
      end
    end

    scenario "a column scrolled to its foot, then the window grown" do
      when_ "the window is shrunk, the column walked to its foot, and the window grown",
            context do
        # The last scenario left the cursor on the column's last card.
        last = List.last(untriaged_column())
        assert AppReset.todos().cursor == last.uuid
        original = ViewportResizer.viewport_size()
        ViewportResizer.resize(1100, 600)
        Process.sleep(900)
        press!("k", 1)
        press!("j", 1)
        assert cursor_card_on_screen?(), "the short window did not show the last card"

        case original do
          {width, height} -> ViewportResizer.resize(width, height)
          _unknown -> ViewportResizer.resize(1680, 1005)
        end

        Process.sleep(900)
        {:ok, Map.put(context, :last, last)}
      end

      then_ "the last card sits at the pane's foot, not adrift in the middle", context do
        bottom = card_top!(context.last.uuid) + @card_h

        assert bottom >= pane_height() - 2 * 70,
               "the last card ends at y=#{bottom} in a #{pane_height()} px pane: the " <>
                 "column stayed scrolled past its end after the window grew"

        {:ok, context}
      end
    end
  end
end
