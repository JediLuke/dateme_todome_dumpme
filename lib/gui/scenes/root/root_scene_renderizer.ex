defmodule TodoMe.RootScene.Renderizer do
  @moduledoc "Builds RootScene layers in one stable bottom-to-top order."

  import Scenic.Primitives
  alias Scenic.Graph
  alias TodoMe.GUI.Components.{KanbanPane, TodoDetailsPane, TodoListPane}
  alias TodoMe.RadixCache.TodoStore

  @layer_ids [
    :background,
    :title,
    :todo_list_pane,
    :kanban_pane,
    :todo_details_pane,
    :tools,
    :new_todo_dialog
  ]

  def render(graph, _scene, old_state, state) do
    if layout_changed?(old_state, state) do
      graph = Enum.reduce(@layer_ids, graph, &Graph.delete(&2, &1))
      {title_frame, tools_frame, content_frame} = frames(state.frame)
      {main_frame, details_frame} = content_frames(content_frame, state.view.selected_uuid)

      graph
      |> rect(state.frame.size.box,
        id: :background,
        fill: TodoMe.GUI.Theme.background(state.frame.size.height),
        translate: state.frame.pin.point
      )
      |> text("My TODOs",
        id: :title,
        font_size: 42,
        font: :ibm_plex_mono,
        fill: :white,
        translate: {title_frame.pin.x + 20, title_frame.pin.y + 50}
      )
      |> render_mode(state.view.mode, main_frame)
      |> render_details(details_frame)
      |> render_tools(tools_frame, state)
      |> render_dialog(state.frame, state.view)
    else
      graph
    end
  end

  defp frames(frame) do
    h = frame.size.height
    w = frame.size.width
    x = frame.pin.x
    y = frame.pin.y

    {
      Widgex.Frame.new(%{pin: {x, y}, size: {w, h * 0.10}}),
      Widgex.Frame.new(%{pin: {x, y + h * 0.10}, size: {w, h * 0.10}}),
      Widgex.Frame.new(%{pin: {x, y + h * 0.20}, size: {w, h * 0.80}})
    }
  end

  defp content_frames(frame, nil), do: {frame, nil}

  defp content_frames(frame, _uuid) do
    half = frame.size.width / 2
    main = Widgex.Frame.new(%{pin: frame.pin.point, size: {half, frame.size.height}})

    details =
      Widgex.Frame.new(%{pin: {frame.pin.x + half, frame.pin.y}, size: {half, frame.size.height}})

    {main, details}
  end

  defp render_mode(graph, :list, frame),
    do: TodoListPane.add_to_graph(graph, %{frame: frame}, id: :todo_list_pane)

  defp render_mode(graph, :kanban, frame),
    do: KanbanPane.add_to_graph(graph, %{frame: frame}, id: :kanban_pane)

  defp render_details(graph, nil), do: graph

  defp render_details(graph, frame),
    do: TodoDetailsPane.add_to_graph(graph, %{frame: frame}, id: :todo_details_pane)

  defp render_tools(graph, frame, state) do
    todos =
      TodoStore.get_state() || %{filter: {:top_priority, 25}, sort: :default, search: ""}

    filter_items = [
      {"Top priority", {:top_priority, 25}},
      {"All", :all},
      {"Active", :active},
      {"High priority", :high_priority},
      {"Next 30 days", :next_30_days},
      {"This week", :this_week},
      {"This month", :this_month},
      {"Overdue", :overdue},
      {"Newest 20", {:newest, 20}},
      {"Oldest 20", {:oldest, 20}},
      {"Random 20", {:random, 20}},
      {"Needs triage", :needs_triage},
      {"cancelled", :cancelled},
      {"done", :done}
    ]

    sort_items = [
      {"Default", :default},
      {"Priority (High → Low)", :priority_high},
      {"Priority (Low → High)", :priority_low},
      {"Date (Newest → Oldest)", :date_newest},
      {"Date (Oldest → Newest)", :date_oldest},
      {"Title (A → Z)", :title_asc},
      {"Title (Z → A)", :title_desc}
    ]

    group(
      graph,
      fn g ->
        g
        |> Scenic.Components.text_field(todos.search,
          id: :todo_search,
          width: 190,
          height: 35,
          hint: "Search TODOs…",
          translate: {20, 20}
        )
        |> Scenic.Components.button("×", id: :clear_search, t: {215, 21})
        |> ScenicWidgets.SpareParts.LukesDropDown.add_to_graph({filter_items, todos.filter},
          id: :filter_select,
          translate: {265, 20}
        )
        |> ScenicWidgets.SpareParts.LukesDropDown.add_to_graph({sort_items, todos.sort},
          id: :sort_select,
          translate: {610, 20}
        )
        |> Scenic.Components.button(if(state.view.mode == :list, do: "Kanban", else: "List"),
          id: :view_toggle,
          t: {960, 21}
        )
        |> Scenic.Components.button("New TODO", id: :new_todo, t: {1080, 21})
      end,
      id: :tools,
      translate: frame.pin.point
    )
  end

  defp render_dialog(graph, _frame, %{creating_new_todo?: false}), do: graph

  defp render_dialog(graph, frame, view) do
    width = min(600, frame.size.width * 0.8)
    height = 400
    x = frame.pin.x + (frame.size.width - width) / 2
    y = frame.pin.y + (frame.size.height - height) / 2

    graph
    |> rect(frame.size.box,
      id: :todo_dialog_overlay,
      fill: {:color_rgba, {0, 0, 0, 180}},
      translate: frame.pin.point,
      input: [:cursor_button]
    )
    |> rect({width, height},
      id: :todo_dialog_bg,
      fill: :white,
      stroke: {2, :dark_slate_blue},
      translate: {x, y},
      input: [:cursor_button]
    )
    |> text("Create New TODO",
      font_size: 24,
      font: :ibm_plex_mono,
      fill: :black,
      translate: {x + 20, y + 45}
    )
    |> maybe_error(view.form_error, x + 20, y + 75)
    |> Scenic.Components.text_field(view.new_todo_form.title,
      id: :new_todo_title,
      width: width - 40,
      height: 35,
      hint: "Enter TODO title...",
      translate: {x + 20, y + 100}
    )
    |> Scenic.Components.text_field(view.new_todo_form.description,
      id: :new_todo_description,
      width: width - 40,
      height: 70,
      hint: "Description",
      translate: {x + 20, y + 160}
    )
    |> Scenic.Components.dropdown(
      {[{"None", nil}, {"High", 1}, {"Medium", 3}, {"Low", 8}], view.new_todo_form.priority},
      id: :new_todo_priority,
      translate: {x + 20, y + 250}
    )
    |> Scenic.Components.dropdown(
      {[
         {"Pending", "pending"},
         {"In progress", "in_progress"},
         {"Blocked", "blocked"},
         {"Done", "done"},
         {"Cancelled", "cancelled"}
       ], view.new_todo_form.status},
      id: :new_todo_status,
      translate: {x + 220, y + 250}
    )
    |> Scenic.Components.button("Cancel", id: :cancel_new_todo, t: {x + width - 220, y + 340})
    |> Scenic.Components.button("Create", id: :create_new_todo, t: {x + width - 110, y + 340})
  end

  defp maybe_error(graph, nil, _x, _y), do: graph

  defp maybe_error(graph, message, x, y),
    do:
      text(graph, message,
        id: :dialog_error_text,
        font_size: 14,
        font: :ibm_plex_mono,
        fill: :red,
        translate: {x, y}
      )

  defp layout_changed?(nil, _), do: true

  defp layout_changed?(old, new) do
    old.view.mode != new.view.mode or old.view.selected_uuid != new.view.selected_uuid or
      old.view.creating_new_todo? != new.view.creating_new_todo? or
      old.view.edit_description? != new.view.edit_description? or
      old.view.form_error != new.view.form_error or
      old.view.new_todo_form != new.view.new_todo_form or old.frame != new.frame
  end
end
