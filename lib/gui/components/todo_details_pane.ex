defmodule TodoMe.GUI.Components.TodoDetailsPane do
  @moduledoc "Selected TODO details, full editing, timeline, and mutation affordances."

  use Scenic.Component
  import Scenic.Primitives

  alias ScenicWidgets.DatePicker
  alias TodoMe.Core.{Dates, Query}
  alias TodoMe.GUI.Widgets.{RoundedTile, TagsRow}
  alias TodoMe.RadixCache.{Sources, TodoStore, ViewStore}

  @status_items [
    {"pending", "pending"},
    {"in progress", "in_progress"},
    {"blocked", "blocked"},
    {"done", "done"},
    {"cancelled", "cancelled"}
  ]
  @priority_items [{"Not assigned", nil}] ++
                    Enum.map([1, 2, 3, 5, 8, 13, 21, 34, 55, 89], &{"P#{&1}", &1})

  @impl Scenic.Component
  def validate(%{frame: %Widgex.Frame{}} = data), do: {:ok, data}

  @impl Scenic.Scene
  def init(scene, %{frame: frame}, _opts) do
    state = %{
      todos: Scenic.PubSub.get(Sources.todos()) || %{all: []},
      view: Scenic.PubSub.get(Sources.view()) || %{selected_uuid: nil, edit_description?: false},
      frame: frame,
      edit_form: nil
    }

    state = sync_form(state)
    graph = render(Scenic.Graph.build(), state)
    scene = scene |> assign(Map.put(state, :graph, graph)) |> push_graph(graph)
    Scenic.PubSub.subscribe(Sources.todos())
    Scenic.PubSub.subscribe(Sources.view())
    {:ok, scene}
  end

  @impl GenServer
  def handle_info({{Scenic.PubSub, :data}, {:radix_todos, todos, _}}, scene) do
    assigns = %{scene.assigns | todos: todos}
    rerender(scene, if(assigns.view.edit_description?, do: assigns, else: sync_form(assigns)))
  end

  def handle_info({{Scenic.PubSub, :data}, {:radix_todo_view, view, _}}, scene) do
    entered_edit? = view.edit_description? and not scene.assigns.view.edit_description?
    changed_todo? = view.selected_uuid != scene.assigns.view.selected_uuid
    assigns = %{scene.assigns | view: view}
    rerender(scene, if(entered_edit? or changed_todo?, do: sync_form(assigns), else: assigns))
  end

  def handle_info({{Scenic.PubSub, :registered}, _}, scene), do: {:noreply, scene}
  def handle_info({{Scenic.PubSub, :unregistered}, _}, scene), do: {:noreply, scene}

  @impl Scenic.Scene
  def handle_event({:text_changed, :title_editor, text}, _from, scene),
    do: update_form(scene, :title, text)

  def handle_event({:text_changed, :description_editor, text}, _from, scene),
    do: update_form(scene, :description, text)

  def handle_event({:value_changed, :edit_priority, priority}, _from, scene),
    do: update_form(scene, :priority, priority)

  def handle_event({:value_changed, :edit_status, status}, _from, scene),
    do: update_form(scene, :status, status)

  def handle_event({:date_selected, :due_date_picker, date}, _from, scene),
    do: update_form(scene, :due_date, date)

  def handle_event({:date_selected, :planned_date_picker, date}, _from, scene),
    do: update_form(scene, :planned_date, date)

  def handle_event({:date_cleared, :due_date_picker}, _from, scene),
    do: update_form(scene, :due_date, nil)

  def handle_event({:date_cleared, :planned_date_picker}, _from, scene),
    do: update_form(scene, :planned_date, nil)

  for event <- [:btn_pressed, :click] do
    def handle_event({unquote(event), :edit_todo}, _from, scene) do
      ViewStore.set_edit_description(true)
      {:noreply, scene}
    end

    def handle_event({unquote(event), :save_todo}, _from, scene) do
      TodoStore.update_todo(scene.assigns.view.selected_uuid, scene.assigns.edit_form)
      ViewStore.set_edit_description(false)
      {:noreply, scene}
    end

    def handle_event({unquote(event), :cancel_edit}, _from, scene) do
      ViewStore.set_edit_description(false)
      {:noreply, scene}
    end

    def handle_event({unquote(event), :mark_complete}, _from, scene) do
      TodoStore.mark_complete(scene.assigns.view.selected_uuid)
      {:noreply, scene}
    end

    def handle_event({unquote(event), :delete_todo}, _from, scene) do
      TodoStore.delete_todo(scene.assigns.view.selected_uuid)
      ViewStore.close_details()
      {:noreply, scene}
    end
  end

  def handle_event(_event, _from, scene), do: {:noreply, scene}

  defp rerender(scene, assigns) do
    graph = render(Scenic.Graph.build(), assigns)
    {:noreply, scene |> assign(Map.put(assigns, :graph, graph)) |> push_graph(graph)}
  end

  defp update_form(scene, field, value) do
    assigns = %{scene.assigns | edit_form: Map.put(scene.assigns.edit_form || %{}, field, value)}
    rerender(scene, assigns)
  end

  defp sync_form(state) do
    todo = Enum.find(state.todos.all, &(&1.uuid == state.view.selected_uuid))

    form =
      if todo do
        %{
          title: todo.title || "",
          description: todo.data || "",
          priority: Query.int_priority(todo),
          status: todo.status || "pending",
          due_date: Dates.due_date(todo) |> Dates.to_date(),
          planned_date: Dates.planned_date(todo) |> Dates.to_date()
        }
      end

    %{state | edit_form: form}
  end

  defp render(graph, state) do
    case Enum.find(state.todos.all, &(&1.uuid == state.view.selected_uuid)) do
      nil ->
        text(graph, "This TODO no longer exists",
          font_size: 24,
          font: :ibm_plex_mono,
          fill: :white,
          translate: {state.frame.pin.x + 20, state.frame.pin.y + 50}
        )

      todo when state.view.edit_description? ->
        render_editor(graph, state, todo)

      todo ->
        render_read_only(graph, state, todo)
    end
  end

  defp render_read_only(graph, state, todo) do
    f = state.frame
    x = f.pin.x + 16
    y = f.pin.y + 20
    right_x = f.pin.x + f.size.width * 0.67
    right_w = f.size.width * 0.33 - 8
    tile_h = max((f.size.height - 170) / 4, 82)
    tag_frame = Widgex.Frame.new(%{pin: {x, y + 50}, size: {f.size.width - 32, 45}})

    body =
      Widgex.Frame.new(%{pin: {x, y + 105}, size: {f.size.width * 0.64, f.size.height - 125}})

    graph
    |> rect(f.size.box, fill: :light_slate_gray, translate: f.pin.point)
    |> text(todo.title || "Untitled",
      font_size: 28,
      font: :ibm_plex_mono,
      fill: :black,
      translate: {x, y + 30}
    )
    |> Scenic.Components.button("Edit", id: :edit_todo, t: {x + f.size.width - 360, y})
    |> Scenic.Components.button("Complete", id: :mark_complete, t: {x + f.size.width - 275, y})
    |> Scenic.Components.button("Delete", id: :delete_todo, t: {x + f.size.width - 125, y})
    |> TagsRow.draw(%{frame: tag_frame, tags: todo.tags || []})
    |> render_body(body, todo)
    |> RoundedTile.draw(%{
      frame: Widgex.Frame.new(%{pin: {right_x, y + 105}, size: {right_w, tile_h}}),
      line1: "Status",
      line2: todo.status || "pending",
      fill_color: :white
    })
    |> RoundedTile.draw(%{
      frame: Widgex.Frame.new(%{pin: {right_x, y + 105 + tile_h}, size: {right_w, tile_h}}),
      line1: "Planned date",
      line2: Dates.planned_date_string(todo) || "Unknown",
      fill_color: :white
    })
    |> RoundedTile.draw(%{
      frame: Widgex.Frame.new(%{pin: {right_x, y + 105 + tile_h * 2}, size: {right_w, tile_h}}),
      line1: "Due date",
      line2: Dates.due_date_string(todo) || "Unknown",
      fill_color: :white
    })
    |> RoundedTile.draw(%{
      frame: Widgex.Frame.new(%{pin: {right_x, y + 105 + tile_h * 3}, size: {right_w, tile_h}}),
      line1: "Priority",
      line2: priority_label(todo),
      fill_color: :white
    })
  end

  defp render_body(graph, frame, todo) do
    graph
    |> rrect({frame.size.width, frame.size.height, 10},
      fill: :white,
      stroke: {3, :black},
      translate: frame.pin.point
    )
    |> text(if(todo.data in [nil, ""], do: "No description", else: todo.data),
      font_size: 16,
      font: :ibm_plex_mono,
      fill: :black,
      translate: {frame.pin.x + 12, frame.pin.y + 30}
    )
    |> text("Timeline",
      font_size: 18,
      font: :ibm_plex_mono,
      fill: :black,
      translate: {frame.pin.x + 12, frame.pin.y + frame.size.height - 120}
    )
    |> render_history(todo.history || [], frame.pin.x + 12, frame.pin.y + frame.size.height - 94)
  end

  defp render_editor(graph, state, _todo) do
    f = state.frame
    form = state.edit_form
    x = f.pin.x + 16
    y = f.pin.y + 18
    editor = Widgex.Frame.new(%{pin: {x, y + 94}, size: {f.size.width - 32, f.size.height - 220}})

    graph
    |> rect(f.size.box, fill: :light_slate_gray, translate: f.pin.point)
    |> Scenic.Components.text_field(form.title,
      id: :title_editor,
      width: f.size.width - 220,
      height: 36,
      hint: "TODO title",
      translate: {x, y}
    )
    |> Scenic.Components.button("Save", id: :save_todo, t: {x + f.size.width - 190, y})
    |> Scenic.Components.button("Cancel", id: :cancel_edit, t: {x + f.size.width - 100, y})
    |> ScenicWidgets.SpareParts.LukesDropDown.add_to_graph({@priority_items, form.priority},
      id: :edit_priority,
      translate: {x, y + 48}
    )
    |> ScenicWidgets.SpareParts.LukesDropDown.add_to_graph({@status_items, form.status},
      id: :edit_status,
      translate: {x + 230, y + 48}
    )
    |> ScenicWidgets.TextField.add_to_graph(
      %{frame: editor, initial_text: form.description, input_mode: :direct},
      id: :description_editor
    )
    |> DatePicker.add_to_graph(
      %{
        frame: %{size: {170, 28}},
        id: :due_date_picker,
        selected: form.due_date,
        placeholder: "Due date"
      },
      translate: {x, y + f.size.height - 105}
    )
    |> DatePicker.add_to_graph(
      %{
        frame: %{size: {170, 28}},
        id: :planned_date_picker,
        selected: form.planned_date,
        placeholder: "Planned"
      },
      translate: {x + 190, y + f.size.height - 105}
    )
  end

  defp render_history(graph, history, x, y) do
    history
    |> List.wrap()
    |> Enum.take(-3)
    |> Enum.with_index()
    |> Enum.reduce(graph, fn {entry, index}, g ->
      text(g, history_label(entry),
        font_size: 13,
        font: :ibm_plex_mono,
        fill: :dark_slate_gray,
        translate: {x, y + index * 20}
      )
    end)
  end

  defp history_label(%{timestamp: timestamp, log: log}), do: "#{timestamp}: #{log}"
  defp history_label(%{"timestamp" => timestamp, "log" => log}), do: "#{timestamp}: #{log}"
  defp history_label(entry) when is_binary(entry), do: entry
  defp history_label(entry), do: inspect(entry)

  defp priority_label(todo) do
    case Query.int_priority(todo) do
      nil -> "Not assigned"
      priority -> "P#{priority}"
    end
  end
end
