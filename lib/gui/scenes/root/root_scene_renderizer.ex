defmodule TodoMe.GUI.RootScene.Renderizer do
  @moduledoc """
  Owns layout and z-order for the root scene, and nothing else.

  ## The rule

  Scenic has no keyed reconciliation: adding a primitive puts it on top, so
  the only way to guarantee z-order after a structural change is to delete the
  whole stack and rebuild it bottom-to-top. quillex's `AGENTS.md` states that
  rule and TodoMe follows it — but pass 1 applied it to *every* snapshot,
  which meant every keystroke in a dialog destroyed and rebuilt every pane,
  every card process and the text field being typed into (`DEEP_DIVE.md`
  D1-D3, D14). Booting could even kill a dropdown mid-init.

  So the question is split in two:

  * **Did the layer set change?** (list ↔ kanban, or an overlay appeared or
    went away.) Then z-order is genuinely at stake: delete every layer and
    rebuild in order.
  * **Did only the geometry change?** (a window resize, or the details pane
    opening and taking half the width.) Then every layer survives: each child
    is told its new frame with `put_child`, and the parent moves its
    translate. This is `update_or_create_buffer_pane/4` and `move_component/3`
    from quillex's renderizer, generalised.

  Anything else — a new TODO, a changed filter, a selection moving, a status
  message — reaches no layer here at all. The components subscribe to the
  stores themselves and update in place. The root scene is not a broadcast
  hub; it is the thing that decides which children exist.
  """

  alias Scenic.Graph
  alias TodoMe.GUI.Components.{KanbanPane, StatusBar, TodoDetailsPane, TodoListPane, ToolsBar}
  alias TodoMe.GUI.Theme

  # Bottom to top. Tools and status sit above the panes so a dropdown opens
  # over the list; the dialog is last so nothing can draw over a modal.
  @layer_order [
    :background,
    :title,
    :main_pane,
    :details_pane,
    :tools_bar,
    :status_bar,
    :dialog
  ]

  @doc """
  Renders `state` into `graph`, reusing children wherever the layer set allows.

  `old_state` is `nil` on first render.
  """
  def render(graph, scene, old_state, state) do
    cond do
      is_nil(old_state) or layer_set(old_state) != layer_set(state) ->
        rebuild(graph, state)

      frames(old_state) != frames(state) ->
        reframe(graph, scene, state)

      true ->
        graph
    end
  end

  @doc """
  The identity of the current layer stack.

  Two states with the same layer set have the same children in the same order,
  so one can be turned into the other by messaging those children. This is the
  entire z-order decision, in one function, deliberately narrow: the view mode
  and which overlay is up, and nothing else.

  Opening the details pane is deliberately *not* in it. The pane is always a
  layer and renders nothing while nothing is selected, so selecting a TODO
  resizes two live components rather than destroying and rebuilding the whole
  stack. That matters beyond tidiness: a rebuild kills components that are
  still initialising, which Scenic logs as errors and which cost the pane its
  edit draft.
  """
  def layer_set(%{view: view}) do
    {view.mode, view.dialog}
  end

  @doc "Frames for each layer, derived top-down from the root frame."
  def frames(%{frame: frame, view: view}) do
    title_h = Theme.height(:title_bar)
    tools_h = Theme.height(:tools_bar)
    status_h = Theme.height(:status_bar)
    content_h = max(frame.size.height - title_h - tools_h - status_h, 0)

    x = frame.pin.x
    y = frame.pin.y
    width = frame.size.width

    title = Widgex.Frame.new(%{pin: {x, y}, size: {width, title_h}})
    tools = Widgex.Frame.new(%{pin: {x, y + title_h}, size: {width, tools_h}})
    content_y = y + title_h + tools_h
    status = Widgex.Frame.new(%{pin: {x, content_y + content_h}, size: {width, status_h}})

    {main, details} = split_content(x, content_y, width, content_h, view.selected_uuid)

    %{title: title, tools: tools, main: main, details: details, status: status}
  end

  # The split is even, and the details pane is on the right, because that is
  # where a reader's eye goes after choosing something on the left. With
  # nothing selected the list takes the full width and the details pane —
  # still there, still the same process — renders an empty graph over it.
  defp split_content(x, y, width, height, nil) do
    {
      Widgex.Frame.new(%{pin: {x, y}, size: {width, height}}),
      Widgex.Frame.new(%{pin: {x + width, y}, size: {0, height}})
    }
  end

  defp split_content(x, y, width, height, _uuid) do
    half = width / 2

    {
      Widgex.Frame.new(%{pin: {x, y}, size: {half, height}}),
      Widgex.Frame.new(%{pin: {x + half, y}, size: {half, height}})
    }
  end

  # ── full rebuild ──────────────────────────────────────────────────────────

  defp rebuild(graph, state) do
    f = frames(state)

    @layer_order
    |> Enum.reduce(graph, &Graph.delete(&2, &1))
    |> background(state)
    |> title(f.title)
    |> main_pane(state, f.main)
    |> details_pane(state, f.details)
    |> ToolsBar.add_to_graph(%{frame: f.tools}, id: :tools_bar, translate: f.tools.pin.point)
    |> StatusBar.add_to_graph(%{frame: f.status}, id: :status_bar, translate: f.status.pin.point)
    |> dialog(state)
  end

  defp background(graph, state) do
    Scenic.Primitives.rect(graph, state.frame.size.box,
      id: :background,
      fill: Theme.color(:chrome),
      translate: state.frame.pin.point
    )
  end

  defp title(graph, frame) do
    Scenic.Primitives.text(graph, "My TODOs",
      id: :title,
      font: Theme.font_name(),
      font_size: Theme.font_size(:title),
      fill: Theme.color(:text),
      translate: {frame.pin.x + Theme.space(:md), frame.pin.y + frame.size.height - 16}
    )
  end

  defp main_pane(graph, %{view: %{mode: :list}}, frame) do
    TodoListPane.add_to_graph(graph, %{frame: frame}, id: :main_pane, translate: frame.pin.point)
  end

  defp main_pane(graph, %{view: %{mode: :kanban}}, frame) do
    KanbanPane.add_to_graph(graph, %{frame: frame}, id: :main_pane, translate: frame.pin.point)
  end

  defp details_pane(graph, _state, frame) do
    TodoDetailsPane.add_to_graph(graph, %{frame: frame},
      id: :details_pane,
      translate: frame.pin.point
    )
  end

  # Every dialog is wrapped in a group carrying the `:dialog` id. Pass 1 listed
  # `:new_todo_dialog` among the deletable layers but never assigned that id to
  # anything, so `Graph.delete/2` deleted nothing and each render stacked
  # another live dialog — the leak behind `DEEP_DIVE.md` D1. Naming the group
  # is what makes the delete real.
  defp dialog(graph, %{view: %{dialog: nil}}), do: graph

  defp dialog(graph, %{view: %{dialog: which}} = state) do
    Scenic.Primitives.group(
      graph,
      fn g -> dialog_contents(g, which, state) end,
      id: :dialog
    )
  end

  defp dialog_contents(graph, :new_todo, state) do
    TodoMe.GUI.Components.NewTodoDialog.add_to_graph(graph, %{frame: state.frame},
      id: :new_todo_dialog
    )
  end

  defp dialog_contents(graph, :help, state) do
    TodoMe.GUI.Components.HelpOverlay.add_to_graph(graph, %{frame: state.frame},
      id: :help_overlay
    )
  end

  defp dialog_contents(graph, :confirm_delete, state) do
    TodoMe.GUI.Components.ConfirmDelete.add_to_graph(graph, %{frame: state.frame},
      id: :confirm_delete
    )
  end

  # ── geometry-only update ──────────────────────────────────────────────────

  defp reframe(graph, scene, state) do
    f = frames(state)

    graph
    |> resize(:background, state.frame)
    |> Graph.modify(:title, fn primitive ->
      Scenic.Primitive.put_transform(primitive, :translate, {
        f.title.pin.x + Theme.space(:md),
        f.title.pin.y + f.title.size.height - 16
      })
    end)
    |> update_child(scene, :main_pane, f.main)
    |> update_child(scene, :details_pane, f.details)
    |> update_child(scene, :tools_bar, f.tools)
    |> update_child(scene, :status_bar, f.status)
    |> update_dialog(scene, state)
  end

  defp resize(graph, id, frame) do
    Graph.modify(graph, id, fn primitive ->
      primitive
      |> Scenic.Primitive.put(frame.size.box)
      |> Scenic.Primitive.put_transform(:translate, frame.pin.point)
    end)
  end

  defp update_child(graph, _scene, _id, nil), do: graph

  # The child rebuilds its own graph from the new size; the parent only moves
  # it. The component process — and any focus it holds — survives.
  defp update_child(graph, scene, id, frame) do
    Scenic.Scene.put_child(scene, id, {:update_frame, frame})

    Graph.modify(graph, id, fn primitive ->
      Scenic.Primitive.put_transform(primitive, :translate, frame.pin.point)
    end)
  end

  defp update_dialog(graph, _scene, %{view: %{dialog: nil}}), do: graph

  defp update_dialog(graph, scene, %{view: %{dialog: which}, frame: frame}) do
    Scenic.Scene.put_child(scene, dialog_id(which), {:update_frame, frame})
    graph
  end

  defp dialog_id(:new_todo), do: :new_todo_dialog
  defp dialog_id(:help), do: :help_overlay
  defp dialog_id(:confirm_delete), do: :confirm_delete
end
