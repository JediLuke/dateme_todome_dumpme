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
  """

  use Scenic.Component
  use Widgex.Scrollable, direction: :vertical

  alias Scenic.Graph
  alias TodoMe.Core.Cursor
  alias TodoMe.GUI.Theme
  alias TodoMe.GUI.Widgets.TodoCard
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @row_gap 4

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "TodoListPane needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    state = %{
      frame: frame,
      todos: Scenic.PubSub.get(Sources.todos()) || TodoStore.initial(),
      view: Scenic.PubSub.get(Sources.view()) || %{selected_uuid: nil},
      scroll: {0, 0},
      turbo?: false,
      hover: nil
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
    state = %{state | scroll: clamp_scroll(state)}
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

    if frame.size == scene.assigns.state.frame.size,
      do: {:noreply, assign(scene, state: state)},
      else: {:noreply, rerender(scene, state)}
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

  def handle_input({:cursor_scroll, {{_dx, dy}, _coords}}, _context, scene) do
    state = scene.assigns.state
    speed = if state.turbo?, do: 100, else: 30
    {x, y} = state.scroll
    scrolled = {x, clamp_offset(state, y + speed * dy)}

    if scrolled == state.scroll do
      {:noreply, scene}
    else
      {:noreply, rerender(scene, %{state | scroll: scrolled})}
    end
  end

  def handle_input({:cursor_pos, coords}, _context, scene) do
    hover = row_at(scene.assigns.state, coords)

    if hover == scene.assigns.state.hover do
      {:noreply, scene}
    else
      {:noreply, rerender(scene, %{scene.assigns.state | hover: hover})}
    end
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  # ── scrolling ─────────────────────────────────────────────────────────────

  defp row_height, do: Theme.height(:row) + @row_gap

  defp content_height(state), do: length(state.todos.visible) * row_height()

  defp clamp_offset(state, offset) do
    max_scroll = max(content_height(state) - state.frame.size.height, 0)
    offset |> min(0) |> max(-max_scroll)
  end

  defp clamp_scroll(state) do
    {x, y} = state.scroll
    {x, clamp_offset(state, y)}
  end

  # Keeps the keyboard cursor on screen. Without this, holding `j` walks the
  # highlight off the bottom and the list looks frozen.
  defp ensure_cursor_visible(scene) do
    state = scene.assigns.state

    case Cursor.index_of(state.todos.visible, state.todos.cursor) do
      nil ->
        scene

      index ->
        {x, y} = state.scroll
        row_top = index * row_height()
        row_bottom = row_top + row_height()
        viewport = state.frame.size.height

        cond do
          row_top + y < 0 ->
            rerender(scene, %{state | scroll: {x, -row_top}})

          row_bottom + y > viewport ->
            rerender(scene, %{state | scroll: {x, viewport - row_bottom}})

          true ->
            scene
        end
    end
  end

  defp row_at(state, {_x, y}) do
    {_scroll_x, scroll_y} = state.scroll
    local_y = y - state.frame.pin.y - scroll_y
    index = floor(local_y / row_height())

    case Enum.at(state.todos.visible, index) do
      nil -> nil
      todo -> if index >= 0, do: todo.uuid, else: nil
    end
  end

  # ── rendering ─────────────────────────────────────────────────────────────

  defp rerender(scene, state) do
    graph = render(state)
    scene |> assign(state: state, graph: graph) |> push_graph(graph)
  end

  defp render(%{todos: %{visible: []}} = state), do: empty_state(state)

  defp render(state) do
    {_x, scroll_y} = state.scroll

    Graph.build()
    |> Scenic.Primitives.rect(state.frame.size.box, fill: Theme.color(:surface))
    |> Scenic.Primitives.group(
      fn g -> rows(g, state) end,
      id: :rows,
      translate: {0, scroll_y},
      scissor: state.frame.size.box
    )
    |> scrollbar(state)
  end

  defp rows(graph, state) do
    width = state.frame.size.width - scrollbar_gutter(state)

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

  defp scrollbar_gutter(state) do
    if content_height(state) > state.frame.size.height, do: 10, else: 0
  end

  defp scrollbar(graph, state) do
    viewport = state.frame.size.height
    content = content_height(state)

    if content > viewport and viewport > 0 do
      {_x, scroll_y} = state.scroll
      thumb_height = max(viewport * viewport / content, 28)
      travel = viewport - thumb_height
      max_scroll = content - viewport
      thumb_y = -scroll_y / max_scroll * travel
      x = state.frame.size.width - 6

      graph
      |> Scenic.Primitives.rect({4, viewport}, fill: Theme.color(:chrome), translate: {x, 0})
      |> Scenic.Primitives.rrect({4, thumb_height, 2},
        fill: Theme.color(:border),
        translate: {x, thumb_y}
      )
    else
      graph
    end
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
