defmodule TodoMe.KanbanWorkSpex do
  @moduledoc """
  S4 — Work the board.

  *"I want to see this as columns and push things along."*

  Both scenarios exist because manual QA (2026-08-30) found the board could
  not do either: a long Untriaged column could not be scrolled at all — the
  pane had no wheel handling — and cards could not be dragged between
  columns, which is the defining gesture of a kanban board.

  `10_kanban_spex` covers the mode switch and click-to-open; this one covers
  actually *working* the board.
  """
  use SexySpex

  alias ScenicMcp.Probes
  alias TodoMe.RadixCache.ViewStore
  alias TodoMe.TestHelpers.{AppReset, MemexSeeder}

  # More untriaged rows than any column can show: the board pane is ~800px
  # and a card is 64 + 6, so 30 cards is ~2100px of column.
  @untriaged 30

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:todo_me)
    Process.sleep(1_500)
    MemexSeeder.reset_with_untriaged!(@untriaged)
    ViewStore.show_kanban()
    AppReset.view()
    :ok
  end

  spex "Working the board",
    description: "long columns scroll, and cards drag between columns",
    tags: [:journey, :kanban] do
    scenario "a long column can be scrolled to its depths" do
      when_ "the wheel is turned over the Untriaged column", context do
        # Text presence cannot test scrolling: the script table holds every
        # drawn primitive including ones the column's scissor has clipped, so
        # `wait_for_text?` is true for a card fifteen hundred pixels below
        # the fold. Geometry can: the card's hit-bounds move with the scroll.
        #
        # "Deepest" is decided by where the board actually drew things, not
        # by seed numbering — the column has its own order, and assuming the
        # last-seeded card drew lowest cost an hour of debugging a test bug.
        {_key, _title, untriaged_items} =
          Enum.find(AppReset.todos().board, fn {k, _t, _i} -> k == :untriaged end)

        deep =
          Enum.max_by(untriaged_items, fn todo -> card_top!(todo.uuid) end)

        anchored = AppReset.todo!("Shipped it")

        deep_before = card_top!(deep.uuid)
        anchored_before = card_top!(anchored.uuid)

        {_width, _top, pane_height} = board_geometry()

        assert deep_before > pane_height,
               "the deepest drawn card is already inside the pane " <>
                 "(top=#{deep_before}, pane=#{pane_height}) — the column is " <>
                 "not long enough to test scrolling"

        # The Untriaged column is the first of five; scroll over its middle.
        {x, y} = untriaged_point()
        Probes.send_mouse_move(x, y)
        Process.sleep(100)

        Enum.each(1..40, fn _turn ->
          Probes.send_scroll(0, -1, x, y)
          Process.sleep(15)
        end)

        Process.sleep(400)

        {:ok,
         context
         |> Map.put(:deep, deep)
         |> Map.put(:deep_before, deep_before)
         |> Map.put(:anchored, anchored)
         |> Map.put(:anchored_before, anchored_before)}
      end

      then_ "the deep card has risen towards the viewport", context do
        deep_after = card_top!(context.deep.uuid)

        assert deep_after < context.deep_before - 500,
               "40 wheel clicks moved the deepest card from y=#{context.deep_before} " <>
                 "to y=#{deep_after} — the column is not scrolling"

        {:ok, context}
      end

      then_ "the other columns did not move", context do
        # Scrolling is per column: the wheel over Untriaged must not drag
        # Done's content with it. "Shipped it" tops the Done column.
        assert card_top!(context.anchored.uuid) == context.anchored_before,
               "scrolling the Untriaged column moved the Done column too"

        {:ok, context}
      end
    end

    scenario "a card can be dragged to another column" do
      when_ "a card is pressed, moved over In progress, and released", context do
        AppReset.reset_view!()
        ViewStore.show_kanban()
        AppReset.view()

        # Chosen by geometry, not by seed number: the column has its own
        # order, and only a card actually drawn inside the pane can be
        # pressed. `topmost_untriaged_card!` is the one a person would grab.
        todo = topmost_untriaged_card!()
        assert is_nil(todo.status), "the fixture card is not untriaged before the drag"

        {from_x, from_y} = card_point!(todo.uuid)
        {to_x, to_y} = column_centre(1)

        ScenicMcp.Tools.handle_mouse_down(%{"x" => from_x, "y" => from_y})
        Process.sleep(150)

        # A real hand moves through the space between; several stops also
        # exercise the ghost following the cursor.
        for {mx, my} <- waypoints({from_x, from_y}, {to_x, to_y}, 5) do
          Probes.send_mouse_move(mx, my)
          Process.sleep(60)
        end

        ScenicMcp.Tools.handle_mouse_up(%{"x" => to_x, "y" => to_y})
        Process.sleep(500)

        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "the card's status is the column it was dropped on", context do
        assert AppReset.wait_for_todos(fn todos ->
                 todo = Enum.find(todos.all, &(&1.uuid == context.uuid))
                 todo && todo.status == "in_progress"
               end),
               "the drop did not set the card's status to in_progress"

        {:ok, context}
      end

      then_ "the board shows it in its new column", context do
        board = AppReset.todos().board
        {_key, _title, in_progress} = Enum.find(board, fn {k, _t, _i} -> k == :in_progress end)

        assert Enum.any?(in_progress, &(&1.uuid == context.uuid))

        {_key, _title, untriaged} = Enum.find(board, fn {k, _t, _i} -> k == :untriaged end)
        refute Enum.any?(untriaged, &(&1.uuid == context.uuid))
        {:ok, context}
      end

      then_ "dragging did not also open the details pane", context do
        # A click opens the card; a drag must not. If the pane opened, the
        # drop was treated as a press-click on the way through.
        assert AppReset.view().selected_uuid != context.uuid,
               "the drag opened the details pane as if it had been a click"

        {:ok, context}
      end
    end

    scenario "a click without movement still opens the card" do
      when_ "a card is clicked in place", context do
        todo = topmost_untriaged_card!()
        {x, y} = card_point!(todo.uuid)

        ScenicMcp.Tools.handle_mouse_down(%{"x" => x, "y" => y})
        Process.sleep(80)
        ScenicMcp.Tools.handle_mouse_up(%{"x" => x, "y" => y})
        Process.sleep(500)

        {:ok, Map.put(context, :uuid, todo.uuid)}
      end

      then_ "the details pane opens on it, exactly as before drag existed", context do
        assert AppReset.wait_for_view(fn view -> view.selected_uuid == context.uuid end),
               "press-and-release in place no longer opens the card — the drag " <>
                 "threshold is eating clicks"

        {:ok, context}
      end
    end
  end

  # ── geometry helpers ────────────────────────────────────────────────────────
  #
  # The board fills the content area below the band (52; no title bar since T-95 part 2).
  # Five columns split the width; these helpers stay approximate on purpose —
  # a *product* test that needed pixel-perfect coordinates would really be
  # testing the layout tables.

  defp board_geometry do
    # The viewport is whatever the window was opened at; the semantic table
    # reports the main pane's frame but in local coordinates, so the chrome
    # heights are taken from the theme like the renderizer does.
    {width, height} = viewport_size()
    top = 52
    {width, top, height - top - 26}
  end

  defp viewport_size do
    {:ok, %Scenic.ViewPort{size: size}} = Scenic.ViewPort.info(:main_viewport)
    size
  end

  defp untriaged_point do
    {width, top, height} = board_geometry()
    {width / 5 / 2, top + height / 2}
  end

  defp column_centre(index) do
    {width, top, height} = board_geometry()
    column_width = width / 5
    {index * column_width + column_width / 2, top + height / 2}
  end

  # The untriaged card drawn closest to the top of its column.
  defp topmost_untriaged_card! do
    {_key, _title, items} =
      Enum.find(AppReset.todos().board, fn {k, _t, _i} -> k == :untriaged end)

    items
    |> Enum.filter(&is_nil(&1.status))
    |> Enum.min_by(fn todo -> card_top!(todo.uuid) end)
  end

  # The screen point at the centre of a card, from where the board actually
  # drew it — `card_top!` is pane-local, so the chrome height goes back on.
  defp card_point!(uuid) do
    {width, top, _height} = board_geometry()
    {width / 5 / 2, top + card_top!(uuid) + 32}
  end

  # A card's rect carries `{:todo_card, uuid}`; its reported top edge is in
  # the pane's local coordinates, which is all a relative assertion needs.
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

  defp waypoints({x1, y1}, {x2, y2}, count) do
    for step <- 1..count do
      t = step / count
      {x1 + (x2 - x1) * t, y1 + (y2 - y1) * t}
    end
  end
end
