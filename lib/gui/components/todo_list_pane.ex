defmodule TodoMe.GUI.Components.TodoListPane do
  @moduledoc "Self-serving scrolling list of TODO cards."

  use Scenic.Component
  alias TodoMe.GUI.Components.TodoCard
  alias TodoMe.RadixCache.{Sources, ViewStore}

  @todo_height 60
  @window_rows 10
  @window_buffer 5

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    state = %{
      todos: Scenic.PubSub.get(Sources.todos()) || %{visible: []},
      view: Scenic.PubSub.get(Sources.view()) || %{selected_uuid: nil},
      frame: frame,
      scroll: {0, 0},
      turbo?: false,
      dropdown_mode: false
    }

    graph = render(Scenic.Graph.build(), state)

    scene = scene |> assign(Map.put(state, :graph, graph)) |> push_graph(graph)
    request_input(scene, [:cursor_scroll])

    Scenic.PubSub.subscribe(Sources.todos())
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _}}, scene) do
    if Map.get(todos, :revision) == Map.get(scene.assigns.todos, :revision) do
      {:noreply, scene}
    else
      rerender(scene, %{scene.assigns | todos: todos, scroll: clamp_scroll(scene.assigns, todos)})
    end
  end

  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _}}, scene) do
    if view.selected_uuid == scene.assigns.view.selected_uuid do
      {:noreply, assign(scene, view: view)}
    else
      rerender(scene, %{scene.assigns | view: view})
    end
  end

  def handle_info({{Scenic.PubSub, :registered}, _}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _}, scene), do: {:noreply, scene}

  @impl Scenic.Scene
  def handle_input({:cursor_scroll, {{_dx, dy}, coords}}, _context, scene) do
    if scene.assigns.todos.visible != [] and inside_pane?(scene.assigns.frame, coords) do
      scroll(scene, dy)
    else
      {:noreply, scene}
    end
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  defp scroll(scene, dy) do
    speed = if scene.assigns.turbo?, do: 100, else: 20
    {x, y} = scene.assigns.scroll
    viewport_height = max(scene.assigns.frame.size.height - 28, 0)
    content_height = length(scene.assigns.todos.visible) * @todo_height
    max_scroll = max(content_height - viewport_height, 0)
    scroll = {x, (y + speed * dy) |> min(0) |> max(-max_scroll)}

    if window_bucket(y) == window_bucket(elem(scroll, 1)) do
      graph =
        Scenic.Graph.modify(scene.assigns.graph, :todo_window, fn primitive ->
          Scenic.Primitives.update_opts(primitive, translate: {0, elem(scroll, 1)})
        end)

      {:noreply, scene |> assign(scroll: scroll, graph: graph) |> push_graph(graph)}
    else
      rerender(scene, %{scene.assigns | scroll: scroll})
    end
  end

  @impl GenServer
  def handle_cast({:set_turbo, turbo?}, scene), do: {:noreply, assign(scene, turbo?: turbo?)}
  def handle_cast({:focus, _id}, scene), do: {:noreply, assign(scene, dropdown_mode: true)}

  def handle_cast({:click, %Memelex.TidBit{}}, %{assigns: %{dropdown_mode: true}} = scene),
    do: {:noreply, assign(scene, dropdown_mode: false)}

  def handle_cast({:click, %Memelex.TidBit{} = tidbit}, scene) do
    ViewStore.open_details(tidbit.uuid)
    {:noreply, scene}
  end

  defp rerender(scene, assigns) do
    graph = render(Scenic.Graph.build(), assigns)
    {:noreply, scene |> assign(Map.put(assigns, :graph, graph)) |> push_graph(graph)}
  end

  defp render(graph, %{todos: %{visible: []} = todos, frame: frame}) do
    graph
    |> render_count(todos, frame)
    |> Scenic.Primitives.text("No TODOs for this filter",
      font_size: 50,
      font: :ibm_plex_mono,
      fill: :white,
      translate: {frame.pin.x + 72, frame.pin.y + 172}
    )
  end

  defp render(graph, state) do
    viewport_height = max(state.frame.size.height - 28, 0)
    inner = Widgex.Frame.new(%{pin: {0, 0}, size: {state.frame.size.width, viewport_height}})

    first_index = max(window_bucket(elem(state.scroll, 1)) * @window_rows - @window_buffer, 0)
    visible_rows = ceil(viewport_height / @todo_height) + @window_buffer * 2

    items =
      state.todos.visible
      |> Enum.with_index()
      |> Enum.slice(first_index, visible_rows)
      |> Enum.map(fn {todo, index} ->
        {TodoCard,
         %{
           tidbit: todo,
           selected?: todo.uuid == state.view.selected_uuid,
           frame:
             Widgex.Frame.new(%{
               pin: {0, @todo_height * index},
               size: {state.frame.size.width, @todo_height}
             })
         }}
      end)

    graph
    |> render_count(state.todos, state.frame)
    |> Scenic.Primitives.group(
      fn g ->
        g
        |> Scenic.Primitives.rect(inner.size.box, fill: {:color_rgba, {0, 0, 0, 0}})
        |> Scenic.Primitives.group(
          fn window ->
            Enum.reduce(items, window, fn {component, args}, acc ->
              component.add_to_graph(acc, args, id: {:todo_card_component, args.tidbit.uuid})
            end)
          end,
          id: :todo_window,
          translate: state.scroll
        )
      end,
      scissor: inner.size.box,
      translate: {state.frame.pin.x, state.frame.pin.y + 28}
    )
    |> render_scrollbar(state, viewport_height)
  end

  defp render_count(graph, todos, frame) do
    all = Map.get(todos, :all, todos.visible)

    Scenic.Primitives.text(graph, "#{length(todos.visible)} of #{length(all)} TODOs",
      font_size: 14,
      font: :ibm_plex_mono,
      fill: :white,
      translate: {frame.pin.x + 8, frame.pin.y + 19}
    )
  end

  defp render_scrollbar(graph, state, viewport_height) do
    content_height = length(state.todos.visible) * @todo_height

    if content_height > viewport_height and viewport_height > 0 do
      track_x = state.frame.pin.x + state.frame.size.width - 7
      track_y = state.frame.pin.y + 28
      thumb_h = max(viewport_height * viewport_height / content_height, 24)
      {_x, scroll_y} = state.scroll
      travel = viewport_height - thumb_h
      max_scroll = content_height - viewport_height
      thumb_y = track_y + -scroll_y / max_scroll * travel

      graph
      |> Scenic.Primitives.rect({4, viewport_height},
        fill: :dark_slate_gray,
        translate: {track_x, track_y}
      )
      |> Scenic.Primitives.rrect({4, thumb_h, 2}, fill: :white, translate: {track_x, thumb_y})
    else
      graph
    end
  end

  defp window_bucket(scroll_y) do
    scroll_y
    |> Kernel.-()
    |> floor()
    |> div(@todo_height * @window_rows)
  end

  defp clamp_scroll(assigns, todos) do
    {x, y} = assigns.scroll
    viewport_height = max(assigns.frame.size.height - 28, 0)
    max_scroll = max(length(todos.visible) * @todo_height - viewport_height, 0)
    {x, y |> min(0) |> max(-max_scroll)}
  end

  defp inside_pane?(frame, {x, y}) do
    x >= frame.pin.x and x <= frame.pin.x + frame.size.width and
      y >= frame.pin.y + 28 and y <= frame.pin.y + frame.size.height
  end
end
