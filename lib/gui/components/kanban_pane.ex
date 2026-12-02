defmodule TodoMe.GUI.Components.KanbanPane do
  @moduledoc """
  The five-column board.

  Columns come from `board` in the TODO snapshot rather than being grouped
  here, so the pane and the keyboard cursor can never disagree about which
  column a TODO is in.

  The board deliberately shows `all`, not `visible`: a board filtered by the
  list's query would be a board with holes in it, and the columns' counts
  would stop describing the work. The list filters; the board is the whole
  picture.

  Cards are pure primitives, as in the list pane, which is what makes 200 of
  them affordable.
  """

  use Scenic.Component

  alias Scenic.Graph
  alias TodoMe.Core.Cursor
  alias TodoMe.GUI.{Commands, LatestSnapshot, Theme}
  alias TodoMe.GUI.Components.TodoListPane
  alias TodoMe.GUI.Widgets.TodoCard
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @card_gap 6
  @scroll_step 30
  # A second checkbox press within this is the same click (QA B-232).
  @double_click_ms 500

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "KanbanPane needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    state = %{
      frame: frame,
      todos: Scenic.PubSub.get(Sources.todos()) || TodoStore.initial(),
      view: Scenic.PubSub.get(Sources.view()) || %{selected_uuid: nil},
      hover: nil,
      # Component-local, like the list pane's scroll: one offset per column
      # key, in pixels, 0 = top. A column longer than the pane was simply
      # unreachable before this existed.
      scroll: %{},
      # nil, or %{uuid:, from: {x,y}, at: {x,y}, dragging?: bool,
      # cancelled?: bool}. A press on a card *starts a candidate* and the
      # release decides: no movement is a click (select and open), movement
      # is a drop onto whatever column the cursor is over. Cards must not act
      # on the press directly or every drag would also open the details pane.
      # Esc cancels a live drag; the release then only lets the pointer go.
      drag: nil,
      # nil, or {uuid, column key}: a card just dropped on a column, shown
      # there once the write's snapshot draws it in it (QA B-302).
      landing: nil
    }

    # A cursor kept from the list may be deep in a column (QA B-234).
    state = %{state | scroll: show_cursor(state)}
    graph = render(state)
    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)

    # The wheel, like the list pane. Requested input is broadcast to every
    # requesting scene without hit-testing, so `within?/2` gates it below.
    # The pointer's position lights the card under it (QA B-306).
    request_input(scene, [:cursor_scroll, :cursor_pos])

    Scenic.PubSub.subscribe(Sources.todos())
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  @impl GenServer
  # The cursor's column scrolls to show its card when the cursor moves, to
  # another card or (`<`/`>`) with its card to another column, as the list
  # chases its own (QA B-234), and when a new sort reorders the columns
  # under it (Q-038). A new sort first starts every column at its top, as it
  # does the list (Q-039), or a column the cursor isn't in keeps an offset
  # into the old order (QA B-304). Any other snapshot leaves the columns
  # where the wheel put them (the list's QA B-164 rule).
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _ts}}, scene) do
    # Every card is rebuilt per snapshot, as the list's rows were (QA F-005).
    todos = LatestSnapshot.latest(todos)
    old = scene.assigns.state.todos
    state = let_go_of_vanished(scene, old, %{scene.assigns.state | todos: todos})
    state = if old.sort != todos.sort, do: %{state | scroll: %{}}, else: state
    state = %{state | scroll: clamp_all(state)}

    moved? =
      old.cursor != todos.cursor or old.sort != todos.sort or
        Cursor.column_of(old.cursor, old.board) != Cursor.column_of(todos.cursor, todos.board)

    state = if moved?, do: %{state | scroll: show_cursor(state)}, else: state
    state = state |> show_landing() |> keep_hover(scene.assigns.state)
    {:noreply, rerender(scene, state)}
  end

  # A dialog owns the pointer: the card under it when the dialog opened must
  # not stay lit underneath (the list's rule).
  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    state = %{scene.assigns.state | view: view}
    state = if modal?(state), do: %{state | hover: nil}, else: state
    {:noreply, rerender(scene, state)}
  end

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}

  # The newest pointer position of a live drag (T-76). By the time this
  # arrives every move sent before it has been recorded; a drag the release
  # or Esc already ended draws nothing of its own.
  def handle_info(:draw_drag, scene) do
    scene = assign(scene, drag_draw_pending?: false)

    case scene.assigns.state.drag do
      %{dragging?: true} -> {:noreply, rerender(scene, scene.assigns.state)}
      _ended -> {:noreply, scene}
    end
  end

  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  @impl Scenic.Scene
  # A reframe that only moves the component is handled by the parent's
  # translate; rebuilding here would recreate every child widget (and kill any
  # focus one holds) for nothing. Only a size change needs new geometry.
  # A new size re-clamps every column, or one scrolled to its foot in a
  # short window stays scrolled past its end once the window grows, and
  # keeps the cursor's card in view through a shrink (QA B-237).
  def handle_put({:update_frame, frame}, scene) do
    state = %{scene.assigns.state | frame: frame}

    if frame.size == scene.assigns.state.frame.size do
      {:noreply, assign(scene, state: state)}
    else
      state = %{state | scroll: clamp_all(state), hover: nil}
      {:noreply, rerender(scene, %{state | scroll: show_cursor(state)})}
    end
  end

  # A theme switch rebuilds the board from nothing (T-177 part 3): each
  # column's scroll goes to the root first and comes back here, so a switch
  # changes colour only (shell spec §4). Clamped, in case a column changed.
  def handle_put({:theme_carry, {:board_scroll, scroll}}, scene) when is_map(scroll) do
    state = %{scene.assigns.state | scroll: scroll}
    {:noreply, rerender(scene, %{state | scroll: clamp_all(state), hover: nil})}
  end

  def handle_put(_other, scene), do: {:noreply, scene}

  @impl GenServer
  def handle_call(:theme_carry, _from, scene) do
    {:reply, {:board_scroll, scene.assigns.state.scroll}, scene}
  end

  @impl GenServer
  def handle_cast({:focus, _id}, scene), do: {:noreply, scene}
  def handle_cast(_message, scene), do: {:noreply, scene}

  @impl Scenic.Scene
  # The checkbox is still an immediate action: nobody drags by the checkbox.
  # With the pane shut it takes the cursor to its card (`Commands.tick/3`):
  # it went to row 1 of the store's order, a card in another column, and the
  # next `space` changed that card's status (QA F-001).
  # Its press blurred the field being typed in, which gets the keyboard back
  # (QA B-182). A double-click's second press is held off for
  # `@double_click_ms`, as the list's is: it reopened the TODO, or, once the
  # first press had sent the card to Done, completed the card that slid up
  # under the pointer (QA B-232).
  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, {:todo_check, uuid}, scene) do
    now = System.monotonic_time(:millisecond)

    unless second_press?(scene.assigns[:last_check], uuid, coords, now),
      do:
        Commands.run(Commands.tick(scene.assigns.state.todos.all, scene.assigns.state.view, uuid))

    ViewStore.keep_typing()
    {:noreply, assign(scene, last_check: {uuid, coords, now})}
  end

  # A press on a card starts a drag *candidate*. Input is captured so the
  # cursor and the release keep arriving even once the pointer leaves the
  # card; the release decides whether this was a click or a drop.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, coords}}, {:todo_card, uuid}, scene) do
    :ok = capture_input(scene, [:cursor_pos, :cursor_button])

    state = %{
      scene.assigns.state
      | drag: %{uuid: uuid, from: coords, at: coords, dragging?: false, cancelled?: false},
        landing: nil
    }

    {:noreply, assign(scene, state: state)}
  end

  def handle_input({:cursor_pos, _coords}, _context, %{assigns: %{state: %{drag: drag}}} = scene)
      when is_map(drag) and drag.cancelled? do
    {:noreply, scene}
  end

  def handle_input({:cursor_pos, coords}, _context, %{assigns: %{state: %{drag: drag}}} = scene)
      when not is_nil(drag) do
    dragging? = drag.dragging? or distance(drag.from, coords) > 8
    state = %{scene.assigns.state | drag: %{drag | at: coords, dragging?: dragging?}}
    # The ghost wears the hover now; a lit card left behind would outlive
    # the drag, since the release moves no pointer.
    state = if dragging?, do: %{state | hover: nil}, else: state

    # A live drag takes the keyboard, so that its Esc cancels the drag and
    # nothing else: the root's Esc closed the details pane, the board widened
    # under the pointer, and the release still dropped the card. Captured,
    # not requested, so the root never hears it (as the list's row drag).
    if dragging? and not drag.dragging?, do: :ok = capture_input(scene, [:key])

    # Only re-render once the ghost is (or will be) on screen; before the
    # threshold this is just a mouse twitch inside a click. A pointer sends
    # moves faster than a big board draws, and drawing each in turn left the
    # ghost seconds behind the pointer (T-76). So a move only records where
    # the pointer is, and one `:draw_drag` draws the newest of whatever
    # moves arrived before it: the rest are dropped. The release never waits
    # behind them; it draws at once, where the button came up.
    cond do
      not dragging? -> {:noreply, assign(scene, state: state)}
      scene.assigns[:drag_draw_pending?] -> {:noreply, assign(scene, state: state)}
      true -> {:noreply, schedule_drag_draw(assign(scene, state: state))}
    end
  end

  def handle_input(
        {:cursor_button, {:btn_left, 0, _mods, coords}},
        _context,
        %{assigns: %{state: %{drag: drag}}} = scene
      )
      when not is_nil(drag) do
    :ok = release_input(scene)
    state = %{scene.assigns.state | drag: nil}

    cond do
      # Esc already ended this drag. Like a drop, the release opens nothing,
      # so the field the press blurred gets its keyboard back.
      drag.cancelled? ->
        ViewStore.keep_typing()
        {:noreply, rerender(scene, state)}

      # The press that began the drag blurred the field being typed in, and
      # a drop opens nothing that would hand the keyboard back: the editor
      # kept its draft but heard nothing more, Ctrl+S included (QA B-258,
      # the list's B-193).
      drag.dragging? ->
        landing = drop(drag.uuid, coords, state)
        ViewStore.keep_typing()
        {:noreply, rerender(scene, %{state | landing: landing && {drag.uuid, landing}})}

      true ->
        # No movement: this was a click, and it behaves exactly as it always
        # did — cursor and details together, so the keyboard picks up where the
        # mouse left off.
        unless ViewStore.switch_refused?(drag.uuid), do: TodoStore.set_cursor(drag.uuid)
        ViewStore.open_details(drag.uuid)
        {:noreply, rerender(scene, state)}
    end
  end

  def handle_input({:cursor_scroll, {{_dx, dy}, {x, _y} = coords}}, _context, scene) do
    state = scene.assigns.state

    if within?(state, coords) do
      case column_key_at(state, x) do
        nil ->
          {:noreply, scene}

        key ->
          offset = Map.get(state.scroll, key, 0.0)
          moved = clamp_offset(state, key, offset - dy * @scroll_step)

          # Cards sliding under a resting pointer drop the hover, as the
          # list's rows do (QA B-090): the next move lights the card under it.
          if moved == offset,
            do: {:noreply, scene},
            else: {:noreply, rerender(scene, %{put_in(state.scroll[key], moved) | hover: nil})}
      end
    else
      {:noreply, scene}
    end
  end

  # The card under a resting pointer is lit, as a list row is (QA B-306).
  # Requested, so it arrives over the details pane and under a dialog too:
  # neither lights a card.
  def handle_input({:cursor_pos, coords}, _context, scene) do
    state = scene.assigns.state
    hover = if within?(state, coords) and not modal?(state), do: card_at(state, coords)

    if hover == state.hover,
      do: {:noreply, scene},
      else: {:noreply, rerender(scene, %{state | hover: hover})}
  end

  # Esc cancels a live card drag: the ghost and the column outline go, and
  # the keyboard goes back to whoever had it. The pointer stays captured
  # until the release, which then sets no status and opens nothing.
  def handle_input(
        {:key, {:key_esc, 1, _mods}},
        _context,
        %{assigns: %{state: %{drag: %{dragging?: true} = drag}}} = scene
      ) do
    :ok = release_input(scene, [:key])
    cancelled = %{drag | dragging?: false, cancelled?: true}
    {:noreply, rerender(scene, %{scene.assigns.state | drag: cancelled})}
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  # ── drag geometry ─────────────────────────────────────────────────────────

  defp distance({x1, y1}, {x2, y2}), do: :math.sqrt((x2 - x1) ** 2 + (y2 - y1) ** 2)

  # A release off the board (over the toolbar, say) is giving up on the
  # drag; only `x` picked the column, so it set that column's status
  # anyway (QA B-240).
  # Another client deleted the held card's TODO (QA B-404): the drag ends as
  # Esc ends it, and the status line says why the card went. Its drop wrote
  # the column's status onto the deleted record (B-397's shape), and a press
  # not yet a drag opened it on the release. The pointer stays captured
  # until the release.
  defp let_go_of_vanished(scene, old, %{drag: %{cancelled?: false} = drag} = state) do
    held = Enum.find(old.all, &(&1.uuid == drag.uuid))

    if held && not Enum.any?(state.todos.all, &(&1.uuid == drag.uuid)) do
      if drag.dragging?, do: :ok = release_input(scene, [:key])
      title = held.title || "Untitled"
      ViewStore.show_status(~s("#{title}" was deleted elsewhere), :warning)
      %{state | drag: %{drag | dragging?: false, cancelled?: true}, hover: nil}
    else
      state
    end
  end

  defp let_go_of_vanished(_scene, _old, state), do: state

  defp drop(uuid, {x, _y} = coords, state) do
    drawn_in = column_key_of(state, uuid)

    case within?(state, coords) && column_key_at(state, x) do
      falsy when falsy in [nil, false] ->
        nil

      # Back where it was drawn: no status was asked for. A waiting card is
      # drawn in Blocked whatever its status, and this drop must not turn
      # that into a "blocked" status (QA B-275, U-011).
      ^drawn_in ->
        nil

      key ->
        # Dropping a card on a column IS setting its status; the store commit
        # reclassifies the board and the card lands in its new column from
        # the same snapshot every other pane sees. Done on a parent with open
        # subtasks asks first, and Cancel leaves the card where it was (Q-023).
        Commands.run(Commands.set_status(state.todos.all, uuid, status_for(key)))
        key
    end
  end

  defp column_key_of(%{todos: %{board: board}}, uuid) do
    Enum.find_value(board, fn {key, _title, items} ->
      if Enum.any?(items, &(&1.uuid == uuid)), do: key
    end)
  end

  defp column_key_at(%{todos: %{board: board}, frame: frame}, x) do
    count = max(length(board), 1)
    index = trunc(x / (frame.size.width / count))

    case Enum.at(board, index) do
      {key, _title, _items} -> key
      nil -> nil
    end
  end

  defp within?(%{frame: frame}, {x, y}) do
    x >= 0 and x <= frame.size.width and y >= 0 and y <= frame.size.height
  end

  defp modal?(%{view: view}), do: Map.get(view, :dialog) != nil

  # The uuid of the card drawn under a point, or nil: the header strip is
  # drawn over the cards, and the gaps and a column's empty foot are no card.
  defp card_at(%{todos: %{board: board}, frame: frame} = state, {x, y}) do
    header_h = Theme.height(:column_header)
    card_h = Theme.height(:card)
    column_width = frame.size.width / max(length(board), 1)
    index = trunc(x / column_width)
    left = x - index * column_width

    with {key, _title, items} <- Enum.at(board, index),
         true <- y > header_h,
         true <-
           left >= Theme.space(:xs) and
             left <= column_width - 2 - Theme.space(:sm) + Theme.space(:xs) do
      top = y - header_h - Theme.space(:xs) + Map.get(state.scroll, key, 0.0)
      slot = trunc(top / (card_h + @card_gap))

      case top >= 0 and top - slot * (card_h + @card_gap) <= card_h and Enum.at(items, slot) do
        %{uuid: uuid} -> uuid
        _none -> nil
      end
    else
      _off_card -> nil
    end
  end

  # A snapshot that moves the lit card (another column, another slot, its
  # column scrolled) drops the hover, or the fill rides away from the
  # pointer (the list's QA B-248).
  defp keep_hover(%{hover: nil} = state, _old), do: state

  defp keep_hover(%{hover: uuid} = state, old) do
    case card_slot(state.todos.board, uuid) do
      {key, _index} = slot ->
        if slot == card_slot(old.todos.board, uuid) and
             Map.get(state.scroll, key, 0.0) == Map.get(old.scroll, key, 0.0),
           do: state,
           else: %{state | hover: nil}

      nil ->
        %{state | hover: nil}
    end
  end

  # ── column scrolling ──────────────────────────────────────────────────────

  defp clamp_all(state) do
    Map.new(state.todos.board, fn {key, _title, items} ->
      {key, clamp_offset_for(items, state.frame, Map.get(state.scroll, key, 0.0))}
    end)
  end

  # The scroll map with the cursor's column moved just enough to show its
  # card whole, below the header; unchanged when it shows already, or when
  # the cursor isn't on the board.
  defp show_cursor(%{todos: todos} = state),
    do: show_slot(state, card_slot(todos.board, todos.cursor))

  # A dropped card lands where its new column's order puts it, perhaps
  # scrolled out of view, so that column moves to show it, as it does for
  # the cursor (QA B-302). A cancelled or refused drop never lands there;
  # the next press forgets it.
  defp show_landing(%{landing: {uuid, key}, todos: todos} = state) do
    case card_slot(todos.board, uuid) do
      {^key, _index} = slot -> %{state | scroll: show_slot(state, slot), landing: nil}
      _not_yet -> state
    end
  end

  defp show_landing(state), do: state

  # The scroll map with a card's column moved just enough to show it whole;
  # unchanged when the card isn't on the board.
  defp show_slot(state, nil), do: state.scroll

  defp show_slot(%{frame: frame} = state, {key, index}) do
    header_h = Theme.height(:column_header)
    top = Theme.space(:xs) + index * (Theme.height(:card) + @card_gap)
    bottom = top + Theme.height(:card) + @card_gap
    offset = Map.get(state.scroll, key, 0.0)

    wanted =
      cond do
        top - offset < 0 ->
          top - Theme.space(:xs)

        bottom - offset > frame.size.height - header_h ->
          bottom - (frame.size.height - header_h)

        true ->
          offset
      end

    Map.put(state.scroll, key, clamp_offset(state, key, wanted))
  end

  defp card_slot(_board, nil), do: nil

  defp card_slot(board, uuid) do
    Enum.find_value(board, fn {key, _title, items} ->
      case Enum.find_index(items, &(&1.uuid == uuid)) do
        nil -> nil
        index -> {key, index}
      end
    end)
  end

  defp clamp_offset(state, key, wanted) do
    {_key, _title, items} = Enum.find(state.todos.board, fn {k, _t, _i} -> k == key end)
    clamp_offset_for(items, state.frame, wanted)
  end

  defp clamp_offset_for(items, frame, wanted) do
    card_h = Theme.height(:card)
    header_h = Theme.height(:column_header)
    content = Theme.space(:xs) + length(items) * (card_h + @card_gap)
    max_offset = max(content - (frame.size.height - header_h), 0)

    wanted |> max(0.0) |> min(max_offset * 1.0)
  end

  defp schedule_drag_draw(scene) do
    send(self(), :draw_drag)
    assign(scene, drag_draw_pending?: true)
  end

  defp rerender(scene, state) do
    graph = render(state)
    scene |> assign(state: state, graph: graph) |> push_graph(graph)
  end

  # With no memex open (a hosted TodoMe after Merlinex's Close Memex) there
  # is no board: five "empty" columns read as a memex with no TODOs, so the
  # Board says what the List says (Merlinex M-399 F-315).
  defp render(%{frame: frame, todos: %{memex?: false} = todos}) do
    frame
    |> base_graph()
    |> Scenic.Primitives.rect(frame.size.box, fill: Theme.color(:surface))
    |> TodoListPane.draw_empty_text(frame, todos)
  end

  defp render(%{frame: frame, todos: todos, view: view} = state) do
    columns = todos.board
    count = max(length(columns), 1)
    column_width = frame.size.width / count
    # Every card's subtask pill from one pass over the TODOs, not one per card.
    progress = TodoMe.Core.Subtasks.progress_by_parent(todos.all)

    columns
    |> Enum.with_index()
    |> Enum.reduce(base_graph(frame), fn {{key, title, items}, index}, graph ->
      column_frame =
        Widgex.Frame.new(%{
          pin: {index * column_width, 0},
          size: {column_width - 2, frame.size.height}
        })

      graph
      |> column(column_frame, key, title, items, todos, view, progress, state)
      |> drop_target(state, key, column_frame)
    end)
    |> ghost(state, column_width)
  end

  # While a drag is live, the column under the cursor says it will accept the
  # drop. Drawn per-column, after the column, inside nothing — so it sits on
  # top of that column and under the ghost.
  defp drop_target(graph, %{drag: %{dragging?: true, at: {x, _y}}} = state, key, frame) do
    if column_key_at(state, x) == key do
      Scenic.Primitives.rect(graph, frame.size.box,
        stroke: {2, Theme.color(:accent)},
        translate: frame.pin.point
      )
    else
      graph
    end
  end

  defp drop_target(graph, _state, _key, _frame), do: graph

  # The dragged card, following the cursor. Drawn last, so it rides over
  # every column, and offset a little so the pointer is visibly *holding* it
  # rather than hiding under it. Drawn at the origin and translated: near the
  # pane's left or top edge that offset is negative, which a `Widgex.Frame`
  # pin refuses, and the board crashed mid-drag (QA B-239).
  defp ghost(graph, %{drag: %{dragging?: true, uuid: uuid, at: {x, y}}} = state, column_width) do
    case Enum.find(state.todos.all, &(&1.uuid == uuid)) do
      nil ->
        graph

      todo ->
        Scenic.Primitives.group(
          graph,
          fn g ->
            TodoCard.draw(g, %{
              tidbit: todo,
              variant: :card,
              selected?: false,
              cursor?: false,
              hover?: true,
              frame:
                Widgex.Frame.new(%{
                  pin: {0, 0},
                  size: {column_width - Theme.space(:sm), Theme.height(:card)}
                })
            })
          end,
          translate: {x - column_width / 4, y - Theme.height(:card) / 2}
        )
    end
  end

  defp ghost(graph, _state, _column_width), do: graph

  defp base_graph(frame) do
    Scenic.Primitives.rect(Graph.build(), frame.size.box, fill: Theme.color(:chrome))
  end

  defp column(graph, frame, key, title, items, todos, view, progress, state) do
    header_h = Theme.height(:column_header)

    Scenic.Primitives.group(
      graph,
      fn g ->
        g
        |> Scenic.Primitives.rect(frame.size.box, fill: Theme.color(:surface))
        # The scroll moves a *group*, never the cards' own frames: a
        # `Widgex.Frame` refuses a negative pin (`Coordinates.new/1` guards
        # `x >= 0 and y >= 0`), so pinning a card above the fold crashes the
        # pane — which then restarts with its scroll forgotten, an effect
        # that presents as "the wheel only ever moves one step". The list
        # pane's `scrollable_group` works this way for the same reason.
        |> Scenic.Primitives.group(
          fn cards_g ->
            cards(cards_g, items, frame, header_h, todos, view, progress, state)
          end,
          translate: {0, -Map.get(state.scroll, key, 0.0)}
        )
        # The header is drawn over the cards, so a scrolled column keeps its
        # title and count, and its strip takes the presses that would
        # otherwise open a card hidden under it: Scenic hit-tests the last
        # primitive drawn first, and only those with `input:` (QA B-235).
        |> Scenic.Primitives.rect({frame.size.width, header_h},
          fill: Theme.color(:surface_raised),
          id: {:column_header, key},
          input: :cursor_button
        )
        |> Scenic.Primitives.rect({frame.size.width, 2},
          fill: Theme.status_color(status_for(key))
        )
        |> Scenic.Primitives.text(header_label(title, length(items), frame.size.width),
          font: Theme.font_name(),
          font_size: Theme.font_size(:label),
          fill: Theme.color(:text),
          translate: {Theme.space(:sm), header_h - 9}
        )
        |> empty_column(items, empty_label(todos), frame, header_h)
      end,
      translate: frame.pin.point,
      scissor: frame.size.box
    )
  end

  # "Title  count", the title shortened so a narrow column (≈95 px in a
  # 1000 px window with the pane open) keeps its count (QA B-233).
  defp header_label(title, count, width) do
    size = Theme.font_size(:label)
    %{metrics: metrics} = Theme.font(size)
    count = "  #{count}"
    room = width - 2 * Theme.space(:sm) - FontMetrics.width(count, size, metrics)

    case room > 0 && FontMetrics.shorten(title, room, size, metrics, terminator: "…") do
      # A cut at a space read "In …", a gap before the "…" (QA B-241, B-300).
      short when is_binary(short) ->
        String.trim_leading(String.replace(short, ~r/\s+…$/u, "…") <> count)

      _no_room ->
        String.trim_leading(count)
    end
  end

  defp cards(graph, items, frame, header_h, todos, view, progress, %{hover: hover, drag: drag}) do
    card_h = Theme.height(:card)
    width = frame.size.width - Theme.space(:sm)
    dragged = if drag && drag.dragging?, do: drag.uuid

    items
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {todo, index}, acc ->
      # The dragged card keeps its slot — the ghost is the thing that moves —
      # but drops its highlights so the eye follows the ghost.
      y = header_h + Theme.space(:xs) + index * (card_h + @card_gap)

      TodoCard.draw(acc, %{
        tidbit: todo,
        variant: :card,
        selected?: todo.uuid == view.selected_uuid and todo.uuid != dragged,
        cursor?: todo.uuid == todos.cursor and todo.uuid != dragged,
        hover?: todo.uuid == hover,
        subtask_progress: Map.get(progress, todo.uuid),
        waiting: Map.get(todos.waiting, todo.uuid),
        frame:
          Widgex.Frame.new(%{
            pin: {Theme.space(:xs), y},
            size: {width, card_h}
          })
      })
    end)
  end

  # An empty column says so rather than being a blank rectangle that could
  # equally mean "still loading".
  # While a search narrows the board (M-397, T-143), an empty column has
  # TODOs the search left out: it says "none match", not "empty".
  defp empty_label(%{search: ""}), do: "empty"
  defp empty_label(_todos), do: "none match"

  defp empty_column(graph, [], label, frame, header_h) do
    Scenic.Primitives.text(graph, label,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      text_align: :center,
      translate: {frame.size.width / 2, header_h + 32}
    )
  end

  defp empty_column(graph, _items, _label, _frame, _header_h), do: graph

  defp status_for(:untriaged), do: nil
  defp status_for(key), do: Atom.to_string(key)

  @doc false
  # Exposed for the pane's own tests: which column a uuid is in.
  def column_of(todos, uuid), do: Cursor.column_of(uuid, todos.board)

  # The second press of a double-click: within `@double_click_ms` of the last,
  # on the same TODO or at the same point, whatever is under it now.
  defp second_press?({last_uuid, {lx, ly}, at}, uuid, {x, y}, now),
    do:
      now - at < @double_click_ms and
        (last_uuid == uuid or (abs(x - lx) <= 4 and abs(y - ly) <= 4))

  defp second_press?(_no_recent_press, _uuid, _coords, _now), do: false
end
