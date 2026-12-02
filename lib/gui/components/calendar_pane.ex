defmodule TodoMe.GUI.Components.CalendarPane do
  @moduledoc """
  The month view — TodoMe embedding calendex, its first host.

  The pane owns what a host owns and nothing more: which month is showing and
  which day is selected (component-local, like every pane's view state), and
  what a click means. The grid arithmetic, the entry extraction across both
  date spellings, and the drawing all belong to calendex — this file never
  computes a week.

  Entries come from `Calendex.entries/1` of `calendar_todos/1`: `all`, not
  `visible`, for the same reason the board uses it: a calendar filtered by the
  list's Filter box would show a month with holes in it. A search narrows it,
  as it narrows the board (Merlinex M-397 part 2, T-143): the month then marks
  only the days of the TODOs the search matches. Because calendex reads *both* date
  spellings (meta and ISO tags), a TODO dated by any client in the
  constellation lands on this calendar without TodoMe knowing how it was
  spelled.

  Clicking a day selects it and lists its entries in the panel beside the
  grid; clicking an entry opens it in the details pane, the same
  cursor-plus-details gesture as clicking a row in the list. The panel's
  button opens the New TODO dialog with that day as the due date — the way
  to put something ON a day, which the month view had no gesture for
  (hand-QA, 2026-09-28).

  The grid fills the pane's height: `MonthPane.cell_height_for/1` turns the
  room available into a cell height, and the grid takes the width left over
  once the day panel has its column on the right. A month drawn as a
  380-pixel thumbnail in the corner of a full-screen window was the first
  thing hand-QA complained about.
  """

  use Scenic.Component

  alias Calendex.Core.{Entry, Grid}
  alias Calendex.GUI.MonthPane
  alias Scenic.Graph
  alias TodoMe.GUI.{LatestSnapshot, Theme}
  alias TodoMe.GUI.Components.TodoListPane
  alias TodoMe.GUI.Widgets.Button
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @min_grid_width 380
  @panel_width 320
  # A frame too narrow for both at full size (the details pane open in a
  # window under ~1520 px) narrows the panel to this, then the grid.
  @min_panel_width 200
  @min_cell_grid 140
  @entry_row_h 28
  # The day panel's rows, from the pane's top padding: the heading, the
  # add button under it, then the entries. Fixed so a spex can find them.
  @heading_y 15
  @add_button_y 28
  @entries_y 70
  # The "N earlier / + N more" line under the rows when a day has more
  # entries than fit (QA B-309).
  @pager_h 22

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "CalendarPane needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    todos = Scenic.PubSub.get(Sources.todos()) || TodoStore.initial()
    # Today is the store's, reckoned in the chosen zone — never the UTC clock.
    today = todos.today

    state = %{
      frame: frame,
      todos: todos,
      today: today,
      grid: Grid.for_month(today, today),
      selected_day: today,
      # The first day-panel row shown, when the day's entries run past it.
      entry_offset: 0,
      modal?: modal?(Scenic.PubSub.get(Sources.view()))
    }

    graph = render(state)
    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)
    Scenic.PubSub.subscribe(Sources.todos())
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _ts}}, scene) do
    # The month is rebuilt per snapshot, as the list's rows were (QA F-005).
    todos = LatestSnapshot.latest(todos)
    state = %{scene.assigns.state | todos: todos}

    # A new "today" (a zone change, or midnight) recentres the month on it:
    # the day the person is in is the day the calendar should open on.
    state =
      if todos.today != state.today and todos.today != nil,
        do: %{
          state
          | today: todos.today,
            grid: Grid.for_month(todos.today, todos.today),
            selected_day: todos.today,
            entry_offset: 0
        },
        else: state

    {:noreply, rerender(scene, state)}
  end

  # Only whether a modal is up: nothing the pane draws comes from the view.
  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene),
    do: {:noreply, assign(scene, state: %{scene.assigns.state | modal?: modal?(view)})}

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  @impl Scenic.Scene
  def handle_put({:update_frame, frame}, scene),
    do: {:noreply, rerender(scene, %{scene.assigns.state | frame: frame})}

  # A theme switch rebuilds the calendar from nothing (T-177 part 4): the
  # month shown, the day picked and the day panel's first row go to the root
  # first and come back here, so a switch changes colour only (shell spec
  # §4). A carry from another today is dropped: a new today recentres the
  # month, as a zone change does above.
  def handle_put({:theme_carry, {:calendar, %{today: today} = carry}}, scene) do
    state = scene.assigns.state

    if today == state.today do
      %{grid: grid, selected_day: selected_day, entry_offset: entry_offset} = carry

      {:noreply,
       rerender(scene, %{
         state
         | grid: grid,
           selected_day: selected_day,
           entry_offset: entry_offset
       })}
    else
      {:noreply, scene}
    end
  end

  def handle_put(_other, scene), do: {:noreply, scene}

  @impl GenServer
  def handle_call(:theme_carry, _from, scene) do
    carry = Map.take(scene.assigns.state, [:today, :grid, :selected_day, :entry_offset])
    {:reply, {:calendar, carry}, scene}
  end

  @impl GenServer
  def handle_cast(_message, scene), do: {:noreply, scene}

  # ── input: three ids from the month pane, one of our own ──────────────────

  @impl Scenic.Scene
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, {:cal_day, date}, scene) do
    {:noreply, rerender(scene, %{scene.assigns.state | selected_day: date, entry_offset: 0})}
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, {:cal_prev, _month}, scene) do
    state = scene.assigns.state
    {:noreply, rerender(scene, %{state | grid: Grid.prev_month(state.grid, state.today)})}
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, {:cal_next, _month}, scene) do
    state = scene.assigns.state
    {:noreply, rerender(scene, %{state | grid: Grid.next_month(state.grid, state.today)})}
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, {:cal_entry, uuid}, scene) do
    unless ViewStore.switch_refused?(uuid), do: TodoStore.set_cursor(uuid)
    ViewStore.open_details(uuid)
    {:noreply, scene}
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :cal_add_todo, scene) do
    ViewStore.open_new_todo(%{due_date: scene.assigns.state.selected_day})
    {:noreply, scene}
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :cal_entries_more, scene),
    do: {:noreply, page_entries(scene, &(&1 + &2))}

  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, :cal_entries_less, scene),
    do: {:noreply, page_entries(scene, &(&1 - &2))}

  # Scenic's wheel is positive-up: down shows later rows, a row a notch, as
  # the details pane's Subtasks list does (a fraction still moves one). The
  # dialog's scrim takes presses but not the wheel, so a modal is checked
  # here, as the list does (QA B-089).
  def handle_input({:cursor_scroll, {{_dx, dy}, _coords}}, :cal_entries_wheel, scene)
      when dy != 0 do
    step = if abs(dy) < 1, do: if(dy > 0, do: -1, else: 1), else: -round(dy)

    if scene.assigns.state.modal?,
      do: {:noreply, scene},
      else: {:noreply, page_entries(scene, fn offset, _rows -> offset + step end)}
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  # ── rendering ─────────────────────────────────────────────────────────────

  defp rerender(scene, state) do
    graph = render(state)
    scene |> assign(state: state, graph: graph) |> push_graph(graph)
  end

  # `move` gets the offset and the rows shown, and returns the new offset.
  defp page_entries(scene, move) do
    state = scene.assigns.state
    count = state |> day_entries() |> length()
    rows = shown_rows(layout(state.frame), state.frame, count)
    offset = entry_offset(count, rows, move.(entry_offset(count, rows, state.entry_offset), rows))

    if offset == state.entry_offset,
      do: scene,
      else: rerender(scene, %{state | entry_offset: offset})
  end

  defp day_entries(state) do
    state.todos
    |> calendar_todos()
    |> Calendex.entries()
    |> Entry.by_date()
    |> Map.get(state.selected_day, [])
  end

  # How many rows the panel shows: all of them when they fit above the
  # pane's foot, else as many as fit with the pager line under them. Drawn
  # uncapped, a day of 40 listed 28 and the rest ran under the status bar
  # (QA B-309).
  defp shown_rows(layout, frame, count) do
    room = frame.size.height - layout.pad - (layout.pad + @entries_y) + 4

    if count * @entry_row_h <= room,
      do: count,
      else: max(div(room - @pager_h, @entry_row_h), 1)
  end

  @doc """
  The TODOs the month marks: every one without a search, and only the
  search's matches while there is one (Merlinex M-397 part 2), the same set
  the board draws. The store files every match into exactly one board column
  (`TodoStore.board_todos/2`), so the board's cards are the matches; the
  pane cannot run the query itself (a `random:` sample takes the store's
  seed). The Filter box narrows neither (Q-031 A).

  The board says which TODOs match; `all` says their order. A search narrows
  the month, it does not re-sort it: taken as the board lists them (by
  column, each newest first), a day's TODOs flipped order whenever the query
  started or stopped matching them all (Merlinex M-418, F-333).
  """
  def calendar_todos(%{search: "", all: all}), do: all

  def calendar_todos(%{all: all, board: board}) do
    matches =
      board
      |> Enum.flat_map(fn {_key, _title, todos} -> todos end)
      |> MapSet.new(& &1.uuid)

    Enum.filter(all, &MapSet.member?(matches, &1.uuid))
  end

  defp modal?(view), do: is_map(view) and Map.get(view, :dialog) != nil

  # The first row shown, kept so the window is always full.
  defp entry_offset(count, rows, offset), do: offset |> min(count - rows) |> max(0)

  defp render(%{frame: %{size: %{width: width}}}) when width <= 0, do: Graph.build()

  defp render(state) do
    layout = layout(state.frame)
    marks = state.todos |> calendar_todos() |> Calendex.entries() |> Entry.by_date()

    Graph.build()
    |> Scenic.Primitives.rect(state.frame.size.box, fill: Theme.color(:surface))
    |> MonthPane.draw(
      grid: state.grid,
      marks: marks,
      selected: state.selected_day,
      at: {layout.pad, layout.pad},
      width: layout.grid_width,
      cell_height: layout.cell_height,
      id_prefix: :cal,
      font: Theme.font_name(),
      colors: month_colors()
    )
    |> day_panel(state, marks, layout)
  end

  @doc """
  The colours `MonthPane` draws the month in, from the mode in force. Today's
  cell is filled with `:selected`, a tint both modes keep readable: the day
  number (`:text`), the TODO count (`:text_muted`) and the mark's dot
  (`:warning`) all sit on it, and `Theme.text_pairs/0` and `mark_pairs/0`
  hold each of those to its floor on `:selected`. (It was done's green, which
  the count's grey could hardly be read on: Merlinex M-419, F-334.)
  """
  def month_colors do
    %{
      text: Theme.color(:text),
      text_muted: Theme.color(:text_muted),
      surface: Theme.color(:surface),
      cell: Theme.color(:surface_raised),
      cell_out: Theme.color(:panel),
      today: Theme.color(:selected),
      mark: Theme.color(:warning),
      border: Theme.color(:border)
    }
  end

  # The geometry, in one place: the spex (`24_calendar_spex`) mirrors this
  # arithmetic on purpose, so a change here that moves the cells without
  # moving the spex fails loudly rather than silently passing.
  #
  # Both fit inside the frame: with the grid kept at 380 px and the panel at
  # 320, a frame under 760 px ran the panel on under the details pane, and
  # its hidden button and rows still took presses there (QA B-308). So the
  # panel gives way first, down to 200 px, then the grid.
  defp layout(frame) do
    pad = Theme.space(:lg)
    gap = Theme.space(:lg)
    room = frame.size.width - 2 * pad - gap
    panel_width = (room - @min_grid_width) |> min(@panel_width) |> max(@min_panel_width)
    grid_width = max(room - panel_width, @min_cell_grid)

    %{
      pad: pad,
      grid_width: grid_width,
      cell_height: MonthPane.cell_height_for(frame.size.height - 2 * pad),
      panel_x: pad + grid_width + gap,
      panel_width: panel_width
    }
  end

  defp day_panel(graph, state, marks, layout) do
    %{pad: pad, panel_x: x, panel_width: width} = layout
    # One entry per TODO per day is `Entry.by_date/1`'s promise, so the dot
    # count on the cell and the rows here can never disagree.
    entries = Map.get(marks, state.selected_day, [])
    rows = shown_rows(layout, state.frame, length(entries))
    offset = entry_offset(length(entries), rows, state.entry_offset)

    graph
    # Level with the month title in the grid's header row.
    |> Scenic.Primitives.text(Calendar.strftime(state.selected_day, "%A, %B %-d"),
      font: Theme.font_name(),
      font_size: Theme.font_size(:label),
      fill: Theme.color(:text),
      translate: {x, pad + @heading_y}
    )
    |> Button.draw(
      id: :cal_add_todo,
      label: "+ TODO on this day",
      at: {x, pad + @add_button_y},
      width: width,
      height: 28,
      variant: add_variant(state.todos)
    )
    |> entries_wheel(length(entries) > rows, x, width, pad + @entries_y, rows)
    |> entries_list(
      state.todos,
      entries |> Enum.drop(offset) |> Enum.take(rows),
      x,
      width,
      pad + @entries_y
    )
    |> entries_pager(length(entries), offset, rows, {x, width}, pad + @entries_y)
  end

  # Muted with no memex open, as the tools bar's + New TODO: its press only
  # says "No memex is open" (Merlinex M-399 F-315).
  @doc false
  def add_variant(%{memex?: true}), do: :default
  def add_variant(%{memex?: false}), do: :disabled

  # Behind the rows and the pager, when there is more than one window. Only
  # `:cursor_scroll`, so presses still reach the rows drawn over it.
  defp entries_wheel(graph, false, _x, _width, _top, _rows), do: graph

  defp entries_wheel(graph, true, x, width, top, rows) do
    Scenic.Primitives.rect(graph, {width, rows * @entry_row_h + @pager_h},
      id: :cal_entries_wheel,
      fill: :clear,
      input: [:cursor_scroll],
      translate: {x, top}
    )
  end

  # Under the rows: "N earlier" pages back and "+ N more" forward, as the
  # details pane's Subtasks pager reads (QA B-108). Each is a rect with the
  # id, as text alone is never hit-tested.
  # "+ N more" sits at the panel's right, so the two never meet in a
  # narrowed panel.
  defp entries_pager(graph, count, offset, rows, {x, width}, top) do
    y = top + rows * @entry_row_h
    below = count - offset - rows

    graph
    |> pager_link(:cal_entries_less, offset > 0, "#{offset} earlier", x + 8, y)
    |> pager_link(:cal_entries_more, below > 0, "+ #{below} more", x + width - 88, y)
  end

  defp pager_link(graph, _id, false, _label, _x, _y), do: graph

  defp pager_link(graph, id, true, label, x, y) do
    graph
    |> Scenic.Primitives.rect({88, @pager_h - 4},
      id: id,
      fill: Theme.color(:surface),
      input: [:cursor_button],
      translate: {x - 4, y}
    )
    |> Scenic.Primitives.text(label,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:accent),
      translate: {x, y + 13}
    )
  end

  # With no memex open the day is not empty, there is no memex to look in:
  # the List's two lines, small (Merlinex M-399 F-315).
  defp entries_list(graph, %{memex?: false} = todos, [], x, width, top) do
    {headline, hint} = TodoListPane.empty_text(todos, width)

    graph
    |> Scenic.Primitives.text(headline,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {x, top + 18}
    )
    |> Scenic.Primitives.text(hint,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {x, top + 36}
    )
  end

  defp entries_list(graph, _todos, [], x, _width, top) do
    Scenic.Primitives.text(graph, "nothing on this day",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {x, top + 18}
    )
  end

  defp entries_list(graph, _todos, entries, x, width, top) do
    entries
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {entry, index}, acc ->
      y = top + index * @entry_row_h
      kind = kind_label(entry.kind)

      acc
      |> Scenic.Primitives.rect({width, @entry_row_h - 4},
        id: {:cal_entry, entry.id},
        fill: Theme.color(:surface_raised),
        input: [:cursor_button],
        translate: {x, y}
      )
      |> Scenic.Primitives.text(entry_label(entry.label, width - 24 - small_width(kind)),
        font: Theme.font_name(),
        font_size: Theme.font_size(:small),
        fill: Theme.color(:text),
        translate: {x + 8, y + 16}
      )
      |> Scenic.Primitives.text(kind,
        font: Theme.font_name(),
        font_size: Theme.font_size(:small),
        fill: Theme.color(:text_muted),
        text_align: :right,
        translate: {x + width - 8, y + 16}
      )
    end)
  end

  # Cut with a "…" to the room left of the row's kind (8 px in, 8 px gap,
  # 8 px before the edge): drawn whole, a long title ran over "due" and out
  # past the panel (QA B-307).
  defp entry_label(label, room) when room > 0 do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)

    case FontMetrics.shorten(label, room, size, metrics, terminator: "…") do
      ^label -> label
      # A cut at a space read "Pay …" (QA B-241).
      shortened when is_binary(shortened) -> String.replace(shortened, ~r/\s+…$/u, "…")
      _unmeasurable -> label
    end
  end

  defp entry_label(label, _room), do: String.slice(label, 0, 1) <> "…"

  defp small_width(text) do
    size = Theme.font_size(:small)
    %{metrics: metrics} = Theme.font(size)
    FontMetrics.width(text, size, metrics)
  end

  defp kind_label(:due), do: "due"
  defp kind_label(:planned), do: "planned"
  defp kind_label(:tagged), do: "tagged"
  defp kind_label(_other), do: ""
end
