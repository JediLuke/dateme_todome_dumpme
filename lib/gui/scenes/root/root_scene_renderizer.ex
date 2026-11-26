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

  * **Did the layer set change?** (list ↔ kanban — that is the whole of it.)
    Then z-order is genuinely at stake: delete every layer and rebuild in
    order.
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
  alias TodoMe.GUI.NamedComponent
  alias TodoMe.GUI.Theme

  # Bottom to top. Tools and status sit above the panes so a dropdown opens
  # over the list; the dialog is last so nothing can draw over a modal.
  @layer_order [
    :background,
    :main_pane,
    :details_pane,
    :tools_bar,
    :status_bar,
    :new_todo_dialog,
    :confirm_delete,
    :confirm_complete,
    :help_overlay,
    :confirm_quit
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
  `graph` with every layer taken away, for a switch of theme mode (T-53).

  Pushed before the rebuild, it stops every child, so each starts again,
  hydrates from the retained snapshots and draws from the new mode's
  tokens. Rebuilt in one push, a child keeping its name and module would
  only be sent an update and keep the old colours. A mode switch is a
  deliberate press in the menu, so the cost the layer set avoids (a child
  killed while a user works in it) is not paid by surprise.
  """
  def clear(graph), do: Enum.reduce(@layer_order, graph, &Graph.delete(&2, &1))

  @doc """
  The identity of the current layer stack.

  Two states with the same layer set have the same children in the same order,
  so one can be turned into the other by messaging those children. This is the
  entire z-order decision, in one function, deliberately narrow: the view mode
  and which overlay is up, and nothing else.

  Neither opening the details pane nor opening a dialog is in it. Both are
  permanent layers that render an empty graph when they have nothing to show,
  so selecting a TODO or opening a modal resizes and redraws live components
  rather than destroying and rebuilding the stack. That matters beyond
  tidiness: a rebuild kills children that are still initialising — pressing
  Escape a few milliseconds after opening a dialog was enough — which Scenic
  logs as a crash, and it costs the details pane its edit draft.

  The price is three idle overlay components that usually draw nothing. That
  is a good trade for never destroying a component a user is interacting with.
  """
  def layer_set(%{view: view}) do
    {view.mode}
  end

  @doc "Frames for each layer, derived top-down from the root frame."
  def frames(%{frame: frame, view: view}) do
    # One band at the top (shell spec §2): no title bar above the tools bar;
    # the window's own title says "TodoMe".
    tools_h = Theme.height(:tools_bar)
    status_h = Theme.height(:status_bar)
    content_h = max(frame.size.height - tools_h - status_h, 0)

    x = frame.pin.x
    y = frame.pin.y
    width = frame.size.width

    tools = Widgex.Frame.new(%{pin: {x, y}, size: {width, tools_h}})
    content_y = y + tools_h
    status = Widgex.Frame.new(%{pin: {x, content_y + content_h}, size: {width, status_h}})

    {main, details} = split_content(x, content_y, width, content_h, view.selected_uuid)

    %{tools: tools, main: main, details: details, status: status}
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
    |> main_pane(state, f.main)
    |> details_pane(state, f.details)
    |> NamedComponent.add(ToolsBar, %{frame: f.tools, room_below: f.main.size.height},
      id: :tools_bar,
      translate: f.tools.pin.point
    )
    |> NamedComponent.add(StatusBar, %{frame: f.status},
      id: :status_bar,
      translate: f.status.pin.point
    )
    |> overlays(state)
  end

  # Under everything, so it hears only presses no layer above claims: the
  # band's gaps' and any other bare chrome's (QA B-185).
  defp background(graph, state) do
    Scenic.Primitives.rect(graph, state.frame.size.box,
      id: :background,
      fill: Theme.color(:chrome),
      input: [:cursor_button],
      translate: state.frame.pin.point
    )
  end

  # The name carries the mode, unlike every other layer's. Scenic matches a
  # running child by name and only sends it `{:_update_, ...}` when the module
  # *also* matches; a list pane and a kanban pane sharing one name would match
  # on neither branch and leave the old module running under the new mode. Two
  # names means switching mode genuinely stops one and starts the other, which
  # is the one place in this app where that is the correct thing to do.
  defp main_pane(graph, %{view: %{mode: :list}}, frame) do
    NamedComponent.add(graph, TodoListPane, %{frame: frame},
      id: :main_pane,
      name: "main_pane_list",
      translate: frame.pin.point
    )
  end

  defp main_pane(graph, %{view: %{mode: :kanban}}, frame) do
    NamedComponent.add(graph, KanbanPane, %{frame: frame},
      id: :main_pane,
      name: "main_pane_kanban",
      translate: frame.pin.point
    )
  end

  defp main_pane(graph, %{view: %{mode: :calendar}}, frame) do
    NamedComponent.add(graph, TodoMe.GUI.Components.CalendarPane, %{frame: frame},
      id: :main_pane,
      name: "main_pane_calendar",
      translate: frame.pin.point
    )
  end

  defp details_pane(graph, state, frame) do
    NamedComponent.add(graph, TodoDetailsPane, %{frame: frame, keys?: state.keys?},
      id: :details_pane,
      translate: frame.pin.point
    )
  end

  # All three overlays are created once and decide for themselves whether to
  # draw. Pass 1 listed a `:new_todo_dialog` id among the deletable layers but
  # never assigned it, so `Graph.delete/2` deleted nothing and every render
  # stacked another live dialog (`DEEP_DIVE.md` D1). Never creating or
  # destroying them removes that whole class of mistake.
  defp overlays(graph, state) do
    graph
    |> NamedComponent.add(TodoMe.GUI.Components.NewTodoDialog, %{frame: state.frame},
      id: :new_todo_dialog
    )
    |> NamedComponent.add(TodoMe.GUI.Components.ConfirmDelete, %{frame: state.frame},
      id: :confirm_delete
    )
    |> NamedComponent.add(TodoMe.GUI.Components.ConfirmComplete, %{frame: state.frame},
      id: :confirm_complete
    )
    |> NamedComponent.add(TodoMe.GUI.Components.HelpOverlay, %{frame: state.frame},
      id: :help_overlay
    )
    |> NamedComponent.add(TodoMe.GUI.Components.ConfirmQuit, %{frame: state.frame},
      id: :confirm_quit
    )
  end

  # ── geometry-only update ──────────────────────────────────────────────────

  defp reframe(graph, scene, state) do
    f = frames(state)

    graph
    |> resize(:background, state.frame)
    |> update_child(scene, :main_pane, f.main)
    |> update_child(scene, :details_pane, f.details)
    |> update_child(scene, :tools_bar, f.tools)
    |> tell_room_below(scene, f.main.size.height)
    |> update_child(scene, :status_bar, f.status)
    |> update_child(scene, :new_todo_dialog, state.frame)
    |> update_child(scene, :confirm_delete, state.frame)
    |> update_child(scene, :confirm_complete, state.frame)
    |> update_child(scene, :help_overlay, state.frame)
    |> update_child(scene, :confirm_quit, state.frame)
  end

  # The bar's lists need the room between it and the status bar (QA B-086).
  defp tell_room_below(graph, scene, height) do
    Scenic.Scene.put_child(scene, :tools_bar, {:room_below, height})
    graph
  end

  defp resize(graph, id, frame) do
    Graph.modify(graph, id, fn primitive ->
      primitive
      |> Scenic.Primitive.put(frame.size.box)
      |> Scenic.Primitive.put_transform(:translate, frame.pin.point)
    end)
  end

  # The child rebuilds its own graph from the new size; the parent only moves
  # it. The component process — and any focus it holds — survives.
  defp update_child(graph, scene, id, frame) do
    Scenic.Scene.put_child(scene, id, {:update_frame, frame})

    Graph.modify(graph, id, fn primitive ->
      Scenic.Primitive.put_transform(primitive, :translate, frame.pin.point)
    end)
  end
end
