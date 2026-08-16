defmodule TodoMe.GUI.Components.StatusBar do
  @moduledoc """
  The bottom line: how many TODOs are showing, the current key hints, and any
  transient message.

  It exists mostly so that two things stop being invisible. `last_error` was
  published by the store and rendered nowhere, so a failed write looked
  exactly like a successful one (`DEEP_DIVE.md` D17). And a keyboard-driven
  app that never says which keys exist is only usable by whoever wrote it.

  Counts and hints are cheap text, so this component re-renders its own graph
  on a snapshot rather than modifying primitives — it owns no input widget and
  no focus, which is precisely why it is allowed to.
  """

  use Scenic.Component

  alias Scenic.Graph
  alias TodoMe.GUI.Theme
  alias TodoMe.RadixCache.{Sources, TodoStore}

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}
  def validate(other), do: {:error, "StatusBar needs a :frame, got #{inspect(other)}"}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    state = %{
      frame: frame,
      todos: Scenic.PubSub.get(Sources.todos()) || TodoStore.initial(),
      view: Scenic.PubSub.get(Sources.view()) || %{mode: :list, focus: :list, status_message: nil}
    }

    graph = render(state)
    scene = scene |> assign(state: state, graph: graph) |> push_graph(graph)
    Scenic.PubSub.subscribe(Sources.todos())
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _ts}}, scene) do
    rerender(scene, %{scene.assigns.state | todos: todos})
  end

  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _ts}}, scene) do
    rerender(scene, %{scene.assigns.state | view: view})
  end

  def handle_info({{Scenic.PubSub, :registered}, _source}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _source}, scene), do: {:noreply, scene}

  # A reframe that only moves the component is handled by the parent's
  # translate; rebuilding here would recreate every child widget (and kill any
  # focus one holds) for nothing. Only a size change needs new geometry.
  @impl Scenic.Scene
  def handle_put({:update_frame, frame}, scene) do
    state = %{scene.assigns.state | frame: frame}

    if frame.size == scene.assigns.state.frame.size,
      do: {:noreply, assign(scene, state: state)},
      else: rerender(scene, state)
  end

  def handle_put(_other, scene), do: {:noreply, scene}

  defp rerender(scene, state) do
    graph = render(state)
    {:noreply, scene |> assign(state: state, graph: graph) |> push_graph(graph)}
  end

  # Coordinates here are local to the component: the renderizer translates it
  # to its frame's pin, so this graph starts at {0, 0}.
  defp render(%{frame: frame, todos: todos, view: view}) do
    pad = Theme.space(:md)
    baseline = frame.size.height / 2 + 4

    Graph.build()
    |> Scenic.Primitives.rect(frame.size.box, fill: Theme.color(:bar))
    |> Scenic.Primitives.line({{0, 0}, {frame.size.width, 0}}, stroke: {1, Theme.color(:border)})
    |> Scenic.Primitives.text(count_label(todos),
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      translate: {pad, baseline}
    )
    |> message_or_hints(todos, view, frame, baseline)
  end

  # A write error outranks a transient message, which outranks the hints: the
  # least dismissable thing wins the line.
  defp message_or_hints(graph, %{last_error: error}, _view, frame, baseline)
       when is_binary(error) do
    centred(graph, "! " <> error, Theme.color(:error), frame, baseline)
  end

  defp message_or_hints(
         graph,
         _todos,
         %{status_message: %{text: text, severity: severity}},
         frame,
         baseline
       ) do
    centred(graph, text, severity_color(severity), frame, baseline)
  end

  defp message_or_hints(graph, _todos, view, frame, baseline) do
    Scenic.Primitives.text(graph, hints(view),
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: Theme.color(:text_muted),
      text_align: :right,
      translate: {frame.size.width - Theme.space(:md), baseline}
    )
  end

  defp centred(graph, text, fill, frame, baseline) do
    Scenic.Primitives.text(graph, text,
      font: Theme.font_name(),
      font_size: Theme.font_size(:small),
      fill: fill,
      text_align: :right,
      translate: {frame.size.width - Theme.space(:md), baseline}
    )
  end

  defp severity_color(:error), do: Theme.color(:error)
  defp severity_color(:warning), do: Theme.color(:warning)
  defp severity_color(_info), do: Theme.color(:accent)

  defp count_label(%{visible: visible, all: all, search: search}) do
    cond do
      search != "" -> "#{length(visible)} matching \"#{search}\""
      visible == [] and all == [] -> "no TODOs yet"
      true -> "#{length(visible)} of #{length(all)} TODOs"
    end
  end

  defp hints(%{dialog: dialog}) when not is_nil(dialog), do: "esc cancel"
  defp hints(%{focus: :search}), do: "enter/esc back to list"
  defp hints(%{focus: :details}), do: "e edit    esc close    ? help"

  defp hints(%{mode: :kanban}),
    do: "j/k move   h/l column   <> status   space done   enter open   ? help"

  defp hints(_view), do: "j/k move   enter open   space done   n new   / search   ? help"
end
