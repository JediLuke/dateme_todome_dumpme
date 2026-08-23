defmodule TodoMe.GUI.Components.TodoListPane do
  @moduledoc """
  The scrolling list of TODOs.

  Rows are pure primitives drawn by `TodoMe.GUI.Widgets.TodoCard`, so a
  snapshot change rebuilds this component's own graph and nothing else — no
  child processes are created or destroyed. That is what makes a full rebuild
  the cheap option here, and it is why the card stopped being a component
  (`DEEP_DIVE.md` D3/D14).

  Clicks arrive by primitive id: `{:todo_card, uuid}` opens, `{:todo_check,
  uuid}` completes. No rectangle arithmetic, and — importantly — no
  `request_input(:cursor_button)`, because the primitives already carry
  `input:` and asking for it twice delivers every click twice.

  Scrolling is `Widgex.Scrollable` — the shared component merlinex already
  standardised on — rather than an offset and a scrollbar of our own. Two
  things follow that the hand-rolled version got wrong:

  * A wheel tick is a `Graph.modify` of one translate, not a rebuild. The old
    code re-rendered every row and pushed the whole graph per tick, so on a
    long list the events arrived faster than they could be served and the list
    could not be scrolled to its end at all.
  * Clamping is `ScrollState`'s, against content and viewport it owns, so the
    end of the list is exactly reachable and no further.
  """

  use Scenic.Component
  use Widgex.Scrollable, direction: :vertical

  alias Scenic.Graph
  alias TodoMe.Core.Cursor
  alias TodoMe.GUI.Theme
  alias TodoMe.GUI.Widgets.TodoCard
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @row_gap 4
  @scroll_step 30
  @turbo_step 100

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "TodoListPane needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    todos = Scenic.PubSub.get(Sources.todos()) || TodoStore.initial()

    state = %{
      frame: frame,
      todos: todos,
      view: Scenic.PubSub.get(Sources.view()) || %{selected_uuid: nil},
      turbo?: false,
      hover: nil,
      scroll:
        frame
        |> init_scroll(content_height: length(todos.visible) * row_height())
        |> show_scrollbars()
    }

    graph = render(state)
    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)

    # Only non-positional input is requested here. Rows carry their own.
    request_input(scene, [:cursor_scroll, :cursor_pos])

    Scenic.PubSub.subscribe(Sources.todos())
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  # ── snapshots ─────────────────────────────────────────────────────────────

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _ts}}, scene) do
    state = %{scene.assigns.state | todos: todos}
    state = %{state | scroll: resize_content(state)}
    scene = rerender(scene, state)
    {:noreply, ensure_cursor_visible(scene)}
  end

  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    {:noreply, rerender(scene, %{scene.assigns.state | view: view})}
  end

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  # ── messages ──────────────────────────────────────────────────────────────

  @impl Scenic.Scene
  # A reframe that only moves the component is handled by the parent's
  # translate; rebuilding here would recreate every child widget (and kill any
  # focus one holds) for nothing. Only a size change needs new geometry.
  def handle_put({:update_frame, frame}, scene) do
    state = %{scene.assigns.state | frame: frame}

    if frame.size == scene.assigns.state.frame.size do
      {:noreply, assign(scene, state: state)}
    else
      # A shorter pane can leave the offset past the new end of the content,
      # which would draw blank space below the last row.
      state = %{state | scroll: ScrollState.update_viewport_size(state.scroll, frame)}
      state = %{state | scroll: resize_content(state)}
      {:noreply, rerender(scene, state)}
    end
  end

  def handle_put({:set_turbo, turbo?}, scene) do
    {:noreply, assign(scene, state: %{scene.assigns.state | turbo?: turbo?})}
  end

  def handle_put({:ensure_visible, _uuid}, scene), do: {:noreply, ensure_cursor_visible(scene)}
  def handle_put(_other, scene), do: {:noreply, scene}

  @impl GenServer
  def handle_cast({:focus, _id}, scene), do: {:noreply, scene}
  def handle_cast(_message, scene), do: {:noreply, scene}

  # ── input ─────────────────────────────────────────────────────────────────

  @impl Scenic.Scene
  # Scenic delivers a positional press to the primitive under the cursor; the
  # release is delivered only to a scene that captured input on the press, so
  # a row that acts on release never hears about the click. `todo_app`'s root
  # scene matches the press for the same reason. Acting on press is also what
  # a list feels like.
  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, {:todo_check, uuid}, scene) do
    TodoStore.toggle_complete(uuid)
    {:noreply, scene}
  end

  def handle_input({:cursor_button, {:btn_left, 1, _mods, _coords}}, {:todo_card, uuid}, scene) do
    # A click both moves the cursor and opens the TODO, so the keyboard picks
    # up where the mouse left off rather than from wherever it last was.
    TodoStore.set_cursor(uuid)
    ViewStore.open_details(uuid)
    {:noreply, scene}
  end

  def handle_input({:cursor_scroll, {{_dx, dy}, coords}}, _context, scene) do
    state = scene.assigns.state

    # Scenic's wheel is positive-up; ScrollState's offset is positive-down.
    scrolled =
      %{state.scroll | scroll_speed: if(state.turbo?, do: @turbo_step, else: @scroll_step)}
      |> handle_scroll(-dy)

    cond do
      not within?(state, coords) -> {:noreply, scene}
      scrolled.offset_y == state.scroll.offset_y -> {:noreply, scene}
      true -> {:noreply, scroll_to(scene, state, scrolled)}
    end
  end

  def handle_input({:cursor_pos, coords}, _context, scene) do
    state = scene.assigns.state
    hover = if within?(state, coords), do: row_at(state, coords), else: nil

    if hover == state.hover do
      {:noreply, scene}
    else
      {:noreply, rerender(scene, %{state | hover: hover})}
    end
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  # ── scrolling ─────────────────────────────────────────────────────────────

  defp row_height, do: Theme.height(:row) + @row_gap

  defp content_height(state), do: length(state.todos.visible) * row_height()

  defp resize_content(state) do
    state.scroll
    |> ScrollState.update_content_size(state.frame.size.width, content_height(state))
    |> show_scrollbars()
  end

  @doc false
  # Requested input is broadcast to every requesting scene on every pointer
  # move, converted into that scene's local coordinates but *never hit-tested*
  # (`Scenic.ViewPort.do_requested_input/3` only drops a miss for
  # `:cursor_button`). Without this check the pane highlighted a row whenever
  # the pointer moved anywhere in the window — over the details pane, over the
  # tools bar — and scrolled while the pointer was somewhere else entirely.
  defp within?(%{frame: frame}, {x, y}) do
    x >= 0 and x <= frame.size.width and y >= 0 and y <= frame.size.height
  end

  # A wheel tick moves one translate and the scrollbar thumb. Re-rendering
  # instead — which is what this component used to do — rebuilds every row in
  # the list on every tick.
  defp scroll_to(scene, state, scrolled) do
    graph =
      scene.assigns.graph
      |> update_scroll_transform(:rows, state.scroll, scrolled)
      |> update_scrollbars(state.scroll, scrolled, state.frame)

    scene
    |> assign(state: %{state | scroll: scrolled}, graph: graph)
    |> push_graph(graph)
  end

  # Keeps the keyboard cursor on screen. Without this, holding `j` walks the
  # highlight off the bottom and the list looks frozen.
  defp ensure_cursor_visible(scene) do
    state = scene.assigns.state

    case Cursor.index_of(state.todos.visible, state.todos.cursor) do
      nil ->
        scene

      index ->
        row = {0, index * row_height(), state.frame.size.width, row_height()}
        scrolled = scroll_to_show(state.scroll, row)

        if scrolled.offset_y == state.scroll.offset_y,
          do: scene,
          else: scroll_to(scene, state, scrolled)
    end
  end

  # `y` is already local to this component — the parent places it with a
  # `translate` of the same pin the frame carries — so subtracting the pin
  # again, as this used to, shifted every hover by the height of the title and
  # tools bars (108px, most of two rows).
  defp row_at(state, {_x, y}) do
    index = floor((y + state.scroll.offset_y) / row_height())

    with true <- index >= 0,
         %Memelex.TidBit{} = todo <- Enum.at(state.todos.visible, index),
         # Rows are `Theme.height(:row)` tall with `@row_gap` between them; a
         # point in the gap belongs to no row rather than to the one above.
         true <- rem_within_row?(y + state.scroll.offset_y) do
      todo.uuid
    else
      _miss -> nil
    end
  end

  defp rem_within_row?(content_y) do
    content_y - floor(content_y / row_height()) * row_height() <= Theme.height(:row)
  end

  # ── rendering ─────────────────────────────────────────────────────────────

  defp rerender(scene, state) do
    graph = render(state)
    scene |> assign(state: state, graph: graph) |> push_graph(graph)
  end

  defp render(%{todos: %{visible: []}} = state), do: empty_state(state)

  defp render(state) do
    Graph.build()
    |> Scenic.Primitives.rect(state.frame.size.box, fill: Theme.color(:surface))
    |> scrollable_group(state.scroll, state.frame, fn g -> rows(g, state) end, id: :rows)
    |> render_scrollbars(state.scroll, state.frame)
  end

  # Matches `Widgex.Scroll.ScrollRenderer`'s own inset, so rows stop where the
  # scrollbar lane begins rather than running underneath it.
  @scrollbar_inset 16

  defp rows(graph, state) do
    width =
      if ScrollState.scrollable_y?(state.scroll),
        do: state.frame.size.width - @scrollbar_inset,
        else: state.frame.size.width

    state.todos.visible
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {todo, index}, acc ->
      TodoCard.draw(acc, %{
        tidbit: todo,
        variant: :row,
        selected?: todo.uuid == state.view.selected_uuid,
        cursor?: todo.uuid == state.todos.cursor,
        hover?: todo.uuid == state.hover,
        frame:
          Widgex.Frame.new(%{
            pin: {0, index * row_height()},
            size: {width, Theme.height(:row)}
          })
      })
    end)
  end

  # The empty state says which of the two empties this is, because "no TODOs"
  # when a search is running is a different message from "no TODOs at all".
  defp empty_state(%{frame: frame, todos: todos}) do
    {headline, hint} = empty_text(todos)

    Graph.build()
    |> Scenic.Primitives.rect(frame.size.box, fill: Theme.color(:surface))
    |> Scenic.Primitives.text(headline,
      font: Theme.font_name(),
      font_size: Theme.font_size(:heading),
      fill: Theme.color(:text_muted),
      text_align: :center,
      translate: {frame.size.width / 2, frame.size.height / 3}
    )
    |> Scenic.Primitives.text(hint,
      font: Theme.font_name(),
      font_size: Theme.font_size(:label),
      fill: Theme.color(:text_muted),
      text_align: :center,
      translate: {frame.size.width / 2, frame.size.height / 3 + 28}
    )
  end

  defp empty_text(%{search: search}) when search != "" do
    {"No TODOs match \"#{search}\"", "esc or the x button clears the search"}
  end

  defp empty_text(%{all: []}), do: {"No TODOs yet", "press n to make the first one"}
  defp empty_text(_todos), do: {"Nothing in this filter", "pick another filter, or press n"}
end
