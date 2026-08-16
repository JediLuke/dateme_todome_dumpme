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
  alias TodoMe.GUI.Theme
  alias TodoMe.GUI.Widgets.TodoCard
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @card_gap 6

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "KanbanPane needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    state = %{
      frame: frame,
      todos: Scenic.PubSub.get(Sources.todos()) || TodoStore.initial(),
      view: Scenic.PubSub.get(Sources.view()) || %{selected_uuid: nil},
      hover: nil
    }

    graph = render(state)
    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)

    Scenic.PubSub.subscribe(Sources.todos())
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _ts}}, scene),
    do: {:noreply, rerender(scene, %{scene.assigns.state | todos: todos})}

  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene),
    do: {:noreply, rerender(scene, %{scene.assigns.state | view: view})}

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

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

  def handle_put(_other, scene), do: {:noreply, scene}

  @impl GenServer
  def handle_cast({:focus, _id}, scene), do: {:noreply, scene}
  def handle_cast(_message, scene), do: {:noreply, scene}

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
    TodoStore.set_cursor(uuid)
    ViewStore.open_details(uuid)
    {:noreply, scene}
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  defp rerender(scene, state) do
    graph = render(state)
    scene |> assign(state: state, graph: graph) |> push_graph(graph)
  end

  defp render(%{frame: frame, todos: todos, view: view} = state) do
    columns = todos.board
    count = max(length(columns), 1)
    column_width = frame.size.width / count

    columns
    |> Enum.with_index()
    |> Enum.reduce(base_graph(frame), fn {{key, title, items}, index}, graph ->
      column_frame =
        Widgex.Frame.new(%{
          pin: {index * column_width, 0},
          size: {column_width - 2, frame.size.height}
        })

      column(graph, column_frame, key, title, items, todos, view, state.hover)
    end)
  end

  defp base_graph(frame) do
    Scenic.Primitives.rect(Graph.build(), frame.size.box, fill: Theme.color(:chrome))
  end

  defp column(graph, frame, key, title, items, todos, view, hover) do
    header_h = Theme.height(:column_header)

    Scenic.Primitives.group(
      graph,
      fn g ->
        g
        |> Scenic.Primitives.rect(frame.size.box, fill: Theme.color(:surface))
        |> Scenic.Primitives.rect({frame.size.width, header_h},
          fill: Theme.color(:surface_raised)
        )
        |> Scenic.Primitives.rect({frame.size.width, 2},
          fill: Theme.status_color(status_for(key))
        )
        |> Scenic.Primitives.text("#{title}  #{length(items)}",
          font: Theme.font_name(),
          font_size: Theme.font_size(:label),
          fill: Theme.color(:text),
          translate: {Theme.space(:sm), header_h - 9}
        )
        |> cards(items, frame, header_h, todos, view, hover)
        |> empty_column(items, frame, header_h)
      end,
      translate: frame.pin.point,
      scissor: frame.size.box
    )
  end

  defp cards(graph, items, frame, header_h, todos, view, hover) do
    card_h = Theme.height(:card)
    width = frame.size.width - Theme.space(:sm)

    items
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {todo, index}, acc ->
      TodoCard.draw(acc, %{
        tidbit: todo,
        variant: :card,
        selected?: todo.uuid == view.selected_uuid,
        cursor?: todo.uuid == todos.cursor,
        hover?: todo.uuid == hover,
        frame:
          Widgex.Frame.new(%{
            pin: {Theme.space(:xs), header_h + Theme.space(:xs) + index * (card_h + @card_gap)},
            size: {width, card_h}
          })
      })
    end)
  end

  # An empty column says so rather than being a blank rectangle that could
  # equally mean "still loading".
  defp empty_column(graph, [], frame, header_h) do
    Scenic.Primitives.text(graph, "empty",
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      text_align: :center,
      translate: {frame.size.width / 2, header_h + 32}
    )
  end

  defp empty_column(graph, _items, _frame, _header_h), do: graph

  defp status_for(:untriaged), do: nil
  defp status_for(key), do: Atom.to_string(key)

  @doc false
  # Exposed for the pane's own tests: which column a uuid is in.
  def column_of(todos, uuid), do: Cursor.column_of(uuid, todos.board)
end
