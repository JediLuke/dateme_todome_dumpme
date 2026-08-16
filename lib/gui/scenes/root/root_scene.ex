defmodule TodoMe.GUI.RootScene do
  @moduledoc false

  use Scenic.Scene

  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}
  alias TodoMe.GUI.RootScene.Renderizer

  @initial_view %{
    mode: :list,
    selected_uuid: nil,
    edit_description?: false,
    creating_new_todo?: false,
    new_todo_form: %{title: "", description: "", priority: nil, status: nil},
    form_error: nil
  }

  @impl Scenic.Scene
  def init(%Scenic.Scene{} = scene, _args, _opts) do
    frame = Widgex.Frame.new(scene.viewport)
    state = %{frame: frame, view: Scenic.PubSub.get(Sources.view()) || @initial_view}
    graph = Renderizer.render(Scenic.Graph.build(), scene, nil, state)

    scene = scene |> assign(state: state, view: state.view, graph: graph) |> push_graph(graph)
    Process.register(self(), __MODULE__)
    Scenic.PubSub.subscribe(Sources.view())
    request_input(scene, [:viewport, :key])
    {:ok, scene}
  end

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    {:noreply, render_snapshot(scene, %{scene.assigns.state | view: view})}
  end

  def handle_info({{Scenic.PubSub, :registered}, _}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _}, scene), do: {:noreply, scene}

  @impl Scenic.Scene
  def handle_input({:key, {:key_esc, 1, _}}, _ctx, scene) do
    view = scene.assigns.view

    cond do
      view.edit_description? -> ViewStore.set_edit_description(false)
      view.creating_new_todo? -> ViewStore.cancel_new_todo_dialog()
      view.selected_uuid != nil -> ViewStore.close_details()
      true -> :ok
    end

    {:noreply, scene}
  end

  def handle_input({:key, {:key_leftshift, value, _}}, _ctx, scene) when value in [0, 1] do
    Scenic.Scene.put_child(scene, :todo_list_pane, {:set_turbo, value == 1})
    {:noreply, scene}
  end

  def handle_input({:viewport, {:reshape, {width, height}}}, _ctx, scene) do
    state = %{
      scene.assigns.state
      | frame: Widgex.Frame.new(%{pin: {0, 0}, size: {width, height}})
    }

    {:noreply, render_snapshot(scene, state)}
  end

  def handle_input({:cursor_button, {:btn_left, 1, _, _}}, :todo_dialog_overlay, scene) do
    ViewStore.cancel_new_todo_dialog()
    {:noreply, scene}
  end

  def handle_input({:cursor_button, _}, :todo_dialog_bg, scene), do: {:noreply, scene}
  def handle_input(_input, _ctx, scene), do: {:noreply, scene}

  @impl GenServer
  def handle_cast({:focus, id}, scene) do
    Scenic.Scene.put_child(scene, :todo_list_pane, {:focus, id})
    {:noreply, scene}
  end

  @impl Scenic.Scene
  def handle_event({:value_changed, :filter_select, filter}, _from, scene) do
    TodoStore.set_filter(filter)
    {:noreply, scene}
  end

  def handle_event({:value_changed, :sort_select, sort}, _from, scene) do
    TodoStore.set_sort(sort)
    {:noreply, scene}
  end

  def handle_event({:value_changed, :todo_search, query}, _from, scene) do
    TodoStore.set_search(query)
    {:noreply, scene}
  end

  def handle_event({:value_changed, :new_todo_title, value}, _from, scene) do
    ViewStore.update_new_todo_form(:title, value)
    {:noreply, scene}
  end

  def handle_event({:value_changed, :new_todo_description, value}, _from, scene) do
    ViewStore.update_new_todo_form(:description, value)
    {:noreply, scene}
  end

  def handle_event({:value_changed, :new_todo_priority, value}, _from, scene) do
    ViewStore.update_new_todo_form(:priority, value)
    {:noreply, scene}
  end

  def handle_event({:value_changed, :new_todo_status, value}, _from, scene) do
    ViewStore.update_new_todo_form(:status, value)
    {:noreply, scene}
  end

  for event <- [:btn_pressed, :click] do
    def handle_event({unquote(event), :new_todo}, _from, scene) do
      ViewStore.open_new_todo_dialog()
      {:noreply, scene}
    end

    def handle_event({unquote(event), :clear_search}, _from, scene) do
      TodoStore.set_search("")
      Scenic.Scene.put_child(scene, :todo_search, "")
      {:noreply, scene}
    end

    def handle_event({unquote(event), :view_toggle}, _from, scene) do
      if scene.assigns.view.mode == :list,
        do: ViewStore.show_kanban(),
        else: ViewStore.show_list()

      {:noreply, scene}
    end

    def handle_event({unquote(event), :cancel_new_todo}, _from, scene) do
      ViewStore.cancel_new_todo_dialog()
      {:noreply, scene}
    end

    def handle_event({unquote(event), :create_new_todo}, _from, scene) do
      form = scene.assigns.view.new_todo_form

      case TodoMe.Core.Validate.new_todo_form(form) do
        :ok ->
          TodoStore.create_todo(form)
          ViewStore.close_new_todo_dialog()

        {:error, message} ->
          ViewStore.set_form_error(message)
      end

      {:noreply, scene}
    end
  end

  def handle_event(_event, _from, scene), do: {:noreply, scene}

  defp render_snapshot(scene, new_state) do
    graph = Renderizer.render(scene.assigns.graph, scene, scene.assigns.state, new_state)

    scene
    |> assign(state: new_state, view: new_state.view, graph: graph)
    |> push_graph(graph)
  end
end
