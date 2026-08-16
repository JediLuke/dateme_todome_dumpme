defmodule TodoMe.GUI.RootScene do
  @moduledoc """
  The standalone window's root scene.

  It does three things and delegates everything else:

  1. Holds the frame and the view snapshot, and asks the renderizer to bring
     the layer stack in line with them.
  2. Translates keyboard input into store actions through
     `TodoMe.GUI.Keymap`, so the backend never learns which key was pressed.
  3. Enforces focus, because Scenic focus lives in components: the store says
     *what* should have the keyboard and this scene tells that component.

  It holds no domain state. Panes, bars and dialogs subscribe to the stores
  directly, so a new TODO or a changed filter never travels through here.
  """

  use Scenic.Scene
  require Logger

  alias TodoMe.GUI.Keymap
  alias TodoMe.GUI.RootScene.Renderizer
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @initial_view %{
    mode: :list,
    selected_uuid: nil,
    editing?: false,
    focus: :list,
    dialog: nil,
    status_message: nil
  }

  @impl Scenic.Scene
  def init(%Scenic.Scene{} = scene, _args, _opts) do
    state = %{
      frame: Widgex.Frame.new(scene.viewport),
      view: Scenic.PubSub.get(Sources.view()) || @initial_view,
      todos: Scenic.PubSub.get(Sources.todos()) || TodoStore.initial()
    }

    graph = Renderizer.render(Scenic.Graph.build(), scene, nil, state)
    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)

    Process.register(self(), __MODULE__)

    # Subscribe only after the first push. The retained snapshots then arrive
    # as ordinary updates rather than racing init, and nothing published in
    # between can be missed. Both sources are needed: the view decides the
    # layer stack, and the keymap needs the cursor, which lives with the
    # TODOs.
    Scenic.PubSub.subscribe(Sources.view())
    Scenic.PubSub.subscribe(Sources.todos())

    # :viewport for reshape, :key for the keymap. Positional input belongs to
    # the components that own the primitives — requesting :cursor_button here
    # as well would deliver every click twice.
    request_input(scene, [:viewport, :key])

    {:ok, scene}
  end

  # ── store snapshots ───────────────────────────────────────────────────────

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    old = scene.assigns.state.view
    scene = render_snapshot(scene, %{scene.assigns.state | view: view})
    {:noreply, apply_focus(scene, old, view)}
  end

  # The TODO snapshot changes no layer — panes and bars subscribe themselves —
  # so it is kept only for the keymap context.
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _ts}}, scene) do
    {:noreply, assign(scene, state: %{scene.assigns.state | todos: todos})}
  end

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  # ── input ─────────────────────────────────────────────────────────────────

  @impl Scenic.Scene
  def handle_input({:viewport, {:reshape, {width, height}}}, _context, scene) do
    frame = Widgex.Frame.new(%{pin: {0, 0}, size: {width, height}})
    {:noreply, render_snapshot(scene, %{scene.assigns.state | frame: frame})}
  end

  def handle_input({:key, key_input}, _context, scene) do
    state = scene.assigns.state

    key_input
    |> Keymap.translate(Keymap.context(state.view, state.todos))
    |> Enum.each(&run_action(scene, &1))

    {:noreply, scene}
  end

  def handle_input(_input, _context, scene), do: {:noreply, scene}

  # An action is either a call on a store or a message to a component; the
  # keymap decides which, and neither knows what key produced it.
  defp run_action(_scene, {module, function, args}) when is_atom(function) do
    apply(module, function, args)
  end

  defp run_action(scene, {:put_child, id, message}) do
    Scenic.Scene.put_child(scene, id, message)
  end

  # ── events ────────────────────────────────────────────────────────────────

  @impl Scenic.Scene
  def handle_event({:btn_pressed, _id}, _from, scene), do: {:halt, scene}

  def handle_event(event, _from, scene) do
    # No silent catch-all: an event that reaches the root unhandled means a
    # child was renamed or a widget changed its vocabulary, and pass 1 lost
    # working features to exactly that silence (DEEP_DIVE D17).
    Logger.debug("RootScene ignored event: #{inspect(event)}")
    {:halt, scene}
  end

  # ── focus ─────────────────────────────────────────────────────────────────

  defp apply_focus(scene, %{focus: focus}, %{focus: focus}), do: scene

  defp apply_focus(scene, old, new) do
    blur(scene, old.focus)
    focus(scene, new.focus)
    scene
  end

  defp focus(scene, :search), do: Scenic.Scene.put_child(scene, :tools_bar, :focus_search)
  defp focus(scene, :details), do: Scenic.Scene.put_child(scene, :details_pane, :focus)
  defp focus(_scene, _other), do: :ok

  defp blur(scene, :search), do: Scenic.Scene.put_child(scene, :tools_bar, :blur_search)
  defp blur(scene, :details), do: Scenic.Scene.put_child(scene, :details_pane, :blur)
  defp blur(_scene, _other), do: :ok

  defp render_snapshot(scene, new_state) do
    graph = Renderizer.render(scene.assigns.graph, scene, scene.assigns.state, new_state)

    scene
    |> assign(state: new_state, graph: graph)
    |> push_graph(graph)
  end

  @doc false
  # Used by the keymap's Escape handling, which needs to know whether a text
  # widget swallowed the key before the scene saw it.
  def view_store, do: ViewStore
end
