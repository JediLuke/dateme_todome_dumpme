defmodule TodoMe.GUI.TodoListPaneBurstTest do
  @moduledoc """
  A burst of TODO snapshots is drawn once, from the newest (QA F-005, T-69).

  After `bulk 1000` and a reset the list pane rebuilt every row for each of
  the reset's snapshots, fell hundreds behind, and went on drawing deleted
  rows for minutes. This queues the burst in the pane's own mailbox and hands
  it the first snapshot, the way the pane's process meets one: the pane must
  take the newest and leave none behind to rebuild for.
  """
  use ExUnit.Case, async: true

  alias TodoMe.GUI.Components.TodoListPane
  alias TodoMe.GUI.RootScene.Renderizer
  alias TodoMe.RadixCache.TodoStore

  defp scene do
    frame = Widgex.Frame.new(%{pin: {0, 0}, size: {1680, 1005}})
    frame = Renderizer.frames(%{frame: frame, view: %{mode: :list, selected_uuid: nil}}).main

    state = %{
      frame: frame,
      todos: TodoStore.initial(),
      view: %{selected_uuid: nil},
      turbo?: false,
      hover: nil,
      scrollbar_drag: nil,
      row_drag: nil,
      scroll:
        frame |> TodoListPane.init_scroll(content_height: 0) |> TodoListPane.show_scrollbars()
    }

    %Scenic.Scene{assigns: %{state: state, graph: Scenic.Graph.build()}}
  end

  defp snapshot(revision) do
    {{Scenic.PubSub, :data}, {:radix_todos, %{TodoStore.initial() | revision: revision}, 0}}
  end

  test "takes the newest queued snapshot and leaves none behind" do
    for revision <- 2..300, do: send(self(), snapshot(revision))

    {:noreply, scene} = TodoListPane.handle_info(snapshot(1), scene())

    assert scene.assigns.state.todos.revision == 300
    refute_received {{Scenic.PubSub, :data}, {:radix_todos, _, _}}
  end
end
