defmodule TodoMe.GUI.Components.KanbanPane do
  @moduledoc "Five-column Kanban projection over the unfiltered TODO snapshot."

  use Scenic.Component
  alias TodoMe.GUI.Components.TodoCard
  alias TodoMe.GUI.Widgets.KanbanColumn
  alias TodoMe.RadixCache.{Sources, ViewStore}

  @card_h 60
  @header_h 28

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    state = %{
      todos: Scenic.PubSub.get(Sources.todos()) || %{all: []},
      view: Scenic.PubSub.get(Sources.view()) || %{selected_uuid: nil},
      frame: frame
    }

    graph = render(Scenic.Graph.build(), state)
    scene = scene |> assign(Map.put(state, :graph, graph)) |> push_graph(graph)
    Scenic.PubSub.subscribe(Sources.todos())
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _}}, scene),
    do: rerender(scene, %{scene.assigns | todos: todos})

  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _}}, scene),
    do: rerender(scene, %{scene.assigns | view: view})

  def handle_info({{Scenic.PubSub, :registered}, _}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _}, scene), do: {:noreply, scene}

  @impl GenServer
  def handle_cast({:click, %Memelex.TidBit{} = todo}, scene) do
    ViewStore.open_details(todo.uuid)
    {:noreply, scene}
  end

  defp rerender(scene, assigns) do
    graph = render(Scenic.Graph.build(), assigns)
    {:noreply, scene |> assign(Map.put(assigns, :graph, graph)) |> push_graph(graph)}
  end

  defp render(graph, state) do
    frames = Widgex.Frame.col_split(state.frame, 5)

    Enum.zip(TodoMe.Core.Kanban.columns(state.todos.all), frames)
    |> Enum.reduce(graph, fn {{_key, title, todos}, frame}, g ->
      items =
        todos
        |> Enum.with_index()
        |> Enum.map(fn {todo, index} ->
          {TodoCard,
           %{
             tidbit: todo,
             variant: :card,
             selected?: todo.uuid == state.view.selected_uuid,
             frame:
               Widgex.Frame.new(%{
                 pin: {4, @header_h + index * (@card_h + 4)},
                 size: {frame.size.width - 8, @card_h}
               })
           }}
        end)

      KanbanColumn.draw(g, %{frame: frame, title: title, count: length(todos), items: items})
    end)
  end
end
